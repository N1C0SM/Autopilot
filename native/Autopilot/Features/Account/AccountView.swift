import SwiftUI
import UserNotifications
import StoreKit
import PhotosUI
import UniformTypeIdentifiers
import Supabase
#if os(iOS)
import UIKit
#endif

/// Última ficha de cada cuenta vista en Ajustes, guardada en el dispositivo para pintar la pantalla
/// al instante. Solo lo que se enseña (sin ids de pago).
private struct CachedProfile: Codable {
    var name: String
    var avatar: String?
    var namePublic: Bool
    var avatarPublic: Bool
    var subTier: String?
    var subStatus: String
    var subEnd: Date?
    var paymentPaid: Bool
    var oneTimePurchase: Bool

    private static func key(_ id: UUID) -> String { "settings-profile.\(id.uuidString.lowercased())" }
    static func load(_ id: UUID) -> CachedProfile? {
        guard let data = UserDefaults.standard.data(forKey: key(id)) else { return nil }
        return try? JSONDecoder().decode(CachedProfile.self, from: data)
    }
    func save(_ id: UUID) {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key(id)) }
    }
    static func forget(_ id: UUID) { UserDefaults.standard.removeObject(forKey: key(id)) }
}

/// Ajustes / Mi cuenta, calcado de `SettingsPanel.tsx`: cabecera con avatar, nombre y correo,
/// y los grupos Perfil, Privacidad, Tus datos, Objetivo, Disponibilidad, Tu forma de entrenar,
/// Cambiar contraseña, Cuentas en este dispositivo, Legal y Sesión.
struct AccountView: View {
    @ObservedObject private var groupChats = GroupChats.shared
    /// Solo esta pantalla de Ajustes, para el recorrido.
    private let only: SettingsPage?
    init(only: SettingsPage? = nil) { self.only = only }
    @Environment(\.tourDemo) private var demo
    @State private var demoFace: AvatarChoice?
    /// Lo que se puede elegir (Admin → Iconos y fotos).
    @State private var look = AppLook.cached
    @EnvironmentObject private var session: SessionModel
    @EnvironmentObject private var accounts: AccountStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var avatar: String?
    @State private var namePublic = false
    @State private var avatarPublic = false
    /// Medallas y rutinas: apagadas hasta que las enciendes. `nil`, el servidor aún no lo tiene.
    @State private var showcase: FriendShowcase.Mine?
    @State private var blocks: [Safety.Blocked] = []
    @State private var age = ""
    @State private var height = ""
    @State private var weight = ""
    @State private var goal = "gain_muscle"
    @State private var days = ""
    @State private var minutes = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var restSeconds = UserDefaults.standard.integer(forKey: "rest-seconds").nonZero ?? 90
    /// Texto de «Personalizado». El teclado numérico de iOS no tiene tecla Intro: `onSubmit` no
    /// llegaba nunca y el descanso personalizado no se guardaba. Ahora se confirma al salir del campo.
    @State private var restText = String(UserDefaults.standard.integer(forKey: "rest-seconds").nonZero ?? 90)
    @FocusState private var restFocused: Bool
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var busy = false
    /// Documento legal abierto dentro de la app (sin salir al navegador).
    @State private var legalDoc: LegalDocKey?
    @State private var confirmingCancel = false
    @State private var plusOpen = false
    @State private var headerPlusOpen = false
    @State private var cancelling = false
    @State private var sports = ""
    @State private var nutritionPrefs = ""
    @State private var allergies = ""
    /// Comida a medio escribir: al guardar también pasa a ser un chip.
    @State private var likesDraft = ""
    @State private var allergiesDraft = ""
    @State private var workoutView = UserDefaults.standard.string(forKey: "workout-mode") ?? "focus"
    @State private var workoutLayout = UserDefaults.standard.string(forKey: "workout-layout") ?? "rows"
    @AppStorage("appearance") private var appearance: String = "dark"
    @AppStorage(HabitReminders.enabledKey) private var trainingReminders = true
    @State private var photo: PhotosPickerItem?
    @State private var avatarBusy = false
    @State private var exportDoc: JSONDoc?
    @State private var confirmDelete = false
    @State private var deletePage = false
    /// Acceso con Google vinculado (Ajustes → Contraseña) y número total de accesos.
    @State private var googleIdentity: UserIdentity?
    @State private var identityCount = 0
    @State private var subTier: String?
    /// Cuenta a la que se está cambiando (spinner) y cuenta que pide contraseña.
    @State private var switching: String?
    @State private var unlocking: SavedAccount?
    @State private var subStatus = ""
    @State private var subEnd: Date?
    @State private var paymentPaid = false
    @State private var oneTimePurchase = false
    @State private var isAdmin = false
    /// Ficha y datos ya cargados del servidor. Sin esto, un fallo de red dejaba los campos vacíos
    /// y «Guardar» podía sobrescribir con vacíos lo que ya había (pérdida de datos).
    @State private var profileLoaded = false
    /// El plan que se enseña viene del servidor o de la última ficha guardada en el dispositivo.
    @State private var planKnown = false
    @State private var onboardingLoaded = false
    /// Sección abierta desde el índice (su propia pantalla).
    @State private var openPage: SettingsPage?
    /// «Amigos», abierta desde tu perfil: la flecha vuelve a él.
    @State private var friendsPage = false
    /// Igual que la web: «training» = Plus; «full», «transform», «personal» = Coach.
    private var tierName: String { ["full", "transform", "personal"].contains(subTier ?? "") ? "Coach" : subTier == "training" ? "Plus" : "Free" }
    /// El plan que tienes de verdad: si el pago ya no está en vigor es Free, aunque la ficha recuerde el nombre de antes.
    private var planName: String { hasPlus ? tierName : "Free" }
    private var paid: Bool { hasPlus }
    private var subActive: Bool { subStatus == "active" || subStatus == "trialing" }
    /// Plus o Coach pagado y en vigor, igual que `hasCoaching` (entitlements.ts). Sin esto,
    /// Ajustes no enseña nada de comida: eso llega con Plus y su propio onboarding.
    private var hasPlus: Bool {
        guard paymentPaid, tierName != "Free" else { return false }
        return oneTimePurchase || (subActive && (subEnd.map { $0 > Date() } ?? true))
    }
    /// Cancelada en este aparato: sigue en vigor hasta `subEnd`, pero ya no se renueva.
    private var cancelledKey: String { "plus-cancelled.\(session.userIdString ?? "")" }
    private var isCancelled: Bool {
        guard let end = subEnd else { return false }
        return abs(UserDefaults.standard.double(forKey: cancelledKey) - end.timeIntervalSince1970) < 60
    }
    private var planStatus: String {
        guard paid else { return "Gratis" }
        guard subActive else { return "Acceso activo (pago único)" }
        guard let end = subEnd?.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_ES"))) else {
            return subStatus == "trialing" ? "Prueba gratuita activa" : "Suscripción activa"
        }
        if isCancelled { return "Cancelada. Lo tienes hasta el \(end)" }
        return subStatus == "trialing" ? "Prueba gratuita hasta el \(end)" : "Se renueva el \(end)"
    }

    private func setRest(_ secs: Int) {
        let v = min(600, max(15, secs))
        restSeconds = v
        restText = String(v)
        UserDefaults.standard.set(v, forKey: "rest-seconds"); Haptics.selection()
    }

    /// Confirma lo escrito en «Personalizado». Si no es un número, vuelve al valor guardado.
    private func commitRest() {
        let trimmed = restText.trimmingCharacters(in: .whitespaces)
        guard let v = Int(trimmed) else { restText = String(restSeconds); return }
        if v == restSeconds { restText = String(restSeconds); return }
        setRest(v)
    }

    /// En Mac el padding horizontal lo pone `RootView` (el `<main>` de la web): aquí 0.
    private var pagePadding: CGFloat {
        #if os(macOS)
        return 0
        #else
        return 16
        #endif
    }

    // Los mismos objetivos que el cuestionario de inicio (antes eran otros y no coincidían).
    private static let goals = [("lose_weight", "Perder grasa"), ("gain_muscle", "Ganar músculo"), ("recomp", "Recomposición"), ("general_health", "Fuerza y salud")]
    private static let rests = [(45, "45 s"), (60, "1 min"), (90, "1,5 min"), (120, "2 min"), (180, "3 min")]

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// iPhone: el subtítulo va bajo el título grande; en iPad/Mac la barra ya lleva su pista.
    private var sizeClassCompact: Bool { sizeClass == .compact }
    #endif

    /// Fila del índice de Ajustes (maqueta de ChatGPT): icono, título, detalle y chevron; abre su pantalla.
    private func hubRow(_ symbol: String, _ title: String, to target: SettingsPage) -> some View {
        hubRow(symbol, title, to: target) { EmptyView() }
    }

    /// La misma fila con algo antes del chevron (la insignia de «Mi plan»).
    private func hubRow<Trailing: View>(_ symbol: String, _ title: String, to target: SettingsPage,
                                        @ViewBuilder trailing: () -> Trailing) -> some View {
        hubRow(symbol, title, trailing: trailing) { openPage = target }
    }

    /// La fila con una acción propia en vez de una pantalla («Ver cómo funciona la app»).
    private func hubRow<Trailing: View>(_ symbol: String, _ title: String, @ViewBuilder trailing: () -> Trailing,
                                        action: @escaping () -> Void) -> some View {
        let accessory = trailing()
        return Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 12) {
                // Icono suelto y fino, sin cajita (igual en la web): la fila respira y manda el texto.
                Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Palette.foreground)
                    .frame(width: 28, height: 30)
                    .accessibilityHidden(true)
                Text(title).font(.apBody).foregroundStyle(Palette.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                accessory
                DisclosureChevron()
                    .foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Índice agrupado de Ajustes, como `SettingsPanel.tsx`: arriba tu cuenta y, debajo, grupos sin título; cada fila abre su pantalla.
    @ViewBuilder private var hub: some View {
        GreetingHeader(.settings)
        accountCard
        group("Tu entreno") {
            hubRow("target", "Tus datos y objetivo", to: .datos)
            hubRow("dumbbell", "Tu forma de entrenar", to: .entreno)
        }
        group("La app") {
            hubRow("moon", "Apariencia", to: .apariencia)
            // Quien administra las lee en el panel; no se las manda a sí mismo.
            if !session.isAdminAccount { hubRow("bubble.left", "Sugerencias", to: .sugerencias) }
        }
        group("Cuenta y privacidad") {
            hubRow("key", "Contraseña", to: .contrasena)
            hubRow("person.2", "Cuentas en este dispositivo", to: .cuentas)
            hubRow("checkmark.shield", "Privacidad y mis datos", to: .privacidad)
            hubRow("doc.text", "Legal", to: .legal)
        }
    }

    /// Tu cuenta, como la primera fila de Ajustes de iOS: foto, nombre y correo; abre «Perfil».
    private var accountCard: some View {
        VStack(spacing: 14) {
            Button { Haptics.tap(); openPage = .perfil } label: {
                HStack(spacing: 14) {
                    AvatarView(name: name.isEmpty ? "?" : name, url: avatar, size: 54)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name.isEmpty ? "Tu perfil" : name).font(.apTitle3).foregroundStyle(Palette.foreground).rowLine()
                        Text(session.session?.user.email ?? "").font(.apSubhead).foregroundStyle(Palette.muted)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                    DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
                }
                .padding(16)
                .surface(Radius.card)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Abre tu perfil")
            if groupChats.unread > 0 { unreadRow }
            if planKnown { plusBanner }
        }
    }

    /// Solo mientras te espera algo que leer: abre el chat directamente.
    private var unreadRow: some View {
        Button {
            Haptics.tap()
            groupChats.pending = groupChats.all?.first { $0.unread > 0 }?.group_id
            openPage = .amigos
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(groupChats.unreadTitle).font(.apHeadline).foregroundStyle(Palette.foreground).rowLine()
                    Text(groupChats.unreadText).font(.apSubhead).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                Circle().fill(Palette.brandGold).frame(width: 10, height: 10).accessibilityHidden(true)
                DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
            }
            .padding(16).surface(Radius.card).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Lo único de la suscripción en el índice: sin plan de pago, Plus; con él, tu plan, que se gestiona dentro.
    private var plusBanner: some View {
        Button { Haptics.tap(); if paid { openPage = .plan } else { headerPlusOpen = true } } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(paid ? "Autopilot \(planName)" : "Pásate a Plus").font(.apHeadline).foregroundStyle(Palette.foreground)
                    Text(paid ? "Gestiona tu suscripción" : "Comidas y escáner completo, 7 días gratis").font(.apSubhead).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
            }
            .padding(16)
            .surface(Radius.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $headerPlusOpen) { PlusView() }
    }

    @State private var savedName = ""
    @State private var savedData: [String] = []

    // MARK: Secciones (cada fila del índice abre la suya en su propia pantalla)

    @ViewBuilder private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Modo de apariencia").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                ForEach([("light", "Claro", "sun.max"), ("dark", "Oscuro", "moon"), ("system", "Sistema", "iphone")], id: \.0) { mode in
                    let on = appearance == mode.0
                    Button { appearance = mode.0; Haptics.selection() } label: {
                        VStack(spacing: 8) {
                            Image(systemName: mode.2).font(.system(size: 22)).foregroundStyle(Palette.foreground)
                            Text(mode.1).font(.apSubhead.weight(on ? .semibold : .regular)).foregroundStyle(Palette.foreground)
                        }
                        .frame(maxWidth: .infinity, minHeight: 84)
                        .surface(Radius.tile)
                        .overlay(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                            .strokeBorder(on ? Palette.foreground : .clear, lineWidth: 2.5))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Text("Sistema cambia con tu dispositivo.").font(.apFootnote).foregroundStyle(Palette.muted)
            #if os(iOS)
            if UIApplication.shared.supportsAlternateIcons { appIconPicker.padding(.top, 18) }
            #endif
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Modo de color")
    }

    #if os(iOS)
    /// El icono con el que se gana, si aún no es tuyo. El de siempre, el que ponga Admin y el que ya llevas no se bloquean.
    private func locked(_ choice: AppIconOption) -> HabitRules.Achievement? {
        guard !demo, choice.id != look.icon, choice.appIcon != nil, choice.appIcon != appIcon else { return nil }
        return lockedGoal(.icon, choice.id)
    }

    /// El icono de la app en la pantalla de inicio: el AP para todos; los demás se ganan con logros (iOS avisa del cambio él solo).
    private var appIconPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Icono de la app").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 16) {
                ForEach(look.icons_all.filter { $0.installed && !look.icons_off.contains($0.id) || appIcon == $0.appIcon }) { choice in
                    let on = appIcon == choice.appIcon, goal = locked(choice)
                    Button {
                        if let goal { Haptics.warning(); iconGoal = goal; return }
                        Haptics.selection()
                        Task {
                            do { try await UIApplication.shared.setAlternateIconName(choice.appIcon); appIcon = choice.appIcon; AppLook.chosenByUser() }
                            catch { Haptics.error(); show("No se pudo cambiar el icono") }
                        }
                    } label: {
                        VStack(spacing: 8) {
                            AppIconImage(option: choice, size: 60)
                                .opacity(goal == nil ? 1 : 0.35)
                                .overlay { if goal != nil { Image(systemName: "lock.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.foreground) } }
                                .padding(4)
                                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Palette.foreground : .clear, lineWidth: 2.5))
                            Text(choice.title).font(.apFootnote.weight(on ? .semibold : .regular)).foregroundStyle(Palette.foreground).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.pressableCard(scale: 0.9))
                    // Sin `disabled`: apagaba justo el icono elegido.
                    .allowsHitTesting(!on)
                    .tourTarget(demo ? "icon-\(choice.id)" : nil)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityHint(goal.map { "Bloqueado. Se gana con \($0.title)" } ?? "")
                }
            }
            .padding(12).surface(Radius.card)
            Text(iconGoal.map(Reward.goalLine) ?? "Se ganan con tus logros. Toca uno para ver cuál.")
                .font(.apFootnote).foregroundStyle(iconGoal == nil ? Palette.muted : Palette.foreground).padding(.horizontal, 16).fixedSize(horizontal: false, vertical: true)
                .animation(.smooth(duration: 0.25), value: iconGoal)
        }
    }
    @State private var iconGoal: HabitRules.Achievement?
    @State private var faceGoal: HabitRules.Achievement?
    /// El logro que falta para algo; `nil` si es de todos o ya lo tienes.
    private func lockedGoal(_ kind: Reward.Kind, _ id: String) -> HabitRules.Achievement? {
        guard let goal = Reward.goal(kind, id), let user = session.userIdString, !AchievementStore.owned(user).contains(goal.id) else { return nil }
        return goal
    }
    @State private var appIcon = UIApplication.shared.alternateIconName
    #endif

    /// Lo escrito en «Tus datos», para saber si hay algo que guardar.
    private var dataKey: [String] { [age, height, weight, days, minutes, goal, nutritionPrefs, allergies, likesDraft, allergiesDraft] }

    /// Foto grande y centrada, como la cuenta de Apple en Ajustes.
    private var profileHero: some View {
        VStack(spacing: 10) {
            PhotosPicker(selection: $photo, matching: .images) {
                VStack(spacing: 10) {
                    if let demoFace {
                        Image(demoFace.image).resizable().scaledToFill().frame(width: 84, height: 84).clipShape(Circle())
                    } else {
                        AvatarView(name: name.isEmpty ? "?" : name, url: avatar, size: 84)
                    }
                    Text("Cambiar foto").font(.apSubhead.weight(.medium)).foregroundStyle(Palette.gold)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cambiar foto de perfil")
            avatarChoices.padding(.top, 8)
            if let faceGoal { Text(Reward.goalLine(faceGoal)).font(.apFootnote).foregroundStyle(Palette.muted).multilineTextAlignment(.center).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity)
    }

    /// Sin foto propia, o por gusto: el icono de Autopilot, la pantera, la tortuga o las dos.
    private var avatarChoices: some View {
        FlowRow(spacing: 6) {
            // La tuya, la primera: abre tus fotos.
            PhotosPicker(selection: $photo, matching: .images) {
                Image(systemName: "photo.badge.plus").font(.system(size: 21, weight: .semibold)).foregroundStyle(Palette.foreground)
                    .frame(width: 56, height: 56).background(Circle().fill(Palette.secondary)).padding(4)
            }
            .buttonStyle(.pressableCard(scale: 0.88))
            .disabled(avatarBusy)
            .accessibilityLabel("Añadir tu propia foto")
            ForEach(AvatarChoice.allCases.filter { !look.faces_off.contains($0.rawValue) }) { choice in
                let on = demoFace.map { $0 == choice } ?? (AvatarChoice.of(avatar) == choice)
                let goal = on || demo ? nil : lockedGoal(.face, choice.rawValue)
                Button {
                    if let goal { Haptics.warning(); faceGoal = goal; return }
                    guard !avatarBusy, let jpg = PlatformImage(named: choice.image)?.jpegData(maxSide: 512) else { return }
                    Haptics.selection()
                    Task { await saveAvatar(jpg, choice: choice) }
                } label: {
                    Image(choice.image).resizable().scaledToFill().frame(width: 56, height: 56).clipShape(Circle())
                        .opacity(goal == nil ? 1 : 0.35)
                        .overlay { if goal != nil { Image(systemName: "lock.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.foreground) } }
                        .padding(4).overlay(Circle().strokeBorder(on ? Palette.foreground : .clear, lineWidth: 2.5))
                        .scaleEffect(on ? 1.06 : 1)
                }
                .buttonStyle(.pressableCard(scale: 0.88))
                .tourTarget(demo ? "face-\(choice.rawValue)" : nil)
                .accessibilityLabel(goal.map { "\(choice.title), bloqueada. \(Reward.goalLine($0))" } ?? "Usar como foto: \(choice.title)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            // Las que pone el admin en Iconos y fotos.
            ForEach(Array(look.faces.enumerated()), id: \.element) { index, url in
                let on = avatar == url
                Button {
                    guard !avatarBusy, let id = session.userId else { return }
                    Haptics.selection()
                    Task {
                        avatarBusy = true; defer { avatarBusy = false }
                        do { try await setProfilePhoto(url, id: id) } catch { Haptics.error(); show("No se pudo cambiar la foto") }
                    }
                } label: {
                    AvatarView(name: "", url: url, size: 56)
                        .padding(4).overlay(Circle().strokeBorder(on ? Palette.foreground : .clear, lineWidth: 2.5))
                        .scaleEffect(on ? 1.06 : 1)
                }
                .buttonStyle(.pressableCard(scale: 0.88))
                .accessibilityLabel("Usar como foto: la \(index + 1) de Autopilot")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .opacity(avatarBusy ? 0.5 : 1)
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: avatar)
    }

    @ViewBuilder private var profileSection: some View {
                if isAdmin { header } else { profileHero }
                group("") {
                    fieldRow("Nombre") {
                        TextField("Tu nombre", text: $name).textFieldStyle(.plain).multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .textInputAutocapitalization(.words)
                            #endif
                    }
                    fieldRow("Correo") {
                        Text(session.session?.user.email ?? "").foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle)
                    }
                }
                // En iPhone, iPad y Mac se guarda desde la barra; el admin, que lo ve todo seguido, aquí.
                if isAdmin {
                    Button { Task { await saveProfile() } } label: { Text("Guardar cambios") }
                        .buttonStyle(.pill).disabled(busy)
                }

                // Tus amigos y tu nombre de usuario, en tu perfil.
                if session.role == .user { FriendsCard { friendsPage = true } }

    }

    @ViewBuilder private var dataSection: some View {

                group("Tus datos") {
                    fieldRow("Edad") { numberField($age) }
                    fieldRow("Altura (cm)") { numberField($height) }
                    fieldRow("Peso (kg)") { numberField($weight) }
                }

                group("Objetivo") {
                    ForEach(Self.goals, id: \.0) { value, label in
                        Button { goal = value; Haptics.selection() } label: {
                            HStack {
                                Text(label).font(.apBody)
                                Spacer()
                                Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.gold).opacity(goal == value ? 1 : 0).accessibilityHidden(true)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(label)
                        .accessibilityAddTraits(goal == value ? .isSelected : [])
                    }
                }

                group("Disponibilidad") {
                    fieldRow("Días/semana") { numberField($days) }
                    fieldRow("Minutos/sesión") { numberField($minutes) }
                }
                // Deportes (calendario) es avanzado: fuera de Ajustes. Lo de comida, solo con Plus.
                if hasPlus {
                group("Lo que te gusta", footer: FoodPrefs.likesNote) {
                    FoodPicker(options: FoodPrefs.likes, placeholder: FoodPrefs.likesPlaceholder, draft: $likesDraft,
                               items: Binding(get: { FoodPrefs.readLikes(nutritionPrefs) },
                                              set: { nutritionPrefs = FoodPrefs.writeLikes(nutritionPrefs, $0) }))
                        .padding(.vertical, 14)
                }
                group("Alergias") {
                    FoodPicker(options: [], placeholder: FoodPrefs.allergiesPlaceholder, draft: $allergiesDraft,
                               items: Binding(get: { FoodPrefs.readAllergies(allergies, nutritionPrefs) }, set: { allergies = $0.joined(separator: ", ") }))
                        .padding(.vertical, 14)
                }
                }

    }

    @ViewBuilder private var trainingSection: some View {

                group("", footer: "El descanso empieza solo al marcar una serie.") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Vista del entrenamiento").font(.apBody)
                        SegmentedPill(options: ["Lista vertical", "Ejercicio a ejercicio"], selection: Binding(
                            get: { workoutView == "focus" ? 1 : 0 },
                            set: { workoutView = $0 == 1 ? "focus" : "list"; UserDefaults.standard.set(workoutView, forKey: "workout-mode") }))
                    }
                    .padding(.vertical, 6)
                    #if os(macOS)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Disposición de los ejercicios").font(.apBody)
                        SegmentedPill(options: ["En filas", "En columnas"], selection: Binding(
                            get: { workoutLayout == "columns" ? 1 : 0 },
                            set: { workoutLayout = $0 == 1 ? "columns" : "rows"; UserDefaults.standard.set(workoutLayout, forKey: "workout-layout") }))
                    }
                    .padding(.vertical, 6)
                    #endif
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Descanso entre series").font(.apBody)
                        SegmentedPill(options: Self.rests.map(\.1), selection: Binding(
                            get: { Self.rests.firstIndex { $0.0 == restSeconds } ?? -1 },
                            set: { setRest(Self.rests[$0].0) }))
                    }
                    .padding(.vertical, 6)
                    fieldRow("Personalizado") {
                        TextField("90", text: $restText)
                            .multilineTextAlignment(.trailing).textFieldStyle(.plain)
                            .frame(width: 64)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .focused($restFocused)
                            .onSubmit { commitRest(); restFocused = false }
                            // Al cerrar el teclado (o tocar otro campo) se confirma y se persiste.
                            .onChange(of: restFocused) { _, focused in if !focused { commitRest() } }
                            .accessibilityLabel("Descanso personalizado, en segundos")
                        Text("segundos").foregroundStyle(Palette.muted).lineLimit(1)
                            .accessibilityHidden(true)
                    }
                }
                group(RestAlarm.header, footer: RestAlarm.footer) { RestSoundRows(locked: { lockedGoal(.sound, $0) }) }
                #if os(iOS)
                #endif

    }

    /// Notificaciones, dentro de Privacidad: si las recibes o no y las últimas.
    private var noticesSection: some View {
        group("Notificaciones") {
            #if os(iOS)
            toggleRow("Recibir notificaciones", "Tus entrenos, tu descanso, tu racha y cómo va tu semana. Una al día, como mucho.",
                      Binding(get: { trainingReminders }, set: { setTrainingReminders($0) }))
            if noticesBlocked {
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Text("Activarlas en los Ajustes del iPhone").font(.apBody).foregroundStyle(Palette.foreground)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            #endif
            NoticesRow()
        }
    }

    /// Al final de Ajustes, encima de «Cerrar sesión», y solo en una cuenta admin que está entrenando: el panel, probar un aviso y el recorrido.
    @ViewBuilder private var adminSection: some View {
        if session.isAdminAccount, session.role == .user {
            group("Administración") {
                hubRow("slider.horizontal.3", "Administrar la app", trailing: { EmptyView() }) { session.setTraining(false) }
                #if os(iOS)
                hubRow("bell.badge", "Enviar una notificación de prueba", trailing: { EmptyView() }) {
                    Task {
                        let sent = await HabitReminders.sendTest(userId: session.userId)
                        noticesBlocked = !sent
                        show(sent ? "Enviada: bloquea el iPhone, llega en 5 segundos" : "El iPhone no deja salir las notificaciones de Autopilot")
                    }
                }
                #endif
                hubRow("medal", "Probar las medallas", trailing: { EmptyView() }) { testingMedals = true }
                hubRow("photo.on.rectangle", "Ver cómo funciona la app", trailing: { EmptyView() }) { AppTourState.shared.show() }
            }
            .sheet(isPresented: $testingMedals) { MedalTester() }
        }
    }
    @State private var noticesBlocked = false
    @State private var testingMedals = false

    #if os(iOS)
    /// Encender pide el permiso si falta; si está denegado, se queda apagado y se dice dónde darlo.
    private func setTrainingReminders(_ on: Bool) {
        Haptics.selection()
        trainingReminders = on
        guard on else { HabitReminders.clear(); return }
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            if granted { await HabitReminders.welcome() } else {
                trainingReminders = false
                noticesBlocked = true
                show("Activa las notificaciones de Autopilot en los Ajustes del iPhone")
            }
        }
    }
    #endif

    @ViewBuilder private var passwordSection: some View {
                group("") {
                    fieldRow("Nueva") { SecureField("Mínimo 6 caracteres", text: $newPassword).multilineTextAlignment(.trailing).textFieldStyle(.plain) }
                    fieldRow("Confirmar") { SecureField("Repite la contraseña", text: $confirmPassword).multilineTextAlignment(.trailing).textFieldStyle(.plain) }
                    actionRow("Cambiar contraseña", disabled: newPassword.count < 6 || newPassword != confirmPassword) { await changePassword() }
                }
                if googleIdentity != nil {
                    group("Cuentas vinculadas", footer: "Desconectar quita ese acceso; sigues entrando con tu correo y contraseña.") {
                        actionRow("Desconectar de Google", primary: false) { await unlinkGoogle() }
                    }
                }
                Color.clear.frame(height: 0).task { await loadIdentities() }

    }

    private func loadIdentities() async {
        guard let ids = try? await Backend.client.auth.userIdentities() else { return }
        identityCount = ids.count
        googleIdentity = ids.first { $0.provider == "google" }
    }

    private func unlinkGoogle() async {
        guard let identity = googleIdentity else { return }
        // Nunca dejar la cuenta sin acceso (misma regla que `canUnlink` en la web).
        guard identityCount > 1 else { Haptics.error(); show("Crea una contraseña antes de desconectar Google"); return }
        do {
            try await Backend.client.auth.unlinkIdentity(identity)
            await loadIdentities()
            Haptics.success(); show("Google desconectado")
        } catch { Haptics.error(); show("No se pudo desconectar Google") }
    }

    @ViewBuilder private var planSection: some View {
                if !isAdmin, planKnown {
                    // Hasta tener la ficha (o la última guardada) no se enseña el plan: «Free» por defecto mentiría a quien paga.
                    if paid {
                        planCard("Plan \(planName)", status: planStatus, perks: PlusPerks.all, current: true) {
                            if subActive, !isCancelled { cancelButton }
                        }
                        group("") {
                            Button { Haptics.tap(); NutritionAccess.shared.welcome = true } label: {
                                HStack {
                                    Text("Ver lo que has desbloqueado").font(.apBody).foregroundStyle(Palette.foreground)
                                    Spacer()
                                    DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.7)).accessibilityHidden(true)
                                }
                                .frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        planCard("Plan Free", status: "Lo que conservas si cancelas", perks: PlusPerks.free, current: false) {}
                    } else {
                        planCard("Plan Free", status: planStatus, perks: PlusPerks.free, current: true) {}
                        planCard("Plan Plus", status: "7 días gratis, después 14,99 € al mes", perks: PlusPerks.all, current: false) {
                            Button { Haptics.tap(); plusOpen = true } label: { Text("Probar Plus 7 días gratis") }
                                .buttonStyle(.pill)
                                .sheet(isPresented: $plusOpen) { PlusView() }
                        }
                    }
                }

    }

    /// Un plan de «Mi plan» (`PlanCard` en la web): nombre, estado, qué incluye y, si es el tuyo, «Tu plan».
    private func planCard<Actions: View>(_ title: String, status: String, perks: [String], current: Bool,
                                         @ViewBuilder actions: () -> Actions) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.heading(24, relativeTo: .title2)).foregroundStyle(Palette.foreground).accessibilityAddTraits(.isHeader)
                    Text(status).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if current {
                    Text("Tu plan").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.background)
                        .padding(.horizontal, 12).padding(.vertical, 6).background(Palette.foreground, in: Capsule())
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(perks, id: \.self) { perk in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                            .foregroundStyle(current ? Palette.gold : Palette.muted).accessibilityHidden(true)
                        Text(perk).font(.apBody).foregroundStyle(Palette.foreground).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            actions()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
    }

    /// Se cancela aquí mismo (como pide Apple): sin portales externos ni correos.
    private var cancelButton: some View {
        VStack(spacing: 8) {
            Button { Haptics.warning(); confirmingCancel = true } label: { Text(cancelling ? "Cancelando…" : "Cancelar suscripción") }
                .buttonStyle(.pillDestructive).disabled(cancelling)
            Text("Mantienes el acceso hasta el final del periodo que ya has pagado y no se te volverá a cobrar.")
                .font(.apFootnote).foregroundStyle(Palette.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .sheet(isPresented: $confirmingCancel) {
            CancelPlusSheet { reason, message in Task { await cancelSubscription(reason: reason, message: message) } }
        }
    }

    @ViewBuilder private var privacySection: some View {
                noticesSection
                group("Lo que ven tus amigos") {
                    toggleRow("Nombre visible para tus amigos", "Si está apagado, ven tu inicial.", namePublicBinding)
                    toggleRow("Foto visible para tus amigos", "Si está apagado, ven tu inicial.", avatarPublicBinding)
                    if showcase != nil {
                        toggleRow("Medallas visibles para tus amigos", "Las ven al tocar tu nombre.", showcaseBinding(\.medals_public))
                        toggleRow("Rutinas visibles para tus amigos", "Pueden verlas y guardárselas, sin tus kilos.", showcaseBinding(\.routines_public))
                        if showcase?.workouts_public != nil {
                            toggleRow("Avisar a tus grupos cuando entrenas", "Solo dice qué sesión has hecho. Nunca tus kilos.", showcaseBinding(\.postsWorkouts))
                        }
                    }
                }
                .task(id: session.userIdString) { showcase = await FriendShowcase.mine(); blocks = await Safety.blocks() }
                if !blocks.isEmpty {
                    group("Personas bloqueadas", footer: "No os veis en los grupos ni pueden pedirte amistad.") {
                        ForEach(blocks) { person in
                            HStack {
                                Text(person.name).font(.apBody).rowLine()
                                Spacer()
                                Button("Desbloquear") { unblock(person) }.font(.apSubhead.weight(.semibold)).buttonStyle(.plain).frame(minHeight: 44)
                                    .accessibilityLabel("Desbloquear a \(person.name)")
                            }
                            .padding(.horizontal, 16).frame(minHeight: 52)
                        }
                    }
                }
                group("Tus datos", footer: "Conforme al RGPD tienes derecho a acceder, portar y eliminar tus datos en cualquier momento.") {
                    // Misma fila que el resto de Ajustes (rediseño 12-2026): título, pista y flecha.
                    Button { Task { await exportData() } } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(busy ? "Generando…" : "Exportar mis datos").font(.apBody).foregroundStyle(Palette.foreground)
                                Text("Un archivo con todo lo que guardamos de ti.").font(.apFootnote).foregroundStyle(Palette.muted)
                            }
                            Spacer()
                            if busy { BrandLoader(size: 16) } else {
                                DisclosureChevron()
                                    .foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
                            }
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(busy)
                    Button { Haptics.selection(); legalDoc = LegalDocKey(id: "privacidad") } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Ver Política de Privacidad").font(.apBody).foregroundStyle(Palette.foreground)
                                Text("Qué datos tratamos y con qué base legal.").font(.apFootnote).foregroundStyle(Palette.muted)
                            }
                            Spacer()
                            DisclosureChevron()
                                .foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

    }

    @ViewBuilder private var legalSection: some View {

                group("", footer: "La IA prepara tu plan y analiza tus escáneres; tú decides qué haces con ello. No sustituye el consejo de un médico.") {
                    linkRow("Términos", "https://autopilotplan.com/legal/terminos")
                    linkRow("Cookies", "https://autopilotplan.com/legal/cookies")
                    linkRow("Aviso médico", "https://autopilotplan.com/legal/disclaimer-medico")
                    linkRow("Aviso legal", "https://autopilotplan.com/legal/aviso-legal")
                }

    }

    @ViewBuilder private var accountsSection: some View {
                group("Cuentas guardadas", footer: "Cambia de cuenta sin cerrar sesión, como los usuarios de un Mac. «Abrir siempre con» decide qué cuenta se abre al entrar en la app.") {
                    fieldRow("Abrir siempre con") {
                        Menu {
                            Button {
                                accounts.setDefault(nil)
                            } label: {
                                if accounts.defaultId == nil {
                                    Label("Preguntar al abrir", systemImage: "checkmark")
                                } else {
                                    Text("Preguntar al abrir")
                                }
                            }
                            Divider()
                            ForEach(accounts.accounts) { a in
                                Button {
                                    accounts.setDefault(a.id)
                                } label: {
                                    if a.id == accounts.defaultId {
                                        Label(defaultMenuTitle(a), systemImage: "checkmark")
                                    } else {
                                        Text(defaultMenuTitle(a))
                                    }
                                }
                                .disabled(a.requirePassword || a.expired)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(defaultSelectionLabel)
                                    .font(.apBody)
                                    .foregroundStyle(accounts.defaultAccount == nil ? Palette.muted : Palette.gold)
                                    .lineLimit(1).minimumScaleFactor(0.75)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.inter(.caption).weight(.semibold)).foregroundStyle(Palette.muted)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .menuStyle(.button).buttonStyle(.plain)
                        .accessibilityLabel("Abrir siempre con")
                        .accessibilityValue(defaultSelectionLabel)
                    }
                    ForEach(accounts.accounts) { a in
                        HStack(spacing: 12) {
                            // El toque de la fila se expone como botón: antes era un
                            // `onTapGesture` invisible para VoiceOver. «Quitar» va aparte para
                            // que siga siendo un botón real.
                            if a.id == session.userIdString {
                                accountIdentity(a)
                                    .accessibilityElement(children: .combine)
                                    .accessibilityLabel("\(a.name), \(a.email), cuenta actual")
                            } else {
                                Button {
                                    Haptics.tap()
                                    Task { await switchToAccount(a) }
                                } label: { accountIdentity(a) }
                                    .buttonStyle(PressableCardStyle(scale: 0.99))
                                    .disabled(switching != nil)
                                    .overlay(alignment: .trailing) {
                                        if switching == a.id {
                                            BrandLoader(color: Palette.gold).padding(.trailing, 6)
                                                .accessibilityLabel("Cambiando de cuenta")
                                        }
                                    }
                                    .accessibilityLabel("\(a.name), \(a.expired ? "vuelve a entrar" : a.email)\(a.id == accounts.defaultId ? ", cuenta predeterminada" : "")")
                                    .accessibilityHint("Abre esta cuenta")
                                Button("Quitar") { Haptics.warning(); accounts.forget(a.id) }
                                    .font(.apSubhead).foregroundStyle(Palette.muted).buttonStyle(.plain)
                                    .frame(minHeight: 44)
                                    .accessibilityLabel("Quitar \(a.name) de este dispositivo")
                            }
                        }
                        .contextMenu {
                            if a.id == accounts.defaultId {
                                Button("Ya no abrir con esta cuenta") { accounts.setDefault(nil) }
                            } else {
                                Button("Abrir siempre con esta cuenta") { accounts.setDefault(a.id) }
                                    .disabled(a.requirePassword || a.expired)
                            }
                            if a.id != session.userIdString {
                                Divider()
                                // Cambiar directamente también desde el menú de mantener pulsado.
                                Button {
                                    Haptics.tap()
                                    Task { await switchToAccount(a) }
                                } label: {
                                    Label("Cambiar a esta cuenta", systemImage: "arrow.left.arrow.right")
                                }
                                Button("Quitar de este dispositivo", role: .destructive) { Haptics.warning(); accounts.forget(a.id) }
                            }
                        }
                    }
                    Button { session.addAnotherAccount() } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "plus").font(.system(size: 16, weight: .semibold))
                                .frame(width: 44, height: 44).accessibilityHidden(true)
                            Text("Añadir otra cuenta").font(.apHeadline)
                            Spacer()
                        }
                        .foregroundStyle(Palette.gold)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Inicia sesión con otra cuenta sin cerrar la actual")
                }

    }

    /// Cerrar sesión y eliminar cuenta: al final del índice, como en Ajustes de iOS.
    @ViewBuilder private var sessionSection: some View {
        group("") {
            Button { Task { await session.signOut() } } label: {
                Text("Cerrar sesión").font(.apBody).foregroundStyle(Palette.destructive)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { Haptics.tap(); deletePage = true } label: {
                HStack {
                    Text("Eliminar cuenta").font(.apBody).foregroundStyle(Palette.foreground)
                    Spacer()
                    DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Abre la pantalla para eliminar tu cuenta")
        }
        .navigationDestination(isPresented: $deletePage) { deleteAccountPage }
    }

    /// «Eliminar cuenta» (ref. 11 · 8): qué se borra, el botón rojo con confirmación y «Cerrar sesión».
    private var deleteAccountPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                pageHero("trash", "Eliminar tu cuenta", "Esta acción es permanente y no se podrá deshacer.", destructive: true)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Qué se eliminará").font(.apHeadline)
                    ForEach(["Tu perfil y configuración.", "Todos tus entrenos, progreso y récords.", "Tu histórico de nutrición.",
                             "Tus escáneres y fotografías.", "La información de tu suscripción."], id: \.self) { item in
                        HStack(spacing: 10) {
                            Image(systemName: "minus").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
                            Text(item).font(.apSubhead)
                        }
                    }
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
                Button { Haptics.warning(); confirmDelete = true } label: {
                    Label("Eliminar cuenta", systemImage: "trash")
                }
                .buttonStyle(PillButtonStyle(kind: .destructive))
                .confirmationDialog("¿Eliminar tu cuenta?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Eliminar cuenta", role: .destructive) { Task { await deleteAccount() } }
                    Button("Cancelar", role: .cancel) {}
                } message: {
                    Text("Se borrarán tu cuenta y todos tus datos de forma permanente. No se puede deshacer.")
                }
                Button { Task { await session.signOut() } } label: {
                    Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .buttonStyle(.pillSecondary)
            }
            .padding(.horizontal, pagePadding).padding(.top, 8).padding(.bottom, 24)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .screenBackground()
        .navigationTitle("Eliminar cuenta")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    /// Contenido de una pantalla de Ajustes.
    @ViewBuilder private func sections(_ page: SettingsPage) -> some View {
        switch page {
        case .perfil: profileSection
        case .amigos: FriendsSection()
        case .datos: dataSection
        case .plan: planSection
        case .entreno: trainingSection
        case .apariencia: appearanceSection
        case .sugerencias: FeedbackForm()
        case .contrasena: passwordSection
        case .privacidad: privacySection
        case .legal: legalSection
        case .cuentas: accountsSection
        }
    }

    /// «Perfil» abre «Amigos» encima. Solo él lleva ese destino: si cada página lo llevase, se crearían unas a otras sin fin.
    @ViewBuilder private func page(_ page: SettingsPage) -> some View {
        if page == .perfil {
            pageContent(page).navigationDestination(isPresented: $friendsPage) { pageContent(.amigos) }
        } else { pageContent(page) }
    }

    /// Pantalla de una sección: su contenido con el mismo lienzo, aviso y teclado que el índice.
    private func pageContent(_ page: SettingsPage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                sections(page)
            }
                .padding(.horizontal, pagePadding).padding(.top, 8).padding(.bottom, 16)
                // En el iPad y el Mac, la misma columna centrada de 680 que la web ancha.
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity)
                .tourScroll()
        }
        .screenBackground()
        .navigationTitle(page.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") { commitRest(); restFocused = false; dismissKeyboard() }
            }
        }
        #endif
        .toolbar {
            // Guardar va en la barra, como al editar un contacto: apagado hasta que cambias algo.
            if page == .perfil || page == .datos {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        dismissKeyboard()
                        Task { if page == .perfil { await saveProfile() } else { await saveData() } }
                    }
                    .disabled(busy || (page == .perfil ? !profileLoaded || name == savedName : !onboardingLoaded || dataKey == savedData))
                }
            }
        }
        .overlay(alignment: .top) { toastView }
    }

    @ViewBuilder private var toastView: some View {
        if let toast {
            Text(toast).font(.apSubhead.weight(.semibold)).padding(.horizontal, 16).padding(.vertical, 10)
                .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous)).padding(.top, 8)
                // Con «Reducir movimiento» el aviso entra con un fundido, sin deslizarse.
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .accessibilityAddTraits(.isStaticText)
        }
    }


    var body: some View {
        if let only {
            page(only)
                .task { await load() }
                .task { if let fresh = await AppLook.load() { look = fresh } }
                .onTourTap(demo) { tap in
                    withAnimation(.snappy) {
                        if tap.hasPrefix("face-") { demoFace = AvatarChoice(rawValue: String(tap.dropFirst(5))) }
                        #if os(iOS)
                        if tap.hasPrefix("icon-") { appIcon = AppIconChoice(rawValue: String(tap.dropFirst(5)))?.appIcon }
                        #endif
                    }
                }
        } else { fullAccount }
    }

    private var fullAccount: some View {
        ScrollViewReader { proxy in
            accountContent
                // Re-tocar Ajustes en la barra: como iOS, vuelve a la raíz (si hay una página abierta)
                // y arriba del todo.
                .onReceive(NotificationCenter.default.publisher(for: .tabReselected)) { note in
                    guard note.object as? AppSection == .settings else { return }
                    if openPage != nil || deletePage {
                        withAnimation(reduceMotion ? nil : .snappy) { openPage = nil; deletePage = false }
                    } else {
                        withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo("ap-top", anchor: .top) }
                    }
                }
        }
    }

    /// Ajustes dentro del `ScrollViewReader` de su pestaña.
    private var accountContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if isAdmin {
                    // El admin no tiene índice: todo seguido, como hasta ahora.
                    profileSection
                    trainingSection
                    passwordSection
                    privacySection
                    legalSection
                    accountsSection
                } else {
                    // Solo el índice (perfil arriba y una fila por sección): cada fila abre su
                    // pantalla. Antes debajo del índice seguían todas las secciones de antes.
                    hub
                }
                adminSection
                sessionSection
            }
            .padding(.horizontal, pagePadding).padding(.top, 8).padding(.bottom, 16)
            // Columna centrada de 680 en el iPad y el Mac, como Ajustes en la web ancha (`max-w-[680px]`).
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
            // Ancla para re-tocar Ajustes: arriba del todo, como la pestaña de iOS.
            .id("ap-top")
        }
        .screenBackground()
        .sheet(item: $legalDoc) { key in LegalDocView(key: key.id) }
        .navigationDestination(item: $openPage) { page($0) }
        .onChange(of: openPage) { friendsPage = false }
        // Otra pantalla pidió una página concreta (Nutrición → «Tus datos y objetivo»): se abre directa.
        .onAppear { if let target = SettingsPage.pending { SettingsPage.pending = nil; openPage = target } }
        .onReceive(NotificationCenter.default.publisher(for: .openSettingsPage)) { _ in
            if let target = SettingsPage.pending { SettingsPage.pending = nil; openPage = target }
        }
        // Gesto nativo: tirar hacia abajo vuelve a pedir la ficha y los datos sin vaciar la pantalla.
        .refreshable { await load(clear: false) }
        #if os(iOS)
        // El teclado numérico no tiene tecla para cerrarse: sin «Listo» el descanso
        // personalizado no se llegaba a confirmar nunca.
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") { commitRest(); restFocused = false; dismissKeyboard() }
            }
        }
        #endif
        .overlay(alignment: .top) { toastView }
        .apAnimation(.easeOut(duration: 0.2), value: toast, reduceMotion: reduceMotion)
        // Con `id` se recarga al cambiar de cuenta: la pantalla puede quedar montada al entrar
        // con otra cuenta y antes seguía enseñando (y guardando) los datos de la anterior.
        .task(id: session.userId) { await load() }
        // Al activar o perder Plus, «Mi plan» se pone al día solo.
        .onReceive(NutritionAccess.shared.$isOn.dropFirst().removeDuplicates()) { _ in Task { await load(clear: false) } }
        .onChange(of: session.role) { _, role in isAdmin = role == .admin }
        .onChange(of: photo) { _, p in Task { await uploadAvatar(p) } }
        .fileExporter(isPresented: Binding(get: { exportDoc != nil }, set: { if !$0 { exportDoc = nil } }), document: exportDoc,
                      contentType: .json, defaultFilename: "autopilot-mis-datos-\(LocalDate.string()).json") { result in
            // El resultado del exportador antes se ignoraba: decía «descargado» también al cancelar o fallar.
            switch result {
            case .success: show("Tus datos se han descargado")
            case .failure: show("No se pudieron guardar tus datos")
            }
        }
        .sheet(item: $unlocking) { target in
            AccountUnlockSheet(target: target) { password in
                let result = await accounts.signIn(target.id, password: password)
                guard result == .ok else { return false }
                await session.switched()
                Haptics.success()
                show("Ahora entrenas como \(target.name)")
                dismiss()
                return true
            }
        }
    }

    /// Cambia a otra cuenta guardada sin pasar por «¿Quién entrena?».
    /// Entra directa aunque la cuenta tenga contraseña: esa protección es solo para el
    /// selector de al abrir, no para cambiar desde Ajustes con la sesión activa.
    /// Solo se pide contraseña si la sesión guardada caducó de verdad.
    private func switchToAccount(_ target: SavedAccount) async {
        guard target.id != session.userIdString, switching == nil else { return }
        switching = target.id
        defer { switching = nil }
        switch await accounts.switchTo(target.id) {
        case .ok:
            await session.switched()
            Haptics.success()
            show("Ahora entrenas como \(target.name)")
            dismiss()
        case .offline:
            Haptics.error()
            show("Sin conexión: no se ha cambiado de cuenta.")
        case .gone:
            Haptics.error()
            show("Esa cuenta ya no existe. La hemos quitado.")
        case .expired, .wrong:
            unlocking = target
        }
    }

    private func uploadAvatar(_ p: PhotosPickerItem?) async {
        guard let p else { return }
        defer { photo = nil }
        guard let id = session.userId, let data = try? await p.loadTransferable(type: Data.self),
              let img = PlatformImage(data: data), let jpg = img.jpegData(maxSide: 800) else {
            Haptics.error(); show("No se pudo abrir la foto"); return
        }
        await saveAvatar(jpg, choice: nil, id: id)
    }

    /// Sube la foto (la tuya o una de Autopilot) y la guarda en tu perfil. `m` recuerda cuál de las de Autopilot es.
    private func saveAvatar(_ jpg: Data, choice: AvatarChoice?, id owner: UUID? = nil) async {
        guard let id = owner ?? session.userId else { return }
        avatarBusy = true
        defer { avatarBusy = false }
        let path = "\(id.uuidString.lowercased())/avatar.jpg"
        do {
            let uploadURL = Backend.url.appendingPathComponent("storage/v1/object/avatars/\(path)")
            var req = URLRequest(url: uploadURL)
            req.httpMethod = "POST"
            req.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
            req.setValue(Backend.publishableKey, forHTTPHeaderField: "apikey")
            if let token = try? await Backend.client.auth.session.accessToken {
                req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            }
            req.setValue("true", forHTTPHeaderField: "x-upsert")
            let (data, response) = try await URLSession.shared.upload(for: req, from: jpg)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(status) else {
                let msg = String(data: data, encoding: .utf8) ?? "HTTP \(status)"
                throw NSError(domain: "avatar-upload", code: status, userInfo: [NSLocalizedDescriptionKey: "upload: \(msg)"])
            }
            let url = Backend.url.appendingPathComponent("storage/v1/object/public/avatars/\(path)").absoluteString + "?t=\(Int(Date().timeIntervalSince1970))" + (choice?.mark ?? "")
            try await setProfilePhoto(url, id: id)
        } catch {
            Haptics.error()
            show("No se pudo subir la foto: \(error.localizedDescription)")
        }
    }

    private func setProfilePhoto(_ url: String, id: UUID) async throws {
        var updateComponents = URLComponents(url: Backend.url.appendingPathComponent("rest/v1/profiles"), resolvingAgainstBaseURL: false)!
        updateComponents.queryItems = [URLQueryItem(name: "user_id", value: "eq.\(id.uuidString.lowercased())")]
        let updateURL = updateComponents.url!
        var ureq = URLRequest(url: updateURL)
        ureq.httpMethod = "PATCH"
        ureq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        ureq.setValue(Backend.publishableKey, forHTTPHeaderField: "apikey")
        if let token = try? await Backend.client.auth.session.accessToken {
            ureq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        ureq.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        let body = try JSONSerialization.data(withJSONObject: ["avatar_url": url])
        ureq.httpBody = body
        let (udata, uresponse) = try await URLSession.shared.data(for: ureq)
        let ustatus = (uresponse as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(ustatus) else {
            let msg = String(data: udata, encoding: .utf8) ?? "HTTP \(ustatus)"
            throw NSError(domain: "avatar-profile", code: ustatus, userInfo: [NSLocalizedDescriptionKey: "profile: \(msg)"])
        }
        avatar = url
        accounts.updateProfile(id: id.uuidString.lowercased(), avatar: url)
        Haptics.success(); show("Foto actualizada")
    }

    private func exportData() async {
        busy = true; defer { busy = false }
        guard let token = try? await Backend.client.auth.session.accessToken else {
            show("No se pudieron exportar tus datos"); return
        }
        var req = URLRequest(url: Backend.url.appendingPathComponent("functions/v1/export-user-data"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(Backend.publishableKey, forHTTPHeaderField: "apikey")
        guard let (data, res) = try? await URLSession.shared.data(for: req), (res as? HTTPURLResponse)?.statusCode == 200 else { show("No se pudieron exportar tus datos"); return }
        exportDoc = JSONDoc(data: data)
    }

    private func deleteAccount() async {
        do {
            _ = try await Backend.client.functions.invoke("delete-account")
            if let id = session.userId { CachedProfile.forget(id) }
            // Que no quede en «¿Quién entrena?» ni su correo en el acceso.
            if let id = session.userIdString { AccountStore.shared.forget(id) }
            UserDefaults.standard.removeObject(forKey: "last-login")
            await session.signOut()
        } catch { Haptics.error(); show("Error al eliminar la cuenta. Inténtalo de nuevo.") }
    }

    // MARK: Piezas (ListGroup / ListRow de la web)

    /// Distintivo de la cuenta que se abre al entrar en la app.
    private var defaultBadge: some View {
        // Rediseño 12-2026: antetítulo dorado, sin cápsula.
        Text("Predeterminada")
            .font(.apCaption.weight(.bold))
            .foregroundStyle(Palette.gold)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Cuenta predeterminada")
    }

    /// Texto del selector visible: la cuenta que se abre sola o «Preguntar al abrir».
    private var defaultSelectionLabel: String {
        accounts.defaultAccount?.name ?? "Preguntar al abrir"
    }

    /// Nombre de la cuenta en el selector, con el motivo si no puede ser la predeterminada.
    private func defaultMenuTitle(_ a: SavedAccount) -> String {
        if a.requirePassword { return "\(a.name) · pide contraseña" }
        if a.expired { return "\(a.name) · vuelve a entrar" }
        return a.name
    }

    /// Contenido visible de una cuenta del dispositivo (avatar, nombre, correo y distintivos).
    private func accountIdentity(_ a: SavedAccount) -> some View {
        HStack(spacing: 12) {
            AvatarView(name: a.name, url: a.avatar, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                if a.id == accounts.defaultId { defaultBadge }
                Text(a.name).font(.apHeadline).lineLimit(1).minimumScaleFactor(0.85)
                // El correo en una línea, recortado por el medio (antes se partía en dos).
                Text(a.expired ? "Vuelve a entrar" : a.email).font(.apFootnote)
                    .foregroundStyle(a.expired ? Palette.gold : Palette.muted).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            ZStack {
                if a.id == session.userIdString {
                    Circle().fill(Palette.brandGold)
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.onGold)
                } else {
                    Circle().strokeBorder(Palette.muted.opacity(0.6), lineWidth: 1.5)
                }
            }
            .frame(width: 26, height: 26)
            .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    /// Perfil arriba del índice (ref. 10): foto grande con aro dorado y cámara, nombre, plan y correo.
    /// Perfil en una tarjeta (como las de Inicio): foto, nombre, correo y plan; sin Plus, la invitación dorada debajo.
    private var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                PhotosPicker(selection: $photo, matching: .images) {
                    AvatarView(name: name.isEmpty ? "?" : name, url: avatar, size: 54)
                        .padding(2)
                        .overlay(Circle().strokeBorder(Palette.gold, lineWidth: 2))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "camera.fill").font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Palette.foreground)
                                .frame(width: 24, height: 24).background(Circle().fill(Palette.secondary))
                                .overlay(Circle().strokeBorder(Palette.card, lineWidth: 2))
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cambiar foto de perfil")
                VStack(alignment: .leading, spacing: 3) {
                    Text(name.isEmpty ? "Tu perfil" : name).font(.heading(22, relativeTo: .title3))
                        .rowLine().accessibilityAddTraits(.isHeader)
                    Text(session.session?.user.email ?? "").font(.apFootnote).foregroundStyle(Palette.muted)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(Radius.card)
        }
    }

    /// Cabecera de una subpantalla de Ajustes (ref. 10/11): icono dorado en su losa, titular y una línea.
    private func pageHero(_ symbol: String, _ title: String, _ message: String, destructive: Bool = false) -> some View {
        let tint = destructive ? Palette.destructive : Palette.foreground
        return VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 28, weight: .regular)).foregroundStyle(tint)
                .frame(width: 64, height: 64)
                .background(Circle().fill(destructive ? tint.opacity(0.14) : Palette.secondary))
                .accessibilityHidden(true)
            Text(title).font(.heading(24, relativeTo: .title2)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Text(message).font(.apSubhead).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private func group<Content: View>(_ title: String, footer: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Cabecera de grupo, como en los formularios de iOS: gris y alineada con el texto de las filas.
            if !title.isEmpty {
                Text(title).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                    .padding(.horizontal, 16)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) {
                _VariadicView.Tree(SeparatedLayout()) { content() }
            }
            // Profundidad (12-2026): cada grupo en su tarjeta, como los Ajustes de iOS.
            .padding(.horizontal, 16)
            .surface(Radius.card)
            .accessibilityElement(children: .contain)
            if let footer { Text(footer).font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 16) }
        }
    }

    /// Fila de solo lectura: etiqueta y valor se leen juntos («Correo, ana@…»), no en dos paradas.
    private func row<V: View>(_ label: String, @ViewBuilder value: () -> V) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.apBody).lineLimit(2).minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            value().font(.apBody)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    /// Fila con un control (campo, selector): la etiqueta visible se oculta a VoiceOver y se usa
    /// como nombre del propio control, así no se lee dos veces.
    private func fieldRow<V: View>(_ label: String, @ViewBuilder value: () -> V) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.apBody).lineLimit(2).minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Spacer(minLength: 12)
            value().font(.apBody).accessibilityLabel(Text(label))
        }
        .frame(minHeight: 44)
    }

    private func toggleRow(_ title: String, _ subtitle: String, _ binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.apBody)
                Text(subtitle).font(.apFootnote).foregroundStyle(Palette.muted)
            }
        }
        .tint(Palette.gold)
        .padding(.vertical, 4)
    }

    /// Guardar / cambiar: el botón dorado de la app (rediseño 12-2026); lo secundario, en gris.
    @ViewBuilder private func actionRow(_ title: String, disabled: Bool = false, primary: Bool = true, action: @escaping () async -> Void) -> some View {
        let button = Button { Task { await action() } } label: { Text(title) }
            .disabled(disabled || busy)
        if primary { button.buttonStyle(.pill).padding(.vertical, 8) } else { button.buttonStyle(.pillSecondary).padding(.vertical, 8) }
    }

    private func linkRow(_ title: String, _ url: String) -> some View {
        // Se lee dentro de la app: el documento sale del último tramo de la dirección («…/legal/terminos»).
        Button { Haptics.selection(); legalDoc = LegalDocKey(id: URL(string: url)?.lastPathComponent ?? "terminos") } label: {
            HStack {
                Text(title).font(.apBody).foregroundStyle(Palette.foreground)
                Spacer()
                Image(systemName: "chevron.right").font(.inter(.footnote).weight(.semibold)).foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Abre el documento")
    }

    private func numberField(_ binding: Binding<String>) -> some View {
        TextField("—", text: binding)
            .font(.figure(size: 22)).monospacedDigit()
            .multilineTextAlignment(.trailing).textFieldStyle(.plain)
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .frame(maxWidth: 120)
    }

    /// Cancela la suscripción en Stripe al final del periodo (`cancel-subscription`, igual que la web).
    private func cancelSubscription(reason: String?, message: String) async {
        cancelling = true
        defer { cancelling = false }
        struct Reply: Decodable { let canceled: Bool?; let error: String? }
        // Plus de prueba: no hay pago detrás, se quita al momento.
        if (try? await Backend.client.rpc("cancel_test_plus").execute().value) == true {
            Haptics.success(); show(CancelPlusSheet.bye)
            Task { await Feedback.send("cancel", message, reason: reason) }
            NutritionAccess.shared.leave(session.userId)
            await load(clear: false)
            return
        }
        do {
            let reply: Reply = try await Backend.client.functions.invoke("cancel-subscription")
            if reply.error != nil { throw URLError(.badServerResponse) }
            if reply.canceled == true {
                Haptics.success()
                show(CancelPlusSheet.bye)
                Task { await Feedback.send("cancel", message, reason: reason) }
                await NutritionAccess.shared.refresh(session.userId)
                await load(clear: false)
                if let end = subEnd { UserDefaults.standard.set(end.timeIntervalSince1970, forKey: cancelledKey) }
            } else {
                show("No tienes ningún pago activo que cancelar.")
            }
        } catch {
            Haptics.error(); show("No se pudo cancelar la suscripción. Inténtalo de nuevo.")
        }
    }

    private func show(_ text: String) {
        // El aviso aparece flotando sin mover el foco: se anuncia a VoiceOver en voz alta.
        A11y.announce(text)
        toast = text
        // Un aviso nuevo no debe apagarse con el temporizador del anterior.
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, toast == text else { return }
            toast = nil
        }
    }

    // MARK: Datos

    private func apply(_ p: CachedProfile) {
        name = p.name; avatar = p.avatar; namePublic = p.namePublic; avatarPublic = p.avatarPublic
        subTier = p.subTier; subStatus = p.subStatus; subEnd = p.subEnd
        paymentPaid = p.paymentPaid; oneTimePurchase = p.oneTimePurchase
        planKnown = true
    }

    private func load(clear: Bool = true) async {
        guard let id = session.userId else { return }
        // Al cambiar de cuenta se vacía antes de pedir: si la petición falla no se mezclan los
        // datos (ni se guardan encima) de la cuenta anterior. Al refrescar se mantienen.
        if clear {
            profileLoaded = false
            onboardingLoaded = false
            name = ""; avatar = nil; namePublic = false; avatarPublic = false
            age = ""; height = ""; weight = ""; days = ""; minutes = ""
            sports = ""; nutritionPrefs = ""; allergies = ""
            goal = "gain_muscle"; subTier = nil; subStatus = ""; subEnd = nil; paymentPaid = false; oneTimePurchase = false
            planKnown = false
            // Lo último que se vio de esta cuenta sale al instante (nombre, foto, plan): sin esto, cada
            // vez que se entraba en Ajustes la cabecera y «Mi plan» llegaban tarde y la lista se movía.
            // Guardar sigue bloqueado hasta que responda el servidor (`profileLoaded`).
            if let cached = CachedProfile.load(id) { apply(cached) }
            // Tus datos de la última vez (modo avión): se ven igual; guardar espera a que responda el servidor.
            if let body = Snapshots.load(CachedBody.self, "body|\(id.uuidString.lowercased())") {
                age = body.age; height = body.height; weight = body.weight; days = body.days; minutes = body.minutes
                goal = body.goal; sports = body.sports; nutritionPrefs = body.nutritionPrefs; allergies = body.allergies
            }
        }
        struct P: Decodable { let name: String?; let avatar_url: String?; let name_public: Bool?; let avatar_public: Bool?; let subscription_tier: String?; let subscription_status: String?; let subscription_end: Date?; let payment_status: String?; let stripe_payment_id: String? }
        struct Avail: Decodable { let days: AnyJSON?; let hours: AnyJSON? }
        struct O: Decodable { let age: Double?; let height: Double?; let weight: Double?; let goal: String?; let availability: Avail?; let sports: String?; let nutrition_preferences: String?; let allergies: String? }
        // Perfil y cuestionario a la vez (antes, uno detrás de otro).
        async let profileLoad: P? = try? await Backend.client.from("profiles").select("name, avatar_url, name_public, avatar_public, subscription_tier, subscription_status, subscription_end, payment_status, stripe_payment_id")
            .eq("user_id", value: id).single().execute().value
        async let onboardingLoad: O? = try? await Backend.client.from("onboarding").select("age, height, weight, goal, availability, sports, nutrition_preferences, allergies")
            .eq("user_id", value: id).single().execute().value
        if let p = await profileLoad {
            let fresh = CachedProfile(name: p.name ?? "", avatar: p.avatar_url, namePublic: p.name_public ?? false, avatarPublic: p.avatar_public ?? false,
                                      subTier: p.subscription_tier, subStatus: p.subscription_status ?? "inactive", subEnd: p.subscription_end,
                                      paymentPaid: p.payment_status == "paid", oneTimePurchase: !(p.stripe_payment_id ?? "").isEmpty)
            apply(fresh)
            fresh.save(id)
            profileLoaded = true
            // La ficha dice otra cosa que la barra (Plus puesto o quitado en el panel): se pregunta ya.
            if paid != NutritionAccess.shared.isOn { await NutritionAccess.shared.refresh(id) }
            savedName = name
        }
        isAdmin = session.role == .admin
        if let o = await onboardingLoad {
            age = o.age.map { String(Int($0)) } ?? ""
            height = o.height.map { NumberText.decimal($0, digits: 0) } ?? ""
            weight = o.weight.map { NumberText.decimal($0, digits: $0.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 1) } ?? ""
            goal = o.goal ?? goal
            sports = o.sports ?? ""; nutritionPrefs = o.nutrition_preferences ?? ""; allergies = o.allergies ?? ""
            if let d = o.availability?.days { days = Self.text(d) }
            if let h = o.availability?.hours, let hours = Double(Self.text(h)) { minutes = String(Int((hours * 60).rounded())) }
            onboardingLoaded = true
            savedData = dataKey
            Snapshots.save(CachedBody(age: age, height: height, weight: weight, days: days, minutes: minutes, goal: goal,
                                      sports: self.sports, nutritionPrefs: nutritionPrefs, allergies: allergies), "body|\(id.uuidString.lowercased())")
        }
    }

    /// Copia en disco de tus datos (Snapshots: por cuenta y se borra al cerrar sesión).
    private struct CachedBody: Codable {
        let age, height, weight, days, minutes, goal, sports, nutritionPrefs, allergies: String
    }

    private static func text(_ json: AnyJSON) -> String {
        switch json {
        case .string(let s): s
        case .integer(let i): String(i)
        case .double(let d): d.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(d)) : String(d)
        default: ""
        }
    }

    /// Interruptores de privacidad: se guardan al tocarlos (no en `onChange`, que también se
    /// disparaba al cargar y reescribía lo mismo). Si falla la red, el interruptor vuelve atrás.
    private var namePublicBinding: Binding<Bool> {
        Binding(get: { namePublic }, set: { value in
            guard profileLoaded else { show("No se pudieron cargar tus ajustes"); return }
            let previous = namePublic
            namePublic = value
            Task { await savePrivacy(previousName: previous) }
        })
    }

    private var avatarPublicBinding: Binding<Bool> {
        Binding(get: { avatarPublic }, set: { value in
            guard profileLoaded else { show("No se pudieron cargar tus ajustes"); return }
            let previous = avatarPublic
            avatarPublic = value
            Task { await savePrivacy(previousAvatar: previous) }
        })
    }

    /// Se quita al tocar; si falla, vuelve.
    private func unblock(_ person: Safety.Blocked) {
        let before = blocks
        Haptics.tap()
        withAnimation(.snappy) { blocks.removeAll { $0.id == person.id } }
        Task {
            guard await !Safety.block(person.id, false) else { return }
            withAnimation(.snappy) { blocks = before }
            Haptics.error(); show("No se pudo desbloquear")
        }
    }

    private func showcaseBinding(_ key: WritableKeyPath<FriendShowcase.Mine, Bool>) -> Binding<Bool> {
        Binding(get: { showcase?[keyPath: key] ?? false }, set: { value in
            guard let previous = showcase else { return }
            var next = previous
            next[keyPath: key] = value
            showcase = next
            Task {
                guard await !FriendShowcase.save(next) else { return }
                if showcase == next { showcase = previous }
                Haptics.error(); show("No se pudo guardar la privacidad")
            }
        })
    }

    private func saveProfile() async {
        guard let id = session.userId else { return }
        // Sin ficha cargada, guardar un nombre vacío borraría el que ya había.
        guard profileLoaded || !name.trimmingCharacters(in: .whitespaces).isEmpty else { show("No se pudieron cargar tus datos"); return }
        busy = true; defer { busy = false }
        do {
            try await Backend.client.from("profiles").update(["name": name]).eq("user_id", value: id).execute()
            // La cuenta guardada en el dispositivo cambia de nombre también (¿Quién entrena?).
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { accounts.updateProfile(id: id.uuidString.lowercased(), name: trimmed) }
            savedName = name; Haptics.success(); show("Perfil guardado")
        } catch { Haptics.error(); show("No se pudo guardar") }
    }

    private func savePrivacy(previousName: Bool? = nil, previousAvatar: Bool? = nil) async {
        guard let id = session.userId else { return }
        let sentName = namePublic, sentAvatar = avatarPublic
        do {
            try await Backend.client.from("profiles")
                .update(["name_public": sentName, "avatar_public": sentAvatar])
                .eq("user_id", value: id).execute()
        } catch {
            // Antes el `try?` se comía el error y el interruptor se quedaba como si se hubiera
            // guardado. Se deshace el cambio y se avisa.
            if let previousName, namePublic == sentName { namePublic = previousName }
            if let previousAvatar, avatarPublic == sentAvatar { avatarPublic = previousAvatar }
            Haptics.error(); show("No se pudo guardar la privacidad")
        }
    }

    private func saveData() async {
        guard let id = session.userId else { return }
        guard onboardingLoaded else { show("No se pudieron cargar tus datos"); return }
        let num = { (s: String) in Double(s.replacingOccurrences(of: ",", with: ".")) }
        let trimmed = { (s: String) in s.trimmingCharacters(in: .whitespaces) }
        // Un campo a medio escribir no se envía como `nil` (borraría el dato que ya había): se avisa.
        if !trimmed(age).isEmpty, Int(trimmed(age)) == nil { show("Revisa la edad"); return }
        if !trimmed(height).isEmpty, num(height) == nil { show("Revisa la altura"); return }
        if !trimmed(weight).isEmpty, num(weight) == nil { show("Revisa el peso"); return }
        if !trimmed(days).isEmpty, Int(trimmed(days)) == nil { show("Revisa los días por semana"); return }
        if !trimmed(minutes).isEmpty, num(minutes) == nil { show("Revisa los minutos por sesión"); return }
        busy = true; defer { busy = false }
        nutritionPrefs = FoodPrefs.writeLikes(nutritionPrefs, FoodPrefs.add(FoodPrefs.readLikes(nutritionPrefs), likesDraft, options: FoodPrefs.likes))
        allergies = FoodPrefs.add(FoodPrefs.readAllergies(allergies, nutritionPrefs), allergiesDraft).joined(separator: ", ")
        likesDraft = ""; allergiesDraft = ""
        // El horario lleva más cosas (días elegidos, comidas al día): se cambia solo lo de esta pantalla.
        struct Stored: Decodable { let availability: [String: AnyJSON]? }
        guard let stored: [Stored] = try? await Backend.client.from("onboarding").select("availability").eq("user_id", value: id).limit(1).execute().value else {
            Haptics.error(); show("No se pudo guardar"); return
        }
        var availability = stored.first?.availability ?? [:]
        availability["days"] = Int(days).map { .integer($0) } ?? .null
        availability["hours"] = num(minutes).map { .double($0 / 60) } ?? .null
        availability["auto_calculated"] = .bool(false)
        // Lo que no se ve aquí no se envía (deportes nunca, comida solo con Plus): un `nil` se omite
        // del JSON, así un fallo al cargar nunca borra lo guardado sin que se vea.
        struct U: Encodable { let user_id: UUID; let age: Int?; let height: Double?; let weight: Double?; let goal: String; let availability: [String: AnyJSON]; let nutrition_preferences: String?; let allergies: String? }
        let row = U(user_id: id, age: Int(age), height: num(height), weight: num(weight), goal: goal,
                    availability: availability,
                    nutrition_preferences: hasPlus ? nutritionPrefs : nil,
                    allergies: hasPlus ? allergies.trimmingCharacters(in: .whitespaces) : nil)
        do {
            try await Backend.client.from("onboarding").upsert(row, onConflict: "user_id").execute()
            // El peso también va al registro del día: Progreso lee su evolución de `weight_logs`.
            if let kg = num(weight), (20...300).contains(kg) { _ = await WeightLog.save(userId: id, kg: kg) }
            // Peso, objetivo, gustos o alergias: las comidas se rehacen solas con lo nuevo.
            let mealsChanged = hasPlus && [2, 5, 6, 7].contains { savedData.indices.contains($0) && savedData[$0] != dataKey[$0] }
            savedData = dataKey; Haptics.success()
            show(mealsChanged ? "Datos guardados. Preparando tus comidas…" : "Datos guardados")
            if mealsChanged { NutritionAccess.shared.regenerateMeals(for: id) }
        } catch { Haptics.error(); show("No se pudo guardar") }
    }

    private func changePassword() async {
        busy = true; defer { busy = false }
        do {
            try await Backend.client.auth.update(user: UserAttributes(password: newPassword))
            newPassword = ""; confirmPassword = ""
            Haptics.success(); show("Contraseña cambiada")
        } catch { Haptics.error(); show("No se pudo cambiar la contraseña") }
    }
}

/// Filas separadas por una línea fina, como `ListGroup`.
private struct SeparatedLayout: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        ForEach(Array(children.enumerated()), id: \.element.id) { i, child in
            child
                .padding(.vertical, 6).frame(minHeight: 52, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            // La línea fina de iOS entre filas, nunca tras la última.
            if i < children.count - 1 { Divider() }
        }
    }
}

extension Int {
    var nonZero: Int? { self == 0 ? nil : self }
}


/// Documento JSON para guardar la exportación de datos.
struct JSONDoc: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// Pide la contraseña de una cuenta guardada sin salir de Ajustes.
private struct AccountUnlockSheet: View {
    let target: SavedAccount
    var onUnlock: (String) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Text(target.name).font(.apTitle2)
                Text(target.email).font(.apFootnote).foregroundStyle(Palette.muted).rowLine()
            }
            .padding(.top, 8)

            // Campo en píldora, como «¿Quién entrena?» en la web y en la app.
            PillField(label: "Contraseña", text: $password, secure: true, contentType: .password)
                .submitLabel(.go)
                .onSubmit { Task { await unlock() } }
                .accessibilityHint("Contraseña de \(target.name)")

            if let error {
                Text(error).font(.apFootnote).foregroundStyle(Palette.destructive)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                Task { await unlock() }
            } label: {
                if busy { BrandLoader(color: Palette.onPrimary) } else { Text("Entrar") }
            }
            .buttonStyle(PillButtonStyle(kind: .primary, height: 50))
            .disabled(busy || password.isEmpty)

            Button("Cancelar") { dismiss() }
                .buttonStyle(.pillSecondary)
        }
        .padding(24)
        .presentationDetents([.medium])
        .presentationBackground(Palette.card)
    }

    private func unlock() async {
        guard !busy else { return }
        busy = true
        error = nil
        let ok = await onUnlock(password)
        busy = false
        if !ok {
            Haptics.error()
            error = "Contraseña incorrecta. Inténtalo de nuevo."
        }
    }
}

/// Qué te gusta comer, en una sola lista: lo que no está, no sale en tus comidas (igual que `src/shared/lib/foodPrefs.ts`).
enum FoodPrefs {
    static let likes = ["Pollo", "Pavo", "Ternera", "Cerdo", "Pescado", "Atún", "Marisco", "Huevos", "Arroz", "Pasta", "Patata", "Pan",
                        "Avena", "Legumbres", "Verduras", "Fruta", "Yogur", "Queso", "Leche", "Frutos secos", "Tofu"]
    static let minLikes = 3
    static let likesNote = "Solo usaremos lo que elijas. Lo que no esté, no saldrá."
    static let likesPlaceholder = "Añade otra comida"
    static let allergiesPlaceholder = "Añade una alergia"
    static let minimum = "Elige al menos 3 comidas"
    private static let prefix = "Le gusta: "

    /// Lo que no es un gusto: cuántas comidas y cuánto cocina.
    private static func isMeta(_ s: String) -> Bool {
        s.range(of: "^\\d+ comidas al día$", options: .regularExpression) != nil || s.hasPrefix("Cocina: ")
    }
    /// Comidas al día que se pueden elegir y la que eligió (`readCount` / `writeCount` en la web).
    static let counts = [2, 3, 4, 5]
    static func readCount(_ prefs: String) -> Int? {
        segments(prefs).first { $0.hasSuffix(" comidas al día") }.flatMap { Int($0.prefix { $0.isNumber }) }
    }
    static func writeCount(_ prefs: String, _ n: Int) -> String {
        (["\(n) comidas al día"] + segments(prefs).filter { !$0.hasSuffix(" comidas al día") }).joined(separator: " · ")
    }
    static func saveCount(_ n: Int, userId: UUID) async -> Bool {
        struct Row: Decodable { let nutrition_preferences: String?; let availability: [String: AnyJSON]? }
        struct Update: Encodable { let nutrition_preferences: String; let availability: [String: AnyJSON] }
        guard let row: Row = try? await Backend.client.from("onboarding").select("nutrition_preferences, availability").eq("user_id", value: userId).single().execute().value else { return false }
        var availability = row.availability ?? [:]
        availability["meals_per_day"] = .integer(n)
        let update = Update(nutrition_preferences: writeCount(row.nutrition_preferences ?? "", n), availability: availability)
        return (try? await Backend.client.from("onboarding").update(update).eq("user_id", value: userId).execute()) != nil
    }

    private static func segments(_ prefs: String) -> [String] {
        prefs.components(separatedBy: " · ").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    private static func same(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
    static func split(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: ",;\n")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    static func toggle(_ list: [String], _ item: String) -> [String] {
        list.contains { same($0, item) } ? list.filter { !same($0, item) } : list + [item]
    }
    /// Lo escrito a mano pasa a ser chips, sin repetidos y con el nombre de la lista si ya estaba.
    static func add(_ list: [String], _ text: String, options: [String] = []) -> [String] {
        var out = list
        for raw in split(text.replacingOccurrences(of: "·", with: ",")) {
            let word = String(raw.split(separator: " ").joined(separator: " ").prefix(40))
            let item = options.first { same($0, word) } ?? word.prefix(1).uppercased() + word.dropFirst()
            if !out.contains(where: { same($0, item) }) { out.append(item) }
        }
        return out
    }
    static func readLikes(_ prefs: String) -> [String] {
        segments(prefs).filter { !isMeta($0) && !$0.hasPrefix("Evitar: ") }
            .reduce([String]()) { add($0, $1.hasPrefix(prefix) ? String($1.dropFirst(prefix.count)) : $1, options: likes) }
    }
    /// Solo alergias: con gustos elegidos, los antiguos «Vegano» o «Picante» de «no comes» no cuentan
    /// (`realAllergies` en `_shared/nutrition.ts`).
    static func readAllergies(_ allergies: String, _ prefs: String) -> [String] {
        let list = split(allergies)
        guard prefs.contains(prefix) else { return list }
        return list.filter { $0.range(of: "^(vegetarian[oa]|vegan[oa]|picante|cerdo|carne roja)$", options: [.regularExpression, .caseInsensitive]) == nil }
    }
    static func writeLikes(_ prefs: String, _ likes: [String]) -> String {
        (segments(prefs).filter(isMeta) + (likes.isEmpty ? [] : [prefix + likes.joined(separator: ", ")])).joined(separator: " · ")
    }
}

/// Lista de comidas en chips (`FoodPicker` en la web): las sugerencias se marcan y lo que se escribe pasa a ser
/// un chip con Intro, con una coma o al salir del campo. Tocar un chip propio lo quita.
struct FoodPicker: View {
    let options: [String]
    let placeholder: String
    @Binding var draft: String
    @Binding var items: [String]
    /// Color de las fichas sin elegir y del campo: gris dentro de una tarjeta, tarjeta sobre el fondo.
    var idle: Color = Palette.secondary
    @FocusState private var focused: Bool

    private var own: [String] { items.filter { !options.contains($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !options.isEmpty || !own.isEmpty {
                FlowRow(spacing: 8) {
                    ForEach(options, id: \.self) { o in chip(o, on: items.contains(o), own: false) }
                    ForEach(own, id: \.self) { o in chip(o, on: true, own: true) }
                }
            }
            HStack(spacing: 8) {
                TextField(placeholder, text: $draft).font(.apBody).textFieldStyle(.plain)
                    .focused($focused).submitLabel(.done)
                    .onSubmit { commit(); focused = true }
                if !draft.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button { commit() } label: {
                        Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(Palette.foreground)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).padding(.trailing, -10)
                    .accessibilityLabel("Añadir \(draft)")
                }
            }
            .padding(.horizontal, 16).frame(height: 46)
            .background(idle, in: Capsule())
        }
        .onChange(of: draft) { _, text in if text.contains(where: { ",;".contains($0) }) { commit() } }
        .onChange(of: focused) { _, on in if !on { commit() } }
    }

    private func chip(_ o: String, on: Bool, own: Bool) -> some View {
        Button { Haptics.selection(); items = FoodPrefs.toggle(items, o) } label: {
            HStack(spacing: 6) {
                Text(o).font(.apSubhead.weight(on ? .semibold : .medium)).lineLimit(1)
                if own { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).accessibilityHidden(true) }
            }
            .padding(.horizontal, 14).frame(height: 36)
            .choiceFill(on, idle: idle)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(own ? "Quitar \(o)" : o)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func commit() {
        guard !draft.isEmpty else { return }
        let next = FoodPrefs.add(items, draft, options: options)
        draft = ""
        if next.count != items.count { Haptics.selection(); items = next }
    }
}

/// Pantallas de Ajustes que abre el índice (como `SettingsPanel.tsx`).
enum SettingsPage: String, Identifiable, Hashable {
    case perfil, amigos, datos, plan, entreno, apariencia, sugerencias, contrasena, privacidad, legal, cuentas
    var id: String { rawValue }
    /// Página que Ajustes debe abrir al llegar (enlace directo desde otra pestaña).
    @MainActor static var pending: SettingsPage?
    /// Lleva a Ajustes y abre esta página.
    @MainActor func open() {
        SettingsPage.pending = self
        NotificationCenter.default.post(name: .goToSection, object: AppSection.settings)
        NotificationCenter.default.post(name: .openSettingsPage, object: nil)
    }
    var title: String {
        switch self {
        case .perfil: "Perfil"
        case .amigos: "Amigos"
        case .datos: "Tus datos y objetivo"
        case .plan: "Suscripción"
        case .entreno: "Tu forma de entrenar"
        case .apariencia: "Apariencia"
        case .sugerencias: "Sugerencias"
        case .contrasena: "Contraseña"
        case .privacidad: "Privacidad y mis datos"
        case .legal: "Legal"
        case .cuentas: "Cuentas en este dispositivo"
        }
    }
}

extension Notification.Name {
    static let openSettingsPage = Notification.Name("autopilot.openSettingsPage")
}


// MARK: - Plus y documentos legales

/// Lo que incluye Plus (igual que `TIERS.training.features` en la web).
enum PlusPerks {
    static let free = [
        "Rutina inicial según tu objetivo, días y material",
        "Registro de series, repeticiones y kg",
        "Historial, peso y récords",
        "Calorías y macros para tu objetivo",
        "Escáner básico: nota de tu físico y 2 mejoras",
    ]
    static let all = [
        "Todo lo de Free",
        "Escáner completo: composición, músculos, postura y qué hacer para mejorar",
        "Comidas de cada día según tus gustos y alergias",
        "Progresión de cargas calculada con tus registros",
        "Ranking y comparación de músculos con tus amigos",
    ]
}

struct LegalDocKey: Identifiable { let id: String }

/// Documentos legales incluidos en la app (los mismos textos que la web, `legal.ts`), para leerlos
/// sin salir de Autopilot.
private struct LegalBundle: Decodable {
    struct Section: Decodable { let heading: String?; let paragraphs: [String]?; let list: [String]? }
    struct Doc: Decodable { let title: String; let summary: String; let sections: [Section] }
    let updated: String
    let docs: [String: Doc]

    static let shared: LegalBundle? = {
        guard let data = NSDataAsset(name: "legal")?.data else { return nil }
        return try? JSONDecoder().decode(LegalBundle.self, from: data)
    }()
}

struct LegalDocView: View {
    let key: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                if let bundle = LegalBundle.shared, let doc = bundle.docs[key] {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(doc.title).font(.heading(30, relativeTo: .title)).accessibilityAddTraits(.isHeader)
                            Text(doc.summary).font(.apBody).foregroundStyle(Palette.muted)
                            Text("Última actualización: \(bundle.updated)").font(.apFootnote).foregroundStyle(Palette.muted)
                        }
                        ForEach(Array(doc.sections.enumerated()), id: \.offset) { _, section in
                            VStack(alignment: .leading, spacing: 8) {
                                if let heading = section.heading {
                                    Text(heading).font(.apHeadline).foregroundStyle(Palette.foreground).accessibilityAddTraits(.isHeader)
                                }
                                ForEach(section.paragraphs ?? [], id: \.self) { p in
                                    Text(p).font(.apBody).foregroundStyle(Palette.foreground.opacity(0.85))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                ForEach(section.list ?? [], id: \.self) { item in
                                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                                        Circle().fill(Palette.brandGold).frame(width: 5, height: 5).accessibilityHidden(true)
                                        Text(item).font(.apBody).foregroundStyle(Palette.foreground.opacity(0.85))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: 680, alignment: .leading)
                    .frame(maxWidth: .infinity)
                } else {
                    Text("No se pudo abrir el documento.").font(.apBody).foregroundStyle(Palette.muted).padding(40)
                }
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    SheetCloseButton { dismiss() }
                }
            }
        }
        .presentationBackground(Palette.background)
    }
}


// MARK: - Plus (pantalla de suscripción)

/// Compra de Plus con Apple (StoreKit 2). El producto se crea en App Store Connect con este identificador;
/// mientras no exista (antes de dar de alta la app), la pantalla lo dice en vez de fingir una compra.
@MainActor
final class PlusStore: ObservableObject {
    static let shared = PlusStore()
    static let productID = "app.autopilotplan.plus.monthly"
    @Published private(set) var product: Product?
    @Published private(set) var loaded = false
    /// Apple da los siete días una sola vez: a quien ya los gastó no se le prometen.
    @Published private(set) var hasTrial = true
    @Published private(set) var purchasing = false
    @Published var message: String?

    func load() async {
        guard !loaded else { return }
        product = try? await Product.products(for: [Self.productID]).first
        if let subscription = product?.subscription {
            let eligible = await subscription.isEligibleForIntroOffer
            hasTrial = eligible && subscription.introductoryOffer != nil
        }
        loaded = true
    }

    func purchase() async -> Bool {
        guard let product else { return false }
        purchasing = true
        defer { purchasing = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else { message = "No se pudo verificar la compra."; return false }
                await transaction.finish()
                // El servidor activa Plus al recibir la notificación de Apple (App Store Server Notifications).
                return true
            case .userCancelled, .pending: return false
            @unknown default: return false
            }
        } catch {
            message = "No se pudo completar la compra. Inténtalo de nuevo."
            return false
        }
    }

    #if DEBUG
    /// Solo en las versiones instaladas desde Xcode, nunca en la App Store: mientras no exista el producto de Apple, el
    /// botón activa Plus al momento, sin pasarela. Lo hace el servidor, y solo con el pago en modo prueba.
    func activateTestPlus() async -> Bool {
        purchasing = true; message = nil
        defer { purchasing = false }
        do {
            let on: Bool = try await Backend.client.rpc("activate_test_plus").execute().value
            if on { return true }
            message = "Solo funciona con el pago en modo prueba (Admin › Pagos)."
        } catch { message = "No se pudo activar el Plus de prueba." }
        return false
    }
    #endif

    func restore() async {
        do { try await AppStore.sync(); message = "Compras restauradas." } catch { message = "No se pudieron restaurar las compras." }
    }
}

/// Pantalla de Plus: la pantera y la tortuga, qué ganas, precio claro, prueba gratis y legales. La misma composición que
/// el final del recorrido (`AppTour`); oscura en los dos modos.
struct PlusView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: SessionModel
    @State private var facts = PlusFacts()

    var body: some View {
        NavigationStack {
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content }
            }
            .frame(maxWidth: 520).frame(maxWidth: .infinity)
            .background {
                Color(red: 0.071, green: 0.067, blue: 0.059)
                .ignoresSafeArea().accessibilityHidden(true)
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } } }
            #if os(iOS)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        .environment(\.colorScheme, .dark)
        .presentationBackground(.black)
        .task {
            let own = await PlusFacts.load(session.userId)
            withAnimation(.easeOut(duration: 0.3)) { facts = own }
        }
    }

    private var content: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                Text("Autopilot Plus").font(.figure(size: 28, relativeTo: .largeTitle)).foregroundStyle(Palette.foreground).accessibilityAddTraits(.isHeader)
                Text("Te dice qué comer y cuánto subir.").font(.apBody).foregroundStyle(Palette.muted)
            }
            PlusPerkList(facts: facts)
            Spacer(minLength: 0)
            PlusPurchase { dismiss() }
        }
        .padding(.horizontal, 20).padding(.bottom, 12)
    }
}

/// Precio, prueba gratis, compra con Apple y legales: lo mismo en la pantalla de Plus y al final del recorrido.
/// `onActive`: Plus ya está activo (o la compra está hecha y el servidor tarda); la bienvenida sale sola.
struct PlusPurchase: View {
    let onActive: () -> Void
    @EnvironmentObject private var session: SessionModel
    @StateObject private var store = PlusStore.shared
    @State private var legalDoc: LegalDocKey?
    @State private var done = false
    @State private var activating = false

    var body: some View {
        VStack(spacing: 10) {
            Text(priceLine).font(.apSubhead).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            Button {
                Task {
                    guard await buy() else { return }
                    Haptics.success()
                    activating = true
                    // En cuanto el servidor lo activa, se cierra y sale la bienvenida.
                    let on = await NutritionAccess.shared.waitForActivation(session.userId)
                    activating = false
                    if on { onActive() } else { done = true }
                }
            } label: {
                Text(activating ? "Activando Plus…" : store.purchasing ? "Un momento…" : store.hasTrial ? "Empezar prueba gratis" : "Empezar con Plus")
            }
            .buttonStyle(.pill)
            .disabled((store.product == nil && !Self.testPayments) || store.purchasing || activating)
            if store.loaded && store.product == nil {
                Text(Self.testPayments ? "Modo prueba: se activa al momento y no se cobra nada."
                     : "Muy pronto podrás activarlo desde aquí con tu cuenta de Apple.")
                    .font(.apFootnote).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            }
            if let message = store.message {
                Text(message).font(.apFootnote).foregroundStyle(Palette.muted)
            }
            Text("Se renueva cada mes hasta que lo canceles. Puedes cancelarlo cuando quieras en Ajustes › Suscripción o en los ajustes de tu cuenta de Apple.")
                .font(.apCaption).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 16) {
                Button("Restaurar compras") { Task { await store.restore() } }
                Button("Términos") { legalDoc = LegalDocKey(id: "terminos") }
                Button("Privacidad") { legalDoc = LegalDocKey(id: "privacidad") }
            }
            .font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
            .buttonStyle(.plain)
        }
        .task { await store.load() }
        .sheet(item: $legalDoc) { key in LegalDocView(key: key.id) }
        .alert("¡Bienvenido a Plus!", isPresented: $done) {
            Button("Empezar") { onActive() }
        } message: { Text("Tu prueba de 7 días ha empezado. En un momento verás Nutrición en tu menú.") }
    }

    private func buy() async -> Bool {
        #if DEBUG
        if store.product == nil { return await store.activateTestPlus() }
        #endif
        return await store.purchase()
    }

    /// Solo en las versiones de desarrollo.
    private static var testPayments: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    private var priceLine: String {
        let price = store.product?.displayPrice ?? "14,99 €"
        guard store.hasTrial else { return "\(price) al mes" }
        return "Hoy no pagas nada. El \(PlusFacts.firstCharge()), \(price) al mes si sigues."
    }
}

/// Imágenes de Autopilot para la foto de perfil y el icono de la app (`avatarChoices.ts` en la web).
enum AvatarChoice: String, CaseIterable, Identifiable {
    case autopilot, pantera, tortuga, duo, rugido, salto, press, selfie
    var id: String { rawValue }
    var title: String {
        switch self { case .autopilot: "Autopilot"; case .pantera: "Pantera"; case .tortuga: "Tortuga"; case .duo: "Las dos"
        case .rugido: "Rugido"; case .salto: "Salto"; case .press: "Press"; case .selfie: "Selfi" }
    }
    var image: String { "cara-\(rawValue)" }
    /// Las que se ganan con un logro llevan `d=` y, en `m=`, la mascota de la que salen: así las reconoce lo que solo sabe de las cuatro primeras.
    var mark: String {
        switch self { case .rugido: "&d=rugido&m=pantera"; case .salto, .press, .selfie: "&d=\(rawValue)&m=tortuga"; default: "&m=\(rawValue)" }
    }
    static func of(_ url: String?) -> AvatarChoice? { url.flatMap { url in allCases.first { url.hasSuffix($0.mark) && (url.contains("&d=") == $0.mark.contains("&d=")) } } }
}

/// Admin → Iconos y fotos (`appLook.ts` en la web): el icono predeterminado y qué iconos y fotos de perfil se pueden elegir.
/// Se guarda lo que se quita: lo nuevo sale encendido. Sin la tabla o sin red, todo como viene de casa.
struct AppLook: Codable, Equatable {
    /// Un icono subido en Admin. iOS solo deja usar los que van dentro de la app: `scripts/pull-icons.mjs` los mete antes de compilar.
    struct Extra: Codable, Equatable, Identifiable { let id: String; var title: String; let url: String }
    var icon = "autopilot"
    var icons: [Extra] = []
    var icons_off: [String] = [], faces_off: [String] = [], faces: [String] = []

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "autopilot"
        icons = (try c.decodeIfPresent([Extra].self, forKey: .icons) ?? []).filter { $0.id.range(of: "^x[0-9a-f]{8}$", options: .regularExpression) != nil && $0.url.hasPrefix("https://") }
        self.icon = AppIconChoice(rawValue: icon) == nil && !icons.contains(where: { $0.id == icon }) ? "autopilot" : icon
        icons_off = (try c.decodeIfPresent([String].self, forKey: .icons_off) ?? []).filter { $0 != icon }
        faces_off = try c.decodeIfPresent([String].self, forKey: .faces_off) ?? []
        faces = (try c.decodeIfPresent([String].self, forKey: .faces) ?? []).filter { $0.hasPrefix("https://") }
    }

    /// Los de casa y los subidos en Admin.
    var icons_all: [AppIconOption] { AppIconChoice.allCases.map { AppIconOption($0) } + icons.map { AppIconOption($0) } }

    private static let key = "app-look", chosen = "app-icon-chosen", applied = "app-icon-default"
    static var cached: AppLook { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(AppLook.self, from: $0) } ?? AppLook() }

    /// `nil` si no se pudo leer.
    static func load() async -> AppLook? {
        struct Row: Decodable { let config: AppLook }
        guard let rows: [Row] = try? await Backend.client.from("app_look").select("config").limit(1).execute().value else { return nil }
        let look = rows.first?.config ?? AppLook()
        UserDefaults.standard.set(try? JSONEncoder().encode(look), forKey: key)
        return look
    }

    func save() async -> Bool {
        struct Row: Encodable { let id = true; let config: AppLook }
        guard (try? await Backend.client.from("app_look").upsert(Row(config: self)).execute()) != nil else { return false }
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
        // La lista pública que lee `scripts/pull-icons.mjs` al preparar una versión.
        if let list = try? JSONEncoder().encode(icons) {
            _ = try? await Backend.client.storage.from("site-assets").upload("app-icons/index.json", data: list, options: FileOptions(cacheControl: "0", contentType: "application/json", upsert: true))
        }
        return true
    }

    /// Quien elige el suyo ya no cambia con el predeterminado.
    static func chosenByUser() { UserDefaults.standard.set(true, forKey: chosen) }

    /// Pone el predeterminado a quien no ha elegido otro, una vez por cambio (iOS avisa siempre de que el icono ha cambiado).
    @MainActor static func applyDefaultIcon() async {
        guard let look = await load() else { return }
        #if os(iOS)
        let defaults = UserDefaults.standard, app = UIApplication.shared
        let last = defaults.string(forKey: applied) ?? "autopilot"
        guard look.icon != last, !defaults.bool(forKey: chosen), app.supportsAlternateIcons, app.applicationState == .active else { return }
        // Ya tenía otro puesto a mano, de antes de que se guardara.
        guard app.alternateIconName == look.icons_all.first(where: { $0.id == last })?.appIcon else { chosenByUser(); return }
        // Uno recién subido espera a la versión que ya lo lleva dentro.
        guard let next = look.icons_all.first(where: { $0.id == look.icon }), next.installed, (try? await app.setAlternateIconName(next.appIcon)) != nil else { return }
        defaults.set(look.icon, forKey: applied)
        #endif
    }
}

/// Un icono de la app, de casa o subido en Admin.
struct AppIconOption: Identifiable, Equatable {
    let id: String, title: String
    var image: String?, url: String?
    /// Nombre del icono alternativo; el de siempre va sin nombre.
    let appIcon: String?

    init(_ choice: AppIconChoice) { id = choice.rawValue; title = choice.title; image = choice.image; appIcon = choice.appIcon }
    init(_ extra: AppLook.Extra) { id = extra.id; title = extra.title; url = extra.url; appIcon = "AppIconX" + extra.id.dropFirst() }

    /// Si esta versión de la app ya lo lleva dentro.
    var installed: Bool { url == nil || Self.bundled.contains(appIcon ?? "") }
    private static let bundled: Set<String> = {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        return Set((icons?["CFBundleAlternateIcons"] as? [String: Any] ?? [:]).keys)
    }()

    /// Cuadrado de 1024 sin transparencia, como lo pide Apple.
    static func square(_ data: Data) -> Data? {
        #if os(iOS)
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = 1024 / min(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 1024, height: 1024), format: format).pngData { context in
            UIColor(red: 0.043, green: 0.039, blue: 0.031, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
            image.draw(in: CGRect(x: (1024 - size.width) / 2, y: (1024 - size.height) / 2, width: size.width, height: size.height))
        }
        #else
        guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        let scale = 1024 / min(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(red: 0.043, green: 0.039, blue: 0.031, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 1024, height: 1024).fill()
        image.draw(in: NSRect(x: (1024 - size.width) / 2, y: (1024 - size.height) / 2, width: size.width, height: size.height))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
        #endif
    }
}

struct AppIconImage: View {
    let option: AppIconOption
    let size: CGFloat

    var body: some View {
        Group {
            if let image = option.image { Image(image).resizable().scaledToFill() }
            else if let url = option.url.flatMap(URL.init(string:)) { CachedAsyncImage(url: url, maxSide: size) { $0.resizable().scaledToFill() } placeholder: { Palette.secondary } }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).accessibilityHidden(true)
    }
}

/// Iconos de la app que se eligen en Ajustes › Apariencia: la A plegada en varios colores
/// (scripts/gen-icon.mjs) y las mascotas.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case autopilot, amarillo, noche, blanco, sol, sigilo, pantera, tortuga, duo, fuego, anual, espacio, diamante
    var id: String { rawValue }
    var title: String {
        switch self {
        case .autopilot: "Autopilot"; case .amarillo: "Oliva"; case .noche: "Noche"; case .blanco: "Blanco"
        case .sol: "Crema"; case .sigilo: "Sigilo"
        case .pantera: "Pantera"; case .tortuga: "Tortuga"; case .duo: "Las dos"
        case .fuego: "Fuego"; case .anual: "Un año"; case .espacio: "Espacio"; case .diamante: "Diamante"
        }
    }
    var image: String { AvatarChoice(rawValue: rawValue)?.image ?? "icono-\(rawValue)" }
    /// Nombre del icono alternativo; el de siempre va sin nombre.
    var appIcon: String? { self == .autopilot ? nil : "AppIcon" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

// MARK: - Sugerencias

/// El teclado numérico de iOS no tiene tecla para cerrarse: se baja a mano desde «Listo».
@MainActor private func dismissKeyboard() {
    #if os(iOS)
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    #endif
}

/// Lo que la gente quiere contarnos (`feedback.ts` en la web): mismos textos en los dos lados.
enum Feedback {
    struct Row: Decodable, Identifiable {
        let id: UUID; let user_id: UUID; let kind: String; let reason: String?; let message: String; let read_at: String?; let created_at: String
        /// El mensaje de chat denunciado, mientras exista.
        var chat_message: UUID?
        var label: String {
            if kind == "report" { return "Denuncia: " + (Safety.reasons.first { $0.id == reason }?.title.lowercased() ?? "otra cosa") }
            guard kind == "cancel" else { return Feedback.kinds.first { $0.id == kind }?.title ?? "Otra cosa" }
            return "Cancela" + (Feedback.reasons.first { $0.id == reason }.map { ": " + $0.title.lowercased() } ?? "")
        }
    }
    static let kinds: [(id: String, title: String)] = [("idea", "Una idea"), ("bug", "Algo falla"), ("other", "Otra cosa")]
    static let reasons: [(id: String, title: String)] = [("price", "Es caro"), ("use", "No lo uso bastante"), ("missing", "Le falta algo"), ("bug", "Algo no va bien"), ("other", "Otro motivo")]

    @discardableResult static func send(_ kind: String, _ message: String, reason: String? = nil) async -> Bool {
        struct Params: Encodable { let _kind: String; let _reason: String?; let _message: String }
        let text = String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        guard reason != nil || !text.isEmpty else { return false }
        return (try? await Backend.client.rpc("send_feedback", params: Params(_kind: kind, _reason: reason, _message: text)).execute().value) ?? false
    }
}

/// Elegir uno de unos pocos: el elegido, en tinta.
private struct FeedbackChoice: View {
    let title: String, on: Bool, action: () -> Void
    var body: some View {
        Button { Haptics.selection(); action() } label: {
            Text(title).font(.apSubhead.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(on ? Palette.background : Palette.foreground)
                .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Palette.foreground : Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct FeedbackField: View {
    let placeholder: String
    @Binding var text: String
    var lines = 3
    var body: some View {
        TextField(placeholder, text: $text, axis: .vertical).textFieldStyle(.plain).font(.apBody).lineLimit(lines...10)
            .padding(14).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Ajustes → Sugerencias (`FeedbackForm` en la web).
struct FeedbackForm: View {
    static let title = "¿Qué te gustaría que tuviera Autopilot?"
    static let detail = "Una idea, algo que falla o lo que cambiarías. Lo leemos todo."
    static let placeholder = "Escríbelo con tus palabras"
    static let thanks = "¡Gracias! Lo leemos y lo tenemos en cuenta."
    static let failed = "No se pudo enviar. Inténtalo de nuevo."
    @State private var kind = "idea"
    @State private var text = ""
    @State private var sending = false
    @State private var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.title).font(.apTitle3).accessibilityAddTraits(.isHeader)
                Text(Self.detail).font(.apSubhead).foregroundStyle(Palette.muted)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16)
            VStack(spacing: 16) {
                HStack(spacing: 8) { ForEach(Feedback.kinds, id: \.id) { item in FeedbackChoice(title: item.title, on: kind == item.id) { kind = item.id } } }
                FeedbackField(placeholder: Self.placeholder, text: $text, lines: 5)
                Button(sending ? "Enviando…" : "Enviar") { Task { await send() } }.buttonStyle(.pill)
                    .disabled(sending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let note { Text(note).font(.apSubhead).foregroundStyle(Palette.muted).frame(maxWidth: .infinity).multilineTextAlignment(.center) }
            }
            .padding(16).surface(Radius.card)
        }
        .onChange(of: text) { _, new in if !new.isEmpty { note = nil } }
    }

    private func send() async {
        dismissKeyboard()
        sending = true
        let ok = await Feedback.send(kind, text)
        sending = false
        if ok { Haptics.success(); text = "" } else { Haptics.error() }
        note = ok ? Self.thanks : Self.failed
        A11y.announce(note ?? "")
    }
}

/// Al cancelar Plus (`CancelPlusSheet` en la web): se despide y pregunta por qué, sin obligar a nada.
struct CancelPlusSheet: View {
    static let title = "Vaya, ¿te vas?"
    static let detail = "Mantienes el acceso hasta el final del periodo que ya has pagado y no se te volverá a cobrar. Tu rutina y tus registros se quedan."
    static let ask = "¿Nos dices por qué? Es opcional."
    static let placeholder = "¿Qué podríamos mejorar?"
    static let stay = "Quedarme con Plus"
    static let leave = "Cancelar suscripción"
    static let bye = "Hecho. ¡Que te vaya muy bien!"
    let onCancel: (String?, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reason: String?
    @State private var text = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Mascot(name: "pantera-alto", size: CGSize(width: 92, height: 96)).accessibilityHidden(true)
                    Text(Self.title).font(.apTitle1).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                }
                Text(Self.detail).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                Text(Self.ask).font(.apHeadline)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(Feedback.reasons, id: \.id) { item in FeedbackChoice(title: item.title, on: reason == item.id) { reason = reason == item.id ? nil : item.id } }
                }
                FeedbackField(placeholder: Self.placeholder, text: $text)
            }
            .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button(Self.stay) { Haptics.tap(); dismiss() }.buttonStyle(.pill)
                Button(Self.leave) { onCancel(reason, text); dismiss() }.buttonStyle(.pillDestructive)
            }
            .padding(.horizontal, 20).padding(.vertical, 12).background(Palette.background)
        }
        .background(Palette.background.ignoresSafeArea())
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 560)
        #endif
    }
}
