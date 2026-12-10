import SwiftUI
import Charts
import Accessibility
import ImageIO
import Supabase

/// Progreso, calcado de la web: pestañas Fuerza · Físico · Récords · Scan.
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
    @EnvironmentObject private var session: SessionModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @StateObject private var model = ProgressModel()
    /// Para «Ir a entrenar» desde Récords vacío (como `onNavigate` de Inicio).
    var onNavigate: (AppSection) -> Void = { _ in }
    @State private var tab = 0
    @State private var viewing: ProgressModel.Photo?
    /// «Comparar antes y después»: el par que abre el comparador.
    @State private var comparing: ComparePair?
    /// «Scan» se monta la primera vez que se abre y se queda vivo: cambiar de pestaña no lo reinicia.
    @State private var scanMounted = false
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
            .padding(.bottom, isWide ? 16 : 96)
            .frame(maxWidth: .infinity)
            .screenBackground()
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    #if os(iOS)
                    ScreenHeader(kicker: "Fuerza, físico y récords", title: "Progreso")
                    #endif
                    SegmentedPill(options: ["Fuerza", "Físico", "Récords", "Scan"], selection: $tab, gold: true)
                    switch tab {
                    case 0: strength
                    case 1: physique
                    case 2: records
                    default: EmptyView()
                    }
                    // «Scan» se monta la primera vez que se abre y queda oculto (0 pt, sin toques) en
                    // el resto de pestañas: así conserva la foto elegida, el análisis y el estado.
                    if scanMounted || tab == 3 {
                        // A lo ancho de la columna de 680, como el resto de Progreso y la web.
                        ScanView(onScanned: { model.invalidatePhotos() })
                            .frame(minHeight: tab == 3 ? 400 : 0)
                            .frame(height: tab == 3 ? nil : 0)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .clipped()
                            .opacity(tab == 3 ? 1 : 0)
                            .allowsHitTesting(tab == 3)
                            .accessibilityHidden(tab != 3)
                    }
                }
                .padding(.horizontal, horizontalPadding).padding(.top, 8).padding(.bottom, isWide ? 16 : 96)
                // Una columna de 680 en iPad y Mac, como Hoy, Nutrición y Ejercicios (la web ancha igual).
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .screenBackground()
            .refreshable {
                // El gesto espera la descarga (el indicador debe durar lo que tarda) y renueva también
                // las fotos si estamos en «Físico».
                await model.load(userId: session.userId, force: true)
                if tab == 1 { await model.loadPhotos(userId: session.userId, force: true) }
            }
            // `task(id:)` reinicia la carga al cambiar de cuenta y no repite el trabajo al volver a la pestaña:
            // si hay caché, se pinta al instante y el refresco va en segundo plano.
            .task(id: session.userId) { await model.load(userId: session.userId) }
            .onChange(of: tab) { _, newValue in
                // El cambio de pestaña no lanza cargas: los datos ya están en el snapshot y «Físico»
                // se precarga en segundo plano. Solo se reintenta si esa precarga falló.
                if newValue == 3 { scanMounted = true }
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
        }
    }

    // MARK: Fuerza

    private var strength: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !model.detailsLoaded && model.detailsError == nil {
                // Carga con la firma de marca (el AP latiendo), nunca bloques grises (como la web).
                progressLoader("Cargando tu progreso")
            } else {
                strengthExercises
            }
        }
    }

    /// «Tu fuerza» por ejercicio o la portada sin entrenos (mismo texto que `WorkoutProgress` en la web).
    @ViewBuilder private var strengthExercises: some View {
        if model.detailsLoaded {
            if !model.history.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Tu fuerza").sectionKicker().accessibilityAddTraits(.isHeader)
                    ExerciseProgressSection(history: model.history, images: model.exerciseImages, names: model.exerciseNames)
                }
            } else {
                // Cuenta recién creada: portada con foto real y el camino a Entrenar (en la app, desde Hoy).
                progressHero(photo: Self.brandPullupPhoto, eyebrow: "Tu fuerza", title: "Tu progreso empieza con tu primer entreno",
                             message: "Marca tus series al entrenar y aquí verás tus kilos, tu racha y tus récords.",
                             perks: Self.strengthPerks, button: "Empezar a entrenar") { onNavigate(.home) }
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
        VStack(spacing: 0) {
            EmptyStateView(symbol: "wifi.exclamationmark", title: title, message: message)
            Button("Reintentar") { Haptics.tap(); retry() }
                .buttonStyle(.pillSecondary).fixedSize()
                .accessibilityHint("Vuelve a pedir tus datos de progreso")
        }
        .frame(maxWidth: .infinity).padding(.bottom, 24)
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
            } else if isWide {
                // Escritorio: comparación a todo el ancho y rejilla de fotos debajo.
                VStack(alignment: .leading, spacing: 24) {
                    comparisonBlock.frame(maxWidth: .infinity, alignment: .leading)
                    photoMonths
                }
            } else {
                // iPhone: una columna, exactamente como hasta ahora.
                VStack(alignment: .leading, spacing: 24) {
                    comparisonBlock
                    photoMonths
                }
            }
        }
        .fullScreenCoverCompat(item: $viewing) { p in
            ProgressPhotoViewer(photo: p) { viewing = nil }
        }
        .fullScreenCoverCompat(item: $comparing) { pair in
            BeforeAfterView(photos: model.photos, initial: pair) { comparing = nil }
        }
    }

    /// Comparación «antes/ahora» y avisos (sin fotos / faltan dos del mismo ángulo).
    @ViewBuilder private var comparisonBlock: some View {
        if model.photos.isEmpty {
            // Sin ninguna foto, «Compara tu evolución» no tenía sentido: se explica de
            // dónde salen las fotos (las guarda cada scan), como en la web.
            photosEmpty
        } else if let before = model.comparison.last, let after = model.comparison.first {
            VStack(alignment: .leading, spacing: 12) {
                // Título de sección en Title 3 con las semanas entre las dos fotos (`evolutionLabel` en la web).
                Text(Self.evolutionLabel(from: before, to: after)).sectionKicker().accessibilityAddTraits(.isHeader)
                HStack(alignment: .top, spacing: 12) { heroTile(before, caption: "Antes"); heroTile(after, caption: "Ahora") }
                // «Comparar»: las dos fotos superpuestas con un deslizador (como `BeforeAfterCompare` en la web).
                Button {
                    Haptics.tap()
                    comparing = ComparePair(before: before, after: after)
                } label: {
                    Label("Comparar antes y después", systemImage: "slider.horizontal.below.rectangle")
                }
                .buttonStyle(.pill)
                .padding(.top, 4)
            }
        } else {
            // Hacen falta dos fotos del mismo ángulo: el mismo aviso que en la web.
            compareTeaser
        }
    }

    /// Fotos agrupadas por mes. Sigue siendo perezoso: solo se construyen las celdas visibles.
    private var photoMonths: some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            ForEach(model.photoGroups) { group in
                VStack(alignment: .leading, spacing: 10) {
                    Text(group.month).sectionKicker().accessibilityAddTraits(.isHeader)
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

    /// Sin fotos: portada con foto real y lo que tendrá aquí (como `ProgressPhotos` de la web).
    private var photosEmpty: some View {
        progressHero(photo: Self.brandGymPhoto, eyebrow: "Tu físico", title: "Empieza a documentar tu progreso",
                     message: "Tus fotos se guardan solas cada vez que haces un análisis físico en Scan.",
                     perks: Self.physiquePerks, button: "Hacer mi primer scan") { tab = 3 }
    }

    /// Sin récords: misma portada que Físico, con foto real, lo que guarda Récords y el camino a Entrenar
    /// (mismo texto que `PRsList` en la web).
    private var recordsEmpty: some View {
        progressHero(photo: Self.brandDumbbellsPhoto, eyebrow: "Tus récords", title: "Tu primer récord está a un entreno",
                     message: "Cada vez que registras una serie con peso, guardamos tu mejor marca de ese ejercicio.",
                     perks: Self.recordPerks, button: "Ir a entrenar") { onNavigate(.home) }
    }

    /// Portada de una sección vacía de Progreso: foto real, titular, lo que tendrá aquí (todo real) y una acción.
    private func progressHero(photo: String, eyebrow: String, title: String, message: String, perks: [Perk], button: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 208)
                .overlay {
                    CachedAsyncImage(url: URL(string: photo)) { $0.resizable().scaledToFill() } placeholder: { Palette.secondary }
                }
                .clipped()
                .overlay { LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.45), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 4) {
                        // Antetítulo en minúsculas y sin espaciado (nunca en mayúsculas), como `ProgressHero` en la web.
                        Text(eyebrow).font(.apFootnote.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                        Text(title).font(.apTitle1).foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .padding(.horizontal, 20).padding(.bottom, 12)
                }
            VStack(alignment: .leading, spacing: 12) {
                Text(message).font(.apSubhead).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(perks, id: \.self) { perk in
                    Label {
                        Text(perk.text).font(.apSubhead)
                    } icon: {
                        Image(systemName: perk.symbol).foregroundStyle(Palette.muted)
                    }
                }
                Button(button) { Haptics.tap(); action() }
                    .buttonStyle(.pill).padding(.top, 8)
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
        // Portada sin borde: se separa del fondo por su luz y su sombra (tokens de profundidad).
        .surface(Radius.hero)
    }

    private static var brandGymPhoto: String { BrandPhotos.string(.gym) }
    private static var brandPullupPhoto: String { BrandPhotos.string(.pullupBar) }
    private static var brandDumbbellsPhoto: String { BrandPhotos.string(.dumbbells) }
    /// Lo que guarda Físico: comparación del mismo ángulo, fotos por mes y fotos privadas.
    private struct Perk: Hashable { let symbol: String; let text: String }
    private static let physiquePerks = [
        Perk(symbol: "rectangle.split.2x1", text: "El antes y el ahora, lado a lado"),
        Perk(symbol: "calendar", text: "Tus fotos ordenadas por mes"),
        Perk(symbol: "lock", text: "Privadas: solo las ves tú"),
    ]
    /// Lo que tendrá Fuerza: todo real (gráfica por ejercicio, racha semanal y récords), como la web.
    private static let strengthPerks = [
        Perk(symbol: "chart.line.uptrend.xyaxis", text: "Tu fuerza en cada ejercicio"),
        Perk(symbol: "flame", text: "Tu racha de semanas entrenando"),
        Perk(symbol: "trophy", text: "Tus récords personales"),
    ]

    /// «8 semanas de evolución» entre la foto de antes y la de ahora (`evolutionLabel` en la web).
    static func evolutionLabel(from before: ProgressModel.Photo, to after: ProgressModel.Photo) -> String {
        guard let from = before.date, let to = after.date, before.takenAt != after.takenAt else { return "Tu evolución" }
        let days = Int((abs(to.timeIntervalSince(from)) / 86_400).rounded())
        if days < 14 { return "\(days) \(days == 1 ? "día" : "días") de evolución" }
        return "\(Int((Double(days) / 7).rounded())) semanas de evolución"
    }
    /// Lo que guarda Récords: la mejor marca de cada ejercicio, los nuevos del mes y su fecha.
    private static let recordPerks = [
        Perk(symbol: "trophy", text: "Tu mejor marca de cada ejercicio"),
        Perk(symbol: "sparkles", text: "Los récords nuevos de cada mes"),
        Perk(symbol: "calendar", text: "El día en que rompiste cada uno"),
    ]

    /// Aún sin pareja del mismo ángulo: su último scan en grande (foto real) y cómo conseguir la comparación.
    @ViewBuilder private var compareTeaser: some View {
        if let latest = model.photos.first {
            HStack(alignment: .top, spacing: 16) {
                Button { viewing = latest } label: {
                    Color.clear.frame(width: 112, height: 150)
                        .overlay { RemoteThumb(url: latest.url) { Palette.secondary } }
                        .clipShape(RoundedRectangle(cornerRadius: Radius.media, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ver tu último scan, del \(latest.shortDate)")
                VStack(alignment: .leading, spacing: 0) {
                    Text("Tu último scan").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
                    Text(latest.longDate.isEmpty ? "Sin fecha" : latest.longDate).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted).padding(.top, 4)
                    Text("Compara tu evolución").font(.apHeadline).padding(.top, 12).accessibilityAddTraits(.isHeader)
                    Text("Con otro scan del mismo ángulo verás el antes y el ahora, lado a lado.").font(.apSubhead).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    Button("Hacer un scan") { Haptics.tap(); tab = 3 }
                        .buttonStyle(.pillSecondary).fixedSize().padding(.top, 16)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Sin borde, con la profundidad de las tarjetas (como la web).
            .surface()
        }
    }

    /// Foto grande del «antes/ahora» con su nombre y su fecha debajo (`heroPhoto` en la web).
    private func heroTile(_ p: ProgressModel.Photo, caption: String) -> some View {
        // «12 nov 2026», la fecha corta de la web.
        let date = p.date.map { ProgressCompute.recordDateStyle.format($0).replacingOccurrences(of: ".", with: "") } ?? ""
        return Button { Haptics.tap(); viewing = p } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.aspectRatio(3/4, contentMode: .fit)
                    .overlay { RemoteThumb(url: p.url) { Palette.secondary } }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.media, style: .continuous))
                Text(caption).eyebrow().padding(.top, 10)
                if !date.isEmpty {
                    Text(date).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(caption): foto del \(date)")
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

    // MARK: Récords (como la web: tarjeta «Tu mejor marca» y lista «Tus récords personales»)

    private var records: some View {
        Group {
            if !model.recordsLoaded, model.recordsError != nil {
                retryState(title: "No hemos podido cargar tus récords", message: Self.recordsRetryMessage) {
                    Task { await model.load(userId: session.userId, force: true) }
                }
            } else if !model.recordsLoaded {
                progressLoader("Cargando tus récords")
            } else if model.records.isEmpty {
                recordsEmpty
            } else if let best = model.bestRecord {
                // Una columna en iPhone, iPad y Mac (en la columna de 680), igual que la web.
                VStack(alignment: .leading, spacing: 24) {
                    recordsHero(best).frame(maxWidth: .infinity)
                    recordsStats
                    VStack(alignment: .leading, spacing: 10) {
                        recordsHeader
                        recordsTable
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    /// Tarjeta grande «Tu mejor marca»: foto a sangre del ejercicio y la cifra en Big Shoulders; sin foto,
    /// la tarjeta compacta con la cifra (como `PRsList` en la web). Sin borde, con profundidad.
    @ViewBuilder private func recordsHero(_ best: ProgressModel.Record) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)
        let photo = best.image.flatMap(URL.init(string:))
        Group {
            if let photo {
                // Las imágenes de ejercicio ya no tienen fondo: la figura entera a la derecha (sin
                // recortarla a sangre), con un halo dorado suave detrás, y la cifra a la izquierda.
                ZStack(alignment: .bottomLeading) {
                    Color.clear.frame(maxWidth: .infinity).frame(height: 220)
                    RadialGradient(colors: [Palette.gold.opacity(0.18), .clear], center: .init(x: 0.75, y: 0.45), startRadius: 0, endRadius: 170)
                        .accessibilityHidden(true)
                    // La figura ocupa como mucho el 58 % derecho: la cifra no se pisa con ella.
                    GeometryReader { g in
                        CachedAsyncImage(url: photo) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
                            .frame(width: g.size.width * 0.58, height: g.size.height)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                        .frame(maxWidth: .infinity, maxHeight: 200, alignment: .trailing)
                        .padding(.trailing, 8).padding(.vertical, 10)
                        .frame(maxHeight: .infinity, alignment: .center)
                        .accessibilityHidden(true)
                    LinearGradient(colors: [Palette.card.opacity(0.95), Palette.card.opacity(0.4), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                    recordsHeroText(best, onPhoto: false)
                }
                .clipShape(shape)
            } else {
                recordsHeroText(best, onPhoto: false)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .surface(Radius.hero)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Tu mejor marca: \(best.e1rmText) kg, 1RM estimado en \(best.name)")
    }

    private func recordsHeroText(_ best: ProgressModel.Record, onPhoto: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            // Kicker dorado sin trofeo (rediseño 12-2026), como «SESIÓN DE HOY».
            Text("Tu mejor marca").font(.apFootnote.weight(.semibold))
                .foregroundStyle(Palette.foreground.opacity(0.7))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(best.e1rmText)
                    .font(.figure(size: 64))
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                Text("kg").font(.apTitle3)
                    .foregroundStyle(onPhoto ? Color.white.opacity(0.7) : Palette.muted)
            }
            .foregroundStyle(onPhoto ? Color.white : Palette.foreground)
            Text("1RM estimado en \(best.name)")
                .font(.apSubhead)
                .foregroundStyle(onPhoto ? Color.white.opacity(0.75) : Palette.muted)
                .lineLimit(2)
        }
        .padding(20)
    }

    /// Cifras de los propios récords (como `PRsList` de la web): cuántos, nuevos este mes y el último.
    private var recordsStats: some View {
        let month = String(LocalDate.string().prefix(7))
        let thisMonth = model.records.filter { $0.day.hasPrefix(month) }.count
        let latest = model.records.max { $0.day < $1.day }
        // Profundidad (12-2026): tres tarjetas, como las cifras de Hoy.
        return HStack(spacing: 10) {
            recordStat(String(model.records.count), "Ejercicios con récord").surface(Radius.card)
            recordStat(String(thisMonth), "Nuevos este mes", accent: thisMonth > 0).surface(Radius.card)
            recordStat(latest?.shortDateText ?? "—", "Último récord").surface(Radius.card)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Resumen de tus récords")
    }

    private func recordStat(_ value: String, _ label: String, accent: Bool = false) -> some View {
        VStack(spacing: 6) {
            Text(value).font(.figure(size: 28)).foregroundStyle(accent ? Palette.gold : Palette.foreground)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, 8).padding(.vertical, 16)
    }

    private var recordsHeader: some View {
        // Título de sección como el resto de la app (Title 3), igual que la web.
        Text("Tus récords personales").sectionKicker().accessibilityAddTraits(.isHeader)
            // En escritorio la cabecera abre su columna; en iPhone conserva su aire sobre la lista.
            .padding(.top, isWide ? 0 : 12)
    }

    /// Lista de récords: `LazyVStack` en iPhone (como hasta ahora) y pila normal en la celda de
    /// escritorio, donde el alto debe ser determinista para que el layout no salte.
    private var recordsTable: some View {
        Group {
            if isWide {
                VStack(spacing: 0) { recordsRows }
            } else {
                LazyVStack(spacing: 0) { recordsRows }
            }
        }
        .surface()
    }

    @ViewBuilder private var recordsRows: some View {
        ForEach(Array(model.records.enumerated()), id: \.element.name) { i, pr in
            HStack(spacing: 14) {
                ProgressRecordThumb(url: pr.image, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pr.name).font(.apBody)
                    // Sin fecha (dato raro en el servidor) no se deja una línea vacía.
                    if !pr.dateText.isEmpty {
                        HStack(spacing: 6) {
                            Text(pr.dateText).font(.apFootnote).foregroundStyle(Palette.muted)
                            if pr.day.hasPrefix(String(LocalDate.string().prefix(7))) {
                                Text("Nuevo").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.gold)
                                    .padding(.horizontal, 8).padding(.vertical, 1)
                                    .background(Palette.gold.opacity(0.15), in: Capsule())
                            }
                        }
                    }
                }
                Spacer(minLength: 8)
                // Las cifras nunca se parten: «80 kg × 5» y «1RM ~93 kg» van enteras en su línea (como la web).
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(pr.weightText) kg × \(pr.reps)").font(.apBody.weight(.semibold).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.7).allowsTightening(true)
                    Text("1RM ~\(pr.e1rmText) kg").font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 82) } }
            .accessibilityElement(children: .combine)
        }
    }

}

// MARK: - Visor de fotos

/// Visor a pantalla completa de una foto de «Físico», como Fotos de Apple: deslizar hacia arriba
/// sube la foto y abre debajo la información de ese scan (fecha, cifras y resultados); hacia abajo
/// la esconde y, si ya estaba escondida, cierra el visor. El botón «i» hace lo mismo sin gesto
/// (Mac, VoiceOver). Mismo contenido y textos que `PhotoInfoPanel` en la web (`ProgressPhotos.tsx`).
struct ProgressPhotoViewer: View {
    let photo: ProgressModel.Photo
    var onClose: () -> Void
    @State private var showInfo = false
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
                }
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .task(id: photo.id) { scan = await PhotoScanInfo.load(scanId: photo.scanId) }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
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
            Text("Esta foto no tiene análisis. Las fotos que guarda cada scan muestran aquí sus resultados.")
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
            Text("Scan").sectionKicker()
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
                                .foregroundStyle(Palette.onGold)
                                .frame(width: 24, height: 24)
                                .background(Palette.gold, in: Circle())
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
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Análisis guardado de una foto de scan (`scan_history`), leído al abrir el visor. Nunca vuelve
/// a ejecutar el Scan. Mismos campos que el panel de la web.
struct PhotoScanInfo {
    enum Load { case loading, noScan, failed, loaded(PhotoScanInfo) }

    var physique: Double?
    var potential: Double?
    var bodyFat: Double?
    var headline: String?
    var summary: String?
    var bottleneck: String?
    var improvements: [ScanResult.Improvement]

    var isEmpty: Bool { headline == nil && summary == nil && bottleneck == nil && improvements.isEmpty }

    static func load(scanId: String?) async -> Load {
        guard let scanId else { return .noScan }
        /// Un JSON viejo o raro no tumba la fila: sin resultado legible quedan las cifras de las columnas.
        struct Lossy: Decodable {
            let value: ScanResult?
            init(from decoder: Decoder) throws { value = try? ScanResult(from: decoder) }
        }
        struct Row: Decodable { let physique: Double?; let potential: Double?; let result: Lossy? }
        let rows: [Row]
        do {
            rows = try await Backend.client.from("scan_history")
                .select("physique, potential, result")
                .eq("id", value: scanId)
                .limit(1)
                .execute().value
        } catch {
            return .failed
        }
        guard let row = rows.first else { return .noScan }
        let r = row.result?.value
        func text(_ s: String?) -> String? {
            let t = s?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return t.isEmpty ? nil : t
        }
        return .loaded(PhotoScanInfo(
            physique: row.physique ?? r?.physique,
            potential: row.potential ?? r?.potential,
            bodyFat: r?.body_composition?.body_fat_pct,
            headline: text(r?.headline_diagnosis),
            summary: text(r?.summary),
            bottleneck: text(r?.bottleneck),
            improvements: Array((r?.improvements ?? []).filter { text($0.label) != nil }.prefix(4))))
    }
}

// MARK: - Modelo

/// Estado de la pantalla. Todo lo que se publica ya viene calculado y formateado: la vista no hace trabajo.
@MainActor
final class ProgressModel: ObservableObject {
    struct Weight: Codable { let date: Date; let kg: Double }

    struct Record: Codable {
        let name: String; let weight: Double; let reps: Int; let e1rm: Double
        /// Fecha y cifras ya formateadas al cargar: la lista de récords no formatea al redibujar.
        let dateText: String
        let weightText: String
        let e1rmText: String
        let image: String?
        /// Día del récord («yyyy-MM-dd») para «Nuevos este mes» y «Último récord».
        var day: String = ""
        var shortDateText: String = ""
    }

    struct Photo: Identifiable, Hashable, Codable {
        let id: String; let url: URL?; let takenAt: String
        let date: Date?
        /// Ángulo de la foto (`front`/`back`), deducido de `note` como en la web.
        let angle: String?
        /// Mes y día ya formateados: formatear dentro del `body` cuesta caro al hacer scroll.
        let month: String
        let shortDate: String
        /// «1 de noviembre de 2026»: cabecera del panel de información del visor.
        let longDate: String
        /// Scan que guardó la foto (`scan_history`); `nil` en las fotos subidas a mano.
        let scanId: String?
    }

    /// Fotos agrupadas por mes, en el mismo orden en que llegan del servidor (más recientes primero).
    struct PhotoGroup: Identifiable, Codable {
        let month: String
        var photos: [Photo]
        var id: String { month }
    }

    /// Todo lo que pinta la pantalla, ya calculado. Un único `@Published` → un solo redibujado por fase
    /// (antes cada propiedad publicaba por su cuenta y la vista se rehacía varias veces por carga).
    struct Snapshot: Codable {
        var history: [String: [ExerciseEntry]] = [:]
        /// Nombres del menú «Por ejercicio» ordenados fuera del hilo principal.
        var exerciseNames: [String] = []
        var exerciseImages: [String: String] = [:]
        var records: [Record] = []
        var bestRecord: Record?
        var weights: [Weight] = []

        var photos: [Photo] = []
        var photoGroups: [PhotoGroup] = []
        /// Fotos de un mismo ángulo para el «antes/después» (más recientes primero). Como en la web,
        /// no se compara una foto de frente con una de espalda: eso no dice nada del progreso.
        var comparison: [Photo] = []

        /// Marca de tiempo de cada fase: `nil` = todavía no cargada (se muestra esqueleto).
        var detailsAt: Date?
        var photosAt: Date?
        /// Fallo de red de cada fase. Sin esto, un `try?` convertía «sin conexión» en «0 kg» o en
        /// un esqueleto que no terminaba nunca; ahora se distingue error de vacío donde importa.
        var detailsError: String?
        var recordsError: String?
        var photosError: String?
    }

    @Published private(set) var snapshot = Snapshot()

    // MARK: Accesos de solo lectura que usa la vista

    var history: [String: [ExerciseEntry]] { snapshot.history }
    var exerciseNames: [String] { snapshot.exerciseNames }
    var exerciseImages: [String: String] { snapshot.exerciseImages }
    var records: [Record] { snapshot.records }
    var bestRecord: Record? { snapshot.bestRecord }
    var weights: [Weight] { snapshot.weights }
    var photos: [Photo] { snapshot.photos }
    var photoGroups: [PhotoGroup] { snapshot.photoGroups }
    var comparison: [Photo] { snapshot.comparison }

    var detailsError: String? { snapshot.detailsError }
    var recordsError: String? { snapshot.recordsError }
    var photosError: String? { snapshot.photosError }

    /// Fases ya disponibles en pantalla (para elegir entre esqueleto y contenido).
    var detailsLoaded: Bool { snapshot.detailsAt != nil }
    var recordsLoaded: Bool { snapshot.detailsAt != nil }
    var photosLoaded: Bool { snapshot.photosAt != nil }

    // MARK: Estado interno

    private var currentUserId: UUID?
    /// Se incrementa al cambiar de cuenta: una carga antigua no puede publicar encima de la nueva.
    private var generation = 0
    private var loadTask: Task<Void, Never>?
    private var photosFetching = false

    /// Caché en memoria compartida entre visitas. `ProgressScreen` se recrea al cambiar de pestaña,
    /// así que la caché vive en el tipo y no en la instancia del modelo.
    private static var cache: [UUID: Snapshot] = [:]
    private static var cacheOrder: [UUID] = []
    private static let cacheLimit = 3

    // MARK: Carga

    /// Carga inicial o al volver a la pestaña. Con caché pinta al instante; el refresco va aparte.
    func load(userId: UUID?, force: Bool = false) async {
        guard let userId else {
            apply { shot in
                shot.detailsError = "Inicia sesión para ver tu progreso."
                shot.recordsError = "Inicia sesión para ver tu progreso."
                shot.photosError = "Inicia sesión para ver tu progreso."
            }
            return
        }
        prepare(userId: userId)
        let gen = generation

        if force {
            // Pull-to-refresh / «Actualizar»: se espera para que el indicador dure lo que la descarga.
            loadTask?.cancel()
            loadTask = nil
            await refresh(userId: userId, gen: gen)
            return
        }

        // Datos recién traídos: volver a la pestaña no vuelve a pedir red.
        if let at = snapshot.detailsAt, Date().timeIntervalSince(at) < 20 { return }
        // Con datos en pantalla el refresco no bloquea la vista ni muestra esqueletos.
        // Si hay un loadTask vivo pero los datos no llegaron todavía, se cancela y relanza:
        // puede que esa tarea quedara colgada por un isStale que no limpió loadTask.
        if snapshot.detailsAt == nil {
            loadTask?.cancel()
            loadTask = nil
        }
        startBackgroundRefresh(userId: userId, gen: gen)
        // «Físico» se prepara en segundo plano (filas, firmas y primeras miniaturas): cambiar a esa
        // pestaña no dispara ninguna carga.
        // También si las firmas guardadas tienen más de 45 min (caducan): se vuelven a pedir.
        if snapshot.photosAt.map({ Date().timeIntervalSince($0) > 45 * 60 }) ?? true { startPhotoPrefetch(userId: userId) }
    }

    /// Fotos de progreso: filas + una URL firmada por foto. Se precargan en segundo plano al cargar
    /// la pantalla (y de nuevo al abrir «Físico» si la precarga falló), para que el cambio de pestaña
    /// no dispare ninguna carga.
    func loadPhotos(userId: UUID?, force: Bool = false) async {
        guard let userId else {
            apply { $0.photosError = "Inicia sesión para ver tus fotos de progreso." }
            return
        }
        prepare(userId: userId)
        let gen = generation

        // Las URL firmadas caducan a la hora: se renuevan como mucho cada 45 min.
        if !force, let at = snapshot.photosAt, Date().timeIntervalSince(at) < 45 * 60 { return }
        if photosFetching { return }
        photosFetching = true
        defer { photosFetching = false }
        // Al reintentar se vuelve al esqueleto para que el botón responda.
        if snapshot.photosError != nil { apply { $0.photosError = nil } }

        guard let rows = await Self.photoRows(userId: userId) else {
            guard !isStale(gen) else { return }
            // Sin conexión: se avisa en «Físico» en vez de dejar el esqueleto para siempre.
            if snapshot.photosAt == nil { apply { $0.photosError = Self.offlineMessage } }
            return
        }
        // El bucket es privado: se firman las rutas y también las URLs antiguas de ese bucket
        // (antes se guardaban URLs públicas que no abren; la web ya las firmaba).
        let paths = Array(Set(rows.compactMap { ProgressCompute.storagePath($0.photo_url) }))
        let signed = await Self.signedURLs(paths: paths)
        guard !isStale(gen) else { return }
        let built = await Task.detached(priority: .utility) {
            ProgressCompute.photos(rows: rows, signed: signed)
        }.value
        guard !isStale(gen) else { return }

        apply { shot in
            shot.photos = built.photos
            shot.photoGroups = built.groups
            shot.comparison = built.comparison
            shot.photosAt = Date()
            shot.photosError = nil
        }
        persist(userId)
        // Las miniaturas de la primera pantalla de la rejilla ya quedan en memoria.
        prefetchPhotoThumbnails(built.photos, first: [built.comparison.last, built.comparison.first].compactMap { $0 })
    }

    /// Precarga de «Físico» en segundo plano (no bloquea ni dispara cargas al cambiar de pestaña).
    private func startPhotoPrefetch(userId: UUID) {
        guard !photosFetching else { return }
        Task { await loadPhotos(userId: userId) }
    }

    /// Miniaturas de las fotos que caben en la primera pantalla (rejilla de 3 columnas).
    /// Antes y Ahora van primero (la foto más antigua no está entre las primeras de la rejilla, y
    /// antes salía gris unos segundos); todas se piden a la vez, no una detrás de otra.
    private func prefetchPhotoThumbnails(_ photos: [Photo], first: [Photo] = []) {
        var seen = Set<URL>()
        let urls = (first + Array(photos.prefix(9))).compactMap(\.url).filter { seen.insert($0).inserted }
        guard !urls.isEmpty else { return }
        Task {
            await withTaskGroup(of: Void.self) { group in
                for url in urls { group.addTask { _ = await ThumbnailCache.shared.load(url, maxSide: photoThumbSide) } }
            }
        }
    }

    /// Cambio de cuenta: se descarta lo anterior, se cancela lo que estuviera en vuelo y se
    /// restaura la caché del usuario nuevo (si existe).
    private func prepare(userId: UUID) {
        guard currentUserId != userId else { return }
        currentUserId = userId
        generation &+= 1
        loadTask?.cancel()
        loadTask = nil
        photosFetching = false
        // Memoria → disco → vacío. Así Progreso también abre sin conexión con lo último que se
        // descargó (antes solo vivía en memoria y sin red se quedaba en el aviso de error).
        snapshot = Self.cache[userId] ?? Snapshots.load(Snapshot.self, Self.cacheKey(userId)) ?? Snapshot()
    }

    /// Copia de la pantalla para abrir sin red. Se guarda tras cada fase y no bloquea la UI.
    private nonisolated static func cacheKey(_ id: UUID) -> String { "progress|\(id.uuidString.lowercased())" }

    private func persist(_ userId: UUID) {
        let shot = snapshot
        Task.detached(priority: .utility) {
            Snapshots.save(shot, Self.cacheKey(userId))
        }
    }

    private func startBackgroundRefresh(userId: UUID, gen: Int) {
        guard loadTask == nil || loadTask?.isCancelled == true else { return }
        loadTask = Task { [weak self] in
            guard let self else { return }
            await self.refresh(userId: userId, gen: gen)
            self.loadTask = nil   // siempre, aunque isStale cortó la carga
        }
    }

    private func isStale(_ gen: Int) -> Bool { gen != generation || Task.isCancelled }

    // MARK: Fases de carga

    private func refresh(userId: UUID, gen: Int) async {
        // Al reintentar se vuelve al esqueleto: el error deja de mostrarse en cuanto hay petición.
        if snapshot.detailsError != nil || snapshot.recordsError != nil {
            apply { shot in
                shot.detailsError = nil
                shot.recordsError = nil
            }
        }

        // «Por ejercicio», Récords y peso corporal: las tres consultas son independientes y van en paralelo.
        async let allFetch = Self.allLogs(userId: userId)
        async let recordsFetch = Self.recordRows(userId: userId)
        async let weightsFetch = Self.weightRows(userId: userId)
        let (allLogs, recordRows, weightRows) = await (allFetch, recordsFetch, weightsFetch)
        guard !isStale(gen) else { return }

        // Si falló la red, «Por ejercicio» y «Récords» se quedaban en esqueleto para siempre.
        guard let allLogs, let recordRows else {
            if snapshot.detailsAt == nil {
                apply { shot in
                    shot.detailsError = Self.offlineMessage
                    shot.recordsError = Self.offlineMessage
                }
            }
            return
        }

        let detail = await Task.detached(priority: .utility) {
            ProgressCompute.detail(allLogs: allLogs, recordRows: recordRows, weightRows: weightRows ?? [])
        }.value
        guard !isStale(gen) else { return }

        // Una sola consulta de imágenes para el historial y los récords (antes eran dos).
        var images: [String: String] = [:]
        let imageNames = Array(Set(detail.historyNames).union(detail.recordNames))
        if !imageNames.isEmpty { images = await Self.exerciseImages(names: imageNames) }
        guard !isStale(gen) else { return }

        let records = await Task.detached(priority: .utility) {
            ProgressCompute.records(rows: recordRows, images: images)
        }.value
        guard !isStale(gen) else { return }

        apply { shot in
            shot.history = detail.history
            shot.exerciseNames = detail.exerciseNames
            shot.exerciseImages = images
            shot.records = records
            shot.bestRecord = records.max { $0.e1rm < $1.e1rm }
            shot.weights = detail.weights
            shot.detailsAt = Date()
            shot.detailsError = nil
            shot.recordsError = nil
        }
        persist(userId)

        // Con «Por ejercicio» y Récords ya publicados se prepara «Físico» en segundo plano.
        // También si las firmas guardadas tienen más de 45 min (caducan): se vuelven a pedir.
        if snapshot.photosAt.map({ Date().timeIntervalSince($0) > 45 * 60 }) ?? true { startPhotoPrefetch(userId: userId) }
    }

    // MARK: Publicación y caché

    /// Fotos nuevas (p. ej. después de un scan): se descarta la marca de la caché estática para que
    /// la próxima vista de «Físico» vuelva a pedirlas en vez de esperar 45 minutos.
    static func invalidatePhotoCache(userId: UUID) {
        guard var shot = cache[userId] else { return }
        shot.photosAt = nil
        shot.photosError = nil
        cache[userId] = shot
    }

    /// Un scan nuevo hecho dentro de esta misma pantalla: «Físico» se refresca solo.
    func invalidatePhotos() {
        apply { shot in
            shot.photosAt = nil
            shot.photosError = nil
        }
        if let userId = currentUserId { Task { await loadPhotos(userId: userId, force: true) } }
    }

    /// Aplica un cambio sobre la instantánea actual y la publica una sola vez.
    private func apply(_ change: (inout Snapshot) -> Void) {
        var shot = snapshot
        change(&shot)
        snapshot = shot
        Self.store(shot, for: currentUserId)
    }

    private static func store(_ snapshot: Snapshot, for userId: UUID?) {
        guard let userId else { return }
        cache[userId] = snapshot
        cacheOrder.removeAll { $0 == userId }
        cacheOrder.append(userId)
        while cacheOrder.count > cacheLimit {
            cache.removeValue(forKey: cacheOrder.removeFirst())
        }
    }

    // MARK: Consultas (red y decodificación fuera del hilo principal)

    /// Texto común de error de red. Las consultas devuelven `nil` al fallar (no `[]`): así la pantalla
    /// puede distinguir «sin conexión» de «de verdad no hay datos».
    static let offlineMessage = "Revisa tu conexión y vuelve a intentarlo. Tus datos siguen guardados."

    private nonisolated static func allLogs(userId: UUID) async -> [ProgressCompute.AllLog]? {
        let rows: [ProgressCompute.AllLog]? = try? await Backend.client.from("workout_logs")
            .select("exercise_name, sets_completed, logged_at")
            .eq("user_id", value: userId)
            .order("logged_at", ascending: true)
            .limit(2000).execute().value
        return rows
    }

    private nonisolated static func recordRows(userId: UUID) async -> [ProgressCompute.RecordRow]? {
        let rows: [ProgressCompute.RecordRow]? = try? await Backend.client.from("personal_records")
            .select("exercise_name, weight, reps, estimated_1rm, achieved_at")
            .eq("user_id", value: userId)
            .order("estimated_1rm", ascending: false)
            .limit(50).execute().value
        return rows
    }

    private nonisolated static func weightRows(userId: UUID) async -> [ProgressCompute.WeightRow]? {
        let rows: [ProgressCompute.WeightRow]? = try? await Backend.client.from("weight_logs")
            .select("weight, logged_at")
            .eq("user_id", value: userId)
            .order("logged_at", ascending: true)
            .limit(120).execute().value
        return rows
    }

    private nonisolated static func exerciseImages(names: [String]) async -> [String: String] {
        struct Row: Decodable { let name: String; let image_url: String? }
        guard !names.isEmpty else { return [:] }
        let rows: [Row] = (try? await Backend.client.from("exercises")
            .select("name, image_url")
            .in("name", values: names)
            .execute().value) ?? []
        var images: [String: String] = [:]
        images.reserveCapacity(rows.count)
        for row in rows {
            if let url = row.image_url, images[row.name] == nil { images[row.name] = url }
        }
        return images
    }

    private nonisolated static func photoRows(userId: UUID) async -> [ProgressCompute.PhotoRow]? {
        let rows: [ProgressCompute.PhotoRow]? = try? await Backend.client.from("progress_photos")
            .select("id, photo_url, taken_at, created_at, note, scan_history_id")
            .eq("user_id", value: userId)
            .order("taken_at", ascending: false)
            .order("created_at", ascending: false)
            .execute().value
        return rows
    }

    /// Firma las rutas de las fotos con concurrencia limitada (6 a la vez): en serie eran
    /// una ida y vuelta al servidor por cada foto.
    private nonisolated static func signedURLs(paths: [String]) async -> [String: URL] {
        guard !paths.isEmpty else { return [:] }
        let limit = 6
        var result: [String: URL] = [:]
        result.reserveCapacity(paths.count)
        await withTaskGroup(of: (String, URL?).self) { group in
            var pending = paths.makeIterator()
            for _ in 0..<min(limit, paths.count) {
                guard let path = pending.next() else { break }
                group.addTask { (path, await signedURL(path: path)) }
            }
            while let (path, url) = await group.next() {
                if let url { result[path] = url }
                if let path = pending.next() { group.addTask { (path, await signedURL(path: path)) } }
            }
        }
        return result
    }

    private nonisolated static func signedURL(path: String) async -> URL? {
        // 6 h: muy por encima de los 45 min tras los que se vuelven a firmar.
        try? await Backend.client.storage.from("progress-photos").createSignedURL(path: path, expiresIn: 6 * 3600)
    }
}

// MARK: - Cálculos puros (fuera del MainActor)

/// Nada de este enum toca estado observable: se ejecuta con `Task.detached` y devuelve
/// estructuras ya listas para pintar (incluidos los textos con fecha formateada).
private enum ProgressCompute {
    /// Ruta dentro de `progress-photos` de lo que guarda `photo_url`: la propia ruta, o la URL
    /// (pública o firmada) de ese bucket. Cualquier otra URL externa → nil (se usa tal cual).
    static func storagePath(_ value: String) -> String? {
        guard value.hasPrefix("http") else { return value.isEmpty ? nil : value }
        guard let r = value.range(of: "/progress-photos/") else { return nil }
        let path = String(value[r.upperBound...]).components(separatedBy: "?")[0]
        return path.removingPercentEncoding ?? path
    }

    // Formateadores compartidos: crear `DateFormatter` por elemento (o por semana) era una de las
    // causas de la lentitud. Son inmutables y se reutilizan en todas las cargas.
    static let ymd: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let dayMonthStyle: Date.FormatStyle = .dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_ES"))
    static let recordDateStyle: Date.FormatStyle = .dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es_ES"))
    static let monthYearStyle: Date.FormatStyle = .dateTime.month(.wide).year().locale(Locale(identifier: "es_ES"))
    static let longDateStyle: Date.FormatStyle = .dateTime.day().month(.wide).year().locale(Locale(identifier: "es_ES"))

    // MARK: Filas de Supabase

    /// Las series se decodifican de forma tolerante: una fila con forma rara no invalida todo el lote.
    struct AllLog: Decodable {
        let exercise_name: String
        let sets_completed: [SetLog]?
        let logged_at: String
        enum CodingKeys: String, CodingKey { case exercise_name, sets_completed, logged_at }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            exercise_name = try c.decode(String.self, forKey: .exercise_name)
            logged_at = try c.decode(String.self, forKey: .logged_at)
            sets_completed = try? c.decode([SetLog].self, forKey: .sets_completed)
        }
    }

    struct RecordRow: Decodable {
        let exercise_name: String
        let weight: Double?
        let reps: Int?
        let estimated_1rm: Double?
        let achieved_at: String?
    }

    struct WeightRow: Decodable { let weight: Double?; let logged_at: String? }

    struct PhotoRow: Decodable {
        let id: String
        let photo_url: String
        let taken_at: String?
        let created_at: String
        /// «Scan · frente» / «Scan · espalda»: de aquí sale el ángulo de la foto.
        let note: String?
        let scan_history_id: String?
    }

    // MARK: Resultados

    struct Detail {
        var history: [String: [ExerciseEntry]] = [:]
        var exerciseNames: [String] = []
        var historyNames: [String] = []
        var recordNames: [String] = []
        var weights: [ProgressModel.Weight] = []
    }

    struct Photos {
        var photos: [ProgressModel.Photo] = []
        var groups: [ProgressModel.PhotoGroup] = []
        var comparison: [ProgressModel.Photo] = []
    }

    // MARK: Utilidades

    /// Volumen de un registro: solo series hechas, sin calentamiento (como `volume` de la web).
    static func volume(_ sets: [SetLog]?) -> Double {
        var total = 0.0
        for s in sets ?? [] where s.done && s.isWarmup != true {
            let load = Double(s.weight.replacingOccurrences(of: ",", with: ".")) ?? 0
            // Un peso ilegible o no finito no debe envenenar la suma (o romper el `Int(...)` de
            // «kg levantados»): se ignora la serie.
            guard load.isFinite, load > 0, s.reps > 0 else { continue }
            total += Double(s.reps) * load
        }
        return total.isFinite ? total : 0
    }

    /// «6 oct» (sin puntos), el mismo texto de semana y de sesión que antes.
    static func dayLabel(_ date: Date) -> String {
        dayMonthStyle.format(date).replacingOccurrences(of: ".", with: "")
    }

    /// «28 oct», para la cifra «Último récord».
    static func recordShortDate(_ raw: String) -> String {
        guard !raw.isEmpty, let date = ymd.date(from: String(raw.prefix(10))) else { return "" }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_ES")))
    }

    static func recordDate(_ raw: String) -> String {
        guard !raw.isEmpty, let date = ymd.date(from: String(raw.prefix(10))) else { return "" }
        return recordDateStyle.format(date)
    }

    // MARK: Historial, récords y peso

    static func detail(allLogs: [AllLog], recordRows: [RecordRow], weightRows: [WeightRow]) -> Detail {
        var result = Detail()

        // Historial por ejercicio como `buildExerciseHistory` de la web: una entrada por día.
        var byDay: [String: [String: ExerciseEntry]] = [:]
        for log in allLogs {
            let dayKey = String(log.logged_at.prefix(10))
            guard let date = ymd.date(from: dayKey) else { continue }
            let sets = (log.sets_completed ?? []).filter { $0.done && $0.isWarmup != true && $0.reps > 0 }
            guard !sets.isEmpty else { continue }
            let weighted = sets.compactMap { set -> (Double, Int)? in
                guard let kg = Double(set.weight.replacingOccurrences(of: ",", with: ".")), kg.isFinite, kg > 0 else { return nil }
                return (kg, set.reps)
            }
            let bestSet = weighted.max { $0.0 * (1 + Double($0.1) / 30) < $1.0 * (1 + Double($1.1) / 30) }
            let e1rm = bestSet.map { (($0.0 * (1 + Double($0.1) / 30)) * 10).rounded() / 10 }
            var entry = byDay[log.exercise_name]?[dayKey]
                ?? ExerciseEntry(date: date, label: dayLabel(date), volumeKg: 0, reps: 0, loadedSets: 0, best1Rm: nil)
            entry.volumeKg += weighted.reduce(0) { $0 + $1.0 * Double($1.1) }
            entry.reps += sets.reduce(0) { $0 + $1.reps }
            entry.loadedSets += weighted.count
            if let value = e1rm, let bestSet, value > (entry.best1Rm ?? 0) {
                entry.best1Rm = value
                entry.bestKg = bestSet.0
                entry.bestReps = bestSet.1
            }
            byDay[log.exercise_name, default: [:]][dayKey] = entry
        }
        result.history = byDay.mapValues { $0.values.sorted { $0.date < $1.date } }
        result.historyNames = Array(result.history.keys)
        // Orden del menú «Por ejercicio»: más sesiones primero y, a igualdad, por nombre.
        result.exerciseNames = result.history.keys.sorted {
            (result.history[$0]?.count ?? 0, $1) > (result.history[$1]?.count ?? 0, $0)
        }

        // Nombres de récords: el mejor de cada ejercicio, en el orden del servidor.
        var seen = Set<String>()
        result.recordNames = recordRows.filter { row in
            guard (row.weight ?? 0) > 0 else { return false }
            return seen.insert(row.exercise_name).inserted
        }.map(\.exercise_name)

        // Peso corporal: misma consulta en paralelo, sin alargar la primera fase.
        result.weights = weightRows.compactMap { row in
            guard let kg = row.weight,
                  let date = ymd.date(from: String((row.logged_at ?? "").prefix(10))) else { return nil }
            return ProgressModel.Weight(date: date, kg: kg)
        }
        return result
    }

    static func records(rows: [RecordRow], images: [String: String]) -> [ProgressModel.Record] {
        var seen = Set<String>()
        let best = rows.filter { seen.insert($0.exercise_name).inserted }
        return best.compactMap { row in
            guard let weight = row.weight, weight > 0 else { return nil }
            let reps = row.reps ?? 1
            guard reps > 0 else { return nil }
            let e1rm = row.estimated_1rm ?? weight * (1 + Double(reps) / 30)
            return ProgressModel.Record(
                name: row.exercise_name,
                weight: weight,
                reps: reps,
                e1rm: e1rm,
                dateText: recordDate(row.achieved_at ?? ""),
                weightText: Progression.kgText(weight),
                e1rmText: Progression.kgText(e1rm),
                image: images[row.exercise_name],
                day: String((row.achieved_at ?? "").prefix(10)),
                shortDateText: recordShortDate(row.achieved_at ?? ""))
        }
    }

    // MARK: Fase 3 · Fotos

    static func photos(rows: [PhotoRow], signed: [String: URL]) -> Photos {
        var result = Photos()
        result.photos.reserveCapacity(rows.count)
        for row in rows {
            let takenAt = row.taken_at ?? row.created_at
            let date = ymd.date(from: String(takenAt.prefix(10)))
            let url = storagePath(row.photo_url).flatMap { signed[$0] } ?? (row.photo_url.hasPrefix("http") ? URL(string: row.photo_url) : nil)
            result.photos.append(ProgressModel.Photo(
                id: row.id,
                url: url,
                takenAt: takenAt,
                date: date,
                angle: angle(row.note),
                month: date.map { monthYearStyle.format($0).progressCapitalizedFirst } ?? "",
                shortDate: date.map { dayMonthStyle.format($0).replacingOccurrences(of: ".", with: "") } ?? "",
                longDate: date.map { longDateStyle.format($0) } ?? "",
                scanId: row.scan_history_id))
        }
        // Agrupación por mes en el mismo orden de llegada (la vista ya no filtra en cada redibujado).
        var index: [String: Int] = [:]
        for photo in result.photos {
            if let position = index[photo.month] {
                result.groups[position].photos.append(photo)
            } else {
                index[photo.month] = result.groups.count
                result.groups.append(ProgressModel.PhotoGroup(month: photo.month, photos: [photo]))
            }
        }
        // «Antes/Después» con el mismo ángulo (igual que `ProgressPhotos.tsx`): con dos de frente se
        // comparan esas; si no, dos de espalda. Mezclar ángulos no muestra progreso real.
        let fronts = result.photos.filter { $0.angle == "front" }
        let backs = result.photos.filter { $0.angle == "back" }
        result.comparison = fronts.count >= 2 ? fronts : (backs.count >= 2 ? backs : [])
        return result
    }

    /// Ángulo según `note` (mismo criterio que la web: espalda/dorsal/back y frente/pecho/front).
    static func angle(_ note: String?) -> String? {
        let text = (note ?? "").lowercased()
        if text.contains("espalda") || text.contains("dorsal") || text.contains("back") { return "back" }
        if text.contains("frente") || text.contains("pecho") || text.contains("front") { return "front" }
        return nil
    }
}

// MARK: - Gráfica «Por ejercicio»

struct ExerciseEntry: Hashable, Codable {
    let date: Date; let label: String; var volumeKg: Double; var reps: Int; var loadedSets: Int; var best1Rm: Double?
    /// Mejor serie del día (por 1RM estimado), como `bestSetLabel` de la web: kg y reps.
    var bestKg: Double? = nil
    var bestReps: Int? = nil
}

/// «Por ejercicio» de `WorkoutProgress.tsx` + `ExerciseProgressChart.tsx`: portada con la foto del ejercicio
/// (tocable para cambiar) y la gráfica con 1RM / Volumen / Reps.
struct ExerciseProgressSection: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let history: [String: [ExerciseEntry]]
    let images: [String: String]
    /// Nombres ya ordenados por el modelo (fuera del hilo principal): la vista no reordena en cada dibujado.
    let names: [String]
    @State private var selected = ""
    @State private var metric = 0

    private func value(_ e: ExerciseEntry) -> Double? {
        switch metric { case 1: e.loadedSets > 0 ? e.volumeKg.rounded() : nil; default: Double(e.reps) }
    }
    /// Cifras con coma decimal y punto de miles («82,5», «2.366»), como `fmt` en la web.
    private func r(_ v: Double) -> String {
        abs(v) >= 1000 ? NumberText.grouped(v) : NumberText.decimal(v, digits: (v * 10).rounded().truncatingRemainder(dividingBy: 10) == 0 ? 0 : 1)
    }

    var body: some View {
        // Si el ejercicio elegido desaparece de los datos (borrado, otra cuenta…), no se queda
        // seleccionado uno que ya no existe: se cae al primero de la lista.
        let name = names.contains(selected) ? selected : (names.first ?? "")
        let entries = history[name] ?? []
        VStack(alignment: .leading, spacing: 12) {
            // Ejercicio principal: foto (o su huella), mejor marca (la serie de más 1RM) y su subida, con la gráfica en la misma tarjeta.
            // El selector de ejercicio (el `Menu` de la cabecera) es la única forma de cambiar de
            // ejercicio: sin lista de «otros ejercicios» debajo.
            VStack(alignment: .leading, spacing: 16) {
                Menu {
                    Picker("Ejercicio", selection: Binding(get: { name }, set: { Haptics.selection(); selected = $0 })) {
                        ForEach(names, id: \.self) { n in Text("\(n) · \(Self.sessions(history[n]?.count ?? 0))").tag(n) }
                    }
                } label: { header(name, entries) }
                .menuStyle(.button).buttonStyle(.plain)
                .accessibilityLabel("Cambiar de ejercicio")
                .accessibilityValue(name)
                chart(name, entries)
                statsRow(entries)
            }
            // Profundidad (12-2026): el ejercicio, su cifra y la gráfica en una tarjeta.
            .padding(16)
            .surface(Radius.card)
        }
    }

    /// «1 sesión» / «12 sesiones».
    static func sessions(_ n: Int) -> String { "\(n) \(n == 1 ? "sesión" : "sesiones")" }

    /// Récord del ejercicio y su subida en kg desde la primera sesión con peso (`exerciseRecord` de la web).
    static func record(_ entries: [ExerciseEntry]) -> (label: String?, gain: Double?) {
        let sorted = entries.sorted { $0.date < $1.date }
        let weighted = sorted.filter { $0.best1Rm != nil && $0.bestKg != nil }
        guard let first = weighted.first,
              let best = weighted.max(by: { ($0.best1Rm ?? 0) < ($1.best1Rm ?? 0) }) else { return (nil, nil) }
        // Mismo empate que la web: ante igual 1RM gana el primero.
        let top = weighted.first { $0.best1Rm == best.best1Rm } ?? best
        let kg = top.bestKg ?? 0
        let label = "\(kg.rounded() == kg ? String(Int(kg)) : String(kg).replacingOccurrences(of: ".", with: ",")) kg × \(top.bestReps ?? 0)"
        let gain = ((kg - (first.bestKg ?? 0)) * 10).rounded() / 10
        return (label, top != first && gain > 0 ? gain : nil)
    }

    /// Subida de la mejor serie desde la primera sesión, en dorado (como las mejoras del resumen del
    /// entreno); nada si no ha subido. Es `GainChip` en la web.
    @ViewBuilder private func gainChip(_ gain: Double?) -> some View {
        if let gain {
            Label("+\(r(gain)) kg", systemImage: "arrow.up")
                .font(.apFootnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(Palette.gold)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Palette.gold.opacity(0.15), in: Capsule())
                .fixedSize()
                .accessibilityLabel("+\(r(gain)) kg desde tu primera sesión")
        }
    }

    /// Pie de la tarjeta: 1RM estimado (la mejor marca de siempre) y la última sesión, como la web.
    @ViewBuilder private func statsRow(_ entries: [ExerciseEntry]) -> some View {
        if let e1rm = entries.compactMap(\.best1Rm).max(), let last = entries.last {
            HStack(spacing: 0) {
                statCell("1RM estimado", "\(r(e1rm)) kg")
                    .padding(.trailing, 12)
                Rectangle().fill(Palette.separator).frame(width: 1)
                statCell("Última sesión", last.label)
                    .padding(.leading, 12)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }
        }
    }

    private func statCell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).eyebrow().lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(.figure(size: 24)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Foto del ejercicio o, sin ella, su huella de movimiento (nunca un cuadro vacío), como `ExerciseThumb` en la web.
    private func photo(_ name: String, size: CGFloat) -> some View {
        // Con su URL como identidad: nunca se queda la foto del ejercicio anterior.
        ExerciseThumb(url: images[name], size: size, name: name, moves: false)
            .id(images[name] ?? name)
            .accessibilityHidden(true)
    }

    private func header(_ name: String, _ entries: [ExerciseEntry]) -> some View {
        let best = Self.record(entries)
        return HStack(alignment: .top, spacing: 14) {
            photo(name, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top, spacing: 8) {
                    Text(name).font(.heading(24, relativeTo: .title2)).foregroundStyle(Palette.foreground).lineLimit(2)
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.up.chevron.down").font(.inter(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
                }
                if let label = best.label {
                    Text("Mejor marca").eyebrow().padding(.top, 4)
                    // La cifra en Big Shoulders y nunca partida; la subida baja entera si no cabe (como la web).
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center, spacing: 10) { bestFigure(label); gainChip(best.gain) }
                        VStack(alignment: .leading, spacing: 6) { bestFigure(label); gainChip(best.gain) }
                    }
                    .padding(.top, 2)
                } else {
                    // Sin peso no hay marca que enseñar: se dice cuántas sesiones lleva, sin guiones.
                    Text("\(entries.count) \(entries.count == 1 ? "sesión registrada" : "sesiones registradas")")
                        .font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted).padding(.top, 2)
                }
            }
        }
        .contentShape(Rectangle())
    }

    private func bestFigure(_ label: String) -> some View {
        Text(label).font(.inter(size: 22, weight: .semibold)).monospacedDigit().foregroundStyle(Palette.foreground)
            .lineLimit(1).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func chart(_ name: String, _ history: [ExerciseEntry]) -> some View {
        let data = Array(history.suffix(16))
        let values = data.compactMap(value)
        let latest = history.last.flatMap(value)
        let first = values.first
        let best = values.max()
        let change = (latest != nil && (first ?? 0) > 0) ? (latest! - first!) / first! * 100 : nil
        let unit = metric == 0 ? "reps" : "kg"
        let hasLine = values.count > 1
        let sessions = Self.sessions(history.count)
        // El último punto con dato se resalta (halo dorado), como en la web.
        let lastIndex = data.indices.last { value(data[$0]) != nil }
        VStack(alignment: .leading, spacing: 12) {
            // Sin series con peso no se pinta «— kg»: ya lo explica el aviso de abajo.
            if !values.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    // Cifra protagonista en Big Shoulders, con coma decimal y la unidad que nunca se separa.
                    (Text(latest.map(r) ?? "—").font(.figure(size: 40)) + Text(" \(unit)").font(.apSubhead).foregroundColor(Palette.muted))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .snappy, value: metric)
                    HStack(spacing: 0) {
                        if hasLine, let change {
                            Text("\(change > 0 ? "+" : "")\(r(change)) %").fontWeight(change > 0 ? .semibold : .medium)
                                .foregroundStyle(change > 0 ? Palette.gold : Palette.muted)
                            Text(" · ")
                        }
                        if hasLine, let best { Text("Máximo \(r(best)) \(unit) · ") }
                        Text(sessions)
                    }
                    .font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Selector en su propia fila, como la web: «Volumen» ya no se parte en dos líneas.
            // Minimalismo (rediseño 12-2026): sin series con peso no hay volumen que elegir.
            if history.contains(where: { $0.loadedSets > 0 }) {
                SegmentedPill(options: ["Reps", "Volumen"], selection: $metric)
            }
            if hasLine {
                let lo = values.min() ?? 0, pad = max(1, ((best ?? 0) - lo) * 0.15)
                // Línea dorada sobre un degradado, rejilla tenue, solo la primera y la última fecha y el
                // último punto resaltado (como la web).
                Chart {
                    ForEach(Array(data.enumerated()), id: \.offset) { i, e in
                        if let v = value(e) {
                            AreaMark(x: .value("Sesión", i), yStart: .value("Base", lo - pad), yEnd: .value(unit, v))
                                .foregroundStyle(LinearGradient(colors: [Palette.gold.opacity(0.14), Palette.gold.opacity(0)], startPoint: .top, endPoint: .bottom))
                                .interpolationMethod(.monotone)
                            LineMark(x: .value("Sesión", i), y: .value(unit, v))
                                .foregroundStyle(Palette.gold).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round)).interpolationMethod(.monotone)
                            // Un punto por sesión (rediseño 12-2026): se lee como datos, no como una mancha.
                            PointMark(x: .value("Sesión", i), y: .value(unit, v))
                                .foregroundStyle(Palette.gold).symbolSize(22)
                        }
                    }
                    if let lastIndex, let v = value(data[lastIndex]) {
                        PointMark(x: .value("Sesión", lastIndex), y: .value(unit, v))
                            .symbolSize(260).foregroundStyle(Palette.gold.opacity(0.2))
                        PointMark(x: .value("Sesión", lastIndex), y: .value(unit, v))
                            .symbolSize(70).foregroundStyle(Palette.gold)
                    }
                }
                .chartYScale(domain: (lo - pad)...((best ?? 1) + pad))
                .chartXAxis {
                    AxisMarks(values: [0, data.count - 1]) { v in
                        // La primera fecha alineada al borde izquierdo y la última al derecho: nunca se cortan (como la web).
                        let i = v.as(Int.self) ?? 0
                        AxisValueLabel(anchor: i == 0 ? .topLeading : .topTrailing) { if data.indices.contains(i) { Text(data[i].label) } }
                            .font(.inter(.caption)).foregroundStyle(Palette.muted)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { v in
                        AxisGridLine().foregroundStyle(Palette.foreground.opacity(0.07))
                        AxisValueLabel { if let n = v.as(Double.self) { Text(r(n)) } }
                            .font(.inter(.caption)).foregroundStyle(Palette.muted)
                    }
                }
                .frame(height: 256)
                .accessibilityLabel("Gráfica de \(name)")
                .accessibilityValue(latest.map { "Último: \(r($0)) \(unit) en \(sessions)" } ?? "Sin datos")
                // Gráficos de audio de VoiceOver: cada sesión se puede recorrer y oír como tono.
                .accessibilityChartDescriptor(ProgressChartDescriptor(
                    title: name, unit: unit,
                    points: data.compactMap { e in value(e).map { (e.label, $0) } }))
            } else if values.isEmpty && !history.isEmpty && metric != 0 {
                // Mismo estado que `ProgressInlineState` en la web: icono en su losa, Title 3 y una línea.
                VStack(spacing: 0) {
                    IconTile(symbol: "dumbbell", size: 40)
                    Text("Añade peso a tus series").font(.apTitle3).padding(.top, 16)
                    Text("El volumen sale de las series con peso. En Reps ya ves tu evolución.").font(.apSubhead).foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center).padding(.top, 4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity).padding(.vertical, 24)
                .accessibilityElement(children: .combine)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Canvas { ctx, size in
                        let sx = size.width / 300, sy = size.height / 120
                        for y in [30.0, 60, 90] { var p = Path(); p.move(to: CGPoint(x: 0, y: y * sy)); p.addLine(to: CGPoint(x: size.width, y: y * sy)); ctx.stroke(p, with: .color(.white.opacity(0.07)), lineWidth: 1) }
                        var c = Path(); c.move(to: CGPoint(x: 40 * sx, y: 80 * sy))
                        c.addCurve(to: CGPoint(x: 260 * sx, y: 34 * sy), control1: CGPoint(x: 110 * sx, y: 76 * sy), control2: CGPoint(x: 170 * sx, y: 58 * sy))
                        ctx.stroke(c, with: .color(Palette.gold.opacity(0.35)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [2, 7]))
                        let p0 = CGPoint(x: 40 * sx, y: 80 * sy)
                        ctx.fill(Path(ellipseIn: CGRect(x: p0.x - 11, y: p0.y - 11, width: 22, height: 22)), with: .color(Palette.gold.opacity(0.2)))
                        ctx.fill(Path(ellipseIn: CGRect(x: p0.x - 6, y: p0.y - 6, width: 12, height: 12)), with: .color(Palette.gold))
                        let p1 = CGPoint(x: 260 * sx, y: 34 * sy)
                        ctx.stroke(Path(ellipseIn: CGRect(x: p1.x - 6, y: p1.y - 6, width: 12, height: 12)), with: .color(Palette.gold.opacity(0.4)), style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                    }
                    .frame(height: 140).accessibilityHidden(true)
                    let start = (data.first { value($0) != nil } ?? history.last)?.label
                    Text(start.map { "Punto de partida · \($0)" } ?? "Punto de partida").font(.apHeadline)
                    Text(history.count < 2 ? "Registra otra sesión de este ejercicio y aquí verás tu línea de progreso." : "Registra otra sesión con peso y aquí verás tu línea de progreso.")
                        .font(.apSubhead).foregroundStyle(Palette.muted)
                }
            }
        }
    }
}

// MARK: - Utilidades

private extension String {
    /// Primera letra en mayúscula (los meses en español vienen en minúscula).
    var progressCapitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Miniaturas de Progreso

/// Lado máximo (pt) de las miniaturas de la rejilla de fotos; la caché decodifica a `×3` píxeles.
private let photoThumbSide: CGFloat = 200

/// Miniatura de ejercicio de la lista de récords: misma apariencia que `ExerciseThumb` (44 pt),
/// pero decodificando a tamaño de miniatura.
private struct ProgressRecordThumb: View {
    let url: String?
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(Color.clear)
            if let u = url.flatMap(URL.init(string:)) {
                RemoteThumb(url: u, maxSide: MediaSizing.thumbSide(size)) { Color.clear }
            } else {
                Image(systemName: "dumbbell").foregroundStyle(Palette.muted)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
    }
}



// MARK: - Comparar antes y después

struct ComparePair: Identifiable, Hashable {
    let before: ProgressModel.Photo
    let after: ProgressModel.Photo
    var id: String { before.id + after.id }
}

/// Las dos fotos una encima de otra y un deslizador dorado para descubrir el «después», con la fecha
/// de cada una y un selector para elegir otras (mismo comportamiento que `BeforeAfterCompare` en la web).
struct BeforeAfterView: View {
    let photos: [ProgressModel.Photo]
    var onClose: () -> Void
    @State private var before: ProgressModel.Photo
    @State private var after: ProgressModel.Photo
    @State private var split: CGFloat = 0.5

    init(photos: [ProgressModel.Photo], initial: ComparePair, onClose: @escaping () -> Void) {
        self.photos = photos
        self.onClose = onClose
        _before = State(initialValue: initial.before)
        _after = State(initialValue: initial.after)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tu evolución").eyebrow()
                    Text("Antes y después").font(.heading(34, relativeTo: .title)).accessibilityAddTraits(.isHeader)
                }
                Spacer()
                Button { Haptics.tap(); onClose() } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Palette.foreground)
                .accessibilityLabel("Cerrar")
            }

            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    photo(after)
                    photo(before)
                        .mask(alignment: .leading) { Rectangle().frame(width: max(0, w * split)) }
                    // Línea y tirador.
                    Rectangle().fill(Palette.gold).frame(width: 2)
                        .offset(x: w * split - 1)
                    Circle().fill(Palette.gold).frame(width: 34, height: 34)
                        .overlay(Image(systemName: "chevron.left.chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.onGold))
                        .offset(x: w * split - 17)
                        .frame(maxHeight: .infinity)
                    VStack {
                        HStack {
                            Text("Antes").eyebrow().padding(8)
                            Spacer()
                            Text("Ahora").eyebrow().padding(8)
                        }
                        Spacer()
                    }
                }
                .frame(width: w, height: geo.size.height)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    split = min(1, max(0, v.location.x / max(w, 1)))
                })
                .accessibilityElement()
                .accessibilityLabel("Comparación antes y después")
                .accessibilityValue("\(Int(split * 100)) % antes")
                .accessibilityAdjustableAction { dir in
                    switch dir {
                    case .increment: split = min(1, split + 0.1)
                    case .decrement: split = max(0, split - 0.1)
                    @unknown default: break
                    }
                }
            }
            .aspectRatio(3 / 4, contentMode: .fit)

            HStack(spacing: 12) {
                picker("Antes", selection: $before)
                picker("Ahora", selection: $after)
            }
            CompareSummary(before: before, after: after)
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.background.ignoresSafeArea())
        .wrapInScroll()
    }

    private func photo(_ p: ProgressModel.Photo) -> some View {
        Color.clear.overlay { RemoteThumb(url: p.url, maxSide: 600) { Palette.secondary } }.clipped()
    }

    private func picker(_ label: String, selection: Binding<ProgressModel.Photo>) -> some View {
        Menu {
            ForEach(photos) { p in
                Button(p.longDate) { Haptics.selection(); selection.wrappedValue = p }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).eyebrow()
                HStack(spacing: 4) {
                    Text(selection.wrappedValue.shortDate).font(.apHeadline).foregroundStyle(Palette.foreground)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): \(selection.wrappedValue.longDate)")
    }
}


private extension View {
    /// La comparación con su resumen no cabe en pantallas pequeñas: se desplaza.
    func wrapInScroll() -> some View { ScrollView { self } .scrollIndicators(.hidden).screenBackground() }
}

/// «Qué ha cambiado y qué mejorar»: sale de los dos scans que guardaron las fotos (`scan_history`),
/// sin IA nueva. Cambios de nota, grasa, V y grupos musculares; luego el cuello de botella y las
/// mejoras del scan más reciente.
private struct CompareSummary: View {
    let before: ProgressModel.Photo
    let after: ProgressModel.Photo
    @State private var old: ScanResult?
    @State private var new: ScanResult?
    @State private var loaded = false

    private struct Row: Decodable { let id: String; let result: ScanResult? }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Resumen").sectionKicker().accessibilityAddTraits(.isHeader)
            if !loaded {
                Text("Leyendo tus scans…").font(.apSubhead).foregroundStyle(Palette.muted)
            } else if let new {
                if let old, before.scanId != after.scanId {
                    changes(old, new)
                } else {
                    Text(before.scanId == after.scanId && before.scanId != nil
                         ? "Las dos fotos son del mismo scan. Haz otro scan más adelante para ver qué ha cambiado."
                         : "Esta foto no viene de un scan: compara dos fotos de scans para ver qué ha cambiado.")
                        .font(.apSubhead).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                improve(new)
            } else {
                Text("Estas fotos no tienen análisis. Haz un scan para ver qué ha cambiado y qué mejorar.")
                    .font(.apSubhead).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: "\(before.scanId ?? "-")|\(after.scanId ?? "-")") { await load() }
    }

    private func load() async {
        loaded = false
        let ids = [before.scanId, after.scanId].compactMap { $0 }
        guard !ids.isEmpty else { old = nil; new = nil; loaded = true; return }
        let rows: [Row] = (try? await Backend.client.from("scan_history").select("id, result").in("id", values: ids).execute().value) ?? []
        let byId = Dictionary(rows.map { ($0.id, $0.result) }, uniquingKeysWith: { a, _ in a })
        old = before.scanId.flatMap { byId[$0] ?? nil }
        new = after.scanId.flatMap { byId[$0] ?? nil } ?? old
        loaded = true
    }

    // MARK: Cambios

    @ViewBuilder private func changes(_ a: ScanResult, _ b: ScanResult) -> some View {
        let items = deltas(a, b)
        if items.isEmpty {
            Text("Sin cambios medibles entre los dos scans.").font(.apSubhead).foregroundStyle(Palette.muted)
        } else {
            VStack(spacing: 0) {
                ForEach(items, id: \.0) { label, value, good in
                    HStack {
                        Text(label).font(.apBody)
                        Spacer()
                        Text(value).font(.figure(size: 22)).foregroundStyle(good ? Palette.gold : Palette.muted)
                    }
                    .frame(minHeight: 44)
                    .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
                }
            }
        }
    }

    private func signed(_ v: Double, decimals: Int = 1, unit: String = "") -> String {
        let s = String(format: "%.\(decimals)f", abs(v)).replacingOccurrences(of: ".", with: ",")
        return (v > 0 ? "+" : v < 0 ? "−" : "") + s + unit
    }

    /// (etiqueta, cambio, si es bueno). Solo lo que cambia de verdad.
    private func deltas(_ a: ScanResult, _ b: ScanResult) -> [(String, String, Bool)] {
        var out: [(String, String, Bool)] = []
        if let x = a.physique, let y = b.physique, abs(y - x) >= 0.1 { out.append(("Nota de físico", signed(y - x), y > x)) }
        if let x = a.body_composition?.body_fat_pct, let y = b.body_composition?.body_fat_pct, abs(y - x) >= 0.3 {
            out.append(("Grasa corporal", signed(y - x, unit: " %"), y < x))
        }
        if let x = a.body_composition?.lean_mass_kg, let y = b.body_composition?.lean_mass_kg, abs(y - x) >= 0.3 {
            out.append(("Masa magra", signed(y - x, unit: " kg"), y > x))
        }
        if let x = a.proportions?.v_taper_score, let y = b.proportions?.v_taper_score, abs(y - x) >= 0.1 {
            out.append(("Forma en V", signed(y - x), y > x))
        }
        let before = Dictionary((a.muscle_breakdown ?? []).map { ($0.group, $0.score) }, uniquingKeysWith: { x, _ in x })
        let moves = (b.muscle_breakdown ?? []).compactMap { m -> (String, Double)? in
            guard let x = before[m.group], abs(m.score - x) >= 0.2 else { return nil }
            return (m.group, m.score - x)
        }.sorted { abs($0.1) > abs($1.1) }.prefix(3)
        for (g, d) in moves { out.append((g.prefix(1).uppercased() + g.dropFirst(), signed(d), d > 0)) }
        return out
    }

    // MARK: Qué mejorar

    @ViewBuilder private func improve(_ r: ScanResult) -> some View {
        let focus = [r.bottleneck, r.proportions?.weakest_link].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let weakest = (r.muscle_breakdown ?? []).sorted { $0.score < $1.score }.prefix(2).map(\.group)
        let tips = (r.improvements ?? []).compactMap(\.label).filter { !$0.isEmpty }.prefix(3)
        if !focus.isEmpty || !weakest.isEmpty || !tips.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Qué mejorar").sectionKicker().padding(.top, 6)
                if let f = focus.first {
                    Text(f).font(.apHeadline).fixedSize(horizontal: false, vertical: true)
                }
                if !weakest.isEmpty {
                    Text("Lo más flojo ahora: \(weakest.joined(separator: " y ")).")
                        .font(.apSubhead).foregroundStyle(Palette.muted)
                }
                ForEach(Array(tips.enumerated()), id: \.offset) { i, t in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1)").font(.figure(size: 18)).foregroundStyle(Palette.muted).frame(width: 16)
                        Text(t).font(.apBody).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}


/// Descripción de la gráfica de un ejercicio para VoiceOver (Gráficos de audio): sesiones en el eje X,
/// la métrica elegida en el Y, una sola serie.
struct ProgressChartDescriptor: AXChartDescriptorRepresentable {
    let title: String
    let unit: String
    let points: [(String, Double)]

    func makeChartDescriptor() -> AXChartDescriptor {
        let values = points.map(\.1)
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let x = AXCategoricalDataAxisDescriptor(title: "Sesión", categoryOrder: points.map(\.0))
        let y = AXNumericDataAxisDescriptor(title: unit, range: lo...max(hi, lo + 1), gridlinePositions: []) { "\(NumberText.decimal($0, digits: 1)) \(unit)" }
        let series = AXDataSeriesDescriptor(name: title, isContinuous: true,
                                            dataPoints: points.map { AXDataPoint(x: $0.0, y: $0.1) })
        let summary: String
        if let first = values.first, let last = values.last, values.count > 1 {
            let diff = last - first
            summary = diff == 0 ? "Estable en \(points.count) sesiones." :
                "\(diff > 0 ? "Sube" : "Baja") \(NumberText.decimal(abs(diff), digits: 1)) \(unit) en \(points.count) sesiones."
        } else {
            summary = "Una sesión registrada."
        }
        return AXChartDescriptor(title: "Gráfica de \(title)", summary: summary, xAxis: x, yAxis: y,
                                 additionalAxes: [], series: [series])
    }
}
