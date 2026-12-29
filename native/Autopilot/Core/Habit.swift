import Foundation

/// Reglas del hábito (racha con comodín, reto, niveles, logros y resumen semanal). Puras, sin red ni vistas:
/// las mismas que `src/shared/lib/habit.ts` en la web; si cambia una, cambia la otra.
enum HabitRules {
    // MARK: Fechas

    static let calendar: Calendar = {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = .current
        return c
    }()

    static func parse(_ ymd: String) -> Date? {
        let p = ymd.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        // A mediodía: ningún cambio de hora mueve el día.
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }

    static func ymd(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Lunes de la semana de esa fecha.
    static func monday(_ date: Date) -> Date {
        let day = parse(ymd(date)) ?? date
        let back = (calendar.component(.weekday, from: day) + 5) % 7
        return calendar.date(byAdding: .day, value: -back, to: day) ?? day
    }

    static func addDays(_ n: Int, _ date: Date) -> Date { calendar.date(byAdding: .day, value: n, to: date) ?? date }

    // MARK: Racha con comodín

    struct Streak: Equatable {
        /// Semanas entrenadas (las que salva el comodín no suman).
        var weeks = 0
        var trainedThisWeek = false
        /// Lunes de las semanas que ha salvado un comodín.
        var frozen: [String] = []
        /// Queda el comodín del mes de esta semana.
        var freezeAvailable = true
    }

    /// Semanas seguidas con al menos un entreno. Un comodín por mes salva una semana en blanco (enfermedad,
    /// viaje); dos seguidas la cortan siempre.
    static func streak(days: Set<String>, now: Date = Date()) -> Streak {
        streak(trainedWeeks: trainedWeeks(days), now: now)
    }

    private static func trainedWeeks(_ days: Set<String>) -> Set<String> { Set(days.compactMap(parse).map { ymd(monday($0)) }) }

    private static func streak(trainedWeeks trained: Set<String>, now: Date) -> Streak {
        let thisMonday = monday(now)
        var result = Streak(trainedThisWeek: trained.contains(ymd(thisMonday)))
        var usedMonths = Set<String>()
        var cursor = result.trainedThisWeek ? thisMonday : addDays(-7, thisMonday)
        while true {
            let key = ymd(cursor)
            if trained.contains(key) {
                result.weeks += 1
            } else {
                let month = String(key.prefix(7))
                guard !usedMonths.contains(month), trained.contains(ymd(addDays(-7, cursor))) else { break }
                usedMonths.insert(month)
                result.frozen.append(key)
            }
            cursor = addDays(-7, cursor)
        }
        // Nada que salvar: un comodín sin racha detrás no cuenta como gastado.
        if result.weeks == 0 { result.frozen = [] }
        result.freezeAvailable = !result.frozen.contains { $0.hasPrefix(ymd(thisMonday).prefix(7)) }
        return result
    }

    /// La racha más larga de todo el historial, con la misma regla.
    static func longestStreak(days: Set<String>) -> Int {
        let weeks = trainedWeeks(days)
        return weeks.compactMap(parse).map { streak(trainedWeeks: weeks, now: $0).weeks }.max() ?? 0
    }

    // MARK: Reto de la sesión

    struct Mark: Equatable { var kg: Double; var reps: Int }
    struct Challenge: Equatable { let exercise: String; let kg: Double; let reps: Int }

    static func oneRepMax(_ kg: Double, _ reps: Int) -> Double { kg * (1 + Double(reps) / 30) }

    /// Una repetición más que la mejor serie de la última vez, en el primer ejercicio con historial. Tras una
    /// sesión muy dura (RPE ≥ 9) no hay reto: toca recuperar.
    static func challenge(exercises: [String], previous: [String: [Mark]], previousRpe: Int?) -> Challenge? {
        if let previousRpe, previousRpe >= 9 { return nil }
        for name in exercises {
            let sets = (previous[name] ?? []).filter { $0.reps > 0 }
            guard var best = sets.first else { continue }
            for set in sets.dropFirst() where beats(set, best) { best = set }
            return Challenge(exercise: name, kg: best.kg, reps: best.reps + 1)
        }
        return nil
    }

    private static func beats(_ a: Mark, _ b: Mark) -> Bool {
        let x = oneRepMax(a.kg, a.reps), y = oneRepMax(b.kg, b.reps)
        return x != y ? x > y : a.reps > b.reps
    }

    /// Superado con ese peso y repeticiones, o con otra combinación que valga lo mismo o más.
    static func meets(_ set: Mark, _ target: Challenge) -> Bool {
        guard set.reps > 0 else { return false }
        if target.kg <= 0 { return set.kg > 0 || set.reps >= target.reps }
        return oneRepMax(set.kg, set.reps) + 1e-9 >= oneRepMax(target.kg, target.reps)
    }

    // MARK: Niveles de fuerza

    /// Lo que has mejorado tu 1RM estimado desde tu primera marca: no compara con nadie ni con tablas ajenas.
    static let levels: [(name: String, ratio: Double)] = [("Bronce", 1), ("Plata", 1.1), ("Oro", 1.25), ("Platino", 1.5), ("Diamante", 2)]

    struct Level: Equatable {
        let index: Int
        let name: String
        let next: String?
        /// Kg de 1RM estimado que faltan, redondeados hacia arriba al medio kilo.
        let remainingKg: Double
        /// Avance hacia el siguiente nivel, 0–1.
        let progress: Double
    }

    static func level(first: Double, best: Double) -> Level? {
        guard first > 0, best > 0 else { return nil }
        let ratio = best / first + 1e-9
        let index = levels.lastIndex { ratio >= $0.ratio } ?? 0
        guard index + 1 < levels.count else { return Level(index: index, name: levels[index].name, next: nil, remainingKg: 0, progress: 1) }
        let from = first * levels[index].ratio, to = first * levels[index + 1].ratio
        return Level(index: index, name: levels[index].name, next: levels[index + 1].name,
                     remainingKg: ((to - best) * 2 - 1e-9).rounded(.up) / 2,
                     progress: min(max((best - from) / (to - from), 0), 1))
    }

    // MARK: Logros

    struct Stats: Equatable { var sessions = 0; var volumeKg = 0.0; var longestStreak = 0; var bestLevel = -1 }
    struct Achievement: Identifiable, Equatable {
        enum Kind { case sessions, volume, streak, level }
        let id: String; let title: String; let detail: String; let kind: Kind; let target: Double
    }

    static let achievements: [Achievement] = [
        .init(id: "s1", title: "Primer paso", detail: "Tu primer entreno", kind: .sessions, target: 1),
        .init(id: "s10", title: "En marcha", detail: "10 entrenos", kind: .sessions, target: 10),
        .init(id: "s25", title: "Constante", detail: "25 entrenos", kind: .sessions, target: 25),
        .init(id: "s50", title: "Medio centenar", detail: "50 entrenos", kind: .sessions, target: 50),
        .init(id: "s100", title: "Centenario", detail: "100 entrenos", kind: .sessions, target: 100),
        .init(id: "v10", title: "Diez toneladas", detail: "10.000 kg movidos", kind: .volume, target: 10_000),
        .init(id: "v50", title: "Carga pesada", detail: "50.000 kg movidos", kind: .volume, target: 50_000),
        .init(id: "v100", title: "Cien toneladas", detail: "100.000 kg movidos", kind: .volume, target: 100_000),
        .init(id: "r4", title: "Un mes firme", detail: "4 semanas de racha", kind: .streak, target: 4),
        .init(id: "r12", title: "Hábito", detail: "12 semanas de racha", kind: .streak, target: 12),
        .init(id: "r26", title: "Medio año", detail: "26 semanas de racha", kind: .streak, target: 26),
        .init(id: "l2", title: "Primer Oro", detail: "Un ejercicio en nivel Oro", kind: .level, target: 2),
    ]

    static func value(_ a: Achievement, _ stats: Stats) -> Double {
        switch a.kind {
        case .sessions: Double(stats.sessions)
        case .volume: stats.volumeKg
        case .streak: Double(stats.longestStreak)
        case .level: Double(max(stats.bestLevel, 0))
        }
    }

    static func unlocked(_ stats: Stats) -> [Achievement] { achievements.filter { value($0, stats) >= $0.target } }

    /// Lo que pone la medalla: «10», «50 t», «Oro».
    static func badge(_ a: Achievement) -> String {
        switch a.kind {
        case .volume: "\(Int(a.target / 1000)) t"
        case .level: levels[Int(a.target)].name
        default: "\(Int(a.target))"
        }
    }

    // MARK: Resumen semanal

    /// Un ejercicio en un día de entreno: lo mínimo que necesitan el resumen, los niveles y los logros.
    struct Entry: Equatable { let exercise: String; let day: String; let volumeKg: Double; let best1Rm: Double? }
    struct Recap: Equatable {
        let monday: String; let sessions: Int; let volumeKg: Double; let previousVolumeKg: Double
        /// Ejercicios que esa semana superaron su mejor 1RM estimado anterior.
        let records: [String]
        /// Ejercicios hechos esa semana, por número de días.
        let exercises: [String]
    }

    /// El domingo, la semana que acaba; el resto de días, la anterior. Sin entrenos esa semana, nada.
    static func recap(_ entries: [Entry], now: Date = Date()) -> Recap? {
        let current = monday(now)
        let sunday = ymd(addDays(6, current)) == ymd(now)
        let start = sunday ? current : addDays(-7, current)
        let from = ymd(start), to = ymd(addDays(7, start)), before = ymd(addDays(-7, start))
        let week = entries.filter { $0.day >= from && $0.day < to }
        guard !week.isEmpty else { return nil }
        var records: [String] = []
        for name in Set(week.map(\.exercise)).sorted() {
            let best = week.filter { $0.exercise == name }.compactMap(\.best1Rm).max() ?? 0
            let earlier = entries.filter { $0.exercise == name && $0.day < from }.compactMap(\.best1Rm).max() ?? 0
            if earlier > 0, best > earlier { records.append(name) }
        }
        let count = Dictionary(grouping: week, by: \.exercise).mapValues(\.count)
        return Recap(monday: from, sessions: Set(week.map(\.day)).count,
                     volumeKg: week.reduce(0) { $0 + $1.volumeKg },
                     previousVolumeKg: entries.filter { $0.day >= before && $0.day < from }.reduce(0) { $0 + $1.volumeKg },
                     records: records,
                     exercises: count.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key))
    }
}

/// La frase que recibe en cada pestaña, sin personajes. Igual que `greetings.ts` en la web: cambia las dos a la vez.
struct Greeting: Equatable {
    let title: String, detail: String

    enum Moment { case starter, empty, start, resume, done, week }

    /// «nico pérez» → «Nico».
    static func callName(_ name: String?) -> String {
        let first = (name ?? "").split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty || first.contains("@") ? "" : first.prefix(1).uppercased() + first.dropFirst()
    }

    static func home(_ moment: Moment, name: String = "", minutes: Int? = nil, setsLeft: Int = 0) -> Greeting {
        switch moment {
        case .starter: Greeting(title: name.isEmpty ? "¡Ey!" : "¡Ey, \(name)!", detail: "Te preparo la rutina en un momento.")
        case .empty: Greeting(title: "Nos falta una sesión", detail: "Añádela y empezamos.")
        case .resume: Greeting(title: "¡No lo dejes a medias!",
                                  detail: setsLeft == 1 ? "Te queda 1 serie." : setsLeft > 1 ? "Te quedan \(setsLeft) series." : "Ya casi lo tienes.")
        case .done: Greeting(title: name.isEmpty ? "¡Muy bien!" : "¡Muy bien, \(name)!", detail: "Por hoy ya está. Descansa.")
        case .week: Greeting(title: "¡Semana completa!", detail: "El lunes empezamos otra.")
        case .start: Greeting(title: name.isEmpty ? "¿Entrenamos?" : "\(name), ¿entrenamos?",
                                 detail: minutes.map { "Son unos \($0) minutos." } ?? "Yo te acompaño.")
        }
    }

    /// Lo que Plus haría justo ahora, en una fila de Hoy: ayuda con lo que acabas de hacer, no un anuncio.
    static func plusStep(_ moment: Moment?) -> Greeting {
        switch moment {
        case .done: Greeting(title: "¿Cuánto peso la próxima vez?", detail: "Plus lo calcula con lo que has levantado.")
        case .week: Greeting(title: "¿Subimos un poco?", detail: "Plus te dice cuánto peso añadir.")
        default: Greeting(title: "¿Y qué como hoy?", detail: "Plus te prepara las comidas con lo que te gusta.")
        }
    }

    static let training = Greeting(title: "¿Qué entrenamos?", detail: "Elige una o crea la tuya.")
    static let nutrition = Greeting(title: "¿Qué comemos hoy?", detail: "Lo tienes todo aquí.")
    static let settings = Greeting(title: "Ponla a tu gusto", detail: "Cambia lo que quieras.")
    static func progress(streak: Int) -> Greeting {
        streak > 1 ? Greeting(title: "¡\(streak) semanas seguidas!", detail: "Así se hace.")
            : Greeting(title: "Aquí se ve tu esfuerzo", detail: "Entrena y lo verás crecer.")
    }
}
