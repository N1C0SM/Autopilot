import SwiftUI
import QuartzCore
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

// MARK: - Portada de una sesión (`SessionCover` en la web)

private struct CoverMeasuringKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// La copia oculta que da el alto al carrusel: sin figura, que no hace falta dibujar.
    var coverMeasuring: Bool {
        get { self[CoverMeasuringKey.self] }
        set { self[CoverMeasuringKey.self] = newValue }
    }
}

/// La figura quieta de un ejercicio (primer fotograma de su animación).
struct FigureStill: View {
    let slug: String
    @State private var image: CGImage?
    @MainActor private static var cache: [String: CGImage] = [:]
    @MainActor private static var loading: [String: Task<CGImage?, Never>] = [:]

    /// La primera de todas (la portada al abrir la app) se descodifica en el acto, unos milisegundos: así el primer fotograma ya la lleva.
    @MainActor private static func ready(_ slug: String) -> CGImage? {
        if let hit = cache[slug] { return hit }
        guard cache.isEmpty, let first = FigurePack.load(slug)?.frame(0) else { return nil }
        cache[slug] = first
        return first
    }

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
            if let shown = image ?? Self.ready(slug) { Image(decorative: shown, scale: 1).resizable().interpolation(.high).scaledToFit() } else { Color.clear }
        }
        .task(id: slug) {
            image = await Self.still(slug)
            MediaTiming.imageShown()
        }
        .accessibilityHidden(true)
    }
}

/// La figura de un ejercicio sobre beige: la miniatura de sesiones y del entreno a medias.
struct HueTile: View {
    let exercises: [String]
    var size: CGFloat = 56

    var body: some View {
        SessionFigure(exercises: exercises).padding(size * 0.06).frame(width: size, height: size)
            .background(Beige.fill, in: RoundedRectangle(cornerRadius: size * 0.2, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Portada de una sesión: la figura de su ejercicio sobre beige (en Hoy, haciéndolo), el nombre, una línea y un botón.
/// La misma en Hoy y Entreno (`SessionCover` en la web).
struct SessionCover<Actions: View>: View {
    let name: String
    var line = ""
    /// El día, cuando no es hoy: dos descansos seguidos no parecen la misma portada.
    var day: String? = nil
    let exercises: [String]
    var done = false
    @ViewBuilder var actions: () -> Actions
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.coverMeasuring) private var measuring

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if typeSize.isAccessibilitySize {
                figure.frame(maxWidth: .infinity).frame(height: 160)
                titles
            } else {
                HStack(alignment: .bottom, spacing: 8) {
                    titles.padding(.bottom, 4).frame(maxWidth: .infinity, alignment: .leading)
                    figure.frame(maxWidth: .infinity).frame(minHeight: 184, idealHeight: 184, maxHeight: .infinity)
                }
            }
            if !done { actions() }
        }
        .padding(16)
        .foregroundStyle(Palette.foreground)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Beige.fill)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .environment(\.colorScheme, .light)
    }

    /// Siempre quieta: las portadas no gastan rendimiento; el movimiento se ve al entrenar.
    @ViewBuilder private var figure: some View {
        if measuring { Color.clear } else { SessionFigure(exercises: exercises) }
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let day { Text(day).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground.opacity(0.6)) }
            Text(name).font(.inter(size: 30, weight: .bold, relativeTo: .largeTitle)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if !line.isEmpty {
                Text(line).font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.foreground.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
            }
            if done { DoneCheck().padding(.top, 8) }
        }
    }
}

/// El movimiento del carrusel: dónde se ve en cada fotograma. Lo mueve el propio reloj de la pantalla y no una animación de SwiftUI, que no
/// dice por dónde va: si el dedo la vuelve a coger a medio camino, sigue justo desde ahí. Solo lo leen los modificadores, así las portadas no se rehacen.
@Observable private final class PagerMotion: NSObject {
    private(set) var position: CGFloat
    /// Página a la que va (o en la que está).
    @ObservationIgnored private(set) var target: Int
    @ObservationIgnored private var from: CGFloat = 0
    @ObservationIgnored private var speed: CGFloat = 0
    @ObservationIgnored private var start: CFTimeInterval?
    @ObservationIgnored private var arrived: (() -> Void)?
    #if os(iOS)
    @ObservationIgnored private var link: CADisplayLink?
    #else
    @ObservationIgnored private var link: Timer?
    #endif
    /// Un muelle sin rebote: se coloca en medio segundo, siempre igual.
    private static let stiffness: CGFloat = 4 * .pi

    init(_ page: Int) { position = CGFloat(page); target = page }

    func stop() { link?.invalidate(); link = nil; start = nil; arrived = nil }
    func place(_ value: CGFloat) { stop(); position = value }
    func aim(_ page: Int) { target = page }

    /// Va a una página, con la velocidad que traía el dedo (con tope, para que ninguna salga disparada ni se pase).
    func settle(on page: Int, velocity: CGFloat = 0, then done: (() -> Void)? = nil) {
        stop()
        target = page
        from = position - CGFloat(page)
        guard abs(from) > 0.0005 else { position = CGFloat(page); done?(); return }
        let toward = from > 0 ? -velocity : velocity
        speed = min(Self.stiffness * abs(from), max(0, toward)) * (from > 0 ? -1 : 1)
        arrived = done
        #if os(iOS)
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        #else
        let link = Timer(timeInterval: 1 / 60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(link, forMode: .common)
        #endif
        self.link = link
    }

    @objc private func tick() {
        let now = CACurrentMediaTime()
        // Cuenta desde el primer fotograma: si cambiar de día tarda un poco en dibujarse, no se come el principio.
        guard let start else { self.start = now; return }
        let t = CGFloat(now - start), w = Self.stiffness
        let left = (from + (speed + w * from) * t) * exp(-w * t)
        if abs(left) < 0.0008 {
            let done = arrived
            place(CGFloat(target)); done?()
        } else { position = CGFloat(target) + left }
    }
}

/// El carrusel de los días de Hoy. Propio y no un `ScrollView`: el del sistema frena según la fuerza del dedo y avisaba del día nuevo a
/// mitad del gesto, con un tirón. Aquí la portada va pegada al dedo y, al soltar, el día cambia y todo se coloca en un solo movimiento,
/// siempre al mismo ritmo; nunca pasa más de una portada, tampoco al tocar un día lejano. Todas miden lo mismo.
struct DayPager<Page: View>: View {
    let index: Int
    let count: Int
    let reduceMotion: Bool
    let onSelect: (Int) -> Void
    /// El hueco y el día que enseña (solo difieren durante un salto).
    @ViewBuilder let page: (Int, Int) -> Page

    @State private var motion: PagerMotion
    /// Dónde estaba la portada al cogerla con el dedo.
    @State private var grabbed: CGFloat?
    /// Salto a un día lejano: la vecina del destino enseña un momento la portada actual.
    @State private var stand: (slot: Int, shows: Int)?

    private static var gap: CGFloat { 16 }

    init(index: Int, count: Int, reduceMotion: Bool, onSelect: @escaping (Int) -> Void, @ViewBuilder page: @escaping (Int, Int) -> Page) {
        self.index = index; self.count = count; self.reduceMotion = reduceMotion; self.onSelect = onSelect; self.page = page
        _motion = State(initialValue: PagerMotion(index))
    }

    var body: some View {
        GeometryReader { geo in
            let step = max(1, geo.size.width + Self.gap)
            ZStack(alignment: .topLeading) {
                ForEach(0..<count, id: \.self) { slot in
                    page(slot, stand?.slot == slot ? stand?.shows ?? slot : slot)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .modifier(PagerSlot(motion: motion, slot: slot, step: step, still: reduceMotion))
                        .accessibilityHidden(slot != index)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .modifier(HorizontalDrag { x in drag(x / step) } onEnd: { x, velocity in release(x / step, velocity / step) })
        }
        .onChange(of: index) { _, new in if new != motion.target { go(to: new) } }
        .onDisappear { motion.place(CGFloat(motion.target)); grabbed = nil; stand = nil }
    }

    private func drag(_ moved: CGFloat) {
        // Un salto a un día lejano termina antes de poder cogerlo: dura medio segundo.
        guard stand == nil else { return }
        let base = grabbed ?? motion.position + moved
        if grabbed == nil { grabbed = base }
        // En los extremos cede un poco y no pasa de ahí.
        let next = base - moved, last = CGFloat(count - 1)
        motion.place(next < 0 ? next * 0.3 : next > last ? last + (next - last) * 0.3 : next)
    }

    private func release(_ moved: CGFloat, _ velocity: CGFloat) {
        guard grabbed != nil else { return }
        grabbed = nil
        let at = motion.position
        let page: CGFloat = if velocity < -0.6, moved < -0.02 { floor(at) + 1 } else if velocity > 0.6, moved > 0.02 { ceil(at) - 1 }
            else if moved < 0 { floor(at + 0.65) } else if moved > 0 { ceil(at - 0.65) } else { at.rounded() }
        let next = min(count - 1, max(0, Int(page)))
        let changed = next != index
        if reduceMotion { motion.aim(next); motion.place(CGFloat(next)) } else { motion.settle(on: next, velocity: -velocity) }
        if changed { withAnimation(reduceMotion ? nil : .daySlide) { onSelect(next) } }
    }

    private func go(to new: Int) {
        grabbed = nil
        guard !reduceMotion else { motion.aim(new); motion.place(CGFloat(new)); return }
        // A medio salto, el nuevo parte de la portada que se ve.
        let shown = Int(motion.position.rounded()), current = stand?.slot == shown ? stand?.shows ?? shown : shown
        guard abs(CGFloat(new) - motion.position) > 1.01 || stand != nil else { motion.settle(on: new); return }
        let slot = new > current ? new - 1 : new + 1
        guard (0..<count).contains(slot), new != current else { stand = nil; motion.settle(on: new); return }
        withTransaction(Transaction(animation: nil)) { stand = slot == current ? nil : (slot, current); motion.place(CGFloat(slot) + motion.position - CGFloat(shown)) }
        motion.settle(on: new) { stand = nil }
    }
}

/// Coloca una portada según el movimiento: solo esto se recalcula en cada fotograma.
private struct PagerSlot: ViewModifier {
    let motion: PagerMotion
    let slot: Int
    let step: CGFloat
    let still: Bool

    func body(content: Content) -> some View {
        let away = CGFloat(slot) - motion.position, far = still ? 0 : min(1, abs(away))
        content.scaleEffect(1 - far * 0.05).opacity(abs(away) > 1.5 ? 0 : 1 - far * 0.3).offset(x: away * step)
            .transaction { $0.animation = nil }
    }
}

extension Animation {
    /// El ritmo de las portadas de Hoy: uno y suave.
    static var daySlide: Animation { .smooth(duration: 0.5) }
}

/// Arrastre solo en horizontal, que deja desplazar la pantalla en vertical y no pulsa los botones de debajo.
private struct HorizontalDrag: ViewModifier {
    let onChange: (CGFloat) -> Void
    /// Lo recorrido y la velocidad, en puntos.
    let onEnd: (CGFloat, CGFloat) -> Void
    @State private var sideways: Bool?

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *) { content.gesture(HorizontalPan(onChange: onChange, onEnd: onEnd)) } else { content.simultaneousGesture(fallback) }
        #else
        content.simultaneousGesture(fallback)
        #endif
    }

    private var fallback: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                if sideways == nil { sideways = abs(value.translation.width) > abs(value.translation.height) }
                if sideways == true { onChange(value.translation.width) }
            }
            .onEnded { value in
                if sideways == true { onEnd(value.translation.width, value.velocity.width) }
                sideways = nil
            }
    }
}

#if os(iOS)
@available(iOS 18.0, *)
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let onChange: (CGFloat) -> Void
    let onEnd: (CGFloat, CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y)
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        // Sin los puntos que tarda en reconocerse: la portada no da un salto al empezar.
        case .began: pan.setTranslation(.zero, in: pan.view); onChange(0)
        case .changed: onChange(pan.translation(in: pan.view).x)
        case .ended: onEnd(pan.translation(in: pan.view).x, pan.velocity(in: pan.view).x)
        case .cancelled, .failed: onEnd(0, 0)
        default: break
        }
    }
}
#endif

/// La casilla de «hecho», del mismo oliva en los dos modos.
struct DoneCheck: View {
    var body: some View {
        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
            .frame(width: 24, height: 24).background(Color(red: 0.444, green: 0.517, blue: 0.243), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityLabel("Hecho")
    }
}

/// Una sesión en la lista de su rutina: al tocarla se ven sus ejercicios; solo la que toca lleva botón (`SessionLine` en la web).
struct SessionLine: View {
    let name: String
    let line: String
    let exercises: [String]
    var done = false
    /// El botón de la que toca; sin él, una flecha.
    var action: (title: String, run: () -> Void)?
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button { Haptics.selection(); onOpen() } label: {
                HStack(spacing: 12) {
                    HueTile(exercises: exercises, size: 60)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.apHeadline).foregroundStyle(Palette.foreground)
                        if !line.isEmpty { Text(line).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted).lineLimit(2) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if action == nil {
                        if done { DoneCheck() } else { DisclosureChevron().foregroundStyle(Palette.muted) }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine).accessibilityHint("Enseña sus ejercicios")
            if let action {
                Button(action.title, action: action.run).buttonStyle(PillButtonStyle(kind: .primary, height: 44)).fixedSize()
                    .accessibilityLabel("\(action.title) \(name)")
            }
        }
        .padding(12)
    }
}

/// La portada de una rutina: las figuras de sus tres primeras sesiones juntas, para reconocerla de un vistazo (`RoutineCover` en la web).
struct RoutineCover: View {
    let days: [DayPlan]

    var body: some View {
        let names = DayPlan.coverFigures(days)
        let figures = names.reduce(into: [String]()) { if !$1.isEmpty, !$0.contains($1) { $0.append($1) } }.prefix(3)
        HStack(spacing: -12) {
            ForEach(Array(figures), id: \.self) { SessionFigure(exercises: [$0]).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 14).padding(.top, 10)
        .background(Beige.fill)
        .environment(\.colorScheme, .light)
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
    @ObservedObject private var media = LightMedia.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let changed = exercises.lazy.compactMap({ media.replacement($0) }).first.flatMap(URL.init(string:)) {
            CachedAsyncImage(url: changed, maxSide: 480) { $0.resizable().scaledToFit() } placeholder: { Color.clear }.accessibilityHidden(true)
        } else if let slug = exercises.lazy.compactMap({ BundledFigure.slug($0) }).first {
            FigureStill(slug: slug).figureTone()
        } else {
            Image(systemName: "dumbbell").resizable().scaledToFit().fontWeight(.light).opacity(0.3).padding(12).accessibilityHidden(true)
        }
    }
}

/// Nutrición de un vistazo (`HomeNutritionCard` en la web): las calorías en un anillo repartido por macros y los gramos de cada uno.
struct HomeNutritionCard: View {
    let kcal: Int?
    let macros: MacroSum?
    let mealsDone: Int
    let mealCount: Int
    /// Sin Plus, la tarjeta dice qué te falta: las comidas ya hechas.
    var offersPlus = false
    let action: () -> Void

    var body: some View {
        ProgressPanel(title: "Nutrición", detail: mealCount > 0 ? "\(mealsDone) de \(mealCount) comidas" : nil, action: action) {
            if let kcal, let macros {
                HStack(spacing: 22) {
                    ring(kcal, macros)
                    VStack(spacing: 11) {
                        row("Proteína", macros.p, Palette.macros[0])
                        row("Hidratos", macros.c, Palette.macros[1])
                        row("Grasas", macros.f, Palette.macros[2])
                    }
                }
            } else {
                HStack(spacing: 18) {
                    ring(nil, MacroSum(p: 30, c: 40, f: 13)).scaleEffect(0.75).frame(width: 84, height: 84)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Calcula tus macros").font(.apHeadline).foregroundStyle(Palette.foreground)
                        Text("Pon tu peso y tendrás las calorías de cada día.").font(.apSubhead).foregroundStyle(Palette.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
            }
            if mealCount > 0, !offersPlus {
                HStack(spacing: 6) {
                    ForEach(0..<mealCount, id: \.self) { Capsule().fill($0 < mealsDone ? Palette.brandGold : Palette.foreground.opacity(0.14)).frame(height: 6) }
                }
                .accessibilityHidden(true)
            }
            if offersPlus {
                HStack(spacing: 12) {
                    Text("Tus comidas del día, ya preparadas").font(.apSubhead).foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Text("Ver Plus").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
                }
                .padding(.top, 14)
                .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
            }
        }
    }

    private func row(_ name: String, _ grams: Double, _ color: Color) -> some View {
        HStack(spacing: 9) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(name).font(.apSubhead).foregroundStyle(Palette.foreground)
            Spacer(minLength: 4)
            Text("\(NumberText.grouped(grams)) g").font(.apHeadline.monospacedDigit()).foregroundStyle(Palette.foreground)
        }
    }

    private func ring(_ kcal: Int?, _ m: MacroSum) -> some View {
        let parts = [m.p * 4, m.c * 4, m.f * 9], total = max(1, parts.reduce(0, +))
        return ZStack {
            ForEach(0..<3, id: \.self) { i in
                let start = parts[..<i].reduce(0, +) / total
                Circle().trim(from: start + 0.022, to: max(start + 0.022, start + parts[i] / total - 0.022))
                    .stroke(Palette.macros[i], style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            if let kcal {
                VStack(spacing: 0) {
                    Text(NumberText.grouped(Double(kcal))).font(.inter(size: 22, weight: .bold, relativeTo: .title2).monospacedDigit()).foregroundStyle(Palette.foreground)
                    Text("kcal").font(.apCaption).foregroundStyle(Palette.muted)
                }
                .minimumScaleFactor(0.7).lineLimit(1).padding(14)
            } else {
                Image(systemName: "fork.knife").font(.system(size: 28)).foregroundStyle(Palette.foreground)
            }
        }
        .padding(5).frame(width: 112, height: 112)
    }
}

/// Tu físico según el último escáner (`HomeScanCard` en la web): la nota, cuánto ha cambiado y cuándo fue. Sin escáneres, la invitación.
struct HomeScanCard: View {
    let userId: UUID?
    let action: () -> Void

    struct Last: Codable, Equatable { let score: Double; let previous: Double?; let date: Date }
    @State private var last: Last?

    private static func key(_ id: UUID) -> String { "home-scan|\(id.uuidString.lowercased())" }
    /// Cuándo fue el último, para recordarte repetirlo a las cuatro semanas.
    static func lastDate(_ id: UUID) -> Date? { Snapshots.load(Last.self, key(id))?.date }

    static func lastScore(_ id: UUID) -> Double? { Snapshots.load(Last.self, key(id))?.score }

    private func load() async {
        guard let userId else { return }
        if last == nil { last = Snapshots.load(Last.self, Self.key(userId)) }
        struct Row: Decodable { let physique: Double?; let taken_at: String }
        guard let rows: [Row] = try? await Backend.client.from("scan_history").select("physique, taken_at")
            .eq("user_id", value: userId).order("taken_at", ascending: false).limit(6).execute().value else { return }
        let scored = rows.filter { $0.physique != nil }
        guard let first = scored.first, let score = first.physique else { last = nil; return }
        let date = ISODate.parse(first.taken_at) ?? Date()
        let next = Last(score: score, previous: scored.dropFirst().first?.physique, date: date)
        last = next
        Snapshots.save(next, Self.key(userId))
    }

    private func one(_ value: Double) -> String { String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",") }

    private func ago(_ date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: date), to: Date()).day ?? 0
        return days <= 0 ? "Hoy" : days == 1 ? "Ayer" : days < 28 ? "Hace \(days) días" : "Toca repetirlo"
    }

    var body: some View {
        ProgressPanel(title: "Escáner", detail: last.map { ago($0.date) }, action: action) {
            HStack(spacing: 18) {
                if let last {
                    ZStack {
                        Circle().stroke(Palette.foreground.opacity(0.14), lineWidth: 9)
                        Circle().trim(from: 0, to: min(1, last.score / 10)).stroke(Palette.brandGold, style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(-90))
                        Text(one(last.score)).font(.inter(size: 22, weight: .bold, relativeTo: .title2).monospacedDigit()).foregroundStyle(Palette.foreground)
                    }
                    .padding(5).frame(width: 84, height: 84)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Nota de tu físico").font(.apHeadline).foregroundStyle(Palette.foreground)
                        if let previous = last.previous, last.score - previous >= 0.05 {
                            Label("+\(one(last.score - previous)) desde el anterior", systemImage: "arrow.up").font(.apSubhead.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.brandGold)
                        } else {
                            Text("Repítelo cada cuatro semanas.").font(.apSubhead).foregroundStyle(Palette.muted)
                        }
                    }
                } else {
                    HStack(spacing: 4) {
                        MuscleBodyFigure(back: false, primary: ["Pecho", "Hombros", "Cuádriceps"], synergists: ["Core", "Bíceps"], accent: Palette.brandGold)
                        MuscleBodyFigure(back: true, primary: ["Espalda", "Glúteos"], synergists: ["Isquiotibiales", "Gemelos"], accent: Palette.brandGold)
                    }
                    .frame(height: 104).fixedSize(horizontal: true, vertical: false).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Escanea tu físico").font(.apHeadline).foregroundStyle(Palette.foreground)
                        Text("Con una foto sabes en qué centrarte.").font(.apSubhead).foregroundStyle(Palette.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
        }
        .task(id: userId) { await load() }
    }
}
