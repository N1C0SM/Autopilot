import SwiftUI
import Combine
import UserNotifications

@main
struct AutopilotApp: App {
    @StateObject private var session = SessionModel()
    #if os(iOS)
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif

    init() {
        // El medidor de gráficos de Apple (iPhone en modo desarrollador) se pintaba encima de la cara de la pantera.
        setenv("MTL_HUD_ENABLED", "0", 1)
        // Antes del primer fotograma: registrarlos después repintaba la pantalla recién abierta.
        InterFont.register()
        FigureFont.register()
        #if os(iOS)
        // El tramo activo del control segmentado: neutro, como en iOS.
        let segments = UISegmentedControl.appearance()
        segments.selectedSegmentTintColor = UIColor(Palette.segment)
        segments.setTitleTextAttributes([.foregroundColor: UIColor(Palette.foreground)], for: .selected)
        #endif
        #if os(iOS)
        UNUserNotificationCenter.current().delegate = NoticePresenter.shared
        // Botones de la Live Activity con la pantalla del entreno cerrada (o la app sin abrir).
        LiveActivityCommand.headlessHandler = { WorkoutActivityController.shared.handleHeadless($0) }
        #endif
    }


    #if os(iOS)
    private func handleLiveActivityCommand() {
        guard let cmd = LiveActivityCommand.dequeue() else { return }
        // Antes «pausa» enviaba `.finishWorkout` (terminaba el entreno) y −15 s restaba 30: corregido.
        switch cmd {
        case .skipRest:    NotificationCenter.default.post(name: .skipRest, object: nil)
        case .restPlus:    NotificationCenter.default.post(name: .liveRestPlus, object: nil)
        case .completeSet: NotificationCenter.default.post(name: .liveCompleteSet, object: nil)
        case .weightUp, .weightDown, .repsUp, .repsDown:
            NotificationCenter.default.post(name: .liveNudge, object: cmd.rawValue)
        }
    }
    #endif
    @StateObject private var accounts = AccountStore.shared
    @AppStorage("appearance") private var appearance: String = "dark"

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .environmentObject(accounts)
                // Desde los widgets: directo al entreno o a tus comidas (también con la app cerrada).
                .onOpenURL { url in
                    guard url.scheme == "autopilot" else { return }
                    if url.host() == "entrenar" {
                        HomeView.pendingStartToday = true
                        NotificationCenter.default.post(name: .startTodayWorkout, object: nil)
                    } else if url.host() == "dinero" {
                        #if os(iOS)
                        QuickAction.request("dinero")
                        #endif
                    } else if url.host() == "comer" {
                        // En frío, la app se monta un instante después que el logo.
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(300))
                            NotificationCenter.default.post(name: .goToSection, object: NutritionAccess.shared.isOn ? AppSection.nutrition : AppSection.home)
                        }
                    }
                }
                .tint(Palette.gold)
                .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
                .toggleStyle(TrailingSwitchStyle())
                #if os(macOS)
                // En el Mac, un botón sin estilo lleva una caja gris detrás: aquí se ve solo el texto, como en el iPhone.
                .buttonStyle(.borderless)
                #endif
                .task {
                    await session.start()
                    // Entrenos terminados sin conexión: se suben al abrir (y al volver la red, solos).
                    await PendingWorkouts.shared.flush()
                }
                // Fotos de marca: se piden al arrancar y otra vez al entrar con otra cuenta.
                .task(id: session.userId) { await BrandPhotos.shared.refresh(force: session.userId != nil) }
                // Admin → Ejercicios se relee al abrir y al volver: fotos, animaciones y clips
                // administrados aparecen sin reinstalar la app.
                .syncExerciseLibrary()
                #if os(iOS)
                // Menú del icono (mantener pulsado): se ejecuta en cuanto la sesión está leída.
                .task(id: session.ready) { await QuickAction.run(session) }
                .onReceive(NotificationCenter.default.publisher(for: .quickAction)) { _ in Task { await QuickAction.run(session) } }
                .task(id: QuickAction.menuKey(session, accounts)) { QuickAction.refreshMenu(session, accounts) }
                // Comandos de la Live Activity: el intent los escribe en el App Group.
                // Se ejecutan al volver al primer plano y también cuando el App Group cambia,
                // para que los botones de la isla funcionen aunque la app ya esté abierta.
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                    handleLiveActivityCommand()
                    WorkoutActivityController.shared.reconcile(userId: session.userIdString)
                    Task { await NoticeAlerts.check() }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in NoticeAlerts.schedule() }
                // Sin Live Activities fantasma: al arrancar y al cambiar de cuenta se cierran las que ya
                // no tienen un entreno a medias detrás.
                .task(id: session.userId) {
                    guard session.userId != nil else { return }
                    WorkoutActivityController.shared.reconcile(userId: session.userIdString)
                    await NoticeAlerts.check()
                }
                // Guardar el entreno escribe en `UserDefaults` fuera del hilo principal: el aviso se recoge
                // en el principal (antes, aviso morado «Publishing changes from background threads»).
                .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: DispatchQueue.main)) { _ in
                    handleLiveActivityCommand()
                }
                // El botón de la Live Activity se ejecuta en la app (en segundo plano): se aplica ya.
                .onReceive(NotificationCenter.default.publisher(for: LiveActivityCommand.notification).receive(on: DispatchQueue.main)) { _ in
                    handleLiveActivityCommand()
                }
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1200, height: 820)
        .commands { AppCommands(session: session) }
        #else
        .backgroundTask(.appRefresh(NoticeAlerts.task)) {
            NoticeAlerts.schedule()
            await NoticeAlerts.check()
        }
        #endif
    }
}

#if os(macOS)
/// Menús propios del Mac, con atajos de teclado. Las secciones de «Ir» siguen el rol de la cuenta.
struct AppCommands: Commands {
    @ObservedObject var session: SessionModel

    private var sections: [AppSection] {
        switch session.role {
        case .admin: AppSection.adminGroups.flatMap(\.items)
        case .trainer: AppSection.trainerSections
        case .user: AppSection.userSections
        }
    }

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("Acerca de Autopilot") {
                NSApplication.shared.orderFrontStandardAboutPanel(options: [
                    .applicationName: "Autopilot",
                    .credits: NSAttributedString(string: "Tu plan de entrenamiento y nutrición, en piloto automático."),
                ])
            }
        }
        CommandGroup(replacing: .newItem) {}
        SidebarCommands()
        ToolbarCommands()

        CommandGroup(after: .sidebar) {
            Button("Actualizar") { post(.refreshSection) }
                .keyboardShortcut("r", modifiers: .command)
        }

        CommandMenu("Ir") {
            if session.role == .admin {
                ForEach(AppSection.adminGroups, id: \.label) { group in
                    Section(group.label) {
                        ForEach(group.items) { item in sectionButton(item) }
                    }
                }
            } else {
                ForEach(sections) { item in sectionButton(item) }
            }
        }

        CommandMenu("Entreno") {
            Button("Empezar entreno de hoy") { post(.startTodayWorkout) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(session.role != .user)
            Button("Terminar entreno") { post(.finishWorkout) }
                .keyboardShortcut(.return, modifiers: .command)
            Divider()
            Button("Saltar descanso") { post(.skipRest) }
                .keyboardShortcut("s", modifiers: [.command, .option])
            Button("Sumar 15 s al descanso") { post(.restPlus) }
                .keyboardShortcut("+", modifiers: [.command, .option])
            Button("Restar 15 s al descanso") { post(.restMinus) }
                .keyboardShortcut("-", modifiers: [.command, .option])
        }

        CommandMenu("Cuenta") {
            Button("Mi cuenta") { NotificationCenter.default.post(name: .goToSection, object: session.role == .admin ? AppSection.account : AppSection.settings) }
                .keyboardShortcut(",", modifiers: [.command, .shift])
            Button("Cambiar de cuenta…") { session.showPicker = true }
                .keyboardShortcut("u", modifiers: [.command, .shift])
            Button("Añadir otra cuenta…") { session.addAnotherAccount() }
            Divider()
            Button("Cerrar sesión") { Task { await session.signOut() } }
                .keyboardShortcut("q", modifiers: [.command, .shift])
        }

        CommandGroup(replacing: .help) {
            Link("Ayuda de Autopilot", destination: URL(string: "https://autopilotplan.com/preguntas-frecuentes")!)
            Link("Abrir la web", destination: URL(string: "https://autopilotplan.com")!)
            Divider()
            Link("Privacidad", destination: URL(string: "https://autopilotplan.com/legal/privacidad")!)
            Link("Términos", destination: URL(string: "https://autopilotplan.com/legal/terminos")!)
        }
    }

    @ViewBuilder private func sectionButton(_ item: AppSection) -> some View {
        let index = sections.firstIndex(of: item) ?? 99
        if index < 9 {
            Button(item.title) { NotificationCenter.default.post(name: .goToSection, object: item) }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
        } else {
            Button(item.title) { NotificationCenter.default.post(name: .goToSection, object: item) }
        }
    }

    private func post(_ name: Notification.Name) { NotificationCenter.default.post(name: name, object: nil) }
}
#endif

#if os(iOS)
/// Mantener pulsado el icono de la app: entrenar, administrar (si la cuenta es admin) y entrar en otra cuenta guardada.
@MainActor
enum QuickAction {
    private static var pending: String?

    static func request(_ type: String) {
        pending = type
        NotificationCenter.default.post(name: .quickAction, object: nil)
    }

    static func menuKey(_ session: SessionModel, _ accounts: AccountStore) -> String {
        "\(session.userIdString ?? "")|\(session.isAdminAccount)|" + accounts.accounts.map { "\($0.id)\($0.name)\($0.expired)" }.joined()
    }

    static func refreshMenu(_ session: SessionModel, _ accounts: AccountStore) {
        func item(_ type: String, _ title: String, _ detail: String?, _ symbol: String) -> UIApplicationShortcutItem {
            UIApplicationShortcutItem(type: type, localizedTitle: title, localizedSubtitle: detail, icon: UIApplicationShortcutIcon(systemImageName: symbol))
        }
        var items: [UIApplicationShortcutItem] = []
        if session.userIdString != nil {
            items.append(item("entrenar", session.isAdminAccount ? "Entrenar" : "Empezar entreno", nil, "dumbbell"))
            if session.isAdminAccount { items.append(item("administrar", "Administrar", nil, "square.grid.2x2")) }
        }
        items += accounts.accounts.filter { $0.id != session.userIdString && !$0.expired }.map { item("cuenta:\($0.id)", $0.name, $0.email, "person.crop.circle") }
        // iOS enseña cuatro como mucho.
        UIApplication.shared.shortcutItems = Array(items.prefix(4))
    }

    static func run(_ session: SessionModel) async {
        guard session.ready, let type = pending else { return }
        pending = nil
        switch type {
        case "entrenar":
            if session.isAdminAccount { session.setTraining(true) } else {
                HomeView.pendingStartToday = true
                NotificationCenter.default.post(name: .startTodayWorkout, object: nil)
            }
        case "administrar": session.setTraining(false)
        case "dinero":
            guard session.isAdminAccount else { return }
            MainShell.pendingAdminPage = .adminMoney
            // Si estaba entrenando, el panel la abre al aparecer; si ya está delante, ahora.
            if session.role == .admin { NotificationCenter.default.post(name: .adminPage, object: nil) } else { session.setTraining(false) }
        default:
            guard type.hasPrefix("cuenta:") else { return }
            let store = AccountStore.shared
            guard let target = store.accounts.first(where: { $0.id == String(type.dropFirst("cuenta:".count)) }), target.id != session.userIdString else { return }
            // Con contraseña o caducada, se pide en «¿Quién entrena?».
            guard !target.requirePassword, !target.expired else { session.showPicker = true; return }
            switch await store.switchTo(target.id) {
            case .ok: await session.switched()
            case .offline: Haptics.error()
            default: session.showPicker = true
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connecting: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { QuickAction.request(item.type) }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connecting.role)
        configuration.delegateClass = QuickActionScene.self
        return configuration
    }
}

final class QuickActionScene: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor item: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        QuickAction.request(item.type)
        completionHandler(true)
    }
}
#endif

extension Notification.Name {
    static let quickAction = Notification.Name("autopilot.quickAction")
    static let adminPage = Notification.Name("autopilot.adminPage")
    static let goToSection = Notification.Name("autopilot.goToSection")
    static let refreshSection = Notification.Name("autopilot.refresh")
    static let startTodayWorkout = Notification.Name("autopilot.startToday")
    /// Abre el entreno a medias guardado (la barra flotante de abajo).
    static let resumeActiveWorkout = Notification.Name("autopilot.resumeActive")
    static let startWorkoutDay = Notification.Name("autopilot.startDay")
    static let finishWorkout = Notification.Name("autopilot.finishWorkout")
    static let skipRest = Notification.Name("autopilot.skipRest")
    static let restPlus = Notification.Name("autopilot.restPlus")
    static let restMinus = Notification.Name("autopilot.restMinus")
    /// Desde la Live Activity: +15 s de descanso y marcar la siguiente serie.
    static let liveRestPlus = Notification.Name("autopilot.liveRestPlus")
    static let liveNudge = Notification.Name("autopilot.liveNudge")
    static let liveCompleteSet = Notification.Name("autopilot.liveCompleteSet")
}
