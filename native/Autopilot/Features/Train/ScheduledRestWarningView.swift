import SwiftUI

struct ScheduledRestWarningRequest: Identifiable {
    let id = UUID()
    let day: String
    let completedToday: Bool
    let nextSession: DayPlan?
    let tomorrowSession: DayPlan?
}

/// La pantera te riñe como una madre si quieres entrenar en tu día de descanso. Mismos textos que `SCOLDING` en la web.
enum RestScolding {
    static let rest = (title: "¿Tú qué haces aquí? Hoy descansas.", detail: "Que también descansando se progresa. Come bien, bebe agua y esta noche, pronto a la cama.")
    static let done = (title: "¿Otra vez? ¡Si ya has entrenado!", detail: "Que te he visto. Ahora a comer algo, a beber agua y a descansar.")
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
        return "Lo próximo que te toca"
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
        NavigationStack { GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    let scolding = completedToday ? RestScolding.done : RestScolding.rest
                    Spacer(minLength: 0)
                    PantherSays(panther: "pantera-alto", title: scolding.title, detail: scolding.detail, big: true, height: 264)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)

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

                    VStack(spacing: 8) {
                        Button("Vale, descanso") {
                            Haptics.tap()
                            onKeepRest()
                        }
                        .buttonStyle(.pill)
                        .frame(maxWidth: 560)

                        Button("Entrenar igual") {
                            Haptics.tap()
                            onContinue()
                        }
                        .buttonStyle(.pillSecondary)
                        .frame(maxWidth: 560)

                        Button("Editar mi semana") {
                            Haptics.tap()
                            onEditPlan()
                        }
                        .buttonStyle(.plain)
                        .font(.apSubhead.weight(.semibold))
                        .foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity, minHeight: 44)

                        Text("Si entrenas, cuenta como extra. Tu rutina no cambia.")
                            .font(.apFootnote).foregroundStyle(Palette.muted)
                            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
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
        .navigationTitle(day)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { onKeepRest() } } }
        }
    }
}
