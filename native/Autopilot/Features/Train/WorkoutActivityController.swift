import Foundation
#if os(iOS)
import ActivityKit
import Combine
import UIKit
#endif

/// Live Activity del entreno en curso (pantalla de bloqueo e isla dinámica del iPhone, pintada por
/// `WorkoutLiveActivity` en la extensión de widgets). Empieza con la sesión, se actualiza con cada
/// serie, ejercicio, descanso y pausa, y se termina al finalizar (se queda unos minutos en la
/// pantalla de bloqueo con el resumen) o al descartar (desaparece al momento). El tiempo y el
/// descanso los cuenta el sistema, así que no hace falta actualizarla cada segundo. Al salir del
/// entreno sin terminarlo sigue viva: la sesión sigue guardada y en marcha. En el Mac no existe y
/// todo es una llamada vacía.
@MainActor
final class WorkoutActivityController {
    static let shared = WorkoutActivityController()

    /// Al terminar, el resumen se queda este tiempo en la pantalla de bloqueo.
    static let finishedDismissal: TimeInterval = 15 * 60

    #if os(iOS)
    private var activity: Activity<WorkoutActivityAttributes>?
    private var subscription: AnyCancellable?
    private var lastState: WorkoutActivityAttributes.ContentState?
    private var trackedSessionID: String?
    /// Cola de publicaciones de la actividad (una detrás de otra) y la última pedida.
    private var updateTask: Task<Void, Never>?
    private var updateGeneration = 0
    #endif

    private init() {}

    /// Identidad de la sesión (usuario, día y fecha): volver a la misma reutiliza su actividad.
    static func sessionID(_ draft: WorkoutDraft) -> String {
        "\(draft.userId)|\(draft.day.day)|\(draft.date)"
    }

    /// Empieza (o retoma) la actividad de este entreno y la mantiene al día mientras está abierto.
    func track(_ workout: ActiveWorkout, title: String) {
        #if os(iOS)
        // Un entreno ya guardado no vuelve a empezar otra (la suya sigue con «Entreno completado»).
        guard workout.finishedAt == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let id = Self.sessionID(workout.draft)
        trackedSessionID = id
        // Solo una a la vez: la de otra sesión (un borrador sustituido) se cierra sin dejar rastro.
        for running in Activity<WorkoutActivityAttributes>.activities where running.attributes.sessionID != id {
            Task { await running.end(nil, dismissalPolicy: .immediate) }
        }
        let state = Self.state(for: workout)
        if let existing = Activity<WorkoutActivityAttributes>.activities.first(where: { $0.attributes.sessionID == id }) {
            activity = existing
            lastState = nil
            push(state, workout: workout)
        } else {
            activity = try? Activity.request(
                attributes: WorkoutActivityAttributes(sessionTitle: title, sessionID: id),
                content: ActivityContent(state: state, staleDate: Self.staleDate(state)),
                pushType: nil)
            lastState = state
            // La miniatura se escribe y después se redibuja la actividad para que la enseñe ya.
            if let created = activity {
                // En la misma fila que el resto: si ya hay un estado más nuevo, este no lo pisa.
                updateGeneration &+= 1
                let generation = updateGeneration
                let previous = updateTask
                updateTask = Task { @MainActor [weak self] in
                    await previous?.value
                    await self?.writeThumbnail(for: workout)
                    guard let self, generation == self.updateGeneration else { return }
                    await created.update(ActivityContent(state: state, staleDate: Self.staleDate(state)))
                }
            }
        }
        // Cada cambio del entreno (series, ejercicio, descanso, pausa) se lee ya asentado y solo se
        // publica si cambia lo que se ve: teclear kilos o repeticiones no la toca.
        subscription = workout.objectWillChange
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self, weak workout] _ in
                guard let self, let workout else { return }
                self.push(Self.state(for: workout), workout: workout)
            }
        #endif
    }

    /// Se cierra la pantalla del entreno sin terminarlo: la actividad sigue (el tiempo corre solo).
    func stopTracking() {
        #if os(iOS)
        subscription = nil
        #endif
    }

    /// Entreno guardado: el resumen («Entreno completado», el tiempo quieto y las series) se queda
    /// unos minutos en la pantalla de bloqueo y luego se va solo.
    func finish(_ workout: ActiveWorkout) {
        #if os(iOS)
        let id = Self.sessionID(workout.draft)
        if trackedSessionID == id {
            subscription = nil
            trackedSessionID = nil
        }
        var state = Self.state(for: workout)
        state.finishedAt = workout.finishedAt ?? Date()
        state.restStartedAt = nil
        state.restEndsAt = nil
        let ending = Self.matching(activity, sessionID: id)
        if activity?.attributes.sessionID == id {
            activity = nil
            lastState = nil
        }
        let dismissal = Date().addingTimeInterval(Self.finishedDismissal)
        Task {
            for running in ending {
                await running.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .after(dismissal))
            }
        }
        #endif
    }

    /// Al abrir la app: cierra las Live Activities que ya no tienen entreno detrás (descartado en otro
    /// dispositivo, app reinstalada o cerrada a mitad, cuenta cambiada). Las de «Entreno completado»
    /// se dejan, que se van solas; la del entreno a medias de esta cuenta se queda.
    func reconcile(userId: String?) {
        #if os(iOS)
        let current = userId.flatMap { ActiveWorkout.restore(userId: $0) }.map(Self.sessionID)
        for running in Activity<WorkoutActivityAttributes>.activities where running.activityState == .active {
            if running.content.state.finishedAt != nil { continue }
            if running.attributes.sessionID == current { continue }
            if activity?.id == running.id { activity = nil; lastState = nil }
            Task { await running.end(nil, dismissalPolicy: .immediate) }
        }
        #endif
    }

    /// Entreno descartado: la actividad desaparece al momento.
    func discard(sessionID: String) {
        #if os(iOS)
        let ending = Self.matching(activity, sessionID: sessionID)
        if trackedSessionID == sessionID {
            subscription = nil
            trackedSessionID = nil
        }
        if activity?.attributes.sessionID == sessionID {
            activity = nil
            lastState = nil
        }
        Task {
            for running in ending {
                await running.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }

    #if os(iOS)
    /// La actividad de esa sesión, incluso si la app se abrió después de crearla.
    private static func matching(_ activity: Activity<WorkoutActivityAttributes>?, sessionID: String) -> [Activity<WorkoutActivityAttributes>] {
        var matches = Activity<WorkoutActivityAttributes>.activities.filter { $0.attributes.sessionID == sessionID }
        if let activity, activity.attributes.sessionID == sessionID, !matches.contains(where: { $0.id == activity.id }) {
            matches.append(activity)
        }
        return matches
    }

    private func push(_ state: WorkoutActivityAttributes.ContentState, workout: ActiveWorkout) {
        guard let activity, state != lastState else { return }
        // El ejercicio cambió (no solo una serie u otro dato): la miniatura compartida se renueva
        // antes de publicar el estado, así el widget la encuentra ya actualizada al redibujar.
        let exerciseChanged = state.exerciseName != lastState?.exerciseName
        lastState = state
        let content = ActivityContent(state: state, staleDate: Self.staleDate(state))
        // Antes la foto se escribía en paralelo y la actividad podía redibujarse con la del ejercicio
        // anterior: ahora primero la foto y después el estado.
        // En fila y en orden: antes cada cambio iba en su propia tarea y una que esperaba la miniatura
        // podía llegar después de otra más nueva, y la actividad «volvía a lo anterior».
        let previous = updateTask
        updateGeneration &+= 1
        let generation = updateGeneration
        updateTask = Task { @MainActor [weak self] in
            await previous?.value
            if exerciseChanged { await self?.writeThumbnail(for: workout) }
            // Si mientras tanto llegó un estado más nuevo, se publica ese (nunca uno viejo encima).
            guard let self, generation == self.updateGeneration else { return }
            await activity.update(content)
        }
    }

    /// Lado (en puntos) de la miniatura de la Live Activity: grande para máxima fidelidad en la isla
    /// dinámica y en la pantalla de bloqueo.
    private static let thumbnailSide: CGFloat = 256

    /// Descarga (o lee de la caché ya decodificada por el resto de la app) la foto del ejercicio
    /// actual, la reescala a tamaño de miniatura y la escribe en el contenedor compartido con la
    /// extensión de widgets. Sin foto (o sin App Group disponible) no se escribe nada: el widget cae
    /// a su fondo neutro sin romper el layout.
    private func writeThumbnail(for workout: ActiveWorkout) async {
        guard let file = WorkoutActivityThumbnail.fileURL else { return }
        // La versión anterior era JPEG (sin transparencia): se retira para no dejar el cuadrado opaco.
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent().appendingPathComponent("live-activity-thumb.jpg"))
        // El medio administrado por apariencia (`exercise_media`) puede tener la foto aunque el plan
        // no la traiga: se pide antes de resolver, como hace la ficha.
        await LightMedia.shared.refresh()
        // Sin foto se borra la anterior: nunca la miniatura de otro ejercicio.
        guard let url = Self.currentExercisePhotoURL(for: workout) else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        // La caché de imágenes puede no decodificar la figura (WebP): si falla, se descarga y se decodifica
        // directamente, para que la isla nunca se quede con el icono por un fallo de caché.
        var image = await ImageCache.shared.load(url, maxSide: Self.thumbnailSide)
        if image == nil,
           let (raw, response) = try? await URLSession.shared.data(from: url),
           (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true {
            image = PlatformImage(data: raw)
        }
        guard let image,
              let data = Self.trimmedThumbnailData(from: image, side: Int(Self.thumbnailSide))
                ?? image.pngData() ?? image.jpegData(compressionQuality: 0.92) else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        do {
            try data.write(to: file, options: .atomic)
        } catch { try? FileManager.default.removeItem(at: file) }
    }

    /// Recorta solo el margen transparente del artwork: la figura completa queda visible y gana
    /// tamaño en la isla compacta, donde el sistema solo reserva 22 puntos.
    private static func trimmedThumbnailData(from image: UIImage, side: Int) -> Data? {
        guard side > 0, let source = image.cgImage else { return nil }
        let canvas = CGRect(x: 0, y: 0, width: side, height: side)
        let scale = min(canvas.width / CGFloat(source.width), canvas.height / CGFloat(source.height))
        let fitted = CGRect(
            x: (canvas.width - CGFloat(source.width) * scale) / 2,
            y: (canvas.height - CGFloat(source.height) * scale) / 2,
            width: CGFloat(source.width) * scale,
            height: CGFloat(source.height) * scale
        )
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let cropped = pixels.withUnsafeMutableBytes { buffer -> CGImage? in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return nil }
            context.clear(canvas)
            context.draw(source, in: fitted)
            context.flush()

            var minX = side
            var minY = side
            var maxX = -1
            var maxY = -1
            for y in 0..<side {
                for x in 0..<side where buffer[x * 4 + y * side * 4 + 3] > 8 {
                    minX = min(minX, x)
                    minY = min(minY, y)
                    maxX = max(maxX, x)
                    maxY = max(maxY, y)
                }
            }
            guard maxX >= minX, maxY >= minY, let rendered = context.makeImage() else { return nil }

            let padding = max(4, Int((CGFloat(max(maxX - minX + 1, maxY - minY + 1)) * 0.06).rounded(.up)))
            let x = max(0, minX - padding)
            let y = max(0, minY - padding)
            let right = min(side, maxX + padding + 1)
            let bottom = min(side, maxY + padding + 1)
            return rendered.cropping(to: CGRect(x: x, y: y, width: right - x, height: bottom - y))
        }
        guard let cropped else { return nil }
        return UIImage(cgImage: cropped, scale: 1, orientation: .up).pngData()
    }

    /// Botón de la Live Activity con la pantalla del entreno cerrada (en Inicio, en otra app o con la
    /// app cerrada): se aplica al borrador guardado y se actualiza la actividad, sin abrir nada.
    /// Con la pantalla abierta devuelve `false` y lo hace ella (mismo comportamiento de siempre).
    func handleHeadless(_ command: LiveActivityCommand) -> Bool {
        guard subscription == nil else { return false }
        guard let running = Activity<WorkoutActivityAttributes>.activities.first(where: { $0.activityState == .active }) else { return false }
        let userId = String(running.attributes.sessionID.split(separator: "|").first ?? "")
        guard !userId.isEmpty, let draft = ActiveWorkout.restore(userId: userId),
              Self.sessionID(draft) == running.attributes.sessionID else { return false }
        let workout = ActiveWorkout(draft: draft)
        switch command {
        case .completeSet: workout.completeLiveTarget()
        case .restPlus: workout.adjustRest(by: 15)
        case .skipRest: workout.skipRest()
        case .weightUp: workout.nudgePendingSet(weightBy: 2.5)
        case .weightDown: workout.nudgePendingSet(weightBy: -2.5)
        case .repsUp: workout.nudgePendingSet(repsBy: 1)
        case .repsDown: workout.nudgePendingSet(repsBy: -1)
        }
        workout.persistNow()
        activity = running
        lastState = nil
        push(Self.state(for: workout), workout: workout)
        return true
    }

    /// Al acabar el descanso la actividad pasa a «Siguiente serie» sin que la app tenga que despertar.
    private static func staleDate(_ state: WorkoutActivityAttributes.ContentState) -> Date? {
        state.pausedAt == nil && state.finishedAt == nil ? state.restEndsAt : nil
    }

    /// El ejercicio en el que estás ahora (o el primero con series pendientes): el mismo índice que
    /// decide la actividad y la miniatura, para no calcularlo dos veces con criterios distintos.
    private static func currentExerciseIndex(_ workout: ActiveWorkout) -> Int {
        let draft = workout.draft
        let exercises = workout.exercises
        let pending: (Int) -> Bool = { i in
            guard exercises.indices.contains(i) else { return false }
            return (draft.logs[exercises[i].name] ?? []).contains { !$0.done && $0.isWarmup != true }
        }
        let viewing = min(max(draft.currentExercise, 0), max(exercises.count - 1, 0))
        return pending(viewing) ? viewing : (exercises.indices.first(where: pending) ?? viewing)
    }

    /// Foto del ejercicio actual (la de la biblioteca si ya llegó o, mientras tanto, la que guarda el
    /// plan): la misma que pinta el carrusel del entreno, con el medio administrado por apariencia
    /// (`exercise_media`) por delante; la figura 3D propia solo si no hay ninguna imagen.
    private static func currentExercisePhotoURL(for workout: ActiveWorkout) -> URL? {
        let exercises = workout.exercises
        let index = currentExerciseIndex(workout)
        guard exercises.indices.contains(index) else { return nil }
        let exercise = exercises[index]
        let library = ExerciseLoops.shared.images[exercise.name] ?? exercise.image_url
        let shown = LightMedia.shared.pick(exercise.name, fallback: library, scheme: .dark, hero: true) ?? library
        let raw = (shown ?? "").isEmpty ? ExerciseFigure.image(name: exercise.name, muscleGroup: exercise.muscle_group) : shown
        return raw.flatMap(URL.init(string:))
    }

    /// Lo que enseña la actividad, leído del entreno: el ejercicio en el que estás (o el primero con
    /// series pendientes), «Serie X de Y» sin calentamientos, el peso y reps de la serie actual,
    /// el descanso y los tiempos.
    static func state(for workout: ActiveWorkout) -> WorkoutActivityAttributes.ContentState {
        let draft = workout.draft
        let exercises = workout.exercises
        let index = currentExerciseIndex(workout)
        let exercise = exercises.indices.contains(index) ? exercises[index] : nil
        let sets = exercise.map { (draft.logs[$0.name] ?? []).filter { $0.isWarmup != true } } ?? []
        let setCount = max(sets.count, 1)
        let doneInExercise = sets.filter(\.done).count
        let name = exercise.map { workout.swaps[$0.name] ?? $0.name } ?? draft.day.title

        // La serie que toca ahora: peso (lo que el atleta puso o lo que trae de la sesión anterior)
        // y reps objetivo. Es el dato más útil de la isla: sin abrir la app.
        // La misma serie que tocan los botones (`liveTarget`): lo que se ve es lo que se ajusta.
        let target = workout.liveTarget()
        let currentSet: SetLog? = {
            if let target, target.exercise.name == exercise?.name { return draft.logs[target.exercise.name]?[target.set] }
            return sets.indices.contains(min(doneInExercise, setCount - 1)) ? sets[min(doneInExercise, setCount - 1)] : nil
        }()
        let currentWeight = currentSet?.weight ?? exercise?.weight ?? ""
        let currentReps   = currentSet?.reps   ?? exercise?.repsTarget ?? 10

        // Siguiente ejercicio de la sesión (si no es el último).
        let nextName: String? = {
            guard index + 1 < exercises.count else { return nil }
            return workout.swaps[exercises[index + 1].name] ?? exercises[index + 1].name
        }()

        // Superserie: el par del ejercicio actual.
        let partner: String? = {
            guard let ex = exercise else { return nil }
            let original = ex.name
            for group in (draft.supersets ?? []) {
                guard group.contains(original) else { continue }
                return group.first { $0 != original }.map { workout.swaps[$0] ?? $0 }
            }
            return nil
        }()

        let restEnd = draft.restEndsAt
        return WorkoutActivityAttributes.ContentState(
            exerciseName: name,
            exerciseNumber: exercises.isEmpty ? 1 : index + 1,
            exerciseCount: max(exercises.count, 1),
            nextExerciseName: nextName,
            supersetPartner: partner,
            setNumber: min(doneInExercise + 1, setCount),
            setCount: setCount,
            currentSetWeight: currentWeight,
            currentSetReps: currentReps,
            doneSets: workout.doneSets,
            totalSets: workout.totalSets,
            restStartedAt: restEnd.map { $0.addingTimeInterval(-TimeInterval(max(workout.restTarget, 1))) },
            restEndsAt: restEnd,
            startedAt: draft.startedAt,
            pausedAt: draft.pausedAt,
            finishedAt: nil)
    }
    #endif
}
