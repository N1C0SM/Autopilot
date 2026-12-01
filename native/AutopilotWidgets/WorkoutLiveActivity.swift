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
    static var title: LocalizedStringResource = "Saltar descanso"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult { .result() }
}
struct RestMinusIntent: AppIntent {
    static var title: LocalizedStringResource = "−15 s"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult { .result() }
}
struct PauseWorkoutIntent: AppIntent {
    static var title: LocalizedStringResource = "Pausar"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult { .result() }
}

// MARK: - Live Activity widget

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes,
                           state: context.state,
                           isStale: context.isStale)
                // Sin transparencia: fondo sólido adaptativo gestionado dentro de LockScreenView.
                .activityBackgroundTint(Color(UIColor.systemBackground))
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

    var restOver: Bool  { isStale && state.pausedAt == nil && state.restEndsAt != nil }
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

// MARK: - Pantalla de bloqueo (oscuro Y claro)

private struct LockScreenView: View {
    let attributes: WorkoutActivityAttributes
    let state: WorkoutActivityAttributes.WorkoutState
    let isStale: Bool

    @Environment(\.colorScheme) private var scheme

    private var dark: Bool { scheme == .dark }

    // Colores según modo
    private var card:   Color { dark ? LA.cardDark   : LA.cardLight   }
    private var ink:    Color { dark ? LA.inkDark     : LA.inkLight    }
    private var sec:    Color { dark ? LA.secondaryDark : LA.secondaryLight }
    private var chip:   Color { dark ? LA.chipDark    : LA.chipLight   }
    private var bord:   Color { dark ? LA.borderDark  : LA.borderLight }
    private var sep:    Color { dark ? LA.sepDark     : LA.sepLight    }

    var body: some View {
        let d = Display(state: state, isStale: isStale)

        VStack(alignment: .leading, spacing: 0) {

            // ── ROW 1: foto + nombre + elapsed ────────────────────────────
            HStack(alignment: .center, spacing: 10) {

                ActivityThumbnail(size: 46) {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(chip)
                        .overlay(APMark(width: 18))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("\(attributes.sessionTitle) · Ej. \(state.exerciseNumber)/\(state.exerciseCount)")
                        .font(LA.inter(10, .semibold)).foregroundStyle(sec).lineLimit(1)
                    Text(d.title)
                        .font(LA.inter(15, .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.8)
                    Group {
                        if let next = state.nextExerciseName, !d.finished {
                            Text("Sig: \(next)")
                        } else {
                            Text(d.statusShort)
                        }
                    }
                    .font(LA.inter(11, .medium)).foregroundStyle(sec).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                ElapsedTimer(state: state)
                    .font(LA.figure(19))
                    .foregroundStyle(state.elapsedFrozenAt == nil ? ink : sec)
                    .frame(maxWidth: 76, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .padding(.top, 13)
            .padding(.bottom, 10)

            // ── SEPARADOR ──────────────────────────────────────────────────
            sep.frame(height: 1).padding(.horizontal, 14)

            // ── ROW 2: stats clave de la serie ─────────────────────────────
            // El diferenciador: peso anterior + reps + serie sin abrir la app.
            if !d.finished {
                HStack(spacing: 0) {
                    LSStatBlock(value: state.weightLabel ?? "—", label: "kg ant.", accent: true,  ink: ink, sec: sec)
                    sep.frame(width: 1, height: 26)
                    LSStatBlock(value: "\(state.currentSetReps)",              label: "reps",    accent: false, ink: ink, sec: sec)
                    sep.frame(width: 1, height: 26)
                    LSStatBlock(value: "\(state.setNumber)/\(state.setCount)", label: "serie",   accent: false, ink: ink, sec: sec)
                    sep.frame(width: 1, height: 26)
                    LSStatBlock(value: "\(state.doneSets)/\(state.totalSets)", label: "sesión",  accent: false, ink: ink, sec: sec)
                }
                .padding(.vertical, 8)

                sep.frame(height: 1).padding(.horizontal, 14)
            }

            // ── ROW 3: descanso + botones interactivos ─────────────────────
            HStack(alignment: .center, spacing: 6) {

                if d.showsRest, let range = state.restRange {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("DESCANSO").font(LA.inter(9, .bold)).foregroundStyle(sec).kerning(0.6)
                        ProgressView(timerInterval: range, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                            .progressViewStyle(.linear).tint(LA.gold).frame(maxWidth: 68).accessibilityHidden(true)
                    }
                    Text(timerInterval: range, pauseTime: state.pausedAt, countsDown: true, showsHours: false)
                        .font(LA.figure(26)).foregroundStyle(LA.gold).monospacedDigit()
                    Spacer(minLength: 4)
                    // −15 s
                    Button(intent: RestMinusIntent()) {
                        Text("−15s").font(LA.inter(12, .bold)).foregroundStyle(sec)
                            .frame(height: 34).padding(.horizontal, 11)
                            .background(chip, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(bord, lineWidth: 1))
                    }.buttonStyle(.plain)
                    // Pausa
                    Button(intent: PauseWorkoutIntent()) {
                        Image(systemName: "pause.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(sec)
                            .frame(width: 34, height: 34)
                            .background(chip, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(bord, lineWidth: 1))
                    }.buttonStyle(.plain)
                    // ✓ Hecho
                    Button(intent: SkipRestIntent()) {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                            Text("Hecho").font(LA.inter(12, .bold))
                        }
                        .foregroundStyle(dark ? Color.black : Color.white)
                        .frame(height: 34).padding(.horizontal, 12)
                        .background(LA.gold, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }.buttonStyle(.plain)

                } else if d.restOver {
                    Text(WorkoutActivityText.nextSet).font(LA.inter(13, .semibold)).foregroundStyle(LA.gold)
                    Spacer()
                    Button(intent: OpenAutopilotIntent()) {
                        Image(systemName: "arrow.up.forward.app.fill").font(.system(size: 15)).foregroundStyle(LA.gold)
                    }.buttonStyle(.plain)

                } else if d.finished {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(WorkoutActivityText.finished).font(LA.inter(13, .semibold)).foregroundStyle(ink)
                        Text(WorkoutActivityText.progress(state)).font(LA.inter(12)).foregroundStyle(sec)
                    }
                    Spacer()
                    ProgressView(value: Double(state.doneSets), total: Double(max(state.totalSets, 1)))
                        .progressViewStyle(.linear).tint(LA.gold).frame(maxWidth: 72).accessibilityHidden(true)

                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(state.doneSets) de \(state.totalSets) series".uppercased())
                            .font(LA.inter(9, .bold)).foregroundStyle(sec).kerning(0.6)
                        ProgressView(value: Double(state.doneSets), total: Double(max(state.totalSets, 1)))
                            .progressViewStyle(.linear).tint(LA.gold).frame(maxWidth: 90).accessibilityHidden(true)
                    }
                    Spacer(minLength: 4)
                    Button(intent: PauseWorkoutIntent()) {
                        Image(systemName: d.paused ? "play.fill" : "pause.fill")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(sec)
                            .frame(width: 34, height: 34)
                            .background(chip, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(bord, lineWidth: 1))
                    }.buttonStyle(.plain)
                    Button(intent: OpenAutopilotIntent()) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.forward.app.fill").font(.system(size: 11))
                            Text("Abrir").font(LA.inter(12, .semibold))
                        }.foregroundStyle(LA.gold)
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        // Fondo sólido: oscuro negro, claro blanco roto — sin transparencia.
        .background(card)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Stat block

private struct LSStatBlock: View {
    let value: String
    let label: String
    let accent: Bool
    let ink: Color
    let sec: Color

    var body: some View {
        VStack(spacing: 1) {
            Text(value)
                .font(LA.figure(19))
                .foregroundStyle(accent ? LA.gold : ink)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
            Text(label)
                .font(LA.inter(9, .semibold))
                .foregroundStyle(sec).kerning(0.3).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }
}
