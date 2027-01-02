import Foundation
import Supabase

/// Mismo formato que `supabase/functions/_shared/training-types.ts`.
struct GymExercise: Codable, Hashable, Identifiable {
    var exercise_id: String
    var name: String
    var series: Int
    /// Texto como en la web: «10», «4-6», «30 s».
    var reps: String
    var weight: String
    var rest: String
    var image_url: String?
    var muscle_group: String?
    /// Datos del plan que la app no edita pero que guardar la rutina no puede perder (`training-types.ts`).
    var tracking_mode: String?
    var video_url: String?
    var exercise_type: String?
    var fatigue_level: String?
    /// Superserie con el siguiente ejercicio: se hacen seguidos, sin descanso entre ellos.
    var superset: Bool? = nil
    /// Tipo de cada serie de la rutina, en orden (las que falten son normales).
    var set_kinds: [String]? = nil
    /// Bajadas del dropset por serie: set_drops[i] son las bajadas de la serie i (nil si no es dropset).
    var set_drops: [[SetLog.Drop]?]? = nil
    /// Kilos y repeticiones de cada serie, solo si no son iguales en todas (si no, valen `weight` y `reps`).
    var set_targets: [SetTarget]? = nil
    struct SetTarget: Codable, Hashable { var weight: String; var reps: String }
    var id: String { exercise_id + name }

    /// Kilos y reps de la serie `index`: los suyos o, si todas son iguales, los del ejercicio (`setTarget` en la web).
    func target(_ index: Int) -> SetTarget {
        guard let set_targets, set_targets.indices.contains(index) else { return SetTarget(weight: weight, reps: reps) }
        return set_targets[index]
    }

    /// Primer número de las repeticiones, para proponer la serie.
    var repsTarget: Int { Self.firstReps(reps) }
    static func firstReps(_ text: String) -> Int { text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first ?? 10 }

    enum CodingKeys: String, CodingKey {
        case exercise_id, name, series, reps, weight, rest, image_url, muscle_group
        case tracking_mode, video_url, exercise_type, fatigue_level, superset, set_kinds, set_drops, set_targets
    }

    init(exercise_id: String, name: String, series: Int, reps: String, weight: String, rest: String,
         image_url: String? = nil, muscle_group: String? = nil) {
        self.exercise_id = exercise_id; self.name = name; self.series = series; self.reps = reps
        self.weight = weight; self.rest = rest; self.image_url = image_url; self.muscle_group = muscle_group
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exercise_id = (try? c.decode(String.self, forKey: .exercise_id)) ?? ""
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        series = FlexibleValue.int(c, .series) ?? 3
        reps = FlexibleValue.string(c, .reps) ?? "10"
        weight = FlexibleValue.string(c, .weight) ?? ""
        rest = FlexibleValue.string(c, .rest) ?? "90s"
        image_url = try? c.decodeIfPresent(String.self, forKey: .image_url)
        muscle_group = try? c.decodeIfPresent(String.self, forKey: .muscle_group)
        tracking_mode = try? c.decodeIfPresent(String.self, forKey: .tracking_mode)
        video_url = try? c.decodeIfPresent(String.self, forKey: .video_url)
        exercise_type = try? c.decodeIfPresent(String.self, forKey: .exercise_type)
        fatigue_level = try? c.decodeIfPresent(String.self, forKey: .fatigue_level)
        superset = try? c.decodeIfPresent(Bool.self, forKey: .superset)
        set_kinds = try? c.decodeIfPresent([String].self, forKey: .set_kinds)
        set_drops = try? c.decodeIfPresent([[SetLog.Drop]?].self, forKey: .set_drops)
        set_targets = try? c.decodeIfPresent([SetTarget].self, forKey: .set_targets)
    }

    /// «90 s», «2 min», «60-90 s» → segundos (como `parseRestSeconds` en la web).
    var restSeconds: Int {
        let numbers = rest.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard let value = numbers.last else { return 60 }
        return rest.lowercased().contains("min") ? value * 60 : value
    }
}

struct DayPlan: Codable, Hashable, Identifiable {
    var day: String
    var type: String
    var sport: String?
    var intensity: String?
    var duration: String?
    var routine_name: String?
    var muscle_focus: String?
    var exercises: [GymExercise]?
    var custom: Bool?
    /// Título del día dentro de la rutina (ej. «Push», «Pull», «Piernas»). Opcional; si no hay,
    /// se deriva de los músculos de sus ejercicios.
    var day_title: String?
    /// Identificador de la rutina padre: varios días comparten el mismo `routine_id` para formar
    /// una rutina de varios días (push/pull/pierna). Si es nil, el día es una rutina suelta.
    var routine_id: String?
    /// Emoji elegido para la sesión (si no hay, se ve su foto). `session_icon` en la web.
    var session_icon: String?
    /// Portada generada con IA (session-cover) para esta sesión, opcional.
    var cover_url: String? = nil
    var id: String { day }

    init(day: String, type: String, sport: String? = nil, intensity: String? = nil, duration: String? = nil,
         routine_name: String? = nil, muscle_focus: String? = nil, custom: Bool? = nil, exercises: [GymExercise]? = nil,
         routine_id: String? = nil, day_title: String? = nil, session_icon: String? = nil, cover_url: String? = nil) {
        self.day = day; self.type = type; self.sport = sport; self.intensity = intensity; self.duration = duration
        self.routine_name = routine_name; self.muscle_focus = muscle_focus; self.custom = custom; self.exercises = exercises
        self.routine_id = routine_id; self.day_title = day_title; self.session_icon = session_icon; self.cover_url = cover_url
    }

    var isGym: Bool { type == "gimnasio" }
    /// Igual que `formatTrainingTitle` de la web: «Full Body A · Pecho, espalda, piernas y core».
    var title: String {
        guard isGym else { return sport ?? "Actividad" }
        let routine = routine_name?.trimmingCharacters(in: .whitespaces) ?? ""
        let focus = muscle_focus?.trimmingCharacters(in: .whitespaces) ?? ""
        if routine.isEmpty { return focus.isEmpty ? "Entreno" : DayPlan.formatFocus(focus) }
        if focus.isEmpty || routine.lowercased().contains(focus.lowercased()) { return routine }
        return "\(routine) · \(DayPlan.formatFocus(focus))"
    }

    static func formatFocus(_ focus: String) -> String {
        // «Cuádriceps, femoral y glúteo» ya trae su «y»: se parte también por ella para no repetirla.
        let parts = focus.replacingOccurrences(of: " y ", with: ",")
            .split(whereSeparator: { "·,;".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        guard parts.count >= 2 else { return focus }
        let first = parts[0].prefix(1).uppercased() + parts[0].dropFirst()
        let middle = parts.dropFirst().dropLast()
        return first + (middle.isEmpty ? "" : ", " + middle.joined(separator: ", ")) + " y " + parts.last!
    }
}

/// Lo que se lee de una sesión en una línea (Hoy y Entrenar), igual que `sessionSummary.ts` en la web:
/// sus músculos, cuánto dura y cuántos ejercicios tiene.
extension DayPlan {
    /// «1 ejercicio» / «7 ejercicios», con espacio que no se parte (`countLabel` en la web).
    static func countLabel(_ count: Int, _ one: String, _ many: String) -> String { "\(count)\u{00A0}\(count == 1 ? one : many)" }

    /// Cómo se llama la sesión: «Push» (la rutina es «Push Pull Legs») o, sin nombre propio, «Full Body A» de
    /// «Full Body A · Pecho y espalda».
    var sessionName: String {
        let own = day_title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return own.isEmpty ? title.components(separatedBy: " · ")[0] : own
    }

    /// Duración orientativa: unos 45 s por serie más su descanso, redondeada a 5 min (nil sin series).
    var estimatedMinutes: Int? {
        let seconds = (exercises ?? []).reduce(0) { total, exercise in total + max(exercise.series, 0) * (45 + exercise.restSeconds) }
        guard seconds > 0 else { return nil }
        return max(5, Int((Double(seconds) / 300).rounded()) * 5)
    }

    /// Músculos de la sesión, sin repetirlos: lo que el título lleva tras el «·» o, sin foco, los de sus
    /// ejercicios (hasta tres). Igual que `sessionMuscles` en la web.
    var sessionMuscles: String {
        guard isGym else { return "" }
        var groups: [String] = []
        for group in (exercises ?? []).compactMap({ $0.muscle_group?.trimmingCharacters(in: .whitespaces) }) where !group.isEmpty {
            if !groups.contains(group) { groups.append(group) }
        }
        let shown = Array(groups.prefix(3))
        if !shown.isEmpty { return DayPlan.formatFocus(shown.joined(separator: ", ")) }
        // El foco guardado se queda viejo al cambiar ejercicios: solo cuando no se sabe el músculo de ninguno.
        return title.components(separatedBy: " · ").dropFirst().joined(separator: " · ")
    }

    /// La línea de la sesión en Entrenar: «6 ejercicios · ≈ 45 min» en el gimnasio (sin ejercicios, la
    /// invitación a añadirlos) e «Intensidad media · 45 min» en una actividad (`sessionLine` en la web).
    var summaryLine: String {
        if isGym {
            let count = exercises?.count ?? 0
            guard count > 0 else { return "Añade sus ejercicios" }
            return [DayPlan.countLabel(count, "ejercicio", "ejercicios"), estimatedMinutes.map { "≈\u{00A0}\($0)\u{00A0}min" }]
                .compactMap { $0 }.joined(separator: " · ")
        }
        let parts = [intensity.map { "Intensidad \($0.lowercased())" }, duration].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? "Actividad" : parts.joined(separator: " · ")
    }
}

/// Lee números o texto indistintamente (el JSON del plan mezcla ambos).
enum FlexibleValue {
    static func string<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> String? {
        if let s = try? c.decode(String.self, forKey: key) { return s }
        if let i = try? c.decode(Int.self, forKey: key) { return String(i) }
        if let d = try? c.decode(Double.self, forKey: key) { return NumberText.decimal(d, digits: d.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1) }
        return nil
    }
    static func int<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> Int? {
        if let i = try? c.decode(Int.self, forKey: key) { return i }
        if let d = try? c.decode(Double.self, forKey: key) { return Int(d) }
        if let s = try? c.decode(String.self, forKey: key) { return s.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first }
        return nil
    }
}

/// Serie registrada (mismo JSON que `workout_logs.sets_completed`).
struct SetLog: Codable, Hashable {
    var reps: Int
    var weight: String
    var done: Bool
    var isWarmup: Bool?
    /// Bajadas del dropset (opcional, como en la web).
    var drops: [Drop]?
    /// Esfuerzo percibido de la serie (6–10), como el RPE por serie de Hevy. Opcional.
    var rpe: Int?
    /// Serie llevada al fallo (como el marcador de Hevy). Opcional.
    var failure: Bool?

    struct Drop: Codable, Hashable { var reps: Int; var weight: String }

    init(reps: Int, weight: String, done: Bool, isWarmup: Bool?, drops: [Drop]? = nil, rpe: Int? = nil, failure: Bool? = nil) {
        self.reps = reps; self.weight = weight; self.done = done; self.isWarmup = isWarmup; self.drops = drops; self.rpe = rpe; self.failure = failure
    }

    enum CodingKeys: String, CodingKey { case reps, weight, done, isWarmup, drops, rpe, failure }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reps = FlexibleValue.int(c, .reps) ?? 0
        weight = FlexibleValue.string(c, .weight) ?? ""
        done = (try? c.decode(Bool.self, forKey: .done)) ?? false
        isWarmup = try? c.decodeIfPresent(Bool.self, forKey: .isWarmup)
        drops = try? c.decodeIfPresent([Drop].self, forKey: .drops)
        // Antes se perdían al guardar: el RPE por serie y la marca de fallo ahora viajan en el JSON.
        rpe = FlexibleValue.int(c, .rpe)
        failure = try? c.decodeIfPresent(Bool.self, forKey: .failure)
    }
}

enum DayNames {
    static let all = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]
    /// Día de hoy en español con lunes primero.
    static var today: String {
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: Date()) // 1 = domingo
        return all[(weekday + 5) % 7]
    }
}

/// Orden de la rutina (como `routineOrder.ts` de la web). La clave `day` de cada sesión solo fija
/// el ORDEN: cualquier sesión se hace cualquier día. `day_completions` guarda la sesión hecha
/// (`day_label`) y el día real (`completed_at`), así que la siguiente sale de lo hecho esta semana.
/// Nombre e icono de cada sesión: `sessionIdentity.ts` de la web. El nombre es `routine_name`
/// y el icono `session_icon`; la sugerencia sale de los músculos de sus ejercicios (sin IA ni red).
enum SessionIdentity {
    static let emojis = ["💪", "🏋️", "🦵", "🔥", "⚡", "🎯", "🧱", "🦍", "🏃", "🚴", "🏊", "🧘", "🥊", "⛰️", "🏆", "⭐"]

    private static let groups: [(String, String)] = [
        ("full body", "full"), ("cuerpo completo", "full"), ("pecho", "chest"), ("espalda", "back"), ("dorsal", "back"), ("hombro", "shoulders"),
        ("cuadriceps", "legs"), ("cuádriceps", "legs"), ("femoral", "legs"), ("isquio", "legs"), ("pierna", "legs"), ("gemelo", "legs"),
        ("gluteo", "glutes"), ("glúteo", "glutes"), ("biceps", "arms"), ("bíceps", "arms"), ("triceps", "arms"), ("tríceps", "arms"),
        ("brazo", "arms"), ("antebrazo", "arms"), ("core", "core"), ("abdom", "core"), ("lumbar", "core"),
    ]
    private static let order = ["chest", "back", "shoulders", "legs", "glutes", "arms", "core"]
    private static let label = ["chest": "Pecho", "back": "Espalda", "shoulders": "Hombros", "legs": "Piernas", "glutes": "Glúteos", "arms": "Brazos", "core": "Core"]
    private static let sports: [(String, String)] = [
        ("corr", "🏃"), ("run", "🏃"), ("bici", "🚴"), ("cicl", "🚴"), ("spin", "🚴"), ("nata", "🏊"), ("swim", "🏊"),
        ("yoga", "🧘"), ("pilates", "🧘"), ("movil", "🧘"), ("box", "🥊"), ("artes", "🥊"), ("hike", "⛰️"), ("sender", "⛰️"), ("montañ", "⛰️"),
    ]

    /// Grupos musculares en orden fijo; «full» si son cuatro o más (o lo dice el foco).
    static func muscleGroups(_ plan: DayPlan) -> [String] {
        var found = Set<String>()
        let sources = [plan.muscle_focus] + (plan.exercises ?? []).map(\.muscle_group)
        for source in sources {
            let text = (source ?? "").lowercased()
            for (key, group) in groups where text.contains(key) { found.insert(group) }
        }
        if found.contains("full") { return ["full"] }
        let list = order.filter { found.contains($0) }
        return list.count >= 4 ? ["full"] : list
    }

    /// Nombre sugerido: Empuje, Tirón, Pierna, Torso, Cuerpo completo o los dos grupos principales.
    static func suggestedName(_ plan: DayPlan) -> String {
        guard plan.isGym else { return plan.sport?.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? "Actividad" }
        let g = muscleGroups(plan)
        let within = { (allowed: [String]) in g.allSatisfy { allowed.contains($0) } }
        if g.isEmpty { return "Entreno" }
        if g[0] == "full" { return "Cuerpo completo" }
        if g.contains("chest") && within(["chest", "shoulders", "arms"]) { return g.count > 1 ? "Empuje" : "Pecho" }
        if g.contains("back") && within(["back", "arms"]) { return g.count > 1 ? "Tirón" : "Espalda" }
        if (g.contains("legs") || g.contains("glutes")) && within(["legs", "glutes", "core"]) { return "Pierna" }
        if g.contains("chest") && g.contains("back") && within(["chest", "back", "shoulders", "arms"]) { return "Torso" }
        let names = g.prefix(2).compactMap { label[$0] }
        return names.count == 2 ? "\(names[0]) y \(names[1].lowercased())" : names[0]
    }

    /// Icono sugerido, a juego con el nombre sugerido.
    static func suggestedIcon(_ plan: DayPlan) -> String {
        guard plan.isGym else {
            let sport = (plan.sport ?? "").lowercased()
            return sports.first { sport.contains($0.0) }?.1 ?? "🔥"
        }
        switch suggestedName(plan) {
        case "Cuerpo completo": return "⚡"
        case "Pierna", "Piernas", "Glúteos": return "🦵"
        case "Core": return "🎯"
        case "Tirón", "Espalda": return "🦍"
        case "Empuje", "Pecho", "Hombros": return "🏋️"
        default: return "💪"
        }
    }

    /// Solo un emoji corto; cualquier otro texto se ignora (igual que `cleanSessionIcon`).
    static func clean(_ icon: String?) -> String? {
        let value = icon?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !value.isEmpty, value.utf16.count <= 8,
              !value.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0) })
        else { return nil }
        return value
    }

    /// Plan con el nombre y el icono de una sesión cambiados; el resto, intacto.
    static func applying(_ plans: [DayPlan], day: String, name: String, icon: String?) -> [DayPlan] {
        plans.map { plan in
            guard plan.day == day else { return plan }
            var next = plan
            if plan.isGym { next.routine_name = name.trimmingCharacters(in: .whitespaces) }
            next.session_icon = clean(icon)
            return next
        }
    }
}

/// Rutinas propias («Nueva rutina», «Mis rutinas», «Duplicar», «Borrar» y «Guardar como rutina»),
/// igual que `customRoutines.ts` de la web. No hay tabla aparte: cada rutina es una sesión más de
/// `training_plan.workouts_json`, con la siguiente clave libre del orden y `custom: true`. Solo la
/// rutina creada o editada por el usuario lleva `custom: true`; las del piloto automático no se tocan.
/// Una rutina predefinida (plantilla) administrada por el admin.
struct RoutineTemplate: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    var description: String?
    var days: [DayPlan]
    /// Portada propia (la sube el admin); sin ella se usa la foto de marca.
    var cover_url: String? = nil
    /// `false` = borrador: solo la ve el admin (Admin → Rutinas).
    var is_public: Bool? = nil
    /// Quien la publicó; nil en las de la casa.
    var author_name: String? = nil
    /// Enviada por alguien y pendiente de revisar (Admin → Rutinas → «Por revisar»).
    var in_review: Bool? = nil

    /// «Por Nicolás» (`authorLine` en la web).
    var authorLine: String { "Por \(author_name?.nilIfEmpty ?? "Autopilot")" }

    /// Ejercicios de la rutina que aún no tienen animación: con alguno no se puede publicar.
    @MainActor var withoutAnimation: [String] {
        var seen = Set<String>()
        return days.flatMap { $0.exercises ?? [] }.map(\.name).filter { name in
            guard seen.insert(name).inserted, BundledFigure.slug(name) == nil else { return false }
            let media = LightMedia.shared
            return ![media.plain, media.dark, media.light].contains { ($0[name]?.loop ?? "").isEmpty == false }
        }
    }
}

/// Publicar tus rutinas en la Comunidad (`communityPublishing.ts` en la web). Migración `20261231100000_community_authors.sql`.
struct CommunityStatus: Decodable {
    /// El nombre con el que se publican.
    var author: String?
    /// Un admin publica al momento; las demás esperan la revisión.
    var direct: Bool
    /// «public», «review» o «draft» de cada rutina tuya publicada, por su clave.
    var routines: [String: String]

    /// nil mientras las funciones no existan en la base (no se ofrece publicar).
    static func load() async -> CommunityStatus? {
        try? await Backend.client.rpc("my_community_routines").execute().value
    }

    /// Publica o pone al día la rutina. Devuelve su estado, o el motivo por el que no se pudo.
    static func publish(key: String, name: String, days: [DayPlan]) async -> (state: String?, failure: String?) {
        struct Params: Encodable { let _source: String; let _name: String; let _days: [DayPlan]; let _cover: String? }
        do {
            let state: String = try await Backend.client.rpc("publish_routine", params: Params(
                _source: key, _name: name, _days: days, _cover: days.compactMap(\.cover_url).first)).execute().value
            return (state, nil)
        } catch {
            let text = "\(error)"
            if text.contains("duplicate_routine") { return (nil, "Ya hay una igual en la comunidad.") }
            if text.contains("name_required") { return (nil, nameNeeded) }
            if text.contains("too_many") { return (nil, "Ya tienes 10 rutinas publicadas. Quita alguna para publicar otra.") }
            if text.contains("rules_broken") { return (nil, "No cumple las reglas de la Comunidad: revisa las series de cada sesión.") }
            if text.contains("invalid_routine") { return (nil, "Cada sesión necesita al menos un ejercicio para publicarla.") }
            return (nil, "No se pudo publicar. Comprueba la conexión e inténtalo de nuevo.")
        }
    }

    static func unpublish(key: String) async -> Bool {
        (try? await Backend.client.rpc("unpublish_routine", params: ["_source": key]).execute()) != nil
    }

    static let nameNeeded = "Pon tu nombre en Ajustes para publicarla: es el autor que se verá."
}

/// Los límites de Admin → Reglas que se pueden medir en una rutina (`RoutineLimits` y `routineRules.ts` en la web).
struct RoutineLimits {
    var sets = 12...20, series = 2...5, reps = 4...25, rest = 45...180
    /// Los sirve la base: solo entonces se esconde en Comunidad lo que no las cumple.
    var live = false

    init() {}

    init(row: [String: AnyJSON], live: Bool) {
        func int(_ key: String, _ base: Int) -> Int {
            switch row[key] { case .integer(let i) where i > 0: i; case .double(let d) where d > 0: Int(d); default: base }
        }
        func text(_ key: String, _ base: String) -> String { if case .string(let s) = row[key] { return s }; return base }
        func range(_ values: [Int], _ base: ClosedRange<Int>) -> ClosedRange<Int> { values.isEmpty ? base : values.min()!...values.max()! }
        let low = int("min_sets_per_session", 12)
        sets = low...max(low, int("max_sets_per_session", 20))
        let least = min(int("series_p1_min", 3), int("series_p2_min", 3), int("series_p3_min", 2))
        series = least...max(least, int("series_p1_max", 5), int("series_p2_max", 4), int("series_p3_max", 3))
        reps = range([text("reps_fuerza", "4-8"), text("reps_hipertrofia", "8-15"), text("reps_resistencia", "15-25")].flatMap(Self.digits), reps)
        rest = range([text("rest_fuerza", "180s"), text("rest_hipertrofia", "90s"), text("rest_resistencia", "45s")].compactMap(Self.seconds), rest)
        self.live = live
    }

    static func digits(_ text: String) -> [Int] { text.split { !("0"..."9").contains($0) }.compactMap { Int($0) } }
    /// Segundos de «90s» o «2 min»; nil si no se entiende.
    static func seconds(_ text: String) -> Int? {
        let n = digits(text)
        return n.count == 1 ? n[0] * (text.lowercased().contains("min") ? 60 : 1) : nil
    }

    static func load() async -> RoutineLimits {
        if let row: [String: AnyJSON] = try? await Backend.client.rpc("get_routine_rules").execute().value { return RoutineLimits(row: row, live: true) }
        // Sin la función todavía: el admin puede leer la tabla; los demás, los valores de partida del motor.
        let rows: [[String: AnyJSON]]? = try? await Backend.client.from("training_rules").select().limit(1).execute().value
        return RoutineLimits(row: rows?.first ?? [:], live: false)
    }

    var line: String {
        "De \(sets.lowerBound) a \(sets.upperBound) series por sesión, de \(series.lowerBound) a \(series.upperBound) por ejercicio, de \(reps.lowerBound) a \(reps.upperBound) repeticiones y de \(rest.lowerBound) a \(rest.upperBound) s de descanso."
    }

    func problems(_ label: String, _ exercises: [GymExercise]) -> [String] {
        var out: [String] = []
        let total = exercises.reduce(0) { $0 + $1.series }
        func who(_ list: [GymExercise]) -> String { list.map(\.name).joined(separator: ", ") }
        if !sets.contains(total) { out.append("«\(label)» suma \(total) series: entre \(sets.lowerBound) y \(sets.upperBound) por sesión.") }
        let badSeries = exercises.filter { !series.contains($0.series) }
        if !badSeries.isEmpty { out.append("En «\(label)», entre \(series.lowerBound) y \(series.upperBound) series por ejercicio: \(who(badSeries)).") }
        // Lo que va por tiempo («30s») o «al fallo» no se mide en repeticiones.
        let badReps = exercises.filter { e in
            let text = "\(e.reps)"
            return !text.contains(where: \.isLetter) && Self.digits(text).contains { !reps.contains($0) }
        }
        if !badReps.isEmpty { out.append("En «\(label)», entre \(reps.lowerBound) y \(reps.upperBound) repeticiones: \(who(badReps)).") }
        let badRest = exercises.filter { e in Self.seconds("\(e.rest)").map { !rest.contains($0) } ?? false }
        if !badRest.isEmpty { out.append("En «\(label)», entre \(rest.lowerBound) y \(rest.upperBound) s de descanso: \(who(badRest)).") }
        return out
    }
}

/// Lo que tiene que cumplir una rutina para estar en la Comunidad, sea de Autopilot o de cualquiera: los límites de
/// Admin → Reglas, nombres que digan algo y ejercicios que encajen con ellos (`publishRules.ts` en la web; mismos textos y mismas reglas, cambiar las dos a la vez).
enum PublishRules {
    private static let acronyms = ["ppl", "ul", "fb", "hiit", "hit", "wod", "emom", "amrap", "gvt", "rpe"]
    private static let empty = ["hola", "test", "prueba", "pruebas", "rutina", "mi rutina", "nueva rutina", "sin nombre", "sesion", "entreno", "ejercicio", "dia", "nombre", "xd", "jaja", "nada", "ojo"]
    private static let arms = ["bicep", "tricep", "antebrazo"], back = ["espalda", "dorsal", "trapecio", "lumbar"], core = ["core", "abdom", "oblicuo"]
    private static let legs = ["cuadricep", "isquio", "femoral", "gluteo", "gemelo", "aductor", "abductor", "pierna", "soleo"]
    /// Lo que promete cada palabra, los músculos que lo cumplen y los que suelen acompañarlos.
    private static let focus: [(label: String, keys: [String], muscles: [String], near: [String])] = [
        ("empuje", ["push", "empuje"], ["pecho", "hombro", "tricep"], []),
        ("tirón", ["pull", "tiron", "traccion"], back + ["bicep", "antebrazo", "hombro"], []),
        ("pierna", ["leg", "pierna", "lower", "inferior"], legs, []),
        ("torso", ["torso", "upper", "superior"], ["pecho", "hombro"] + back + arms, []),
        ("pecho", ["pecho", "chest", "pectoral"], ["pecho"], ["hombro", "tricep"]),
        ("espalda", ["espalda", "back"], back, ["bicep", "antebrazo", "hombro"]),
        ("hombro", ["hombro", "shoulder", "deltoide"], ["hombro"], ["trapecio", "pecho", "tricep"]),
        ("brazo", ["brazo", "arms"], arms, []),
        ("bíceps", ["bicep"], ["bicep"], arms),
        ("tríceps", ["tricep"], ["tricep"], arms),
        ("glúteo", ["gluteo", "glute"], ["gluteo"], legs),
        ("core", ["core", "abdom", "abs"], core, []),
    ]
    /// Motivos de siempre, para no escribirlos cada vez.
    static let reasons = ["El nombre no dice qué se entrena.", "Los ejercicios no encajan con el nombre.",
                          "Le faltan ejercicios para ser una sesión completa.", "Ya hay una muy parecida en la Comunidad."]

    private static func plain(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES")).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// No dice nada: «asdf», «ccc», «hola», «.».
    static func isEmptyName(_ raw: String) -> Bool {
        var text = plain(raw)
        if text.hasSuffix("(copia)") { text = String(text.dropLast(7)).trimmingCharacters(in: .whitespaces) }
        if acronyms.contains(text) { return false }
        let letters = text.filter { $0.isLetter }
        let same = Array(text.filter { !$0.isNumber && $0 != "." })
        let triple = same.count > 2 && (2..<same.count).contains { !same[$0].isWhitespace && same[$0] == same[$0 - 1] && same[$0] == same[$0 - 2] }
        return letters.count < 3 || empty.contains(text) || triple || !letters.contains { "aeiouy".contains($0) }
            || ["asd", "qwe", "zxc", "jkl", "dfg"].contains { letters.hasPrefix($0) }
    }

    private static func mismatch(_ raw: String, _ exercises: [GymExercise]) -> String? {
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines), words = plain(title)
        let groups = exercises.map { plain($0.muscle_group ?? "") }.filter { !$0.isEmpty }
        let promised = focus.filter { $0.keys.contains { words.contains($0) } }
        guard !promised.isEmpty, !groups.isEmpty else { return nil }
        func fits(_ group: String, _ muscles: [String]) -> Bool { muscles.contains { group.contains($0) } }
        for item in promised where !groups.contains(where: { fits($0, item.muscles) }) { return "«\(title)» no tiene ningún ejercicio de \(item.label)." }
        // El abdomen acompaña a cualquier sesión: no cuenta en contra.
        let rest = groups.filter { !fits($0, core) }
        let inside = rest.filter { group in promised.contains { fits(group, $0.muscles + $0.near) } }.count
        return !rest.isEmpty && inside * 2 < rest.count ? "«\(title)» no encaja: la mayoría de sus ejercicios trabajan otra cosa." : nil
    }

    /// Lo que falta para poder publicarla, dicho para arreglarlo; vacío si está lista.
    static func problems(name: String, days: [DayPlan], limits: RoutineLimits) -> [String] {
        var out: [String] = []
        let lower = name.lowercased()
        if isEmptyName(name) { out.append("Ponle un nombre que diga qué es, como «Torso y pierna» o «Push de fuerza».") }
        else if lower.contains("(copia)") { out.append("Quita «(copia)» del nombre.") }
        else if ["http:", "https:", "www.", "@"].contains(where: lower.contains) { out.append("El nombre no puede llevar enlaces.") }
        for (index, day) in days.enumerated() {
            let title = (day.day_title ?? "").trimmingCharacters(in: .whitespacesAndNewlines), exercises = day.exercises ?? []
            let label = title.isEmpty ? "Sesión \(index + 1)" : title
            if days.count > 1, isEmptyName(title) { out.append("Pon a la sesión \(index + 1) un nombre que diga qué se trabaja.") }
            if exercises.count < 3 { out.append("«\(label)» necesita al menos 3 ejercicios.") }
            var seen: Set<String> = []
            if let twice = exercises.first(where: { !seen.insert(plain($0.name)).inserted }) { out.append("«\(label)» repite \(twice.name).") }
            out += limits.problems(label, exercises)
            if !title.isEmpty, let wrong = mismatch(title, exercises) { out.append(wrong) }
        }
        if !isEmptyName(name), let wrong = mismatch(name, days.flatMap { $0.exercises ?? [] }), !out.contains(wrong) { out.append(wrong) }
        return out
    }
}

/// Una rutina que te pasa un amigo (`routineShares.ts` en la web). Migración `20261231120000_share_routines.sql`.
struct SharedRoutine: Decodable, Identifiable {
    let id: UUID; let from_name: String; let name: String; let days: [DayPlan]; let cover_url: String?

    /// nil mientras la función no exista en la base (no se ofrece compartir).
    static func load() async -> [SharedRoutine]? { try? await Backend.client.rpc("my_shared_routines").execute().value }

    /// Se la pasa a un amigo, sin los kilos (los quita la base).
    static func send(to friend: UUID, name: String, days: [DayPlan], key: String?) async -> Bool {
        struct Params: Encodable { let _friend: UUID; let _name: String; let _days: [DayPlan]; let _cover: String?; let _source: String? }
        // Sin clave, `_source` no viaja: la base que aún no la conoce también vale para enviarla.
        for source in [key, nil] where key != nil || source == nil {
            let params = Params(_friend: friend, _name: name, _days: days, _cover: days.compactMap(\.cover_url).first, _source: source)
            if (try? await Backend.client.rpc("share_routine", params: params).execute()) != nil { return true }
        }
        return false
    }

    /// A un grupo tuyo: sale en su chat, con su autor, y cada uno la guarda si quiere (`shareRoutineWithGroup` en la web).
    static func send(toGroup group: UUID, name: String, days: [DayPlan], key: String?) async -> Bool {
        struct Params: Encodable { let _group: UUID; let _name: String; let _days: [DayPlan]; let _cover: String?; let _source: String? }
        let params = Params(_group: group, _name: name, _days: days, _cover: days.compactMap(\.cover_url).first, _source: key)
        let sent: Int? = try? await Backend.client.rpc("share_routine_with_group", params: params).execute().value
        return (sent ?? 0) > 0
    }

    /// «Guardar»: desde ahora es de los dos; `key`, la clave con la que queda en tus rutinas.
    static func accept(_ id: UUID, key: String) async {
        if (try? await Backend.client.rpc("accept_shared_routine", params: ["_id": id.uuidString, "_key": key]).execute()) == nil { await dismiss(id) }
    }
    /// Al borrar tu rutina deja de ser de los dos.
    static func leave(_ key: String) async { _ = try? await Backend.client.rpc("leave_shared_routine", params: ["_key": key]).execute() }
    /// «Ahora no»: desaparece.
    static func dismiss(_ id: UUID) async { _ = try? await Backend.client.rpc("dismiss_shared_routine", params: ["_id": id.uuidString]).execute() }
}

/// Una rutina por enlace, para cualquiera que tenga la app (`createRoutineLink` en la web). Migración `20261231220000_routine_links.sql`.
enum RoutineLink {
    static let answers = ["mine": "Esta rutina es tuya.", "have": "Ya la tienes en Mis rutinas.", "missing": "Este enlace ya no vale."]
    private static let pendingKey = "pending-routine-link"

    /// El texto que se manda; nil si la base aún no lo tiene o no hay red.
    static func text(name: String, days: [DayPlan]) async -> String? {
        struct Params: Encodable { let _name: String; let _days: [DayPlan]; let _cover: String? }
        let params = Params(_name: name, _days: days, _cover: days.compactMap(\.cover_url).first)
        guard let code: String = try? await Backend.client.rpc("create_routine_link", params: params).execute().value else { return nil }
        return "Te paso mi rutina «\(name)» de Autopilot: https://autopilotplan.com/rutina/\(code)"
    }

    /// `autopilot://rutina/CÓDIGO`, desde la página del enlace: espera aquí hasta entrar con tu cuenta.
    static func open(_ url: URL) {
        let code = url.lastPathComponent.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        if (6...32).contains(code.count) { UserDefaults.standard.set(code, forKey: pendingKey) }
    }
    static var isPending: Bool { UserDefaults.standard.string(forKey: pendingKey) != nil }

    /// La recoge: «added» la deja arriba en Entreno. Sin red, se reintenta la próxima vez.
    static func claim() async -> String? {
        guard let code = UserDefaults.standard.string(forKey: pendingKey),
              let answer: String = try? await Backend.client.rpc("claim_routine_link", params: ["_code": code]).execute().value else { return nil }
        UserDefaults.standard.removeObject(forKey: pendingKey)
        return answer
    }
}

/// Con quién tienes una rutina: `accepted`, es de los dos; si no, se la has pasado y aún no ha contestado (`RoutineFriend` en la web).
struct RoutineFriend: Decodable {
    let routine_key: String; let friend_id: UUID; let friend_name: String; let accepted: Bool
    /// Te la pasó a ti.
    var received: Bool?

    static func load() async -> [RoutineFriend] { (try? await Backend.client.rpc("my_routine_friends").execute().value) ?? [] }

    /// Te la pasaron: «Compartida por Ana». La pasaste tú: «Con Diego», «Con Diego y Marta». Vacío si es solo tuya (`withFriends` en la web).
    static func line(_ friends: [RoutineFriend], key: String?) -> String {
        let both = friends.filter { $0.accepted && $0.routine_key == key }, got = both.filter { $0.received == true }
        let names = (got.isEmpty ? both : got).map(\.friend_name)
        guard let last = names.last else { return "" }
        return (got.isEmpty ? "Con " : "Compartida por ") + (names.count == 1 ? last : "\(names.dropLast().joined(separator: ", ")) y \(last)")
    }
}

extension Notification.Name {
    static let routineApplied = Notification.Name("routineApplied")
    /// Una rutina guardada desde otra pantalla (el chat de un grupo): Mis rutinas se vuelve a leer.
    static let libraryChanged = Notification.Name("libraryChanged")
}

/// Un día de una rutina (rutina padre): día de la semana + ejercicios de ese día.
struct RoutineDay: Equatable {
    var day: String
    var title: String
    var exercises: [GymExercise]
    /// Portada de la rutina (foto propia o generada con IA): la llevan todas sus sesiones.
    var cover: String? = nil
}

enum CustomRoutines {
    // MARK: - Almacenamiento local de rutinas propias (biblioteca separada del plan)
    // Las rutinas propias ya no ocupan slots del plan hasta que se aplican: se guardan en
    // UserDefaults por usuario, así no hay límite de 7.

    // Antes la clave no se interpolaba («user_routines_\(userId)» literal) y todas las cuentas del
    // dispositivo compartían biblioteca. Ahora es por usuario; la antigua se traslada una vez.
    /// En minúsculas siempre: `UUID.uuidString` da mayúsculas y la sesión, minúsculas; eran dos bibliotecas distintas y no se sincronizaban.
    private static func storageKey(_ userId: String) -> String { "user_routines_\(userId.lowercased())" }
    private static let legacyStorageKey = "user_routines_\\(userId)"

    /// Clave de la rutina aplicada (la que marca «En tu plan»), por usuario.
    static func appliedKey(_ userId: String) -> String { "applied_routine_\(userId.lowercased())" }
    private static let legacyAppliedKey = "applied_routine_\\(uid)"

    static func applied(userId: String) -> String? {
        let d = UserDefaults.standard
        if let v = d.string(forKey: appliedKey(userId)) { return v }
        if let legacy = d.string(forKey: legacyAppliedKey) {
            d.set(legacy, forKey: appliedKey(userId)); d.removeObject(forKey: legacyAppliedKey)
            return legacy
        }
        return nil
    }

    static func setApplied(_ key: String, userId: String) {
        UserDefaults.standard.set(key, forKey: appliedKey(userId))
        NotificationCenter.default.post(name: .routineApplied, object: key)
    }

    static func loadRoutines(userId: String) -> [DayPlan] {
        let d = UserDefaults.standard
        if d.data(forKey: storageKey(userId)) == nil, let legacy = d.data(forKey: legacyStorageKey) {
            d.set(legacy, forKey: storageKey(userId)); d.removeObject(forKey: legacyStorageKey)
        }
        guard let data = d.data(forKey: storageKey(userId)),
              let days = try? JSONDecoder().decode([DayPlan].self, from: data) else { return [] }
        return days
    }

    /// Una rutina propia tal y como se enseña y se entrena sin estar en tu semana: cada sesión con su clave
    /// («Mi PPL · Push»), para que nunca se mezcle con la sesión del plan de ese día (`ownSessions` en la web).
    static func ownSessions(_ sessions: [DayPlan]) -> [DayPlan] {
        var used: Set<String> = []
        return sessions.sorted { (DayNames.all.firstIndex(of: $0.day) ?? 7) < (DayNames.all.firstIndex(of: $1.day) ?? 7) }.enumerated().map { index, session in
            var copy = session
            let title = clean(session.day_title).isEmpty ? "Sesión \(index + 1)" : clean(session.day_title)
            var key = "\(name(session)) · \(title)"
            if used.contains(key) { key += " \(index + 1)" }
            used.insert(key)
            copy.day = key
            return copy
        }
    }

    /// Las sesiones de una rutina propia, por su clave (`routineKey`).
    static func sessions(userId: String, key: String) -> [DayPlan] { loadRoutines(userId: userId).filter { routineKey($0) == key } }

    /// Una copia para cambiarla en el editor: con su propia clave y «(copia)» en el nombre. Se guarda cuando ya es distinta.
    static func copy(of sessions: [DayPlan]) -> [DayPlan] {
        let rid = UUID().uuidString
        return sessions.map { source in
            var copy = source
            copy.routine_id = rid
            copy.routine_name = copyName(source.routine_name)
            return copy
        }
    }

    /// La huella de una rutina: sus sesiones con sus ejercicios, series y repeticiones. Dos con la misma son la
    /// misma, aunque cambien el nombre, los días o los kilos (`routinePrint` en la web, `routine_print` en la base).
    static func print(_ sessions: [[GymExercise]]) -> String {
        sessions.filter { !$0.isEmpty }
            .map { $0.map { "\(clean($0.name).lowercased()):\($0.series):\(clean($0.reps))" }.joined(separator: ",") }
            .sorted().joined(separator: "|")
    }

    /// La que ya tienes igual, o nil. `except`: la que se está editando.
    static func twin(in routines: [DayPlan], of sessions: [[GymExercise]], except: String? = nil) -> (key: String, name: String)? {
        let mark = print(sessions)
        guard !mark.isEmpty else { return nil }
        for (key, group) in Dictionary(grouping: routines, by: routineKey) where key != except {
            if print(group.map { $0.exercises ?? [] }) == mark, let first = group.first { return (key, name(first)) }
        }
        return nil
    }
    static func twinMessage(_ name: String) -> String { "Ya tienes una igual: «\(name)»." }

    /// Borra la rutina entera, con todas sus sesiones.
    @discardableResult
    static func delete(userId: String, key: String) -> Bool {
        let routines = loadRoutines(userId: userId)
        let remaining = routines.filter { routineKey($0) != key }
        guard remaining.count < routines.count else { return false }
        saveRoutines(userId: userId, remaining)
        return true
    }

    /// Las sesiones de una rutina: cada una en su día, sin repetir dentro de la misma. Dos rutinas sí pueden
    /// usar el mismo día: solo la aplicada ocupa tu semana.
    private static func sessionPlans(_ days: [RoutineDay], name: String, rid: String) -> [DayPlan] {
        var plans: [DayPlan] = []
        for rd in days {
            var day = rd.day
            if !DayNames.all.contains(day) || plans.contains(where: { $0.day == day }) {
                guard let free = nextFreeKey(plans) else { continue }
                day = free
            }
            plans.append(DayPlan(day: day, type: "gimnasio", routine_name: name, muscle_focus: "", custom: true, exercises: rd.exercises, routine_id: rid, day_title: rd.title.isEmpty ? nil : rd.title, cover_url: rd.cover))
        }
        return plans
    }

    @discardableResult
    static func addRoutine(userId: String, name: String, days: [RoutineDay], routine_id: String?) -> Bool {
        let cleaned = clean(name).isEmpty ? defaultName : clean(name)
        saveRoutines(userId: userId, loadRoutines(userId: userId) + sessionPlans(days, name: cleaned, rid: routine_id ?? UUID().uuidString))
        return true
    }

    /// El plan con la rutina `key` puesta al día; lo demás (otras sesiones, actividades) no se toca.
    static func replacing(_ plans: [DayPlan], key: String, with sessions: [DayPlan]) -> Change {
        var next = plans.filter { $0.routine_id != key }
        for session in sessions {
            var copy = session
            if next.contains(where: { $0.day == copy.day }) {
                guard let free = nextFreeKey(next) else { return .limit }
                copy.day = free
            }
            next.append(copy)
        }
        guard let first = sessions.first else { return .missing }
        return .ok(sorted(next), day: first.day)
    }

    /// Guarda los cambios de una rutina en su sitio de la lista.
    @discardableResult
    static func updateRoutine(userId: String, key: String, name: String, days: [RoutineDay]) -> Bool {
        var routines = loadRoutines(userId: userId)
        let index = routines.firstIndex { routineKey($0) == key }
        let old = index.map { routines[$0] }
        let cleaned = clean(name).isEmpty ? old?.routine_name ?? defaultName : clean(name)
        routines.removeAll { routineKey($0) == key }
        routines.insert(contentsOf: sessionPlans(days, name: cleaned, rid: old == nil ? key : old?.routine_id ?? UUID().uuidString), at: min(index ?? routines.count, routines.count))
        saveRoutines(userId: userId, routines)
        return true
    }

    static func saveRoutines(userId: String, _ routines: [DayPlan], sync: Bool = true) {
        if let data = try? JSONEncoder().encode(routines) {
            UserDefaults.standard.set(data, forKey: storageKey(userId))
        }
        if sync { Task { await pushLibrary(userId: userId) } }
    }

    // MARK: - Sincronización con el servidor (`training_plan.routines_json`, igual que la web)

    /// Sube la biblioteca. Si la base aún no tiene la columna, falla en silencio y queda en el dispositivo.
    static func pushLibrary(userId: String) async {
        guard let uuid = UUID(uuidString: userId) else { return }
        struct Row: Encodable { let routines_json: [DayPlan] }
        _ = try? await Backend.client.from("training_plan")
            .update(Row(routines_json: loadRoutines(userId: userId)))
            .eq("user_id", value: uuid).execute()
    }

    /// Trae la biblioteca y la rutina aplicada. La primera vez sube lo que solo estaba en el iPhone.
    static func pullLibrary(userId: UUID) async {
        struct Row: Decodable { let routines_json: [DayPlan]?; let active_routine_id: String? }
        guard let row: Row = try? await Backend.client.from("training_plan")
            .select("routines_json, active_routine_id")
            .eq("user_id", value: userId).limit(1).single().execute().value else { return }
        let uid = userId.uuidString
        let server = row.routines_json ?? []
        let local = loadRoutines(userId: uid)
        if server.isEmpty, !local.isEmpty {
            await pushLibrary(userId: uid)
        } else if !server.isEmpty {
            saveRoutines(userId: uid, server, sync: false)
        }
        if let active = row.active_routine_id, !active.isEmpty, applied(userId: uid) != active {
            UserDefaults.standard.set(active, forKey: appliedKey(uid))
            NotificationCenter.default.post(name: .routineApplied, object: active)
        }
    }

    /// Rutinas del usuario: las sesiones de gimnasio marcadas `custom`, leídas de la biblioteca local.
    static func mine(userId: String) -> [DayPlan] { loadRoutines(userId: userId) }
    /// Lo que se dice cuando no cabe otra sesión (nunca se falla en silencio).
    static let limitMessage = "Tienes 7 sesiones: borra o edita una para añadir otra"
    static let defaultName = "Mi rutina"
    /// Nombre del entreno vacío (`routine_name`), el mismo en la web.
    static let freeWorkoutName = "Entrenamiento libre"

    enum Change { case ok([DayPlan], day: String), limit, missing }

    private static func clean(_ text: String?) -> String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    private static func sorted(_ plans: [DayPlan]) -> [DayPlan] {
        plans.sorted { (DayNames.all.firstIndex(of: $0.day) ?? 7) < (DayNames.all.firstIndex(of: $1.day) ?? 7) }
    }

    /// Rutinas del usuario: las sesiones de gimnasio marcadas `custom`, en el orden de la rutina.
    static func mine(_ plans: [DayPlan]) -> [DayPlan] { RoutineOrder.sessions(plans).filter { $0.isGym && $0.custom == true } }

    /// Clave de agrupación de una rutina: su `routine_id` si lo tiene, o su nombre (compatibilidad).
    static func routineKey(_ plan: DayPlan) -> String { plan.routine_id ?? clean(plan.routine_name) }
    /// Primera clave del orden que no usa ninguna entrada del plan; nil si están las siete.
    static func nextFreeKey(_ plans: [DayPlan]) -> String? { DayNames.all.first { key in !plans.contains { $0.day == key } } }
    static func canAdd(_ plans: [DayPlan]) -> Bool { nextFreeKey(plans) != nil }
    /// «Pierna pesada (copia)».
    static func copyName(_ name: String?) -> String { "\(clean(name).isEmpty ? defaultName : clean(name)) (copia)" }
    static func name(_ plan: DayPlan) -> String { clean(plan.routine_name).isEmpty ? defaultName : clean(plan.routine_name) }

    /// «Pecho, espalda y hombros» (y «… y 2 más»): los músculos de sus ejercicios, sin repetir.
    static func muscles(_ plan: DayPlan) -> String {
        var seen: [String] = []
        var names: [String] = []
        for exercise in plan.exercises ?? [] {
            let muscle = clean(exercise.muscle_group)
            guard !muscle.isEmpty, !seen.contains(muscle.lowercased()) else { continue }
            seen.append(muscle.lowercased())
            names.append(names.isEmpty ? muscle : muscle.lowercased())
        }
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2...3: return "\(names.dropLast().joined(separator: ", ")) y \(names.last!)"
        default: return "\(names.prefix(3).joined(separator: ", ")) y \(names.count - 3) más"
        }
    }

    /// «4 ejercicios · Pecho, espalda y hombros».
    static func meta(_ plan: DayPlan) -> String {
        let count = plan.exercises?.count ?? 0
        return ["\(count) \(count == 1 ? "ejercicio" : "ejercicios")", muscles(plan)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Nueva rutina en la siguiente clave libre, marcada como tuya (un solo día).
    static func add(_ plans: [DayPlan], name: String, exercises: [GymExercise]) -> Change {
        add(plans, name: name, days: [RoutineDay(day: nextFreeKey(plans) ?? "", title: "", exercises: exercises)], routine_id: nil)
    }

    /// Nueva rutina con uno o varios días, marcada como tuya. Todos los días comparten el mismo
    /// `routine_id` (rutina padre) y el mismo nombre, para que «Mis rutinas» los agrupe en una sola
    /// tarjeta. Si `days` es nil o vacío, se usa la siguiente clave libre (un solo día).
    static func add(_ plans: [DayPlan], name: String, days: [RoutineDay], routine_id: String? = nil) -> Change {
        let rid = routine_id ?? UUID().uuidString
        let cleaned = clean(name).isEmpty ? defaultName : clean(name)
        var newPlans = plans
        var firstDay: String?
        for rd in days {
            var day = rd.day
            guard DayNames.all.contains(day) else { continue }
            if plans.contains(where: { $0.day == day }) || newPlans.contains(where: { $0.day == day }) {
                if let free = nextFreeKey(newPlans) { day = free } else { continue }
            }
            let routine = DayPlan(day: day, type: "gimnasio", routine_name: cleaned, muscle_focus: "",
                                  custom: true, exercises: rd.exercises, routine_id: rid, day_title: rd.title)
            newPlans.append(routine)
            if firstDay == nil { firstDay = day }
        }
        guard firstDay != nil else { return .limit }
        return .ok(sorted(newPlans), day: firstDay!)
    }

    /// Cambia nombre y ejercicios de una sesión: solo esa pasa a ser tuya.
    static func update(_ plans: [DayPlan], day: String, name: String, exercises: [GymExercise]) -> Change {
        guard plans.contains(where: { $0.day == day }) else { return .missing }
        return .ok(plans.map { plan in
            guard plan.day == day else { return plan }
            var next = plan
            next.type = "gimnasio"
            next.routine_name = clean(name).isEmpty ? self.name(plan) : clean(name)
            next.exercises = exercises
            next.custom = true
            return next
        }, day: day)
    }

    /// Copia «<nombre> (copia)» en la siguiente clave libre; la original no cambia.
    static func duplicate(_ plans: [DayPlan], day: String) -> Change {
        guard let source = plans.first(where: { $0.day == day }) else { return .missing }
        guard let free = nextFreeKey(plans) else { return .limit }
        var copy = source
        copy.day = free
        copy.routine_name = copyName(source.routine_name)
        copy.custom = true
        return .ok(sorted(plans + [copy]), day: free)
    }

    /// Quita la rutina del plan. El historial y los récords siguen en sus tablas.
    static func delete(_ plans: [DayPlan], day: String) -> Change {
        guard plans.contains(where: { $0.day == day }) else { return .missing }
        return .ok(plans.filter { $0.day != day }, day: day)
    }

    /// Editor de rutina: solo los días nuevos o cambiados pasan a `custom: true` (`markEditedDays`).
    static func markEdited(original: [DayPlan], next: [DayPlan]) -> [DayPlan] {
        next.map { plan in
            var bare = plan; bare.custom = nil
            guard var before = original.first(where: { $0.day == plan.day }) else { var p = plan; p.custom = true; return p }
            before.custom = nil
            if before != bare { var p = plan; p.custom = true; return p }
            return plan
        }
    }

    /// «Completar con el autopiloto» en «Mis rutinas» (`canCompleteWithAutopilot` en la web): solo con
    /// rutinas tuyas, un plan que es todo tuyo (sin sesiones del piloto automático) y menos sesiones
    /// que tus días de entreno (`frequency`, la misma cuenta que generate-plan: `trainingFrequency`).
    /// Sin saber tus días (nil), no se ofrece.
    static func canCompleteWithAutopilot(_ plans: [DayPlan], frequency: Int?) -> Bool {
        guard let frequency, !mine(plans).isEmpty else { return false }
        let sessions = RoutineOrder.sessions(plans)
        guard sessions.allSatisfy({ $0.custom == true }) else { return false }
        return sessions.count < min(max(frequency, 0), DayNames.all.count)
    }

    // Textos de «Completar con el autopiloto»: los mismos que `AUTOPILOT_FILL` de la web.
    static let fillAction = "Completar con el autopiloto"
    static let fillDetail = "El piloto automático prepara las sesiones que faltan y respeta las tuyas."
    static let fillRunning = "Preparando tus sesiones…"
    static let fillErrorTitle = "No se han podido preparar tus sesiones"
    static let fillErrorDetail = "Revisa tu conexión y vuelve a intentarlo. Tus rutinas siguen guardadas."
    static let fillRetry = "Reintentar"

    /// «Tus rutinas cubren 2 de tus 4 días de entreno» / «Tu rutina cubre 1 de tus 3 días de entreno».
    static func fillSummary(own: Int, frequency: Int) -> String {
        own == 1
            ? "Tu rutina cubre 1 de tus \(frequency) días de entreno"
            : "Tus rutinas cubren \(own) de tus \(frequency) días de entreno"
    }

    /// Días de entreno con los que generate-plan prepara el plan, con su misma regla (`planTrainingDays`
    /// en la web): los días de «Mi horario» (`gym_slots`) o, si no hay, los del cuestionario
    /// (`training_days`, 0 = domingo); sin ninguno válido, cuántas franjas hay o su número de días
    /// (`days`), y si tampoco, 4. Entre 0 y 7.
    static func trainingFrequency(availability: AnyJSON?, gymSlots: AnyJSON?) -> Int {
        func weekday(_ value: AnyJSON?) -> Int? {
            let n: Double?
            switch value {
            case .integer(let i)?: n = Double(i)
            case .double(let d)?: n = d
            case .string(let text)?: n = text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : Double(text.trimmingCharacters(in: .whitespaces))
            default: n = nil
            }
            guard let n, n.rounded() == n, (0...6).contains(n) else { return nil }
            return Int(n)
        }
        /// `parseInt(String(days || "4"))` del servidor: el entero del principio («3», «3 días», 3,5 → 3);
        /// nil si no hay número (o es 0, que allí cuenta como vacío).
        func leadingInt(_ value: AnyJSON?) -> Int? {
            switch value {
            case .integer(let i)?: return i == 0 ? nil : i
            case .double(let d)?: return d == 0 || !d.isFinite ? nil : Int(min(max(d, -1_000), 1_000))
            case .string(let text)?:
                let trimmed = text.trimmingCharacters(in: .whitespaces)
                let sign = trimmed.hasPrefix("-") ? "-" : ""
                let digits = trimmed.dropFirst(sign.count).prefix { $0.isASCII && $0.isNumber }
                return digits.isEmpty ? nil : Int(sign + digits)
            default: return nil
            }
        }
        var slots: [AnyJSON] = []
        if case .array(let list)? = gymSlots { slots = list }
        var record: [String: AnyJSON] = [:]
        if case .object(let object)? = availability { record = object }
        var picked: [AnyJSON?] = []
        if !slots.isEmpty {
            picked = slots.map { slot -> AnyJSON? in if case .object(let object) = slot { return object["day"] }; return nil }
        } else if case .array(let list)? = record["training_days"] {
            picked = list.map { Optional($0) }
        }
        let chosen = Set(picked.compactMap(weekday))
        let days = !chosen.isEmpty ? chosen.count : !slots.isEmpty ? slots.count : leadingInt(record["days"]) ?? 4
        return min(max(days, 0), DayNames.all.count)
    }

    /// Cabecera de Entrenar: el modo del plan en una sola frase corta (`planModeLine` en la web).
    static func modeLine(_ plans: [DayPlan]) -> String {
        let sessions = RoutineOrder.sessions(plans)
        let mine = sessions.filter { $0.custom == true }.count
        if mine == 0 { return "Tu plan lo prepara el piloto automático." }
        if mine == sessions.count { return "Tu plan lo has creado tú." }
        let own = self.mine(plans).count
        return "Tu plan lo prepara el piloto automático, con \(own) \(own == 1 ? "rutina tuya" : "rutinas tuyas")."
    }

    /// «Guardar como rutina» tras un entreno vacío: cada ejercicio con series hechas pasa con esas
    /// series, sus repeticiones (un número o el rango hecho, «8-12») y el peso más alto.
    static func fromWorkout(_ exercises: [GymExercise], logs: [String: [SetLog]]) -> [GymExercise] {
        exercises.compactMap { exercise in
            let done = (logs[exercise.name] ?? []).filter { $0.done && $0.isWarmup != true }
            guard !done.isEmpty else { return nil }
            var next = exercise
            next.series = done.count
            let reps = done.map(\.reps).filter { $0 > 0 }
            let seconds = exercise.reps.trimmingCharacters(in: .whitespaces).lowercased().hasSuffix("s")
            if !seconds, let low = reps.min(), let high = reps.max() {
                next.reps = low == high ? "\(low)" : "\(low)-\(high)"
            }
            let weights = done.compactMap { Double($0.weight.replacingOccurrences(of: ",", with: ".")) }.filter { $0 > 0 }
            if let top = weights.max() {
                next.weight = top.rounded() == top ? String(Int(top)) : String(top)
            }
            return next
        }
    }
}

/// Escudo de rutinas propias (`planShield.ts` de la web). generate-plan nunca pierde ni reescribe una
/// rutina tuya: el piloto automático solo adapta sus propias sesiones, en los días libres, y responde
/// cuántas respetó (`kept_custom`). Mismos textos que la web. La hoja que lo explica solo existe en la
/// web porque Mi horario, aplicar un scan al plan y repetir el cuestionario solo están allí.
enum PlanShield {
    /// «Hemos respetado tus 2 rutinas» / «Hemos respetado tu rutina».
    static func keptTitle(_ count: Int) -> String {
        count == 1 ? "Hemos respetado tu rutina" : "Hemos respetado tus \(count) rutinas"
    }
    static let description = "El piloto automático solo adapta sus propias sesiones."
}

enum RoutineOrder {
    /// Sesiones del plan (gimnasio o actividad) en el orden de la rutina, sin días vacíos.
    static func sessions(_ days: [DayPlan]) -> [DayPlan] {
        DayNames.all.compactMap { key in days.first { $0.day == key && ($0.type == "gimnasio" || $0.type == "actividad") } }
    }

    /// Día siguiente en el calendario semanal; domingo vuelve a lunes.
    static func nextDay(after day: String) -> String? {
        guard let index = DayNames.all.firstIndex(of: day) else { return nil }
        return DayNames.all[(index + 1) % DayNames.all.count]
    }

    /// Día sin sesión en la distribución semanal. Solo se usa como aviso al abrir un entreno vacío;
    /// una semana sin sesiones no se interpreta como siete descansos programados.
    static func isScheduledRestDay(_ days: [DayPlan], day: String) -> Bool {
        let hasTraining = days.contains {
            $0.type == "actividad" || ($0.type == "gimnasio" && !($0.exercises ?? []).isEmpty)
        }
        guard hasTraining else { return false }
        return !days.contains {
            $0.day == day && ($0.type == "actividad" || ($0.type == "gimnasio" && !($0.exercises ?? []).isEmpty))
        }
    }

    /// La siguiente: la primera de la rutina que aún no se ha hecho esta semana (nil si están todas).
    static func nextPending(_ sessions: [DayPlan], done: Set<String>) -> DayPlan? {
        sessions.first { !done.contains($0.day) }
    }

    /// Lunes de esta semana (yyyy-MM-dd): desde ahí cuenta lo hecho «esta semana».
    static var weekStart: String {
        LocalDate.daysAgo(DayNames.all.firstIndex(of: DayNames.today) ?? 0)
    }

    /// Sesiones hechas esta semana a partir de las filas de `day_completions`.
    static func doneThisWeek(_ completions: [(day: String, date: String)]) -> Set<String> {
        let start = weekStart
        return Set(completions.filter { $0.date >= start }.map(\.day))
    }
}

/// Fechas de la base (con o sin decimales): los formateadores se crean una vez, porque crearlos en cada fila daba tirones.
enum ISODate {
    private static let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let plain = ISO8601DateFormatter()
    static func parse(_ iso: String) -> Date? { fractional.date(from: iso) ?? plain.date(from: iso) }
    static func string(_ date: Date = Date()) -> String { fractional.string(from: date) }
}

enum LocalDate {
    /// Formateador compartido: `LocalDate.string()` se llama desde cuerpos de vista (Inicio,
    /// Entrenar…) y crear un `DateFormatter` en cada llamada era una fuente de tirones.
    private static let ymd: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func string(_ date: Date = Date()) -> String {
        ymd.string(from: date)
    }
    static func daysAgo(_ n: Int) -> String {
        string(Calendar.current.date(byAdding: .day, value: -n, to: Date()) ?? Date())
    }
}

/// Filas de `day_completions` tal y como las usa la app: (día, fecha).
private typealias CompletionRows = [(day: String, date: String)]

/// Caché en memoria compartida de `TrainingRepo`.
/// Inicio y Entrenar piden el plan y las completions cada vez que aparecen: sin caché eran varias
/// idas y vueltas por visita (con el modelo en esqueleto). Con caché la primera pintada es
/// inmediata y la red solo refresca. Las escrituras invalidan lo que cambian.
private final class TrainingCache: @unchecked Sendable {
    static let shared = TrainingCache()

    struct PlanEntry { let days: [DayPlan]; let at: Date }
    struct CompletionsEntry { let since: String; let rows: CompletionRows; let at: Date }
    struct PreviousKey: Hashable { let userId: UUID; let names: [String] }

    private let lock = NSLock()
    private var plans: [UUID: PlanEntry] = [:]
    private var completions: [UUID: CompletionsEntry] = [:]
    private var completionsInflight: [UUID: (since: String, task: Task<CompletionRows?, Never>)] = [:]
    private var previousSetsCache: [PreviousKey: (value: [String: [SetLog]], at: Date)] = [:]
    private var previousRpeCache: [PreviousKey: (value: Int?, at: Date)] = [:]
    /// Sube con cada cambio local (sesión hecha, rutina guardada): las cachés de pantalla se rehacen.
    private var revisions: [UUID: Int] = [:]

    func bump(userId: UUID) {
        lock.lock(); defer { lock.unlock() }
        revisions[userId, default: 0] += 1
    }

    func revision(userId: UUID) -> Int {
        lock.lock(); defer { lock.unlock() }
        return revisions[userId] ?? 0
    }

    /// Topes para que la caché no crezca sin límite al cambiar de cuenta.
    private let maxUsers = 10
    private let maxPrevious = 24

    // MARK: Plan

    func plan(userId: UUID, maxAge: TimeInterval) -> [DayPlan]? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = plans[userId] else { return nil }
        // Un plan vacío casi siempre es «aún no generado»: caduca antes para no ocultar durante
        // dos minutos un plan recién creado (por ejemplo desde la web).
        let ttl = entry.days.isEmpty ? min(maxAge, 10) : maxAge
        guard Date().timeIntervalSince(entry.at) < ttl else { return nil }
        return entry.days
    }

    func storePlan(_ days: [DayPlan], userId: UUID) {
        lock.lock(); defer { lock.unlock() }
        plans[userId] = PlanEntry(days: days, at: Date())
        if plans.count > maxUsers { plans.removeAll() }
    }

    // MARK: Completions

    func completions(userId: UUID, since: String, maxAge: TimeInterval) -> CompletionRows? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = completions[userId], entry.since <= since,
              Date().timeIntervalSince(entry.at) < maxAge else { return nil }
        return entry.rows.filter { $0.date >= since }
    }

    /// Devuelve la consulta en vuelo que ya cubre `since` o arranca una nueva. Así Inicio, Entrenar,
    /// Progreso y el prefetch del plan comparten la misma petición en vez de duplicarla.
    func inflightOrStart(userId: UUID, since: String,
                         start: () -> Task<CompletionRows?, Never>) -> (since: String, task: Task<CompletionRows?, Never>, owner: Bool) {
        lock.lock(); defer { lock.unlock() }
        if let item = completionsInflight[userId], item.since <= since { return (item.since, item.task, false) }
        let task = start()
        completionsInflight[userId] = (since, task)
        return (since, task, true)
    }

    func clearInflight(userId: UUID, since: String) {
        lock.lock(); defer { lock.unlock() }
        if let item = completionsInflight[userId], item.since == since { completionsInflight[userId] = nil }
    }

    func storeCompletions(_ rows: CompletionRows, userId: UUID, since: String) {
        lock.lock(); defer { lock.unlock() }
        // Si ya hay una entrada más amplia y fresca (p. ej. Progreso pidió 27 días), se conserva.
        if let existing = completions[userId], existing.since <= since,
           Date().timeIntervalSince(existing.at) < cacheCompletionsTTL { return }
        completions[userId] = CompletionsEntry(since: since, rows: rows, at: Date())
        if completions.count > maxUsers { completions.removeAll() }
    }

    // MARK: «Previa» y RPE

    func previousSets(key: PreviousKey) -> [String: [SetLog]]? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = previousSetsCache[key], Date().timeIntervalSince(entry.at) < cachePreviousTTL else { return nil }
        return entry.value
    }

    func storePreviousSets(_ value: [String: [SetLog]], key: PreviousKey) {
        lock.lock(); defer { lock.unlock() }
        previousSetsCache[key] = (value, Date())
        if previousSetsCache.count > maxPrevious { previousSetsCache.removeAll() }
    }

    /// `nil` = no hay entrada en caché; `.some(nil)` = sí hay y el valor es «sin RPE».
    func previousRpe(key: PreviousKey) -> Int?? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = previousRpeCache[key], Date().timeIntervalSince(entry.at) < cachePreviousTTL else { return nil }
        return .some(entry.value)
    }

    func storePreviousRpe(_ value: Int?, key: PreviousKey) {
        lock.lock(); defer { lock.unlock() }
        previousRpeCache[key] = (value, Date())
        if previousRpeCache.count > maxPrevious { previousRpeCache.removeAll() }
    }

    // MARK: Invalidación

    func invalidateCompletions(userId: UUID) {
        lock.lock(); defer { lock.unlock() }
        completions[userId] = nil
        completionsInflight[userId] = nil
    }

    func invalidatePrevious(userId: UUID) {
        lock.lock(); defer { lock.unlock() }
        for key in previousSetsCache.keys.filter({ $0.userId == userId }) { previousSetsCache.removeValue(forKey: key) }
        for key in previousRpeCache.keys.filter({ $0.userId == userId }) { previousRpeCache.removeValue(forKey: key) }
    }

    func invalidate(userId: UUID) {
        lock.lock(); defer { lock.unlock() }
        plans[userId] = nil
        completions[userId] = nil
        completionsInflight[userId] = nil
        for key in previousSetsCache.keys.filter({ $0.userId == userId }) { previousSetsCache.removeValue(forKey: key) }
        for key in previousRpeCache.keys.filter({ $0.userId == userId }) { previousRpeCache.removeValue(forKey: key) }
    }

    func invalidateAll() {
        lock.lock(); defer { lock.unlock() }
        plans.removeAll()
        completions.removeAll()
        completionsInflight.removeAll()
        previousSetsCache.removeAll()
        previousRpeCache.removeAll()
    }
}

/// Lecturas y escrituras de entrenamiento contra las mismas tablas que la web.
enum TrainingRepo {
    /// Rutinas predefinidas (plantillas comunes a todos los usuarios), leídas de `routine_templates`.
    static func routineTemplates() async -> [RoutineTemplate] {
        // Con autor y portada; si una columna aún no existe en la base, se lee sin ella (nunca se pierde la lista).
        async let rules = RoutineLimits.load()
        var rows: [RoutineTemplate]?
        for columns in ["id, name, description, days, cover_url, author_name", "id, name, description, days, cover_url", "id, name, description, days"] where rows == nil {
            rows = try? await Backend.client.from("routine_templates")
                .select(columns).eq("is_public", value: true).order("name").execute().value
        }
        // Manda la tabla (Admin → Rutinas); los programas de la app solo cubren que no exista, esté vacía o falle la red.
        let stored = rows ?? []
        // Sin excepciones: lo que no cumple las reglas de Admin no sale, sea de quien sea.
        let limits = await rules
        return (stored.isEmpty ? Self.builtinTemplates : stored).filter { !limits.live || PublishRules.problems(name: $0.name, days: $0.days, limits: limits).isEmpty }
    }

    /// Todas, también los borradores (solo admin, por RLS); `nil` si la tabla no responde.
    static func allTemplates() async -> [RoutineTemplate]? {
        func read() async -> [RoutineTemplate]? {
            let base = "id, name, description, days, cover_url, is_public"
            if let rows: [RoutineTemplate] = try? await Backend.client.from("routine_templates")
                .select(base + ", author_name, in_review").order("name").execute().value { return rows }
            return try? await Backend.client.from("routine_templates").select(base).order("name").execute().value
        }
        let rows = await read()
        guard rows?.isEmpty == true else { return rows }
        // Vacía: se guardan las de Autopilot para poder editarlas.
        for template in builtinTemplates { _ = await saveTemplate(template) }
        return await read()
    }

    /// Acepta o rechaza una rutina enviada; a quien la envió le llega un aviso con la nota (un «no» siempre la lleva).
    static func reviewTemplate(_ id: UUID, accept: Bool, note: String) async -> Bool {
        struct Params: Encodable { let _id: UUID; let _accept: Bool; let _note: String? }
        return (try? await Backend.client.rpc("review_routine", params: Params(_id: id, _accept: accept, _note: note.nilIfEmpty)).execute()) != nil
    }

    static func deleteTemplate(_ id: UUID) async -> Bool {
        (try? await Backend.client.from("routine_templates").delete().eq("id", value: id).execute()) != nil
    }

    /// Guarda nombre, descripción y portada de una rutina de la comunidad (solo admin, por RLS).
    /// Si es una de las integradas (aún no está en la tabla), la crea con sus días.
    static func saveTemplate(_ t: RoutineTemplate) async -> Bool {
        struct Payload: Encodable { let id: UUID; let name: String; let description: String?; let days: [DayPlan]; let cover_url: String?; let is_public: Bool; let in_review: Bool? }
        let payload = Payload(id: t.id, name: t.name, description: t.description, days: t.days, cover_url: t.cover_url, is_public: t.is_public ?? true, in_review: t.in_review)
        do {
            try await Backend.client.from("routine_templates").upsert(payload, onConflict: "id").execute()
            return true
        } catch { return false }
    }

    /// Sube la portada a `site-assets/routine-covers/` y devuelve su URL pública (versionada).
    static func uploadTemplateCover(id: UUID, jpeg: Data) async -> String? {
        let path = "routine-covers/\(id.uuidString.lowercased())-\(Int(Date().timeIntervalSince1970)).jpg"
        do {
            try await Backend.client.storage.from("site-assets").upload(path, data: jpeg, options: FileOptions(contentType: "image/jpeg", upsert: true))
            return try Backend.client.storage.from("site-assets").getPublicURL(path: path).absoluteString
        } catch { return nil }
    }

    /// Plantillas integradas (fallback si la tabla está vacía o no disponible).
    // MARK: Programas de la comunidad (12-2026): los clásicos de gimnasio, con ejercicios que tienen figura propia.

    private static func ex(_ name: String, _ group: String, _ series: Int, _ reps: String, _ rest: String) -> GymExercise {
        let id = name.folding(options: .diacriticInsensitive, locale: Locale(identifier: "es")).lowercased()
            .split { !$0.isLetter && !$0.isNumber }.joined(separator: "-")
        return GymExercise(exercise_id: id, name: name, series: series, reps: reps, weight: "0", rest: rest, muscle_group: group)
    }
    private static func day(_ day: String, _ routine: String, _ title: String, _ focus: String, _ exercises: [GymExercise]) -> DayPlan {
        var plan = DayPlan(day: day, type: "gimnasio", routine_name: routine, muscle_focus: focus, custom: true, exercises: exercises)
        plan.day_title = title
        return plan
    }

    private static let push: [GymExercise] = [
        ex("Press banca", "Pecho", 4, "6-8", "120s"),
        ex("Press inclinado con mancuernas", "Pecho", 3, "8-10", "90s"),
        ex("Elevación lateral con mancuernas", "Hombros", 3, "10-12", "60s"),
        ex("Elevación lateral unilateral en polea", "Hombros", 3, "12-15", "60s"),
        ex("Aperturas en polea", "Pecho", 2, "12-15", "60s"),
        ex("Extensión de tríceps en polea", "Tríceps", 3, "10-12", "60s"),
        ex("Extensión de tríceps por encima de la cabeza", "Tríceps", 2, "10-12", "60s"),
    ]
    private static let pull: [GymExercise] = [
        ex("Jalón al pecho", "Espalda", 4, "8-10", "120s"),
        ex("Remo en máquina", "Espalda", 3, "8-10", "90s"),
        ex("Remo unilateral en polea", "Espalda", 3, "10-12", "90s"),
        ex("Pullover en polea", "Espalda", 3, "12-15", "60s"),
        ex("Pájaros en máquina", "Hombros", 2, "12-15", "60s"),
        ex("Curl de bíceps en polea", "Bíceps", 3, "10-12", "60s"),
        ex("Curl martillo", "Bíceps", 2, "10-12", "60s"),
    ]
    private static let legs: [GymExercise] = [
        ex("Prensa", "Piernas", 4, "6-8", "180s"),
        ex("Hip thrust", "Glúteos", 3, "8-10", "120s"),
        ex("Peso muerto rumano con mancuernas", "Piernas", 3, "8-10", "120s"),
        ex("Extensión de cuádriceps", "Piernas", 3, "12-15", "60s"),
        ex("Curl femoral sentado", "Piernas", 3, "10-12", "60s"),
        ex("Gemelos en máquina", "Piernas", 4, "12-15", "60s"),
    ]
    private static let upperA: [GymExercise] = [
        ex("Press banca", "Pecho", 4, "6-8", "120s"),
        ex("Jalón al pecho", "Espalda", 3, "8-10", "120s"),
        ex("Press inclinado con mancuernas", "Pecho", 3, "8-10", "90s"),
        ex("Remo unilateral en polea", "Espalda", 3, "10-12", "90s"),
        ex("Elevación lateral unilateral en polea", "Hombros", 3, "12-15", "60s"),
        ex("Curl de bíceps en polea", "Bíceps", 2, "10-12", "60s"),
        ex("Extensión de tríceps en polea", "Tríceps", 2, "10-12", "60s"),
    ]
    private static let lowerA: [GymExercise] = [
        ex("Prensa", "Piernas", 4, "6-8", "180s"),
        ex("Peso muerto rumano con mancuernas", "Piernas", 3, "8-10", "120s"),
        ex("Extensión de cuádriceps", "Piernas", 3, "12-15", "60s"),
        ex("Curl femoral sentado", "Piernas", 3, "10-12", "60s"),
        ex("Gemelos en máquina", "Piernas", 4, "12-15", "60s"),
    ]
    private static let upperB: [GymExercise] = [
        ex("Press de pecho en máquina", "Pecho", 4, "8-10", "90s"),
        ex("Remo en máquina", "Espalda", 4, "8-10", "90s"),
        ex("Press inclinado en máquina", "Pecho", 3, "10-12", "90s"),
        ex("Pullover en polea", "Espalda", 3, "12-15", "60s"),
        ex("Pájaros en polea", "Hombros", 2, "12-15", "60s"),
        ex("Curl martillo", "Bíceps", 2, "10-12", "60s"),
        ex("Extensión de tríceps por encima de la cabeza", "Tríceps", 2, "10-12", "60s"),
    ]
    private static let lowerB: [GymExercise] = [
        ex("Hip thrust", "Glúteos", 4, "8-10", "120s"),
        ex("Prensa", "Piernas", 3, "12", "120s"),
        ex("Extensión de cuádriceps", "Piernas", 3, "12-15", "60s"),
        ex("Curl femoral tumbado", "Piernas", 3, "10-12", "60s"),
        ex("Abductores en máquina", "Glúteos", 3, "15", "60s"),
        ex("Gemelos en máquina", "Piernas", 4, "15", "60s"),
    ]

    static let builtinTemplates: [RoutineTemplate] = [
        RoutineTemplate(id: UUID(uuidString: "a0000001-0000-4000-8000-000000000001")!, name: "Full Body 3 días",
                        description: "Para empezar o con poco tiempo: todo el cuerpo, 3 días por semana.", days: [
            day("Lunes", "Full Body 3 días", "Full Body A", "Cuerpo completo", [
                ex("Prensa", "Piernas", 4, "6-8", "180s"), ex("Press banca", "Pecho", 4, "6-8", "120s"),
                ex("Jalón al pecho", "Espalda", 3, "8-12", "90s"), ex("Elevación lateral con mancuernas", "Hombros", 3, "10-12", "60s"),
                ex("Curl femoral sentado", "Piernas", 3, "10-12", "60s"), ex("Crunch en polea", "Core", 3, "12-15", "60s")]),
            day("Miércoles", "Full Body 3 días", "Full Body B", "Cuerpo completo", [
                ex("Peso muerto rumano con mancuernas", "Piernas", 4, "8-10", "120s"), ex("Press inclinado con mancuernas", "Pecho", 4, "8-10", "90s"),
                ex("Remo en máquina", "Espalda", 3, "8-12", "90s"), ex("Prensa", "Piernas", 3, "10-12", "120s"),
                ex("Elevación lateral unilateral en polea", "Hombros", 3, "12-15", "60s"), ex("Curl de bíceps en polea", "Bíceps", 3, "10-12", "60s")]),
            day("Viernes", "Full Body 3 días", "Full Body C", "Cuerpo completo", [
                ex("Hip thrust", "Glúteos", 4, "8-10", "120s"), ex("Press de pecho en máquina", "Pecho", 3, "8-12", "90s"),
                ex("Remo unilateral en polea", "Espalda", 3, "10-12", "90s"), ex("Extensión de cuádriceps", "Piernas", 3, "12-15", "60s"),
                ex("Extensión de tríceps en polea", "Tríceps", 3, "10-12", "60s"), ex("Elevaciones de piernas", "Core", 3, "12", "60s")]),
        ]),
        RoutineTemplate(id: UUID(uuidString: "a0000001-0000-4000-8000-000000000002")!, name: "Push Pull Legs",
                        description: "El clásico de 3 días: empuje, tirón y pierna.", days: [
            day("Lunes", "Push Pull Legs", "Push", "Pecho, hombros y tríceps", push),
            day("Miércoles", "Push Pull Legs", "Pull", "Espalda y bíceps", pull),
            day("Viernes", "Push Pull Legs", "Legs", "Piernas", legs),
        ]),
        RoutineTemplate(id: UUID(uuidString: "a0000001-0000-4000-8000-000000000003")!, name: "PPL ×2 (6 días)",
                        description: "Push Pull Legs dos veces por semana: máximo volumen para ganar músculo.", days: [
            day("Lunes", "PPL ×2 (6 días)", "Push", "Pecho, hombros y tríceps", push),
            day("Martes", "PPL ×2 (6 días)", "Pull", "Espalda y bíceps", pull),
            day("Miércoles", "PPL ×2 (6 días)", "Legs", "Piernas", legs),
            day("Jueves", "PPL ×2 (6 días)", "Push", "Pecho, hombros y tríceps", push),
            day("Viernes", "PPL ×2 (6 días)", "Pull", "Espalda y bíceps", pull),
            day("Sábado", "PPL ×2 (6 días)", "Legs", "Piernas", legs),
        ]),
        RoutineTemplate(id: UUID(uuidString: "a0000001-0000-4000-8000-000000000004")!, name: "Upper / Lower (4 días)",
                        description: "Torso y pierna alternos: cada músculo dos veces por semana.", days: [
            day("Lunes", "Upper / Lower (4 días)", "Upper A", "Tren superior", upperA),
            day("Martes", "Upper / Lower (4 días)", "Lower A", "Tren inferior", lowerA),
            day("Jueves", "Upper / Lower (4 días)", "Upper B", "Tren superior", upperB),
            day("Viernes", "Upper / Lower (4 días)", "Lower B", "Tren inferior", lowerB),
        ]),
        RoutineTemplate(id: UUID(uuidString: "a0000001-0000-4000-8000-000000000005")!, name: "PPL + Upper/Lower (5 días)",
                        description: "Lo mejor de los dos: torso y pierna, y después Push Pull Legs.", days: [
            day("Lunes", "PPL + Upper/Lower (5 días)", "Upper", "Tren superior", upperA),
            day("Martes", "PPL + Upper/Lower (5 días)", "Lower", "Tren inferior", lowerA),
            day("Jueves", "PPL + Upper/Lower (5 días)", "Push", "Pecho, hombros y tríceps", push),
            day("Viernes", "PPL + Upper/Lower (5 días)", "Pull", "Espalda y bíceps", pull),
            day("Sábado", "PPL + Upper/Lower (5 días)", "Legs", "Piernas", legs),
        ]),
        RoutineTemplate(id: UUID(uuidString: "a0000001-0000-4000-8000-000000000006")!, name: "Arnold Split (6 días)",
                        description: "La rutina de Arnold: pecho y espalda, hombros y brazos, pierna. Dos vueltas por semana.", days: [
            day("Lunes", "Arnold Split (6 días)", "Pecho y espalda", "Pecho y espalda", [
                ex("Press banca", "Pecho", 4, "6-8", "120s"), ex("Jalón al pecho", "Espalda", 4, "8-10", "120s"),
                ex("Press inclinado con mancuernas", "Pecho", 3, "8-10", "90s"), ex("Remo en máquina", "Espalda", 3, "8-10", "90s"),
                ex("Aperturas en polea", "Pecho", 3, "12-15", "60s"), ex("Pullover en polea", "Espalda", 3, "12-15", "60s")]),
            day("Martes", "Arnold Split (6 días)", "Hombros y brazos", "Hombros, bíceps y tríceps", [
                ex("Elevación lateral con mancuernas", "Hombros", 4, "10-12", "60s"), ex("Elevación lateral unilateral en polea", "Hombros", 4, "12-15", "60s"),
                ex("Pájaros en máquina", "Hombros", 2, "12-15", "60s"), ex("Curl de bíceps en polea", "Bíceps", 3, "10-12", "60s"),
                ex("Extensión de tríceps en polea", "Tríceps", 3, "10-12", "60s"), ex("Curl martillo", "Bíceps", 2, "10-12", "60s"),
                ex("Extensión de tríceps por encima de la cabeza", "Tríceps", 2, "10-12", "60s")]),
            day("Miércoles", "Arnold Split (6 días)", "Pierna", "Piernas", legs),
            day("Jueves", "Arnold Split (6 días)", "Pecho y espalda", "Pecho y espalda", [
                ex("Press inclinado en máquina", "Pecho", 4, "8-10", "90s"), ex("Remo unilateral en polea", "Espalda", 4, "8-10", "90s"),
                ex("Press de pecho en máquina", "Pecho", 3, "10-12", "90s"), ex("Jalón al pecho", "Espalda", 3, "10-12", "90s"),
                ex("Pec deck", "Pecho", 3, "12-15", "60s"), ex("Pullover en polea", "Espalda", 3, "12-15", "60s")]),
            day("Viernes", "Arnold Split (6 días)", "Hombros y brazos", "Hombros, bíceps y tríceps", [
                ex("Elevación lateral con mancuernas", "Hombros", 4, "10-12", "60s"), ex("Elevación lateral unilateral en polea", "Hombros", 4, "12-15", "60s"),
                ex("Pájaros en polea", "Hombros", 3, "12-15", "60s"), ex("Curl martillo", "Bíceps", 3, "10-12", "60s"),
                ex("Extensión de tríceps en polea", "Tríceps", 3, "10-12", "60s"), ex("Curl de bíceps en polea", "Bíceps", 3, "12-15", "60s")]),
            day("Sábado", "Arnold Split (6 días)", "Pierna", "Piernas", lowerB),
        ]),
        RoutineTemplate(id: UUID(uuidString: "a0000001-0000-4000-8000-000000000007")!, name: "Glúteos y piernas (3 días)",
                        description: "Dos días de glúteo y pierna y uno de torso para un físico equilibrado.", days: [
            day("Lunes", "Glúteos y piernas (3 días)", "Glúteo A", "Glúteos y piernas", [
                ex("Hip thrust", "Glúteos", 4, "8-10", "120s"), ex("Patada de glúteo en máquina", "Glúteos", 3, "12-15", "60s"),
                ex("Abductores en máquina", "Glúteos", 3, "15-20", "60s"), ex("Peso muerto rumano con mancuernas", "Piernas", 3, "10", "120s"),
                ex("Prensa", "Piernas", 3, "12", "120s")]),
            day("Miércoles", "Glúteos y piernas (3 días)", "Torso", "Tren superior", [
                ex("Jalón al pecho", "Espalda", 3, "10-12", "90s"), ex("Press de pecho en máquina", "Pecho", 3, "10-12", "90s"),
                ex("Remo unilateral en polea", "Espalda", 3, "10-12", "90s"), ex("Elevación lateral unilateral en polea", "Hombros", 3, "12-15", "60s"),
                ex("Crunch en polea", "Core", 3, "12-15", "60s")]),
            day("Viernes", "Glúteos y piernas (3 días)", "Glúteo B", "Glúteos y piernas", [
                ex("Prensa", "Piernas", 4, "8", "150s"), ex("Hip thrust", "Glúteos", 3, "12", "90s"),
                ex("Curl femoral sentado", "Piernas", 3, "12", "60s"), ex("Aductores en máquina", "Piernas", 3, "15", "60s"),
                ex("Gemelos en máquina", "Piernas", 3, "15", "60s")]),
        ]),
    ]
    /// «Actualizar» (menú) tira la caché entera para que la siguiente carga vaya a la red.
    private static let refreshObserver: NSObjectProtocol = NotificationCenter.default.addObserver(
        forName: .refreshSection, object: nil, queue: nil) { _ in
        TrainingCache.shared.invalidateAll()
    }

    static func plan(userId: UUID, force: Bool = false) async throws -> [DayPlan] {
        _ = refreshObserver
        if !force, let cached = TrainingCache.shared.plan(userId: userId, maxAge: cachePlanTTL) {
            prefetchCompletions(userId: userId)
            return cached
        }
        // La copia en disco ya pinta al abrir (`instantPlan`); aquí manda la red para que un cambio
        // hecho en la web o por el piloto automático llegue enseguida. Sin red, la copia en disco.
        let fetched: [DayPlan]
        do {
            fetched = try await fetchPlan(userId: userId)
        } catch {
            if !force, let disk = Snapshots.load([DayPlan].self, planKey(userId)) {
                TrainingCache.shared.storePlan(disk, userId: userId)
                return disk
            }
            throw error
        }
        let days = await withImages(fetched)
        TrainingCache.shared.storePlan(days, userId: userId)
        Snapshots.save(days, planKey(userId))
        // PlanModel pide el plan y *después* las completions, en serie: se adelanta la segunda
        // consulta aquí para que esa espera ya la encuentre hecha (o comparta la petición en vuelo).
        prefetchCompletions(userId: userId)
        return days
    }

    /// Guarda el nombre y el icono de una sesión tocando solo esos campos del JSON guardado
    /// (no se pierde nada que la app no conozca) y actualiza la caché de memoria y disco.
    static func saveSessionIdentity(userId: UUID, plans: [DayPlan], day: String, name: String, icon: String?) async throws -> [DayPlan] {
        struct Row: Decodable { let workouts_json: AnyJSON }
        let rows: [Row] = try await Backend.client.from("training_plan").select("workouts_json")
            .eq("user_id", value: userId).limit(1).execute().value
        guard case .array(var list)? = rows.first?.workouts_json else { throw URLError(.cannotParseResponse) }
        let icon = SessionIdentity.clean(icon)
        for index in list.indices {
            guard case .object(var object) = list[index], case .string(let key)? = object["day"], key == day else { continue }
            if case .string("gimnasio")? = object["type"] { object["routine_name"] = .string(name.trimmingCharacters(in: .whitespaces)) }
            if let icon { object["session_icon"] = .string(icon) } else { object.removeValue(forKey: "session_icon") }
            list[index] = .object(object)
        }
        struct Update: Encodable { let workouts_json: AnyJSON; let updated_at: String }
        try await Backend.client.from("training_plan")
            .update(Update(workouts_json: .array(list), updated_at: ISO8601DateFormatter().string(from: Date())))
            .eq("user_id", value: userId).execute()
        let next = SessionIdentity.applying(plans, day: day, name: name, icon: icon)
        storePlanLocally(userId: userId, next)
        return next
    }

    private static func planKey(_ userId: UUID) -> String { "plan|\(userId.uuidString.lowercased())" }

    /// «Preparar mi rutina gratis» y «Completar con el autopiloto» (web `Dashboard.tsx`, con
    /// `generatePlanGuarded`): generate-plan sin `force`. El servidor nunca pierde ni reescribe una
    /// rutina tuya: el piloto automático solo adapta sus propias sesiones.
    /// Devuelve cuántas rutinas tuyas respetó (`kept_custom`), o nil si no se pudo preparar.
    /// Al terminar, la rutina nueva queda en caché y en disco.
    static func generateStarterPlan(userId: UUID) async -> Int? {
        // `protected`: respuesta de un servidor anterior, que dejaba el plan tal cual.
        struct Result: Decodable { let success: Bool?; let protected: Bool?; let kept_custom: Int? }
        guard let r: Result = try? await Backend.client.functions.invoke(
            "generate-plan", options: FunctionInvokeOptions(body: ["user_id": userId.uuidString.lowercased()])),
              r.success == true || r.protected == true else { return nil }
        _ = try? await plan(userId: userId, force: true)
        return max(r.kept_custom ?? 0, 0)
    }

    /// Tus días de entreno, contados como generate-plan (`CustomRoutines.trainingFrequency`): el
    /// cuestionario y «Mi horario», que manda. nil sin cuestionario o sin poder leerlos (entonces no se
    /// ofrece «Completar con el autopiloto»). Como `planTrainingDays` en `Dashboard.tsx`.
    static func trainingFrequency(userId: UUID) async -> Int? {
        struct Onboarding: Decodable { let availability: AnyJSON? }
        struct Schedule: Decodable { let gym_slots: AnyJSON? }
        async let onboarding: [Onboarding]? = try? await Backend.client.from("onboarding").select("availability")
            .eq("user_id", value: userId).limit(1).execute().value
        async let schedule: [Schedule]? = try? await Backend.client.from("user_schedule").select("gym_slots")
            .eq("user_id", value: userId).limit(1).execute().value
        guard let rows = await onboarding, let row = rows.first, let slots = await schedule else { return nil }
        return CustomRoutines.trainingFrequency(availability: row.availability, gymSlots: slots.first?.gym_slots)
    }

    enum RoutineCommit { case ok([DayPlan], day: String), limit, missing, failed }

    /// Rutinas propias (`commitRoutineChange` en la web): el cambio se aplica sobre el plan GUARDADO
    /// y se guarda; sin fila todavía (sin plan), se crea solo con la rutina (el dueño puede insertarla).
    static func commitRoutine(userId: UUID, _ change: ([DayPlan]) -> CustomRoutines.Change) async -> RoutineCommit {
        let current: [DayPlan]
        do { current = try await fetchPlan(userId: userId) } catch { return .failed }
        switch change(current) {
        case .limit: return .limit
        case .missing: return .missing
        case .ok(let plans, let day):
            struct Row: Encodable { let user_id: UUID; let workouts_json: [DayPlan]; let updated_at: String }
            do {
                try await Backend.client.from("training_plan")
                    .upsert(Row(user_id: userId, workouts_json: plans, updated_at: ISO8601DateFormatter().string(from: Date())), onConflict: "user_id")
                    .execute()
            } catch { return .failed }
            // Inicio y Entrenar leen la caché: se pone al día para que no vuelva el plan viejo.
            let withPhotos = await withImages(plans)
            storePlanLocally(userId: userId, withPhotos)
            return .ok(withPhotos, day: day)
        }
    }

    /// Rellena la foto de los ejercicios que no la traen en el plan (p. ej. rutinas creadas a
    /// mano o generadas antes de tener imagen) con la de la biblioteca, buscando por nombre.
    static func withImages(_ days: [DayPlan]) async -> [DayPlan] {
        let missing = Set(days.flatMap { $0.exercises ?? [] }.filter { ($0.image_url ?? "").isEmpty }.map(\.name))
        guard !missing.isEmpty else { return days }
        struct R: Decodable { let name: String; let image_url: String? }
        let rows: [R] = (try? await Backend.client.from("exercises").select("name, image_url")
            .in("name", values: Array(missing)).execute().value) ?? []
        var byName: [String: String] = [:]
        for r in rows { if let u = r.image_url, !u.isEmpty { byName[r.name] = u } }
        guard !byName.isEmpty else { return days }
        return days.map { d in
            var d = d
            d.exercises = d.exercises?.map { e in
                var e = e
                if (e.image_url ?? "").isEmpty { e.image_url = byName[e.name] }
                return e
            }
            return d
        }
    }

    /// Plan cacheado aunque esté algo viejo: permite pintar al instante antes de refrescar.
    static func cachedPlan(userId: UUID) -> [DayPlan]? {
        TrainingCache.shared.plan(userId: userId, maxAge: .infinity)
    }

    /// Plan para el primer fotograma, sin red: el de memoria o, si no, la copia en disco.
    static func instantPlan(userId: UUID) -> [DayPlan]? {
        if let cached = TrainingCache.shared.plan(userId: userId, maxAge: .infinity) { return cached }
        guard let disk = Snapshots.load([DayPlan].self, planKey(userId)) else { return nil }
        TrainingCache.shared.storePlan(disk, userId: userId)
        return disk
    }

    /// Completions para el primer fotograma, sin red: las de memoria o la copia en disco de Entrenar.
    static func instantCompletions(userId: UUID, since: String) -> [(day: String, date: String)]? {
        if let hit = cachedCompletions(userId: userId, since: since) { return hit }
        guard let rows = Snapshots.load([[String]].self, completionsKey(userId)) else { return nil }
        return rows.compactMap { row -> (day: String, date: String)? in
            row.count == 2 ? (day: row[0], date: row[1]) : nil
        }.filter { $0.date >= since }
    }

    /// Guarda en disco las completions recientes (Entrenar las pinta al instante la próxima vez).
    static func saveCompletionsSnapshot(userId: UUID, _ rows: [(day: String, date: String)]) {
        Snapshots.save(rows.map { [$0.day, $0.date] }, completionsKey(userId))
    }

    private static func completionsKey(_ userId: UUID) -> String { "completions|\(userId.uuidString.lowercased())" }

    private static func fetchPlan(userId: UUID) async throws -> [DayPlan] {
        struct Row: Decodable { let workouts_json: AnyJSON }
        let rows: [Row] = try await Backend.client.from("training_plan").select("workouts_json")
            .eq("user_id", value: userId).limit(1).execute().value
        guard let json = rows.first?.workouts_json else { return [] }
        let data = try JSONEncoder().encode(json)
        if let days = try? JSONDecoder().decode([DayPlan].self, from: data) { return days }
        struct Wrapped: Decodable { let days: [DayPlan]? ; let workouts: [DayPlan]? }
        let wrapped = try? JSONDecoder().decode(Wrapped.self, from: data)
        return wrapped?.days ?? wrapped?.workouts ?? []
    }

    /// Últimas series de cada ejercicio, para proponer peso y repeticiones.
    static func previousSets(userId: UUID, exercises: [String], force: Bool = false) async -> [String: [SetLog]] {
        _ = refreshObserver
        guard !exercises.isEmpty else { return [:] }
        let key = TrainingCache.PreviousKey(userId: userId, names: exercises.sorted())
        if !force, let cached = TrainingCache.shared.previousSets(key: key) { return cached }
        // Sin conexión: las últimas series guardadas en el dispositivo (la columna «Anterior» no se queda vacía).
        let diskKey = "previous-sets-\(userId.uuidString.lowercased())"
        var disk = Snapshots.load([String: [SetLog]].self, diskKey) ?? [:]
        guard let rows = await fetchPreviousSets(userId: userId, exercises: exercises) else {
            return disk.filter { exercises.contains($0.key) }
        }
        TrainingCache.shared.storePreviousSets(rows, key: key)
        disk.merge(rows) { _, new in new }
        Snapshots.save(disk, diskKey)
        return rows
    }

    /// Las últimas series guardadas en el dispositivo, sin red (pantalla de bloqueo).
    static func previousOnDisk(userId: UUID, exercises: [String]) -> [String: [SetLog]] {
        (Snapshots.load([String: [SetLog]].self, "previous-sets-\(userId.uuidString.lowercased())") ?? [:]).filter { exercises.contains($0.key) }
    }

    /// Entreno terminado sin conexión: sus series pasan a ser el «Anterior» de la próxima vez.
    static func rememberPreviousLocally(userId: UUID, logs: [String: [SetLog]]) {
        let diskKey = "previous-sets-\(userId.uuidString.lowercased())"
        var disk = Snapshots.load([String: [SetLog]].self, diskKey) ?? [:]
        disk.merge(logs.filter { !$0.value.isEmpty }) { _, new in new }
        Snapshots.save(disk, diskKey)
    }

    private static func fetchPreviousSets(userId: UUID, exercises: [String]) async -> [String: [SetLog]]? {
        struct Row: Decodable { let exercise_name: String; let sets_completed: [SetLog]?; let logged_at: String }
        guard let rows: [Row] = try? await Backend.client.from("workout_logs")
            .select("exercise_name, sets_completed, logged_at").eq("user_id", value: userId)
            .in("exercise_name", values: exercises).order("logged_at", ascending: false).limit(200)
            .execute().value else { return nil }
        var out: [String: [SetLog]] = [:]
        for row in rows where out[row.exercise_name] == nil { out[row.exercise_name] = row.sets_completed ?? [] }
        return out
    }

    /// Esfuerzo de la última sesión de estos ejercicios (para no subir carga tras un RPE ≥ 9).
    static func previousRpe(userId: UUID, exercises: [String], force: Bool = false) async -> Int? {
        _ = refreshObserver
        guard !exercises.isEmpty else { return nil }
        let key = TrainingCache.PreviousKey(userId: userId, names: exercises.sorted())
        if !force, let cached = TrainingCache.shared.previousRpe(key: key) { return cached }
        guard let value = await fetchPreviousRpe(userId: userId, exercises: exercises) else { return nil }
        TrainingCache.shared.storePreviousRpe(value, key: key)
        return value
    }

    private static func fetchPreviousRpe(userId: UUID, exercises: [String]) async -> Int?? {
        struct Row: Decodable { let rpe: Int? }
        guard let rows: [Row] = try? await Backend.client.from("workout_logs").select("rpe")
            .eq("user_id", value: userId).in("exercise_name", values: exercises).not("rpe", operator: .is, value: "null")
            .order("logged_at", ascending: false).limit(1).execute().value else { return nil }
        return .some(rows.first?.rpe)
    }

    static func saveLogs(userId: UUID, day: String, date: String, logs: [String: [SetLog]], rpe: Int?) async throws {
        struct Insert: Encodable {
            let user_id: UUID; let day_label: String; let exercise_name: String
            let sets_completed: [SetLog]; let logged_at: String; let rpe: Int?
        }
        let rows = logs.map { Insert(user_id: userId, day_label: day, exercise_name: $0.key, sets_completed: $0.value, logged_at: date, rpe: rpe) }
        guard !rows.isEmpty else { return }
        // Como la web: se borran las filas de ese día y se insertan limpias. Con `upsert` a secas,
        // reintentar el guardado chocaba con las filas ya escritas y fallaba.
        try await Backend.client.from("workout_logs")
            .delete().eq("user_id", value: userId).eq("day_label", value: day).eq("logged_at", value: date).execute()
        try await Backend.client.from("workout_logs").insert(rows).execute()
        // La «Previa» de la próxima sesión ya no es la misma.
        TrainingCache.shared.invalidatePrevious(userId: userId)
    }

    static func complete(userId: UUID, day: String, date: String, rpe: Int?) async throws {
        struct Insert: Encodable { let user_id: UUID; let day_label: String; let completed_at: String; let rpe: Int? }
        // Igual que la web: borrar la marca de ese día y volver a crearla (idempotente al reintentar).
        try await Backend.client.from("day_completions")
            .delete().eq("user_id", value: userId).eq("day_label", value: day).eq("completed_at", value: date).execute()
        try await Backend.client.from("day_completions").insert(Insert(user_id: userId, day_label: day, completed_at: date, rpe: rpe)).execute()
        // Inicio, Entrenar, Progreso y la racha leen esto: se invalida para que la siguiente
        // carga sea fresca (y para que la caché nunca oculte el entreno recién terminado).
        TrainingCache.shared.invalidateCompletions(userId: userId)
        rememberCompletionLocally(userId: userId, day: day, date: date)
    }

    /// Marca el día como hecho en la copia del dispositivo: Inicio y Entrenar lo pintan hecho sin esperar
    /// a la red (también cuando el entreno queda en cola por falta de conexión).
    static func rememberCompletionLocally(userId: UUID, day: String, date: String) {
        var rows = (Snapshots.load([[String]].self, completionsKey(userId)) ?? []).filter { $0 != [day, date] }
        rows.append([day, date])
        Snapshots.save(rows, completionsKey(userId))
        TrainingCache.shared.bump(userId: userId)
    }

    /// Versión de lo guardado en este dispositivo para el usuario (cambia al terminar o editar).
    static func revision(userId: UUID) -> Int { TrainingCache.shared.revision(userId: userId) }

    /// «Aplicar esta rutina»: tu semana pasa a ser esa rutina. Sus sesiones entran en el plan como
    /// propias (`custom`, que generate-plan nunca toca), cada una en su día; si dos caen el mismo día,
    /// la segunda va al siguiente libre. Se guarda en el servidor, en el dispositivo y queda marcada
    /// como aplicada. Devuelve el plan nuevo (con fotos) para pintar al instante.
    /// Tu semana con esa rutina, tal y como quedará: se enseña al tocar, antes de guardarla.
    static func routinePlans(days routineDays: [DayPlan], routineId: String, name: String?) -> [DayPlan] {
        var plans: [DayPlan] = []
        for rd in routineDays {
            var copy = rd
            if plans.contains(where: { $0.day == copy.day }) || !DayNames.all.contains(copy.day) {
                guard let free = CustomRoutines.nextFreeKey(plans) else { continue }
                copy.day = free
            }
            copy.custom = true
            copy.routine_id = routineId
            if (copy.routine_name ?? "").trimmingCharacters(in: .whitespaces).isEmpty { copy.routine_name = name }
            plans.append(copy)
        }
        return plans
    }

    static func applyRoutine(userId: UUID, days routineDays: [DayPlan], routineId: String, name: String?) async throws -> [DayPlan] {
        let plans = routinePlans(days: routineDays, routineId: routineId, name: name)
        guard !plans.isEmpty else { throw URLError(.cannotParseResponse) }
        struct Row: Encodable { let user_id: UUID; let workouts_json: [DayPlan]; let updated_at: String }
        try await Backend.client.from("training_plan")
            .upsert(Row(user_id: userId, workouts_json: plans, updated_at: ISO8601DateFormatter().string(from: Date())), onConflict: "user_id")
            .execute()
        let withPhotos = await withImages(plans)
        storePlanLocally(userId: userId, withPhotos)
        CustomRoutines.setApplied(routineId, userId: userId.uuidString)
        // La marca «En tu plan» también en el servidor (la web la lee); si falla, el plan ya está aplicado.
        struct Active: Encodable { let active_routine_id: String }
        _ = try? await Backend.client.from("training_plan").update(Active(active_routine_id: routineId))
            .eq("user_id", value: userId).execute()
        return withPhotos
    }

    /// Rutina recién guardada desde la app: memoria y disco al día, sin esperar a la red.
    static func storePlanLocally(userId: UUID, _ plans: [DayPlan]) {
        TrainingCache.shared.storePlan(plans, userId: userId)
        Snapshots.save(plans, planKey(userId))
        TrainingCache.shared.bump(userId: userId)
    }

    static func completions(userId: UUID, since: String, force: Bool = false) async -> [(day: String, date: String)] {
        _ = refreshObserver
        let cache = TrainingCache.shared
        if !force, let hit = cache.completions(userId: userId, since: since, maxAge: cacheCompletionsTTL) { return hit }

        let flight = cache.inflightOrStart(userId: userId, since: since) {
            Task { await fetchCompletions(userId: userId, since: since) }
        }
        let rows = await flight.task.value
        if flight.owner { cache.clearInflight(userId: userId, since: flight.since) }
        guard let rows else { return [] }
        cache.storeCompletions(rows, userId: userId, since: flight.since)
        return rows.filter { $0.date >= since }
    }

    /// Completions cacheadas aunque estén algo viejas (para pintar antes de refrescar).
    static func cachedCompletions(userId: UUID, since: String) -> [(day: String, date: String)]? {
        TrainingCache.shared.completions(userId: userId, since: since, maxAge: .infinity)
    }

    private static func fetchCompletions(userId: UUID, since: String) async -> CompletionRows? {
        struct Row: Decodable { let day_label: String; let completed_at: String }
        do {
            let rows: [Row] = try await Backend.client.from("day_completions").select("day_label, completed_at")
                .eq("user_id", value: userId).gte("completed_at", value: since).execute().value
            return rows.map { ($0.day_label, $0.completed_at) }
        } catch { return nil }
    }

    /// Arranca (o comparte) la consulta de completions de la ventana que usan Inicio y Entrenar.
    private static func prefetchCompletions(userId: UUID) {
        let since = LocalDate.daysAgo(6)
        guard TrainingCache.shared.completions(userId: userId, since: since, maxAge: cacheCompletionsTTL) == nil else { return }
        Task { _ = await completions(userId: userId, since: since) }
    }

    /// Invalida la caché de un usuario (cambio de cuenta, datos editados fuera…).
    static func invalidate(userId: UUID) { TrainingCache.shared.invalidate(userId: userId) }
    /// Invalida toda la caché de entrenamiento.
    static func invalidateAll() { TrainingCache.shared.invalidateAll() }
}

/// Edad máxima de cada dato cacheado (ver `TrainingCache`).
private let cachePlanTTL: TimeInterval = 120
/// Las completions se invalidan al terminar un entreno; el TTL es solo la red de seguridad.
private let cacheCompletionsTTL: TimeInterval = 60
/// «Previa» y RPE de la última sesión: se invalidan al guardar un entreno.
private let cachePreviousTTL: TimeInterval = 120

/// Foto propia de una rutina: se sube a la carpeta del usuario en `avatars` (pública y solo suya).
enum RoutineCoverUpload {
    static func upload(userId: UUID, routineId: String, jpeg: Data) async -> String? {
        let path = "\(userId.uuidString.lowercased())/routine-\(routineId)-\(Int(Date().timeIntervalSince1970)).jpg"
        do {
            try await Backend.client.storage.from("avatars").upload(path, data: jpeg, options: FileOptions(contentType: "image/jpeg", upsert: true))
            return try Backend.client.storage.from("avatars").getPublicURL(path: path).absoluteString
        } catch { return nil }
    }
}
