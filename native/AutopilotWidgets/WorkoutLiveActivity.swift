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

    /// SF Pro, como toda la app (rediseño 12-2026): el nombre se mantiene por compatibilidad.
    static func inter(_ size: CGFloat, _ weight: Font.Weight = .regular,
                      relativeTo style: Font.TextStyle = .body) -> Font {
        .system(size: size, weight: weight)
    }
    static func figure(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .system(size: (size * 0.82).rounded(), weight: .bold, design: .rounded).monospacedDigit()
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
                // Entera sobre negro (antes se recortaba la máquina al llenar el cuadrado).
                Image(uiImage: img).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black)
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
                        Text(d.title).font(LA.figure(17)).foregroundStyle(Color.white).lineLimit(1)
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
        HStack(spacing: 6) {
            if display.showsRest, let range = state.restRange {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Descanso").font(LA.inter(10, .semibold)).foregroundStyle(Color.white.opacity(0.5))
                    ProgressView(timerInterval: range, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                        .progressViewStyle(.linear).tint(LA.gold).frame(maxWidth: 56).accessibilityHidden(true)
                }
                Text(timerInterval: range, pauseTime: state.pausedAt, countsDown: true, showsHours: false)
                    .font(LA.figure(22)).foregroundStyle(LA.gold).monospacedDigit()
                Spacer(minLength: 2)
                Button(intent: RestPlusIntent()) {
                    Text("+15 s").font(LA.inter(12, .bold)).foregroundStyle(Color.white)
                        .frame(height: 32).padding(.horizontal, 8)
                }.buttonStyle(.plain)
                Button(intent: SkipRestIntent()) {
                    Text("Saltar").font(LA.inter(12, .bold))
                    .foregroundStyle(Color.black)
                    .frame(height: 32).padding(.horizontal, 14)
                    .background(LA.gold, in: Capsule())
                }.buttonStyle(.plain)
            } else {
                if let w = state.weightLabel {
                    Text(w).font(LA.figure(17)).foregroundStyle(Color.white).monospacedDigit()
                    Text("Anterior").font(LA.inter(9, .medium)).foregroundStyle(Color.white.opacity(0.4))
                    Divider().frame(height: 16).opacity(0.15)
                }
                Text("\(state.currentSetReps) reps").font(LA.figure(17)).foregroundStyle(Color.white).monospacedDigit()
                Divider().frame(height: 16).opacity(0.15)
                Text("Serie \(state.setNumber)/\(state.setCount)").font(LA.figure(17)).foregroundStyle(Color.white).monospacedDigit()
                Spacer(minLength: 2)
                Button(intent: CompleteSetIntent()) {
                    Text("Serie hecha").font(LA.inter(12, .bold)).foregroundStyle(Color.black)
                        .frame(height: 32).padding(.horizontal, 14)
                        .background(LA.gold, in: Capsule())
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
                    // Timer dorado grande — protagonista visual
                    Text(timerInterval: range, pauseTime: state.pausedAt,
                         countsDown: true, showsHours: false)
                        .font(LA.figure(28))
                        .foregroundStyle(LA.gold)
                        .monospacedDigit()
                        .padding(.leading, 14)

                    // Barra bajo el número
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Descanso")
                            .font(LA.inter(11, .semibold))
                            .foregroundStyle(sec)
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
                            Text("Anterior")
                                .font(LA.inter(11, .semibold))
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
                        Text("Reps")
                            .font(LA.inter(11, .semibold))
                            .foregroundStyle(sec)
                    }

                    sep.frame(width: 1, height: 22).padding(.horizontal, 8)

                    // Botones de acción — compactos
                    HStack(spacing: 6) {
                        Button(intent: RestPlusIntent()) {
                            // Texto suelto, como en el tracker (rediseño 12-2026).
                            Text("+15 s")
                                .font(LA.inter(12, .bold))
                                .foregroundStyle(ink)
                                .frame(height: 32).padding(.horizontal, 6)
                        }.buttonStyle(.plain)

                        Button(intent: SkipRestIntent()) {
                            Text("Saltar")
                                .font(LA.inter(12, .bold))
                                .foregroundStyle(dark ? Color.black : Color.white)
                                .frame(height: 32).padding(.horizontal, 14)
                                .background(LA.gold, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                    .padding(.trailing, 14)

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
        // Cristal oscuro (rediseño 12-2026): sin fondo propio, el tinte translúcido de la actividad y un
        // brillo dorado muy tenue abajo, como la pestaña activa de la barra.
        .background {
            RadialGradient(colors: [LA.gold.opacity(0.16), .clear], center: .bottom, startRadius: 0, endRadius: 220)
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .combine)
    }
}
