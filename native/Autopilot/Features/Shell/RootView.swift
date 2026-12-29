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
    case adminDashboard, adminAlerts, adminMetrics, adminAcquisition, adminRoadmap, adminUsers, adminTrainers, adminReminders,
         adminExercises, adminRoutines, adminRules, adminPhysiques, adminDrive, adminLanding, adminBlog, adminEmails,
         adminProducts, adminPayments, account

    var id: String { rawValue }

    /// Barra lateral de la web (UserSidebar): Inicio, Entreno, Mi progreso, Ajustes.
    static let userSections: [AppSection] = [.home, .train, .progress, .settings]
    /// Pestañas del iPhone (MobileTabBar): Hoy, Entreno y Progreso. Ajustes se abre con tu foto, en Hoy.
    static let userTabs: [AppSection] = [.home, .train, .progress]
    /// Con Plus, Nutrición es una más, detrás de Entreno (en la barra del iPhone y en la lateral del Mac).
    static func withNutrition(_ sections: [AppSection], _ on: Bool) -> [AppSection] {
        on ? sections.flatMap { $0 == .train ? [$0, .nutrition] : [$0] } : sections
    }
    static let trainerSections: [AppSection] = [.trainerClients, .trainerProfile, .settings]

    static let adminGroups: [(label: String, items: [AppSection])] = [
        ("General", [.adminDashboard, .adminAlerts, .adminAcquisition, .adminRoadmap]),
        ("Personas", [.adminUsers, .adminTrainers, .adminReminders]),
        ("Entrenamiento", [.adminExercises, .adminRoutines, .adminRules, .adminPhysiques, .adminDrive]),
        ("Contenido", [.adminLanding, .adminBlog, .adminEmails]),
        ("Negocio", [.adminProducts, .adminPayments]),
        ("Cuenta", [.account]),
    ]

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
        case .home: "Inicio"
        case .train: "Mis rutinas"
        case .library: "Ejercicios"
        case .progress: "Mi progreso"
        case .nutrition: "Nutrición"
        case .scan: "Escáner"
        case .settings: "Ajustes"
        case .trainerClients: "Clientes"
        case .trainerProfile: "Mi perfil"
        case .adminDashboard: "Dashboard"
        case .adminAlerts: "Avisos"
        case .adminMetrics: "Negocio"
        case .adminAcquisition: "Crecimiento"
        case .adminRoadmap: "Roadmap"
        case .adminUsers: "Usuarios"
        case .adminTrainers: "Entrenadores"
        case .adminReminders: "Recordatorios"
        case .adminExercises: "Ejercicios"
        case .adminRoutines: "Rutinas"
        case .adminRules: "Reglas"
        case .adminPhysiques: "Físicos"
        case .adminDrive: "Drive · Libros"
        case .adminLanding: "Landing"
        case .adminBlog: "Blog"
        case .adminEmails: "Emails"
        case .adminProducts: "Planes y productos"
        case .adminPayments: "Pagos"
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
        case .adminDashboard: "square.grid.2x2"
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
        case .account: "person.crop.circle"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var session: SessionModel
    @State private var intro = true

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

    var body: some View {
        Group {
            if previewingHome {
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
                // Mientras carga, la animación de arranque va encima (`LaunchIntro`).
                Color("LaunchBackground").ignoresSafeArea().accessibilityLabel("Autopilot")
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
        .overlay {
            if intro { LaunchIntro(ready: session.ready || previewingHome || previewingNutrition || previewingWorkout) { intro = false }.transition(.opacity) }
        }
    }
}

/// Al abrir la app: el logo se dibuja de un trazo (sube y baja, como una repetición), da un golpe y entra la app.
/// Una vez por apertura en frío, 1 s, sobre el mismo fondo que la pantalla de arranque.
private struct LaunchIntro: View {
    /// La sesión ya está leída: hasta entonces el logo espera quieto.
    let ready: Bool
    let onEnd: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up: CGFloat = 0
    @State private var down: CGFloat = 0
    @State private var played = false
    @State private var leaving = false

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            FoldedA(up: up, down: down).frame(width: 168)
                .scaleEffect(leaving ? 1.06 : 1)
        }
        .opacity(leaving ? 0 : 1)
        .accessibilityHidden(true)
        .task { await play() }
        .onChange(of: ready) { leave() }
        .onChange(of: played) { leave() }
    }

    private func play() async {
        guard !reduceMotion else {
            up = 1; down = 1
            try? await Task.sleep(for: .milliseconds(400))
            played = true
            return
        }
        try? await Task.sleep(for: .milliseconds(80))
        // Un solo trazo: arranca despacio, no frena en el vértice y se posa al final.
        withAnimation(.easeIn(duration: 0.38)) { up = 1 }
        try? await Task.sleep(for: .milliseconds(380))
        withAnimation(.easeOut(duration: 0.42)) { down = 1 }
        try? await Task.sleep(for: .milliseconds(420))
        Haptics.signature()
        try? await Task.sleep(for: .milliseconds(260))
        played = true
    }

    private func leave() {
        guard ready, played, !leaving else { return }
        withAnimation(.smooth(duration: 0.35)) { leaving = true }
        Task { try? await Task.sleep(for: .milliseconds(360)); onEnd() }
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
    private var userTabs: [AppSection] { AppSection.withNutrition(AppSection.userTabs, nutrition.isOn) }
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

    /// Entreno a medias: se guarda aquí y solo cambia cuando cambia el borrador de verdad. Antes se
    /// descodificaba en cada redibujado y cualquier ajuste guardado (de cualquier pantalla) animaba la
    /// raíz entera 250 ms después de entrar: el tirón al abrir pantallas.
    @State private var resumeDraft: WorkoutDraft?
    @State private var resumeDraftData: Data?
    @EnvironmentObject private var accounts: AccountStore
    /// Sección visible del panel de Admin en iPhone y estado del cajón lateral.
    @State private var adminSection: AppSection = .adminDashboard
    @State private var adminMenuOpen = false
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
        // QA del Admin: abre el cajón lateral nada más entrar.
        if ProcessInfo.processInfo.arguments.contains("-openAdminMenu") {
            _adminMenuOpen = State(initialValue: true)
        }
        #endif
    }

    private var flatSections: [AppSection] {
        switch session.role {
        case .admin: AppSection.adminGroups.flatMap(\.items)
        case .trainer: AppSection.trainerSections
        case .user: AppSection.withNutrition(AppSection.userSections, nutrition.isOn)
        }
    }

    private var defaultSection: AppSection { flatSections.first ?? .home }

    #if os(iOS)
    /// Pestañas del usuario en iPhone: una pila de navegación por pestaña (cada una recuerda dónde estaba) y la barra
    /// plana debajo.
    private var userTabsShell: some View {
        TabView(selection: Binding(get: { currentTab }, set: pick)) {
            ForEach(userTabs) { section in
                tabRoot(section)
                    // La barra es la nuestra (`FlatTabBar`): plana y sin cápsula.
                    .toolbar(.hidden, for: .tabBar)
                    .tag(section)
            }
        }
        // Avisos y atajos que piden una sección que no es pestaña: entra como página sobre Hoy.
        .onChange(of: selection, initial: true) { _, target in
            guard let target, !userTabs.contains(target) else { return }
            selection = .home
            pushedSections[.home] = target
        }
        // Re-tocar la pestaña activa cierra la página abierta, como iOS.
        .onReceive(NotificationCenter.default.publisher(for: .tabReselected)) { note in
            if let tab = note.object as? AppSection { pushedSections[tab] = nil }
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

    private func tabRoot(_ section: AppSection) -> some View {
        NavigationStack {
            SectionView(section: section, onNavigate: { open($0, from: section) })
                .navigationDestination(item: Binding(get: { pushedSections[section] }, set: { pushedSections[section] = $0 })) { page in
                    SectionView(section: page, onNavigate: { open($0, from: section) }, pushed: true)
                }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if let draft = resumeDraft, showsResume(section) {
                    resumeBar(draft).surface(Radius.card).padding(.horizontal, 12).padding(.bottom, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                UndoToast()
                FlatTabBar(tabs: userTabs, active: currentTab, onPick: pick)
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
                    showInTour(.home)
                    withAnimation(.easeOut(duration: 0.3)) { tour.open = false }
                }
                    .transition(.opacity)
            } else if nutrition.welcome, session.role == .user {
                PlusWelcome(onNutrition: {
                    selection = .nutrition
                    withAnimation(.easeOut(duration: 0.3)) { nutrition.welcome = false }
                }, onClose: { withAnimation(.easeOut(duration: 0.3)) { nutrition.welcome = false } })
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: nutrition.welcome)
        .animation(.easeOut(duration: 0.3), value: tour.open)
        // Cuenta nueva: la app se enseña sola la primera vez que entra.
        .task(id: "\(session.userIdString ?? "")|\(session.role)") {
            if session.role == .user { tour.openIfNew(session.userId, createdAt: session.session?.user.createdAt) }
        }
        // El plan se confirma al entrar y al volver a la app: al activar Plus, la pestaña sale sola.
        .task(id: session.userIdString) { await nutrition.refresh(session.userId) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await nutrition.refresh(session.userId) } }
        }
        .task(id: session.userIdString) {
            refreshResumeDraft()
            // Versiones de modo claro de las imágenes de ejercicio (una consulta por sesión).
            if session.userIdString != nil { await LightMedia.shared.load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .goToSection)) { note in
            if let s = note.object as? AppSection { selection = s }
        }
        .onChange(of: session.role) { _, _ in selection = nil; pushedSections = [:]; adminMenuOpen = false }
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
                    if let lu = item.lucide { Image(systemName: lu).resizable().scaledToFit().frame(width: 18, height: 18) }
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
                .fill(active ? Palette.gold.opacity(0.15) : Color.clear)
                .padding(.horizontal, 6)
        )
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    #if os(iOS)
    private var adminShell: some View {
        ZStack(alignment: .leading) {
            NavigationStack {
                SectionView(section: adminSection, onNavigate: { adminSection = $0 })
                    // Rediseño 12-2026: la cabecera de la app también en el admin (menú, el AP,
                    // antetítulo «Admin» y el titular condensado), no el título grande del sistema.
                    .toolbar(.hidden, for: .navigationBar)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Button {
                                    Haptics.selection()
                                    withAnimation(.snappy) { adminMenuOpen = true }
                                } label: {
                                    Image(systemName: "line.3.horizontal")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(Palette.foreground)
                                        .frame(width: 44, height: 44, alignment: .leading)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Menú de administración")
                                Spacer()
                            }
                            Text("Admin").eyebrow()
                            Text(adminSection.navTitle).font(.heading(44, relativeTo: .largeTitle))
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .accessibilityAddTraits(.isHeader)
                        }
                        .padding(.horizontal, 16).padding(.bottom, 6)
                        .background(Palette.background)
                    }
            }

            if adminMenuOpen {
                Color.black.opacity(0.5)
                    .ignoresSafeArea()
                    .onTapGesture { closeAdminMenu() }
                    .transition(.opacity)
                    .accessibilityLabel("Cerrar menú")
                    .accessibilityAddTraits(.isButton)

                AdminSidebarView(selection: $adminSection, onClose: closeAdminMenu)
                    .frame(width: 310)
                    .transition(.move(edge: .leading))
            }
        }
        .animation(.snappy, value: adminMenuOpen)
    }

    private func closeAdminMenu() {
        withAnimation(.snappy) { adminMenuOpen = false }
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
                    // La campana de la barra superior de la web (`Dashboard.tsx`), a la derecha y, en Hoy,
                    // el «+» delante (la entrada a Entrenar, que no es fila de la barra lateral).
                    .toolbar {
                        if session.role == .user {
                            if (selection ?? defaultSection) == .home {
                                ToolbarItem(placement: .primaryAction) { HomeQuickMenu() }
                            }
                            ToolbarItem(placement: .primaryAction) { NotificationsBell() }
                        }
                    }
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
            case .adminAlerts: AdminNotificationsView()
            case .adminMetrics: AdminMetricsWebView()
            case .adminAcquisition: AdminGrowthView()
            case .adminUsers: AdminUsersView()
            case .adminRoadmap: RoadmapView()
            case .adminReminders: AdminRemindersView()
            case .adminPayments: AdminPaymentsView()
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
        .navigationSubtitle(section.deskHint ?? "")
        #else
        // El escáner abre con su propia portada: la barra solo lleva la flecha.
        .navigationTitle(section == .scan ? "" : section.navTitle)
        #endif
        #if os(iOS)
        .navigationBarTitleDisplayMode(section == .scan || (section == .home && sizeClass != .compact) ? .inline : .large)
        #endif
    }
}

extension AppSection {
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

    /// Título y pista de la cabecera de escritorio (SECTION_LABELS / SECTION_HINTS de la web).
    var deskTitle: String {
        switch self {
        case .progress: "Progreso"
        default: title
        }
    }
    var deskHint: String? {
        switch self {
        case .home: "Tu entreno de hoy y lo que toca comer"
        case .train: "Tus sesiones en orden, el día que te venga bien"
        case .library: "Técnica, músculos y variantes de cada ejercicio"
        case .nutrition: "Tus macros y comidas del día"
        case .progress: "Tu fuerza, tu físico y tus récords"
        case .settings: "Perfil, suscripción y notificaciones"
        default: nil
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


/// Entreno minimizado: descartar a la izquierda, ejercicio y serie pendiente en el centro y reanudar a la derecha.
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
        guard currentExercise != nil else { return "\(done) de \(total) series" }
        // Sin peso todavía, solo las repeticiones: nunca «0 kg».
        return weight == "0" ? "\(reps) repeticiones" : "\(weight) kg × \(reps)"
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onResume) {
                HStack(spacing: 12) {
                    Image(systemName: "dumbbell.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(.primary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.apSubhead.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                        Text(detail).font(.apCaption.monospacedDigit()).foregroundStyle(.primary.opacity(0.7)).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text("Continuar").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.gold)
                }
                .padding(.leading, 16)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reanudar entrenamiento. \(title), \(detail)")
            .accessibilityHint("Abre el entreno donde lo dejaste")
            Button(action: onDiscard) {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(.primary)
                    .frame(width: 48, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Descartar entreno")
        }
        .frame(minHeight: 48)
        .fixedSize(horizontal: false, vertical: true)
    }
}

#if os(iOS)
/// Barra de pestañas plana, como la de Hevy: a todo el ancho, sobre el fondo, con iconos finos. La elegida, en blanco y
/// rellena; las demás, en gris. Igual que `FloatingMobileNav` en la web. Con el teclado abierto se quita.
private struct FlatTabBar: View {
    let tabs: [AppSection]
    let active: AppSection
    let onPick: (AppSection) -> Void
    @State private var typing = false

    var body: some View {
        VStack(spacing: 0) {
            if !typing {
                HStack(spacing: 0) {
                    ForEach(tabs) { tab in
                        let on = tab == active
                        Button { Haptics.selection(); onPick(tab) } label: {
                            VStack(spacing: 4) {
                                Image(systemName: tab.tabSymbol).symbolVariant(on ? .fill : .none)
                                    .font(.system(size: 21, weight: .regular)).frame(height: 25)
                                Text(tab.tabTitle).font(.system(size: 11, weight: .medium))
                            }
                            .foregroundStyle(on ? Palette.foreground : Palette.muted)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tab.tabTitle)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        // Con texto grande la barra no crece (como la de iOS): al mantener pulsado se ve ampliada.
                        .accessibilityShowsLargeContentViewer {
                            Image(systemName: tab.tabSymbol)
                            Text(tab.tabTitle)
                        }
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.large)
                .padding(.top, 4)
                .frame(maxWidth: 520).frame(maxWidth: .infinity)
                .background { Palette.background.ignoresSafeArea(edges: .bottom) }
                .overlay(alignment: .top) { Rectangle().fill(Palette.separator.opacity(0.6)).frame(height: 0.5) }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Navegación principal")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
    }
}
#endif
