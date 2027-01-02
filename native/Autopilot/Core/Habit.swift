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

    struct Stats: Equatable { var sessions = 0; var volumeKg = 0.0; var longestStreak = 0; var bestLevel = -1; /** Los logros con gracia, por su id. */ var feats: [String: Double] = [:] }
    struct Achievement: Identifiable, Equatable {
        enum Kind { case sessions, volume, streak, level, feat }
        let id: String; let title: String; let detail: String; let kind: Kind; let target: Double
        /// Lo que pone la medalla de un reto tuyo.
        var badge: String? = nil
    }

    static let achievements: [Achievement] = [
        .init(id: "s1", title: "Ya eres de los nuestros", detail: "Tu primer entreno", kind: .sessions, target: 1),
        .init(id: "s10", title: "Esto va en serio", detail: "10 entrenos", kind: .sessions, target: 10),
        .init(id: "s25", title: "Cliente fijo", detail: "25 entrenos", kind: .sessions, target: 25),
        .init(id: "s50", title: "Como en casa", detail: "50 entrenos", kind: .sessions, target: 50),
        .init(id: "s100", title: "Leyenda del gym", detail: "100 entrenos", kind: .sessions, target: 100),
        .init(id: "v10", title: "Dos elefantes", detail: "10.000 kg movidos: lo que pesan los dos", kind: .volume, target: 10_000),
        .init(id: "v50", title: "Levantaste un avión", detail: "50.000 kg movidos: uno de pasajeros, vacío", kind: .volume, target: 50_000),
        .init(id: "v100", title: "Una ballena azul", detail: "100.000 kg movidos, y es el animal más grande", kind: .volume, target: 100_000),
        .init(id: "v420", title: "La Estación Espacial", detail: "420.000 kg movidos: la has puesto en órbita tú", kind: .volume, target: 420_000),
        .init(id: "r4", title: "Un mes sin fallar", detail: "4 semanas de racha", kind: .streak, target: 4),
        .init(id: "r12", title: "No hay quien te pare", detail: "12 semanas de racha", kind: .streak, target: 12),
        .init(id: "r26", title: "Medio año a fuego", detail: "26 semanas de racha", kind: .streak, target: 26),
        .init(id: "r52", title: "Un año entero", detail: "52 semanas de racha", kind: .streak, target: 52),
        .init(id: "l2", title: "De oro", detail: "Un ejercicio en nivel Oro", kind: .level, target: 2),
        .init(id: "l4", title: "Diamante en bruto", detail: "Un ejercicio en nivel Diamante", kind: .level, target: 4),
        .init(id: "f_lunes", title: "Enemigo de los lunes", detail: "Entrena 8 lunes", kind: .feat, target: 8),
        .init(id: "f_finde", title: "Finde completo", detail: "Sábado y domingo, los dos", kind: .feat, target: 1),
        .init(id: "f_vuelta", title: "Nunca me fui", detail: "Vuelve después de dos semanas sin venir", kind: .feat, target: 1),
        .init(id: "f_bestia", title: "Modo bestia", detail: "5.000 kg en un solo entreno", kind: .feat, target: 5000),
        .init(id: "f_explora", title: "Lo pruebo todo", detail: "20 ejercicios distintos", kind: .feat, target: 20),
        .init(id: "f_uvas", title: "Entre uva y uva", detail: "Entrena en Nochevieja o en Año Nuevo", kind: .feat, target: 1),
    ]
    /// Lo que pone la medalla de los que no se cuentan por entrenos, kilos ni semanas.
    private static let featBadges = ["f_lunes": "Lunes", "f_finde": "S + D", "f_vuelta": "Volví", "f_bestia": "5 t", "f_explora": "20", "f_uvas": "Uvas"]

    /// Todo lo que miden los logros, de tus días de entreno. `bestLevel`, el mejor nivel de tus ejercicios.
    static func stats(_ entries: [Entry], bestLevel: Int) -> Stats {
        var perDay: [String: Double] = [:]
        for entry in entries { perDay[entry.day, default: 0] += entry.volumeKg }
        let days = perDay.keys.sorted(), dates = days.map { parse($0) ?? .distantPast }
        func weekday(_ date: Date) -> Int { calendar.component(.weekday, from: date) }
        return Stats(sessions: days.count, volumeKg: entries.reduce(0) { $0 + $1.volumeKg }, longestStreak: longestStreak(days: Set(days)), bestLevel: bestLevel, feats: [
            "f_lunes": Double(dates.filter { weekday($0) == 2 }.count),
            "f_finde": Double(dates.filter { weekday($0) == 7 && perDay[ymd(addDays(1, $0))] != nil }.count),
            // Dos semanas o más entre un entreno y el siguiente.
            "f_vuelta": Double(zip(days.dropFirst(), dates).filter { day, before in day >= ymd(addDays(14, before)) }.count),
            "f_bestia": perDay.values.max() ?? 0,
            "f_explora": Double(Set(entries.map(\.exercise)).count),
            "f_uvas": Double(days.filter { $0.hasSuffix("-12-31") || $0.hasSuffix("-01-01") }.count),
        ])
    }

    static func value(_ a: Achievement, _ stats: Stats) -> Double {
        switch a.kind {
        case .sessions: Double(stats.sessions)
        case .volume: stats.volumeKg
        case .streak: Double(stats.longestStreak)
        case .level: Double(max(stats.bestLevel, 0))
        case .feat: stats.feats[a.id] ?? 0
        }
    }

    static func unlocked(_ stats: Stats) -> [Achievement] { achievements.filter { value($0, stats) >= $0.target } }

    /// Lo que pone la medalla: «10», «50 t», «Oro».
    static func badge(_ a: Achievement) -> String {
        if let badge = a.badge ?? featBadges[a.id] { return badge }
        return switch a.kind {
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

    static func home(_ moment: Moment, now: Date = Date(), setsLeft: Int = 0) -> Greeting {
        let text = now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "es_ES")))
        let day = text.prefix(1).uppercased() + text.dropFirst()
        return Greeting(title: "Hoy", detail: moment == .resume && setsLeft > 0
                            ? "Entreno a medias · \(setsLeft == 1 ? "queda 1 serie" : "quedan \(setsLeft) series")" : day)
    }

    static let training = Greeting(title: "Entreno", detail: "")
    static let nutrition = Greeting(title: "Nutrición", detail: "")
    static let settings = Greeting(title: "Ajustes", detail: "")
    static let progress = Greeting(title: "Progreso", detail: "")
}

// MARK: - Retos

/// Un reto tuyo: lo mide la app con tus series (o lo marcas tú, en `manual`). `from`, desde cuándo cuentan entrenos y kilos.
/// Mismos cálculos y textos que `challenges.ts` en la web: cambiar los dos a la vez.
struct Challenge: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case kg, reps, sessions, volume, streak, manual }
    var id = UUID().uuidString.lowercased()
    var title: String
    var kind: Kind
    var target: Double
    var exercise: String? = nil
    var from = ""
    var done: String? = nil
    /// Los que se pueden tener a la vez sin hacer.
    static let limit = 5

    typealias History = [String: [ExerciseEntry]]

    private static func text(_ n: Double) -> String { n.rounded() == n ? NumberText.grouped(n) : NumberText.decimal(n, digits: 1) }
    private static func days(_ history: History) -> Set<String> { Set(history.values.joined().map { HabitRules.ymd($0.date) }) }
    private var unit: String {
        switch kind {
        case .kg, .volume: "kg"
        case .reps: target == 1 ? "repetición" : "repeticiones"
        case .sessions: target == 1 ? "entreno" : "entrenos"
        case .streak: target == 1 ? "semana" : "semanas"
        case .manual: ""
        }
    }

    func value(_ history: History) -> Double {
        if done != nil { return target }
        let own = exercise.flatMap { history[$0] } ?? []
        switch kind {
        case .kg: return own.compactMap(\.topKg).max() ?? 0
        case .reps: return Double(own.compactMap(\.topReps).max() ?? 0)
        case .sessions: return Double(Self.days(history).filter { $0 >= from }.count)
        case .volume: return history.values.joined().filter { HabitRules.ymd($0.date) >= from }.reduce(0) { $0 + $1.volumeKg }
        case .streak: return Double(HabitRules.longestStreak(days: Self.days(history)))
        case .manual: return 0
        }
    }

    /// «80 de 100 kg».
    func progressText(_ value: Double) -> String {
        kind == .manual ? "Márcalo tú cuando lo consigas" : "\(Self.text(min((value * 10).rounded(.down) / 10, target))) de \(Self.text(target)) \(unit)"
    }

    /// Un reto conseguido es una medalla más.
    var medal: HabitRules.Achievement {
        let shape: HabitRules.Achievement.Kind = kind == .sessions ? .sessions : kind == .volume ? .volume : kind == .streak ? .streak : .level
        return .init(id: id, title: title, detail: kind == .manual ? "Tu reto" : "\(Self.text(target)) \(unit)" + (exercise.map { " en \($0)" } ?? ""), kind: shape, target: target,
                     badge: kind == .manual ? "✓" : kind == .volume && target >= 1000 ? "\(Self.text(target / 1000)) t" : Self.text(target))
    }

    /// Pone fecha a los que ya están; devuelve también cuáles son nuevos.
    static func settle(_ list: [Challenge], _ history: History, today: String) -> (list: [Challenge], fresh: [Challenge]) {
        var fresh: [Challenge] = []
        let next = list.map { item -> Challenge in
            guard item.done == nil, item.kind != .manual, item.value(history) >= item.target else { return item }
            var done = item
            done.done = today
            fresh.append(done)
            return done
        }
        return (next, fresh)
    }

    private static func plain(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES")).lowercased()
        let kept = folded.map { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "," || $0 == "." ? $0 : " " }
        return " " + String(kept).split(separator: " ").joined(separator: " ") + " "
    }

    /// Lo que has escrito, hecho reto: «100 kg en press banca», «20 entrenos», «12 dominadas». Lo que no se puede medir lo marcas tú.
    static func parse(_ input: String, exercises: [String]) -> Challenge? {
        let clean = String(input.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(60))
        guard clean.count >= 3 else { return nil }
        let title = clean.prefix(1).uppercased() + clean.dropFirst(), said = plain(clean)
        let manual = Challenge(title: title, kind: .manual, target: 1)
        func has(_ words: String...) -> Bool { words.contains { said.contains(" \($0) ") } }
        guard let start = said.firstIndex(where: \.isNumber) else { return manual }
        var raw = String(said[start...].prefix { $0.isNumber || $0 == "." || $0 == "," })
        while let last = raw.last, !last.isNumber { raw.removeLast() }
        let groups = raw.split(separator: ".", omittingEmptySubsequences: false)
        let thousands = groups.count > 1 && (1...3).contains(groups[0].count) && groups.dropFirst().allSatisfy { $0.count == 3 && $0.allSatisfy(\.isNumber) }
        guard let amount = Double(thousands ? raw.replacingOccurrences(of: ".", with: "") : raw.replacingOccurrences(of: ",", with: ".")), amount > 0, amount <= 10_000_000 else { return manual }
        // El ejercicio: el nombre del que más palabras has dicho; con todas, mejor.
        var exercise: String?, top = 0.0
        for name in exercises {
            let words = plain(name).split(separator: " ").map(String.init).filter { $0.count > 3 }
            let hits = words.filter { said.contains(" \($0)") || ($0.hasSuffix("s") && said.contains(" \($0.dropLast()) ")) }.count
            guard hits > 0, hits == words.count || hits >= 2 else { continue }
            let score = Double(hits) + Double(hits) / Double(words.count)
            if score > top { exercise = name; top = score }
        }
        let rest = said[start...].dropFirst(raw.count)
        if said.contains(" tonelada") { return Challenge(title: title, kind: .volume, target: amount * 1000) }
        if has("kg", "kgs", "kilo", "kilos") || rest.hasPrefix("kg") {
            if let exercise { return Challenge(title: title, kind: .kg, target: amount, exercise: exercise) }
            return has("mover", "levantar", "total", "volumen", "muevo", "levanto") ? Challenge(title: title, kind: .volume, target: amount) : manual
        }
        let whole = max(1, amount.rounded())
        if has("entreno", "entrenos", "entrenar", "sesion", "sesiones"), !said.contains(" semana") { return Challenge(title: title, kind: .sessions, target: whole) }
        if has("semana", "semanas"), has("racha") || said.contains(" seguid") || said.contains(" sin fallar") || said.contains(" sin parar") { return Challenge(title: title, kind: .streak, target: whole) }
        return exercise.map { Challenge(title: title, kind: .reps, target: whole, exercise: $0) } ?? manual
    }

    /// Tres retos hechos a tu medida con lo que entrenas; los que ya tienes no se repiten.
    static func suggest(_ history: History, active: [Challenge], now: Date = Date()) -> [Challenge] {
        let open = active.filter { $0.done == nil }
        var out: [Challenge] = []
        let ranked = history.sorted { $0.value.count != $1.value.count ? $0.value.count > $1.value.count : $0.key < $1.key }
        func kg(_ list: [ExerciseEntry]) -> Double { list.compactMap(\.topKg).max() ?? 0 }
        // El siguiente peso redondo de lo que más haces.
        if let lift = ranked.first(where: { item in kg(item.value) > 0 && !open.contains { $0.kind == .kg && $0.exercise == item.key } }) {
            let best = kg(lift.value), step: Double = best < 40 ? 5 : 10
            var target = (best / step).rounded(.down) * step + step
            if target - best < step / 4 { target += step }
            out.append(Challenge(title: "\(text(target)) kg en \(lift.key)", kind: .kg, target: target, exercise: lift.key))
        }
        // Un mes a tu ritmo, y uno más por semana.
        if !open.contains(where: { $0.kind == .sessions }) {
            let from = HabitRules.ymd(HabitRules.addDays(-27, now)), to = HabitRules.ymd(now)
            let sessions = min(20, max(8, days(history).filter { $0 >= from && $0 <= to }.count + 4))
            out.append(Challenge(title: "\(sessions) entrenos más", kind: .sessions, target: Double(sessions)))
        }
        if let free = ranked.first(where: { item in kg(item.value) == 0 && item.value.contains { ($0.topReps ?? 0) > 0 } && !open.contains { $0.kind == .reps && $0.exercise == item.key } }) {
            let target = (free.value.compactMap(\.topReps).max() ?? 0) + 3
            out.append(Challenge(title: "\(target) repeticiones de \(free.key)", kind: .reps, target: Double(target), exercise: free.key))
        } else if !open.contains(where: { $0.kind == .streak }) {
            let best = HabitRules.longestStreak(days: days(history))
            let target = [2, 4, 8, 12, 16, 26, 52].first { $0 > best } ?? best + 4
            out.append(Challenge(title: "\(target) semanas seguidas", kind: .streak, target: Double(target)))
        }
        return out
    }
}

/// Tus retos: al momento en el móvil y, detrás, en tu cuenta; manda la copia más reciente (`useChallenges` en la web).
enum ChallengeStore {
    private struct Stored: Codable { var items: [Challenge]; var at: String }
    private struct Row: Decodable { let items: [Challenge]; let updated_at: String }
    private struct Upsert: Encodable { let user_id: String; let items: [Challenge]; let updated_at: String }
    private static func key(_ userId: String) -> String { "challenges|\(userId.lowercased())" }

    private static func date(_ iso: String) -> Date? {
        ISODate.parse(iso)
    }

    // En los ajustes del aparato y no en la caché, que el sistema puede borrar.
    private static func read(_ userId: String) -> Stored? { UserDefaults.standard.data(forKey: key(userId)).flatMap { try? JSONDecoder().decode(Stored.self, from: $0) } }
    private static func write(_ stored: Stored, _ userId: String) { UserDefaults.standard.set(try? JSONEncoder().encode(stored), forKey: key(userId)) }

    static func local(_ userId: String) -> [Challenge] { read(userId)?.items ?? [] }

    static func load(_ userId: String) async -> [Challenge] {
        let mine = read(userId)
        // Sin red o sin la tabla en el servidor: lo del móvil.
        guard let rows: [Row] = try? await Backend.client.from("user_challenges").select("items, updated_at").eq("user_id", value: userId).limit(1).execute().value else { return mine?.items ?? [] }
        guard let row = rows.first else {
            if let mine, !mine.items.isEmpty { await push(userId, mine) }
            return mine?.items ?? []
        }
        if let mine, let a = date(mine.at), let b = date(row.updated_at), a > b { await push(userId, mine); return mine.items }
        write(Stored(items: row.items, at: row.updated_at), userId)
        return row.items
    }

    static func save(_ items: [Challenge], _ userId: String) {
        let stored = Stored(items: items, at: ISODate.string())
        write(stored, userId)
        Task { await push(userId, stored) }
    }

    private static func push(_ userId: String, _ stored: Stored) async {
        _ = try? await Backend.client.from("user_challenges").upsert(Upsert(user_id: userId, items: stored.items, updated_at: stored.at), onConflict: "user_id").execute()
    }
}

// MARK: - Lo conseguido en un entreno

/// Récords, músculos que suben de nivel y logros: tu historial con y sin este entreno (`workoutWins.ts` en la web).
struct WorkoutWins {
    struct Record { let name: String; let value: String; let before: String }
    var records: [Record] = []
    var levels: [(muscle: String, level: Int)] = []
    var achievements: [HabitRules.Achievement] = []

    static func compare(before: [String: [ExerciseEntry]], after: [String: [ExerciseEntry]], today: String) -> WorkoutWins {
        func kg(_ n: Double) -> String { NumberText.decimal(n, digits: n.rounded() == n ? 0 : 1) }
        func set(_ e: ExerciseEntry) -> String { "\(kg(e.bestKg ?? 0)) kg × \(e.bestReps ?? 0)" }
        func reps(_ n: Int) -> String { "\(n) \(n == 1 ? "rep" : "reps")" }
        var found: [(record: Record, gain: Double)] = []
        for (name, list) in after {
            guard let now = list.first(where: { HabitRules.ymd($0.date) == today }), let old = before[name], !old.isEmpty else { continue }
            if let best = now.best1Rm {
                guard let top = old.filter({ $0.best1Rm != nil }).max(by: { ($0.best1Rm ?? 0) < ($1.best1Rm ?? 0) }), let was = top.best1Rm, best > was else { continue }
                found.append((Record(name: name, value: set(now), before: set(top)), best / was))
            } else if old.allSatisfy({ $0.best1Rm == nil }) {
                let most = old.compactMap(\.topReps).max() ?? 0, count = now.topReps ?? 0
                if most > 0, count > most { found.append((Record(name: name, value: reps(count), before: reps(most)), Double(count) / Double(most))) }
            }
        }
        let was = HabitProgress.build(history: before), now = HabitProgress.build(history: after)
        var wins = WorkoutWins()
        wins.records = found.sorted { $0.gain != $1.gain ? $0.gain > $1.gain : $0.record.name < $1.record.name }.prefix(3).map(\.record)
        wins.levels = Array(now.ranks.compactMap { muscle, level in was.ranks[muscle].flatMap { level > $0 ? (muscle: muscle, level: level) : nil } }
            .sorted { $0.level != $1.level ? $0.level > $1.level : $0.muscle < $1.muscle }.prefix(2))
        wins.achievements = now.unlocked.filter { item in !was.unlocked.contains { $0.id == item.id } }
        return wins
    }

    /// Lo de este entreno contra lo guardado; nil sin red (entonces las tarjetas se quedan como están).
    /// `celebrate: false`, para volver a enseñarlo después: ni se anuncia ni cierra retos otra vez.
    static func of(_ logs: [String: [SetLog]], date: String, userId: UUID, celebrate: Bool = true) async -> WorkoutWins? {
        guard let saved = await ProgressModel.allLogs(userId: userId) else { return nil }
        let mine = logs.filter { $0.value.contains(where: \.done) }.map { ProgressCompute.AllLog(exercise_name: $0.key, sets_completed: $0.value, logged_at: date) }
        let names = Set(mine.map(\.exercise_name))
        // Lo de hoy ya puede estar guardado: se aparta para comparar con lo de antes.
        let old = saved.filter { !$0.logged_at.hasPrefix(date) || !names.contains($0.exercise_name) }
        func history(_ rows: [ProgressCompute.AllLog]) -> [String: [ExerciseEntry]] { ProgressCompute.detail(allLogs: rows, recordRows: [], weightRows: []).history }
        let after = history(old + mine)
        var wins = compare(before: history(old), after: after, today: date)
        guard celebrate else { return wins }
        let id = userId.uuidString.lowercased()
        // Ya se celebran aquí: Progreso no los anuncia otra vez.
        _ = AchievementStore.takeNew(wins.achievements, userId: id)
        // Tus retos conseguidos hoy, los primeros.
        let settled = Challenge.settle(await ChallengeStore.load(id), after, today: date)
        if !settled.fresh.isEmpty { ChallengeStore.save(settled.list, id); wins.achievements = settled.fresh.map(\.medal) + wins.achievements }
        return wins
    }
}

/// Lo que se lleva cada logro: un icono (solo en el iPhone), una foto de perfil, un sonido de descanso o una tarjeta (`rewards.ts` en la web).
struct Reward {
    enum Kind { case icon, face, sound, card }
    let achievement: String; let kind: Kind; let id: String; let title: String

    static let all: [Reward] = [
        .init(achievement: "s1", kind: .face, id: "rugido", title: "Rugido"),
        .init(achievement: "s10", kind: .icon, id: "noche", title: "Noche"),
        .init(achievement: "s25", kind: .sound, id: "boxeo", title: "Campana de boxeo"),
        .init(achievement: "s50", kind: .card, id: "historia", title: "Mi historia"),
        .init(achievement: "s100", kind: .icon, id: "duo", title: "Las dos"),
        .init(achievement: "v10", kind: .icon, id: "sol", title: "Crema"),
        .init(achievement: "v50", kind: .face, id: "salto", title: "Salto"),
        .init(achievement: "v100", kind: .sound, id: "ballena", title: "Ballena"),
        .init(achievement: "v420", kind: .icon, id: "espacio", title: "Espacio"),
        .init(achievement: "r4", kind: .icon, id: "amarillo", title: "Oliva"),
        .init(achievement: "r12", kind: .icon, id: "pantera", title: "Pantera"),
        .init(achievement: "r26", kind: .icon, id: "fuego", title: "Fuego"),
        .init(achievement: "r52", kind: .icon, id: "anual", title: "Un año"),
        .init(achievement: "l2", kind: .face, id: "press", title: "Press"),
        .init(achievement: "l4", kind: .icon, id: "diamante", title: "Diamante"),
        .init(achievement: "f_lunes", kind: .sound, id: "despertador", title: "Despertador"),
        .init(achievement: "f_finde", kind: .icon, id: "blanco", title: "Blanco"),
        .init(achievement: "f_vuelta", kind: .icon, id: "tortuga", title: "Tortuga"),
        .init(achievement: "f_bestia", kind: .icon, id: "sigilo", title: "Sigilo"),
        .init(achievement: "f_explora", kind: .face, id: "selfie", title: "Selfi"),
        .init(achievement: "f_uvas", kind: .sound, id: "campanadas", title: "Campanadas"),
    ]
    static func of(_ achievement: String) -> Reward? { all.first { $0.achievement == achievement } }
    /// Con qué logro se gana algo; `nil` si es de todos.
    static func goal(_ kind: Kind, _ id: String) -> HabitRules.Achievement? {
        all.first { $0.kind == kind && $0.id == id }.flatMap { reward in HabitRules.achievements.first { $0.id == reward.achievement } }
    }
    static func goalLine(_ goal: HabitRules.Achievement) -> String { "Se gana con «\(goal.title)»: \(goal.detail.prefix(1).lowercased() + goal.detail.dropFirst())." }
    /// «Te da el icono «Noche»».
    func line(_ done: Bool) -> String {
        let what = switch kind { case .icon: "el icono"; case .face: "la foto de perfil"; case .sound: "el sonido de descanso"; case .card: "la tarjeta" }
        return "\(done ? "Tienes" : "Te da") \(what) «\(title)»"
    }
}
