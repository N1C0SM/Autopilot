import SwiftUI
import Supabase

/// Cifras del entrenamiento completado en filas equilibradas: 3 columnas iguales o 2, sin huecos.
struct ResultMetrics: View {
    let result: TodayResult
    /// Dentro de una tarjeta (Inicio) el tile va en gris secundario: sobre `Palette.card` se
    /// fundiría con el fondo. Suelto sobre el negro de la hoja, va en el gris de tarjeta.
    var onCard = false
    /// Alto común de los tres tiles, escalado con el texto: las cifras quedan siempre alineadas,
    /// aunque una etiqueta ocupe dos líneas con Dynamic Type grande.
    @ScaledMetric(relativeTo: .footnote) private var tileHeight: CGFloat = 78

    private struct Item: Identifiable {
        let label: String
        let value: String
        var unit: String?
        var accent = false
        var id: String { label }
    }

    private var items: [Item] {
        var out: [Item] = []
        if result.volume > 0 {
            out.append(Item(label: "Volumen", value: NumberText.integer(Int(result.volume.rounded())), unit: "kg", accent: true))
        }
        out.append(Item(label: "Series", value: "\(result.sets)"))
        out.append(Item(label: "Ejercicios", value: "\(result.exercises)"))
        return out
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(items) { item in tile(item) }
        }
    }

    /// Cifra compacta, con el lenguaje de las tarjetas del resumen de `WorkoutView`.
    /// El valor va a 24 pt (no `apFigureSmall`) para que «12.345 kg» y «12» tengan el mismo
    /// tamaño en columnas estrechas y no salten escalados distintos en cada tile.
    private func tile(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.label).font(.apFootnote.weight(.semibold))
                .foregroundStyle(item.accent ? Palette.gold : Palette.muted)
                .lineLimit(1).minimumScaleFactor(0.6)
            (Text(item.value).foregroundStyle(item.accent ? Palette.gold : Palette.foreground)
                + Text(item.unit.map { " \($0)" } ?? "").font(.inter(size: 13, weight: .semibold)).foregroundStyle(Palette.muted))
                .font(.inter(size: 24, weight: .bold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Alto común (escalado con el texto) y contenido centrado: los tres tiles quedan
        // perfectamente alineados y con el mismo aire arriba y abajo.
        .frame(height: tileHeight)
        .background(onCard ? Palette.secondary : Palette.card, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Récords batidos hoy (como la tarjeta del resumen de `WorkoutView`).
struct RecordsCard: View {
    let names: [String]
    /// Igual que en `ResultMetrics`: dentro de la tarjeta de resultados necesita el gris
    /// secundario para no desaparecer sobre `Palette.card`.
    var onCard = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "trophy.fill").resizable().scaledToFit().frame(width: 20, height: 20)
                .foregroundStyle(Palette.gold).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(names.count == 1 ? "Nuevo récord" : "\(names.count) récords nuevos")
                    .font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.gold)
                Text(names.joined(separator: " · ")).font(.apSubhead).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(onCard ? Palette.secondary : Palette.card, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Hoja de detalle de la sesión de hoy

/// Detalle de la sesión de hoy en una hoja (estilo Hevy, con nuestra identidad): cabecera,
/// ejercicios con sus fotos, los resultados si ya está hecho y la acción principal abajo.
struct TodaySessionSheet: View {
    let plan: DayPlan?
    let completed: Bool
    let result: TodayResult?
    let resumable: Bool
    /// «Sesión de hoy», «Sesión del lunes 24», «Completado hoy»… (como el título de la hoja en la web).
    var eyebrow = ""
    var onStart: () -> Void = {}
    var onActivityDone: () -> Void = {}
    var onProgress: () -> Void = {}
    var onClose: () -> Void = {}

    private var parts: [String] { (plan?.title ?? "Sesión completada").components(separatedBy: " · ") }
    /// «1 ejercicio · 3 series» / «6 ejercicios · 18 series».
    private var summary: String {
        "\(exercises.count)\u{00A0}\(exercises.count == 1 ? "ejercicio" : "ejercicios") · \(totalSets)\u{00A0}\(totalSets == 1 ? "serie" : "series")"
    }
    private var exercises: [GymExercise] { plan?.exercises ?? [] }
    private var totalSets: Int { exercises.reduce(0) { $0 + max($1.series, 1) } }
    private var activityDetail: String {
        guard let plan, !plan.isGym else { return "" }
        return [plan.intensity, plan.duration].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if completed {
                        resultsSection
                    } else if plan?.isGym == true {
                        if exercises.isEmpty {
                            Text("Añade ejercicios a esta sesión desde Entrenar.")
                                .font(.apSubhead).foregroundStyle(Palette.muted)
                        } else {
                            exerciseList
                        }
                    } else {
                        activityRows
                    }
                }
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            actionBar
        }
        .background(Palette.background)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(eyebrow.isEmpty ? (completed ? "Completado hoy" : plan?.isGym == true ? "Sesión de hoy" : "Actividad de hoy") : eyebrow)
                    .font(.apFootnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                Text(parts[0]).font(.apTitle1).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if parts.count > 1 {
                    Text(parts.dropFirst().joined(separator: " · ")).font(.apSubhead).foregroundStyle(Palette.muted).lineLimit(2)
                }
                if plan?.isGym == true, !exercises.isEmpty {
                    Text(summary)
                        .font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                } else if !activityDetail.isEmpty {
                    Text(activityDetail).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                }
            }
            Spacer(minLength: 8)
            Button(action: onClose) {
                Image(systemName: "xmark").font(.inter(size: 12, weight: .bold))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 32, height: 32)
                    .background(Palette.secondary, in: Circle())
                    // Área táctil de 44 pt (mínimo de Apple) alrededor del círculo visual de 32.
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar")
            .accessibilityHint("Cierra el detalle de la sesión")
        }
    }

    /// Lista de ejercicios con su foto y sus series × reps. Filas de altura y márgenes idénticos
    /// (miniatura de 48, padding 16 · 10) y separador alineado con el texto, no con la foto.
    private var exerciseList: some View {
        VStack(spacing: 0) {
            ForEach(Array(exercises.enumerated()), id: \.offset) { i, ex in
                HStack(spacing: 12) {
                    ExerciseThumb(url: ex.image_url, size: 48, name: ex.name, muscleGroup: ex.muscle_group, video: ex.video_url)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ex.name).font(.apHeadline).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        let info = [ex.rest, ex.muscle_group].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                        if !info.isEmpty {
                            Text(info).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Columna de series × reps con ancho propio: los números quedan alineados a la
                    // derecha en todas las filas y nunca se parten.
                    Text("\(ex.series) × \(ex.reps)")
                        .font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(minHeight: 68)
                .overlay(alignment: .bottom) {
                    // 16 + 48 (foto) + 12: el separador arranca donde arranca el texto.
                    if i < exercises.count - 1 {
                        Rectangle().fill(Palette.separator).frame(height: 0.5)
                            .padding(.leading, 76).padding(.trailing, 16)
                    }
                }
                .accessibilityElement(children: .ignore)
                // Se lee como una ficha: nombre y, después, series × reps y descanso.
                .accessibilityLabel(accessibilityLabel(for: ex))
            }
        }
        .surface()
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    /// Lectura de VoiceOver de una fila: «Press banca, 4 series de 10 repeticiones, 90s, Pecho».
    private func accessibilityLabel(for ex: GymExercise) -> String {
        var parts = ["\(ex.name), \(ex.series) \(ex.series == 1 ? "serie" : "series") de \(ex.reps) repeticiones"]
        let info = [ex.rest, ex.muscle_group].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        if !info.isEmpty { parts.append(info) }
        return parts.joined(separator: ". ")
    }

    private var activityRows: some View {
        VStack(spacing: 0) {
            sheetInfoRow("flame", "Intensidad", plan?.intensity ?? "Libre", last: false)
            sheetInfoRow("clock", "Duración", planDuration, last: true)
        }
        .surface()
    }

    /// Duración: la del plan o, si falta, estimada por series y descansos.
    private var planDuration: String {
        if let d = plan?.duration?.trimmingCharacters(in: .whitespaces), !d.isEmpty { return d }
        let exercises = plan?.exercises ?? []
        guard !exercises.isEmpty else { return "Libre" }
        let seconds = exercises.reduce(0.0) { total, e in
            let rest = Double(e.rest.filter { $0.isNumber }) ?? 60
            return total + Double(max(e.series, 1)) * (rest + 40)
        }
        return "≈ \(Int((seconds / 60).rounded())) min"
    }

    private func sheetInfoRow(_ icon: String, _ title: String, _ value: String, last: Bool) -> some View {
        HStack(spacing: 12) {
            Image(icon).renderingMode(.template).resizable().frame(width: 20, height: 20)
                .foregroundStyle(Palette.muted).frame(width: 28)
                .accessibilityHidden(true)
            Text(title).font(.apBody)
            Spacer(minLength: 8)
            Text(value).font(.apBody).foregroundStyle(Palette.muted)
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }
        .frame(minHeight: 48)
        .padding(.horizontal, 16)
        .overlay(alignment: .bottom) {
            // 16 + 28 (icono) + 12: el separador empieza donde empieza el texto.
            if !last {
                Rectangle().fill(Palette.separator).frame(height: 0.5)
                    .padding(.leading, 56).padding(.trailing, 16)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var resultsSection: some View {
        if let r = result, r.sets > 0 {
            ResultMetrics(result: r)
            if !r.records.isEmpty { RecordsCard(names: r.records) }
        } else {
            Text(completedNote).font(.apSubhead).foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var completedNote: String {
        guard let plan else { return "Tu sesión de hoy ya está registrada." }
        let summary = plan.isGym
            ? (exercises.isEmpty ? "" : self.summary)
            : activityDetail
        let label = plan.isGym ? "Sesión completada" : "Actividad completada"
        return summary.isEmpty ? "\(label)." : "\(label) · \(summary)"
    }

    /// Barra inferior fija de la hoja: misma altura y mismos márgenes en los tres estados y con
    /// un filete superior, para que el contenido que se desplaza no se corte «a hueso».
    @ViewBuilder private var actionBar: some View {
        if completed || plan != nil {
            VStack(spacing: 0) {
                Rectangle().fill(Palette.separator).frame(height: 0.5)
                Group {
                    if completed {
                        Button("Ver mi progreso", action: onProgress)
                            .buttonStyle(PillButtonStyle(kind: .primary, height: 48))
                            .accessibilityHint("Abre el histórico de tus entrenamientos")
                    } else if plan?.isGym == true {
                        Button(action: onStart) {
                            Label(resumable ? "Continuar entreno" : "Empezar entrenamiento", systemImage: "play.fill")
                        }
                        .buttonStyle(PillButtonStyle(kind: .primary, height: 48))
                        .accessibilityHint(resumable ? "Retoma el entreno que dejaste a medias" : "Abre el entreno de hoy para registrar series")
                    } else {
                        Button("Marcar actividad como hecha", action: onActivityDone)
                            .buttonStyle(PillButtonStyle(kind: .primary, height: 48))
                            .accessibilityHint("Marca la actividad de hoy como completada")
                    }
                }
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 20)
            }
            .background(Palette.background)
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Celebración

/// Confeti ligero de «día completado»: SwiftUI puro (`Canvas` + `TimelineView`), sin dependencias
/// ni archivos nuevos. Las partículas se calculan a partir de su índice con ruido determinista,
/// así que no hace falta `@State` por partícula ni `Random` (que daría valores distintos en cada
/// frame). El llamador lo retira de la jerarquía a los 2,6 s y nunca lo lanza con «Reducir
/// movimiento» activado.
struct ConfettiView: View {
    /// Caída máxima de una partícula.
    private static let lifetime: Double = 2.2
    private static let pieceCount = 44
    private static let colors: [Color] = [Palette.gold, .white, Palette.brandGold.opacity(0.65), Palette.brandGold.opacity(0.4)]
    /// Lo fija quien lo lanza: así los redibujados de la pantalla no reinician la caída.
    let start: Date

    /// Ruido determinista en 0…1 por partícula (hash entero): idéntico en cada frame.
    private static func noise(_ index: Int, _ salt: Int) -> Double {
        var h = UInt64(truncatingIfNeeded: index &* 2_654_435_761 &+ salt &* 40_503)
        h ^= h >> 33
        h = h &* 0xff51_afd7_ed55_8ccd
        h ^= h >> 33
        h = h &* 0xc4ce_b9fe_1a85_ec53
        h ^= h >> 33
        return Double(h % 10_000) / 10_000
    }

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { ctx, size in
                let t = context.date.timeIntervalSince(start)
                guard t >= 0, t <= Self.lifetime else { return }
                for i in 0..<Self.pieceCount {
                    let delay = Self.noise(i, 1) * 0.45
                    let local = t - delay
                    guard local > 0 else { continue }
                    let fall = 1.25 + Self.noise(i, 2) * 0.75
                    let p = min(local / fall, 1)
                    // Cae acelerando y con una deriva lateral muy leve.
                    let x = size.width * (0.06 + 0.88 * Self.noise(i, 3))
                        + (Self.noise(i, 4) - 0.5) * 120 * p
                    let y = -18 + (size.height + 48) * (p * p * 0.82 + p * 0.18)
                    let w = 5 + Self.noise(i, 5) * 6
                    let h = w * (0.5 + Self.noise(i, 6) * 0.7)
                    let spin = Self.noise(i, 7) * 360 + p * 540
                    // Se desvanecen en el último cuarto del recorrido.
                    ctx.opacity = 1 - max(0, (p - 0.78) / 0.22)
                    let piece = Path(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerRadius: 1.5)
                        .applying(CGAffineTransform(rotationAngle: spin * .pi / 180))
                        .offsetBy(dx: x, dy: y)
                    ctx.fill(piece, with: .color(Self.colors[i % Self.colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// «Descartar» junto a «Continuar» en la tarjeta del día cuando hay un entreno a medias (rediseño 12-2026).
struct ResumeDiscard: ViewModifier {
    let show: Bool
    let onDiscard: () -> Void
    func body(content: Content) -> some View {
        if show {
            HStack(spacing: 12) {
                content
                Button(action: onDiscard) {
                    Text("Descartar").font(.apHeadline)
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .foregroundStyle(Palette.foreground).background(Palette.secondary, in: Capsule(style: .continuous))
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.pressableCard(scale: 0.95))
                .accessibilityHint("Borra el entreno a medias sin guardarlo")
            }
        } else {
            content
        }
    }
}

/// Tratamiento amable de la portada (12-2026): un punto más clara, cálida y con menos contraste, para que
/// acompañe al tono del icono en vez de ir «a lo gimnasio duro».
struct SoftCover: ViewModifier {
    func body(content: Content) -> some View {
        content.brightness(0.05).contrast(0.92).saturation(1.05)
    }
}

// MARK: - Portada de una sesión (`SessionCover` en la web)

/// La figura quieta de un ejercicio (primer fotograma de su animación).
struct FigureStill: View {
    let slug: String
    @State private var image: CGImage?
    @MainActor private static var cache: [String: CGImage] = [:]
    @MainActor private static var loading: [String: Task<CGImage?, Never>] = [:]

    /// Descodifica fuera del hilo principal, una sola vez por figura aunque la pidan varias vistas.
    @MainActor private static func still(_ slug: String) async -> CGImage? {
        if let ready = cache[slug] { return ready }
        let task = loading[slug] ?? Task.detached(priority: .userInitiated) { FigurePack.load(slug)?.frame(0) }
        loading[slug] = task
        let image = await task.value
        cache[slug] = image
        loading[slug] = nil
        return image
    }

    /// Las que se van a ver enseguida, listas de antemano: la portada sale entera, sin hueco.
    @MainActor static func preload(_ names: [String]) {
        for slug in Set(names.compactMap { BundledFigure.slug($0) }) where cache[slug] == nil { Task { _ = await still(slug) } }
    }

    var body: some View {
        ZStack {
            if let shown = image ?? Self.cache[slug] { Image(decorative: shown, scale: 1).resizable().interpolation(.high).scaledToFit() } else { Color.clear }
        }
        .task(id: slug) {
            image = await Self.still(slug)
            MediaTiming.imageShown()
        }
        .accessibilityHidden(true)
    }
}

/// Portada de una sesión: la figura de su ejercicio en grafito, grande y con luz de estudio, su nombre, una línea y un
/// botón. Nada más. La misma en Hoy y Entreno (`SessionCover` en la web); el amarillo, solo en lo hecho.
struct SessionCover<Actions: View>: View {
    let name: String
    var line = ""
    let exercises: [String]
    /// La portada de Hoy; si no, la de cada sesión en Entreno.
    var hero = true
    var done = false
    @ViewBuilder var actions: () -> Actions
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group { if hero { poster } else { row } }
            .foregroundStyle(Palette.foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { StudioLight(center: hero ? UnitPoint(x: 0.5, y: 0.34) : UnitPoint(x: 0.82, y: 0.5), radius: hero ? 230 : 130) }
            .surface(Radius.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private var poster: some View {
        VStack(alignment: .leading, spacing: 0) {
            SessionFigure(exercises: exercises, mono: true).frame(maxWidth: .infinity).frame(height: 216)
            titles.padding(.top, 14)
            if !done { actions().padding(.top, 16) }
        }
        .padding(18)
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: 0) {
            titles
            if !done { actions().fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false).padding(.top, 12) }
        }
        .padding(.trailing, typeSize.isAccessibilitySize ? 0 : 140)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
        .padding(16)
        .background(alignment: .trailing) {
            if !typeSize.isAccessibilitySize {
                SessionFigure(exercises: exercises, mono: true).frame(width: 128, height: 128).opacity(done ? 0.6 : 1).padding(.trailing, 12)
            }
        }
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(name).font(hero ? .inter(size: 30, weight: .bold, relativeTo: .largeTitle) : .apTitle2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if done { check }
            }
            if !line.isEmpty {
                Text(line).font((hero ? Font.apBody : .apSubhead).monospacedDigit()).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var check: some View {
        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.onGold)
            .frame(width: 24, height: 24).background(Palette.brandGold, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityLabel("Hecho")
    }
}

/// Luz de estudio neutra detrás de la figura, sin dorado (`.cover-light` en la web).
struct StudioLight: View {
    var center: UnitPoint = .center
    var radius: CGFloat = 160
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        RadialGradient(colors: [scheme == .dark ? Color(red: 0.23, green: 0.23, blue: 0.245) : Color(red: 0.89, green: 0.89, blue: 0.91), .clear],
                       center: center, startRadius: 0, endRadius: radius)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// La portada de una rutina: las figuras de sus tres primeras sesiones juntas, para reconocerla de un vistazo (`RoutineCover` en la web).
struct RoutineCover: View {
    let days: [DayPlan]

    var body: some View {
        let names = DayPlan.coverFigures(days)
        let figures = names.reduce(into: [String]()) { if !$1.isEmpty, !$0.contains($1) { $0.append($1) } }.prefix(3)
        HStack(spacing: -12) {
            ForEach(Array(figures), id: \.self) { SessionFigure(exercises: [$0], mono: true).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { StudioLight() }
        .accessibilityHidden(true)
    }
}

extension DayPlan {
    /// El ejercicio que representa a cada sesión, en su orden: el primero con figura que no lleve ya otra de la misma rutina (`coverFigures` en la web).
    static func coverFigures(_ days: [DayPlan]) -> [String] {
        var used: Set<String> = []
        return days.map { day in
            let drawn = (day.exercises ?? []).map(\.name).filter { BundledFigure.slug($0) != nil }
            guard let pick = drawn.first(where: { !used.contains(BundledFigure.slug($0) ?? "") }) ?? drawn.first else { return "" }
            used.insert(BundledFigure.slug(pick) ?? "")
            return pick
        }
    }

    /// La suya dentro de su rutina.
    func coverFigure(in days: [DayPlan]) -> [String] {
        let list = days.contains { $0.day == day } ? days : [self]
        guard let i = list.firstIndex(where: { $0.day == day }) else { return [] }
        return [DayPlan.coverFigures(list)[i]].filter { !$0.isEmpty }
    }

    /// Qué trabajas y cuánto dura: «Espalda y bíceps · 20 min» (`coverLine` en la web).
    var coverLine: String {
        guard isGym else { return summaryLine }
        let parts = [sessionMuscles, estimatedMinutes.map { "\($0)\u{00A0}min" } ?? ""].filter { !$0.isEmpty }
        return parts.isEmpty ? summaryLine : parts.joined(separator: "\u{00A0}·\u{00A0}")
    }
}

/// La figura quieta de unos ejercicios (la del primero que la tiene) o una mancuerna fina: la imagen de cada sesión y rutina.
struct SessionFigure: View {
    let exercises: [String]
    /// En las portadas, en grafito: el amarillo no compite con la acción.
    var mono = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let slug = exercises.lazy.compactMap({ BundledFigure.slug($0) }).first {
            FigureStill(slug: slug).grayscale(mono ? 1 : 0).brightness(scheme == .dark ? (mono ? 0.12 : 0.08) : 0)
        } else {
            Image(systemName: "dumbbell").resizable().scaledToFit().fontWeight(.light).opacity(0.3).padding(12).accessibilityHidden(true)
        }
    }
}

/// Fila de «lo que viene»: figura, antetítulo, nombre y un dato a la derecha.
struct FigureRow: View {
    let caption: String
    let title: String
    var trailing: String?
    let exercises: [String]

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let slug = exercises.lazy.compactMap({ BundledFigure.slug($0) }).first { FigureStill(slug: slug).padding(4) }
                else { Image(systemName: "dumbbell").font(.system(size: 20)).foregroundStyle(Palette.muted) }
            }
            .frame(width: 56, height: 56)
            .background(Palette.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(caption).font(.apFootnote).foregroundStyle(Palette.muted)
                Text(title).font(.apHeadline).foregroundStyle(Palette.foreground).rowLine()
            }
            Spacer(minLength: 8)
            if let trailing { Text(trailing).font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted).fixedSize() }
        }
        .padding(.leading, 12).padding(.trailing, 16).padding(.vertical, 12)
        .surface(Radius.card)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Un entreno ya hecho, como se cuenta en Hoy. Mismas reglas que `recentSessions.ts` en la web: cambia los dos a la vez.
struct RecentSession: Identifiable {
    struct Row: Codable { let exercise_name: String; let day_label: String?; let logged_at: String; let sets_completed: [SetLog]? }
    struct Exercise: Identifiable { let id = UUID(); let name: String; let sets: Int; let best: String }
    let id: String, date: String, title: String
    let volumeKg: Double, sets: Int
    let exercises: [Exercise]

    private static func kilos(_ text: String) -> Double {
        let value = Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
        return value.isFinite && value > 0 ? value : 0
    }

    /// Los últimos, del más nuevo al más viejo. El nombre es el de la sesión con la que comparte al menos la mitad de los ejercicios.
    static func build(_ rows: [Row], plans: [DayPlan], limit: Int = 3) -> [RecentSession] {
        var order: [String] = []
        var groups: [String: [Row]] = [:]
        for row in rows where row.logged_at.count >= 10 && !row.exercise_name.isEmpty {
            let key = "\(row.logged_at.prefix(10))|\(row.day_label ?? "")"
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(row)
        }
        let sessions = order.compactMap { key -> RecentSession? in
            var volume = 0.0, sets = 0
            var exercises: [Exercise] = []
            for row in groups[key] ?? [] {
                let done = (row.sets_completed ?? []).filter { $0.done && $0.isWarmup != true }
                guard let first = done.first else { continue }
                sets += done.count
                for set in done {
                    volume += kilos(set.weight) * Double(max(0, set.reps))
                    for drop in set.drops ?? [] { volume += kilos(drop.weight) * Double(max(0, drop.reps)) }
                }
                let best = done.dropFirst().reduce(first) { top, set in
                    let a = kilos(set.weight), b = kilos(top.weight)
                    return a > b || (a == b && set.reps > top.reps) ? set : top
                }
                let kg = kilos(best.weight)
                let text = kg.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "es_ES")))
                exercises.append(Exercise(name: row.exercise_name, sets: done.count,
                                          best: kg > 0 ? "\(text)\u{00A0}kg\u{00A0}×\u{00A0}\(best.reps)" : "\(best.reps)\u{00A0}reps"))
            }
            guard !exercises.isEmpty else { return nil }
            let names = Set(exercises.map(\.name))
            var title = "Entreno", shared = 0
            for plan in plans {
                let common = (plan.exercises ?? []).filter { names.contains($0.name) }.count
                if common > shared { shared = common; title = plan.day_title ?? plan.sessionName }
            }
            return RecentSession(id: key, date: String(key.prefix(10)), title: shared * 2 >= names.count ? title : "Entreno",
                                 volumeKg: volume, sets: sets, exercises: exercises)
        }
        return Array(sessions.sorted { $0.date > $1.date }.prefix(limit))
    }

    /// «Hoy», «Ayer» o «Lunes 21 dic».
    var day: String {
        if date == LocalDate.string() { return "Hoy" }
        if date == LocalDate.daysAgo(1) { return "Ayer" }
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let value = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return date }
        let es = Locale(identifier: "es_ES")
        let month = value.formatted(.dateTime.month(.abbreviated).locale(es)).replacingOccurrences(of: ".", with: "")
        let text = "\(value.formatted(.dateTime.weekday(.wide).locale(es))) \(parts[2]) \(month)"
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// Tus últimos entrenos, como el inicio de Hevy: qué hiciste, cuánto y tu mejor serie de cada ejercicio (`RecentWorkouts.tsx`).
/// Sin entrenos no se muestra.
struct RecentWorkouts: View {
    let userId: UUID?
    let plans: [DayPlan]
    /// Cambia al terminar un entreno: vuelve a leer.
    let refreshKey: String
    @State private var rows: [RecentSession.Row] = []
    @State private var open: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    private static let shown = 3

    var body: some View {
        let sessions = RecentSession.build(rows, plans: plans)
        VStack(alignment: .leading, spacing: 12) {
            if !sessions.isEmpty {
                Text("Últimos entrenos").font(.apTitle3).foregroundStyle(Palette.foreground).accessibilityAddTraits(.isHeader)
                ForEach(sessions) { card($0) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: "\(userId?.uuidString ?? "")|\(refreshKey)") { await load() }
    }

    private func load() async {
        guard let userId else { return }
        let key = "home-recent|\(userId.uuidString.lowercased())"
        if rows.isEmpty { rows = Snapshots.load([RecentSession.Row].self, key) ?? [] }
        let fresh: [RecentSession.Row]? = try? await Backend.client.from("workout_logs")
            .select("exercise_name, day_label, logged_at, sets_completed").eq("user_id", value: userId)
            .order("logged_at", ascending: false).order("created_at", ascending: true).limit(60).execute().value
        guard let fresh else { return }
        rows = fresh
        Snapshots.save(fresh, key)
    }

    private func card(_ session: RecentSession) -> some View {
        let all = open == session.id, hidden = session.exercises.count - Self.shown
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(session.title).font(.apHeadline).foregroundStyle(Palette.foreground).rowLine().accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(session.day).font(.apFootnote).foregroundStyle(Palette.muted)
            }
            HStack(spacing: 32) {
                if session.volumeKg > 0 { stat("Volumen", "\(NumberText.grouped(session.volumeKg)) kg") }
                stat("Series", "\(session.sets)")
                stat("Ejercicios", "\(session.exercises.count)")
            }
            VStack(spacing: 10) {
                ForEach(all ? session.exercises : Array(session.exercises.prefix(Self.shown))) { exercise in
                    HStack(spacing: 12) {
                        ExerciseThumb(url: nil, size: 40, name: exercise.name, moves: false).accessibilityHidden(true)
                        Text("\(exercise.sets) × \(exercise.name)").font(.apSubhead).foregroundStyle(Palette.foreground).rowLine()
                        Spacer(minLength: 8)
                        Text(exercise.best).font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if hidden > 0 {
                Button {
                    Haptics.tap()
                    withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.3)) { open = all ? nil : session.id }
                } label: {
                    Text(all ? "Ver menos" : "Ver \(hidden) más").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).padding(.vertical, -8)
            }
        }
        .padding(16)
        .surface(Radius.card)
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.apCaption).foregroundStyle(Palette.muted)
            Text(value).font(.apSubhead.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.foreground)
        }
        .accessibilityElement(children: .combine)
    }
}
