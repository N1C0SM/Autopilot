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
         adminExercises, adminRules, adminPhysiques, adminDrive, adminLanding, adminBlog, adminEmails,
         adminProducts, adminPayments, account

    var id: String { rawValue }

    /// Barra lateral de la web (UserSidebar): Inicio, Entreno, Mi progreso, Ajustes.
    static let userSections: [AppSection] = [.home, .train, .progress, .settings]
    /// Pestañas del iPhone (MobileTabBar): Hoy, Entreno, Progreso, Ajustes.
    static let userTabs: [AppSection] = [.home, .train, .progress, .settings]
    static let trainerSections: [AppSection] = [.trainerClients, .trainerProfile, .settings]

    static let adminGroups: [(label: String, items: [AppSection])] = [
        ("General", [.adminDashboard, .adminAlerts, .adminAcquisition, .adminRoadmap]),
        ("Personas", [.adminUsers, .adminTrainers, .adminReminders]),
        ("Entrenamiento", [.adminExercises, .adminRules, .adminPhysiques, .adminDrive]),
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
        case .train: "figure.strengthtraining.traditional"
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
                // Arranque: el mismo icono y en el mismo sitio que la pantalla de arranque (LaunchLogo,
                // 110 pt de 240), así no hay salto entre el splash y la app.
                AppIconMark(size: 110)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground()
                    .accessibilityLabel("Autopilot")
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

    private var initial: String {
        String((accounts.accounts.first { $0.id == session.userIdString }?.name ?? "?").prefix(1)).uppercased()
    }

    private var flatSections: [AppSection] {
        switch session.role {
        case .admin: AppSection.adminGroups.flatMap(\.items)
        case .trainer: AppSection.trainerSections
        case .user: AppSection.userSections
        }
    }

    private var defaultSection: AppSection { flatSections.first ?? .home }

    var body: some View {
        Group {
            #if os(iOS)
            if sizeClass == .compact && session.role == .admin {
                adminShell
            } else if sizeClass == .compact && session.role == .user, #available(iOS 26.0, *) {
                nativeUserTabs
            } else if sizeClass == .compact && session.role == .user {
                // Como la web en el móvil: cabecera con campana y avatar, y barra flotante abajo.
                // La barra reserva su espacio: el final de cada pantalla queda siempre por encima de ella.
                NavigationStack {
                    SectionView(section: selection ?? .home, onNavigate: { selection = $0 })
                        .toolbar(.hidden, for: .navigationBar)
                        // Cabecera de la web (MobileHeader): campana y avatar en círculos, «Hoy» centrado
                        // y en el resto de pestañas el título grande a la izquierda.
                        .safeAreaInset(edge: .top, spacing: 0) {
                            let current = selection ?? .home
                            VStack(alignment: .leading, spacing: 4) {
                                ZStack {
                                    // Hoy (diseño de ChatGPT): el AP y AUTOPILOT a la izquierda; el saludo ya dice que es hoy.
                                    HStack {
                                        // 12-2026: sin el AP en la cabecera, como las apps de Apple: el logo ya está en el
                                        // icono y el arranque, y aquí competía con él en pequeño.
                                        Spacer()
                                        // En Hoy, el «+» junto a la campana.
                                        HeaderButtons(initial: initial,
                                                      quickMenu: current == .home)
                                    }
                                }
                                .frame(height: 44)
                                // Progreso y Nutrición llevan su propia cabecera (`ScreenHeader`); Entreno y Ajustes
                                // también. Solo las secciones sin ScreenHeader usan el título del AP.
                                if current != .home && ![.train, .progress, .settings, .library, .nutrition].contains(current) {
                                    Text(current.navTitle).font(.heading(44, relativeTo: .largeTitle))
                                        .accessibilityAddTraits(.isHeader)
                                }
                            }
                            .padding(.horizontal, 16).padding(.bottom, 6)
                            .background(Palette.background)
                        }
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            VStack(spacing: 0) {
                            // Entreno a medias: un solo aviso, siempre abajo y en todas las pestañas (también Hoy),
                            // flotando encima de las pestañas como una tarjeta, con Continuar y Descartar.
                            if let draft = resumeDraft {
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
                                        message: "¿Estás seguro de que quieres descartar este entreno? Se perderá toda la información asociada a él.",
                                        confirmTitle: "Descartar"
                                    ) {
                                        WorkoutActivityController.shared.discard(sessionID: WorkoutActivityController.sessionID(draft))
                                        ActiveWorkout(draft: draft).discard()
                                        Haptics.warning()
                                        refreshResumeDraft()
                                        NotificationCenter.default.post(name: .refreshSection, object: nil)
                                    }
                                })
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                            UndoToast()
                            FloatingTabBar(tabs: AppSection.userTabs, selection: Binding(get: { selection ?? .home }, set: { selection = $0 }))
                            }
                                // Barra plana con filo: tapa el borde inferior ella misma.
                        }
                }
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
        .task(id: session.userIdString) {
            refreshResumeDraft()
            // Versiones de modo claro de las imágenes de ejercicio (una consulta por sesión).
            if session.userIdString != nil { await LightMedia.shared.load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .goToSection)) { note in
            if let s = note.object as? AppSection { selection = s }
        }
        .onChange(of: session.role) { _, _ in selection = nil; adminMenuOpen = false }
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
    /// Admin en iPhone: contenido a pantalla completa y la barra lateral como cajón
    /// (hamburguesa). Al elegir una sección el cajón se cierra y cambia el contenido.
    /// iPhone de usuario con las pestañas nativas de iOS 26: la barra es la del sistema (cristal y minimizado de
    /// Apple) y la tarjeta de entreno a medias va en su accesorio, encima de la barra.
    @available(iOS 26.0, *)
    private var nativeUserTabs: some View {
        TabView(selection: Binding(get: { selection ?? .home }, set: { selection = $0 })) {
            ForEach(AppSection.userTabs) { tab in
                Tab(tab.tabTitle, systemImage: tab.tabSymbol(active: false), value: tab) {
                    NavigationStack {
                        SectionView(section: tab, onNavigate: { selection = $0 })
                            .toolbar(.hidden, for: .navigationBar)
                            .safeAreaInset(edge: .top, spacing: 0) { userHeader(current: tab) }
                            .safeAreaInset(edge: .bottom, spacing: 0) { UndoToast() }
                        }
                }
            }
        }
        .tabViewBottomAccessory {
            if let draft = resumeDraft { resumeBar(draft) }
        }
    }

    /// Cabecera de la web (MobileHeader): campana y avatar en círculos, «Hoy» centrado y en el resto de
    /// pestañas el título grande a la izquierda.
    private func userHeader(current: AppSection) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack {
                HStack {
                    Spacer()
                    HeaderButtons(initial: initial,
                                  quickMenu: current == .home)
                }
            }
            .frame(height: 44)
            if current != .home && ![.train, .progress, .settings, .library, .nutrition].contains(current) {
                Text(current.navTitle).font(.heading(44, relativeTo: .largeTitle))
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 6)
        .background(Palette.background)
    }

    /// Entreno a medias: continuar o descartar (con confirmación), igual que en la barra flotante.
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
                message: "¿Estás seguro de que quieres descartar este entreno? Se perderá toda la información asociada a él.",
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
                                    withAnimation(.easeOut(duration: 0.22)) { adminMenuOpen = true }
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
                                BrandMark(size: 28).accessibilityHidden(true)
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
        .animation(.easeOut(duration: 0.22), value: adminMenuOpen)
    }

    private func closeAdminMenu() {
        withAnimation(.easeOut(duration: 0.2)) { adminMenuOpen = false }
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
            case .scan: ScanView()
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
        .navigationTitle(section.navTitle)
        #endif
        #if os(iOS)
        .navigationBarTitleDisplayMode(section == .home ? .inline : .large)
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
        return "\(weight) kg × \(reps)"
    }

    var body: some View {

        HStack(spacing: 10) {
            Button(action: onResume) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Entreno", systemImage: "dumbbell")
                            .font(.apFootnote.weight(.semibold))
                            .foregroundStyle(Palette.gold)
                        Text(title)
                            .font(.apHeadline)
                            .foregroundStyle(Palette.foreground)
                            .lineLimit(1)
                        Text(detail)
                            .font(.apSubhead.monospacedDigit())
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .frame(minHeight: 64)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Reanudar entrenamiento. \(title), \(detail)")
            .accessibilityHint("Abre el entreno donde lo dejaste")

            // Papelera roja plana, como un botón destructivo de iOS (sin aro dibujado).
            Button(action: onDiscard) {
                Image(systemName: "trash")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(Palette.destructive)
                    .frame(width: 56, height: 56)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Descartar entreno")
        }
        .padding(10)
        .surface(Radius.card)
        .padding(.horizontal, 12).padding(.bottom, 8)
    }
}
