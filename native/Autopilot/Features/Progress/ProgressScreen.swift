import SwiftUI
import Charts
import Accessibility
import ImageIO
import Supabase

/// Progreso: pestañas Resumen · Fuerza · Composición (rediseño 12-2026, ref. 06).
/// Fuerza: «Últimas 4 semanas», kg levantados, entrenos, racha, kg esta semana, barras de 8 semanas y «Por ejercicio».
///
/// Rendimiento (objetivo: «todo hiper fluido»):
/// - Las consultas independientes van en paralelo (`async let`) y, cuando se puede, en una sola llamada.
/// - La decodificación de series, el volumen, las fechas y los formateos se calculan fuera del MainActor
///   (`Task.detached`) y solo se publican resultados ya listos: el hilo principal solo dibuja.
/// - Caché en memoria por usuario: volver a la pestaña o cambiar de cuenta y volver pinta al instante
///   y refresca en segundo plano (sin esqueleto ni parpadeo).
/// - Carga por fases: primero Fuerza (cifras + barras), después «Por ejercicio» y Récords.
///   Las fotos solo se piden al abrir «Físico».
/// - Formateadores `static` compartidos (nunca dentro de bucles), skeletons ligeros y listas perezosas.
struct ProgressScreen: View {
    /// La tarjeta «Ver todas» de Hoy abre directamente la lista completa de récords.
    static var pendingRecordsOpen = false
    @EnvironmentObject private var session: SessionModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @StateObject private var model = ProgressModel.shared
    /// Para «Ir a entrenar» desde Récords vacío (como `onNavigate` de Inicio).
    var onNavigate: (AppSection) -> Void = { _ in }
    /// Días que ya cuenta la racha de Hoy: el mismo número y el mismo calendario en las dos pantallas.
    @State private var habitDays: Set<String> = []
    @State private var tab = 0
    @State private var viewing: ProgressModel.Photo?
    /// Navega a récords desde la tarjeta del dashboard.
    @State private var recordsOpen = false
    /// Ejercicio abierto desde la lista de récords.
    @State private var selectedRecord: String?
    /// Ancho del contenido, medido con una preferencia (un `GeometryReader` envolviendo el scroll
    /// rompería el tamaño del contenido).


    // MARK: Disposición responsive (iPhone igual que siempre · iPad/Mac a todo el ancho)

    /// Escritorio (iPad horizontal/Mac): la web ocupa todo el ancho (`<main>` sin `max-w`).
    /// En iPhone (ancho compacto) siempre es `false`: la disposición actual queda intacta.
    private var isWide: Bool {
        sizeClass != .compact
    }

    /// En Mac el lienzo y su padding los pone `SectionView` (web: `<main>` con `lg:p-10`); así no
    /// se suma dos veces. En iPad el lienzo es de la propia pantalla, como antes.
    private var horizontalPadding: CGFloat {
        #if os(macOS)
        return 0
        #else
        return isWide ? 32 : 16
        #endif
    }

    /// Rejilla de fotos como la web: 3 columnas en iPhone, 4 en `md` y 6 en `lg`.
    private var photoColumns: [GridItem] {
        let count = isWide ? 4 : 3
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: count)
    }

    var body: some View {
        if session.userId == nil {
            VStack(alignment: .leading, spacing: 16) {
                Text("Tu progreso")
                    .font(.apTitle1)
                    .padding(.top, 8)

                Card(padding: 20) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "person.crop.circle.badge.exclamationmark")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Palette.gold)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Inicia sesión para ver tu progreso")
                                .font(.apTitle3)
                                .accessibilityAddTraits(.isHeader)
                            Text("Tus entrenamientos y fotos se restaurarán en cuanto vuelvas a entrar.")
                                .font(.apSubhead)
                                .foregroundStyle(Palette.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.top, 8)
            .padding(.bottom, isWide ? 16 : 24)
            .frame(maxWidth: .infinity)
            .screenBackground()
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        GreetingHeader(.progress)
                            .onChange(of: model.opensBody, initial: true) { _, asked in if asked { tab = 1; model.opensBody = false } }
                        SegmentedPill(options: ["Fuerza", "Cuerpo"], selection: $tab, gold: true)
                        switch tab {
                        case 0: summary
                        case 1: composition
                        default: EmptyView()
                        }
                    }
                    .padding(.horizontal, horizontalPadding).padding(.top, 8).padding(.bottom, isWide ? 16 : 24)
                    // Una columna de 680 en iPad y Mac, como Hoy, Nutrición y Ejercicios (la web ancha igual).
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                    // Ancla para re-tocar Progreso: arriba del todo, como la pestaña de iOS.
                    .id("ap-top")
                }
                .screenBackground()
                // Récords y su detalle son páginas de verdad: la flecha del sistema y deslizar para volver.
                .navigationDestination(isPresented: $recordsOpen) {
                    recordsPage("Mejores marcas") { records }
                        .navigationDestination(item: $selectedRecord) { name in
                            recordsPage(name) {
                                let record = model.records.first { $0.name == name }
                                ExerciseProgressSection(name: name, image: record?.image ?? model.exerciseImages[name],
                                                        mark: record.map { "\($0.weightText) kg × \($0.reps)" }, entries: model.history[name] ?? [])
                            }
                        }
                }
                .onAppear {
                    loadHabitDays()
                    if Self.pendingRecordsOpen {
                        Self.pendingRecordsOpen = false
                        recordsOpen = true
                    }
                }
                .refreshable {
                    // El gesto espera la descarga (el indicador debe durar lo que tarda) y renueva también
                    // las fotos si estamos en «Físico».
                    await model.load(userId: session.userId, force: true)
                    if tab == 1 { await model.loadPhotos(userId: session.userId, force: true) }
                }
                // `task(id:)` reinicia la carga al cambiar de cuenta y no repite el trabajo al volver a la pestaña:
                // si hay caché, se pinta al instante y el refresco va en segundo plano.
                .task(id: session.userId) { await model.load(userId: session.userId) }
                .onReceive(NotificationCenter.default.publisher(for: .habitDaysChanged)) { _ in loadHabitDays() }
                .onChange(of: tab) { _, newValue in
                    // El cambio de pestaña no lanza cargas: los datos ya están en el snapshot y «Físico»
                    // se precarga en segundo plano. Solo se reintenta si esa precarga falló.
                    // Siempre se pide: `loadPhotos` no hace nada si las firmas tienen menos de 45 min.
                    // Antes, con fotos ya guardadas, nunca se volvían a firmar y caducaban (InvalidJWT).
                    if newValue == 1 {
                        Task { await model.loadPhotos(userId: session.userId) }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .refreshSection)) { _ in
                    Task {
                        await model.load(userId: session.userId, force: true)
                        if tab == 1 { await model.loadPhotos(userId: session.userId, force: true) }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .openRecords)) { _ in
                    Self.pendingRecordsOpen = false
                    selectedRecord = nil
                    recordsOpen = true
                }
                // Re-tocar Progreso en la barra: como iOS, vuelve a la raíz (récords incluidos) y arriba.
                .onReceive(NotificationCenter.default.publisher(for: .tabReselected)) { note in
                    guard note.object as? AppSection == .progress else { return }
                    if recordsOpen || selectedRecord != nil {
                        withAnimation(A11y.reduceMotion ? nil : .snappy) { selectedRecord = nil; recordsOpen = false }
                    }
                    withAnimation(A11y.reduceMotion ? nil : .snappy) { proxy.scrollTo("ap-top", anchor: .top) }
                }
            }
        }
    }


    private func loadHabitDays() {
        guard let id = session.userIdString else { return }
        habitDays = Set(Snapshots.load([String].self, StreakStore.daysKey(id)) ?? [])
    }

    /// «12,4 t» o «850»: los kilos de la semana sin desbordar la tesela.
    static func compactKg(_ kg: Double) -> String {
        kg >= 10_000 ? "\(NumberText.decimal(kg / 1000, digits: 1)) t" : NumberText.grouped(kg)
    }

    // MARK: Resumen (dashboard — ref. 06)

    /// Tu mejor marca, para su widget (`Mejores marcas` en la web); todas, en Récords.
    private var bestMark: HabitProgressSection.Mark? {
        model.records.filter { $0.weight > 0 }.max { $0.e1rm < $1.e1rm }.map { .init(name: $0.name, text: "\($0.weightText) kg × \($0.reps)") }
            ?? repMarks.first.map { .init(name: $0.name, text: "\($0.reps) reps") }
    }

    /// Récords de repeticiones: los ejercicios que nunca han llevado kilos.
    private var repMarks: [(name: String, reps: Int)] {
        model.history.compactMap { name, list in
            guard !list.contains(where: { $0.loadedSets > 0 }), let reps = list.compactMap(\.topReps).max(), reps > 0 else { return nil }
            return (name, reps)
        }
        .sorted { $0.reps != $1.reps ? $0.reps > $1.reps : $0.name < $1.name }
    }

    /// Músculos, mejores marcas y logros, cada uno en su tarjeta.
    private var summary: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !model.detailsLoaded && model.detailsError == nil {
                progressLoader("Cargando tu progreso")
            } else if model.detailsLoaded, model.history.isEmpty {
                strengthExercises
            } else if model.detailsLoaded {
                // Tu cuerpo por niveles, y los dos widgets: marcas (cada una con su evolución dentro) y logros.
                HabitProgressSection(history: model.history, userId: session.userIdString, mark: bestMark) { recordsOpen = true }
            } else if model.detailsError != nil {
                retryState(title: "No hemos podido cargar tu resumen", message: Self.strengthRetryMessage) {
                    Task { await model.load(userId: session.userId, force: true) }
                }
            }
        }
    }

    // MARK: Fuerza

    /// «Tu fuerza» por ejercicio o la portada sin entrenos (mismo texto que `WorkoutProgress` en la web).
    @ViewBuilder private var strengthExercises: some View {
        if model.detailsLoaded {
            if model.history.isEmpty {
                // Cuenta recién creada: portada con foto real y el camino a Entrenar (en la app, desde Hoy).
                progressHero(title: "Tu progreso empieza con tu primer entreno",
                             message: "Marca tus series al entrenar y aquí verás tus kilos, tu racha y tus récords.",
                             button: "Empezar a entrenar") { onNavigate(.home) }
            }
        } else if model.detailsError != nil {
            retryState(title: "No hemos podido cargar tu progreso", message: Self.strengthRetryMessage) {
                Task { await model.load(userId: session.userId, force: true) }
            }
        }
    }

    // Avisos de error con el mismo texto que la web: qué hacer y que nada se ha perdido.
    private static let strengthRetryMessage = "Revisa tu conexión y vuelve a intentarlo. Tus entrenos siguen guardados."
    private static let photosRetryMessage = "Revisa tu conexión y vuelve a intentarlo. Tus fotos siguen guardadas."
    private static let recordsRetryMessage = "Revisa tu conexión y vuelve a intentarlo. Tus marcas siguen guardadas."

    /// Error de red con «Reintentar» en píldora secundaria: el estado común (`EmptyState` en la web).
    private func retryState(title: String, message: String, retry: @escaping () -> Void) -> some View {
        RetryStateView(title: title, message: message, hint: "Vuelve a pedir tus datos de progreso", retry: retry)
            .padding(.bottom, 24)
    }

    /// Carga con el AP latiendo, centrada (`Spinner` en la web).
    private func progressLoader(_ label: String) -> some View {
        BrandLoader(size: 28).accessibilityLabel(label)
            .frame(maxWidth: .infinity).padding(.vertical, 64)
    }

    // MARK: Físico (ProgressPhotos de la web)

    private var physique: some View {
        Group {
            if !model.photosLoaded, model.photosError != nil {
                // Las fotos son lo único que hay en esta pestaña: sin conexión se avisa y se reintenta.
                retryState(title: "No hemos podido cargar tus fotos", message: Self.photosRetryMessage) {
                    Task { await model.loadPhotos(userId: session.userId, force: true) }
                }
            } else if !model.photosLoaded {
                // Primera vez en «Físico»: el AP latiendo mientras llegan las filas y se firman las fotos.
                progressLoader("Cargando tus fotos")
            } else if !model.photos.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Mis escáneres").font(.apTitle3).accessibilityAddTraits(.isHeader)
                    photoMonths
                }
            }
        }
        .fullScreenCoverCompat(item: $viewing) { p in
            ProgressPhotoViewer(photo: p, photos: model.photos, onClose: { viewing = nil }, onDeleted: {
                viewing = nil
                Task { await model.loadPhotos(userId: session.userId, force: true) }
            })
        }
    }

    /// Fotos agrupadas por mes. Sigue siendo perezoso: solo se construyen las celdas visibles.
    private var photoMonths: some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            ForEach(model.photoGroups) { group in
                VStack(alignment: .leading, spacing: 10) {
                    Text(group.month).font(.apSubhead).foregroundStyle(Palette.muted).accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: photoColumns, spacing: 8) {
                        ForEach(group.photos) { p in
                            Button { viewing = p } label: { photoTile(p, label: p.shortDate) }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Progreso: ver foto del \(p.shortDate)")
                        }
                    }
                }
            }
        }
    }

    /// Sin récords: misma portada que Físico, con foto real, lo que guarda Récords y el camino a Entrenar
    /// (mismo texto que `PRsList` en la web).
    private var recordsEmpty: some View {
        progressHero(title: "Tu primer récord está a un entreno",
                     message: "Cada vez que registras una serie con peso, guardamos tu mejor marca de ese ejercicio.",
                     button: "Ir a entrenar") { onNavigate(.home) }
    }

    /// Portada de una sección vacía de Progreso: foto real, titular, lo que tendrá aquí (todo real) y una acción.
    private func progressHero(title: String, message: String, button: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SessionFigure(exercises: ["Press banca"]).environment(\.colorScheme, .light).padding(12).frame(height: 190).frame(maxWidth: .infinity)
                .background(Beige.fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.apTitle2).foregroundStyle(Palette.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(message).font(.apSubhead).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(button) { Haptics.tap(); action() }
                .buttonStyle(.pill).padding(.top, 6)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
    }

    /// «8 semanas de evolución» entre la foto de antes y la de ahora (`evolutionLabel` en la web).
    static func evolutionLabel(from before: ProgressModel.Photo, to after: ProgressModel.Photo) -> String {
        guard let from = before.date, let to = after.date, before.takenAt != after.takenAt else { return "Tu evolución" }
        let days = Int((abs(to.timeIntervalSince(from)) / 86_400).rounded())
        if days < 14 { return "\(days) \(days == 1 ? "día" : "días") de evolución" }
        return "\(Int((Double(days) / 7).rounded())) semanas de evolución"
    }
    private func photoTile(_ p: ProgressModel.Photo, label: String) -> some View {
        Color.clear.aspectRatio(3/4, contentMode: .fit)
            .overlay { RemoteThumb(url: p.url) { Palette.secondary } }
            .clipShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                // Sin fecha legible no se pinta una píldora vacía.
                if !label.isEmpty {
                    Text(label).font(.apCaption.weight(.medium).monospacedDigit()).foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 2).background(.black.opacity(0.55), in: Capsule()).padding(8)
                }
            }
    }


    // MARK: Composición (Físico + Scan fusionados — ref. 06)

    @State private var scanActive = false

    /// Composición corporal: fotos de progreso y acceso al escáner en un solo tab.
    private var composition: some View {
        VStack(alignment: .leading, spacing: 16) {
            // El escáner, siempre arriba; debajo, tus escáneres. Mientras se usa, va solo.
            ScanView(onScanned: { model.invalidatePhotos() }, onActiveChange: { scanActive = $0 }, saved: model.photos)
                .frame(maxWidth: .infinity, alignment: .center)
            if !scanActive {
                // Sin fotos no se muestra nada aquí: el escáner ya está arriba, en la propia pestaña.
                physique
            }
        }
    }

    // MARK: Mejores marcas (como la web: una lista y, al tocar, la evolución)

    private func recordsPage(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        ScrollView {
            content()
                .padding(.horizontal, horizontalPadding).padding(.top, 8).padding(.bottom, isWide ? 16 : 24)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
        }
        .refreshable { await model.load(userId: session.userId, force: true) }
        .screenBackground()
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        #endif
    }

    private var records: some View {
        Group {
            if !model.recordsLoaded, model.recordsError != nil {
                retryState(title: "No hemos podido cargar tus récords", message: Self.recordsRetryMessage) {
                    Task { await model.load(userId: session.userId, force: true) }
                }
            } else if !model.recordsLoaded {
                progressLoader("Cargando tus récords")
            } else if model.records.isEmpty, repMarks.isEmpty {
                recordsEmpty
            } else {
                marksList
            }
        }
    }

    /// Todas tus marcas en una lista: primero las de kilos y luego las de repeticiones (`MarksList` en la web).
    private var marksList: some View {
        let marks = model.records.map { (name: $0.name, image: $0.image, text: "\($0.weightText) kg × \($0.reps)") }
            + repMarks.filter { mark in !model.records.contains { $0.name == mark.name } }.map { (name: $0.name, image: model.exerciseImages[$0.name], text: "\($0.reps) reps") }
        return LazyVStack(spacing: 0) {
            ForEach(Array(marks.enumerated()), id: \.element.name) { i, mark in
                Button { Haptics.selection(); selectedRecord = mark.name } label: { markRow(mark.name, image: mark.image, text: mark.text) }
                    .buttonStyle(.plain)
                    .accessibilityHint("Abre la evolución de este ejercicio")
                    .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 64) } }
            }
        }
        .padding(.horizontal, 16).surface(Radius.card)
    }

    private func markRow(_ name: String, image: String?, text: String) -> some View {
        let entries = model.history[name] ?? []
        let kilos = entries.compactMap(\.bestKg)
        let gain = (kilos.max() ?? 0) - (kilos.first ?? 0)
        var detail = ExerciseProgressSection.sessions(entries.count)
        if gain > 0 { detail += " · +\(Progression.kgText(gain)) kg" }
        return HStack(spacing: 12) {
            ProgressRecordThumb(name: name, url: image, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.apHeadline).lineLimit(2).multilineTextAlignment(.leading)
                if !entries.isEmpty { Text(detail).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(text).font(.apHeadline.monospacedDigit()).lineLimit(1).fixedSize()
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
        }
        .foregroundStyle(Palette.foreground)
        .frame(minHeight: 76).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Visor de fotos

/// Visor a pantalla completa de una foto de «Físico», como Fotos de Apple: deslizar hacia arriba
/// sube la foto y abre debajo la información de ese scan (fecha, cifras y resultados); hacia abajo
/// la esconde y, si ya estaba escondida, cierra el visor. El botón «i» hace lo mismo sin gesto
/// (Mac, VoiceOver). Mismo contenido y textos que `PhotoInfoPanel` en la web (`ProgressPhotos.tsx`).
struct ProgressPhotoViewer: View {
    let photo: ProgressModel.Photo
    /// Todas las fotos: «Comparar» deja elegir cualquiera.
    var photos: [ProgressModel.Photo] = []
    var onClose: () -> Void
    @State private var comparing: ProgressModel.Photo?
    /// Foto eliminada (archivo y registro): la pantalla de Progreso recarga sus fotos.
    var onDeleted: () -> Void = {}
    @State private var showInfo = false
    /// Tarjeta de 1080 × 1920 lista para compartir: la del scan (con su foto) o, sin scan, la foto sola.
    @State private var shareImage: Image?
    /// La misma, para mandarla a un grupo.
    @State private var groupImage: PlatformImage?
    @State private var sending: SendToGroupSheet.Picture?
    @ObservedObject private var chats = GroupChats.shared
    @State private var confirmingDelete = false
    @State private var deleting = false
    @State private var deleteError: String?
    /// Recorrido vertical del dedo mientras arrastra (negativo = hacia arriba).
    @State private var drag: CGFloat = 0
    @State private var scan: PhotoScanInfo.Load = .loading
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GeometryReader { geo in
                // El panel ocupa algo más de media pantalla, como en Fotos.
                let panel = max(260, min(geo.size.height * 0.58, 620))
                // 0 = solo la foto, 1 = información abierta; sigue al dedo mientras arrastra.
                let progress = min(1, max(0, (showInfo ? 1 : 0) - drag / panel))
                // Con la información cerrada, arrastrar hacia abajo baja la foto para cerrarla.
                let pull = showInfo ? 0 : max(0, drag)
                ZStack(alignment: .top) {
                    VStack(spacing: 0) {
                        CachedAsyncImage(url: photo.url) { $0.resizable().scaledToFit() } placeholder: { BrandLoader() }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .offset(y: pull)
                            .contentShape(Rectangle())
                            .onTapGesture { if showInfo { setInfo(false) } else { onClose() } }
                            .gesture(swipe(panel: panel))
                            .accessibilityElement()
                            .accessibilityLabel("Foto de progreso del \(photo.longDate)")
                            .accessibilityHint("Desliza hacia arriba para ver la información")
                            .accessibilityAction(named: showInfo ? "Ocultar información" : "Ver información") { setInfo(!showInfo) }
                        infoPanel(panel: panel, bottomInset: geo.safeAreaInsets.bottom)
                            .frame(height: panel)
                            .frame(height: panel * progress, alignment: .top)
                            .clipped()
                    }
                    topBar.opacity(pull > 0 ? 0 : 1)
                    if photos.count > 1, !showInfo {
                        Button { Haptics.tap(); comparing = photo } label: {
                            Label("Comparar", systemImage: "square.split.2x1").font(.apHeadline).foregroundStyle(.white)
                                .padding(.horizontal, 24).frame(minHeight: 50).background(.ultraThinMaterial, in: Capsule()).environment(\.colorScheme, .dark)
                        }
                        .buttonStyle(.plain).opacity(pull > 0 ? 0 : 1)
                        .accessibilityHint("Elige otra foto y míralas una encima de otra")
                        .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, geo.safeAreaInsets.bottom + 20)
                    }
                }
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .task(id: photo.id) {
            scan = await PhotoScanInfo.load(scanId: photo.scanId)
            await prepareShare()
        }
        .fullScreenCoverCompat(item: $comparing) { anchor in BeforeAfterView(photos: photos, anchor: anchor) { comparing = nil } }
        .confirmationDialog("¿Eliminar esta foto?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Eliminar foto", role: .destructive) { Task { await deletePhoto() } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Se borra de tu progreso y de nuestros servidores. No se puede deshacer.")
        }
        .alert("No se pudo eliminar", isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })) {
            Button("Aceptar", role: .cancel) {}
        } message: { Text(deleteError ?? "") }
    }

    /// Compartir como en el resultado del scan: la historia con tus cifras y tu foto; sin scan, la foto.
    @MainActor
    private func prepareShare() async {
        guard let url = photo.url, let image = await ImageCache.shared.load(url, maxSide: MediaSizing.hero) else { return }
        if case .loaded(let info) = scan, let result = info.result {
            let card = ScanShareCardView(result: result, date: photo.date ?? Date(), photo: image)
                .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: card)
            renderer.scale = 3
            #if os(iOS)
            if let ui = renderer.uiImage { groupImage = ui; shareImage = Image(uiImage: ui); return }
            #else
            if let ns = renderer.nsImage { groupImage = ns; shareImage = Image(nsImage: ns); return }
            #endif
        }
        groupImage = image
        shareImage = Image(platformImage: image)
    }

    /// Igual que la web: primero el archivo del almacén privado y, solo si se borró, su registro.
    private func deletePhoto() async {
        deleting = true
        defer { deleting = false }
        if let path = Self.storagePath(photo.url) {
            do { _ = try await Backend.client.storage.from("progress-photos").remove(paths: [path]) } catch {
                Haptics.error(); deleteError = "No se pudo eliminar el archivo de la foto. Inténtalo de nuevo."; return
            }
        }
        do {
            try await Backend.client.from("progress_photos").delete().eq("id", value: photo.id).execute()
        } catch {
            Haptics.error(); deleteError = "La foto ya no está almacenada, pero no se pudo quitar de tu progreso. Vuelve a intentarlo."; return
        }
        Haptics.success()
        onDeleted()
    }

    /// «…/object/sign/progress-photos/<ruta>?token=…» → «<ruta>».
    static func storagePath(_ url: URL?) -> String? {
        guard let text = url?.absoluteString.components(separatedBy: "?").first,
              let range = text.range(of: "/progress-photos/") else { return nil }
        return String(text[range.upperBound...]).removingPercentEncoding
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            if let shareImage {
                let label = Image(systemName: "square.and.arrow.up").resizable().scaledToFit().frame(width: 21, height: 21)
                    .foregroundStyle(Color.white).frame(width: 44, height: 44).contentShape(Rectangle())
                Group {
                    if let groupImage, chats.all != nil, chats.groups?.contains(where: \.joined) == true {
                        Menu {
                            Button("Enviar a un grupo", systemImage: "person.2") { sending = .init(images: [groupImage]) }
                            ShareLink(item: shareImage, preview: SharePreview("Mi progreso", image: shareImage)) { Label("Compartir", systemImage: "square.and.arrow.up") }
                        } label: { label }
                    } else { ShareLink(item: shareImage, preview: SharePreview("Mi progreso", image: shareImage)) { label } }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(photo.scanId != nil ? "Compartir el escáner" : "Compartir la foto")
                .sheet(item: $sending) { SendToGroupSheet(images: $0.images) }
            }
            roundButton("trash", label: "Eliminar foto") { Haptics.warning(); confirmingDelete = true }
                .disabled(deleting)
                .opacity(deleting ? 0.4 : 1)
            Spacer()
            roundButton("info.circle", label: showInfo ? "Ocultar información" : "Ver información", active: showInfo) {
                setInfo(!showInfo)
            }
            roundButton("xmark", label: "Cerrar visor") { Haptics.tap(); onClose() }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func roundButton(_ symbol: String, label: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            // SF Symbols, sueltos y sin círculos; activo en dorado.
            Image(systemName: symbol).resizable().scaledToFit().frame(width: 22, height: 22)
                .foregroundStyle(active ? Palette.gold : Color.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Arriba abre la información; abajo la cierra o, si ya estaba cerrada, cierra el visor.
    private func swipe(panel: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                // Solo cuenta el gesto vertical: un deslizamiento lateral no mueve nada.
                guard abs(value.translation.height) > abs(value.translation.width) else { return }
                drag = value.translation.height
            }
            .onEnded { value in
                let moved = value.translation.height
                let flung = value.predictedEndTranslation.height
                if showInfo {
                    setInfo(!(moved > panel * 0.25 || flung > panel * 0.5))
                } else if moved < -panel * 0.2 || flung < -panel * 0.4 {
                    setInfo(true)
                } else if moved > 110 || flung > 320 {
                    onClose()
                } else {
                    setInfo(false)
                }
            }
    }

    private func setInfo(_ open: Bool) {
        if open != showInfo { Haptics.selection() }
        withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.86)) {
            showInfo = open
            drag = 0
        }
    }

    private var poseLabel: String {
        switch photo.angle {
        case "front": "De frente"
        case "back": "De espalda"
        default: "Foto de progreso"
        }
    }

    private func infoPanel(panel: CGFloat, bottomInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            // Asa y fecha: también se arrastran para bajar el panel.
            VStack(alignment: .leading, spacing: 2) {
                Capsule().fill(Palette.muted.opacity(0.4)).frame(width: 36, height: 5)
                    .frame(maxWidth: .infinity).padding(.bottom, 12)
                    .accessibilityHidden(true)
                Text((photo.longDate.isEmpty ? "Sin fecha" : photo.longDate)).font(.heading(26, relativeTo: .title2))
                    .accessibilityAddTraits(.isHeader)
                Text(poseLabel).font(.apSubhead).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 16)
            .contentShape(Rectangle())
            .gesture(swipe(panel: panel))
            ScrollView {
                scanContent
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.bottom, bottomInset + 24)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: 640, maxHeight: .infinity, alignment: .top)
        .background(Palette.card, in: UnevenRoundedRectangle(topLeadingRadius: Radius.hero, topTrailingRadius: Radius.hero, style: .continuous))
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var scanContent: some View {
        switch scan {
        case .loading:
            BrandLoader().frame(maxWidth: .infinity).padding(.vertical, 24)
        case .noScan:
            Text("Esta foto no tiene análisis. Las fotos que guarda cada escáner muestran aquí sus resultados.")
                .font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
        case .failed:
            Text("No hemos podido cargar el análisis de esta foto.")
                .font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
        case .loaded(let info):
            scanDetail(info)
        }
    }

    private func scanDetail(_ info: PhotoScanInfo) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // Etiqueta en minúsculas y sin espaciado (nunca un antetítulo en mayúsculas), como la web.
            Text("Escáner").sectionKicker()
            if info.physique != nil || info.potential != nil || info.bodyFat != nil {
                HStack(alignment: .top, spacing: 24) {
                    if let v = info.physique { figure(NumberText.decimal(v), unit: "/10", label: "Físico") }
                    if let v = info.potential { figure(NumberText.decimal(v), unit: "/10", label: "Potencial", accent: true) }
                    if let v = info.bodyFat { figure("~\(Int(v.rounded()))", unit: "%", label: "Grasa estimada") }
                }
            }
            if let text = info.headline { Text(text).font(.apHeadline).fixedSize(horizontal: false, vertical: true) }
            if let text = info.summary {
                Text(text).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            if let text = info.bottleneck {
                (Text("Lo que más te frena: ").foregroundStyle(Palette.muted) + Text(text))
                    .font(.apSubhead).fixedSize(horizontal: false, vertical: true)
            }
            if !info.improvements.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Qué mejorar").font(.apHeadline).accessibilityAddTraits(.isHeader)
                    ForEach(Array(info.improvements.enumerated()), id: \.offset) { index, item in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(index + 1)")
                                .font(.apFootnote.weight(.bold).monospacedDigit())
                                .foregroundStyle(Palette.foreground)
                                .frame(width: 28, height: 28)
                                .background(Palette.secondary, in: Circle())
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.label ?? "").font(.apSubhead).fixedSize(horizontal: false, vertical: true)
                                if let priority = item.priority, !priority.isEmpty {
                                    Text("Prioridad \(priority.lowercased())").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if info.isEmpty {
                Text("Este análisis no tiene detalles guardados.").font(.apSubhead).foregroundStyle(Palette.muted)
            }
            Text("Estimación orientativa a partir de la foto.").font(.apFootnote).foregroundStyle(Palette.muted)
        }
    }

    private func figure(_ value: String, unit: String, label: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                // Big Shoulders, como `.type-figure` de la ficha de la foto en la web.
                Text(value).font(.figure(size: 28, relativeTo: .title)).foregroundStyle(accent ? Palette.gold : Palette.foreground)
                Text(unit).font(.apFootnote).foregroundStyle(Palette.muted)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted).rowLine()
        }
        .accessibilityElement(children: .combine)
    }
}


// MARK: - Cifras y calendario de Progreso

/// La fila de datos de Progreso: siempre nombre, cifra y, a la derecha, su minigráfica. Una sola forma
/// para todo, sin iconos ni teselas (como `ProgressRow` en la web).
struct ProgressRow: View {
    let title: String
    let value: String
    var unit: String? = nil
    var separator = true

    /// Una línea, como en Salud: nombre a la izquierda y dato a la derecha.
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(.apBody).foregroundStyle(Palette.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.apBody.weight(.semibold)).monospacedDigit().foregroundStyle(Palette.foreground)
                    .contentTransition(.numericText())
                if let unit { Text(unit).font(.apBody).foregroundStyle(Palette.muted) }
            }
            .lineLimit(1)
        }
        .frame(minHeight: 54)
        .overlay(alignment: .top) { if separator { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
