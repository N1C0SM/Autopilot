#if os(iOS)
import ActivityKit
import Foundation

/// Live Activity del entreno (pantalla de bloqueo e isla dinámica del iPhone). Este archivo se
/// compila igual en la app (que la empieza, actualiza y termina) y en la extensión de widgets
/// (que la pinta). Solo iPhone: en el Mac no existe.
public struct WorkoutActivityAttributes: ActivityAttributes {
    public typealias ContentState = WorkoutState

    /// Nombre de la sesión: «Full Body A», «Pecho y tríceps»…
    public let sessionTitle: String
    /// Identidad del borrador: al volver a la misma sesión se reutiliza su actividad.
    public let sessionID: String

    /// Lo que cambia mientras entrenas. Los tiempos son fechas absolutas para que el sistema
    /// cuente el cronómetro y el descanso solos (`Text(timerInterval:)`) sin una actualización
    /// por segundo.
    public struct WorkoutState: Codable, Hashable {

        // MARK: Ejercicio actual
        public var exerciseName: String
        public var exerciseNumber: Int
        public var exerciseCount: Int
        /// Siguiente ejercicio (nil si es el último).
        public var nextExerciseName: String?
        /// Par de superserie (nil si no aplica).
        public var supersetPartner: String?

        // MARK: Serie actual
        public var setNumber: Int
        public var setCount: Int
        /// Peso de la serie que toca ahora (vacío si no hay anterior o es peso corporal).
        public var currentSetWeight: String
        /// Reps objetivo de la serie que toca ahora.
        public var currentSetReps: Int

        // MARK: Progreso de sesión
        public var doneSets: Int
        public var totalSets: Int

        // MARK: Tiempos
        public var restStartedAt: Date?
        public var restEndsAt: Date?
        public var startedAt: Date
        public var pausedAt: Date?
        public var finishedAt: Date?

        public init(
            exerciseName: String, exerciseNumber: Int, exerciseCount: Int,
            nextExerciseName: String? = nil, supersetPartner: String? = nil,
            setNumber: Int, setCount: Int,
            currentSetWeight: String, currentSetReps: Int,
            doneSets: Int, totalSets: Int,
            restStartedAt: Date?, restEndsAt: Date?,
            startedAt: Date, pausedAt: Date?, finishedAt: Date?
        ) {
            self.exerciseName = exerciseName
            self.exerciseNumber = exerciseNumber
            self.exerciseCount = exerciseCount
            self.nextExerciseName = nextExerciseName
            self.supersetPartner = supersetPartner
            self.setNumber = setNumber
            self.setCount = setCount
            self.currentSetWeight = currentSetWeight
            self.currentSetReps = currentSetReps
            self.doneSets = doneSets
            self.totalSets = totalSets
            self.restStartedAt = restStartedAt
            self.restEndsAt = restEndsAt
            self.startedAt = startedAt
            self.pausedAt = pausedAt
            self.finishedAt = finishedAt
        }
    }

    public init(sessionTitle: String, sessionID: String) {
        self.sessionTitle = sessionTitle
        self.sessionID = sessionID
    }
}

// MARK: - Textos compartidos (app + extensión)

public enum WorkoutActivityText {
    public static let paused   = "En pausa"
    public static let rest     = "Descanso"
    public static let finished = "Entreno completado"
    public static let nextSet  = "Siguiente serie"

    public static func setLine(_ s: WorkoutActivityAttributes.WorkoutState) -> String {
        "Serie \(s.setNumber) de \(s.setCount)"
    }
    public static func exerciseLine(_ s: WorkoutActivityAttributes.WorkoutState) -> String {
        "Ejercicio \(s.exerciseNumber) de \(s.exerciseCount)"
    }
    public static func progress(_ s: WorkoutActivityAttributes.WorkoutState) -> String {
        "\(s.doneSets) de \(s.totalSets) \(s.totalSets == 1 ? "serie" : "series")"
    }
}

// MARK: - App Group (miniatura compartida entre app y extensión)

public enum WorkoutActivityThumbnail {
    public static let appGroupID = "group.app.autopilotplan"
    public static let fileName   = "live-activity-thumb.jpg"

    public static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent(fileName)
    }
}

// MARK: - Buzón de comandos Live Activity (App Group)
// El intent (extensión) escribe, la app lee al volver al primer plano.

public enum LiveActivityCommand: String {
    case skipRest   = "skipRest"
    case restMinus  = "restMinus"
    case pause      = "pause"

    private static let key = "la_pending_command"
    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: WorkoutActivityThumbnail.appGroupID)
    }

    /// El intent lo escribe desde la extensión.
    public func enqueue() {
        Self.defaults?.set(rawValue, forKey: Self.key)
        Self.defaults?.synchronize()
    }

    /// La app lo lee al volver al primer plano, y lo borra.
    public static func dequeue() -> LiveActivityCommand? {
        guard let raw = defaults?.string(forKey: key) else { return nil }
        defaults?.removeObject(forKey: key)
        defaults?.synchronize()
        return LiveActivityCommand(rawValue: raw)
    }
}

// MARK: - Computed helpers

public extension WorkoutActivityAttributes.WorkoutState {

    var isResting: Bool { restEndsAt != nil && finishedAt == nil }

    var elapsedRange: ClosedRange<Date> { startedAt...startedAt.addingTimeInterval(12 * 3600) }

    var elapsedFrozenAt: Date? { finishedAt ?? pausedAt }

    var restRange: ClosedRange<Date>? {
        guard let end = restEndsAt else { return nil }
        let start = min(restStartedAt ?? end, end)
        return start...end
    }

    var restFraction: Double {
        guard let range = restRange else { return 0 }
        let total = range.upperBound.timeIntervalSince(range.lowerBound)
        guard total > 0 else { return 1 }
        let now = pausedAt ?? Date()
        return max(0, min(1, now.timeIntervalSince(range.lowerBound) / total))
    }

    /// «22.5 kg», «Peso corporal» o nil si no hay peso registrado.
    var weightLabel: String? {
        let w = currentSetWeight.trimmingCharacters(in: .whitespaces)
        guard !w.isEmpty else { return nil }
        return "\(w) kg"
    }
}
#endif
