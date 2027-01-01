import SwiftUI
import Foundation
import Combine

/// Secciones de la app. Admin usa los mismos grupos que `src/app/components/admin/adminNav.ts`.
enum AppSection: String, CaseIterable, Identifiable, Hashable {
    // Usuario
    // `train` (Entrenar) no es pestaña ni fila de la barra lateral, como en la web: se llega desde Hoy.
    case home, train, library, progress, nutrition, scan, settings
    // Entrenador
    case trainerClients, trainerProfile
    // Admin
    case adminDashboard, adminManage, adminAlerts, adminMetrics, adminAcquisition, adminRoadmap, adminUsers, adminTrainers, adminReminders,
         adminExercises, adminRoutines, adminRules, adminPhysiques, adminDrive, adminLanding, adminBlog, adminEmails,
         adminProducts, adminPayments, adminMoney, adminLook, adminFeedback, account

    var id: String { rawValue }

    /// Barra lateral de la web (UserSidebar): Hoy, Entreno, Progreso y Ajustes, como en el iPhone.
    static let userSections: [AppSection] = [.home, .train, .progress, .settings]
    /// Pestañas del iPhone (MobileTabBar): Hoy, Entreno y Progreso. Ajustes se abre con tu foto, en Hoy.
    static let userTabs: [AppSection] = [.home, .train, .progress]
    /// Con Plus, Nutrición es una más, detrás de Entreno (en la barra del iPhone y en la lateral del Mac).
    static func withNutrition(_ sections: [AppSection], _ on: Bool) -> [AppSection] {
        on ? sections.flatMap { $0 == .train ? [$0, .nutrition] : [$0] } : sections
    }
    static let trainerSections: [AppSection] = [.trainerClients, .trainerProfile, .settings]

    /// En ancho, la barra lateral; en el iPhone, el primer grupo son las pestañas y el resto vive en «Gestionar».
    static let adminGroups: [(label: String, items: [AppSection])] = [
        ("Cada día", [.adminDashboard, .adminUsers, .adminAlerts]),
        ("Entrenamiento", [.adminRoutines, .adminExercises, .adminRules, .adminPhysiques]),
        ("Negocio", [.adminAcquisition, .adminMoney, .adminFeedback, .adminProducts, .adminPayments, .adminReminders, .adminRoadmap]),
        ("Web y correos", [.adminLanding, .adminLook, .adminBlog, .adminDrive, .adminEmails]),
        ("Equipo", [.adminTrainers, .account]),
    ]
    /// Admin en el iPhone: tres pestañas, como la app de entrenar.
    static let adminTabs: [AppSection] = [.adminDashboard, .adminUsers, .adminManage]

    /// Qué hay dentro, en una línea (`hint` en `adminNav.ts`).
    var adminHint: String? {
        switch self {
        case .adminRoutines: "Las de Comunidad y las que envía la gente"
        case .adminExercises: "Fichas, fotos y animaciones"
        case .adminRules: "Cómo se crean las rutinas"
        case .adminPhysiques: "Los objetivos que se pueden elegir"
        case .adminAcquisition: "De dónde llegan y cuánto dejan"
        case .adminFeedback: "Lo que pide la gente y por qué cancela"
        case .adminMoney: "Lo que te queda cada mes"
        case .adminLook: "El icono de la app y las fotos de perfil"
        case .adminProducts: "Gratis, Plus y Coach"
        case .adminPayments: "De prueba o reales"
        case .adminReminders: "Correos a quien no ha pagado"
        case .adminRoadmap: "Lo que falta para lanzar"
        case .adminLanding: "Textos, fotos y claves de IA"
        case .adminBlog: "Artículos"
        case .adminDrive: "Tus archivos y los que se venden"
        case .adminEmails: "Los que envía la app"
        case .adminTrainers: "Quién puede llevar clientes"
        case .account: "Tu perfil y tus datos"
        default: nil
        }
    }

    /// Nombre en la pestaña del iPhone (como MobileTabBar).
    var tabTitle: String {
        switch self {
        case .home: "Hoy"
        case .train: "Entreno"
        case .settings: "Ajustes"
        case .progress: "Progreso"
        default: title
        }
    }

    var title: String {
        switch self {
        case .home: "Hoy"
        case .train: "Entreno"
        case .library: "Ejercicios"
        case .progress: "Progreso"
        case .nutrition: "Nutrición"
        case .scan: "Escáner"
        case .settings: "Ajustes"
        case .trainerClients: "Clientes"
        case .trainerProfile: "Mi perfil"
        case .adminDashboard: "Hoy"
        case .adminManage: "Gestionar"
        case .adminAlerts: "Avisos"
        case .adminMetrics: "Negocio"
        case .adminAcquisition: "Crecimiento"
        case .adminRoadmap: "Roadmap"
        case .adminUsers: "Usuarios"
        case .adminTrainers: "Entrenadores"
        case .adminReminders: "Recordatorios de pago"
        case .adminExercises: "Ejercicios"
        case .adminRoutines: "Rutinas"
        case .adminRules: "Reglas"
        case .adminPhysiques: "Físicos"
        case .adminDrive: "Libros"
        case .adminLanding: "Página web"
        case .adminBlog: "Blog"
        case .adminEmails: "Correos"
        case .adminProducts: "Planes y precios"
        case .adminPayments: "Pagos"
        case .adminFeedback: "Sugerencias"
        case .adminMoney: "Dinero"
        case .adminLook: "Iconos y fotos"
        case .account: "Mi cuenta"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .train: "dumbbell"
        case .library: "dumbbell.fill"
        case .progress: "cellularbars"
        case .nutrition: "fork.knife"
        case .scan: "figure.stand"
        case .settings: "gearshape.fill"
        case .trainerClients: "person.2.fill"
        case .trainerProfile: "person.crop.circle"
        case .adminDashboard: "house"
        case .adminManage: "square.grid.2x2"
        case .adminAlerts: "bell"
        case .adminMetrics: "chart.bar.xaxis"
        case .adminAcquisition: "chart.line.uptrend.xyaxis"
        case .adminRoadmap: "point.topleft.down.to.point.bottomright.curvepath"
        case .adminUsers: "person.2"
        case .adminTrainers: "person.badge.key"
        case .adminReminders: "envelope"
        case .adminExercises: "dumbbell"
        case .adminRoutines: "list.bullet.rectangle"
        case .adminRules: "slider.horizontal.3"
        case .adminPhysiques: "target"
        case .adminDrive: "folder"
        case .adminLanding: "globe"
        case .adminBlog: "doc.text"
        case .adminEmails: "envelope.open"
        case .adminProducts: "square.stack.3d.up"
        case .adminPayments: "creditcard"
        case .adminFeedback: "bubble.left"
        case .adminMoney: "eurosign.circle"
        case .adminLook: "photo.on.rectangle"
        case .account: "person.crop.circle"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var session: SessionModel

    /// Solo QA: `-previewHome` muestra el Inicio con datos de muestra sin cuenta.
    private var previewingHome: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-previewHome")
        #else
        false
        #endif
    }

    /// Solo QA: `-previewNutrition` muestra Nutrición con datos de muestra, sin cuenta.
    private var previewingNutrition: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-previewNutrition")
        #else
        false
        #endif
    }

    /// Solo QA: `-previewWorkout` abre la sesión con datos de muestra sin cuenta, para
    /// capturas del simulador. Siempre `false` en Release (la vista ni se compila).
    private var previewingWorkout: Bool {
        #if DEBUG
        session.session == nil && ProcessInfo.processInfo.arguments.contains("-previewWorkout")
        #else
        false
        #endif
    }

    /// En el iPhone, primero solo el logo: montar la app bloquea el primer fotograma y, a la vez, no se vería hasta que ya se va.
    #if os(iOS)
    @State private var mounted = false
    #else
    @State private var mounted = true
    #endif

    var body: some View {
        Group {
            if !mounted {
                LaunchCover.black.ignoresSafeArea()
            } else if previewingHome {
                #if DEBUG
                HomeView(onNavigate: { _ in })
                #endif
            } else if previewingNutrition {
                #if DEBUG
                NutritionView()
                #endif
            } else if previewingWorkout {
                #if DEBUG
                PreviewWorkoutHost()
                #endif
            } else if !session.ready {
                LaunchCover.black.ignoresSafeArea().accessibilityLabel("Autopilot")
            } else if session.showPicker {
                WhoIsTrainingView()
            } else if session.session == nil || session.addingAccount || session.finishingSignup {
                // Primer uso sin cuenta: bienvenida y cuestionario; con cuentas guardadas, el acceso.
                SignedOutView()
            } else {
                MainShell()
            }
        }
        .animation(.easeOut(duration: 0.2), value: session.session?.user.id)
        .overlay { LaunchCover(ready: session.ready, userId: session.userIdString) { mounted = true } }
    }
}

/// La misma imagen que la pantalla de carga de iOS, encima de la app mientras se prepara debajo: como en Symmetry y Hevy, el logo
/// quieto y centrado, y un fundido con la app. Con un entreno a medias o viniendo del widget se va enseguida.
private struct LaunchCover: View {
    let ready: Bool
    let userId: String?
    /// El logo ya está en pantalla: se monta la app debajo.
    let onShown: () -> Void
    /// Escrito aquí y no con el color de los recursos: `Color("LaunchBackground")` no se pintaba y el logo flotaba sobre Hoy (visto en
    /// el iPhone del dueño).
    static let black = Color(red: 0.042, green: 0.040, blue: 0.038)
    @State private var leaving = false
    @State private var gone = false

    var body: some View {
        #if os(iOS)
        if !gone {
            ZStack {
                Self.black
                Image("LaunchMark")
            }
                .compositingGroup()
                .opacity(leaving ? 0 : 1)
                .ignoresSafeArea()
                // Hasta que se ve la app, un toque no pulsa nada de debajo.
                .allowsHitTesting(!leaving)
                .accessibilityHidden(true)
                .task(id: ready) {
                    try? await Task.sleep(for: .milliseconds(60))
                    onShown()
                    guard ready else { return }
                    let hurry = HomeView.pendingStartToday || userId.flatMap { ActiveWorkout.restore(userId: $0) }?.date == LocalDate.string()
                    // Cuenta desde que la app está montada: un segundo de logo quieto y, sin tirones, el fundido.
                    try? await Task.sleep(for: .milliseconds(hurry ? 100 : 1000))
                    withAnimation(.easeInOut(duration: 0.45)) { leaving = true }
                    try? await Task.sleep(for: .milliseconds(500))
                    gone = true
                }
        }
        #endif
    }
}

#if DEBUG
/// Solo QA: lo que abre `-previewWorkout` cuando todavía no hay cuenta (por eso vive en `RootView`
/// y no en `MainShell`, que exige sesión). Arma el mismo entreno de muestra que usan las capturas
/// con cuenta (`MainShell.mockWorkout()`) y pinta `WorkoutView` directamente, sin pasar por el
/// arranque de sesión ni por Supabase. Atajo de pruebas, nunca se compila en Release.
private struct PreviewWorkoutHost: View {
    @State private var workout: ActiveWorkout?

    var body: some View {
        Group {
            if let workout {
                NavigationStack {
                    WorkoutView(workout: workout, userId: UUID()) { _ in }
                }
            } else {
                // Mismo lugar que el splash real mientras se arma el entreno de muestra.
                AppIconMark(size: 110)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground()
            }
        }
        .task {
            if workout == nil { workout = await MainShell.mockWorkout() }
        }
    }
}
#endif

/// Pestañas en iPhone; barra lateral nativa en Mac y iPad.
struct MainShell: View {
    @EnvironmentObject private var session: SessionModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selection: AppSection?
    /// Página abierta sobre cada pestaña: Nutrición, Físico y Ejercicios no son pestañas.
    @State private var pushedSections: [AppSection: AppSection] = [:]
    @ObservedObject private var nutrition = NutritionAccess.shared
    @ObservedObject private var tour = AppTourState.shared
    @Environment(\.scenePhase) private var scenePhase
    private let groupChats = GroupChats.shared
    /// La pestaña sobre la que está abierta «Amigos».
    @State private var friendsFrom: AppSection?
    private var userTabs: [AppSection] { AppSection.withNutrition(AppSection.userTabs, nutrition.tabOn) }
    /// La pestaña visible (Hoy si todavía no hay ninguna).
    private var currentTab: AppSection { selection.flatMap { userTabs.contains($0) ? $0 : nil } ?? .home }

    /// Abre una sección en el iPhone: si es pestaña, cambia a ella; si no, entra como página en `tab`.
    /// Antes se elegía como pestaña, no la pintaba nadie y la pantalla quedaba en negro.
    private func open(_ target: AppSection, from tab: AppSection) {
        if userTabs.contains(target) { selection = target } else { pushedSections[tab] = target }
    }
    /// Lo escribe Hoy: su tarjeta ya enseña «Continuar» (entonces el aviso no se repite allí).
    @AppStorage("home.showsResume") private var homeShowsResume = false
    /// Se incrementa al descartar el entreno a medias, para que la barra desaparezca al momento.
    /// Vuelve a leer el borrador solo si sus bytes cambiaron; anima únicamente cuando la barra aparece o se va.
    private func refreshResumeDraft() {
        let data = session.userIdString.flatMap { ActiveWorkout.storedData(userId: $0) }
        guard data != resumeDraftData else { return }
        resumeDraftData = data
        let next = data.flatMap { try? JSONDecoder().decode(WorkoutDraft.self, from: $0) }
        if (next == nil) != (resumeDraft == nil) {
            withAnimation(.snappy) { resumeDraft = next }
        } else {
            resumeDraft = next
        }
    }

    @MainActor private static var openedOngoing = false
    @State private var finishedOnLockScreen: ActiveWorkout?
    /// Al abrir la app con un entreno de hoy en marcha, se entra directo a él: a eso se viene. Una vez por arranque.
    private func openOngoingWorkout() {
        guard !Self.openedOngoing, session.userIdString != nil, !tour.open else { return }
        Self.openedOngoing = true
        guard let draft = resumeDraft, draft.date == LocalDate.string() else { return }
        selection = .home
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            NotificationCenter.default.post(name: .resumeActiveWorkout, object: nil)
        }
    }

    /// Entreno a medias: se guarda aquí y solo cambia cuando cambia el borrador de verdad. Antes se
    /// descodificaba en cada redibujado y cualquier ajuste guardado (de cualquier pantalla) animaba la
    /// raíz entera 250 ms después de entrar: el tirón al abrir pantallas.
    @State private var resumeDraft: WorkoutDraft?
    @State private var resumeDraftData: Data?
    @EnvironmentObject private var accounts: AccountStore
    /// Admin en el iPhone: la pestaña y la página abierta en cada una.
    @State private var adminTab: AppSection = .adminDashboard
    @State private var adminPages: [AppSection: AppSection] = [:]
    #if DEBUG
    /// Solo para capturas de QA: `-previewSummary` abre el resumen de fin de entreno.
    @State private var previewSummary = ProcessInfo.processInfo.arguments.contains("-previewSummary")
    @State private var previewTracker = ProcessInfo.processInfo.arguments.contains("-previewWorkout")
    @State private var previewWorkout: ActiveWorkout?
    #endif

    init() {
        #if DEBUG
        // Solo para capturas de QA: `-section=nutrition` abre esa pestaña al lanzar.
        if let arg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-section=") }),
           let section = AppSection(rawValue: String(arg.dropFirst("-section=".count))) {
            _selection = State(initialValue: section)
        }
        #endif
    }

    private var flatSections: [AppSection] {
        switch session.role {
        case .admin: AppSection.adminGroups.flatMap(\.items)
        case .trainer: AppSection.trainerSections
        case .user: AppSection.withNutrition(AppSection.userSections, nutrition.tabOn)
        }
    }

    private var defaultSection: AppSection { flatSections.first ?? .home }

    #if os(iOS)
    /// Pestañas del usuario en iPhone: una pila de navegación por pestaña (cada una recuerda dónde estaba) en la barra
    /// del sistema: burbuja de Liquid Glass con su lente en iOS 26, como la de Hevy. Al bajar se encoge, como en las apps de Apple.
    private var userTabsShell: some View {
        TabView(selection: Binding(get: { currentTab }, set: pick)) {
            ForEach(userTabs) { section in
                tabRoot(section)
                    // El contenido se apaga antes de llegar a la barra: nunca se lee una línea cortada detrás (como en la web).
                    .overlay(alignment: .bottom) {
                        LinearGradient(colors: [Palette.background.opacity(0), Palette.background.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 96).ignoresSafeArea(edges: .bottom).allowsHitTesting(false).accessibilityHidden(true)
                    }
                    // Dentro de cada pestaña el acento es la tinta; el amarillo dice dónde estás.
                    .tint(Palette.gold)
                    .tabItem {
                        // De línea; el elegido, relleno y en el acento.
                        if let icon = section.navIcon { Image(section == currentTab ? icon + "-fill" : icon) } else { Image(systemName: section.tabSymbol) }
                        Text(section.tabTitle)
                    }
                    .tag(section)
            }
        }
        .tint(Palette.here)
        .modifier(SteadyTabBar())
        // Avisos y atajos que piden una sección que no es pestaña: entra como página sobre Hoy.
        .onChange(of: selection, initial: true) { _, target in
            guard let target, !userTabs.contains(target) else { return }
            selection = .home
            pushedSections[.home] = target
        }
        // Re-tocar la pestaña activa cierra la página abierta, como iOS.
        .onReceive(NotificationCenter.default.publisher(for: .tabReselected)) { note in
            if let tab = note.object as? AppSection { pushedSections[tab] = nil; friendsFrom = nil }
        }
    }

    private func pick(_ tab: AppSection) {
        // Re-tocar la activa: vuelve arriba y a su raíz.
        if tab == currentTab { NotificationCenter.default.post(name: .tabReselected, object: tab) }
        selection = tab
    }

    /// En Hoy solo si su tarjeta no lo dice ya (no sale dos veces).
    private func showsResume(_ section: AppSection) -> Bool { section != .home || !homeShowsResume }

    private func resumeBar(_ draft: WorkoutDraft) -> some View {
        ResumeWorkoutBar(draft: draft, onResume: {
            Haptics.tap()
            selection = .home
            Task {
                try? await Task.sleep(for: .milliseconds(150))
                NotificationCenter.default.post(name: .resumeActiveWorkout, object: nil)
            }
        }, onDiscard: {
            Haptics.selection()
            IrreversibleConfirmCenter.shared.confirm(
                title: "¿Descartar este entreno?", message: "Perderás las series que has anotado.",
                confirmTitle: "Descartar"
            ) {
                WorkoutActivityController.shared.discard(sessionID: WorkoutActivityController.sessionID(draft))
                ActiveWorkout(draft: draft).discard()
                Haptics.warning()
                refreshResumeDraft()
                NotificationCenter.default.post(name: .refreshSection, object: nil)
            }
        })
    }

    private func profileButton(_ action: @escaping () -> Void) -> some View {
        let account = accounts.accounts.first { $0.id == session.userIdString }
        return Button { Haptics.tap(); action() } label: {
            AvatarView(name: account?.name ?? "", url: account?.avatar, size: 30)
        }
        .accessibilityLabel("Perfil y ajustes")
    }

    private func tabRoot(_ section: AppSection) -> some View {
        NavigationStack {
            SectionView(section: section, onNavigate: { open($0, from: section) })
                // Arriba, siempre lo mismo: la racha (Hoy pone la suya), la pantera y tu foto.
                .toolbar {
                    if section != .home {
                        ToolbarItem(placement: .topBarLeading) { HeaderStreak() }
                    }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        FriendsButton { friendsFrom = section }
                        HelpChatButton(hasPlus: nutrition.isOn)
                        profileButton { open(.settings, from: section) }
                    }
                }
                .navigationDestination(item: Binding(get: { pushedSections[section] }, set: { pushedSections[section] = $0 })) { page in
                    SectionView(section: page, onNavigate: { open($0, from: section) }, pushed: true)
                }
                .navigationDestination(isPresented: Binding(get: { friendsFrom == section }, set: { if !$0, friendsFrom == section { friendsFrom = nil } })) { FriendsPage() }
        }
        // Otra cuenta, otra pila: una página abierta encima se quedaba con los datos de la anterior.
        .id(session.userIdString ?? "")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                // Entreno a medias: una tarjeta sobre la barra, en todas las pestañas.
                if let draft = resumeDraft, showsResume(section) {
                    resumeBar(draft).padding(.horizontal, 12).padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                UndoToast()
            }
        }
    }
    #endif

    var body: some View {
        Group {
            #if os(iOS)
            if sizeClass == .compact && session.role == .admin {
                adminShell
            } else if sizeClass == .compact && session.role == .user {
                // La misma cápsula ancha de Autopilot en iOS 17–27; la barra del sistema se minimiza
                // en iOS 26+ y no corresponde a la referencia visual.
                userTabsShell
            } else {
                split
            }
            #else
            split
            #endif
        }
        // Descartar el entreno a medias se confirma antes con el popup centrado (como Symmetry).
        .irreversiblePopup()
        #if DEBUG
        .task {
            if (previewSummary || previewTracker), previewWorkout == nil { previewWorkout = await Self.mockWorkout() }
        }
        .sheet(isPresented: $previewSummary) {
            if let w = previewWorkout {
                WorkoutSummaryView(workout: w, rpe: 8) { previewSummary = false }
            }
        }
        .sheet(isPresented: $previewTracker) {
            if let w = previewWorkout {
                NavigationStack {
                    WorkoutView(workout: w, userId: UUID()) { _ in previewTracker = false }
                }
            }
        }
        #endif
        #if DEBUG
        .task {
            if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                let line = "role=\(session.role) compact=\(sizeClass == .compact) selection=\(String(describing: selection))\n"
                try? line.write(to: docs.appendingPathComponent("mainshell.log"), atomically: true, encoding: .utf8)
            }
        }
        #endif
        // «Entreno a medias» aparece en cuanto sales del entreno: el borrador se guarda en `UserDefaults`
        // fuera del hilo principal, así que la barra se vuelve a leer cuando cambia (agrupado, sin parpadeos).
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .debounce(for: .milliseconds(250), scheduler: DispatchQueue.main)) { _ in
            refreshResumeDraft()
        }
        // Bienvenida a Plus, encima de todo (también de la barra), al activarlo o desde Ajustes › Mi plan.
        .overlay {
            if tour.open, session.role == .user {
                AppTour(offersPlus: !nutrition.isOn && !tour.campaign, onShow: showInTour) {
                    showInTour(tour.returnTo)
                    withAnimation(.easeOut(duration: 0.3)) { tour.open = false }
                }
                    .transition(.opacity)
            } else if nutrition.welcome, session.role == .user {
                PlusWelcome(onNutrition: {
                    // Primero entra la pestaña; luego la pantera la enseña.
                    nutrition.endWelcome()
                    selection = .nutrition
                    tour.show(steps: AppTour.nutrition, returnTo: .nutrition)
                }, onClose: { withAnimation(.easeOut(duration: 0.4)) { nutrition.endWelcome() } })
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: nutrition.welcome)
        .animation(.easeOut(duration: 0.3), value: tour.open)
        // Cuenta nueva: la app se enseña sola la primera vez que entra.
        .task(id: "\(session.userIdString ?? "")|\(session.role)") {
            if session.role == .user { tour.openIfNew(session.userId, createdAt: session.session?.user.createdAt) }
            openPendingAdminPage()
        }
        // El plan se confirma al entrar y al volver a la app: al activar Plus, la pestaña sale sola.
        // Al cambiar de cuenta se empieza en Hoy, sin páginas abiertas.
        .onChange(of: session.userIdString) { old, _ in if old != nil { pushedSections = [:]; adminPages = [:]; friendsFrom = nil; selection = .home } }
        .task(id: session.userIdString) { await nutrition.refresh(session.userId) }
        // Lo que se dice en tus grupos, al día con la app abierta.
        .task(id: session.userIdString) {
            while !Task.isCancelled {
                if scenePhase != .background { await groupChats.refresh(session.userIdString) }
                try? await Task.sleep(for: .seconds(60))
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await nutrition.refresh(session.userId) }; Task { await groupChats.refresh(session.userIdString) } }
            #if os(iOS)
            if phase == .active, let done = WorkoutActivityController.shared.takeFinished() { finishedOnLockScreen = done }
            // Comidas marcadas desde el widget: Hoy y Nutrición se ponen al día.
            if phase == .active, HabitWidget.collectMeals(session.userIdString) { NotificationCenter.default.post(name: .refreshSection, object: nil) }
            #endif
        }
        // Terminado desde la pantalla de bloqueo: sus tarjetas te esperan aquí.
        .sheet(item: $finishedOnLockScreen) { workout in
            WorkoutSummaryView(workout: workout, rpe: nil, onSaveRoutine: nil, routineLimitReached: false) { finishedOnLockScreen = nil }
                .presentationDetents([.large]).presentationBackground(Palette.card)
        }
        // De administrar a entrenar: el plan pudo cambiar en el panel.
        .onChange(of: session.role) { Task { await nutrition.refresh(session.userId) } }
        .task(id: session.userIdString) {
            refreshResumeDraft()
            openOngoingWorkout()
            // Una rutina abierta desde un enlace antes de entrar: te espera en Entreno.
            if session.userIdString != nil, session.role == .user, RoutineLink.isPending { selection = .train }
            // Versiones de modo claro de las imágenes de ejercicio (una consulta por sesión).
            if session.userIdString != nil { await LightMedia.shared.load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .goToSection)) { note in
            if let s = note.object as? AppSection { selection = s }
        }
        .onReceive(NotificationCenter.default.publisher(for: .adminPage)) { _ in openPendingAdminPage() }
        .onChange(of: session.role) { _, _ in selection = nil; pushedSections = [:]; adminTab = .adminDashboard; adminPages = [:] }
        .onReceive(NotificationCenter.default.publisher(for: .startTodayWorkout)) { _ in
            if session.role == .user {
                if selection == .train {
                    // Entrenar delante: lo abre él mismo, sin cambiar de pantalla.
                    TrainView.pendingStart = true
                } else {
                    // Inicio abre el entreno de hoy directamente.
                    HomeView.pendingStartToday = true
                    selection = .home
                }
            }
        }
    }

    /// Página del panel pedida desde fuera (el widget de dinero): espera a que el panel esté delante.
    @MainActor static var pendingAdminPage: AppSection?
    private func openPendingAdminPage() {
        guard session.role == .admin, let page = Self.pendingAdminPage else { return }
        Self.pendingAdminPage = nil
        adminTab = .adminDashboard
        adminPages[.adminDashboard] = page
        selection = page
    }

    /// El recorrido mueve la app de verdad: en el iPhone el escáner entra como página de Progreso.
    private func showInTour(_ target: AppSection) {
        guard sizeClass == .compact else { selection = target; return }
        pushedSections = target == .scan ? [.progress: .scan] : [:]
        selection = target == .scan ? .progress : target
    }

    private func sidebarRow(_ item: AppSection) -> some View {
        let active = (selection ?? defaultSection) == item
        return Button { selection = item; Haptics.selection() } label: {
            Label {
                Text(item.title).fontWeight(active ? .semibold : .regular)
            } icon: {
                Group {
                    if let nav = item.navIcon { Image(active ? nav + "-fill" : nav).resizable().scaledToFit().frame(width: 21, height: 21) }
                    else if let lu = item.lucide { Image(systemName: lu).resizable().scaledToFit().frame(width: 18, height: 18) }
                    else { Image(systemName: item.symbol).symbolRenderingMode(.monochrome) }
                }
                    .foregroundStyle(active ? Palette.gold : Palette.foreground)
            }
            .foregroundStyle(active ? Palette.gold : Palette.foreground)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(
            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                .fill(active ? Palette.goldTint : Color.clear)
                .padding(.horizontal, 6)
        )
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    #if os(iOS)
    /// La misma barra que la app de entrenar: Hoy, Usuarios y Gestionar. Todo lo demás se abre como página, con su flecha.
    private var adminShell: some View {
        TabView(selection: Binding(get: { adminTab }, set: { tab in
            if tab == adminTab { adminPages[tab] = nil }
            adminTab = tab
        })) {
            ForEach(AppSection.adminTabs) { tab in
                NavigationStack {
                    SectionView(section: tab, onNavigate: { openAdmin($0, from: tab) })
                        .toolbar {
                            ToolbarItemGroup(placement: .topBarTrailing) {
                                HelpChatButton(onOpenSection: { openAdmin($0, from: tab) })
                                profileButton { openAdmin(.account, from: tab) }
                            }
                        }
                        .navigationDestination(item: Binding(get: { adminPages[tab] }, set: { adminPages[tab] = $0 })) { page in
                            SectionView(section: page, onNavigate: { openAdmin($0, from: tab) }, pushed: true)
                        }
                }
                .tint(Palette.gold)
                .tabItem {
                    if let icon = tab.navIcon { Image(tab == adminTab ? icon + "-fill" : icon) }
                    Text(tab.title)
                }
                .tag(tab)
            }
        }
        .tint(Palette.here)
        .modifier(SteadyTabBar())
    }

    private func openAdmin(_ target: AppSection, from tab: AppSection) {
        if AppSection.adminTabs.contains(target) { adminTab = target; adminPages[target] = nil } else { adminPages[tab] = target }
    }

    #endif

    #if DEBUG
    @MainActor
    static func mockWorkout() async -> ActiveWorkout {
        func ex(_ id: String, _ name: String, _ series: Int, _ reps: String, _ weight: String, _ rest: String, _ muscle: String) -> GymExercise {
            let json = """
            {"exercise_id":"\(id)","name":"\(name)","series":\(series),"reps":"\(reps)","weight":"\(weight)","rest":"\(rest)","muscle_group":"\(muscle)"}
            """
            return try! JSONDecoder().decode(GymExercise.self, from: Data(json.utf8))
        }
        let day = DayPlan(day: DayNames.today, type: "gimnasio", sport: nil, intensity: nil, duration: nil,
                          routine_name: "Full Body B",
                          muscle_focus: "Hombros, piernas, glúteos, isquiotibiales y core",
                          custom: nil, exercises: [
                            ex("1", "Press militar con barra de pie estricto", 4, "4-6", "40", "180s", "Hombros"),
                            ex("2", "Press inclinado con barra", 4, "6", "42.5", "180s", "Pecho"),
                            ex("3", "Remo con barra", 3, "10", "60", "90s", "Espalda"),
                          ])
        // Fotos reales de la biblioteca, como en un entreno de verdad.
        let w = ActiveWorkout(userId: "preview", day: await TrainingRepo.withImages([day]).first ?? day, previous: [:])
        w.draft.startedAt = Date().addingTimeInterval(-42 * 60)
        for (name, weight) in [("Press militar con barra de pie estricto", "40"), ("Press inclinado con barra", "42,5"), ("Remo con barra", "60")] {
            if var sets = w.draft.logs[name] {
                for i in sets.indices {
                    sets[i].weight = weight
                    sets[i].done = i < 2
                    sets[i].rpe = i < 2 ? 8 : nil
                }
                if name == "Press militar con barra de pie estricto" { sets[0].failure = true }
                w.draft.logs[name] = sets
            }
        }
        w.draft.supersets = [["Press militar", "Sentadilla"]]
        w.records = ["Press militar", "Sentadilla"]
        return w
    }
    #endif

    private var split: some View {
        NavigationSplitView {
            // Selección como en la web (bg-primary/15, texto dorado), no el acento del sistema.
            List {
                if session.role == .admin {
                    ForEach(AppSection.adminGroups, id: \.label) { group in
                        Section(group.label) {
                            ForEach(group.items) { item in sidebarRow(item) }
                        }
                    }
                } else {
                    ForEach(flatSections) { item in sidebarRow(item) }
                }
                Section {
                    if session.isAdminAccount {
                        let trains = session.role == .user
                        Button { session.setTraining(!trains) } label: {
                            Label { Text(trains ? "Administrar la app" : "Entrenar") } icon: { Image(systemName: trains ? "slider.horizontal.3" : "dumbbell").resizable().scaledToFit().frame(width: 18, height: 18).foregroundStyle(Palette.foreground) }
                                .foregroundStyle(Palette.foreground)
                        }
                        .buttonStyle(.plain)
                    }
                    Button { session.showPicker = true } label: {
                        Label { Text("Cambiar de cuenta") } icon: { Image(systemName: "arrow.left.arrow.right").resizable().scaledToFit().frame(width: 18, height: 18).foregroundStyle(Palette.foreground) }
                            .foregroundStyle(Palette.foreground)
                    }
                    .buttonStyle(.plain)
                    Button { Task { await session.signOut() } } label: {
                        Label { Text("Cerrar sesión") } icon: { Image(systemName: "rectangle.portrait.and.arrow.right").resizable().scaledToFit().frame(width: 18, height: 18).foregroundStyle(Palette.destructive) }
                            .foregroundStyle(Palette.destructive)
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.sidebar)
            .tint(Palette.gold)
            .navigationTitle(session.role == .admin ? "Admin" : "Autopilot")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 220, ideal: 250)
            #endif
        } detail: {
            NavigationStack {
                SectionView(section: selection ?? defaultSection, onNavigate: { selection = $0 })
                    // La pregunta de la barra superior de la web (`Dashboard.tsx`), a la derecha y, en Hoy,
                    // el «+» delante (la entrada a Entrenar, que no es fila de la barra lateral).
                    .toolbar {
                        if session.role == .admin {
                            ToolbarItem(placement: .primaryAction) { HelpChatButton(onOpenSection: { selection = $0 }) }
                        }
                        if session.role == .user {
                            if (selection ?? defaultSection) == .home {
                                ToolbarItem(placement: .primaryAction) { HomeQuickMenu() }
                            }
                            ToolbarItem(placement: .primaryAction) { FriendsButton { friendsFrom = selection ?? defaultSection } }
                            ToolbarItem(placement: .primaryAction) { HelpChatButton(hasPlus: nutrition.isOn) }
                        }
                    }
                    .navigationDestination(isPresented: Binding(get: { friendsFrom != nil }, set: { if !$0 { friendsFrom = nil } })) { FriendsPage() }
            }
                // Negro de borde a borde, también bajo la barra de título de la ventana.
                .background(Palette.background.ignoresSafeArea())
                #if os(macOS)
                .toolbarBackground(Palette.background, for: .windowToolbar)
                .toolbarBackground(.visible, for: .windowToolbar)
                #endif
        }
    }
}

/// Contenido de cada sección.
struct SectionView: View {
    @EnvironmentObject private var session: SessionModel
    let section: AppSection
    var onNavigate: (AppSection) -> Void = { _ in }
    /// Abierta como página sobre una pestaña.
    var pushed = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        #if os(macOS)
        // En Mac el contenido no debe estirarse sin límite (como en la web con `max-w-6xl`):
        // un tope de 1.280 px mantiene la legibilidad en pantallas grandes.
        GeometryReader { geo in
            canvas
                .padding(.horizontal, section.lucide != nil ? Self.canvasPadding(for: geo.size.width) : 0)
                .frame(maxWidth: 1280)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        // El margen del lienzo también es negro: sin esto se veía una franja gris a los lados.
        .background(Palette.background.ignoresSafeArea())
        #else
        canvas
        #endif
    }

    /// Padding horizontal del lienzo de escritorio, como `p-4` / `md:p-8` / `lg:p-10` de la web.
    private static func canvasPadding(for width: CGFloat) -> CGFloat {
        width >= 1024 ? 32 : width >= 768 ? 24 : 16
    }

    /// Sección elegida, con su carga y su título de barra.
    private var canvas: some View {
        Group {
            switch section {
            case .home: HomeView(onNavigate: onNavigate)
            case .train: TrainView(userId: session.userId, onNavigate: onNavigate)
            case .library: ExerciseLibraryView(userId: session.userId, embedded: true)
            case .progress: ProgressScreen(onNavigate: onNavigate)
            case .nutrition: NutritionView()
            // Con su propio desplazamiento: sin él, el resultado (más alto que la pantalla) se salía por
            // arriba y por abajo, se pintaba bajo el reloj y no se podía bajar.
            case .scan:
                ScrollView {
                    ScanView().padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
                        .frame(maxWidth: 680).frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .screenBackground()
            case .settings, .account: AccountView()
            case .trainerClients: TrainerClientsView()
            case .trainerProfile: TrainerProfileView()
            case .adminDashboard: AdminDashboardView(onNavigate: onNavigate)
            case .adminManage: AdminManageView(onNavigate: onNavigate)
            case .adminAlerts: AdminNotificationsView(onNavigate: onNavigate)
            case .adminMetrics: AdminMetricsWebView()
            case .adminAcquisition: AdminGrowthView()
            case .adminUsers: AdminUsersView()
            case .adminRoadmap: RoadmapView()
            case .adminReminders: AdminRemindersView()
            case .adminPayments: AdminPaymentsView()
            case .adminFeedback: AdminFeedbackView()
            case .adminMoney: AdminMoneyView()
            case .adminLook: AdminLookView()
            case .adminTrainers: AdminTrainersView()
            case .adminRules: AdminRulesView()
            case .adminPhysiques: AdminPhysiquesView()
            case .adminProducts: AdminProductsView()
            case .adminBlog: AdminBlogView()
            case .adminEmails: AdminEmailsView()
            case .adminExercises: AdminExercisesView()
            case .adminRoutines: AdminRoutinesView()
            case .adminDrive: AdminDriveView()
            case .adminLanding: AdminLandingView()
            }
        }
        // Al cambiar o recuperar la cuenta, cada pantalla vuelve a cargar con el usuario correcto.
        .id(session.userIdString ?? "")
        #if os(macOS)
        .navigationTitle(section.deskTitle)
        #else
        // El escáner y las pantallas con su título grande dentro no lo repiten en la barra.
        .navigationTitle(section == .scan || section.hasGreeting ? "" : section.navTitle)
        #endif
        #if os(iOS)
        // El título va pequeño en la barra: la frase de la pestaña es la cabecera.
        .navigationBarTitleDisplayMode(section.hasGreeting || section == .scan ? .inline : .large)
        #endif
    }
}

extension AppSection {
    /// Pestañas con su frase arriba (`GreetingHeader`).
    var hasGreeting: Bool { [.home, .train, .progress, .nutrition, .settings, .account].contains(self) }

    /// Título de la barra como en la web: «Hoy», «Plan», «Nutrición», «Progreso».
    /// Icono Lucide de la barra lateral de escritorio (`UserSidebar.tsx`).
    var lucide: String? {
        switch self {
        case .home: "house"
        case .train: "dumbbell"
        case .library: "dumbbell"
        case .nutrition: "fork.knife"
        case .progress: "cellularbars"
        case .settings: "gearshape"
        default: nil
        }
    }

    /// Título de la cabecera de escritorio (SECTION_LABELS de la web).
    var deskTitle: String {
        switch self {
        case .progress: "Progreso"
        default: title
        }
    }
    var navTitle: String {
        switch self {
        case .home: "Hoy"
        case .train: "Entreno"
        case .progress: "Progreso"
        default: title
        }
    }
}


/// Entreno minimizado, como Hevy: la figura, el ejercicio, el tiempo corriendo y su serie. Tocar lo abre; la cruz lo descarta (con confirmación).
private struct ResumeWorkoutBar: View {
    let draft: WorkoutDraft
    var onResume: () -> Void
    var onDiscard: () -> Void = {}

    private var sets: [SetLog] { draft.logs.values.flatMap { $0 } }
    private var workingSets: [SetLog] { sets.filter { $0.isWarmup != true } }
    private var done: Int { workingSets.filter(\.done).count }
    private var total: Int { workingSets.count }

    private var currentExercise: GymExercise? {
        let exercises = draft.day.exercises ?? []
        if exercises.indices.contains(draft.currentExercise) {
            let preferred = exercises[draft.currentExercise]
            if (draft.logs[preferred.name] ?? []).contains(where: { !$0.done && $0.isWarmup != true }) {
                return preferred
            }
        }
        return exercises.first { exercise in
            (draft.logs[exercise.name] ?? []).contains(where: { !$0.done && $0.isWarmup != true })
        } ?? exercises.first
    }

    private var currentSet: SetLog? {
        guard let currentExercise else { return nil }
        return (draft.logs[currentExercise.name] ?? []).first { !$0.done && $0.isWarmup != true }
    }

    private var title: String {
        if let currentExercise { return currentExercise.name }
        return draft.day.routine_name?.isEmpty == false ? draft.day.routine_name! : "Entreno"
    }

    private func nonempty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var weight: String {
        nonempty(currentSet?.weight) ?? nonempty(currentExercise?.weight) ?? "0"
    }

    private var reps: String {
        if let currentSet { return String(currentSet.reps) }
        return currentExercise?.reps ?? "—"
    }

    private var detail: String {
        guard let currentExercise, let currentSet else { return "\(done) de \(total) series" }
        let sets = (draft.logs[currentExercise.name] ?? []).filter { $0.isWarmup != true }
        let number = (sets.firstIndex { !$0.done } ?? 0) + 1
        // Sin peso todavía, solo las repeticiones: nunca «0 kg».
        return "Serie \(number) de \(sets.count) · " + (weight == "0" ? "\(currentSet.reps) reps" : "\(weight) kg × \(reps)")
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onResume) {
                HStack(spacing: 12) {
                    HueTile(exercises: [currentExercise?.name ?? ""], size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(1)
                        HStack(spacing: 6) {
                            clock.foregroundStyle(Palette.brandGold).fontWeight(.semibold)
                            Text(detail).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        .font(.apSubhead.monospacedDigit())
                    }
                    Spacer(minLength: 4)
                }
                .padding(.leading, 9).padding(.vertical, 9).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reanudar entrenamiento. \(title), \(detail)")
            .accessibilityHint("Abre el entreno donde lo dejaste")
            Button(action: onDiscard) {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.foreground)
                    .frame(width: 32, height: 32).background(Palette.secondary, in: Circle())
                    .frame(width: 54, height: 54).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Descartar entreno")
        }
        .background(SurfaceBackground(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)))
        .shadow(color: .black.opacity(0.28), radius: 16, y: 8)
    }

    /// El tiempo del entreno, corriendo; en pausa, quieto.
    private var clock: some View {
        Text(timerInterval: draft.startedAt...draft.startedAt.addingTimeInterval(12 * 3600), pauseTime: draft.pausedAt, countsDown: false)
            .fixedSize()
    }
}

#if os(iOS)
/// La barra de pestañas, siempre entera: ni se esconde ni se encoge al bajar.
private struct SteadyTabBar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content.tabBarMinimizeBehavior(.never) } else { content }
    }
}
#endif
