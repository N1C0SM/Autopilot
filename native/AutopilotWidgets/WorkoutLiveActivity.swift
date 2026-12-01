import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI
import UIKit

// MARK: - Tokens de marca

private enum LA {
    // Dorado adaptativo: en oscuro el #C6A15B de la marca, en claro el #9A7220 que contrasta.
    static let gold = Color(light: Color(red: 0.604, green: 0.447, blue: 0.126),
                            dark:  Color(red: 0.776, green: 0.631, blue: 0.357))
    static let ink       = Color.primary
    static let secondary = Color.secondary
    static let dim       = Color.primary.opacity(0.28)   // iconos y controles secundarios
    static let surface   = Color.primary.opacity(0.07)   // fondo de chips
    static let border    = Color.primary.opacity(0.08)   // borde de chips

    static func inter(_ size: CGFloat, _ weight: Font.Weight = .regular,
                      relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Inter", size: size, relativeTo: style).weight(weight)
    }
    // Cifras tabulares en Big Shoulders (igual que `font-figure` en la web).
    static func figure(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom("BigShoulders-Bold", size: size, relativeTo: style).weight(.heavy).monospacedDigit()
    }
}

// Color con variante claro/oscuro sin importar el módulo de la app.
private extension Color {
    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light) })
    }
}

// MARK: - AP mark

private struct APMark: View {
    var width: CGFloat
    var body: some View {
        ZStack {
            BrandShape(part: .a).fill(LA.gold)
            BrandShape(part: .p).fill(LA.gold)
        }
        .frame(width: width, height: width * 500 / 916)
        .accessibilityHidden(true)
    }
}

// MARK: - Miniatura del ejercicio (lectura síncrona del App Group)

private struct ActivityThumbnail<Fallback: View>: View {
    let size: CGFloat
    @ViewBuilder var fallback: () -> Fallback

    private var image: UIImage? {
        guard let path = WorkoutActivityThumbnail.fileURL?.path else { return nil }
        return UIImage(contentsOfFile: path)
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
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
    }
}

// MARK: - AppIntents interactivos

/// Abre la app directamente en el entreno.
struct OpenAutopilotIntent: AppIntent {
    static var title: LocalizedStringResource = "Abrir Autopilot"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult { .result() }
}

/// Salta el descanso / arranca la siguiente serie desde la isla o la pantalla de bloqueo.
/// Abre la app con un deeplink: la app lo intercepta en `onOpenURL` y ejecuta la acción.
struct SkipRestIntent: AppIntent {
    static var title: LocalizedStringResource = "Saltar descanso"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult { .result() }
}

/// Resta 15 s al descanso.
struct RestMinusIntent: AppIntent {
    static var title: LocalizedStringResource = "−15 s al descanso"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult { .result() }
}

/// Pausa / reanuda la sesión.
struct PauseWorkoutIntent: AppIntent {
    static var title: LocalizedStringResource = "Pausar entreno"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult { .result() }
}

// MARK: - Live Activity

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes,
                           state: context.state,
                           isStale: context.isStale)
                .activityBackgroundTint(.clear)
                .activitySystemActionForegroundColor(LA.gold)
        } dynamicIsland: { context in
            let state   = context.state
            let display = Display(state: state, isStale: context.isStale)
            return DynamicIsland {
                // Isla expandida
                DynamicIslandExpandedRegion(.leading) {
                    APMark(width: 26)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.leading, 4)
                        .padding(.top, 2)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ElapsedTimer(state: state)
                        .font(LA.figure(20))
                        .foregroundStyle(state.elapsedFrozenAt == nil ? LA.ink : LA.secondary)
                        .frame(maxWidth: 80, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.trailing, 4)
                        .padding(.top, 2)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 1) {
                        Text(display.title)
                            .font(LA.inter(14, .bold))
                            .foregroundStyle(LA.ink)
                            .lineLimit(1)
                        Text(display.statusShort)
                            .font(LA.inter(11, .medium))
                            .foregroundStyle(LA.secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandBottomRow(state: state, display: display)
                        .padding(.horizontal, 6)
                        .padding(.bottom, 2)
                }
            } compactLeading: {
                ActivityThumbnail(size: 22) { APMark(width: 22) }
                    .padding(.leading, 2)
            } compactTrailing: {
                Group {
                    if display.showsRest, let range = state.restRange {
                        Text(timerInterval: range, pauseTime: state.pausedAt,
                             countsDown: true, showsHours: false)
                            .foregroundStyle(LA.gold)
                    } else {
                        ElapsedTimer(state: state)
                            .foregroundStyle(state.elapsedFrozenAt == nil ? LA.ink : LA.secondary)
                    }
                }
                .font(LA.figure(15))
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 50, alignment: .trailing)
            } minimal: {
                APMark(width: 20)
            }
            .keylineTint(LA.gold)
        }
    }
}

// MARK: - Display helper (misma lógica en todas las vistas)

private struct Display {
    let state: WorkoutActivityAttributes.WorkoutState
    let isStale: Bool

    var restOver: Bool  { isStale && state.pausedAt == nil && state.restEndsAt != nil }
    var showsRest: Bool { state.isResting && !restOver }
    var finished: Bool  { state.finishedAt != nil }
    var paused: Bool    { state.pausedAt != nil }

    var title: String { finished ? WorkoutActivityText.finished : state.exerciseName }

    /// Línea corta para la isla compacta/expandida center.
    var statusShort: String {
        if finished { return WorkoutActivityText.progress(state) }
        if paused   { return "En pausa · \(WorkoutActivityText.setLine(state))" }
        return "\(WorkoutActivityText.setLine(state)) · Ej. \(state.exerciseNumber)/\(state.exerciseCount)"
    }

    /// Línea completa para la pantalla de bloqueo.
    var statusFull: String {
        if finished { return WorkoutActivityText.progress(state) }
        var parts: [String] = []
        if paused { parts.append(WorkoutActivityText.paused) }
        parts.append(WorkoutActivityText.setLine(state))
        parts.append(WorkoutActivityText.exerciseLine(state))
        if state.supersetPartner != nil { parts.append("Superserie") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Cronómetro de sesión

private struct ElapsedTimer: View {
    let state: WorkoutActivityAttributes.WorkoutState
    var body: some View {
        Text(timerInterval: state.elapsedRange,
             pauseTime: state.elapsedFrozenAt,
             countsDown: false, showsHours: true)
            .multilineTextAlignment(.trailing)
    }
}

// MARK: - Isla: fila inferior (descanso + controles)

private struct IslandBottomRow: View {
    let state: WorkoutActivityAttributes.WorkoutState
    let display: Display

    var body: some View {
        if display.showsRest, let range = state.restRange {
            HStack(alignment: .center, spacing: 8) {
                // Label + barra
                VStack(alignment: .leading, spacing: 4) {
                    Text(WorkoutActivityText.rest.uppercased())
                        .font(LA.inter(8, .bold))
                        .foregroundStyle(LA.secondary)
                        .kerning(0.6)
                    ProgressView(timerInterval: range, countsDown: true) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.linear)
                    .tint(LA.gold)
                    .frame(width: 64)
                    .accessibilityHidden(true)
                }
                // Timer
                Text(timerInterval: range, pauseTime: state.pausedAt,
                     countsDown: true, showsHours: false)
                    .font(LA.figure(24))
                    .foregroundStyle(LA.gold)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()

                Spacer(minLength: 4)

                // −15s
                Button(intent: RestMinusIntent()) {
                    Text("−15s")
                        .font(LA.inter(11, .bold))
                        .foregroundStyle(LA.dim)
                        .frame(height: 28)
                        .padding(.horizontal, 10)
                        .background(LA.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(LA.border, lineWidth: 1))
                }
                .buttonStyle(.plain)

                // ✓ Hecho
                Button(intent: SkipRestIntent()) {
                    Label("Hecho", systemImage: "checkmark")
                        .font(LA.inter(11, .bold))
                        .foregroundStyle(Color.black)
                        .frame(height: 28)
                        .padding(.horizontal, 10)
                        .background(LA.gold, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        } else if !display.finished {
            HStack(alignment: .center) {
                // Stats: peso · reps · serie
                if let w = state.weightLabel {
                    StatChip(value: w, label: "anterior")
                    Divider().frame(height: 20).opacity(0.15)
                }
                StatChip(value: "\(state.currentSetReps)", label: "reps")
                Divider().frame(height: 20).opacity(0.15)
                StatChip(value: "\(state.setNumber)/\(state.setCount)", label: "serie")
                Spacer(minLength: 4)
                // Abrir app
                Button(intent: OpenAutopilotIntent()) {
                    Image(systemName: "arrow.up.forward.app.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(LA.gold)
                }
                .buttonStyle(.plain)
            }
        } else {
            // Terminado: texto de resumen
            Text(display.statusFull)
                .font(LA.inter(12, .medium))
                .foregroundStyle(LA.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct StatChip: View {
    let value: String
    let label: String
    var body: some View {
        VStack(spacing: 0) {
            Text(value)
                .font(LA.figure(15))
                .foregroundStyle(LA.ink)
                .monospacedDigit()
                .lineLimit(1)
            Text(label)
                .font(LA.inter(8, .semibold))
                .foregroundStyle(LA.secondary)
                .kerning(0.4)
        }
        .frame(minWidth: 36)
    }
}

// MARK: - Pantalla de bloqueo

private struct LockScreenView: View {
    let attributes: WorkoutActivityAttributes
    let state: WorkoutActivityAttributes.WorkoutState
    let isStale: Bool

    var body: some View {
        let display = Display(state: state, isStale: isStale)
        VStack(alignment: .leading, spacing: 0) {

            // ROW 1 — thumbnail + info de ejercicio + cronómetro
            HStack(alignment: .center, spacing: 10) {
                // Foto del ejercicio (la misma que en el tracker)
                ActivityThumbnail(size: 50) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                        .overlay(APMark(width: 20))
                }

                VStack(alignment: .leading, spacing: 1) {
                    // Sesión + ejercicio
                    Text("\(attributes.sessionTitle) · Ej. \(state.exerciseNumber)/\(state.exerciseCount)")
                        .font(LA.inter(10, .semibold))
                        .foregroundStyle(LA.secondary)
                        .lineLimit(1)
                    // Nombre del ejercicio
                    Text(display.title)
                        .font(LA.inter(16, .bold))
                        .foregroundStyle(LA.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    // Serie · siguiente
                    if let next = state.nextExerciseName, !display.finished {
                        Text("Sig: \(next)")
                            .font(LA.inter(11, .medium))
                            .foregroundStyle(LA.secondary)
                            .lineLimit(1)
                    } else {
                        Text(display.statusFull)
                            .font(LA.inter(11, .medium))
                            .foregroundStyle(display.paused ? LA.ink : LA.secondary)
                            .lineLimit(1)
                    }
                    // Superserie
                    if let partner = state.supersetPartner, !display.finished {
                        Text("Superserie con \(partner)")
                            .font(LA.inter(11, .semibold))
                            .foregroundStyle(LA.gold)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Cronómetro de sesión
                ElapsedTimer(state: state)
                    .font(LA.figure(20))
                    .foregroundStyle(state.elapsedFrozenAt == nil ? LA.ink : LA.secondary)
                    .frame(maxWidth: 80, alignment: .trailing)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 10)

            Divider().opacity(0.08).padding(.horizontal, 16)

            // ROW 2 — Stats clave de la serie: peso anterior · reps objetivo · serie · sesión
            // Esto es lo que distingue Autopilot de todas las demás apps de gym:
            // el atleta ve qué tiene que levantar sin desbloquear el móvil.
            if !display.finished {
                HStack(spacing: 0) {
                    LSStatBlock(
                        value: state.weightLabel ?? "—",
                        label: "kg · anterior",
                        accent: true
                    )
                    LSStatDivider()
                    LSStatBlock(
                        value: "\(state.currentSetReps)",
                        label: "reps objetivo",
                        accent: false
                    )
                    LSStatDivider()
                    LSStatBlock(
                        value: "\(state.setNumber)/\(state.setCount)",
                        label: "serie",
                        accent: false
                    )
                    LSStatDivider()
                    LSStatBlock(
                        value: "\(state.doneSets)/\(state.totalSets)",
                        label: "sesión",
                        accent: false
                    )
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 8)

                Divider().opacity(0.08).padding(.horizontal, 16)
            }

            // ROW 3 — Descanso + controles interactivos (o progreso si terminó)
            HStack(alignment: .center, spacing: 7) {
                if display.showsRest, let range = state.restRange {
                    // Label + barra
                    VStack(alignment: .leading, spacing: 5) {
                        Text(WorkoutActivityText.rest.uppercased())
                            .font(LA.inter(9, .bold))
                            .foregroundStyle(LA.secondary)
                            .kerning(0.7)
                        ProgressView(timerInterval: range, countsDown: true) {
                            EmptyView()
                        } currentValueLabel: {
                            EmptyView()
                        }
                        .progressViewStyle(.linear)
                        .tint(LA.gold)
                        .frame(maxWidth: 72)
                        .accessibilityHidden(true)
                    }
                    // Countdown dorado
                    Text(timerInterval: range, pauseTime: state.pausedAt,
                         countsDown: true, showsHours: false)
                        .font(LA.figure(28))
                        .foregroundStyle(LA.gold)
                        .monospacedDigit()

                    Spacer(minLength: 4)

                    // −15s
                    Button(intent: RestMinusIntent()) {
                        Text("−15s")
                            .font(LA.inter(12, .bold))
                            .foregroundStyle(LA.dim)
                            .frame(height: 36)
                            .padding(.horizontal, 12)
                            .background(LA.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LA.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    // ⏸ Pausa
                    Button(intent: PauseWorkoutIntent()) {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(LA.dim)
                            .frame(width: 36, height: 36)
                            .background(LA.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LA.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    // ✓ Hecho — salta descanso y arranca la siguiente serie
                    Button(intent: SkipRestIntent()) {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                            Text("Hecho")
                                .font(LA.inter(12, .bold))
                        }
                        .foregroundStyle(Color.black)
                        .frame(height: 36)
                        .padding(.horizontal, 14)
                        .background(LA.gold, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)

                } else if display.restOver {
                    // Descanso terminado: próxima serie
                    Text(WorkoutActivityText.nextSet)
                        .font(LA.inter(13, .semibold))
                        .foregroundStyle(LA.gold)
                    Spacer()
                    Button(intent: OpenAutopilotIntent()) {
                        Label("Abrir", systemImage: "arrow.up.forward.app")
                            .font(LA.inter(12, .semibold))
                            .foregroundStyle(LA.gold)
                    }
                    .buttonStyle(.plain)

                } else if display.finished {
                    // Resumen final
                    VStack(alignment: .leading, spacing: 4) {
                        Text(WorkoutActivityText.finished)
                            .font(LA.inter(13, .semibold))
                            .foregroundStyle(LA.ink)
                        Text(WorkoutActivityText.progress(state))
                            .font(LA.inter(12))
                            .foregroundStyle(LA.secondary)
                    }
                    Spacer()
                    ProgressView(value: Double(state.doneSets), total: Double(max(state.totalSets, 1)))
                        .progressViewStyle(.linear)
                        .tint(LA.gold)
                        .frame(maxWidth: 80)
                        .accessibilityHidden(true)

                } else {
                    // Trabajando: progreso de sesión + abrir app
                    VStack(alignment: .leading, spacing: 4) {
                        Text(WorkoutActivityText.progress(state).uppercased())
                            .font(LA.inter(9, .bold))
                            .foregroundStyle(LA.secondary)
                            .kerning(0.7)
                        ProgressView(value: Double(state.doneSets), total: Double(max(state.totalSets, 1)))
                            .progressViewStyle(.linear)
                            .tint(LA.gold)
                            .frame(maxWidth: 100)
                            .accessibilityHidden(true)
                    }
                    Spacer()
                    // ⏸ Pausa
                    Button(intent: PauseWorkoutIntent()) {
                        Image(systemName: display.paused ? "play.fill" : "pause.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(LA.dim)
                            .frame(width: 36, height: 36)
                            .background(LA.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LA.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    // Abrir app
                    Button(intent: OpenAutopilotIntent()) {
                        Label("Abrir", systemImage: "arrow.up.forward.app")
                            .font(LA.inter(12, .semibold))
                            .foregroundStyle(LA.gold)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Piezas de la fila de stats

private struct LSStatBlock: View {
    let value: String
    let label: String
    let accent: Bool

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(LA.figure(21))
                .foregroundStyle(accent ? LA.gold : LA.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(LA.inter(9, .semibold))
                .foregroundStyle(LA.secondary)
                .kerning(0.4)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }
}

private struct LSStatDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.07))
            .frame(width: 1, height: 28)
    }
}
