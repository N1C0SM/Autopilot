import Foundation
import Supabase

/// Rol y plan de la cuenta activa. El rol (usuario/entrenador/admin) y el plan
/// (free/plus/coach) van por separado, como en la web.
enum Role: String { case user, trainer, admin }

@MainActor
final class SessionModel: ObservableObject {
    @Published private(set) var session: Session?
    @Published private(set) var role: Role = .user
    /// La cuenta es admin, aunque ahora esté entrenando (`role` dice qué app se ve).
    @Published private(set) var isAdminAccount = false
    @Published private(set) var ready = false
    /// Mostrar «¿Quién entrena?» al abrir (solo si la cuenta activa está protegida).
    @Published var showPicker = false
    /// Cuenta recién verificada guardando el cuestionario: se sigue en el alta hasta terminar.
    @Published var finishingSignup = false

    private let accounts = AccountStore.shared

    var userId: UUID? { session?.user.id }
    var userIdString: String? { session?.user.id.uuidString.lowercased() }

    /// La sesión guardada abre la app en el primer fotograma, sin pasar por la red: el token se renueva por detrás. Solo
    /// espera quien tiene que elegir cuenta, poner la contraseña o entrar en otra predeterminada.
    init() {
        guard let cached = Backend.client.auth.currentSession else { return }
        let id = cached.user.id.uuidString.lowercased()
        if accounts.accounts.contains(where: { $0.id == id && $0.requirePassword }) { return }
        if let def = accounts.defaultAccount, def.id != id, !def.requirePassword, !def.expired { return }
        session = cached
        applyCachedRole(for: cached.user.id)
        ready = true
    }

    func start() async {
        // El arranque nunca se queda en el icono: si la sesión o el cambio a la cuenta predeterminada
        // tardan (red lenta, token por refrescar), a los 1,5 s se abre con lo que ya hay en el móvil
        // y lo que falte llega después por los eventos de sesión.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1500))
            guard let self, !self.ready else { return }
            if self.session == nil, let cached = Backend.client.auth.currentSession { self.session = cached }
            if let id = self.userId { self.applyCachedRole(for: id) }
            self.ready = true
        }
        for await (event, session) in Backend.client.auth.authStateChanges {
            switch event {
            case .initialSession:
                self.session = session
                if let session { accounts.remember(session) }
                let currentLocked = accounts.accounts.contains { $0.id == userIdString && $0.requirePassword }
                // Se entra directo con la última cuenta usada; cambiar de cuenta: mantener el avatar.
                // Solo una cuenta protegida pide pasar por «¿Quién entrena?».
                showPicker = currentLocked
                #if DEBUG
                // Solo para capturas de QA: `-skipPicker` entra directo con la sesión activa.
                if ProcessInfo.processInfo.arguments.contains("-skipPicker") { showPicker = false }
                #endif
                // Cuenta predeterminada: si está disponible se entra directo en ella.
                if await openDefaultIfNeeded() { showPicker = false }
                // El rol guardado pinta la app correcta al instante; la comprobación real sigue
                // en segundo plano para no retrasar el arranque con dos RPC.
                if let id = userId { applyCachedRole(for: id) }
                ready = true
                if self.session != nil { await loadRole() }
            case .signedIn, .tokenRefreshed, .userUpdated:
                self.session = session
                if let session { accounts.remember(session); await loadRole() }
            case .signedOut:
                self.session = nil
                role = .user
                isAdminAccount = false
            default:
                break
            }
        }
    }

    /// Entra directamente en la cuenta predeterminada al abrir. Devuelve `true` si la
    /// app ya puede mostrarse sin pasar por «¿Quién entrena?».
    private func openDefaultIfNeeded() async -> Bool {
        guard let def = accounts.defaultAccount else { return false }
        // Si pide contraseña o su sesión caducó se mantiene el comportamiento de siempre.
        guard !def.requirePassword, !def.expired else { return false }
        if def.id == userIdString { return true }
        switch await accounts.switchTo(def.id) {
        case .ok:
            await switched()
            return true
        case .offline:
            if let cached = try? await Backend.client.auth.session,
               cached.user.id.uuidString.lowercased() == def.id {
                self.session = cached
                accounts.remember(cached)
                await switched()
                return true
            }
            return false
        case .expired, .wrong, .gone:
            return false
        }
    }

    /// Rol recordado en el dispositivo (misma cuenta, mismo rol): evita esperar a la red al abrir.
    private static func roleKey(_ id: UUID) -> String { "account-role.\(id.uuidString.lowercased())" }

    private func applyCachedRole(for id: UUID) {
        guard let raw = UserDefaults.standard.string(forKey: Self.roleKey(id)),
              let cached = Role(rawValue: raw) else { return }
        show(cached, for: id)
    }

    /// Una cuenta admin también entrena: se queda en el modo que eligió la última vez.
    private static func trainsKey(_ id: UUID) -> String { "admin-trains.\(id.uuidString.lowercased())" }

    private func show(_ real: Role, for id: UUID) {
        let admin = real == .admin
        #if os(iOS)
        if !admin { MoneySnapshot.clear() }
        #endif
        let visible: Role = admin && UserDefaults.standard.bool(forKey: Self.trainsKey(id)) ? .user : real
        if isAdminAccount != admin { isAdminAccount = admin }
        if role != visible { role = visible }
    }

    /// «Entrenar» en el panel y «Administrar la app» en Ajustes.
    func setTraining(_ on: Bool) {
        guard isAdminAccount, let id = userId else { return }
        UserDefaults.standard.set(on, forKey: Self.trainsKey(id))
        show(.admin, for: id)
    }

    private func setRole(_ new: Role, for id: UUID) {
        let defaults = UserDefaults.standard
        // Quien ya entrenaba con esta cuenta y pasa a ser admin sigue entrando a entrenar.
        if new == .admin, defaults.object(forKey: Self.trainsKey(id)) == nil, defaults.string(forKey: Self.roleKey(id)) == Role.user.rawValue {
            defaults.set(true, forKey: Self.trainsKey(id))
        }
        defaults.set(new.rawValue, forKey: Self.roleKey(id))
        show(new, for: id)
    }

    private func loadRole() async {
        guard let id = userId else {
            role = .user
            isAdminAccount = false
            return
        }
        // Mientras se consultan los roles se puede cambiar de cuenta: el resultado solo se publica
        // si sigue siendo la misma cuenta (antes, al cambiar de admin a usuario, podía quedar .admin).
        // No se pone `.user` por defecto a propósito: MainShell reinicia la sección al cambiar el rol
        // y un cambio transitorio devolvería al usuario a Inicio.
        // `nil` es «no se ha podido saber» (sin red): se queda el rol que ya había, nunca se degrada a usuario.
        @Sendable func has(_ r: String) async -> Bool? {
            try? await Backend.client.rpc("has_role", params: ["_user_id": id.uuidString, "_role": r]).execute().value as Bool
        }
        // Las dos consultas a la vez (antes, una detrás de otra).
        async let adminCheck = has("admin")
        async let trainerCheck = has("trainer")
        let isAdmin = await adminCheck
        guard userId == id else { return }
        #if DEBUG
        // QA visual del panel de Admin sin cuenta admin en el dispositivo.
        if ProcessInfo.processInfo.arguments.contains("-forceAdmin") {
            UserDefaults.standard.set(false, forKey: Self.trainsKey(id))
            setRole(.admin, for: id)
            return
        }
        #endif
        guard let isAdmin else { return }
        if isAdmin {
            setRole(.admin, for: id)
            // ¿Ya se puede lanzar? Si se acaba de cumplir todo, el servidor deja el aviso y aquí suena.
            Task {
                _ = await Launch.check()
                #if os(iOS)
                // El widget de dinero, al día aunque estés entrenando.
                await AdminData().load()
                await NoticeAlerts.check()
                #endif
            }
            return
        }
        guard let isTrainer = await trainerCheck, userId == id else { return }
        setRole(isTrainer ? .trainer : .user, for: id)
    }

    enum LoginError: Error { case invalid, unconfirmed, rateLimited, offline }

    private func fallbackCachedSession(for identifier: String) async -> Session? {
        let cleaned = identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let cached = try? await Backend.client.auth.session else { return nil }
        let email = cached.user.email?.lowercased() ?? ""
        let id = cached.user.id.uuidString.lowercased()
        let cachedAccount = accounts.accounts.first { $0.id == id }
        guard cachedAccount?.requirePassword != true else { return nil }
        let matches = cleaned == email || cleaned == id || cachedAccount?.email.lowercased() == cleaned
        return matches ? cached : nil
    }

    /// Correo o nombre de usuario. El usuario se resuelve en el servidor
    /// (`login-identifier`), que nunca devuelve el correo que hay detrás.
    func signIn(identifier: String, password: String, lockAccount: Bool?) async throws {
        let cleaned = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let session: Session
            if cleaned.contains("@") {
                session = try await Backend.client.auth.signIn(email: cleaned, password: password)
            } else {
                struct Tokens: Decodable { let access_token: String; let refresh_token: String }
                let tokens: Tokens = try await Backend.client.functions.invoke(
                    "login-identifier", options: FunctionInvokeOptions(body: ["identifier": cleaned, "password": password]))
                session = try await Backend.client.auth.setSession(accessToken: tokens.access_token, refreshToken: tokens.refresh_token)
            }
            if let lockAccount { accounts.setRequirePassword(session.user.id.uuidString.lowercased(), lockAccount) }
            accounts.remember(session)
            addingAccount = false
        } catch {
            if AccountStore.isNetworkError(error), let cached = await fallbackCachedSession(for: cleaned) {
                self.session = cached
                accounts.remember(cached)
                addingAccount = false
                return
            }
            if AccountStore.isNetworkError(error) { throw LoginError.offline }
            let text = String(describing: error)
            if text.contains("not confirmed") || text.contains("email_not_confirmed") { throw LoginError.unconfirmed }
            if text.contains("rate_limited") { throw LoginError.rateLimited }
            throw LoginError.invalid
        }
    }

    /// Abre la pantalla de acceso sin cerrar la sesión actual: al entrar con otra
    /// cuenta se sustituye, y la anterior queda guardada (no se revoca en el servidor).
    @Published var addingAccount = false

    func addAnotherAccount() {
        if let s = session { accounts.remember(s) }
        showPicker = false
        addingAccount = true
    }

    func signOut() async {
        // La cuenta se lee antes: al cerrar la sesión ya no se sabe cuál era y su tarjeta se quedaba en «¿Quién entrena?».
        let leaving = userIdString
        try? await Backend.client.auth.signOut(scope: .local)
        if let leaving { accounts.forget(leaving) }
        // Nada de la persona que sale se queda en el disco del aparato.
        Snapshots.clear()
        HabitReminders.clear()
        HabitWidget.clear()
        #if os(iOS)
        MoneySnapshot.clear()
        #endif
        session = nil
    }

    func switched() async {
        // Si no se puede leer la sesión nueva, se prefiere pedir entrada a dejar en pantalla los
        // datos de la cuenta anterior (con `try?` queda `nil` → LoginView).
        session = try? await Backend.client.auth.session
        // Con el rol recordado se entra ya y la comprobación va detrás; solo una cuenta nueva en este iPhone espera.
        if let id = userId, UserDefaults.standard.string(forKey: Self.roleKey(id)) != nil {
            applyCachedRole(for: id)
            Task { await loadRole() }
        } else {
            await loadRole()
        }
        showPicker = false
    }
}
