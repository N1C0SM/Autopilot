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
    @EnvironmentObject private var session: SessionModel
    @EnvironmentObject private var accounts: AccountStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var avatar: String?
    @State private var namePublic = false
    @State private var avatarPublic = false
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
    @State private var workoutView = UserDefaults.standard.string(forKey: "workout-view") ?? "focus"
    @State private var workoutLayout = UserDefaults.standard.string(forKey: "workout-layout") ?? "rows"
    @AppStorage("appearance") private var appearance: String = "system"
    @AppStorage(HabitReminders.enabledKey) private var trainingReminders = true
    @State private var photo: PhotosPickerItem?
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
    /// Igual que la web: «training» = Plus; «full», «transform», «personal» = Coach.
    private var planName: String { ["full", "transform", "personal"].contains(subTier ?? "") ? "Coach" : subTier == "training" ? "Plus" : "Free" }
    private var paid: Bool { planName != "Free" }
    private var subActive: Bool { subStatus == "active" || subStatus == "trialing" }
    /// Plus o Coach pagado y en vigor, igual que `hasCoaching` (entitlements.ts). Sin esto,
    /// Ajustes no enseña nada de comida: eso llega con Plus y su propio onboarding.
    private var hasPlus: Bool {
        guard paymentPaid, paid else { return false }
        return oneTimePurchase || (subActive && (subEnd.map { $0 > Date() } ?? true))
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
    private static let rests = [(45, "45 s"), (60, "1 min"), (90, "1.5 min"), (120, "2 min"), (180, "3 min")]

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
        let accessory = trailing()
        return Button {
            Haptics.tap()
            openPage = target
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.gold)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(title).font(.apBody).foregroundStyle(Palette.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                accessory
                DisclosureChevron()
                    .foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Índice agrupado de Ajustes, como `SettingsPanel.tsx`: solo títulos; cada fila abre su sección en su pantalla.
    @ViewBuilder private var hub: some View {
        group("Mi cuenta") {
            hubRow("person", "Perfil", to: .perfil)
            hubRow("target", "Tus datos y objetivo", to: .datos)
            // Siempre en su sitio (antes aparecía al llegar la ficha y empujaba las filas de debajo).
            // El plan va en una insignia; hasta saberlo, un hueco del mismo tamaño.
            hubRow("crown", "Mi plan", to: .plan) {
                SubscriptionBadge(name: planKnown ? planName : nil, paid: paid)
            }
            hubRow("person.2", "Cuentas en este dispositivo", to: .cuentas)
        }
        group("Preferencias") {
            hubRow("dumbbell", "Tu forma de entrenar", to: .entreno)
            hubRow("moon", "Apariencia", to: .apariencia)
            hubRow("key", "Contraseña", to: .contrasena)
        }
        group("Privacidad y legal") {
            hubRow("checkmark.shield", "Privacidad y mis datos", to: .privacidad)
            hubRow("doc.text", "Legal", to: .legal)
        }
    }

    // MARK: Secciones (cada fila del índice abre la suya en su propia pantalla)

    @ViewBuilder private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Modo de apariencia").sectionKicker().accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                ForEach([("light", "Claro", "sun.max"), ("dark", "Oscuro", "moon"), ("system", "Sistema", "iphone")], id: \.0) { mode in
                    let on = appearance == mode.0
                    Button { appearance = mode.0; Haptics.selection() } label: {
                        VStack(spacing: 8) {
                            Image(systemName: mode.2).font(.system(size: 22)).foregroundStyle(on ? Palette.gold : Palette.foreground)
                            Text(mode.1).font(.apSubhead.weight(on ? .semibold : .regular)).foregroundStyle(Palette.foreground)
                        }
                        .frame(maxWidth: .infinity, minHeight: 84)
                        .surface(Radius.tile)
                        .overlay(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous)
                            .strokeBorder(on ? Palette.gold : .clear, lineWidth: 2))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Text("Sistema sigue la apariencia configurada en tu dispositivo.").font(.apFootnote).foregroundStyle(Palette.muted)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Modo de color")
        group("") {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Palette.gold, lineWidth: 2).frame(width: 30, height: 46)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Vista previa").font(.apHeadline)
                    Text("Así se verá la app con tu configuración actual.").font(.apFootnote).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 72)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var profileSection: some View {
                // «Editar perfil» (ref. 10): la foto con su cámara arriba y los campos en tarjetas con la etiqueta encima.
                header
                VStack(alignment: .leading, spacing: 10) {
                    labeledField("Nombre") {
                        TextField("Tu nombre", text: $name).textFieldStyle(.plain)
                            #if os(iOS)
                            .textInputAutocapitalization(.words)
                            #endif
                    }
                    labeledField("Correo") {
                        Text(session.session?.user.email ?? "").foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle)
                    }
                    Button { Task { await saveProfile() } } label: { Text("Guardar cambios") }
                        .buttonStyle(.pill).disabled(busy).padding(.top, 6)
                }

                group("Privacidad", footer: "Esto decide qué pueden ver los demás.") {
                    toggleRow("Nombre público", "Si está apagado, se muestran solo tus iniciales.", namePublicBinding)
                    toggleRow("Foto de perfil pública", "Si está apagado, se muestra un icono genérico.", avatarPublicBinding)
                }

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
                                // El check cuadrado de las series y las comidas (rediseño 12-2026).
                                ZStack {
                                    if goal == value {
                                        Circle().fill(Palette.gold)
                                        Image(systemName: "checkmark").resizable().scaledToFit().frame(width: 13, height: 13)
                                            .foregroundStyle(Palette.onGold)
                                    } else {
                                        Circle().strokeBorder(Palette.muted.opacity(0.5), lineWidth: 1.5)
                                    }
                                }
                                .frame(width: 24, height: 24).accessibilityHidden(true)
                            }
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
                    if !hasPlus { actionRow("Guardar datos") { await saveData() } }
                }
                // Deportes (calendario) es avanzado: fuera de Ajustes. Lo de comida, solo con Plus.
                if hasPlus {
                group("Lo que te gusta") {
                    FoodChips(options: FoodPrefs.likes, isOn: { FoodPrefs.readLikes(nutritionPrefs).contains($0) }) { v in
                        nutritionPrefs = FoodPrefs.writeLikes(nutritionPrefs, FoodPrefs.toggle(FoodPrefs.readLikes(nutritionPrefs), v))
                    }
                }
                group("Lo que no comes") {
                    FoodChips(options: FoodPrefs.avoid, isOn: { v in FoodPrefs.split(allergies).contains { $0.lowercased() == v.lowercased() } }) { v in
                        allergies = FoodPrefs.toggle(FoodPrefs.split(allergies), v).joined(separator: ", ")
                    }
                }
                group("Preferencias nutricionales") { TextField("Vegetariano, sin lactosa…", text: $nutritionPrefs, axis: .vertical).textFieldStyle(.plain).frame(minHeight: 44) }
                group("Alergias y otros alimentos a evitar") {
                    TextField("Frutos secos, marisco…", text: $allergies, axis: .vertical).textFieldStyle(.plain).frame(minHeight: 44)
                    actionRow("Guardar datos") { await saveData() }
                }
                }

    }

    @ViewBuilder private var trainingSection: some View {

                group("", footer: "Elige cuánto quieres descansar al marcar una serie. El temporizador se inicia solo durante tu entreno. La disposición cambia cómo se organizan las tarjetas, no la vista «Ejercicio a ejercicio».") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Vista del entrenamiento").font(.apBody)
                        SegmentedPill(options: ["Lista vertical", "Ejercicio a ejercicio"], selection: Binding(
                            get: { workoutView == "focus" ? 1 : 0 },
                            set: { workoutView = $0 == 1 ? "focus" : "list"; UserDefaults.standard.set(workoutView, forKey: "workout-view") }))
                    }
                    .padding(.vertical, 6)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Disposición de los ejercicios").font(.apBody)
                        SegmentedPill(options: ["En filas", "En columnas"], selection: Binding(
                            get: { workoutLayout == "columns" ? 1 : 0 },
                            set: { workoutLayout = $0 == 1 ? "columns" : "rows"; UserDefaults.standard.set(workoutLayout, forKey: "workout-layout") }))
                    }
                    .padding(.vertical, 6)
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
                #if os(iOS)
                group("Recordatorios") {
                    toggleRow("Avisarme de entrenar", "Tus días habituales, poco antes de tu hora, y si tu racha peligra.",
                              Binding(get: { trainingReminders }, set: { setTrainingReminders($0) }))
                }
                #endif

    }

    #if os(iOS)
    /// Encender pide el permiso si falta; si está denegado, se queda apagado y se dice dónde darlo.
    private func setTrainingReminders(_ on: Bool) {
        Haptics.selection()
        trainingReminders = on
        guard on else { HabitReminders.clear(); return }
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            if !granted {
                trainingReminders = false
                show("Activa las notificaciones de Autopilot en los Ajustes del iPhone")
            }
        }
    }
    #endif

    @ViewBuilder private var passwordSection: some View {
                pageHero("lock", "Protege tu cuenta", "Gestiona tu contraseña y la seguridad de tu cuenta.")

                group("Cambiar contraseña") {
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
                    group("Suscripción") {
                        HStack(spacing: 14) {
                            Image(systemName: "crown").font(.system(size: 22)).foregroundStyle(Palette.gold)
                                .frame(width: 52, height: 52)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.gold.opacity(0.14)))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Autopilot \(planName)").font(.heading(24, relativeTo: .title2))
                                    .foregroundStyle(paid ? Palette.gold : Palette.foreground)
                                Text(subActive ? (subStatus == "trialing" ? "Prueba gratuita activa" : "Suscripción activa") : paid ? "Acceso activo (pago único)" : "Cuenta Free")
                                    .font(.apFootnote).foregroundStyle(Palette.muted)
                            }
                        }
                        .frame(minHeight: 76)
                        if subActive, let end = subEnd {
                            row(subStatus == "trialing" ? "Fin de la prueba" : "Próxima renovación") {
                                Text(end.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es_ES")))).foregroundStyle(Palette.muted)
                            }
                        }
                    }
                    if subActive {
                        // Se cancela aquí mismo (como pide Apple): sin portales externos ni correos.
                        group("", footer: "Mantienes el acceso hasta el final del periodo que ya has pagado y no se te volverá a cobrar.") {
                            Button { Haptics.warning(); confirmingCancel = true } label: {
                                HStack {
                                    Text(cancelling ? "Cancelando…" : "Cancelar suscripción").font(.apBody).foregroundStyle(Palette.destructive)
                                    Spacer()
                                    if cancelling { BrandLoader(size: 16) }
                                }
                                .frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).disabled(cancelling)
                        }
                        .confirmationDialog("¿Cancelar tu suscripción?", isPresented: $confirmingCancel, titleVisibility: .visible) {
                            Button("Sí, cancelar suscripción", role: .destructive) { Task { await cancelSubscription() } }
                            Button("Volver", role: .cancel) {}
                        } message: {
                            Text("Mantienes el acceso hasta el final del periodo que ya has pagado y no se te volverá a cobrar.")
                        }
                    }
                    if !paid {
                        // Quien no tiene Plus ve qué incluye (lo mismo que la web), no solo «Cuenta Free».
                        Button { Haptics.tap(); plusOpen = true } label: { Text("Probar Plus 7 días gratis") }
                            .buttonStyle(.pill)
                            .sheet(isPresented: $plusOpen) { PlusView() }
                        group("Qué incluye Plus", footer: "Plus · 14,99 € al mes · 7 días de prueba gratis.") {
                            ForEach(PlusPerks.all, id: \.self) { perk in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Image(systemName: "checkmark.circle.fill").font(.system(size: 17)).foregroundStyle(Palette.gold)
                                        .accessibilityHidden(true)
                                    Text(perk).font(.apBody).foregroundStyle(Palette.foreground)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 6)
                            }
                        }
                    }
                }

    }

    @ViewBuilder private var privacySection: some View {
                pageHero("lock.shield", "Tu privacidad, bajo control", "Tú decides qué datos compartes y cómo se utilizan en Autopilot.")

                group("Privacidad y mis datos", footer: "Conforme al RGPD tienes derecho a acceder, portar y eliminar tus datos en cualquier momento.") {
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

                group("") {
                    linkRow("Términos", "https://autopilotplan.com/legal/terminos")
                    linkRow("Cookies", "https://autopilotplan.com/legal/cookies")
                    linkRow("Disclaimer médico", "https://autopilotplan.com/legal/disclaimer-medico")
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
        VStack(spacing: 12) {
            Button { Task { await session.signOut() } } label: {
                Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right")
                    .font(.apHeadline).foregroundStyle(Palette.destructive)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).fill(Palette.destructive.opacity(0.1)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { Haptics.tap(); deletePage = true } label: {
                Text("Eliminar cuenta").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Abre la pantalla para eliminar tu cuenta")
        }
        .navigationDestination(isPresented: $deletePage) { deleteAccountPage.plainBackButton() }
    }

    /// «Eliminar cuenta» (ref. 11 · 8): qué se borra, el botón rojo con confirmación y «Cerrar sesión».
    private var deleteAccountPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                pageHero("trash", "Eliminar tu cuenta", "Esta acción es permanente y no se podrá deshacer.", destructive: true)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Qué se eliminará").font(.apHeadline)
                    ForEach(["Tu perfil y configuración.", "Todos tus entrenos, progreso y récords.", "Tu histórico de nutrición.",
                             "Tus escaneos y fotografías.", "La información de tu suscripción."], id: \.self) { item in
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.gold)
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
        case .datos: dataSection
        case .plan: planSection
        case .entreno: trainingSection
        case .apariencia: appearanceSection
        case .contrasena: passwordSection
        case .privacidad: privacySection
        case .legal: legalSection
        case .cuentas: accountsSection
        }
    }

    /// Pantalla de una sección: su contenido con el mismo lienzo, aviso y teclado que el índice.
    private func page(_ page: SettingsPage) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                sections(page)
            }
                .padding(.horizontal, pagePadding).padding(.top, 8).padding(.bottom, 16)
                // En el iPad y el Mac, la misma columna centrada de 680 que la web ancha.
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity)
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
                    // La misma cabecera que Entreno y Progreso: antetítulo gris y título grande.
                    ScreenHeader(kicker: "Tu cuenta", title: "Ajustes").padding(.bottom, -12)
                    header
                    hub
                }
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
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // El título va grande en la página (rediseño 12-2026), no el de iOS.
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        }
        .plainBackButton()
        #endif
        .navigationDestination(item: $openPage) { page($0).plainBackButton() }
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
            let url = Backend.url.appendingPathComponent("storage/v1/object/public/avatars/\(path)").absoluteString + "?t=\(Int(Date().timeIntervalSince1970))"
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
        } catch let e {
            Haptics.error()
            print("AVATAR UPLOAD ERROR: \(e)")
            show("No se pudo subir la foto: \(e.localizedDescription)")
        }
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
                    Circle().fill(Palette.gold)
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
                    AvatarView(name: name.isEmpty ? "?" : name, url: avatar, size: 64)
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
                        .lineLimit(1).accessibilityAddTraits(.isHeader)
                    Text(session.session?.user.email ?? "").font(.apFootnote).foregroundStyle(Palette.muted)
                        .lineLimit(1).truncationMode(.middle)
                    if planKnown, !isAdmin {
                        Label("Autopilot \(planName)", systemImage: "crown.fill")
                            .font(.apCaption.weight(.bold))
                            .foregroundStyle(paid ? Palette.onGold : Palette.gold)
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Capsule().fill(paid ? Palette.gold : Palette.gold.opacity(0.14)))
                            .padding(.top, 3)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(Radius.card)

            if planKnown, !paid, !isAdmin {
                Button { Haptics.tap(); headerPlusOpen = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "sparkles").font(.system(size: 17, weight: .bold)).foregroundStyle(Palette.onGold)
                            .frame(width: 44, height: 44).background(Palette.gold, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pásate a Plus").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
                            Text("Comidas, escáner completo y más · 7 días gratis").font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
                    }
                    .padding(14)
                    .background {
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                            .fill(LinearGradient(colors: [Palette.gold.opacity(0.2), Palette.gold.opacity(0.04)], startPoint: .leading, endPoint: .trailing))
                    }
                    .surface(Radius.card)
                }
                .buttonStyle(.pressableCard(scale: 0.98))
                .sheet(isPresented: $headerPlusOpen) { PlusView() }
            }
        }
    }

    /// Campo de «Editar perfil»: etiqueta pequeña encima y el valor dentro de una tarjeta.
    private func labeledField<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted)
            content().font(.apBody)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.chip)
        .accessibilityElement(children: .contain)
    }

    /// Cabecera de una subpantalla de Ajustes (ref. 10/11): icono dorado en su losa, titular y una línea.
    private func pageHero(_ symbol: String, _ title: String, _ message: String, destructive: Bool = false) -> some View {
        let tint = destructive ? Palette.destructive : Palette.gold
        return VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 28, weight: .regular)).foregroundStyle(tint)
                .frame(width: 64, height: 64)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(tint.opacity(0.14)))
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
            // Se ve en mayúsculas, pero VoiceOver lee el título natural y lo usa como cabecera
            // para navegar entre secciones.
            if !title.isEmpty {
                Text(title).sectionKicker()
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) {
                _VariadicView.Tree(SeparatedLayout()) { content() }
            }
            // Profundidad (12-2026): cada grupo en su tarjeta, como los Ajustes de iOS.
            .padding(.horizontal, 16)
            .surface(Radius.card)
            .accessibilityElement(children: .contain)
            if let footer { Text(footer).font(.apFootnote).foregroundStyle(Palette.muted) }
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
    private func cancelSubscription() async {
        cancelling = true
        defer { cancelling = false }
        struct Reply: Decodable { let canceled: Bool?; let error: String? }
        do {
            let reply: Reply = try await Backend.client.functions.invoke("cancel-subscription")
            if reply.error != nil { throw URLError(.badServerResponse) }
            if reply.canceled == true {
                Haptics.success(); show("Suscripción cancelada. Mantienes el acceso hasta el final del periodo.")
                await load(clear: false)
            } else {
                show("Tu acceso lo gestiona tu entrenador. Escríbenos y lo cancelamos.")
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

    /// El teclado numérico de iOS no tiene tecla para cerrarse: se baja a mano desde «Listo».
    private func dismissKeyboard() {
        #if os(iOS)
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        #endif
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
            Haptics.success(); show("Perfil guardado")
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
        struct Avail: Encodable { let days: Int?; let hours: Double?; let auto_calculated: Bool }
        // Lo que no se ve aquí no se envía (deportes nunca, comida solo con Plus): un `nil` se omite
        // del JSON, así un fallo al cargar nunca borra lo guardado sin que se vea.
        struct U: Encodable { let user_id: UUID; let age: Int?; let height: Double?; let weight: Double?; let goal: String; let availability: Avail; let nutrition_preferences: String?; let allergies: String? }
        let row = U(user_id: id, age: Int(age), height: num(height), weight: num(weight), goal: goal,
                    availability: Avail(days: Int(days), hours: num(minutes).map { $0 / 60 }, auto_calculated: false),
                    nutrition_preferences: hasPlus ? nutritionPrefs : nil,
                    allergies: hasPlus ? allergies.trimmingCharacters(in: .whitespaces) : nil)
        do {
            try await Backend.client.from("onboarding").upsert(row, onConflict: "user_id").execute()
            // El peso también va al registro del día: Progreso lee su evolución de `weight_logs`.
            if let kg = num(weight), (20...300).contains(kg) { _ = await WeightLog.save(userId: id, kg: kg) }
            Haptics.success(); show("Datos guardados")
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
                Text(target.email).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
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
                if busy { BrandLoader(color: Palette.onGold) } else { Text("Entrar") }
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

/// Gustos y alimentos a evitar como chips (igual que `src/shared/lib/foodPrefs.ts`).
enum FoodPrefs {
    static let likes = ["Pollo", "Ternera", "Pescado", "Huevos", "Arroz", "Pasta", "Patata", "Legumbres",
                        "Verduras", "Fruta", "Yogur", "Avena", "Pan", "Frutos secos", "Tofu"]
    static let avoid = ["Lactosa", "Gluten", "Frutos secos", "Marisco", "Pescado", "Huevo", "Cerdo", "Carne roja",
                        "Vegetariano", "Vegano", "Picante"]
    private static let prefix = "Le gusta: "

    static func split(_ text: String) -> [String] {
        text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    static func toggle(_ list: [String], _ item: String) -> [String] {
        list.contains { $0.lowercased() == item.lowercased() } ? list.filter { $0.lowercased() != item.lowercased() } : list + [item]
    }
    static func readLikes(_ prefs: String) -> [String] {
        guard let seg = prefs.components(separatedBy: " · ").first(where: { $0.hasPrefix(prefix) }) else { return [] }
        return split(String(seg.dropFirst(prefix.count)))
    }
    static func writeLikes(_ prefs: String, _ likes: [String]) -> String {
        var parts = prefs.components(separatedBy: " · ").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix(prefix) }
        if !likes.isEmpty { parts.append(prefix + likes.joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }
}

/// Chips de selección múltiple en píldora (`ChipGroup` de la web).
struct FoodChips: View {
    let options: [String]
    let isOn: (String) -> Bool
    let onToggle: (String) -> Void

    var body: some View {
        FlowRow(spacing: 8) {
            ForEach(options, id: \.self) { o in
                let on = isOn(o)
                Button { Haptics.selection(); onToggle(o) } label: {
                    // La opción de los filtros de Ejercicios (rediseño 12-2026): texto y raya dorada si está elegida.
                    Text(o).font(.apSubhead.weight(on ? .semibold : .medium))
                        .foregroundStyle(on ? Palette.foreground : Palette.muted)
                        .padding(.trailing, 16).frame(height: 40)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(on ? Palette.gold : .clear).frame(height: 2).padding(.trailing, 16).padding(.bottom, 6)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.vertical, 10)
    }
}

/// Pantallas de Ajustes que abre el índice (como `SettingsPanel.tsx`).
enum SettingsPage: String, Identifiable, Hashable {
    case perfil, datos, plan, entreno, apariencia, contrasena, privacidad, legal, cuentas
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
        case .datos: "Tus datos y objetivo"
        case .plan: "Mi plan"
        case .entreno: "Tu forma de entrenar"
        case .apariencia: "Apariencia"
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

/// Trazas solo en desarrollo: en la versión de la App Store no se escribe nada en el registro.
fileprivate func print(_ message: @autoclosure () -> String) {
    #if DEBUG
    Swift.print(message())
    #endif
}


// MARK: - Plus y documentos legales

/// Lo que incluye Plus (igual que `TIERS.training.features` en la web).
enum PlusPerks {
    static let all = [
        "Todo lo de Free",
        "Escáner completo: composición, músculos, postura, protocolo y tu yo futuro",
        "Comidas de cada día según tus gustos y alergias",
        "Progresión de cargas calculada con tus registros",
        "Estadísticas avanzadas de tu evolución",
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
                                        Circle().fill(Palette.gold).frame(width: 5, height: 5).accessibilityHidden(true)
                                        Text(item).font(.apBody).foregroundStyle(Palette.foreground.opacity(0.85))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: 680, alignment: .leading)
                    .frame(maxWidth: .infinity)
                } else {
                    Text("No se pudo abrir el documento.").font(.apBody).foregroundStyle(Palette.muted).padding(40)
                }
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hecho") { dismiss() }.foregroundStyle(Palette.gold)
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
    @Published private(set) var purchasing = false
    @Published var message: String?

    func load() async {
        guard !loaded else { return }
        product = try? await Product.products(for: [Self.productID]).first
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

    func restore() async {
        do { try await AppStore.sync(); message = "Compras restauradas." } catch { message = "No se pudieron restaurar las compras." }
    }
}

/// Pantalla de Plus, como las de Hevy o Symmetry: qué ganas, precio claro, prueba gratis y legales.
struct PlusView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var store = PlusStore.shared
    @State private var legalDoc: LegalDocKey?
    @State private var done = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ZStack(alignment: .bottomLeading) {
                        // La foto llena un marco fijo: con scaledToFill suelto, su ancho empujaba toda la pantalla fuera.
                        Color.clear.frame(height: 260).frame(maxWidth: .infinity)
                            .overlay { Image("cover-2").resizable().scaledToFill() }
                            .clipped()
                            .overlay(LinearGradient(colors: [.clear, Palette.background], startPoint: .center, endPoint: .bottom))
                        VStack(alignment: .leading, spacing: 8) {
                            PlusBadge()
                            Text("Autopilot Plus").font(.heading(36, relativeTo: .largeTitle)).foregroundStyle(Palette.foreground)
                            Text("Te dice qué comer y cuánto subir.").font(.apBody).foregroundStyle(Palette.muted)
                        }
                        .padding(.horizontal, 20)
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(Array(PlusPerks.all.dropFirst().enumerated()), id: \.offset) { _, perk in
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(Palette.gold)
                                    .accessibilityHidden(true)
                                Text(perk).font(.apBody).foregroundStyle(Palette.foreground).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    VStack(spacing: 10) {
                        Text(priceLine).font(.apSubhead).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                        Button {
                            Task { if await store.purchase() { Haptics.success(); done = true } }
                        } label: {
                            Text(store.purchasing ? "Un momento…" : "Empezar prueba gratis")
                                .font(.apHeadline).foregroundStyle(Palette.onGold)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(Palette.gold.opacity(store.product == nil ? 0.4 : 1), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(store.product == nil || store.purchasing)
                        if store.loaded && store.product == nil {
                            Text("Muy pronto podrás activarlo desde aquí con tu cuenta de Apple.")
                                .font(.apFootnote).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                        }
                        if let message = store.message {
                            Text(message).font(.apFootnote).foregroundStyle(Palette.muted)
                        }
                        Text("Se renueva cada mes hasta que lo canceles. Puedes cancelarlo cuando quieras en Ajustes › Mi plan o en los ajustes de tu cuenta de Apple.")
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
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
                }
            }
            .ignoresSafeArea(edges: .top)
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 34, height: 34).background(.black.opacity(0.45), in: Circle())
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar")
            .padding(.trailing, 12).padding(.top, 8)
        }
        .background(Palette.background.ignoresSafeArea())
        .task { await store.load() }
        .sheet(item: $legalDoc) { key in LegalDocView(key: key.id) }
        .alert("¡Bienvenido a Plus!", isPresented: $done) {
            Button("Empezar") { dismiss() }
        } message: { Text("Tu prueba de 7 días ha empezado.") }
    }

    private var priceLine: String {
        if let product = store.product { return "7 días gratis, después \(product.displayPrice) al mes" }
        return "7 días gratis, después 14,99 € al mes"
    }
}
