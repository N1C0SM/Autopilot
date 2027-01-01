import Foundation
import UserNotifications

/// Borrador del entreno en curso, guardado por usuario (como `activeWorkout.ts`):
/// incluye el día, las series y el fin del descanso como hora absoluta, así se
/// recupera aunque la app se cierre y el descanso no depende de un contador.
struct WorkoutDraft: Codable {
    var userId: String
    var day: DayPlan
    var date: String
    var logs: [String: [SetLog]]
    var startedAt: Date
    var restEndsAt: Date?
    var currentExercise: Int
    /// Grupos de superset (nombres de ejercicio). Opcional por compatibilidad.
    var supersets: [[String]]? = nil
    /// Marca de pausa (como `pausedAt` en la web). Al reanudar, inicio y descanso se desplazan.
    var pausedAt: Date? = nil
    /// Con la pantalla cerrada, los botones de la pantalla de bloqueo trabajan sobre el borrador: aquí va lo que les falta.
    var restTotal: Int? = nil
    var swaps: [String: String]? = nil
    /// La última serie marcada, para poder deshacerla.
    var lastDone: LastDone? = nil
    struct LastDone: Codable, Equatable { let exercise: String; let set: Int }

    /// Con qué nombre se guarda (`day_label`). El entreno libre lleva el suyo con la hora de inicio: con el del
    /// día de la semana, al terminarlo se borraban las series de la sesión del plan ya hecha ese día.
    /// Igual que `freeSessionKey` en la web.
    var saveLabel: String {
        guard day.routine_name == CustomRoutines.freeWorkoutName else { return day.day }
        let c = Calendar.current.dateComponents([.hour, .minute], from: startedAt)
        return String(format: "%@ %02d:%02d", CustomRoutines.freeWorkoutName, c.hour ?? 0, c.minute ?? 0)
    }
}

@MainActor
final class ActiveWorkout: ObservableObject {
    @Published var draft: WorkoutDraft
    @Published var saving = false
    @Published var saveError: String?
    /// Terminado sin conexión: guardado en el dispositivo y en cola para subirse solo (`PendingWorkouts`).
    @Published var savedOffline = false
    /// Ejercicios abiertos en la vista de lista (como `openExercises` en la web).
    @Published var openExercises: Set<Int> = [0]
    /// En la lista todos nacen abiertos; se guardan los que el usuario pliega (como `closedExercises`).
    @Published var closedExercises: Set<Int> = []
    /// Series de la sesión anterior (columna «Previa»).
    var previous: [String: [SetLog]] = [:]
    /// Duración objetivo del descanso actual, para la barra de progreso.
    @Published var restTarget: Int = 60 { didSet { draft.restTotal = restTarget } }
    /// Esfuerzo de la sesión anterior (la sugerencia no sube carga tras un RPE ≥ 9).
    var previousRpe: Int?
    /// Ejercicio original → ejercicio que el usuario ha puesto en su lugar.
    @Published var swaps: [String: String] = [:] { didSet { draft.swaps = swaps } }
    /// Récords batidos al terminar.
    @Published var records: [String] = []
    /// Momento en que se guardó la sesión: la duración del resumen no sigue corriendo al mirarlo.
    @Published var finishedAt: Date?

    /// Duración real (sin pausas: al reanudar, el inicio ya se desplazó lo que duró la pausa).
    var duration: TimeInterval { max(0, (finishedAt ?? draft.pausedAt ?? Date()).timeIntervalSince(draft.startedAt)) }

    /// Entreno de ejemplo del recorrido: ni se guarda, ni avisa, ni sale en la pantalla de bloqueo.
    nonisolated static let tourUser = "recorrido"
    /// «Hoy: 62,5 kg» y la carga nueva ya puesta: progresión de cargas, solo con Plus (o la campaña).
    var advice = NutritionAccess.shared.isOn
    var isTour: Bool { draft.userId == Self.tourUser }

    private nonisolated static func key(_ userId: String) -> String { "active-workout.\(userId)" }

    static func restore(userId: String) -> WorkoutDraft? {
        guard let data = UserDefaults.standard.data(forKey: key(userId)) else { return nil }
        return try? JSONDecoder().decode(WorkoutDraft.self, from: data)
    }

    static func clear(userId: String) { UserDefaults.standard.removeObject(forKey: key(userId)) }

    /// Los bytes guardados del borrador, sin descodificar: para saber barato si ha cambiado.
    static func storedData(userId: String) -> Data? { UserDefaults.standard.data(forKey: key(userId)) }

    init(draft: WorkoutDraft) {
        self.draft = draft
        _restTarget = Published(initialValue: draft.restTotal ?? 60)
        _swaps = Published(initialValue: draft.swaps ?? [:])
        // Al continuar un entreno (burbuja, reabrir la app) el «Anterior» y el reto siguen ahí, sin esperar a la red.
        if let id = UUID(uuidString: draft.userId) { previous = TrainingRepo.previousOnDisk(userId: id, exercises: (draft.day.exercises ?? []).map(\.name)) }
    }

    /// Lo mismo con lo último del servidor, al abrir un entreno continuado.
    func refreshPrevious() async {
        guard !isTour, previousRpe == nil, let id = UUID(uuidString: draft.userId) else { return }
        let names = exercises.map(\.name)
        async let sets = TrainingRepo.previousSets(userId: id, exercises: names)
        async let rpe = TrainingRepo.previousRpe(userId: id, exercises: names)
        let (last, effort) = await (sets, rpe)
        guard !last.isEmpty else { return }
        objectWillChange.send()
        previous = last
        previousRpe = effort
    }

    convenience init(userId: String, day: DayPlan, previous: [String: [SetLog]]) {
        var logs: [String: [SetLog]] = [:]
        for ex in day.exercises ?? [] {
            let last = previous[ex.name]?.filter { $0.isWarmup != true && $0.done } ?? []
            // Sobrecarga progresiva (como la web): si la última vez completaste todo, hoy ya viene la carga nueva.
            let next = Progression.suggestion(ex, previous: last, previousRpe: nil)
            let raised = NutritionAccess.shared.isOn && next?.label == .up && !(next?.weight.isEmpty ?? true) ? next?.weight : nil
            logs[ex.name] = (0..<max(ex.series, 1)).map { i in
                let prev = i < last.count ? last[i] : last.last
                let target = ex.target(i)
                var set = SetLog(reps: prev?.reps ?? GymExercise.firstReps(target.reps), weight: raised ?? prev?.weight ?? (target.weight == "0" ? "" : target.weight), done: false, isWarmup: nil)
                // La rutina manda: el tipo que eligió en el editor se aplica a cada serie.
                let planned = ex.set_kinds ?? []
                switch i < planned.count ? planned[i] : "normal" {
                case "warmup": set.isWarmup = true
                case "failure": set.failure = true
                case "drop":
                    if let plannedDrops = ex.set_drops?[i], !plannedDrops.isEmpty {
                        let previousSet = previous[ex.name]?[i]
                        let previousDrops = previousSet?.drops
                        set.drops = plannedDrops.enumerated().map { di, plannedDrop in
                            let prev = previousDrops?[di]
                            let weight = prev.map { !$0.weight.isEmpty ? $0.weight : plannedDrop.weight } ?? plannedDrop.weight
                            let reps = prev?.reps ?? plannedDrop.reps
                            return SetLog.Drop(reps: reps, weight: weight)
                        }
                    } else {
                        set.drops = [SetLog.Drop(reps: set.reps, weight: "")]
                    }
                default: break
                }
                return set
            }
        }
        // Las superseries de la rutina, en grupos (A con B, B con C…).
        var groups: [[String]] = []
        let all = day.exercises ?? []
        for (i, ex) in all.enumerated() where ex.superset == true && i + 1 < all.count {
            let nextName = all[i + 1].name
            if let gi = groups.firstIndex(where: { $0.contains(ex.name) }) { groups[gi].append(nextName) }
            else { groups.append([ex.name, nextName]) }
        }
        self.init(draft: WorkoutDraft(userId: userId, day: day, date: LocalDate.string(), logs: logs,
                                      startedAt: Date(), restEndsAt: nil, currentExercise: 0,
                                      supersets: groups.isEmpty ? nil : groups))
        // Un entreno recién empezado se guarda ya: si la app se cierra, «Continuar entreno» existe.
        persistNow()
    }

    var exercises: [GymExercise] { draft.day.exercises ?? [] }

    /// Añade ejercicios extra a la sesión en curso (como «Añadir ejercicio» en la web).
    func addExercises(_ entries: [GymExercise]) {
        let existing = Set(exercises.map(\.name))
        let fresh = entries.filter { !existing.contains($0.name) }
        guard !fresh.isEmpty else { return }
        var exs = draft.day.exercises ?? []
        exs.append(contentsOf: fresh)
        draft.day.exercises = exs
        // Lo último de cada uno, también de los que no estaban en la sesión: salían sin «Anterior» ni kilos.
        let id = UUID(uuidString: draft.userId)
        if let id { previous.merge(TrainingRepo.previousOnDisk(userId: id, exercises: fresh.map(\.name))) { own, _ in own } }
        for ex in fresh {
            let last = previous[ex.name]?.filter { $0.isWarmup != true && $0.done } ?? []
            draft.logs[ex.name] = (0..<max(ex.series, 1)).map { i in
                let prev = i < last.count ? last[i] : last.last
                return SetLog(reps: prev?.reps ?? GymExercise.firstReps(ex.target(i).reps), weight: prev?.weight ?? ex.target(i).weight, done: false, isWarmup: nil)
            }
        }
        objectWillChange.send()
        persistNow()
        let missing = fresh.filter { previous[$0.name] == nil }
        guard !isTour, let id, !missing.isEmpty else { return }
        Task {
            let found = await TrainingRepo.previousSets(userId: id, exercises: missing.map(\.name))
            guard !found.isEmpty else { return }
            objectWillChange.send()
            previous.merge(found) { own, _ in own }
            for (name, sets) in found {
                let last = sets.filter { $0.isWarmup != true && $0.done }
                // Solo lo que aún no has tocado.
                guard !last.isEmpty, let now = draft.logs[name], now.allSatisfy({ !$0.done && $0.weight.isEmpty }) else { continue }
                draft.logs[name] = now.enumerated().map { i, set in
                    var next = set
                    let before = i < last.count ? last[i] : last[last.count - 1]
                    next.weight = before.weight; next.reps = before.reps
                    return next
                }
            }
            persistNow()
        }
    }

    // Contadores con bucles directos: se leen en el pie y en la barra (que se redibuja cada
    // segundo con el cronómetro) y antes creaban arrays intermedios en cada lectura.
    var doneSets: Int {
        var count = 0
        for sets in draft.logs.values {
            for set in sets where set.done && set.isWarmup != true { count += 1 }
        }
        return count
    }

    var totalSets: Int {
        var count = 0
        for sets in draft.logs.values {
            for set in sets where set.isWarmup != true { count += 1 }
        }
        return count
    }

    var volumeKg: Double {
        var total = 0.0
        for sets in draft.logs.values {
            for set in sets where set.done && set.isWarmup != true {
                func kg(_ text: String) -> Double { Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0 }
                total += Double(set.reps) * kg(set.weight)
                // Cada bajada del dropset es otro esfuerzo al fallo: también cuenta.
                for drop in set.drops ?? [] { total += Double(drop.reps) * kg(drop.weight) }
            }
        }
        return total
    }

    // MARK: Supersets

    /// Posición en el superset («A», «B»…) y miembros, si el ejercicio pertenece a uno.
    func supersetPosition(of name: String) -> (letter: String, members: [String])? {
        guard let groups = draft.supersets else { return nil }
        for group in groups {
            if let i = group.firstIndex(of: name) {
                return (String(UnicodeScalar(65 + min(i, 25))!), group)
            }
        }
        return nil
    }

    /// Compañero de superset (el otro ejercicio del grupo).
    func supersetPartner(of name: String) -> String? {
        supersetPosition(of: name)?.members.first { $0 != name }
    }

    /// Crea un superset con el siguiente ejercicio de la sesión, o saca el ejercicio del suyo.
    func toggleSuperset(_ name: String) {
        var groups = draft.supersets ?? []
        if let gi = groups.firstIndex(where: { $0.contains(name) }) {
            groups[gi].removeAll { $0 == name }
            if groups[gi].count < 2 { groups.remove(at: gi) }
        } else {
            guard let i = exercises.firstIndex(where: { $0.name == name }), i + 1 < exercises.count else { return }
            let next = exercises[i + 1].name
            if let gi = groups.firstIndex(where: { $0.contains(next) }) {
                groups[gi].append(name)
            } else {
                groups.append([name, next])
            }
        }
        draft.supersets = groups.isEmpty ? nil : groups
        persist()
    }

    // MARK: Guardado del borrador

    private var persistTask: Task<Void, Never>?
    /// Cuando es true cualquier write en vuelo ignora su resultado: el borrador ya está descartado.
    private var isDiscarded = false

    /// Guardado diferido: teclear kg/reps o marcar series no puede serializar y escribir el JSON
    /// entero en el hilo principal en cada pulsación (era el principal tirón de la sesión).
    /// Se escribe 0,4 s después del último cambio y, si hace falta, al salir/ir a segundo plano.
    func persist() {
        guard !isDiscarded else { return }
        persistTask?.cancel()
        let snapshot = draft
        persistTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled, self?.isDiscarded == false else { return }
            await Self.write(snapshot)
            self?.persistTask = nil
        }
    }

    /// Escritura inmediata (síncrona): al empezar, al salir de la sesión y al ir a segundo plano.
    /// Aquí interesa no perder los últimos cambios aunque la app se suspenda justo después.
    func persistNow() {
        guard !isDiscarded else { return }
        persistTask?.cancel()
        persistTask = nil
        Self.writeNow(draft)
    }

    /// Cancela el guardado pendiente (evita resucitar un borrador ya borrado).
    func cancelPersist() {
        persistTask?.cancel()
        persistTask = nil
    }

    /// Descarta la sesión: borra el borrador y cancela cualquier guardado pendiente o en vuelo.
    func discard() {
        isDiscarded = true       // bloquea cualquier write ya en vuelo
        cancelPersist()
        Self.clear(userId: draft.userId)
    }

    /// Codificar y escribir fuera del MainActor (`UserDefaults` es seguro entre hilos).
    private nonisolated static func write(_ draft: WorkoutDraft) async {
        writeNow(draft)
    }

    private nonisolated static func writeNow(_ draft: WorkoutDraft) {
        guard draft.userId != tourUser else { return }
        guard let data = try? JSONEncoder().encode(draft) else { return }
        UserDefaults.standard.set(data, forKey: key(draft.userId))
    }

    func update(_ exercise: String, set index: Int, _ change: (inout SetLog) -> Void) {
        guard var sets = draft.logs[exercise], sets.indices.contains(index) else { return }
        let before = sets[index]
        change(&sets[index])
        // Sin cambios no hay publicación ni guardado: evita redibujados inútiles al teclear.
        guard sets[index] != before else { return }
        draft.logs[exercise] = sets
        persist()
    }

    /// La serie a la que apuntan la Live Activity y sus botones: el ejercicio que estás viendo si le
    /// quedan series (si no, el primero con series pendientes) y su primera serie sin hacer que no sea
    /// de calentamiento. Una sola regla para lo que se ve y lo que se toca: nunca se marca ni se ajusta
    /// otra serie distinta de la que enseña la pantalla de bloqueo.
    func liveTarget() -> (exercise: GymExercise, set: Int)? {
        let list = exercises
        let pendingIndex: (Int) -> Int? = { i in
            guard list.indices.contains(i) else { return nil }
            return (self.draft.logs[list[i].name] ?? []).firstIndex { !$0.done && $0.isWarmup != true }
        }
        let viewing = min(max(draft.currentExercise, 0), max(list.count - 1, 0))
        if let set = pendingIndex(viewing) { return (list[viewing], set) }
        // Acabado este, el que viene detrás (y al final, los que se saltó).
        for i in Self.after(viewing, of: list.count) { if let set = pendingIndex(i) { return (list[i], set) } }
        return nil
    }

    private static func after(_ i: Int, of count: Int) -> [Int] { i + 1 < count ? Array((i + 1)..<count) + Array(0..<i) : Array(0..<min(i, count)) }

    /// La máquina está ocupada: al siguiente ejercicio con series pendientes; al llegar al final, vuelve a los primeros.
    func nextLiveExercise() {
        guard let now = liveTarget(), let i = exercises.firstIndex(where: { $0.name == now.exercise.name }),
              let next = Self.after(i, of: exercises.count).first(where: { (draft.logs[exercises[$0].name] ?? []).contains { !$0.done && $0.isWarmup != true } }) else { return }
        draft.currentExercise = next
        openExercises.insert(next)
        persist()
    }

    var canUndo: Bool {
        guard let last = draft.lastDone, let sets = draft.logs[last.exercise] else { return false }
        return sets.indices.contains(last.set) && sets[last.set].done
    }

    /// Marcada sin querer: vuelve a estar pendiente, con sus kilos, y se quita el descanso.
    func undoLastSet() {
        guard canUndo, let last = draft.lastDone, let i = exercises.firstIndex(where: { $0.name == last.exercise }) else { return }
        toggleDone(exercises[i], set: last.set)
        draft.currentExercise = i
        skipRest()
    }

    /// Con todo hecho, una serie más del último ejercicio.
    func addLiveSet() {
        guard let i = exercises.firstIndex(where: { $0.name == draft.lastDone?.exercise }) ?? exercises.indices.last else { return }
        draft.currentExercise = i
        addSet(exercises[i].name)
    }

    /// Lo que levantaste la última vez en esa serie: «60 kg × 10».
    func lastTime(_ exercise: String, set index: Int) -> String? {
        let working = { (sets: [SetLog]) in sets.filter { $0.isWarmup != true } }
        guard let before = previous[exercise].map(working), !before.isEmpty, let today = draft.logs[exercise] else { return nil }
        let nth = working(Array(today.prefix(index))).count
        let set = before[min(nth, before.count - 1)]
        return Progression.weight(set.weight).map { $0 > 0 } == true ? "\(set.weight) kg × \(set.reps)" : "\(set.reps) reps"
    }

    /// «Serie hecha» desde la Live Activity: la serie que enseña (arranca el descanso como en la app).
    func completeLiveTarget() {
        guard let target = liveTarget() else { return }
        toggleDone(target.exercise, set: target.set)
    }

    /// −/+ de peso (2,5 kg) y de repeticiones desde la Live Activity (como Symmetry), sobre esa serie.
    func nudgePendingSet(weightBy dw: Double = 0, repsBy dr: Int = 0) {
        guard let target = liveTarget() else { return }
        let suggested = suggestedWeight(target.exercise, set: target.set)
        update(target.exercise.name, set: target.set) { s in
            if dr != 0 { s.reps = min(99, max(1, s.reps + dr)) }
            if dw != 0 {
                // Con el peso en gris se parte de ese, no de cero.
                let shown = s.weight.trimmingCharacters(in: .whitespaces).isEmpty ? suggested ?? "" : s.weight
                let value = Double(shown.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) ?? 0
                let next = min(999, max(0, value + dw))
                // Siempre en español: coma decimal («40» + 2,5 = «42,5»), no un punto suelto.
                s.weight = next == next.rounded()
                    ? String(Int(next))
                    : String(format: "%.1f", next).replacingOccurrences(of: ".", with: ",")
            }
        }
        Haptics.selection()
    }

    /// El reto de hoy: superar la mejor serie de la última vez (`HabitRules.challenge`).
    var challenge: HabitRules.Challenge? {
        let marks = previous.mapValues { sets in
            sets.filter { $0.done && $0.isWarmup != true }.map { HabitRules.Mark(kg: Progression.weight($0.weight) ?? 0, reps: $0.reps) }
        }
        return HabitRules.challenge(exercises: exercises.map(\.name).filter { swaps[$0] == nil }, previous: marks, previousRpe: previousRpe)
    }

    var challengeMet: Bool {
        guard let challenge else { return false }
        return (draft.logs[challenge.exercise] ?? []).contains {
            $0.done && $0.isWarmup != true && HabitRules.meets(.init(kg: Progression.weight($0.weight) ?? 0, reps: $0.reps), challenge)
        }
    }

    /// El peso que se ve en gris: el de la última vez, el del plan o el de la serie que acabas de hacer.
    func suggestedWeight(_ exercise: GymExercise, set index: Int) -> String? {
        let last = previous[exercise.name].flatMap { $0.indices.contains(index) ? $0[index].weight : nil } ?? ""
        let earlier = (draft.logs[exercise.name] ?? []).prefix(index).last { $0.isWarmup != true && !$0.weight.isEmpty }?.weight ?? ""
        return [earlier, last, exercise.target(index).weight].first { Progression.weight($0) != nil }
    }

    func toggleDone(_ exercise: GymExercise, set index: Int) {
        var nowDone = false
        let hadMet = challengeMet
        let suggested = suggestedWeight(exercise, set: index)
        update(exercise.name, set: index) { set in
            set.done.toggle(); nowDone = set.done
            // Un toque: con el peso vacío se guarda el que se ve en gris (como la web). Sin esto se perdían los kilos y el récord.
            if nowDone, set.weight.trimmingCharacters(in: .whitespaces).isEmpty, let suggested { set.weight = suggested }
        }
        draft.lastDone = nowDone ? .init(exercise: exercise.name, set: index) : nil
        if nowDone {
            Haptics.signature()
            if !hadMet, challengeMet { Haptics.success() }
            // Descanso elegido en Ajustes → Tu forma de entrenar; si no hay, el del ejercicio.
            let chosen = UserDefaults.standard.integer(forKey: "rest-seconds")
            startRest(seconds: chosen > 0 ? chosen : exercise.restSeconds)
        } else {
            Haptics.tap()
        }
    }

    func addSet(_ exercise: String) {
        var sets = draft.logs[exercise] ?? []
        let last = sets.last
        sets.append(SetLog(reps: last?.reps ?? 10, weight: last?.weight ?? "", done: false, isWarmup: nil))
        draft.logs[exercise] = sets
        persist()
        Haptics.tap()
    }

    func removeSet(_ exercise: String, at index: Int) {
        guard var sets = draft.logs[exercise], sets.indices.contains(index), sets.count > 1 else { return }
        sets.remove(at: index)
        draft.logs[exercise] = sets
        persist()
    }

    // MARK: Sobrecarga, bajadas y calentamiento (como la web)

    func applyProgression(_ exercise: String, _ s: ProgressionSuggestion) {
        guard var sets = draft.logs[exercise] else { return }
        for i in sets.indices where !sets[i].done {
            if s.label == .addRep { sets[i].reps += 1 } else if !s.weight.isEmpty { sets[i].weight = s.weight }
        }
        draft.logs[exercise] = sets
        persist()
        Haptics.success()
    }

    func addDrop(_ exercise: String, set index: Int) {
        update(exercise, set: index) { set in
            var drops = set.drops ?? []
            let base = drops.last.map { Progression.weight($0.weight) } ?? Progression.weight(set.weight)
            let next = base.map { w in let v = (w * 0.8 * 2).rounded() / 2; return v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(v) } ?? ""
            drops.append(.init(reps: set.reps, weight: next))
            set.drops = drops
        }
        Haptics.tap()
    }

    func updateDrop(_ exercise: String, set index: Int, drop: Int, _ change: (inout SetLog.Drop) -> Void) {
        update(exercise, set: index) { set in
            guard var drops = set.drops, drops.indices.contains(drop) else { return }
            change(&drops[drop]); set.drops = drops
        }
    }

    func removeDrop(_ exercise: String, set index: Int, drop: Int) {
        update(exercise, set: index) { set in
            guard var drops = set.drops, drops.indices.contains(drop) else { return }
            drops.remove(at: drop); set.drops = drops.isEmpty ? nil : drops
        }
    }

    func toggleWarmup(_ exercise: String, set index: Int) {
        update(exercise, set: index) { $0.isWarmup = $0.isWarmup == true ? nil : true }
        Haptics.selection()
    }

    func swap(_ original: String, to replacement: String?, userId: UUID) {
        if let r = replacement { swaps[original] = r } else { swaps[original] = nil }
        struct Pref: Encodable { let user_id: UUID; let original_exercise_name: String; let preferred_exercise_name: String?; let last_used_at: String }
        Task {
            _ = try? await Backend.client.from("exercise_user_preferences")
                .upsert(Pref(user_id: userId, original_exercise_name: original, preferred_exercise_name: replacement, last_used_at: ISO8601DateFormatter().string(from: Date())),
                        onConflict: "user_id,original_exercise_name").execute()
        }
    }

    /// Mejor serie por 1RM estimado (Epley) frente al récord guardado; las de calentamiento nunca cuentan.
    /// Antes se hacía una consulta por ejercicio (en serie): ahora es una sola consulta para todos los
    /// ejercicios de la sesión y un único upsert.
    private func detectRecords(userId: UUID) async -> [String] {
        struct PR: Encodable { let user_id: UUID; let exercise_name: String; let weight: Double; let reps: Int; let estimated_1rm: Double; let achieved_at: String }
        struct Best: Decodable { let exercise_name: String; let estimated_1rm: Double? }

        // 1) Mejor serie hecha de la sesión, por ejercicio.
        var sessionBest: [(name: String, weight: Double, reps: Int, e1rm: Double)] = []
        for (name, sets) in draft.logs {
            let done = sets.compactMap { s -> (Double, Int)? in
                guard s.done, s.isWarmup != true, s.reps > 0, let w = Progression.weight(s.weight) else { return nil }
                return (w, s.reps)
            }
            guard let best = done.max(by: { $0.0 * (1 + Double($0.1) / 30) < $1.0 * (1 + Double($1.1) / 30) }) else { continue }
            sessionBest.append((name, best.0, best.1, best.0 * (1 + Double(best.1) / 30)))
        }
        guard !sessionBest.isEmpty else { return [] }

        // 2) Récords ya guardados: una única consulta para todos los nombres de la sesión.
        let names = sessionBest.map(\.name)
        // Sin conexión no se sabe cuál es tu récord: mejor no anunciar ninguno que anunciar récords falsos.
        guard let existing: [Best] = try? await Backend.client.from("personal_records")
            .select("exercise_name, estimated_1rm")
            .eq("user_id", value: userId)
            .in("exercise_name", values: names)
            .execute().value else { return [] }
        var bestByExercise: [String: Double] = [:]
        for row in existing {
            bestByExercise[row.exercise_name] = max(bestByExercise[row.exercise_name] ?? 0, row.estimated_1rm ?? 0)
        }

        // 3) Solo se guardan los que superan el récord anterior.
        let inserts: [PR] = sessionBest.compactMap { item in
            guard item.e1rm > (bestByExercise[item.name] ?? 0) else { return nil }
            return PR(user_id: userId, exercise_name: item.name, weight: item.weight, reps: item.reps,
                      estimated_1rm: (item.e1rm * 10).rounded() / 10, achieved_at: draft.date)
        }
        if !inserts.isEmpty {
            _ = try? await Backend.client.from("personal_records").upsert(inserts, onConflict: "user_id,exercise_name,weight,reps").execute()
        }
        return inserts.map(\.exercise_name)
    }

    func toggleCollapsed(_ index: Int) {
        if closedExercises.contains(index) { closedExercises.remove(index) } else { closedExercises.insert(index) }
    }

    // MARK: Pausa

    var isPaused: Bool { draft.pausedAt != nil }

    /// Pausar congela el tiempo y el descanso; reanudar los desplaza lo que duró la pausa.
    func togglePause() {
        if let paused = draft.pausedAt {
            let shift = Date().timeIntervalSince(paused)
            draft.startedAt = draft.startedAt.addingTimeInterval(shift)
            if let end = draft.restEndsAt {
                let newEnd = end.addingTimeInterval(shift)
                draft.restEndsAt = newEnd
                scheduleRestNotification(at: newEnd)
            }
            draft.pausedAt = nil
        } else {
            draft.pausedAt = Date()
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
        }
        persist()
    }

    // MARK: Descanso

    func startRest(seconds: Int) {
        restTarget = seconds
        let end = Date().addingTimeInterval(TimeInterval(seconds))
        draft.restEndsAt = end
        persist()
        scheduleRestNotification(at: end)
    }

    func adjustRest(by seconds: Int) {
        guard let end = draft.restEndsAt else { return }
        let newEnd = max(Date(), end.addingTimeInterval(TimeInterval(seconds)))
        draft.restEndsAt = newEnd
        // Sumar por encima del objetivo agranda la barra del descanso (como `restTarget` en la web).
        let left = Int(newEnd.timeIntervalSinceNow.rounded(.up))
        if left > restTarget { restTarget = left }
        persist()
        scheduleRestNotification(at: newEnd)
    }

    func skipRest() {
        draft.restEndsAt = nil
        persist()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rest"])
    }

    /// Solo se pide autorización la primera vez (las siguientes llamadas son trabajo inútil).
    private static var didRequestNotificationAuth = false

    private func scheduleRestNotification(at date: Date) {
        guard !isTour else { return }
        let center = UNUserNotificationCenter.current()
        if !Self.didRequestNotificationAuth {
            Self.didRequestNotificationAuth = true
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        center.removePendingNotificationRequests(withIdentifiers: ["rest"])
        let content = UNMutableNotificationContent()
        content.title = "¡Arriba!"
        content.body = "Se acabó el descanso. Toca la siguiente serie."
        content.sound = RestAlarm.notificationSound
        let interval = max(1, date.timeIntervalSinceNow)
        center.add(UNNotificationRequest(identifier: "rest", content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)))
    }

    // MARK: Terminar

    /// Guarda las series y marca el día como completado. Las series sin hacer no se guardan.
    func finish(userId: UUID, rpe: Int?) async -> Bool {
        saving = true
        // Fijo durante todo el guardado: reanudar la pausa mueve `startedAt`.
        let label = draft.saveLabel
        saveError = nil
        defer { saving = false }
        let done = draft.logs.compactMapValues { sets -> [SetLog]? in
            let d = sets.filter(\.done)
            return d.isEmpty ? nil : d
        }
        do {
            try await TrainingRepo.saveLogs(userId: userId, day: label, date: draft.date, logs: done, rpe: rpe)
            try await TrainingRepo.complete(userId: userId, day: label, date: draft.date, rpe: rpe)
            finishedAt = Date()
            HabitReminders.trained(startedAt: draft.startedAt)
            records = await detectRecords(userId: userId)
            skipRest()
            // El borrador ya no hace falta: se cancela el guardado diferido y se borra el de disco.
            isDiscarded = true   // terminado: ir a segundo plano con el resumen abierto no lo resucita
            cancelPersist()
            Self.clear(userId: draft.userId)
            
            // Apple Salud: el entreno de fuerza con su inicio y su fin. Sin calorías: la app no mide el
            // gasto (no hay pulso ni reloj) y un número inventado contaminaría los anillos y el resumen de Salud.
            Task {
                _ = await HealthKitManager.shared.saveWorkout(
                    title: draft.day.title,
                    startedAt: draft.startedAt,
                    endedAt: Date()
                )
            }

            Haptics.success()
            return true
        } catch where PendingWorkouts.isConnectivityError(error) {
            // Sin conexión (sótano del gimnasio): no se pide reintentar. El entreno se guarda en el
            // dispositivo, el día queda hecho y se sube solo en cuanto vuelve la red.
            PendingWorkouts.shared.enqueue(PendingWorkout(userId: userId, day: label, date: draft.date,
                                                          logs: done, rpe: rpe, queuedAt: Date()))
            TrainingRepo.rememberCompletionLocally(userId: userId, day: label, date: draft.date)
            TrainingRepo.rememberPreviousLocally(userId: userId, logs: done)
            finishedAt = Date()
            HabitReminders.trained(startedAt: draft.startedAt)
            savedOffline = true
            skipRest()
            isDiscarded = true   // terminado: ir a segundo plano con el resumen abierto no lo resucita
            cancelPersist()
            Self.clear(userId: draft.userId)
            Task {
                _ = await HealthKitManager.shared.saveWorkout(title: draft.day.title, startedAt: draft.startedAt, endedAt: Date())
            }
            Haptics.success()
            return true
        } catch {
            #if DEBUG
            // Deja el error real en Documents para poder leerlo desde el Mac.
            if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                let line = "\(Date()) \(String(describing: error))\n"
                let url = docs.appendingPathComponent("save-error.log")
                if let data = line.data(using: .utf8) {
                    if let handle = try? FileHandle(forWritingTo: url) {
                        handle.seekToEndOfFile(); handle.write(data); try? handle.close()
                    } else {
                        try? data.write(to: url)
                    }
                }
            }
            #endif
            // El borrador sigue guardado: se puede reintentar sin perder nada.
            saveError = "No se pudo guardar. Tus series siguen aquí; inténtalo de nuevo."
            Haptics.error()
            return false
        }
    }
}

extension ActiveWorkout {
    /// Un entreno listo para abrir. Lo anterior (series, esfuerzo y cambios de ejercicio) se pide a la vez, no en
    /// fila: el entreno se abre en lo que tarda la consulta más lenta. `afterSheet`: espera a que se cierre la hoja.
    @MainActor
    static func prepared(userId: UUID, day: DayPlan, withSwaps: Bool = true, afterSheet: Bool = false) async -> ActiveWorkout {
        let names = (day.exercises ?? []).map(\.name)
        async let sets = TrainingRepo.previousSets(userId: userId, exercises: names)
        async let rpe = TrainingRepo.previousRpe(userId: userId, exercises: names)
        async let swaps = withSwaps ? savedSwaps(userId: userId) : [:]
        async let sheet: Void? = afterSheet ? try? Task.sleep(for: .milliseconds(350)) : nil
        let previous = await sets
        let workout = ActiveWorkout(userId: userId.uuidString.lowercased(), day: day, previous: previous)
        workout.previous = previous
        workout.previousRpe = await rpe
        for (original, replacement) in await swaps where names.contains(original) { workout.swaps[original] = replacement }
        workout.draft.currentExercise = 0
        workout.openExercises = [0]
        _ = await sheet
        return workout
    }

    private static func savedSwaps(userId: UUID) async -> [String: String] {
        struct Pref: Decodable { let original_exercise_name: String; let preferred_exercise_name: String? }
        let rows: [Pref] = (try? await Backend.client.from("exercise_user_preferences")
            .select("original_exercise_name, preferred_exercise_name").eq("user_id", value: userId).execute().value) ?? []
        return rows.reduce(into: [:]) { out, row in if let r = row.preferred_exercise_name { out[row.original_exercise_name] = r } }
    }
}
