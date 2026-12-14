import SwiftUI

/// La biblioteca de ejercicios se relee sola, sin reinstalar ni recompilar la app: lo que se cambie
/// en Admin → Ejercicios (foto, animación, clip, versiones clara/oscura o transparente) aparece al
/// abrir la app y al volver a ella. Lo ya pintado se queda hasta que llega lo nuevo, para que ninguna
/// miniatura parpadee, y lo que se haya quitado en Admin deja de enseñarse.
///
/// Es el mismo criterio que la web, donde cada pantalla lee la biblioteca al entrar. Aquí hace falta
/// además al volver a primer plano porque las vistas siguen vivas en memoria (la app se queda días
/// abierta en segundo plano).
private struct ExerciseLibrarySyncModifier: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .task { await sync() }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task { await sync() }
            }
    }

    private func sync() async {
        await LightMedia.shared.refresh()
        await ExerciseLoops.shared.refreshIfStale()
    }
}

extension View {
    /// Relee Admin → Ejercicios al abrir la app y cada vez que vuelve a primer plano.
    func syncExerciseLibrary() -> some View { modifier(ExerciseLibrarySyncModifier()) }
}
