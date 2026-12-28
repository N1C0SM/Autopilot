import Foundation
import UserNotifications

/// Caché en disco de la última respuesta buena de cada pantalla. Al abrir la app se pinta
/// al instante con ella y la red la refresca por detrás (`TopScreens`), así que ni Inicio ni
/// Nutrición arrancan en esqueleto. Cada usuario tiene sus claves y se borra al cerrar sesión.
enum Snapshots {
    /// Versión del formato: al cambiarlo, las cachés viejas se ignoran solas.
    private static let version = 1
    /// Una caché más vieja que esto ya no se usa. Solo pinta el primer fotograma: la red la
    /// refresca siempre por detrás, así que 30 días sin abrir la app siguen abriendo al instante.
    private static let maxAge: TimeInterval = 30 * 24 * 60 * 60
    private static let queue = DispatchQueue(label: "app.autopilotplan.snapshots", qos: .utility)

    private static var directory: URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("snapshots", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func fileURL(_ key: String) -> URL? {
        guard let directory else { return nil }
        return directory.appendingPathComponent("\(version)-\(fnv(key)).json")
    }

    /// Hash estable de la clave: el nombre del archivo no depende de tildes ni de la ruta.
    private static func fnv(_ text: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }

    static func save<T: Encodable>(_ value: T, _ key: String) {
        guard let file = fileURL(key) else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(value) else { return }
        queue.async {
            try? data.write(to: file, options: .atomic)
        }
    }

    static func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let file = fileURL(key) else { return nil }
        if let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
           let modified = attributes[.modificationDate] as? Date,
           Date().timeIntervalSince(modified) > maxAge {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
        guard let data = try? Data(contentsOf: file) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(type, from: data)
    }

    /// Al cerrar sesión no se deja nada de la persona anterior en el disco.
    static func clear() {
        guard let directory else { return }
        queue.async {
            let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
            for file in files where file.pathExtension == "json" {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}

// MARK: - StreakStore

/// Racha de semanas consecutivas entrenando: se escribe desde `ProgressModel` al calcular
/// el overview y se lee desde cualquier pantalla sin pasar por el modelo de Progreso.
/// Persiste en `UserDefaults` para que esté disponible incluso antes de que cargue Progreso.
enum StreakStore {
    private static func key(_ userId: String) -> String { "streak-weeks.\(userId)" }
    /// Copia de los días de la racha: Hoy la escribe y Progreso la lee, para que digan lo mismo.
    static func daysKey(_ userId: String) -> String { "habit-days|\(userId.lowercased())" }

    @MainActor
    static func save(_ weeks: Int, userId: String) {
        UserDefaults.standard.set(weeks, forKey: key(userId))
    }

    static func load(userId: String) -> Int {
        UserDefaults.standard.integer(forKey: key(userId))
    }
}


/// Racha semanal al estilo Duolingo: semanas seguidas entrenando y si esta semana ya cuenta. Si aún no
/// has entrenado esta semana la racha no se pierde todavía: queda «en peligro» hasta el domingo.
struct StreakInfo: Equatable {
    var weeks: Int = 0
    var trainedThisWeek = false
    /// Queda el comodín de este mes: una semana en blanco no corta la racha.
    var freezeAvailable = true
    var atRisk: Bool { weeks > 0 && !trainedThisWeek }

    static let milestones = [1, 2, 4, 8, 12, 16, 26, 52]
    var nextMilestone: Int { Self.milestones.first { $0 > weeks } ?? (weeks + 4) }

    static func parse(_ ymd: String) -> Date? {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current; f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(ymd.prefix(10)))
    }

    static func mondayKey(_ date: Date) -> String {
        let cal = Calendar(identifier: .iso8601)
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return LocalDate.string(cal.date(from: comps) ?? date)
    }

    /// `days`: fechas «yyyy-MM-dd» con algún entreno. La regla (con el comodín del mes) es la de `HabitRules`.
    static func compute(days: Set<String>, now: Date = Date()) -> StreakInfo {
        let streak = HabitRules.streak(days: days, now: now)
        return StreakInfo(weeks: streak.weeks, trainedThisWeek: streak.trainedThisWeek, freezeAvailable: streak.freezeAvailable)
    }
}

extension StreakStore {
    private static func weekKey(_ userId: String) -> String { "streak-last-week.\(userId)" }

    /// Guarda la racha y la semana en que se entrenó por última vez (para saber si esta ya cuenta).
    @MainActor
    static func save(_ info: StreakInfo, userId: String) {
        save(info.weeks, userId: userId)
        UserDefaults.standard.set(info.trainedThisWeek ? StreakInfo.mondayKey(Date()) : nil, forKey: weekKey(userId))
        scheduleReminder(info)
    }

    static func loadInfo(userId: String) -> StreakInfo {
        let thisWeek = UserDefaults.standard.string(forKey: weekKey(userId)) == StreakInfo.mondayKey(Date())
        return StreakInfo(weeks: load(userId: userId), trainedThisWeek: thisWeek)
    }

    /// Si la racha está en peligro, un aviso el sábado por la mañana y otro el domingo por la tarde (solo si
    /// ya diste permiso de notificaciones: aquí nunca se pide). Al entrenar la semana, se quitan.
    static func scheduleReminder(_ info: StreakInfo) {
        let center = UNUserNotificationCenter.current()
        let ids = ["streak-sat", "streak-sun"]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard info.atRisk, HabitReminders.enabled else { return }
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            let weeks = info.weeks
            let last = info.freezeAvailable ? "Un entreno hoy y te guardas el comodín de este mes." : "Último día para salvar tu racha de \(weeks) \(weeks == 1 ? "semana" : "semanas"). ¿Hoy toca?"
            let first = info.freezeAvailable ? "Llevas \(weeks) \(weeks == 1 ? "semana" : "semanas"). Entrena este fin de semana y no gastas el comodín." : "Tu racha de \(weeks) \(weeks == 1 ? "semana" : "semanas") se apaga mañana. Un entreno y sigue viva."
            let plan: [(String, Int, Int, Int, String)] = [
                (ids[0], 7, 10, 30, first),
                (ids[1], 1, 18, 0, last),
            ]
            for (id, weekday, hour, minute, body) in plan {
                let content = UNMutableNotificationContent()
                content.title = info.freezeAvailable ? "Tu racha te espera" : "🔥 Tu racha está en peligro"
                content.body = body
                content.sound = .default
                var date = DateComponents(); date.weekday = weekday; date.hour = hour; date.minute = minute
                center.add(UNNotificationRequest(identifier: id, content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: false)))
            }
        }
    }
}

// MARK: - Recordatorios de entreno

/// Aviso local los días que sueles entrenar, media hora antes de tu hora habitual, con la sesión que toca y
/// tu última marca real. Límites: uno al día y tres por semana, nunca si ya has entrenado hoy, y si dejas de
/// abrir la app se agotan solos (no se repiten). Solo iPhone: con el Mac abierto llegarían dos veces.
enum HabitReminders {
    static let enabledKey = "training-reminders"
    private static let startsKey = "training-start-minutes"
    private static let maxPerWeek = 3

    /// Encendido salvo que se apague en Ajustes; sin permiso de notificaciones no sale nada.
    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    private static func id(_ date: Date) -> String { "habit-\(LocalDate.string(date))" }

    /// Quita todo lo programado (al apagarlo en Ajustes o al cerrar sesión).
    static func clear() {
        let ids = (0...7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Date()) }.map(id)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids + ["streak-sat", "streak-sun", "habit-recap"])
    }

    /// Entreno terminado: se aprende la hora y se retiran el aviso de hoy y los de racha en peligro.
    static func trained(startedAt: Date) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: startedAt)
        let starts = (UserDefaults.standard.array(forKey: startsKey) as? [Int] ?? []) + [(c.hour ?? 18) * 60 + (c.minute ?? 0)]
        UserDefaults.standard.set(Array(starts.suffix(5)), forKey: startsKey)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id(Date()), "streak-sat", "streak-sun"])
    }

    /// Tu hora habitual de empezar, en minutos (las 18:00 mientras no se sepa).
    static var usualStart: Int {
        let starts = UserDefaults.standard.array(forKey: startsKey) as? [Int] ?? []
        return starts.isEmpty ? 18 * 60 : starts.sorted()[starts.count / 2]
    }

    private static func add(_ identifier: String, title: String, body: String, at date: Date) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: identifier, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
    }

    /// La cita que acabas de elegir: aquí sí se pide permiso, porque el aviso lo has pedido tú. `false` si no se avisará.
    static func scheduleAppointment(_ date: Date) async -> Bool {
        #if os(iOS)
        let center = UNUserNotificationCenter.current()
        // Cambiar de día no deja el aviso del anterior.
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("habit-") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        let alert = date.addingTimeInterval(-30 * 60)
        guard enabled, alert > Date(),
              (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        await add(id(alert), title: "Hoy entrenas", body: "Quedaste contigo a esta hora. Tu sesión está lista.", at: alert)
        return true
        #else
        return false
        #endif
    }

    /// Minuto del día del aviso: media hora antes de la mediana de los últimos inicios, entre las 7:00 y las 21:30.
    static func minuteOfDay(starts: [Int]) -> Int {
        guard !starts.isEmpty else { return 18 * 60 }
        return min(max(starts.sorted()[starts.count / 2] - 30, 7 * 60), 21 * 60 + 30)
    }

    /// Próximas fechas de aviso (siete días): los días de la semana con dos o más entrenos en las últimas cuatro
    /// semanas. Sin costumbre todavía, una sola: dos días después del último entreno (o mañana).
    static func dates(trained: Set<String>, minute: Int, skipWeekend: Bool, now: Date = Date()) -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        guard let since = cal.date(byAdding: .day, value: -28, to: today) else { return [] }
        let past = trained.compactMap(StreakInfo.parse).filter { $0 <= today }
        let counts = Dictionary(grouping: past.filter { $0 > since }) { cal.component(.weekday, from: $0) }.mapValues(\.count)
        let usual = Set(counts.filter { $0.value >= 2 }.keys)
        let week = (0...6).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
        var days = week.filter { usual.contains(cal.component(.weekday, from: $0)) }
        if usual.isEmpty, let tomorrow = cal.date(byAdding: .day, value: 1, to: today) {
            let rested = past.max().flatMap { cal.date(byAdding: .day, value: 2, to: $0) } ?? tomorrow
            days = [max(rested, tomorrow)]
        }
        return Array(days.compactMap { day -> Date? in
            // Con la racha en peligro, el sábado y el domingo ya llevan su propio aviso.
            if skipWeekend, [1, 7].contains(cal.component(.weekday, from: day)) { return nil }
            if trained.contains(LocalDate.string(day)) { return nil }
            guard let at = cal.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day), at > now else { return nil }
            return at
        }.prefix(maxPerWeek))
    }

    /// Rehace los avisos con lo último que se sabe. Nunca pide permiso.
    static func reschedule(userId: UUID, next: DayPlan?, trained: Set<String>, streak: StreakInfo, appointment: Date?) async {
        #if os(iOS)
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("habit-") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard enabled else { return }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }
        let citation = appointment?.addingTimeInterval(-30 * 60)
        guard let next else {
            // Sin rutina (entrenos libres) no hay sesión que anunciar, pero la cita elegida sí se avisa.
            if let citation, citation > Date() { await add(id(citation), title: "Hoy entrenas", body: "Quedaste contigo a esta hora.", at: citation) }
            return
        }
        let starts = UserDefaults.standard.array(forKey: startsKey) as? [Int] ?? []
        var upcoming = dates(trained: trained, minute: minuteOfDay(starts: starts), skipWeekend: streak.atRisk)
        // La cita manda sobre la costumbre: su día, solo su aviso.
        if let alert = citation, alert > Date() {
            upcoming = [alert] + upcoming.filter { !Calendar.current.isDate($0, inSameDayAs: alert) }.prefix(maxPerWeek - 1)
        }
        let body = await message(userId: userId, next: next)
        // Apagado o sesión cerrada mientras se leía la última marca: no se programa nada.
        guard enabled, !Task.isCancelled else { return }
        for date in upcoming {
            await add(id(date), title: "Te toca \(next.title.components(separatedBy: " · ").first ?? next.title)", body: body, at: date)
        }
        // Domingo por la tarde, el resumen: solo si has entrenado y ese día no hay otro aviso.
        let sunday = HabitRules.addDays(6, HabitRules.monday(Date()))
        if streak.trainedThisWeek, !upcoming.contains(where: { Calendar.current.isDate($0, inSameDayAs: sunday) }),
           let at = Calendar.current.date(bySettingHour: 19, minute: 30, second: 0, of: sunday), at > Date() {
            await add("habit-recap", title: "Tu semana está lista", body: "Mira tus kilos y tus récords en Progreso.", at: at)
        }
        #endif
    }

    /// La última marca del primer ejercicio de la sesión; sin historial, una frase neutra.
    private static func message(userId: UUID, next: DayPlan) async -> String {
        let fallback = "Tu sesión está lista. Ábrela y empieza por la primera serie."
        guard let exercise = next.exercises?.first?.name else { return fallback }
        func kg(_ set: SetLog) -> Double { Double(set.weight.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        let sets = (await TrainingRepo.previousSets(userId: userId, exercises: [exercise])[exercise] ?? [])
            .filter { $0.done && $0.isWarmup != true && $0.reps > 0 }
        guard let best = sets.max(by: { (kg($0), $0.reps) < (kg($1), $1.reps) }) else { return fallback }
        let mark = kg(best) > 0 ? "\(best.weight) kg × \(best.reps)" : "\(best.reps) repeticiones"
        return "La última vez: \(mark) en \(exercise). ¿A por una más?"
    }
}
