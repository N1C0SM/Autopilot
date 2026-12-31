import Foundation
import Supabase

/// Varias cuentas en el mismo dispositivo, como los usuarios de un Mac (igual que
/// `src/shared/lib/accounts.ts`): cada una guarda su sesión y cambiar carga la de otra.
struct SavedAccount: Codable, Identifiable, Equatable {
    var id: String
    var email: String
    var name: String
    var avatar: String?
    var accessToken: String
    var refreshToken: String
    /// La sesión dejó de valer: hay que volver a entrar.
    var expired: Bool = false
    /// Pedir la contraseña al elegirla en «¿Quién entrena?».
    var requirePassword: Bool = false
}

/// `gone`: la cuenta ya no existe (se eliminó desde otro sitio).
enum SwitchResult { case ok, offline, expired, wrong, gone }

@MainActor
final class AccountStore: ObservableObject {
    static let shared = AccountStore()
    private let key = "accounts.v1"
    private let pendingLockKey = "accounts.pending-lock"
    /// Cuenta que se abre al entrar en la app (Ajustes → Cuentas en este dispositivo).
    private let defaultKey = "accounts.defaultId"

    @Published private(set) var accounts: [SavedAccount] = []
    /// Id de la cuenta predeterminada, si se ha elegido alguna.
    @Published private(set) var defaultId: String? = nil

    init() {
        accounts = load()
        defaultId = UserDefaults.standard.string(forKey: defaultKey)
        // Si la cuenta ya no está en el dispositivo, la preferencia deja de valer.
        if let id = defaultId, !accounts.contains(where: { $0.id == id }) {
            clearDefault()
        }
    }

    private func load() -> [SavedAccount] {
        guard let data = Keychain.data(key) else { return [] }
        return Self.unique((try? JSONDecoder().decode([SavedAccount].self, from: data)) ?? [])
    }

    private static func mail(_ email: String) -> String { email.trimmingCharacters(in: .whitespaces).lowercased() }

    /// Una persona, una tarjeta (igual que `uniqueAccounts` en la web). El correo es único en
    /// Supabase: dos entradas con el mismo correo (o el mismo id) son la misma persona, p. ej. una
    /// cuenta borrada y vuelta a crear. Se queda la que sigue valiendo (la más reciente si empatan),
    /// en el sitio de la primera, y conserva la contraseña opcional si cualquiera la pedía.
    static func unique(_ list: [SavedAccount]) -> [SavedAccount] {
        var out: [SavedAccount] = []
        for a in list {
            guard let j = out.firstIndex(where: { $0.id == a.id || (!mail(a.email).isEmpty && mail($0.email) == mail(a.email)) }) else {
                out.append(a)
                continue
            }
            var keep = a.expired && !out[j].expired ? out[j] : a
            keep.requirePassword = out[j].requirePassword || a.requirePassword
            out[j] = keep
        }
        return out
    }

    private func save(_ list: [SavedAccount]) {
        accounts = list
        if let data = try? JSONEncoder().encode(list) { Keychain.set(data, for: key) }
    }

    /// Guarda o actualiza la sesión de la cuenta activa (los tokens rotan al refrescarse).
    func remember(_ session: Session) {
        let user = session.user
        let id = user.id.uuidString.lowercased()
        let meta = user.userMetadata
        let name = meta["full_name"]?.stringValue ?? meta["name"]?.stringValue ?? (user.email ?? "").components(separatedBy: "@").first ?? ""
        // Otra tarjeta con este correo y otro id es esta misma persona con una cuenta que ya no
        // existe: pasa a ser esta (mismo sitio, misma contraseña opcional), nunca una segunda.
        let email = Self.mail(user.email ?? "")
        let replaced = Set(accounts.filter { $0.id != id && !email.isEmpty && Self.mail($0.email) == email }.map(\.id))
        var list = Self.unique(accounts.map { a in
            guard replaced.contains(a.id) else { return a }
            var b = a
            b.id = id
            return b
        })
        if let d = defaultId, replaced.contains(d) {
            defaultId = id
            UserDefaults.standard.set(id, forKey: defaultKey)
        }
        let lock = takePendingLock(for: id)
        if let i = list.firstIndex(where: { $0.id == id }) {
            list[i].accessToken = session.accessToken
            list[i].refreshToken = session.refreshToken
            list[i].email = user.email ?? list[i].email
            list[i].expired = false
            if let lock { list[i].requirePassword = lock }
        } else {
            list.append(SavedAccount(
                id: id, email: user.email ?? "", name: name,
                avatar: meta["avatar_url"]?.stringValue, accessToken: session.accessToken,
                refreshToken: session.refreshToken, requirePassword: lock ?? false))
        }
        save(list)
        Task { await syncProfile(id: user.id) }
    }

    /// Nombre y foto de la ficha del perfil, los mismos que en la web.
    private func syncProfile(id: UUID) async {
        struct Row: Decodable { let name: String?; let avatar_url: String? }
        guard let row: Row = try? await Backend.client.from("profiles").select("name, avatar_url")
            .eq("user_id", value: id).single().execute().value else { return }
        var list = accounts
        guard let i = list.firstIndex(where: { $0.id == id.uuidString.lowercased() }) else { return }
        if let n = row.name?.trimmingCharacters(in: .whitespaces), !n.isEmpty { list[i].name = n }
        if let a = row.avatar_url, !a.isEmpty { list[i].avatar = a }
        save(list)
    }

    /// Cuenta que debe abrirse al arrancar (nil si no se ha fijado ninguna).
    var defaultAccount: SavedAccount? {
        guard let id = defaultId else { return nil }
        return accounts.first { $0.id == id }
    }

    /// Fija la cuenta predeterminada; `nil` la quita. Solo cuentas guardadas.
    func setDefault(_ id: String?) {
        guard let id else {
            clearDefault()
            Haptics.selection()
            return
        }
        guard accounts.contains(where: { $0.id == id }) else { return }
        defaultId = id
        UserDefaults.standard.set(id, forKey: defaultKey)
        Haptics.selection()
    }

    private func clearDefault() {
        defaultId = nil
        UserDefaults.standard.removeObject(forKey: defaultKey)
    }

    func forget(_ id: String) {
        save(accounts.filter { $0.id != id })
        // Si era la predeterminada, se olvida también la preferencia.
        if defaultId == id { clearDefault() }
    }

    func setRequirePassword(_ id: String, _ value: Bool) {
        if accounts.contains(where: { $0.id == id }) {
            save(accounts.map { var a = $0; if a.id == id { a.requirePassword = value }; return a })
        } else {
            // La sesión aún no se ha guardado: se aplica en cuanto llegue. Se conservan los
            // pendientes de otras cuentas (antes se sobrescribían).
            var pending = UserDefaults.standard.dictionary(forKey: pendingLockKey) as? [String: Bool] ?? [:]
            pending[id] = value
            UserDefaults.standard.set(pending, forKey: pendingLockKey)
        }
    }

    /// Refresca nombre y/o foto de una cuenta guardada tras editar el perfil o subir la foto:
    /// así la cabecera y «¿Quién entrena?» no siguen mostrando los datos viejos hasta reentrar.
    func updateProfile(id: String, name: String? = nil, avatar: String? = nil) {
        guard accounts.contains(where: { $0.id == id }), name != nil || avatar != nil else { return }
        save(accounts.map { account in
            guard account.id == id else { return account }
            var updated = account
            if let name, !name.isEmpty { updated.name = name }
            if let avatar, !avatar.isEmpty { updated.avatar = avatar }
            return updated
        })
    }

    private func takePendingLock(for id: String) -> Bool? {
        guard let pending = UserDefaults.standard.dictionary(forKey: pendingLockKey) as? [String: Bool], let v = pending[id] else { return nil }
        UserDefaults.standard.removeObject(forKey: pendingLockKey)
        return v
    }

    private func markExpired(_ id: String) {
        save(accounts.map { var a = $0; if a.id == id { a.expired = true }; return a })
    }

    /// Entra en otra cuenta guardada. Sin conexión no se toca nada.
    func switchTo(_ id: String) async -> SwitchResult {
        guard let target = accounts.first(where: { $0.id == id }) else { return .expired }
        if let current = try? await Backend.client.auth.session { remember(current) }
        do {
            let session = try await Backend.client.auth.setSession(accessToken: target.accessToken, refreshToken: target.refreshToken)
            remember(session)
            return .ok
        } catch {
            // La sesión ya guardada vale aunque no haya red: la app puede abrirse con la caché local.
            if Self.isNetworkError(error), !target.requirePassword,
               let cached = try? await Backend.client.auth.session,
               cached.user.id.uuidString.lowercased() == id {
                remember(cached)
                return .ok
            }
            // Solo un fallo real de red es "sin conexión"; cualquier otro rechazo pide volver a entrar.
            if Self.isNetworkError(error) { return .offline }
            // La cuenta se eliminó desde otro sitio: su tarjeta desaparece.
            if String(describing: error).contains("user_not_found") { forget(id); return .gone }
            markExpired(id)
            return .expired
        }
    }

    /// Entra en una cuenta protegida con su contraseña.
    func signIn(_ id: String, password: String) async -> SwitchResult {
        guard let target = accounts.first(where: { $0.id == id }) else { return .expired }
        if let current = try? await Backend.client.auth.session, current.user.id.uuidString.lowercased() != id { remember(current) }
        do {
            let session = try await Backend.client.auth.signIn(email: target.email, password: password)
            remember(session)
            return .ok
        } catch {
            if Self.isNetworkError(error), !target.requirePassword,
               let cached = try? await Backend.client.auth.session,
               cached.user.id.uuidString.lowercased() == id {
                remember(cached)
                return .ok
            }
            if Self.isNetworkError(error) { return .offline }
            return .wrong
        }
    }

    static func isNetworkError(_ error: Error) -> Bool {
        if error is URLError { return true }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain { return true }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError, underlying.domain == NSURLErrorDomain { return true }
        return false
    }
}
