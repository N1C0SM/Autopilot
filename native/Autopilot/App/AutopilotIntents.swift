import AppIntents
import SwiftUI

/// Siri, Atajos y el botón Acción (Fase 3, 12-2026): empezar el entreno de hoy o volver al que está a
/// medias sin buscar la app. Abre Autopilot y usa los mismos caminos que el menú y la barra de abajo
/// (`HomeView.pendingStartToday` aguanta aunque la app arranque en frío).
struct StartTodayWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Empezar el entreno de hoy"
    static let description = IntentDescription("Abre Autopilot y empieza la sesión de hoy de tu plan.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        HomeView.pendingStartToday = true
        NotificationCenter.default.post(name: .startTodayWorkout, object: nil)
        return .result()
    }
}

struct ResumeWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Continuar el entreno"
    static let description = IntentDescription("Abre Autopilot en el entreno que dejaste a medias.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .goToSection, object: AppSection.home)
        // La pantalla de Hoy tiene que estar delante para abrir el borrador.
        try? await Task.sleep(for: .milliseconds(300))
        NotificationCenter.default.post(name: .resumeActiveWorkout, object: nil)
        return .result()
    }
}

struct AutopilotShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartTodayWorkoutIntent(),
                    phrases: ["Empieza mi entreno en \(.applicationName)",
                              "Empezar el entreno de hoy en \(.applicationName)",
                              "Entrenar con \(.applicationName)"],
                    shortTitle: "Entreno de hoy",
                    systemImageName: "figure.strengthtraining.traditional")
        AppShortcut(intent: ResumeWorkoutIntent(),
                    phrases: ["Continúa mi entreno en \(.applicationName)",
                              "Seguir entrenando con \(.applicationName)"],
                    shortTitle: "Continuar entreno",
                    systemImageName: "play.fill")
    }
}
