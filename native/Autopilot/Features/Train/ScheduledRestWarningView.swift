import SwiftUI

struct ScheduledRestWarningRequest: Identifiable {
    let id = UUID()
    let day: String
    let completedToday: Bool
    let nextSession: DayPlan?
    let tomorrowSession: DayPlan?
}

/// Aviso a pantalla completa para que un entreno puntual no cambie silenciosamente el plan semanal.
struct ScheduledRestWarningView: View {
    let day: String
    let completedToday: Bool
    let nextSession: DayPlan?
    let tomorrowSession: DayPlan?
    let onContinue: () -> Void
    let onEditPlan: () -> Void
    let onKeepRest: () -> Void

    private var highlightedSession: DayPlan? {
        completedToday ? (tomorrowSession ?? nextSession) : nextSession
    }

    private var nextSessionLabel: String? {
        guard let highlightedSession else { return nil }
        if completedToday, tomorrowSession != nil { return "Mañana te toca" }
        if completedToday { return "Siguiente sesión · \(highlightedSession.day)" }
        return "Siguiente en tu plan"
    }

    private var nextSessionTitle: String? {
        guard let highlightedSession else { return nil }
        let dayTitle = highlightedSession.day_title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return dayTitle.isEmpty ? highlightedSession.sessionName : dayTitle
    }

    private var nextSessionDetail: String? {
        guard let highlightedSession else { return nil }
        let muscles = highlightedSession.sessionMuscles
        return muscles.isEmpty ? highlightedSession.summaryLine : muscles
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Hoy · \(day)")
                            .font(.apFootnote.weight(.semibold))
                            .foregroundStyle(Palette.muted)
                        Spacer()
                        Button { Haptics.tap(); onKeepRest() } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                                .frame(width: 44, height: 44)
                                .background(Palette.secondary, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Cerrar")
                    }

                    RestCard(
                        title: completedToday ? "Ya has entrenado hoy" : "Hoy toca recuperar",
                        message: completedToday
                            ? "Tu sesión de hoy ya está hecha. Si entrenas otra vez, será un extra y tu rutina se queda como está."
                            : "Si entrenas hoy, será un extra: tu rutina se queda como está.",
                        wide: false,
                        kicker: "Descanso programado"
                    )

                    if let label = nextSessionLabel, let title = nextSessionTitle, let detail = nextSessionDetail {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(label)
                                .font(.apFootnote.weight(.semibold))
                                .foregroundStyle(Palette.muted)
                            Text(title)
                                .font(.apHeadline)
                                .foregroundStyle(Palette.foreground)
                                .lineLimit(2)
                            Text(detail)
                                .font(.apFootnote)
                                .foregroundStyle(Palette.muted)
                                .lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .surface(Radius.card)
                    }

                    Spacer(minLength: 16)

                    VStack(spacing: 8) {
                        Button("Entrenar hoy como extra") {
                            Haptics.tap()
                            onContinue()
                        }
                        .buttonStyle(.pill)
                        .frame(maxWidth: 560)

                        Button("Editar mi plan") {
                            Haptics.tap()
                            onEditPlan()
                        }
                        .buttonStyle(.pillSecondary)
                        .frame(maxWidth: 560)

                        Button("Dejar el descanso") {
                            Haptics.tap()
                            onKeepRest()
                        }
                        .buttonStyle(.plain)
                        .font(.apSubhead.weight(.semibold))
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .frame(maxWidth: 620, minHeight: geometry.size.height, alignment: .top)
                .frame(maxWidth: .infinity)
            }
        }
        .screenBackground()
    }
}
