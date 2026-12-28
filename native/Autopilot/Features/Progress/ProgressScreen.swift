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
    @StateObject private var model = ProgressModel()
    /// Para «Ir a entrenar» desde Récords vacío (como `onNavigate` de Inicio).
    var onNavigate: (AppSection) -> Void = { _ in }
    /// Registro de peso: se despliega bajo la fila del peso al tocar «Registrar».
    @State private var weightEntryOpen = false
    @State private var tab = 0
    @State private var viewing: ProgressModel.Photo?
    /// «Comparar antes y después»: el par que abre el comparador.
    @State private var comparing: ComparePair?
    /// Navega a récords desde la tarjeta del dashboard.
    @State private var recordsOpen = false
    /// Ejercicio abierto desde la lista de récords.
    @State private var selectedRecord: String?
    @State private var recordRange = "8S"
    /// Peso que se escribe en Progreso (como «Registrar peso» en la web).
    @State private var weightText = ""
    @State private var savingWeight = false
    @State private var weightError: String?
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
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if recordsOpen {
                            HStack(spacing: 8) {
                                Button {
                                    Haptics.selection()
                                    if selectedRecord != nil { selectedRecord = nil } else { recordsOpen = false }
                                } label: {
                                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold))
                                        .frame(width: 44, height: 44).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).accessibilityLabel(selectedRecord == nil ? "Volver a Progreso" : "Volver a récords")
                                Spacer(minLength: 4)
                                Text(selectedRecord ?? "Récords personales").font(.apHeadline).lineLimit(1)
                                    .accessibilityAddTraits(.isHeader)
                                Spacer(minLength: 4)
                                Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
                            }
                            if let selectedRecord { recordDetail(selectedRecord) } else { records }
                        } else {
                            #if os(iOS)
                            ScreenHeader(kicker: "Tu evolución", title: "Progreso")
                            #endif
                            SegmentedPill(options: ["Resumen", "Fuerza", "Composición"], selection: $tab, gold: true)
                            switch tab {
                            case 0: summary
                            case 1: strength
                            case 2: composition
                            default: EmptyView()
                            }
                        }
                    }
                    .padding(.horizontal, horizontalPadding).padding(.top, 8).padding(.bottom, isWide ? 16 : 96)
                    // Una columna de 680 en iPad y Mac, como Hoy, Nutrición y Ejercicios (la web ancha igual).
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                    // Ancla para re-tocar Progreso: arriba del todo, como la pestaña de iOS.
                    .id("ap-top")
                }
                .screenBackground()
                .onAppear {
                    if Self.pendingRecordsOpen {
                        Self.pendingRecordsOpen = false
                        recordsOpen = true
                    }
                }
                .refreshable {
                    // El gesto espera la descarga (el indicador debe durar lo que tarda) y renueva también
                    // las fotos si estamos en «Físico».
                    await model.load(userId: session.userId, force: true)
                    if tab == 2 { await model.loadPhotos(userId: session.userId, force: true) }
                }
                // `task(id:)` reinicia la carga al cambiar de cuenta y no repite el trabajo al volver a la pestaña:
                // si hay caché, se pinta al instante y el refresco va en segundo plano.
                .task(id: session.userId) { await model.load(userId: session.userId) }
                .onChange(of: tab) { _, newValue in
                    // El cambio de pestaña no lanza cargas: los datos ya están en el snapshot y «Físico»
                    // se precarga en segundo plano. Solo se reintenta si esa precarga falló.
                    // Siempre se pide: `loadPhotos` no hace nada si las firmas tienen menos de 45 min.
                    // Antes, con fotos ya guardadas, nunca se volvían a firmar y caducaban (InvalidJWT).
                    if newValue == 2 {
                        Task { await model.loadPhotos(userId: session.userId) }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .refreshSection)) { _ in
                    Task {
                        await model.load(userId: session.userId, force: true)
                        if tab == 2 { await model.loadPhotos(userId: session.userId, force: true) }
                    }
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


    private var weightValue: String {
        guard let w = model.weights.last else { return "—" }
        return String(format: "%.1f", w.kg).replacingOccurrences(of: ".", with: ",")
    }
    /// «+0,4 kg en 4 semanas» o nil con un solo registro.
    private var weightDelta: String? {
        guard let latest = model.weights.last, model.weights.count > 1 else { return model.weights.isEmpty ? "Toca para registrar" : nil }
        let fourAgo = Calendar.current.date(byAdding: .day, value: -28, to: latest.date) ?? latest.date
        guard let ref = model.weights.last(where: { $0.date <= fourAgo }) ?? model.weights.first else { return nil }
        let d = latest.kg - ref.kg
        return "\(d >= 0 ? "+" : "")\(String(format: "%.1f", d).replacingOccurrences(of: ".", with: ",")) kg en 4 sem"
    }

    private var weightDetail: String {
        guard let latest = model.weights.last, model.weights.count > 1 else { return model.weights.isEmpty ? "toca para registrar" : "kg · toca para registrar" }
        let fourAgo = Calendar.current.date(byAdding: .day, value: -28, to: latest.date) ?? latest.date
        guard let ref = model.weights.last(where: { $0.date <= fourAgo }) ?? model.weights.first else { return "kg" }
        let d = latest.kg - ref.kg
        return "kg · \(d >= 0 ? "+" : "")\(String(format: "%.1f", d).replacingOccurrences(of: ".", with: ",")) en 4 sem"
    }

    /// «12,4 t» o «850»: los kilos de la semana sin desbordar la tesela.
    static func compactKg(_ kg: Double) -> String {
        kg >= 10_000 ? "\(NumberText.decimal(kg / 1000, digits: 1)) t" : NumberText.grouped(kg)
    }

    // MARK: Resumen (dashboard — ref. 06)

    /// Dashboard de Progreso: peso actual, evolución reciente y tarjetas navegables.
    private var summary: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !model.detailsLoaded && model.detailsError == nil {
                progressLoader("Cargando tu resumen")
            } else if model.detailsLoaded {
                // Primero el calendario del mes (como Hevy) y debajo las cuatro cifras en cuadrícula.
                TrainingCalendarCard(trained: Set(model.overview.sessionDates))

                let grid = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
                LazyVGrid(columns: grid, spacing: 10) {
                    Button { Haptics.selection(); withAnimation(.snappy) { weightEntryOpen.toggle() } } label: {
                        ProgressStatTile(icon: "scalemass.fill", label: "Peso", value: weightValue, unit: "kg",
                                         detail: weightDelta, chart: .line(model.weights.suffix(10).map(\.kg)))
                    }
                    .buttonStyle(.pressableCard(scale: 0.97))
                    Button { Haptics.selection(); recordsOpen = true } label: {
                        ProgressStatTile(icon: "trophy.fill", label: "Récords", value: model.recordsLoaded ? "\(model.records.count)" : "…",
                                         unit: nil, detail: "Ver todos", chevron: true)
                    }
                    .buttonStyle(.pressableCard(scale: 0.97))
                    ProgressStatTile(icon: "flame.fill", label: "Racha", value: "\(model.overview.streakWeeks)",
                                     unit: model.overview.streakWeeks == 1 ? "semana" : "semanas", detail: nil,
                                     chart: .weeks(model.overview.weeks.map { $0.sessions > 0 }))
                    ProgressStatTile(icon: "figure.strengthtraining.traditional", label: "Entrenos", value: NumberText.grouped(Double(model.overview.totalSessions)),
                                     unit: nil, detail: nil, chart: .bars(model.overview.weeks.map { Double($0.sessions) }))
                }
                if weightEntryOpen || model.weights.isEmpty { weightEntry.transition(.opacity.combined(with: .move(edge: .top))) }
                HabitProgressSection(history: model.history, userId: session.userIdString)
            } else if model.detailsError != nil {
                retryState(title: "No hemos podido cargar tu resumen", message: Self.strengthRetryMessage) {
                    Task { await model.load(userId: session.userId, force: true) }
                }
            }
        }
    }

    /// Tarjeta de racha: llama, número grande, label y mensaje motivador.
    private func streakCard(_ weeks: Int) -> some View {
        HStack(alignment: .center, spacing: 20) {
            Text("🔥")
                .font(.system(size: 44))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Racha actual").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(weeks)")
                        .font(.figure(size: 44))
                        .foregroundStyle(Palette.gold)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(weeks == 1 ? "semana" : "semanas")
                        .font(.apTitle3)
                        .foregroundStyle(Palette.muted)
                }
                Text(weeks == 1 ? "Llevas 1 semana seguida entrenando. ¡Sigue así!" :
                     weeks < 4 ? "Llevas \(weeks) semanas seguidas. Estás cogiendo ritmo." :
                     weeks < 8 ? "¡\(weeks) semanas seguidas! El hábito ya está formado." :
                     "¡\(weeks) semanas seguidas! Eso es constancia de verdad.")
                    .font(.apFootnote)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .surface(Radius.card)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Racha: \(weeks) \(weeks == 1 ? "semana seguida entrenando" : "semanas seguidas entrenando")")
    }

    /// Tarjeta de peso (ref. 06): el peso dentro de su anillo con la variación frente a hace 4 semanas y,
    /// al lado, tres datos reales del registro. El anillo marca la constancia: semanas con peso de las 8 últimas.
    /// Peso actual en una fila: cifra grande, cambio frente a hace 4 semanas y «Registrar».
    private func compactWeight(_ latest: ProgressModel.Weight) -> some View {
        let comma = { (v: Double) in String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") }
        let fourAgo = Calendar.current.date(byAdding: .day, value: -28, to: latest.date) ?? latest.date
        let reference = model.weights.last { $0.date <= fourAgo } ?? model.weights.first
        let diff = model.weights.count > 1 ? reference.map { latest.kg - $0.kg } : nil
        return HStack(spacing: 14) {
            Image(systemName: "scalemass.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.gold)
                .frame(width: 44, height: 44).background(Palette.gold.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                (Text(comma(latest.kg)).font(.figure(size: 24)) + Text(" kg").font(.apSubhead).foregroundColor(Palette.muted))
                    .monospacedDigit()
                Text(diff.map { "\($0 >= 0 ? "+" : "")\(comma($0)) kg en 4 semanas" } ?? "Tu peso actual")
                    .font(.apFootnote).foregroundStyle(diff == nil ? Palette.muted : Palette.gold)
            }
            Spacer(minLength: 0)
            Button(weightEntryOpen ? "Cerrar" : "Registrar") {
                Haptics.selection()
                withAnimation(.snappy) { weightEntryOpen.toggle() }
            }
            .font(.apFootnote.weight(.bold)).foregroundStyle(Palette.onGold)
            .padding(.horizontal, 14).frame(height: 34)
            .background(Palette.gold, in: Capsule())
            .buttonStyle(.plain)
        }
        .padding(14)
        .surface(Radius.card)
    }

    private func weightCard(_ latest: ProgressModel.Weight) -> some View {
        let comma = { (v: Double) in String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",") }
        let cal = Calendar.current
        let fourAgo = cal.date(byAdding: .day, value: -28, to: latest.date) ?? latest.date
        let reference = model.weights.last { $0.date <= fourAgo } ?? model.weights.first
        let diff = reference.map { latest.kg - $0.kg }
        let eightAgo = cal.date(byAdding: .day, value: -56, to: Date()) ?? Date()
        let weeks = Set(model.weights.filter { $0.date >= eightAgo }.map { cal.component(.weekOfYear, from: $0.date) }).count
        let fraction = min(1, Double(weeks) / 8)
        let lastText = latest.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_ES")))
        return HStack(spacing: 18) {
            ZStack {
                Circle().stroke(Palette.secondary, lineWidth: 10)
                Circle().trim(from: 0, to: max(0.04, fraction))
                    .stroke(Palette.gold, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    (Text(comma(latest.kg)).font(.figure(size: 30)) + Text(" kg").font(.apSubhead))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    if let diff, model.weights.count > 1 {
                        Text("\(diff >= 0 ? "+" : "")\(comma(diff)) kg").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.gold)
                        Text("vs. 4 semanas").font(.apCaption).foregroundStyle(Palette.muted)
                    } else {
                        Text("Peso actual").font(.apCaption).foregroundStyle(Palette.muted)
                    }
                }
                .padding(14)
            }
            .frame(width: 150, height: 150)
            VStack(alignment: .leading, spacing: 14) {
                weightFact("scalemass", "Hace 4 semanas", reference.map { "\(comma($0.kg)) kg" } ?? "—")
                weightFact("calendar", "Constancia", "\(weeks) de 8 semanas")
                weightFact("clock", "Último registro", lastText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.hero)
        .accessibilityElement(children: .combine)
    }

    private func weightFact(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(Palette.gold).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.apFootnote).foregroundStyle(Palette.foreground)
                Text(value).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }

    private var weightEmptyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Peso corporal").sectionKicker().accessibilityAddTraits(.isHeader)
            Text("Registra tu peso para ver aquí tu evolución.")
                .font(.apSubhead).foregroundStyle(Palette.muted)
            weightEntry
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).surface(Radius.card)
    }

    /// Campo y botón para registrar el peso de hoy aquí mismo (antes mandaba a Ajustes, que guardaba otro dato).
    private var weightEntry: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    TextField("Peso de hoy", text: $weightText)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .font(.apBody.monospacedDigit())
                    Text("kg").font(.apBody).foregroundStyle(Palette.muted)
                }
                .padding(.horizontal, 16).frame(height: 48)
                .background(Capsule().fill(Palette.secondary))
                Button {
                    Task { await logWeight() }
                } label: {
                    if savingWeight { BrandLoader(size: 16, color: Palette.onGold) } else { Text("Registrar") }
                }
                .buttonStyle(PillButtonStyle(kind: .primary, height: 48))
                .fixedSize()
                .disabled(savingWeight || WeightLog.parse(weightText) == nil)
            }
            if let weightError { Text(weightError).font(.apFootnote).foregroundStyle(Palette.destructive) }
        }
    }

    private func logWeight() async {
        guard let id = session.userId, let kg = WeightLog.parse(weightText) else { weightError = "Introduce un peso entre 20 y 300 kg"; return }
        savingWeight = true; defer { savingWeight = false }
        if await WeightLog.save(userId: id, kg: kg) {
            Haptics.success(); weightText = ""; weightError = nil
            A11y.announce("Peso registrado")
            await model.load(userId: session.userId, force: true)
        } else {
            Haptics.error(); weightError = "No se pudo guardar. Revisa la conexión."
        }
    }

    /// Peso registrado en las últimas ocho semanas, como el resumen de la referencia.
    @ViewBuilder private var evolutionChart: some View {
        let cutoff = Calendar.current.date(byAdding: .day, value: -56, to: Date()) ?? .distantPast
        let points = model.weights.filter { $0.date >= cutoff }.sorted { $0.date < $1.date }
        let low = (points.map(\.kg).min() ?? 0) - 1
        let high = (points.map(\.kg).max() ?? 0) + 1
        if points.count > 1 {
            VStack(alignment: .leading, spacing: 12) {
            Text("Evolución (8 semanas)").sectionKicker().accessibilityAddTraits(.isHeader)
            Chart(points, id: \.date) { point in
                AreaMark(x: .value("Fecha", point.date), yStart: .value("Base", low), yEnd: .value("Peso", point.kg))
                    .foregroundStyle(Palette.gold.opacity(0.10))
                    .interpolationMethod(.catmullRom)
                LineMark(x: .value("Fecha", point.date), y: .value("Peso", point.kg))
                    .foregroundStyle(Palette.gold)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    .interpolationMethod(.catmullRom)
                PointMark(x: .value("Fecha", point.date), y: .value("Peso", point.kg))
                    .foregroundStyle(Palette.gold)
                    .symbolSize(24)
            }
            .chartYScale(domain: low...high)
            // Ejes discretos como la referencia: fechas abajo y kilos a la izquierda, sin rejilla marcada.
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_ES")))
                        .foregroundStyle(Palette.muted)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(Palette.separator.opacity(0.5))
                    AxisValueLabel().foregroundStyle(Palette.muted)
                }
            }
            .frame(height: 170)
            }
            .padding(16).surface(Radius.card)
        }
    }

    /// Accesos rápidos del resumen: Récords, Fuerza y Escáner.
    private var summaryCards: some View {
        HStack(spacing: 8) {
                progressShortcut(icon: "trophy.fill", value: model.recordsLoaded ? "\(model.records.count)" : "—", title: "Récords", detail: "personales") { recordsOpen = true }
            progressShortcut(icon: "chart.line.uptrend.xyaxis", value: "\(model.exerciseNames.count)", title: "Fuerza", detail: "ejercicios") { tab = 1 }
                progressShortcut(icon: "figure.stand", value: model.photosLoaded ? "\(model.photos.count)" : "—", title: "Escáner", detail: "fotos") { tab = 2 }
        }
    }

    private func progressShortcut(icon: String, value: String, title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.gold)
                Text(value).font(.figure(size: 22)).monospacedDigit().foregroundStyle(Palette.foreground)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text("\(title) · \(detail)").font(.apCaption).foregroundStyle(Palette.muted)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 94, alignment: .leading)
            .padding(12)
            .surface(Radius.card)
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title): \(value) \(detail)")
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
                // Mismas teselas que Resumen: mejor marca, volumen por semana y ejercicios seguidos.
                let grid = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
                LazyVGrid(columns: grid, spacing: 10) {
                    ProgressStatTile(icon: "trophy.fill", label: "Mejor marca", value: model.bestRecord?.weightText ?? "—",
                                     unit: model.bestRecord == nil ? nil : "kg", detail: model.bestRecord?.name)
                    ProgressStatTile(icon: "chart.bar.fill", label: "Volumen", value: Self.compactKg(model.overview.last4WeeksVolumeKg),
                                     unit: model.overview.last4WeeksVolumeKg >= 10_000 ? nil : "kg", detail: nil,
                                     chart: .bars(model.overview.weeks.map { $0.volumeKg }))
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Tu fuerza").sectionKicker().accessibilityAddTraits(.isHeader)
                    ExerciseProgressSection(history: model.history, images: model.exerciseImages, names: model.exerciseNames)
                }
            } else {
                // Cuenta recién creada: portada con foto real y el camino a Entrenar (en la app, desde Hoy).
                progressHero(photo: "asset:home-gym-hero", eyebrow: "Tu fuerza", title: "Tu progreso empieza con tu primer entreno",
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
            ProgressPhotoViewer(photo: p, onClose: { viewing = nil }, onDeleted: {
                viewing = nil
                Task { await model.loadPhotos(userId: session.userId, force: true) }
            })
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
                    // El cambio de sentido entre las dos fotos: se lee «antes ⇄ ahora» y abre el comparador.
                    .overlay {
                        Button { Haptics.tap(); comparing = ComparePair(before: before, after: after) } label: {
                            Image(systemName: "arrow.left.arrow.right").font(.system(size: 15, weight: .bold))
                                .foregroundStyle(Palette.onGold)
                                .frame(width: 40, height: 40)
                                .background(Palette.gold, in: Circle())
                                .overlay(Circle().stroke(Palette.background, lineWidth: 3))
                        }
                        .buttonStyle(.plain)
                        .offset(y: -20)
                        .accessibilityLabel("Comparar antes y después")
                    }
                // «Comparar»: las dos fotos superpuestas con un deslizador (como `BeforeAfterCompare` en la web).
                Button {
                    Haptics.tap()
                    comparing = ComparePair(before: before, after: after)
                } label: {
                    Label("Comparar antes y después", systemImage: "arrow.left.arrow.right")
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
    /// Sin fotos no se muestra nada aquí: el escáner ya está arriba, en la propia pestaña.
    private var photosEmpty: some View { EmptyView() }

    /// Sin récords: misma portada que Físico, con foto real, lo que guarda Récords y el camino a Entrenar
    /// (mismo texto que `PRsList` en la web).
    private var recordsEmpty: some View {
        progressHero(photo: "asset:onboarding-hybrid", eyebrow: "Tus récords", title: "Tu primer récord está a un entreno",
                     message: "Cada vez que registras una serie con peso, guardamos tu mejor marca de ese ejercicio.",
                     perks: Self.recordPerks, button: "Ir a entrenar") { onNavigate(.home) }
    }

    /// Portada de una sección vacía de Progreso: foto real, titular, lo que tendrá aquí (todo real) y una acción.
    private func progressHero(photo: String, eyebrow: String, title: String, message: String, perks: [Perk], button: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 208)
                .overlay {
                    // Fotos de la app (barra con discos para Fuerza, discos para Récords): con significado y
                    // siempre disponibles; antes caían en un retrato genérico al no existir las de marca.
                    if photo.hasPrefix("asset:") {
                        Image(String(photo.dropFirst(6))).resizable().scaledToFill()
                    } else {
                        CachedAsyncImage(url: URL(string: photo)) { $0.resizable().scaledToFill() } placeholder: { Palette.secondary }
                    }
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

    /// Con una sola foto no hay nada que comparar: solo una fila discreta con el último escáner, que lo abre.
    /// «Compara tu evolución» aparece cuando ya hay dos del mismo ángulo.
    @ViewBuilder private var compareTeaser: some View {
        if let latest = model.photos.first {
            Button { Haptics.tap(); viewing = latest } label: {
                HStack(spacing: 12) {
                    Color.clear.frame(width: 40, height: 52)
                        .overlay { RemoteThumb(url: latest.url) { Palette.secondary } }
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Último escáner").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
                        Text(latest.longDate.isEmpty ? "Sin fecha" : latest.longDate).font(.apFootnote).foregroundStyle(Palette.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surface(Radius.card)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressableCard(scale: 0.98))
            .accessibilityLabel("Ver tu último escáner, del \(latest.shortDate)")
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


    // MARK: Composición (Físico + Scan fusionados — ref. 06)

    @State private var scanActive = false

    /// Composición corporal: fotos de progreso y acceso al escáner en un solo tab.
    private var composition: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Escáner arriba: acceso directo
            ScanView(onScanned: { model.invalidatePhotos() }, onActiveChange: { scanActive = $0 })
                .frame(minHeight: 400)
                .frame(maxWidth: .infinity, alignment: .center)

            // Fotos de progreso debajo, solo con el escáner en reposo: durante la captura, el análisis
            // y el resultado, el escáner va solo (antes «Tu evolución» aparecía a veces debajo).
            if !scanActive { physique }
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

    /// Detalle de una marca: evolución estimada de 1RM, rango temporal e historial de sesiones.
    @ViewBuilder private func recordDetail(_ name: String) -> some View {
        let allEntries = model.history[name] ?? []
        let days: Int? = switch recordRange {
        case "8S": 56
        case "12S": 84
        case "6M": 183
        case "1A": 365
        default: nil
        }
        let cutoff = days.flatMap { Calendar.current.date(byAdding: .day, value: -$0, to: Date()) }
        let entries = allEntries.filter { entry in
            guard let cutoff else { return true }
            return entry.date >= cutoff
        }
        let points = entries.compactMap { entry -> (ExerciseEntry, Double)? in
            guard let value = entry.best1Rm else { return nil }
            return (entry, value)
        }
        let record = model.records.first { $0.name == name }
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                ProgressRecordThumb(url: record?.image, size: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.apTitle2).accessibilityAddTraits(.isHeader)
                    Text("Mejor marca · \(record?.weightText ?? "—") kg × \(record?.reps ?? 0)")
                        .font(.apSubhead).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
            }
            .padding(16).surface(Radius.card)

            // Resumen útil del ejercicio, calculado solo con sus sesiones reales cargadas.
            recordHistorySummary(entries: allEntries)

            VStack(alignment: .leading, spacing: 12) {
                Text("Evolución de fuerza").sectionKicker().accessibilityAddTraits(.isHeader)
                SegmentedPill(options: ["8S", "12S", "6M", "1A", "Todo"],
                              selection: Binding(
                                get: { ["8S", "12S", "6M", "1A", "Todo"].firstIndex(of: recordRange) ?? 0 },
                                set: { recordRange = ["8S", "12S", "6M", "1A", "Todo"][max(0, min(4, $0))] }
                              ), gold: true)
                if points.count > 1 {
                    let values = points.map(\.1)
                    let low = (values.min() ?? 0) - 1
                    let high = (values.max() ?? 0) + 1
                    // La cifra protagonista (ref. 06 · 3): el último 1RM estimado y cuánto ha subido en el periodo.
                    let first = values.first ?? 0, last = values.last ?? 0
                    let change = first > 0 ? Int(((last - first) / first * 100).rounded()) : 0
                    VStack(alignment: .leading, spacing: 2) {
                        Text("1RM estimado").font(.apFootnote).foregroundStyle(Palette.muted)
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(Progression.kgText(last)) kg").font(.figure(size: 40)).monospacedDigit()
                            if change != 0 {
                                Text("\(change > 0 ? "+" : "")\(change) %").font(.apFootnote.weight(.semibold))
                                    .foregroundStyle(change > 0 ? Palette.success : Palette.muted)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Capsule().fill((change > 0 ? Palette.success : Palette.muted).opacity(0.15)))
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Chart {
                        ForEach(points.indices, id: \.self) { index in
                            let item = points[index]
                        AreaMark(x: .value("Fecha", item.0.date), yStart: .value("Base", low), yEnd: .value("1RM", item.1))
                            .foregroundStyle(Palette.gold.opacity(0.10))
                        LineMark(x: .value("Fecha", item.0.date), y: .value("1RM", item.1))
                            .foregroundStyle(Palette.gold).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        PointMark(x: .value("Fecha", item.0.date), y: .value("1RM", item.1))
                            .foregroundStyle(Palette.gold).symbolSize(28)
                        }
                    }
                    .chartYScale(domain: low...high)
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_ES")))
                                .foregroundStyle(Palette.muted)
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                            AxisGridLine().foregroundStyle(Palette.separator.opacity(0.5))
                            AxisValueLabel().foregroundStyle(Palette.muted)
                        }
                    }
                    .frame(height: 190)
                    .accessibilityLabel("Evolución de fuerza de \(name)")
                    .accessibilityChartDescriptor(ProgressChartDescriptor(
                        title: name, unit: "kg", points: points.map { ($0.0.label, $0.1) }))
                } else if points.count == 1 {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("~\(Progression.kgText(points[0].1)) kg")
                            .font(.figure(size: 40)).monospacedDigit()
                        Text("1RM estimado · \(points[0].0.label)")
                            .font(.apFootnote).foregroundStyle(Palette.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
                } else {
                    EmptyStateView(symbol: "chart.line.uptrend.xyaxis", title: "Aún no hay evolución",
                                   message: "Registra otra sesión de \(name) para comparar tus marcas.")
                        .padding(.vertical, 12)
                }
            }
            .padding(16).surface(Radius.card)

            VStack(alignment: .leading, spacing: 8) {
                Text("Historial de series").sectionKicker().accessibilityAddTraits(.isHeader)
                if allEntries.isEmpty {
                    EmptyStateView(symbol: "dumbbell", title: "Sin sesiones recientes",
                                   message: "Tu récord está guardado. Las sesiones nuevas aparecerán aquí al registrarlas.")
                        .padding(.vertical, 12).surface()
                } else {
                VStack(spacing: 0) {
                    ForEach(Array(allEntries.reversed().enumerated()), id: \.element.date) { index, entry in
                        HStack(spacing: 12) {
                            Text(entry.label).font(.apFootnote).foregroundStyle(Palette.muted).frame(width: 64, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                if let kg = entry.bestKg {
                                    Text("\(Progression.kgText(kg)) kg × \(entry.bestReps ?? 0)")
                                        .font(.apBody.weight(.semibold).monospacedDigit())
                                } else {
                                    Text("\(entry.reps) reps · sin peso")
                                        .font(.apBody.weight(.semibold).monospacedDigit())
                                }
                                Text(entry.loadedSets > 0 ? "\(NumberText.grouped(entry.volumeKg)) kg de volumen" : "Sesión registrada")
                                    .font(.apFootnote).foregroundStyle(Palette.muted)
                            }
                            Spacer(minLength: 8)
                            if let e1rm = entry.best1Rm {
                                Text("~\(Progression.kgText(e1rm)) kg")
                                    .font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 13)
                        if index < allEntries.count - 1 { Divider().overlay(Palette.background) }
                    }
                }
                .surface()
                }
            }
        }
    }

    private func recordHistorySummary(entries: [ExerciseEntry]) -> some View {
        let weighted = entries.compactMap(\.best1Rm)
        let totalVolume = entries.reduce(0) { $0 + $1.volumeKg }
        return HStack(spacing: 8) {
            recordStat(String(entries.count), entries.count == 1 ? "Sesión" : "Sesiones")
                .surface(Radius.card)
            recordStat(weighted.last.map { "~\(Progression.kgText($0)) kg" } ?? "—", "Último 1RM")
                .surface(Radius.card)
            recordStat("\(NumberText.grouped(totalVolume)) kg", "Volumen registrado")
                .surface(Radius.card)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Resumen: \(entries.count) sesiones, volumen total \(NumberText.grouped(totalVolume)) kg")
    }

    @ViewBuilder private var recordsRows: some View {
        ForEach(Array(model.records.enumerated()), id: \.element.name) { i, pr in
            Button {
                Haptics.selection()
                recordRange = "8S"
                selectedRecord = pr.name
            } label: {
            HStack(spacing: 14) {
                ProgressRecordThumb(url: pr.image, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pr.name).font(.apHeadline).lineLimit(2).minimumScaleFactor(0.85)
                    // Sin fecha (dato raro en el servidor) no se deja una línea vacía.
                    if !pr.dateText.isEmpty {
                        HStack(spacing: 6) {
                            Text(pr.dateText).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1).fixedSize()
                            if pr.day.hasPrefix(String(LocalDate.string().prefix(7))) {
                                Text("Nuevo").font(.apCaption.weight(.semibold)).foregroundStyle(Palette.onGold)
                                    .padding(.horizontal, 7).padding(.vertical, 1)
                                    .background(Palette.gold, in: Capsule())
                                    .fixedSize()
                            }
                        }
                    }
                }
                Spacer(minLength: 8)
                // Las cifras nunca se parten: «80 kg × 5» y «1RM ~93 kg» van enteras en su línea (como la web).
                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("\(pr.weightText) kg").font(.apHeadline.monospacedDigit())
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    Text("× \(pr.reps) · 1RM ~\(pr.e1rmText)").font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.gold)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .fixedSize(horizontal: true, vertical: false)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .accessibilityElement(children: .combine)
            .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHint("Abre la evolución de este ejercicio")
            .overlay(alignment: .bottom) {
                if i < model.records.count - 1 {
                    Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 74)
                }
            }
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
    /// Foto eliminada (archivo y registro): la pantalla de Progreso recarga sus fotos.
    var onDeleted: () -> Void = {}
    @State private var showInfo = false
    /// Tarjeta de 1080 × 1920 lista para compartir: la del scan (con su foto) o, sin scan, la foto sola.
    @State private var shareImage: Image?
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
                }
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .task(id: photo.id) {
            scan = await PhotoScanInfo.load(scanId: photo.scanId)
            await prepareShare()
        }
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
            if let ui = renderer.uiImage { shareImage = Image(uiImage: ui); return }
            #else
            if let ns = renderer.nsImage { shareImage = Image(nsImage: ns); return }
            #endif
        }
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
                ShareLink(item: shareImage, preview: SharePreview("Mi progreso", image: shareImage)) {
                    Image(systemName: "square.and.arrow.up").resizable().scaledToFit().frame(width: 21, height: 21)
                        .foregroundStyle(Color.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(photo.scanId != nil ? "Compartir el scan" : "Compartir la foto")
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


// MARK: - Cifras y calendario de Progreso

/// Tesela de cifra de Progreso (estilo Fitness): icono pequeño y etiqueta arriba, la cifra grande con su
/// unidad en gris y, debajo, una minigráfica con tus datos reales o una línea de detalle.
struct ProgressStatTile: View {
    enum Chart { case line([Double]), bars([Double]), weeks([Bool]) }
    let icon: String
    let label: String
    let value: String
    let unit: String?
    let detail: String?
    var chart: Chart? = nil
    var chevron = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.gold)
                Text(label).font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted).lineLimit(1)
                Spacer(minLength: 0)
                if chevron { Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted) }
            }
            Spacer(minLength: 8)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.figure(size: 28)).monospacedDigit().foregroundStyle(Palette.foreground)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if let unit { Text(unit).font(.apFootnote.weight(.medium)).foregroundStyle(Palette.muted).lineLimit(1) }
            }
            if let chart {
                MiniChart(chart: chart).frame(height: 22).padding(.top, 8)
            } else if let detail {
                Text(detail).font(.apCaption).foregroundStyle(Palette.muted).lineLimit(1).padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
        .surface(Radius.card)
        .accessibilityElement(children: .combine)
    }

    private struct MiniChart: View {
        let chart: Chart
        var body: some View {
            switch chart {
            case .bars(let values):
                // Barras finas y rectas (como Salud): la semana actual en dorado pleno.
                let top = max(values.max() ?? 0, 1)
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(v > 0 ? Palette.gold.opacity(i == values.count - 1 ? 1 : 0.5) : Palette.secondary)
                            .frame(width: 6, height: max(2, 22 * CGFloat(v / top)))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            case .weeks(let trained):
                // Una casilla por semana (las últimas 8): dorada si entrenaste.
                HStack(spacing: 4) {
                    ForEach(Array(trained.enumerated()), id: \.offset) { _, on in
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(on ? Palette.gold : Palette.secondary)
                            .frame(maxWidth: .infinity).frame(height: 8)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            case .line(let values):
                GeometryReader { geo in
                    let lo = values.min() ?? 0, hi = values.max() ?? 1
                    let span = max(hi - lo, 0.5)
                    let pts = values.enumerated().map { i, v in
                        CGPoint(x: values.count > 1 ? geo.size.width * CGFloat(i) / CGFloat(values.count - 1) : geo.size.width / 2,
                                y: geo.size.height * (1 - CGFloat((v - lo) / span)))
                    }
                    if pts.count > 1 {
                        Path { p in p.addLines(pts) }
                            .stroke(Palette.gold, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        if let last = pts.last { Circle().fill(Palette.gold).frame(width: 6, height: 6).position(last) }
                    } else {
                        Capsule().fill(Palette.secondary).frame(height: 2).frame(maxHeight: .infinity)
                    }
                }
            }
        }
    }
}

/// Calendario mensual de entrenos (como el de Hevy): los días entrenados en dorado, hoy con aro, y se pasa
/// de mes con las flechas o deslizando.
struct TrainingCalendarCard: View {
    let trained: Set<String>
    @State private var monthOffset = 0
    private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; c.locale = Locale(identifier: "es_ES"); return c }()

    private var monthStart: Date {
        let now = Date()
        let start = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
        return cal.date(byAdding: .month, value: monthOffset, to: start) ?? start
    }
    private var title: String {
        let month = monthStart.formatted(.dateTime.month(.wide).locale(Locale(identifier: "es_ES")))
        return "\(month.prefix(1).uppercased())\(month.dropFirst()) \(cal.component(.year, from: monthStart))"
    }
    /// Casillas del mes: huecos antes del día 1 (la semana empieza en lunes) y luego cada día.
    private var cells: [Date?] {
        let days = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let lead = (cal.component(.weekday, from: monthStart) + 5) % 7
        return Array(repeating: nil, count: lead) + (0..<days).map { cal.date(byAdding: .day, value: $0, to: monthStart) }
    }
    private var monthCount: Int { cells.compactMap { $0 }.filter { trained.contains(LocalDate.string($0)) }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Cabecera con foto, como la tarjeta de Hoy: el mes y sus entrenos sobre la imagen.
            ZStack(alignment: .bottomLeading) {
                Color.clear.frame(height: 120)
                    .overlay { Image("type-full-body").resizable().scaledToFill() }
                    .clipped()
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.8), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(monthCount == 1 ? "1 entreno" : "\(monthCount) entrenos").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.gold)
                        Text(title).font(.heading(26, relativeTo: .title2)).foregroundStyle(.white)
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        arrow("chevron.left", -1, enabled: true)
                        arrow("chevron.right", 1, enabled: monthOffset < 0)
                    }
                    .environment(\.colorScheme, .dark)
                }
                .padding(16)
            }
            .frame(height: 120)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card - 4, style: .continuous))
            .padding([.horizontal, .top], -10)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(["L", "M", "X", "J", "V", "S", "D"], id: \.self) { d in
                    Text(d).font(.caption.weight(.semibold)).foregroundStyle(Palette.muted)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                    if let date {
                        let key = LocalDate.string(date)
                        let done = trained.contains(key)
                        let today = cal.isDateInToday(date)
                        let future = date > Date()
                        Text("\(cal.component(.day, from: date))")
                            .font(.apFootnote.weight(done ? .bold : .medium).monospacedDigit())
                            .foregroundStyle(done ? Palette.onGold : future ? Palette.muted.opacity(0.5) : Palette.foreground)
                            .frame(maxWidth: .infinity).frame(height: 34)
                            .background { if done { Circle().fill(Palette.gold).frame(width: 34, height: 34) } }
                            .overlay { if today && !done { Circle().stroke(Palette.gold, lineWidth: 1.5).frame(width: 34, height: 34) } }
                            .accessibilityLabel("\(cal.component(.day, from: date))\(done ? ", entrenaste" : "")")
                    } else {
                        Color.clear.frame(height: 34)
                    }
                }
            }
            .gesture(DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < -40, monthOffset < 0 { change(1) }
                if value.translation.width > 40 { change(-1) }
            })
        }
        .padding(16)
        .surface(Radius.card)
    }

    private func change(_ step: Int) {
        Haptics.selection()
        withAnimation(.snappy) { monthOffset += step }
    }

    private func arrow(_ symbol: String, _ step: Int, enabled: Bool) -> some View {
        Button { change(step) } label: {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold))
                .foregroundStyle(enabled ? Palette.foreground : Palette.muted.opacity(0.4))
                .frame(width: 32, height: 32).background(Palette.secondary, in: Circle())
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain).disabled(!enabled)
        .accessibilityLabel(step < 0 ? "Mes anterior" : "Mes siguiente")
    }
}
