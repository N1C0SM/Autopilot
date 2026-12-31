import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI
import UIKit

// MARK: - Tokens de marca

private enum LA {
    // Dorado: más brillante en oscuro, más sobrio en claro.
    static let gold = Color(uiColor: UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.654, green: 0.710, blue: 0.450, alpha: 1)
            : UIColor(red: 0.444, green: 0.517, blue: 0.243, alpha: 1)
    })

    static let inkDark       = Color.white
    static let inkLight      = Color(red: 0.055, green: 0.055, blue: 0.067)

    // Chips / separadores
    static let chipDark    = Color(white: 1, opacity: 0.09)
    static let chipLight   = Color(white: 0, opacity: 0.07)
    static let sepDark     = Color(white: 1, opacity: 0.08)
    static let sepLight   = Color(white: 0, opacity: 0.07)

    /// SF Pro, como toda la app (rediseño 12-2026): el nombre se mantiene por compatibilidad.
    static func inter(_ size: CGFloat, _ weight: Font.Weight = .regular,
                      relativeTo style: Font.TextStyle = .body) -> Font {
        .system(size: size, weight: weight)
    }
    static func figure(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        // SF Pro como en la app (las cifras de Hoy, Progreso y el entreno no usan la redondeada).
        .system(size: (size * 0.82).rounded(), weight: .bold).monospacedDigit()
    }
}

// MARK: - Respaldo sin foto (icono neutro, nunca la marca)

private struct IslandFallback: View {
    var size: CGFloat
    var body: some View {
        Image(systemName: "figure.strengthtraining.traditional")
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(LA.gold)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - Miniatura del ejercicio (disco compartido del App Group)

private struct ActivityThumbnail<Fallback: View>: View {
    let size: CGFloat
    let data: Data?
    @ViewBuilder var fallback: () -> Fallback

    private var image: UIImage? {
        // La isla compacta, de los bytes del estado; en grande, el PNG del App Group, reducido al hueco exacto:
        // el sistema no dibuja una imagen mayor que su sitio (salía un cuadrado gris).
        if size <= 30, let data, let img = UIImage(data: data) { return img }
        if let path = WorkoutActivityThumbnail.fileURL?.path, let img = UIImage(contentsOfFile: path) {
            let top = max(img.size.width, img.size.height), target = size * 3
            guard top > target else { return img }
            return img.preparingThumbnail(of: CGSize(width: img.size.width * target / top, height: img.size.height * target / top)) ?? img
        }
        return data.flatMap(UIImage.init(data:))
    }

    var body: some View {
        Group {
            if let img = image {
                // Ficha clara: la figura es oscura y sobre negro no se distinguía.
                Image(uiImage: img).resizable().scaledToFit()
                    .padding(size > 30 ? size * 0.07 : 0)
                    .frame(width: size, height: size)
                    .background(Color(red: 0.949, green: 0.933, blue: 0.894))
            } else {
                fallback()
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - Widget bundle

/// El de dinero solo existe en el móvil de quien administra: a los demás ni se les ofrece.
@main
struct AutopilotWidgetMain {
    @MainActor static func main() {
        if MoneySnapshot.load() != nil { AdminWidgetBundle.main() } else { AutopilotWidgetBundle.main() }
    }
}

struct AdminWidgetBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
        StreakWidget()
        SessionWidget()
        MealWidget()
        MoneyWidget()
    }
}

struct AutopilotWidgetBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
        StreakWidget()
        SessionWidget()
        MealWidget()
    }
}

// MARK: - AppIntents interactivos

// Los intents interactivos viven en WorkoutActivityAttributes.swift (app y extensión).

// MARK: - Live Activity widget

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes,
                           state: context.state,
                           isStale: context.isStale)
                // Sin `activityBackgroundTint`: solo así iOS pone su cristal, el mismo de las notificaciones. Con un tinte
                // propio, aunque sea translúcido, lo quita y el fondo de pantalla se come el texto. Tampoco se fuerza el
                // modo oscuro: el sistema dice si el cristal quedó claro u oscuro.
        } dynamicIsland: { context in
            let s = context.state
            let d = Display(state: s, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ActivityThumbnail(size: 56, data: s.thumbnailData) { IslandFallback(size: 56) }
                        .padding(.leading, 4).padding(.top, 2)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 6) {
                        ElapsedTimer(state: s)
                            .font(LA.figure(16))
                            .foregroundStyle(s.elapsedFrozenAt == nil ? Color.white : Color.white.opacity(0.45))
                        if !d.finished { SetTools(state: s, ink: .white, size: 32) }
                    }
                    .frame(maxWidth: 76, alignment: .trailing)
                    .padding(.trailing, 4).padding(.top, 2)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 1) {
                        Text(d.title).font(LA.figure(17)).foregroundStyle(Color.white).lineLimit(1)
                        Text(d.line).font(LA.inter(12, .medium)).foregroundStyle(Color.white.opacity(0.62)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandBottom(state: s, display: d)
                }
            } compactLeading: {
                ActivityThumbnail(size: 22, data: s.thumbnailData) { IslandFallback(size: 22) }
                    .padding(.leading, 2)
            } compactTrailing: {
                Group {
                    if d.showsRest, let r = s.restRange {
                        Text(timerInterval: r, pauseTime: s.pausedAt, countsDown: true, showsHours: false)
                            .foregroundStyle(LA.gold)
                    } else {
                        ElapsedTimer(state: s)
                            .foregroundStyle(s.elapsedFrozenAt == nil ? Color.white : Color.white.opacity(0.45))
                    }
                }
                .font(LA.figure(15)).multilineTextAlignment(.trailing).frame(maxWidth: 52, alignment: .trailing)
            } minimal: {
                ActivityThumbnail(size: 22, data: s.thumbnailData) { IslandFallback(size: 22) }
            }
            .keylineTint(LA.gold)
        }
    }
}

// MARK: - Display helper

private struct Display {
    let state: WorkoutActivityAttributes.WorkoutState
    let isStale: Bool

    var restOver: Bool { isStale && state.pausedAt == nil && state.restEndsAt != nil }
    var allDone: Bool { state.allDone == true && !finished }
    var showsRest: Bool { state.isResting && !restOver && !allDone }
    var finished: Bool  { state.finishedAt != nil }
    var paused: Bool    { state.pausedAt != nil }
    var title: String   { finished ? WorkoutActivityText.finished : allDone ? "Todo hecho" : state.exerciseName }

    /// La serie que toca y lo que hiciste la última vez: lo que hace falta para decidir los kilos.
    var line: String {
        if state.saveFailed == true { return "No se ha podido guardar. Abre la app." }
        if finished || allDone { return WorkoutActivityText.progress(state) }
        let set = paused ? "\(WorkoutActivityText.paused) · \(WorkoutActivityText.setLine(state))" : WorkoutActivityText.setLine(state)
        return state.lastTime.map { "\(set) · antes \($0)" } ?? set
    }
}

// MARK: - Deshacer y pasar de ejercicio

private struct SetTools: View {
    let state: WorkoutActivityAttributes.WorkoutState
    let ink: Color
    let size: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            if state.canUndo == true { button("arrow.uturn.backward", "Deshacer la última serie", UndoSetIntent()) }
            if state.canSkip == true { button("forward.end.fill", "Siguiente ejercicio", NextExerciseIntent()) }
        }
    }

    private func button<I: LiveActivityIntent>(_ symbol: String, _ label: String, _ intent: I) -> some View {
        Button(intent: intent) {
            Image(systemName: symbol).font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(ink)
                .frame(width: size, height: size).background(ink.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// Con todo marcado: una serie más o terminar, sin abrir la app.
private struct FinishRow: View {
    let ink: Color
    let onGold: Color

    var body: some View {
        HStack(spacing: 10) {
            Button(intent: AddSetIntent()) {
                Text("Otra serie").font(LA.inter(15, .semibold)).foregroundStyle(ink)
                    .frame(maxWidth: .infinity, minHeight: 46).background(ink.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            Button(intent: FinishWorkoutIntent()) {
                Text("Terminar entreno").font(LA.inter(15, .semibold)).foregroundStyle(onGold)
                    .frame(maxWidth: .infinity, minHeight: 46).background(LA.gold, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Descanso: anillo dorado que se vacía (como el anillo de Progreso) con la cuenta atrás dentro

private struct RestRing: View {
    let range: ClosedRange<Date>
    let pausedAt: Date?
    var size: CGFloat
    var font: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(LA.gold.opacity(0.22), lineWidth: 3)
            // El sistema lo anima solo, sin actualizaciones por segundo.
            ProgressView(timerInterval: range, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                .progressViewStyle(.circular)
                .tint(LA.gold)
                .labelsHidden()
                .frame(width: size, height: size)
            Text(timerInterval: range, pauseTime: pausedAt, countsDown: true, showsHours: false)
                .font(LA.figure(font)).foregroundStyle(LA.gold).monospacedDigit()
                .multilineTextAlignment(.center)
                .frame(width: size - 8)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Cronómetro

private struct ElapsedTimer: View {
    let state: WorkoutActivityAttributes.WorkoutState
    var body: some View {
        Text(timerInterval: state.elapsedRange, pauseTime: state.elapsedFrozenAt,
             countsDown: false, showsHours: true)
            .multilineTextAlignment(.trailing)
    }
}

// MARK: - Ajuste de una cifra con −/+ (Live Activity interactiva)

private struct StepperCell<Minus: LiveActivityIntent, Plus: LiveActivityIntent>: View {
    let value: String
    let unit: String
    let minus: Minus
    let plus: Plus
    let ink: Color
    let sec: Color

    var body: some View {
        HStack(spacing: 5) {
            step("minus", "Quitar", minus)
            VStack(spacing: 0) {
                Text(value).font(LA.figure(20)).foregroundStyle(ink).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(unit).font(LA.inter(11, .semibold)).foregroundStyle(sec)
            }
            .frame(minWidth: 40)
            step("plus", "Sumar", plus)
        }
    }

    private func step<I: LiveActivityIntent>(_ symbol: String, _ verb: String, _ intent: I) -> some View {
        Button(intent: intent) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(ink)
                .frame(width: 34, height: 34)
                .background(ink.opacity(0.16), in: Circle())
        }
        .buttonStyle(.plain).accessibilityLabel("\(verb) \(unit)")
    }
}

// MARK: - Isla: fila inferior

private struct IslandBottom: View {
    let state: WorkoutActivityAttributes.WorkoutState
    let display: Display

    @ViewBuilder var body: some View {
        if display.finished { EmptyView() }
        else if display.allDone { FinishRow(ink: .white, onGold: .black) }
        else { controls }
    }

    private var controls: some View {
        // El mismo diseño que la pantalla de bloqueo: −/+ de kilos y reps y, a la derecha, «Serie hecha»
        // o la cuenta atrás del descanso (tocarla lo salta).
        HStack(spacing: 10) {
            StepperCell(value: state.currentSetWeight.isEmpty ? "—" : state.currentSetWeight, unit: "kg",
                        minus: WeightDownIntent(), plus: WeightUpIntent(), ink: .white, sec: Color.white.opacity(0.5))
            StepperCell(value: "\(state.currentSetReps)", unit: "reps",
                        minus: RepsDownIntent(), plus: RepsUpIntent(), ink: .white, sec: Color.white.opacity(0.5))
            Spacer(minLength: 2)
            if display.showsRest, let range = state.restRange {
                Button(intent: SkipRestIntent()) {
                    RestRing(range: range, pausedAt: state.pausedAt, size: 44, font: 14)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Saltar descanso")
            } else {
                Button(intent: CompleteSetIntent()) {
                    Image(systemName: "checkmark").font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(width: 44, height: 44)
                        .background(LA.gold, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Serie hecha")
            }
        }
    }
}

// MARK: - Pantalla de bloqueo — layout compacto real

private struct LockScreenView: View {
    let attributes: WorkoutActivityAttributes
    let state: WorkoutActivityAttributes.WorkoutState
    let isStale: Bool

    @Environment(\.colorScheme) private var scheme
    private var dark: Bool { scheme == .dark }

    private var ink:  Color { dark ? LA.inkDark   : LA.inkLight   }
    // Sobre cristal, el gris no se lee: la misma tinta, un poco más suave.
    private var sec:  Color { ink.opacity(0.78) }
    private var chip: Color { dark ? LA.chipDark  : LA.chipLight  }
    private var sep:  Color { dark ? LA.sepDark   : LA.sepLight   }

    var body: some View {
        let d = Display(state: state, isStale: isStale)

        VStack(alignment: .leading, spacing: 0) {

            // ── FILA 1: thumbnail · nombre · serie · elapsed ──────────────
            HStack(alignment: .center, spacing: 10) {

                // Thumbnail del ejercicio — la foto real de la biblioteca
                ActivityThumbnail(size: 44, data: state.thumbnailData) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(chip)
                        .overlay(IslandFallback(size: 16))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(d.title).font(LA.figure(20)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.75)
                    Text(d.line).font(LA.inter(13, .medium)).foregroundStyle(sec).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Entrenando, lo que se toca; con todo hecho, el tiempo.
                if d.finished || d.allDone {
                    ElapsedTimer(state: state).font(LA.figure(18)).foregroundStyle(ink).frame(maxWidth: 68, alignment: .trailing)
                }
                if !d.finished { SetTools(state: state, ink: ink, size: 36) }
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            // ── SEPARADOR ─────────────────────────────────────────────────
            sep.frame(height: 1).padding(.horizontal, 14)

            // ── FILA 2: descanso + stats + botones — TODO en una sola fila ─
            HStack(alignment: .center, spacing: 0) {

                if d.allDone {
                    FinishRow(ink: ink, onGold: dark ? .black : .white).padding(.horizontal, 14)
                } else if d.showsRest, let range = state.restRange {
                    // Descansando: el mismo diseño que trabajando (siempre el nuevo). Se puede preparar la
                    // siguiente serie con −/+ y, en lugar de «Serie hecha», la cuenta atrás en dorado:
                    // tocarla salta el descanso y «+15 s» lo alarga.
                    HStack(spacing: 10) {
                        StepperCell(value: state.currentSetWeight.isEmpty ? "—" : state.currentSetWeight, unit: "kg",
                                    minus: WeightDownIntent(), plus: WeightUpIntent(), ink: ink, sec: sec)
                        sep.frame(width: 1, height: 30)
                        StepperCell(value: "\(state.currentSetReps)", unit: "reps",
                                    minus: RepsDownIntent(), plus: RepsUpIntent(), ink: ink, sec: sec)
                        Spacer(minLength: 4)
                        VStack(spacing: 3) {
                            Button(intent: SkipRestIntent()) {
                                RestRing(range: range, pausedAt: state.pausedAt, size: 48, font: 15)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Saltar descanso")
                            Button(intent: RestPlusIntent()) {
                                Text("+15 s").font(LA.inter(11, .semibold)).foregroundStyle(sec)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)

                } else if d.finished {
                    // Terminado: sus tarjetas, en la app.
                    HStack(spacing: 10) {
                        Text("Buen trabajo. Abre la app y compártelo.").font(LA.inter(14, .medium)).foregroundStyle(sec).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer()
                        ProgressView(value: Double(state.doneSets),
                                     total: Double(max(state.totalSets, 1)))
                            .progressViewStyle(.linear)
                            .tint(LA.gold)
                            .frame(maxWidth: 80)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 14)

                } else {
                    // Trabajando, como Symmetry: peso y repeticiones de la serie que toca con −/+ a un
                    // toque y «Serie hecha» grande, sin desbloquear ni abrir la app.
                    HStack(spacing: 10) {
                        StepperCell(value: state.currentSetWeight.isEmpty ? "—" : state.currentSetWeight, unit: "kg",
                                    minus: WeightDownIntent(), plus: WeightUpIntent(), ink: ink, sec: sec)
                        sep.frame(width: 1, height: 30)
                        StepperCell(value: "\(state.currentSetReps)", unit: "reps",
                                    minus: RepsDownIntent(), plus: RepsUpIntent(), ink: ink, sec: sec)
                        Spacer(minLength: 4)
                        Button(intent: CompleteSetIntent()) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(dark ? Color.black : Color.white)
                                .frame(width: 48, height: 48)
                                .background(LA.gold, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Serie hecha")
                    }
                    .padding(.horizontal, 16)
                }
            }
            // Lo que mide con el descanso y su «+15 s»: la tarjeta no cambia de alto al marcar una serie.
            .frame(height: 64)
            .padding(.vertical, 9)
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .contain)
    }
}
