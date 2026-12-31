import SwiftUI
import Supabase

/// Lo de hoy, en un único valor: se publica de golpe y se cachea por usuario y día.
/// Gramos de proteína, carbos y grasas del plan (Codable para poder guardarlos en disco).
struct MacroSum: Codable, Equatable {
    var p: Double
    var c: Double
    var f: Double
}

struct TodaySnapshot: Codable {
    /// Siguiente sesión de la rutina que falta esta semana (entreno o actividad); nil si están todas.
    var plan: DayPlan?
    /// Sesiones de la rutina en orden.
    var scheduled: [DayPlan] = []
    var completedToday = false
    /// Sesiones (su clave `day`) hechas esta semana, desde el lunes.
    var doneDays: [String]?
    /// Hay un entreno a medias de hoy: la acción pasa a ser «Continuar entreno».
    var resumable = false
    var firstName = ""
    var calories: Int?
    /// Aún no hay rutina (ni sesiones ni descansos): Inicio invita a prepararla.
    var noPlan: Bool?
    /// Gramos de proteína, carbos y grasas del plan (la cifra de Proteína).
    var macros: MacroSum?
    /// Número de comidas del plan (la barra de las cifras de Calorías y Proteína).
    var mealCount = 0
    var meals: [DayMeal]?
    /// Fechas (yyyy-MM-dd) de esta semana con algún entreno o actividad hecha (tira de días).
    var trainedDates: [String]? = nil
    /// Sesiones (`day_label`) hechas cada fecha de esta semana: la tarjeta de un día pasado.
    var doneByDate: [String: [String]]? = nil
    /// Semanas consecutivas con al menos un entreno hasta hoy (racha de semanas).
    var streakWeeks: Int = 0
}

/// Cache (por usuario y día) de lo de hoy: Inicio pinta sin esperar a la red, también en frío.
/// Si falta en memoria, o hubo un cambio local (sesión hecha, rutina guardada), se rehace al momento
/// con la rutina y lo hecho de la caché de Entrenar y el nombre y la nutrición de la última copia.
@MainActor
final class TodayCache {
    static let shared = TodayCache()
    private var items: [String: (snapshot: TodaySnapshot?, revision: Int)] = [:]

    func snapshot(userId: UUID) -> TodaySnapshot? {
        let k = key(userId)
        let revision = TrainingRepo.revision(userId: userId)
        if let hit = items[k], hit.revision == revision { return hit.snapshot }
        let rebuilt = rebuild(userId: userId)
        items[k] = (rebuilt, revision)
        return rebuilt
    }

    func save(_ snapshot: TodaySnapshot, userId: UUID) {
        items[key(userId)] = (snapshot, TrainingRepo.revision(userId: userId))
    }

    private func rebuild(userId: UUID) -> TodaySnapshot? {
        let today = Snapshots.load(TodaySnapshot.self, HomeView.cacheKey(userId))
        guard let base = today ?? Snapshots.load(TodaySnapshot.self, HomeView.latestKey(userId)),
              let days = TrainingRepo.instantPlan(userId: userId),
              let done = TrainingRepo.instantCompletions(userId: userId, since: LocalDate.daysAgo(6))
        else { return today }
        var snap = HomeView.buildSnapshot(days: days, completions: done, planFailed: false,
                                          draftDay: ActiveWorkout.restore(userId: userId.uuidString.lowercased()).flatMap(HomeView.planDraftDay),
                                          firstName: base.firstName, calories: base.calories)
        snap.macros = base.macros
        snap.mealCount = base.mealCount
        snap.meals = base.meals
        return snap
    }

    private func key(_ userId: UUID) -> String {
        "\(userId.uuidString.lowercased())|\(LocalDate.string())"
    }
}

/// Cifras del entreno de hoy ya completado (mismo cálculo que el resumen de `WorkoutView`).
struct TodayResult {
    var exercises: Int
    var sets: Int
    var volume: Double
    var records: [String]
}

// MARK: - Piezas compartidas de los resultados
