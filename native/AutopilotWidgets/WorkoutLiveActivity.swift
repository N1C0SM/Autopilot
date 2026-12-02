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
            ? UIColor(red: 0.776, green: 0.631, blue: 0.357, alpha: 1)
            : UIColor(red: 0.580, green: 0.420, blue: 0.110, alpha: 1)
    })

    // Superficies sólidas — sin transparencia para que se lean bien sobre cualquier fondo de pantalla.
    static let cardDark  = Color(red: 0.082, green: 0.082, blue: 0.090)   // #151517
    static let cardLight = Color(red: 0.980, green: 0.980, blue: 0.984)   // #FAFAFA

    static let inkDark       = Color.white
    static let inkLight      = Color(red: 0.055, green: 0.055, blue: 0.067)
    static let secondaryDark  = Color(white: 0.52)
    static let secondaryLight = Color(white: 0.52)

    // Chips / separadores
    static let chipDark    = Color(white: 1, opacity: 0.09)
    static let chipLight   = Color(white: 0, opacity: 0.07)
    static let borderDark  = Color(white: 1, opacity: 0.10)
    static let borderLight = Color(white: 0, opacity: 0.08)
    static let sepDark     = Color(white: 1, opacity: 0.08)
    static let sepLight   = Color(white: 0, opacity: 0.07)

    static func inter(_ size: CGFloat, _ weight: Font.Weight = .regular,
                      relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Inter", size: size, relativeTo: style).weight(weight)
    }
    static func figure(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom("BigShoulders-Bold", size: size, relativeTo: style).weight(.heavy).monospacedDigit()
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

// MARK: - Miniatura del ejercicio (disco compartido del App Group)

private struct ActivityThumbnail<Fallback: View>: View {
    let size: CGFloat
    @ViewBuilder var fallback: () -> Fallback

    private var image: UIImage? {
        guard let path = WorkoutActivityThumbnail.fileURL?.path else { return nil }
        return UIImage(contentsOfFile: path)
    }

    var body: some View {
        Group {
            if let img = image {
                Image(uiImage: img).resizable().scaledToFill()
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
    var body: some Widget { WorkoutLiveActivity() }
}

// MARK: - AppIntents interactivos

struct OpenAutopilotIntent: AppIntent {
    static var title: LocalizedStringResource = "Abrir Autopilot"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult { .result() }
}

struct SkipRestIntent: AppIntent {
    static var title: LocalizedStringResource = "Hecho · Saltar descanso"
    static var openAppWhenRun: Bool = true   // abre la app para ejecutar el comando
    func perform() async throws -> some IntentResult {
        LiveActivityCommand.skipRest.enqueue()
        return .result()
    }
}

struct RestMinusIntent: AppIntent {
    static var title: LocalizedStringResource = "−15 s al descanso"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult {
        LiveActivityCommand.restMinus.enqueue()
        return .result()
    }
}

struct PauseWorkoutIntent: AppIntent {
    static var title: LocalizedStringResource = "Pausar entreno"
    static var openAppWhenRun: Bool = true   // pausa necesita la app activa
    func perform() async throws -> some IntentResult {
        LiveActivityCommand.pause.enqueue()
        return .result()
    }
}

// MARK: - Live Activity widget

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes,
                           state: context.state,
                           isStale: context.isStale)
                // Sin transparencia: fondo sólido adaptativo gestionado dentro de LockScreenView.
                .activityBackgroundTint(.clear)
        } dynamicIsland: { context in
            let s = context.state
            let d = Display(state: s, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    APMark(width: 24)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.leading, 4).padding(.top, 4)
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
                        Text(d.title).font(LA.inter(13, .bold)).foregroundStyle(Color.white).lineLimit(1)
                        Text(d.statusShort).font(LA.inter(10, .medium)).foregroundStyle(Color.white.opacity(0.45)).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandBottom(state: s, display: d).padding(.horizontal, 8).padding(.bottom, 4)
                }
            } compactLeading: {
                ActivityThumbnail(size: 22) { APMark(width: 22) }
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
                APMark(width: 20)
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

// MARK: - Cronómetro

private struct ElapsedTimer: View {
    let state: WorkoutActivityAttributes.WorkoutState
    var body: some View {
        Text(timerInterval: state.elapsedRange, pauseTime: state.elapsedFrozenAt,
             countsDown: false, showsHours: true)
            .multilineTextAlignment(.trailing)
    }
}

// MARK: - Isla: fila inferior

private struct IslandBottom: View {
    let state: WorkoutActivityAttributes.WorkoutState
    let display: Display

    var body: some View {
        HStack(spacing: 6) {
            if display.showsRest, let range = state.restRange {
                VStack(alignment: .leading, spacing: 3) {
                    Text("DESCANSO").font(LA.inter(7, .bold)).foregroundStyle(Color.white.opacity(0.4)).kerning(0.5)
                    ProgressView(timerInterval: range, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                        .progressViewStyle(.linear).tint(LA.gold).frame(maxWidth: 56).accessibilityHidden(true)
                }
                Text(timerInterval: range, pauseTime: state.pausedAt, countsDown: true, showsHours: false)
                    .font(LA.figure(22)).foregroundStyle(LA.gold).monospacedDigit()
                Spacer(minLength: 2)
                Button(intent: RestMinusIntent()) {
                    Text("−15s").font(LA.inter(10, .bold)).foregroundStyle(Color.white.opacity(0.45))
                        .frame(height: 26).padding(.horizontal, 8)
                        .background(LA.chipDark, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }.buttonStyle(.plain)
                Button(intent: SkipRestIntent()) {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                        Text("Hecho").font(LA.inter(10, .bold))
                    }
                    .foregroundStyle(Color.black)
                    .frame(height: 26).padding(.horizontal, 10)
                    .background(LA.gold, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }.buttonStyle(.plain)
            } else {
                if let w = state.weightLabel {
                    Text(w).font(LA.figure(17)).foregroundStyle(LA.gold).monospacedDigit()
                    Text("ant.").font(LA.inter(9, .medium)).foregroundStyle(Color.white.opacity(0.4))
                    Divider().frame(height: 16).opacity(0.15)
                }
                Text("\(state.currentSetReps) reps").font(LA.figure(17)).foregroundStyle(Color.white).monospacedDigit()
                Divider().frame(height: 16).opacity(0.15)
                Text("S \(state.setNumber)/\(state.setCount)").font(LA.figure(17)).foregroundStyle(Color.white).monospacedDigit()
                Spacer(minLength: 2)
                Button(intent: OpenAutopilotIntent()) {
                    Image(systemName: "arrow.up.forward.app.fill").font(.system(size: 14)).foregroundStyle(LA.gold)
                }.buttonStyle(.plain)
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
                ActivityThumbnail(size: 44) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(chip)
                        .overlay(APMark(width: 16))
                }

                // Info central
                VStack(alignment: .leading, spacing: 1) {
                    // Nombre + número de serie en la misma línea
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(d.title)
                            .font(LA.inter(14, .bold))
                            .foregroundStyle(ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        // Serie actual en dorado — dato más útil
                        Text("S\(state.setNumber)/\(state.setCount)")
                            .font(LA.inter(12, .semibold))
                            .foregroundStyle(LA.gold)
                            .monospacedDigit()
                    }
                    // Sesión + siguiente ejercicio
                    Text(d.finished
                         ? WorkoutActivityText.progress(state)
                         : state.nextExerciseName.map { "Sig: \($0)" } ?? d.statusShort)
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
                    // Timer dorado grande — protagonista visual
                    Text(timerInterval: range, pauseTime: state.pausedAt,
                         countsDown: true, showsHours: false)
                        .font(LA.figure(28))
                        .foregroundStyle(LA.gold)
                        .monospacedDigit()
                        .padding(.leading, 14)

                    // Barra bajo el número
                    VStack(alignment: .leading, spacing: 3) {
                        Text("DESCANSO")
                            .font(LA.inter(8, .bold))
                            .foregroundStyle(sec)
                            .kerning(0.5)
                        ProgressView(timerInterval: range, countsDown: true) {
                            EmptyView()
                        } currentValueLabel: {
                            EmptyView()
                        }
                        .progressViewStyle(.linear)
                        .tint(LA.gold)
                        .frame(maxWidth: 60)
                        .accessibilityHidden(true)
                    }
                    .padding(.leading, 8)

                    Spacer(minLength: 6)

                    // Peso anterior — el dato diferenciador
                    if let w = state.weightLabel {
                        VStack(spacing: 1) {
                            Text(w)
                                .font(LA.figure(15))
                                .foregroundStyle(ink)
                                .monospacedDigit()
                            Text("ant.")
                                .font(LA.inter(8, .semibold))
                                .foregroundStyle(sec)
                        }
                        sep.frame(width: 1, height: 22).padding(.horizontal, 8)
                    }

                    // Reps objetivo
                    VStack(spacing: 1) {
                        Text("\(state.currentSetReps)")
                            .font(LA.figure(15))
                            .foregroundStyle(ink)
                            .monospacedDigit()
                        Text("reps")
                            .font(LA.inter(8, .semibold))
                            .foregroundStyle(sec)
                    }

                    sep.frame(width: 1, height: 22).padding(.horizontal, 8)

                    // Botones de acción — compactos
                    HStack(spacing: 6) {
                        Button(intent: RestMinusIntent()) {
                            Text("−15s")
                                .font(LA.inter(11, .bold))
                                .foregroundStyle(sec)
                                .frame(height: 32).padding(.horizontal, 10)
                                .background(chip, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(bord, lineWidth: 1))
                        }.buttonStyle(.plain)

                        Button(intent: SkipRestIntent()) {
                            Text("Hecho")
                                .font(LA.inter(11, .bold))
                                .foregroundStyle(dark ? Color.black : Color.white)
                                .frame(height: 32).padding(.horizontal, 12)
                                .background(LA.gold, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }.buttonStyle(.plain)
                    }
                    .padding(.trailing, 14)

                } else if d.finished {
                    // Resumen final
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(WorkoutActivityText.finished)
                                .font(LA.inter(13, .semibold))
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
                    // Trabajando — peso · reps · serie · progreso · pausa/abrir
                    Group {
                        if let w = state.weightLabel {
                            VStack(spacing: 1) {
                                Text(w).font(LA.figure(16)).foregroundStyle(LA.gold).monospacedDigit()
                                Text("ant.").font(LA.inter(8, .semibold)).foregroundStyle(sec)
                            }
                            .padding(.leading, 14)
                            sep.frame(width: 1, height: 22).padding(.horizontal, 8)
                        }
                        VStack(spacing: 1) {
                            Text("\(state.currentSetReps)").font(LA.figure(16)).foregroundStyle(ink).monospacedDigit()
                            Text("reps").font(LA.inter(8, .semibold)).foregroundStyle(sec)
                        }
                        sep.frame(width: 1, height: 22).padding(.horizontal, 8)
                        VStack(spacing: 1) {
                            Text("\(state.setNumber)/\(state.setCount)").font(LA.figure(16)).foregroundStyle(ink).monospacedDigit()
                            Text("serie").font(LA.inter(8, .semibold)).foregroundStyle(sec)
                        }
                        sep.frame(width: 1, height: 22).padding(.horizontal, 8)
                        VStack(spacing: 1) {
                            Text("\(state.doneSets)/\(state.totalSets)").font(LA.figure(16)).foregroundStyle(ink).monospacedDigit()
                            Text("sesión").font(LA.inter(8, .semibold)).foregroundStyle(sec)
                        }
                    }

                    Spacer(minLength: 6)

                    HStack(spacing: 6) {
                        Button(intent: PauseWorkoutIntent()) {
                            Image(systemName: d.paused ? "play.fill" : "pause.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(sec)
                                .frame(width: 32, height: 32)
                                .background(chip, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(bord, lineWidth: 1))
                        }.buttonStyle(.plain)

                        Button(intent: OpenAutopilotIntent()) {
                            Image(systemName: "arrow.up.forward.app.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(LA.gold)
                                .frame(width: 32, height: 32)
                        }.buttonStyle(.plain)
                    }
                    .padding(.trailing, 14)
                }
            }
            .frame(minHeight: 52)
            .padding(.vertical, 9)
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 1))
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .combine)
    }
}
