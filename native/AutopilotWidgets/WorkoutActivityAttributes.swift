import Foundation

/// Una comida del día, para los widgets.
public struct DayMeal: Codable, Hashable {
    public let name: String; public let dish: String; public let kcal: Int; public let protein: Int
    public init(name: String, dish: String, kcal: Int, protein: Int) { self.name = name; self.dish = dish; self.kcal = kcal; self.protein = protein }

    /// Hasta qué hora toca cada una; sin nombre conocido, el día repartido entre las que haya.
    private static let until: [String: Double] = ["desayuno": 11, "media manana": 13, "almuerzo": 16, "comida": 17, "merienda": 20, "cena": 24]

    /// La que toca ahora: la primera sin marcar a la que no se le ha pasado la hora.
    public static func next(_ meals: [DayMeal], done: Set<String>, at date: Date = Date()) -> DayMeal? {
        let hour = Double(Calendar.current.component(.hour, from: date))
        return meals.enumerated().first { i, meal in
            let name = meal.name.lowercased().folding(options: .diacriticInsensitive, locale: nil).trimmingCharacters(in: .whitespaces)
            return !done.contains(meal.name) && (until[name] ?? 24 * Double(i + 1) / Double(meals.count)) > hour
        }?.element
    }
}

#if os(iOS)
import ActivityKit
import AppIntents
import Foundation
import WidgetKit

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

        /// Incrementa cada vez que se escribe una miniatura nueva en el App Group.
        public var thumbnailVersion: Int
        /// PNG del ejercicio actual incrustado directamente en el ContentState.
        /// El widget lo lee desde aquí — evita la caché interna del proceso de renderizado
        /// de la isla compacta que ignora cambios en disco aunque cambie thumbnailVersion.
        /// Limitado a ~4 KB (JPEG agresivo) para no exceder el límite de 4 KB de ActivityKit.
        public var thumbnailData: Data?

        public init(
            exerciseName: String, exerciseNumber: Int, exerciseCount: Int,
            nextExerciseName: String? = nil, supersetPartner: String? = nil,
            setNumber: Int, setCount: Int,
            currentSetWeight: String, currentSetReps: Int,
            doneSets: Int, totalSets: Int,
            restStartedAt: Date?, restEndsAt: Date?,
            startedAt: Date, pausedAt: Date?, finishedAt: Date?,
            thumbnailVersion: Int = 0,
            thumbnailData: Data? = nil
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
            self.thumbnailVersion = thumbnailVersion
            self.thumbnailData = thumbnailData
        }
    }

    public init(sessionTitle: String, sessionID: String) {
        self.sessionTitle = sessionTitle
        self.sessionID = sessionID
    }
}

// MARK: - Textos compartidos (app + extensión)

public enum WorkoutActivityText {
    public static let paused = "En pausa"
    public static let rest = "Descanso"
    public static let finished = "Entreno completado"
    public static let nextSet = "Siguiente serie"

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
    /// PNG: conserva la transparencia de las animaciones (un JPEG la volvería un cuadrado).
    public static let fileName   = "live-activity-thumb.png"

    public static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent(fileName)
    }

}

// MARK: - Datos de los widgets (los deja la app; los widgets no usan la red)

public struct WidgetSnapshot: Codable, Equatable {
    public var weeks = 0
    /// Días entrenados de las últimas dos semanas («yyyy-MM-dd»).
    public var trained: [String] = []
    /// Días de la semana con sesión (lunes = 0).
    public var planned: [Int] = []
    public var session: String?
    /// «Pecho y tríceps · 45 min».
    public var line: String?
    public var sessionsDone = 0
    public var sessionsTotal = 0
    /// Los ejercicios de la próxima sesión y lo que levantaste la última vez: «3 × 10 · 60 kg».
    public var exercises: [Exercise]?
    public struct Exercise: Codable, Equatable { public let name: String; public let goal: String; public let kg: String?; public init(name: String, goal: String, kg: String? = nil) { self.name = name; self.goal = goal; self.kg = kg } }
    /// Las comidas de hoy y las ya marcadas.
    public var meals: [DayMeal]?
    public var mealsEaten: [String]?
    public var kcal: Int?
    public var protein: Int?
    public var carbs: Int?
    public var fats: Int?
    /// Cómo te llama la pantera.
    public var name: String?
    public init() {}

    /// La pantera y la tortuga, en el App Group: la app las deja una vez por dibujo.
    public static func mascotURL(_ pose: String) -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WorkoutActivityThumbnail.appGroupID)?.appendingPathComponent("mascota-\(pose)-1.png")
    }
    public static let poses = ["choca", "pantera-alto", "pantera-anima", "pantera-explica", "pantera-senala", "tortuga-duda", "tortuga-movil", "tortuga-salta", "tortuga-selfie"]

    private static let key = "widget.snapshot"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: WorkoutActivityThumbnail.appGroupID) }
    /// La figura de la próxima sesión, a color y sin fondo.
    public static var figureURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WorkoutActivityThumbnail.appGroupID)?.appendingPathComponent("widget-figure.png")
    }
    public static func load() -> WidgetSnapshot {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetSnapshot.self, from: $0) } ?? WidgetSnapshot()
    }
    public func save() { Self.defaults?.set(try? JSONEncoder().encode(self), forKey: Self.key) }
}

/// Lo que te queda al mes, solo en cuentas admin: sin esto, el widget de dinero ni aparece en la galería.
public struct MoneySnapshot: Codable, Equatable {
    public var gross = 0.0, vat = 0.0, apple = 0.0, costs = 0.0, net = 0.0
    public var payers = 0
    public init() {}

    private static let key = "widget.money"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: WorkoutActivityThumbnail.appGroupID) }
    public static func load() -> MoneySnapshot? { defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(MoneySnapshot.self, from: $0) } }
    public func save() {
        guard Self.load() != self else { return }
        Self.defaults?.set(try? JSONEncoder().encode(self), forKey: Self.key)
        WidgetCenter.shared.reloadAllTimelines()
    }
    public static func clear() {
        guard defaults?.object(forKey: key) != nil else { return }
        defaults?.removeObject(forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Buzón de comandos Live Activity (App Group)
// El intent (extensión) escribe, la app lee al volver al primer plano.

public enum LiveActivityCommand: String {
    case skipRest    = "skipRest"
    case restPlus    = "restPlus"
    case completeSet = "completeSet"
    // Ajustar la serie pendiente sin desbloquear (como Symmetry): ±2,5 kg y ±1 rep.
    case weightUp    = "weightUp"
    case weightDown  = "weightDown"
    case repsUp      = "repsUp"
    case repsDown    = "repsDown"

    /// La app lo escucha y aplica el comando en cuanto llega (también en segundo plano).
    public static let notification = Notification.Name("autopilot.liveActivityCommand")

    private static let key = "la_pending_command"
    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: WorkoutActivityThumbnail.appGroupID)
    }

    /// El intent lo escribe desde la extensión.
    public func enqueue() {
        Self.defaults?.set(rawValue, forKey: Self.key)
        Self.defaults?.synchronize()
    }

    /// La app lo aplica aunque la pantalla del entreno no esté abierta (o la app esté cerrada: iOS la
    /// despierta en segundo plano para el botón). Devuelve `true` si ya lo aplicó.
    @MainActor public static var headlessHandler: ((LiveActivityCommand) -> Bool)?

    /// Botón pulsado en la Live Activity: se aplica al momento; si la app no puede (la pantalla del
    /// entreno está abierta y lo hará ella), se deja en el buzón y se avisa.
    @MainActor public static func dispatch(_ command: LiveActivityCommand) {
        if headlessHandler?(command) == true { return }
        command.enqueue()
        NotificationCenter.default.post(name: notification, object: nil)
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
// MARK: - Botones de la Live Activity (rediseño 12-2026)
// `LiveActivityIntent` y en los dos objetivos (app y extensión): iOS ejecuta `perform()` en la app, en
// segundo plano y sin desbloquear, y la actividad se actualiza al momento. Útil en el gimnasio: marcar la
// serie, sumar descanso o saltarlo sin tocar la app.

public struct CompleteSetIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "Serie hecha"
    public init() {}
    public func perform() async throws -> some IntentResult {
        await LiveActivityCommand.dispatch(.completeSet)
        return .result()
    }
}

public struct WeightUpIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "+2,5 kg"
    public init() {}
    public func perform() async throws -> some IntentResult {
        await LiveActivityCommand.dispatch(.weightUp)
        return .result()
    }
}

public struct WeightDownIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "−2,5 kg"
    public init() {}
    public func perform() async throws -> some IntentResult {
        await LiveActivityCommand.dispatch(.weightDown)
        return .result()
    }
}

public struct RepsUpIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "+1 repetición"
    public init() {}
    public func perform() async throws -> some IntentResult {
        await LiveActivityCommand.dispatch(.repsUp)
        return .result()
    }
}

public struct RepsDownIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "−1 repetición"
    public init() {}
    public func perform() async throws -> some IntentResult {
        await LiveActivityCommand.dispatch(.repsDown)
        return .result()
    }
}

public struct RestPlusIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "+15 s de descanso"
    public init() {}
    public func perform() async throws -> some IntentResult {
        await LiveActivityCommand.dispatch(.restPlus)
        return .result()
    }
}

public struct SkipRestIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "Saltar descanso"
    public init() {}
    public func perform() async throws -> some IntentResult {
        await LiveActivityCommand.dispatch(.skipRest)
        return .result()
    }
}
#endif
