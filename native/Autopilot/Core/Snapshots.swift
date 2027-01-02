import Foundation
import UserNotifications
import Intents
#if os(iOS)
import UIKit
#endif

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
    /// El camino de la racha: el hito que ya tienes, el próximo y los que vienen (`streakPath` en la web: cambia los dos a la vez).
    var path: (got: Int, next: Int, stops: [Int], progress: Double) {
        var all = Self.milestones
        while all[all.count - 1] <= weeks || all.filter({ $0 > weeks }).count < 3 { all.append(all[all.count - 1] + 26) }
        let ahead = all.filter { $0 > weeks }, got = all.last { $0 <= weeks } ?? 0
        return (got, ahead[0], Array(((got > 0 ? [got] : []) + ahead).prefix(4)), Double(weeks - got) / Double(ahead[0] - got))
    }

    /// Uno solo: se llama por cada día entrenado del año y crear un formateador en cada llamada daba tirones.
    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .autoupdatingCurrent; f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func parse(_ ymd: String) -> Date? { dayFormatter.date(from: String(ymd.prefix(10))) }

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
        guard info.atRisk, NoticeTopic.streak.isOn else { return }
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            let plan: [(String, Int, Int, Int, String)] = [
                (ids[0], 7, 10, 30, NoticeText.streak(info, last: false)),
                (ids[1], 1, 18, 0, NoticeText.streak(info, last: true)),
            ]
            for (id, weekday, hour, minute, body) in plan {
                let content = NoticeVoice.panther.content(NoticeText.streakTitle, body, topic: .streak)
                var date = DateComponents(); date.weekday = weekday; date.hour = hour; date.minute = minute
                center.add(UNNotificationRequest(identifier: id, content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: false)))
            }
        }
    }
}

// MARK: - Recordatorios de entreno

/// Avisos locales según tu rutina: los días con sesión, y solo si aún queda alguna por hacer esta semana, media
/// hora antes de tu hora habitual; y en el día libre que sigue a uno de entreno, por la mañana, que descanses.
/// Uno al día como mucho, nunca si ya has entrenado, y si dejas de abrir la app se agotan solos (no se repiten).
/// Solo iPhone: con el Mac abierto llegarían dos veces.
/// Qué avisos quieres: cada uno se enciende y se apaga en Ajustes → Privacidad y mis datos → Notificaciones.
enum NoticeTopic: String, CaseIterable, Identifiable {
    case train, friends, streak, meals, scan
    var id: String { rawValue }
    var key: String { "notice-topic-\(rawValue)" }
    /// Encendido salvo que lo apagues, y solo si recibes notificaciones.
    var isOn: Bool { HabitReminders.enabled && (UserDefaults.standard.object(forKey: key) as? Bool ?? true) }
    var title: String {
        switch self {
        case .train: "Entreno y descanso"
        case .friends: "Amigos y chat"
        case .streak: "Racha y semana"
        case .meals: "Comidas"
        case .scan: "Escáner"
        }
    }
    var detail: String {
        switch self {
        case .train: "Qué toca hoy y cuándo parar."
        case .friends: "Mensajes, solicitudes y quién va por delante."
        case .streak: "Si vas a perder la racha y cómo acaba tu semana."
        case .meals: "Qué toca comer a mediodía."
        case .scan: "Cuando toca repetirlo, a las cuatro semanas."
        }
    }
    /// De qué va un aviso de la cuenta. `nil`: tu rutina revisada o algo del panel, que llegan siempre.
    static func of(account type: String?) -> NoticeTopic? {
        guard let type else { return nil }
        return type.hasPrefix("friend_") || type.hasPrefix("group_") ? .friends : nil
    }
}

/// Cómo hablan los avisos (dueño, 01-01-2027): una orden corta y un dato. Sin mimos, sin preguntas y sin bromas. La cara de la
/// pantera va al lado, salvo en lo que te dice una persona o la cuenta (`account`).
enum NoticeVoice {
    case panther, account

    /// Que el aviso sea un mensaje suyo, con su cara en grande, pide un permiso que Apple solo da a la cuenta de desarrollador
    /// de pago (`com.apple.developer.usernotifications.communication` en App.entitlements). Con ella: añadirlo y poner `true`.
    private static let asMessage = false
    /// El icono elegido en Ajustes: con «Pantera», el aviso ya sale con su cara en grande y no se repite a la derecha.
    static let iconKey = "chosen-app-icon"
    @MainActor static func rememberIcon() {
        #if os(iOS)
        UserDefaults.standard.set(UIApplication.shared.alternateIconName, forKey: iconKey)
        #endif
    }

    /// iOS guarda su copia del icono elegido y, al cambiar el dibujo (la «A» por «AP», 12-2026), los avisos seguían con el viejo.
    /// Volver a ponerlo la renueva; una sola vez por dibujo, porque iOS lo anuncia con su propio mensaje.
    @MainActor static func refreshIcon() async {
        #if os(iOS)
        let key = "app-icon-drawing", drawing = "ap-1"
        guard UserDefaults.standard.string(forKey: key) != drawing else { return }
        if let name = UIApplication.shared.alternateIconName {
            guard (try? await UIApplication.shared.setAlternateIconName(nil)) != nil,
                  (try? await UIApplication.shared.setAlternateIconName(name)) != nil else { return }
        }
        UserDefaults.standard.set(drawing, forKey: key)
        #endif
    }

    func content(_ title: String, _ body: String, topic: NoticeTopic? = nil) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.threadIdentifier = topic?.rawValue ?? "habit"
        if let topic { content.userInfo = ["topic": topic.rawValue] }
        #if os(iOS)
        let name = "cara-pantera"
        guard self == .panther, let data = UIImage(named: name)?.jpegData(compressionQuality: 0.9) else { return content }
        // Un mensaje suyo: el sistema pone su nombre de título y su cara en grande.
        let who = "Pantera"
        let sender = INPerson(personHandle: INPersonHandle(value: name, type: .unknown), nameComponents: nil, displayName: who,
                              image: INImage(imageData: data), contactIdentifier: nil, customIdentifier: name)
        let intent = INSendMessageIntent(recipients: nil, outgoingMessageType: .outgoingMessageText, content: body, speakableGroupName: nil,
                                         conversationIdentifier: name, serviceName: nil, sender: sender, attachments: nil)
        intent.setImage(INImage(imageData: data), forParameterNamed: \.sender)
        if Self.asMessage {
            let interaction = INInteraction(intent: intent, response: nil)
            interaction.direction = .incoming
            interaction.donate(completion: nil)
            let message = content.mutableCopy() as? UNMutableNotificationContent
            message?.title = who
            message?.subtitle = title
            if let spoken = try? message?.updating(from: intent) { return spoken }
        }
        if UserDefaults.standard.string(forKey: Self.iconKey) == "AppIconPantera" { return content }
        // La cara, como imagen a la derecha. Cada aviso lleva su copia: el sistema se queda con el archivo.
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString).jpg")
        if (try? data.write(to: file)) != nil, let face = try? UNNotificationAttachment(identifier: name, url: file) { content.attachments = [face] }
        #endif
        return content
    }
}

/// Lo que dice cada aviso, en un solo sitio: lo usan los de verdad y «Probar las notificaciones».
enum NoticeText {
    typealias Text = (title: String, body: String)
    static let rest: Text = ("Hoy, descanso", "Nada de pesas. Come bien y duerme: el músculo crece cuando paras.")
    static let restOver: Text = ("Descanso terminado", "Empieza la siguiente serie.")
    static let back10: Text = ("Vuelve a entrenar", "Diez días sin entrar. Tu rutina sigue ahí, con tus kilos. Haz una sesión hoy.")
    static let back21: Text = ("Retoma la rutina", "Tres semanas sin entrar. Baja el peso y haz la primera sesión.")
    static let scan: Text = ("Repite el escáner", "Han pasado cuatro semanas. Hazte las fotos y compara.")
    static let welcome: Text = ("Notificaciones activadas", "Elige cuáles quieres en Ajustes, «Privacidad y mis datos».")
    static let streakTitle = "Esta semana no has entrenado"

    static func streak(_ info: StreakInfo, last: Bool) -> String {
        let streak = "Racha de \(info.weeks) \(info.weeks == 1 ? "semana" : "semanas")"
        if last { return info.freezeAvailable ? "\(streak). Último día: entrena y no gastes el comodín." : "\(streak). Hoy es el último día para salvarla." }
        return info.freezeAvailable ? "\(streak). Entrena este fin de semana y no gastes el comodín." : "\(streak). Acaba mañana. Entrena hoy."
    }
    static func ahead(_ name: String, theirs: Int, mine: Int) -> Text {
        ("\(name) va por delante", "Llevaba \(theirs == 1 ? "1 día" : "\(theirs) días") y tú, \(mine). Entrena antes del domingo.")
    }
    static func week(done: Int, total: Int, weeks: Int) -> Text {
        let streak = weeks > 1 ? " \(weeks) semanas seguidas." : "", left = total - done
        return left <= 0 ? ("Semana completa", "\(done) de \(total) entrenos.\(streak) Mira lo que has levantado.")
            : ("Tu semana: \(done) de \(total)", "\(left == 1 ? "Queda 1 entreno" : "Quedan \(left) entrenos") sin hacer.\(streak) El lunes, otra vez.")
    }
    static func meal(_ dish: String) -> Text { ("Para comer: \(dish)", "Mira las cantidades y márcalo al terminar.") }
}

enum HabitReminders {
    static let enabledKey = "training-reminders"
    private static let startsKey = "training-start-minutes"

    /// Encendido salvo que se apague en Ajustes; sin permiso de notificaciones no sale nada.
    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    private static func id(_ date: Date) -> String { "habit-\(LocalDate.string(date))" }

    /// Quita todo lo programado (al apagarlo en Ajustes o al cerrar sesión).
    static func clear() {
        let ids = (0...30).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Date()) }.map(id)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids + ["streak-sat", "streak-sun", "habit-recap"])
    }

    /// Entreno terminado: se aprende la hora y se retiran el aviso de hoy y los de racha en peligro.
    static func trained(startedAt: Date) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: startedAt)
        let starts = (UserDefaults.standard.array(forKey: startsKey) as? [Int] ?? []) + [(c.hour ?? 18) * 60 + (c.minute ?? 0)]
        UserDefaults.standard.set(Array(starts.suffix(5)), forKey: startsKey)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id(Date()), "streak-sat", "streak-sun"])
    }

    private static func add(_ identifier: String, topic: NoticeTopic, title: String, body: String, at date: Date) async {
        let content = NoticeVoice.panther.content(title, body, topic: topic)
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: identifier, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
    }

    /// Pide permiso una sola vez, cuando ya has entrenado algún día. Con permiso, un primer aviso para que sepas que llegan.
    static func askOnce() async {
        #if os(iOS)
        guard enabled, !UserDefaults.standard.bool(forKey: "notifications-welcome") else { return }
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        await welcome()
        #endif
    }

    static func welcome() async {
        UserDefaults.standard.set(true, forKey: "notifications-welcome")
        let content = NoticeVoice.panther.content(NoticeText.welcome.title, NoticeText.welcome.body)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: "welcome", content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 4, repeats: false)))
    }

    /// Una notificación para probar: la de verdad, con tus datos cuando los hay (`NoticeTester`).
    struct Sample: Identifiable {
        let id: String; let name: String; let title: String; let body: String
        var topic: NoticeTopic?
        /// Lo que dice una persona o la cuenta va sin la pantera.
        var account = false
    }

    /// Todas las que manda la app, en su orden y por grupos.
    @MainActor static func samples(userId: UUID?) async -> [(group: String, items: [Sample])] {
        let sessions = userId.flatMap { TrainingRepo.instantPlan(userId: $0) }?.filter { $0.exercises?.isEmpty == false } ?? []
        var info = userId.map { StreakStore.loadInfo(userId: $0.uuidString.lowercased()) } ?? StreakInfo(weeks: 1, trainedThisWeek: false)
        info.weeks = max(info.weeks, 1)
        var train: [Sample] = []
        if let userId, !sessions.isEmpty {
            let monday = StreakInfo.mondayKey(Date())
            let done = Set((TrainingRepo.cachedCompletions(userId: userId, since: monday) ?? []).filter { $0.date >= monday }.map(\.day))
            let next = sessions.first { !done.contains($0.day) } ?? sessions[0]
            for turn in 0...2 {
                let text = await training(userId: userId, next, turn: turn)
                train.append(Sample(id: "train-\(turn)", name: turn == 0 ? "Día de entreno" : "Día de entreno, versión \(turn + 1)", title: text.title, body: text.body, topic: .train))
            }
        }
        func sample(_ id: String, _ name: String, _ text: (title: String, body: String), _ topic: NoticeTopic?) -> Sample { Sample(id: id, name: name, title: text.title, body: text.body, topic: topic) }
        train += [sample("rest-day", "Día de descanso", NoticeText.rest, .train), sample("rest", "Fin del descanso entre series", NoticeText.restOver, nil),
                  sample("back-10", "Diez días sin entrar", NoticeText.back10, .train), sample("back-21", "Tres semanas sin entrar", NoticeText.back21, .train)]
        let friend = Friends.shared.known.first { !$0.is_me }?.name ?? "Ana", group = GroupChats.shared.groups?.first?.name ?? "Los del gym", total = max(sessions.count, 2)
        let handle = "@" + (friend.lowercased().replacingOccurrences(of: "@", with: "").split(separator: " ").first.map(String.init) ?? "ana")
        func account(_ id: String, _ name: String, _ title: String, _ body: String, _ topic: NoticeTopic? = nil) -> Sample { Sample(id: id, name: name, title: title, body: body, topic: topic, account: true) }
        let dish = WidgetSnapshot.load().meals?.first { ["comida", "almuerzo"].contains($0.name.lowercased()) }?.dish ?? "Pollo con arroz"
        return [
            ("Entreno y descanso", train),
            ("Amigos y chat", [
                account("group_message", "Mensaje en un grupo", "«\(group)»", "\(friend): ¿Entrenamos mañana?", .friends),
                account("group_cheer", "Te animan", "\(friend) te anima", "Ha visto que has entrenado. Sigue así.", .friends),
                account("friend_request", "Solicitud de amistad", "\(handle) quiere entrenar contigo", "Acéptalo en Amigos, arriba.", .friends),
                account("friend_accepted", "Solicitud aceptada", "\(handle) ya entrena contigo", "Mira en Amigos quién entrena más esta semana.", .friends),
                account("group_invite", "Invitación a un grupo", "\(handle) te invita a «\(group)»", "Acéptalo en Amigos, arriba.", .friends),
                account("group_admin", "Administras un grupo", "Ya administras «\(group)»", "Puedes añadir y sacar gente, y cambiar la foto, el nombre y la descripción.", .friends),
                sample("ahead", "Un amigo va por delante", NoticeText.ahead(friend, theirs: 3, mine: 2), .friends),
            ]),
            ("Racha y semana", [
                sample("streak-sat", "Racha en peligro, sábado", (NoticeText.streakTitle, NoticeText.streak(info, last: false)), .streak),
                sample("streak-sun", "Racha en peligro, domingo", (NoticeText.streakTitle, NoticeText.streak(info, last: true)), .streak),
                sample("week-full", "Semana completa", NoticeText.week(done: total, total: total, weeks: info.weeks), .streak),
                sample("week-part", "Semana a medias", NoticeText.week(done: total - 1, total: total, weeks: info.weeks), .streak),
            ]),
            ("Comidas y escáner", [sample("meal", "Qué toca comer", NoticeText.meal(dish), .meals), sample("scan", "Repetir el escáner", NoticeText.scan, .scan)]),
            ("Tu cuenta", [
                sample("welcome", "Notificaciones activadas", NoticeText.welcome, nil),
                account("routine-yes", "Rutina aceptada", "Tu rutina «Mi PPL» ya está en Comunidad", "Cualquiera puede verla y guardarla, con tu nombre."),
                account("routine-no", "Rutina rechazada", "Tu rutina «Mi PPL» no se ha publicado", "Pon nombre a cada sesión. Cámbialo y vuelve a enviarla cuando quieras."),
            ]),
            ("Solo para ti, como administrador", [
                account("routine_pending", "Rutina por revisar", "Rutina por revisar", "«Mi PPL», de \(friend). La tienes en Admin → Rutinas."),
                account("feedback", "Sugerencia", "Nueva sugerencia", "La tienes en Admin → Sugerencias."),
                account("feedback-cancel", "Alguien cancela", "Alguien ha dicho por qué cancela", "La tienes en Admin → Sugerencias."),
                account("report", "Denuncia", "Nueva denuncia", "La tienes en Admin → Sugerencias."),
                account("launch", "Lista para lanzar", "La versión 1.0 está lista para lanzar", "Todo está comprobado. No le añadas nada más: publícala."),
            ]),
        ]
    }

    /// La manda a los cinco segundos, aunque ese tipo esté apagado. Falso si el iPhone no las deja salir.
    @MainActor static func sendTest(_ sample: Sample) async -> Bool {
        await NoticeVoice.refreshIcon()
        NoticeVoice.rememberIcon()
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        var content = (sample.account || sample.id == "rest" ? NoticeVoice.account : .panther).content(sample.title, sample.body, topic: sample.topic)
        if sample.id == "rest", let copy = content.mutableCopy() as? UNMutableNotificationContent { copy.sound = RestAlarm.notificationSound; content = copy }
        do {
            try await center.add(UNNotificationRequest(identifier: "test-\(sample.id)", content: content,
                                                       trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
            return true
        } catch { return false }
    }

    /// Lo que se te manda antes de una sesión: tres formas, según el día.
    private static func training(userId: UUID, _ session: DayPlan, turn: Int) async -> (title: String, body: String) {
        let title = ["Hoy toca \(session.sessionName)", "Entrena: \(session.sessionName)", "\(session.sessionName). Empieza ya."][turn % 3]
        return (title, await message(userId: userId, next: session, turn: turn))
    }

    /// Minuto del día del aviso: media hora antes de la mediana de los últimos inicios, entre las 7:00 y las 21:30.
    static func minuteOfDay(starts: [Int]) -> Int {
        guard !starts.isEmpty else { return 18 * 60 }
        return min(max(starts.sorted()[starts.count / 2] - 30, 7 * 60), 21 * 60 + 30)
    }

    enum Kind: Equatable { case train(session: Int), rest }

    /// Los próximos siete días. `sessions` son los días de la rutina en orden y `done`, los ya hechos esta semana.
    /// Una sesión atrasada pasa a ser la siguiente (el orden manda), así que el aviso nombra la que toca de verdad.
    static func plan(sessions: [String], done: Set<String>, trained: Set<String>, minute: Int, skipWeekend: Bool,
                     now: Date = Date()) -> [(date: Date, kind: Kind)] {
        guard !sessions.isEmpty else { return [] }
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        /// Lunes = 0.
        func weekday(_ day: Date) -> Int { (cal.component(.weekday, from: day) + 5) % 7 }
        func planned(_ day: Date) -> Bool { sessions.contains(DayNames.all[weekday(day)]) }
        var pending = sessions.indices.filter { !done.contains(sessions[$0]) }
        var out: [(date: Date, kind: Kind)] = []
        var trainsBefore = cal.date(byAdding: .day, value: -1, to: today).map { trained.contains(LocalDate.string($0)) } ?? false
        for offset in 0...6 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            // Semana nueva: vuelve a estar toda por hacer.
            if offset > 0, weekday(day) == 0 { pending = Array(sessions.indices) }
            let already = trained.contains(LocalDate.string(day))
            var kind: Kind?
            if planned(day), !already, !pending.isEmpty {
                kind = .train(session: pending.removeFirst())
            } else if !planned(day), !already, trainsBefore {
                kind = .rest
            }
            if already { trainsBefore = true } else if case .train = kind { trainsBefore = true } else { trainsBefore = false }
            // Con la racha en peligro, el sábado y el domingo ya llevan su propio aviso.
            guard let kind, !(skipWeekend && weekday(day) >= 5) else { continue }
            let at = kind == .rest ? 10 * 60 : minute
            if let date = cal.date(bySettingHour: at / 60, minute: at % 60, second: 0, of: day), date > now { out.append((date, kind)) }
        }
        return out
    }

    /// Lo último que se programó, para rehacerlo al encender o apagar uno en Ajustes.
    @MainActor private static var again: (() async -> Void)?
    @MainActor static func refresh() async { await again?() }

    /// Rehace los avisos con lo último que se sabe. Nunca pide permiso.
    static func reschedule(userId: UUID, sessions: [DayPlan], done: Set<String>, trained: Set<String>, streak: StreakInfo) async {
        #if os(iOS)
        await MainActor.run {
            again = {
                StreakStore.scheduleReminder(streak)
                await reschedule(userId: userId, sessions: sessions, done: done, trained: trained, streak: streak)
            }
        }
        await NoticeVoice.rememberIcon()
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("habit-") }
        center.removePendingNotificationRequests(withIdentifiers: old)
        guard enabled else { return }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }
        let starts = UserDefaults.standard.array(forKey: startsKey) as? [Int] ?? []
        // Con la racha en peligro, el fin de semana ya lleva su aviso (si lo quieres).
        let weekendTaken = streak.atRisk && NoticeTopic.streak.isOn
        let items = NoticeTopic.train.isOn ? plan(sessions: sessions.map(\.day), done: done, trained: trained, minute: minuteOfDay(starts: starts), skipWeekend: weekendTaken) : []
        var busy = Set(items.map { LocalDate.string($0.date) })
        // Hoy ya has entrenado: hoy no se te dice nada más.
        if trained.contains(LocalDate.string()) { busy.insert(LocalDate.string()) }
        if let day = await remindScan(userId: userId, busy: busy) { busy.insert(day) }
        // Lo de tus amigos, si aún no se ha leído en esta apertura.
        let board = await Friends.shared.board, faces = await Friends.shared.known
        let ranking: [Ranked]
        if !NoticeTopic.friends.isOn { ranking = [] } else if let board { ranking = board.ranking(.week, faces) } else { ranking = await Ranked.load() }
        let eats = await NutritionAccess.shared.isOn && NoticeTopic.meals.isOn
        let meal = eats ? WidgetSnapshot.load().meals?.first { ["comida", "almuerzo"].contains($0.name.lowercased()) }?.dish : nil
        for extra in extras(busy: busy, done: NoticeTopic.streak.isOn ? done.count : 0, total: sessions.count, weekendTaken: weekendTaken, weeks: streak.weeks, ranking: ranking, meal: meal) {
            guard extra.topic.isOn, !Task.isCancelled else { return }
            await add(id(extra.date), topic: extra.topic, title: extra.title, body: extra.body, at: extra.date)
        }
        for item in items {
            let title: String, body: String
            switch item.kind {
            case .train(let index):
                let session = sessions[index], turn = Calendar.current.component(.day, from: item.date)
                (title, body) = await training(userId: userId, session, turn: turn)
            case .rest:
                (title, body) = NoticeText.rest
            }
            // Apagado o sesión cerrada mientras se leía la última marca: no se programa nada más.
            guard NoticeTopic.train.isOn, !Task.isCancelled else { return }
            await add(id(item.date), topic: .train, title: title, body: body, at: item.date)
        }
        #endif
    }

    struct Extra { let date: Date; let topic: NoticeTopic; let title: String; let body: String }

    /// Lo que da ganas de entrar, solo en los días sin otro aviso (sigue siendo uno al día): el viernes, cómo vas con tus amigos; el
    /// domingo, tu semana; hasta dos días, qué toca comer (con Plus) y, si dejas de venir, dos veces.
    static func extras(busy taken: Set<String>, done: Int, total: Int, weekendTaken: Bool, weeks: Int, ranking: [Ranked], meal: String?, now: Date = Date()) -> [Extra] {
        let cal = Calendar.current, today = cal.startOfDay(for: now)
        var out: [Extra] = [], meals = 0
        func at(_ day: Date, _ hour: Int, _ minute: Int = 0) -> Date? { cal.date(bySettingHour: hour, minute: minute, second: 0, of: day).flatMap { $0 > now ? $0 : nil } }
        let mine = ranking.first(where: \.is_me)?.workouts ?? 0
        let ahead = ranking.filter { !$0.is_me && $0.workouts > mine }.max { $0.workouts < $1.workouts }
        /// Lunes = 0. Lo de esta semana (tus días y los de tus amigos) no se cuenta la que viene.
        let current = (cal.component(.weekday, from: today) + 5) % 7
        for offset in 0...6 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today), !taken.contains(LocalDate.string(day)) else { continue }
            let weekday = (current + offset) % 7, thisWeek = current + offset <= 6
            if weekendTaken, thisWeek, weekday >= 5 { continue }
            if weekday == 4, thisWeek, let ahead, let date = at(day, 18, 30) {
                let text = NoticeText.ahead(ahead.name, theirs: ahead.workouts, mine: mine)
                out.append(Extra(date: date, topic: .friends, title: text.title, body: text.body))
            } else if weekday == 6, thisWeek, done > 0, let date = at(day, 19) {
                let text = NoticeText.week(done: done, total: total, weeks: weeks)
                out.append(Extra(date: date, topic: .streak, title: text.title, body: text.body))
            } else if let meal, meals < 2, let date = at(day, 13) {
                meals += 1
                let text = NoticeText.meal(meal)
                out.append(Extra(date: date, topic: .meals, title: text.title, body: text.body))
            }
        }
        // Se rehacen cada vez que abres la app: solo salen si llevas todo ese tiempo sin entrar.
        for (days, text) in [(10, NoticeText.back10), (21, NoticeText.back21)] {
            if let day = cal.date(byAdding: .day, value: days, to: today), let date = at(day, 18) { out.append(Extra(date: date, topic: .train, title: text.title, body: text.body)) }
        }
        return out
    }

    /// A las cuatro semanas del último escáner, el primer día sin otro aviso; devuelve ese día.
    private static func remindScan(userId: UUID, busy: Set<String>) async -> String? {
        guard NoticeTopic.scan.isOn, let last = await MainActor.run(body: { HomeScanCard.lastDate(userId) }),
              let due = Calendar.current.date(byAdding: .day, value: 28, to: last) else { return nil }
        for offset in 0...6 {
            guard let day = Calendar.current.date(byAdding: .day, value: offset, to: Date()), !busy.contains(LocalDate.string(day)),
                  let at = Calendar.current.date(bySettingHour: 11, minute: 0, second: 0, of: day), at > Date(), at >= due else { continue }
            await add(id(at), topic: .scan, title: NoticeText.scan.title, body: NoticeText.scan.body, at: at)
            return LocalDate.string(at)
        }
        return nil
    }

    /// La última marca del primer ejercicio de la sesión; sin historial, una frase neutra.
    private static func message(userId: UUID, next: DayPlan, turn: Int) async -> String {
        let fallback = "La sesión está lista. Entra y empieza."
        guard let exercise = next.exercises?.first?.name else { return fallback }
        func kg(_ set: SetLog) -> Double { Double(set.weight.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        let sets = (await TrainingRepo.previousSets(userId: userId, exercises: [exercise])[exercise] ?? [])
            .filter { $0.done && $0.isWarmup != true && $0.reps > 0 }
        guard let best = sets.max(by: { (kg($0), $0.reps) < (kg($1), $1.reps) }) else { return fallback }
        let mark = kg(best) > 0 ? "\(best.weight) kg × \(best.reps)" : "\(best.reps) repeticiones"
        return ["\(exercise): supera \(mark).",
                "Empiezas por \(exercise). Supera \(mark).",
                "Marca a batir en \(exercise): \(mark)."][turn % 3]
    }
}

/// Con la app abierta los avisos también salen (antes el sistema los callaba), salvo el del descanso: ese suena y vibra dentro, en la pantalla que sea.
final class NoticePresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NoticePresenter()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        guard notification.request.identifier == "rest" else { return [.banner, .sound, .list] }
        await RestAlarm.ring()
        return []
    }
}

#if os(iOS)
import BackgroundTasks

/// Los avisos de la cuenta (rutina aceptada o rechazada, rutina por revisar…) también en el móvil: al abrir la app y cuando
/// el iPhone la despierta en segundo plano, que lo decide él. Al instante haría falta el servicio de avisos de Apple.
enum NoticeAlerts {
    static let task = "app.autopilotplan.notices"
    private static let key = "alerted-notices"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: task)
        request.earliestBeginDate = Date().addingTimeInterval(15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Un mensaje eliminado para todos tampoco se queda en la pantalla de bloqueo: el aviso que ya había sonado se quita o,
    /// si queda otro por leer, pasa a decir ese, sin sonar.
    private static func tidy(_ notices: [AppNotice]) async {
        let center = UNUserNotificationCenter.current(), prefix = "notice-"
        for shown in await center.deliveredNotifications() {
            let id = shown.request.identifier
            guard id.hasPrefix(prefix) else { continue }
            let notice = notices.first { prefix + $0.id.uuidString == id && !$0.read }
            if let notice, notice.message ?? "" == shown.request.content.body { continue }
            center.removeDeliveredNotifications(withIdentifiers: [id])
            guard let notice, let content = NoticeVoice.account.content(notice.title, notice.message ?? "", topic: NoticeTopic.of(account: notice.type)).mutableCopy() as? UNMutableNotificationContent else { continue }
            content.sound = nil
            content.interruptionLevel = .passive
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        }
    }

    static func check() async {
        guard let userId = try? await Backend.client.auth.session.user.id, let notices = try? await NoticesRepo.latest(userId: userId) else { return }
        let ids = notices.map(\.id.uuidString), store = UserDefaults.standard
        let slot = "\(key)-\(userId.uuidString)"
        await tidy(notices)
        // La primera vez solo se apuntan: nada de avisos viejos de golpe.
        guard let known = store.stringArray(forKey: slot) else { store.set(ids, forKey: slot); return }
        let fresh = notices.filter { !$0.read && !known.contains($0.id.uuidString) }
        store.set(ids, forKey: slot)
        // Lo que has apagado se queda en «Últimos avisos», sin sonar.
        guard HabitReminders.enabled else { return }
        for notice in fresh.filter({ NoticeTopic.of(account: $0.type)?.isOn ?? true }).prefix(3).reversed() {
            let content = NoticeVoice.account.content(notice.title, notice.message ?? "", topic: NoticeTopic.of(account: notice.type))
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "notice-\(notice.id.uuidString)", content: content, trigger: nil))
        }
    }
}
#endif
