import Foundation
#if os(iOS)
import ActivityKit
import Combine
import SwiftUI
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
    /// El entreno que tiene la pantalla abierta: los botones trabajan sobre él.
    private weak var tracked: ActiveWorkout?
    /// Terminado desde la pantalla de bloqueo: al abrir la app salen sus tarjetas.
    private var finishedHere: ActiveWorkout?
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
        tracked = workout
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
            // La miniatura se escribe y después se redibuja la actividad con thumbnailVersion > 0
            // para que el widget la relea desde disco (la isla compacta cachea el render inicial).
            // No participamos en la cola updateGeneration: este update siempre se publica,
            // aunque llegue después de uno más nuevo — solo actualiza la foto, no el estado del entreno.
            if let created = activity {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let result = await self.writeThumbnail(for: workout)
                    guard result.version > 0 else { return }
                    var withThumb = self.lastState ?? state
                    withThumb.thumbnailVersion = result.version
                    withThumb.thumbnailData = result.data
                    self.lastState = withThumb
                    await created.update(ActivityContent(state: withThumb, staleDate: Self.staleDate(withThumb)))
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
        tracked = nil
        #endif
    }

    /// La actividad arranca antes de que la biblioteca termine de cargar. Se fuerza una segunda
    /// resolución de la imagen al llegar las URLs administradas y se publica el estado para que la
    /// Dynamic Island pinte la foto, no el fallback inicial.
    func refreshThumbnail(for workout: ActiveWorkout) {
        #if os(iOS)
        guard activity != nil else { return }
        lastState = nil
        push(Self.state(for: workout), workout: workout)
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
        guard activity != nil, state != lastState else { return }
        let exerciseChanged = state.exerciseName != lastState?.exerciseName
        // Preservar la versión de miniatura ya publicada: state(for:) siempre arranca en 0,
        // pero si el ejercicio no cambió la foto es la misma y no hay que sobreescribir con 0.
        var state = state
        if !exerciseChanged, let v = lastState?.thumbnailVersion, v > 0 {
            state.thumbnailVersion = v
            state.thumbnailData = lastState?.thumbnailData
        }
        lastState = state
        let previous = updateTask
        updateGeneration &+= 1
        let generation = updateGeneration
        updateTask = Task { @MainActor [weak self] in
            await previous?.value
            guard let self else { return }
            guard let activity = self.activity else { return }
            var published = state
            if exerciseChanged {
                let result = await self.writeThumbnail(for: workout)
                if result.version > 0 {
                    published.thumbnailVersion = result.version
                    published.thumbnailData = result.data
                    self.lastState = published
                }
            }
            // Si mientras tanto llegó un estado más nuevo, se publica ese (nunca uno viejo encima).
            guard generation == self.updateGeneration else {
                print("🏝️ [push] generación \(generation) obsoleta (actual \(self.updateGeneration)), descartando")
                return
            }
            print("🏝️ [push] publicando — ejercicio: \(published.exerciseName), thumbV: \(published.thumbnailVersion)")
            await activity.update(ActivityContent(state: published, staleDate: Self.staleDate(published)))
        }
    }

    /// Lado en píxeles de la miniatura: 56 pt a 3×, lo mayor que se pinta. Una imagen más grande que su hueco no la dibuja
    /// el sistema en una Live Activity: salía un cuadrado gris.
    private static let thumbnailSide: CGFloat = 168

    /// Contador persistido en el App Group: sube cada vez que se escribe un PNG nuevo.
    /// El widget lo recibe en el ContentState y iOS lo fuerza a rerenderizar desde disco.
    private static let thumbnailVersionKey = "la_thumb_version"
    private static var thumbnailVersionDefaults: UserDefaults? {
        UserDefaults(suiteName: WorkoutActivityThumbnail.appGroupID)
    }
    private static func nextThumbnailVersion() -> Int {
        let v = (thumbnailVersionDefaults?.integer(forKey: thumbnailVersionKey) ?? 0) + 1
        thumbnailVersionDefaults?.set(v, forKey: thumbnailVersionKey)
        return v
    }

    /// Descarga (o lee de la caché ya decodificada por el resto de la app) la foto del ejercicio
    /// actual, la reescala a tamaño de miniatura y la escribe en el contenedor compartido con la
    /// extensión de widgets. Devuelve la versión nueva (para meterla en el ContentState y forzar
    /// rerenderizado) o nil si no hay foto.
    @discardableResult
    private func writeThumbnail(for workout: ActiveWorkout) async -> (version: Int, data: Data?) {
        guard let file = WorkoutActivityThumbnail.fileURL else {
            print("🏝️ [thumb] fileURL nil — App Group no disponible")
            return (0, nil)
        }
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent().appendingPathComponent("live-activity-thumb.jpg"))
        // LightMedia ya debería estar cargado por la app; si no, se usa lo que haya en caché
        // sin esperar — evita bloquear el arranque del entreno.
        // Figura nueva incluida en la app (fondo transparente): un fotograma de su animación propia,
        // nunca la foto antigua. Sus direcciones `apfigura://` no se descargan, así que se lee del bundle.
        var image: PlatformImage? = await Self.bundledFigureImage(for: workout)
        var url: URL? = nil
        if image == nil {
            url = Self.currentExercisePhotoURL(for: workout)
            guard let url else {
                print("🏝️ [thumb] currentExercisePhotoURL nil — ejercicio sin foto")
                try? FileManager.default.removeItem(at: file)
                return (0, nil)
            }
            print("🏝️ [thumb] URL: \(url)")
            image = await ImageCache.shared.load(url, maxSide: Self.thumbnailSide)
        }
        if image == nil, let url {
            print("🏝️ [thumb] caché miss, descargando directamente…")
            if let (raw, response) = try? await URLSession.shared.data(from: url),
               (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true {
                image = PlatformImage(data: raw)
                print("🏝️ [thumb] descarga \(image == nil ? "falló" : "OK") (\(raw.count) bytes)")
            } else {
                print("🏝️ [thumb] descarga falló (red o HTTP error)")
            }
        } else {
            print("🏝️ [thumb] imagen desde caché OK")
        }
        // La subida en Admin, con el músculo en oliva como en el resto de la app.
        if let url, let raw = image, let cg = raw.cgImage, let toned = ImageRenderer(content: Image(decorative: cg, scale: 1).artTone(url)).cgImage {
            image = UIImage(cgImage: toned)
        }
        guard let image,
              let pngData = Self.trimmedThumbnailData(from: image, side: Int(Self.thumbnailSide))
                ?? image.pngData() else {
            print("🏝️ [thumb] no se pudo codificar la imagen")
            try? FileManager.default.removeItem(at: file)
            return (0, nil)
        }
        // PNG en disco para pantalla de bloqueo e isla expandida.
        try? pngData.write(to: file, options: .atomic)
        // La de la isla compacta viaja dentro del estado (límite de 4 KB): 66 px, lo justo para 22 pt a 3×.
        let inlineData = Self.inlineThumbnail(PlatformImage(data: pngData) ?? image)
        let v = Self.nextThumbnailVersion()
        print("🏝️ [thumb] ✅ PNG \(pngData.count) bytes, inline \(inlineData?.count ?? 0) bytes → v\(v)")
        return (v, inlineData)
    }

    /// Sobre la misma ficha clara que pinta el widget; baja la calidad hasta que quepa.
    private static func inlineThumbnail(_ image: UIImage) -> Data? {
        let side: CGFloat = 66, format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        let small = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            UIColor(red: 0.949, green: 0.933, blue: 0.894, alpha: 1).setFill(); context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            let scale = min((side - 6) / image.size.width, (side - 6) / image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
        return [0.6, 0.45, 0.3, 0.15].lazy.compactMap { small.jpegData(compressionQuality: $0) }.first { $0.count < 2000 }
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

    /// Botón de la Live Activity: sobre el entreno abierto o, si no lo hay (en otra app, app cerrada), sobre el
    /// borrador guardado. Vuelve cuando la actividad ya enseña el cambio, para que iOS no suspenda la app antes.
    func handle(_ command: LiveActivityCommand) async {
        guard let workout = tracked ?? restored() else { return }
        switch command {
        case .completeSet: workout.completeLiveTarget()
        case .restPlus: workout.adjustRest(by: 15)
        case .skipRest: workout.skipRest()
        case .weightUp: workout.nudgePendingSet(weightBy: 2.5)
        case .weightDown: workout.nudgePendingSet(weightBy: -2.5)
        case .repsUp: workout.nudgePendingSet(repsBy: 1)
        case .repsDown: workout.nudgePendingSet(repsBy: -1)
        case .undo: workout.undoLastSet()
        case .nextExercise: workout.nextLiveExercise()
        case .addSet: workout.addLiveSet()
        case .finish: await finishFromLockScreen(workout); return
        }
        workout.persistNow()
        push(Self.state(for: workout), workout: workout)
        await updateTask?.value
    }

    /// El borrador guardado del entreno que enseña la actividad.
    private func restored() -> ActiveWorkout? {
        guard let running = Activity<WorkoutActivityAttributes>.activities.first(where: { $0.activityState == .active }) else { return nil }
        let userId = String(running.attributes.sessionID.split(separator: "|").first ?? "")
        guard !userId.isEmpty, let draft = ActiveWorkout.restore(userId: userId),
              Self.sessionID(draft) == running.attributes.sessionID else { return nil }
        let workout = ActiveWorkout(draft: draft)
        if let id = UUID(uuidString: userId) { workout.previous = TrainingRepo.previousOnDisk(userId: id, exercises: workout.exercises.map(\.name)) }
        if activity?.id != running.id { activity = running; lastState = nil }
        return workout
    }

    private func finishFromLockScreen(_ workout: ActiveWorkout) async {
        guard workout.liveTarget() == nil, workout.doneSets > 0, !workout.saving, workout.finishedAt == nil,
              let userId = UUID(uuidString: workout.draft.userId) else { return }
        if workout.isPaused { workout.togglePause() }
        let open = tracked === workout
        if open {
            // La pantalla está abierta: lo guarda ella y deja puestas las tarjetas.
            NotificationCenter.default.post(name: .finishWorkout, object: nil)
            for _ in 0..<75 where workout.finishedAt == nil && workout.saveError == nil { try? await Task.sleep(for: .milliseconds(200)) }
            return
        }
        guard await workout.finish(userId: userId, rpe: nil) else {
            var state = Self.state(for: workout)
            state.saveFailed = true
            push(state, workout: workout)
            await updateTask?.value
            return
        }
        finish(workout)
        finishedHere = workout
        NotificationCenter.default.post(name: .refreshSection, object: nil)
    }

    /// Las tarjetas del entreno terminado sin abrir la app, una sola vez.
    func takeFinished() -> ActiveWorkout? {
        defer { finishedHere = nil }
        return finishedHere
    }

    /// Al acabar el descanso la actividad pasa a «Siguiente serie» sin que la app tenga que despertar.
    private static func staleDate(_ state: WorkoutActivityAttributes.ContentState) -> Date? {
        state.pausedAt == nil && state.finishedAt == nil ? state.restEndsAt : nil
    }

    /// El ejercicio en el que estás ahora (o el primero con series pendientes): el mismo índice que
    /// decide la actividad y la miniatura, para no calcularlo dos veces con criterios distintos.
    private static func currentExerciseIndex(_ workout: ActiveWorkout) -> Int {
        let exercises = workout.exercises
        if let target = workout.liveTarget(), let i = exercises.firstIndex(where: { $0.name == target.exercise.name }) { return i }
        return min(max(workout.draft.currentExercise, 0), max(exercises.count - 1, 0))
    }

    /// Foto del ejercicio actual (la de la biblioteca si ya llegó o, mientras tanto, la que guarda el
    /// plan): la misma que pinta el carrusel del entreno, con el medio administrado por apariencia
    /// (`exercise_media`) por delante; la figura 3D propia solo si no hay ninguna imagen.
    /// Fotograma central de la figura propia del ejercicio actual (o su miniatura oscura), si la tiene.
    private static func bundledFigureImage(for workout: ActiveWorkout) async -> PlatformImage? {
        let exercises = workout.exercises
        let index = currentExerciseIndex(workout)
        guard exercises.indices.contains(index) else { return nil }
        let exercise = exercises[index]
        let name = workout.swaps[exercise.name] ?? exercise.name
        guard let slug = BundledFigure.slug(name) else { return nil }
        let frame = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            guard let pack = FigurePack.load(slug) else { return nil }
            return pack.frame(pack.ranges.count / 2)
        }.value
        if let frame {
            let toned = ImageRenderer(content: Image(decorative: frame, scale: 1).figureTone()).cgImage
            return UIImage(cgImage: toned ?? frame)
        }
        return UIImage(named: "mini-\(slug)-d")
    }

    private static func currentExercisePhotoURL(for workout: ActiveWorkout) -> URL? {
        let exercises = workout.exercises
        let index = currentExerciseIndex(workout)
        guard exercises.indices.contains(index) else { return nil }
        let exercise = exercises[index]
        let name = workout.swaps[exercise.name] ?? exercise.name
        let fallback = workout.swaps[exercise.name] == nil ? exercise.image_url : nil
        let library = ExerciseLoops.shared.images[name] ?? fallback
        let shown = LightMedia.shared.pick(name, fallback: library, scheme: .dark, hero: true, bundled: false) ?? library
        let raw = (shown ?? "").isEmpty ? ExerciseFigure.image(name: name, muscleGroup: exercise.muscle_group) : shown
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
        // Sin peso puesto, el que se ve en gris en la app: es el que se guarda al marcarla.
        let own = currentSet?.weight.trimmingCharacters(in: .whitespaces) ?? ""
        let currentWeight = own.isEmpty ? target.flatMap { workout.suggestedWeight($0.exercise, set: $0.set) } ?? "" : own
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
        var state = WorkoutActivityAttributes.ContentState(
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
        state.lastTime = target.flatMap { workout.lastTime($0.exercise.name, set: $0.set) }
        state.canUndo = workout.canUndo
        state.canSkip = exercises.contains { ex in
            ex.name != target?.exercise.name && (draft.logs[ex.name] ?? []).contains { !$0.done && $0.isWarmup != true }
        }
        state.allDone = target == nil && workout.doneSets > 0
        return state
    }
    #endif
}

/// Trazas solo en desarrollo: en la versión de la App Store no se escribe nada en el registro.
fileprivate func print(_ message: @autoclosure () -> String) {
    #if DEBUG
    Swift.print(message())
    #endif
}
