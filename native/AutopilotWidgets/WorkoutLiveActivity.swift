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

    // Superficies sólidas — sin transparencia para que se lean bien sobre cualquier fondo de pantalla.
    static let cardDark  = Color(red: 0.082, green: 0.082, blue: 0.090)   // #151517
    static let cardLight = Color(red: 0.980, green: 0.980, blue: 0.984)   // #FAFAFA

    static let inkDark       = Color.white
    static let inkLight      = Color(red: 0.055, green: 0.055, blue: 0.067)
    static let secondaryDark  = Color(red: 0.645, green: 0.626, blue: 0.575)
    static let secondaryLight = Color(red: 0.378, green: 0.361, blue: 0.322)

    // Chips / separadores
    static let chipDark    = Color(white: 1, opacity: 0.09)
    static let chipLight   = Color(white: 0, opacity: 0.07)
    static let borderDark  = Color(white: 1, opacity: 0.10)
    static let borderLight = Color(white: 0, opacity: 0.08)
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

@main
struct AutopilotWidgetBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
        StreakWidget()
        SessionWidget()
        RingsWidget()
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
                // Negro de marca en los dos modos del sistema: los colores se resuelven en oscuro.
                .environment(\.colorScheme, .dark)
                // Cristal, como las Live Activities de Apple: el sistema desenfoca el fondo de pantalla
                // detrás de un tinte negro translúcido (antes, negro macizo con filo).
                .activityBackgroundTint(Color.black.opacity(0.42))
        } dynamicIsland: { context in
            let s = context.state
            let d = Display(state: s, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ActivityThumbnail(size: 56, data: s.thumbnailData) { IslandFallback(size: 56) }
                        .padding(.leading, 4).padding(.top, 2)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ElapsedTimer(state: s)
                        .font(LA.figure(18))
                        .foregroundStyle(s.elapsedFrozenAt == nil ? Color.white : Color.white.opacity(0.45))
                        .frame(maxWidth: 72, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.trailing, 4).padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 1) {
                        Text(d.title).font(LA.figure(17)).foregroundStyle(Color.white).lineLimit(1)
                        Text(d.statusShort).font(LA.inter(10, .medium)).foregroundStyle(Color.white.opacity(0.45)).lineLimit(1)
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
    var showsRest: Bool { state.isResting && !restOver }
    var finished: Bool  { state.finishedAt != nil }
    var paused: Bool    { state.pausedAt != nil }
    var title: String   { finished ? WorkoutActivityText.finished : state.exerciseName }

    var statusShort: String {
        if finished { return WorkoutActivityText.progress(state) }
        if paused   { return "En pausa · \(WorkoutActivityText.setLine(state))" }
        return "\(WorkoutActivityText.setLine(state)) · Ej. \(state.exerciseNumber)/\(state.exerciseCount)"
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
        HStack(spacing: 8) {
            step("minus", minus)
            VStack(spacing: 0) {
                Text(value).font(LA.figure(20)).foregroundStyle(ink).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(unit).font(LA.inter(11, .semibold)).foregroundStyle(sec)
            }
            .frame(minWidth: 34)
            step("plus", plus)
        }
    }

    private func step<I: LiveActivityIntent>(_ symbol: String, _ intent: I) -> some View {
        Button(intent: intent) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(ink)
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.14), in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Isla: fila inferior

private struct IslandBottom: View {
    let state: WorkoutActivityAttributes.WorkoutState
    let display: Display

    var body: some View {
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

    private var bg:   Color { dark ? LA.cardDark  : LA.cardLight  }
    private var ink:  Color { dark ? LA.inkDark   : LA.inkLight   }
    private var sec:  Color { dark ? LA.secondaryDark : LA.secondaryLight }
    private var chip: Color { dark ? LA.chipDark  : LA.chipLight  }
    private var bord: Color { dark ? LA.borderDark : LA.borderLight }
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

                // Info central
                VStack(alignment: .leading, spacing: 1) {
                    // Nombre + número de serie en la misma línea
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(d.title)
                            .font(LA.figure(19))
                            .foregroundStyle(ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        // Serie actual: solo mientras se entrena (al terminar lo dice la fila de abajo).
                        if !d.finished {
                            Text("\(state.setNumber)/\(state.setCount)")
                                .font(LA.figure(17))
                                .foregroundStyle(ink.opacity(0.85))
                                .monospacedDigit()
                        }
                    }
                    // Siguiente ejercicio (al terminar, la sesión ya está en la fila de abajo).
                    Text(d.finished
                         ? "Buen trabajo"
                         : d.showsRest ? "\(WorkoutActivityText.rest) · \(d.statusShort)"
                         : state.nextExerciseName.map { "Después: \($0)" } ?? d.statusShort)
                        .font(LA.inter(11))
                        .foregroundStyle(sec)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Cronómetro de sesión
                ElapsedTimer(state: state)
                    .font(LA.figure(18))
                    .foregroundStyle(state.elapsedFrozenAt == nil ? ink : sec)
                    .frame(maxWidth: 68, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            // ── SEPARADOR ─────────────────────────────────────────────────
            sep.frame(height: 1).padding(.horizontal, 14)

            // ── FILA 2: descanso + stats + botones — TODO en una sola fila ─
            // Inspirado en Symmetry: información densa + controles en la misma banda.
            HStack(alignment: .center, spacing: 0) {

                if d.showsRest, let range = state.restRange {
                    // Descansando: el mismo diseño que trabajando (siempre el nuevo). Se puede preparar la
                    // siguiente serie con −/+ y, en lugar de «Serie hecha», la cuenta atrás en dorado:
                    // tocarla salta el descanso y «+15 s» lo alarga.
                    HStack(spacing: 14) {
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
                    // Resumen final
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(WorkoutActivityText.finished)
                                .font(LA.figure(18))
                                .foregroundStyle(ink)
                            Text(WorkoutActivityText.progress(state))
                                .font(LA.inter(11))
                                .foregroundStyle(sec)
                        }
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
                    HStack(spacing: 14) {
                        StepperCell(value: state.currentSetWeight.isEmpty ? "—" : state.currentSetWeight, unit: "kg",
                                    minus: WeightDownIntent(), plus: WeightUpIntent(), ink: ink, sec: sec)
                        sep.frame(width: 1, height: 30)
                        StepperCell(value: "\(state.currentSetReps)", unit: "reps",
                                    minus: RepsDownIntent(), plus: RepsUpIntent(), ink: ink, sec: sec)
                        Spacer(minLength: 4)
                        Button(intent: CompleteSetIntent()) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(Color.black)
                                .frame(width: 48, height: 48)
                                .background(LA.gold, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Serie hecha")
                    }
                    .padding(.horizontal, 16)
                }
            }
            .frame(minHeight: 52)
            .padding(.vertical, 9)
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .combine)
    }
}
