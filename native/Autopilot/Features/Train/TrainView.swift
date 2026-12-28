import SwiftUI
import Supabase
import PhotosUI

/// Entrenar (`TrainingPlanView` + la sección «training» de la web): el modo del plan en una frase con
/// «Entreno vacío» y «Ejercicios» en píldoras tranquilas, «Esta semana» (las sesiones en una sola lista,
/// con «Hoy» y «Hecha») y «Mis rutinas». No es una pestaña, como en la web: se llega desde el «+» de Hoy.
/// En iPad y Mac, la misma columna centrada de 680 que Hoy y Nutrición.
struct TrainView: View {
    /// «Empezar entreno de hoy» (menú del Mac) con Entrenar delante: lo abre aquí, sin cambiar de pantalla.
    static var pendingStart = false
    /// «Ver todas» en «Mis rutinas» de Hoy: Entrenar se abre con «Mis rutinas» arriba.
    static var focusRoutines = false
    static var routinesOnly = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var session: SessionModel
    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @StateObject private var model: PlanModel
    @State private var active: ActiveWorkout?
    @State private var starting = false
    /// Sesión con un entreno a medias guardado (su acción pasa a ser «Continuar entreno»).
    @State private var resumableDay: String?
    @State private var editing = false
    @State private var library = false
    @State private var pickingEmpty = false
    @State private var restDayWarning: ScheduledRestWarningRequest?
    /// «Nueva rutina» (`day == nil`) o «Editar» de una rutina de «Mis rutinas».
    @State private var routineEditor: RoutineEditorTarget?
    /// Tus días de entreno, contados como generate-plan; nil hasta leerlos (sin ellos no se ofrece
    /// «Completar con el autopiloto»).
    @State private var trainingDays: Int?
    @State private var templates: [RoutineTemplate] = []
    @State private var selectedTemplate: RoutineTemplate?
    var onNavigate: (AppSection) -> Void = { _ in }

    struct RoutineEditorTarget: Identifiable { let day: String?; var id: String { day ?? "nueva" } }

    private var wideLayout: Bool {
        #if os(macOS)
        return true
        #else
        return sizeClass == .regular
        #endif
    }

    /// Márgenes laterales como `p-4 md:p-8` de la web. En Mac el padding lo pone `SectionView`.
    private var pagePadding: CGFloat {
        #if os(macOS)
        return 0
        #else
        return wideLayout ? 32 : 16
        #endif
    }

    /// La rutina, lo hecho y el entreno a medias salen de la caché ya en el init: el primer
    /// fotograma es la pantalla final, nunca la tarjeta de «sin rutina» un instante.
    init(userId: UUID? = nil, onNavigate: @escaping (AppSection) -> Void = { _ in }) {
        _model = StateObject(wrappedValue: PlanModel(userId: userId))
        _resumableDay = State(initialValue: userId.flatMap { ActiveWorkout.restore(userId: $0.uuidString.lowercased())?.day.day })
        self.onNavigate = onNavigate
    }

    @State private var routines: [DayPlan] = []
    @State private var trainTab = 0
    private var limitReached: Bool { !CustomRoutines.canAdd(model.days) }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 8) {
                    ScreenHeader(kicker: "Tu entrenamiento", title: "Entreno")
                    Spacer(minLength: 4)
                    Button {
                        Haptics.tap()
                        routineEditor = RoutineEditorTarget(day: nil)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.foreground)
                            .frame(width: 44, height: 44)
                            .background(Palette.card, in: Circle())
                    }
                    .buttonStyle(.pressableCard(scale: 0.94))
                    .accessibilityLabel("Crear rutina")

                    Menu {
                        Button { Haptics.tap(); openEmptyWorkout() } label: {
                            Label("Entreno vacío", systemImage: "play")
                        }
                        Button { Haptics.tap(); library = true } label: {
                            Label("Biblioteca de ejercicios", systemImage: "book")
                        }
                        Button { Haptics.tap(); editing = true } label: {
                            Label("Editar plan", systemImage: "slider.horizontal.3")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.foreground)
                            .frame(width: 44, height: 44)
                            .background(Palette.card, in: Circle())
                    }
                    .accessibilityLabel("Más opciones de Entreno")
                }
                SegmentedPill(options: ["Mis rutinas", "Comunidad"], selection: $trainTab, gold: true)
                    .padding(.bottom, 4)

                if trainTab == 0 {
                // Sin respuesta todavía (ni caché): cargando con el AP, nunca «sin rutina».
                if model.days.isEmpty && model.error == nil && (model.loading || !model.loaded) {
                    VStack(spacing: 12) {
                        BrandLoader()
                        Text("Cargando tu rutina…").font(.apSubhead).foregroundStyle(Palette.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 300)
                    .accessibilityElement(children: .combine)
                } else if let error = model.error, model.days.isEmpty {
                    // Sin conexión: el aviso común con «Reintentar» (en Mac no hay «deslizar para recargar»).
                    RetryStateView(title: error, message: "Revisa tu conexión y vuelve a intentarlo.", hint: "Vuelve a pedir tu rutina") { Task { await load() } }
                } else if model.days.isEmpty {
                    // Sin rutina: la misma invitación que Inicio y la web, con su botón, y la tuya desde cero.
                    VStack(spacing: 12) {
                        StarterRoutineCard { await load() }
                        Button { Haptics.tap(); routineEditor = RoutineEditorTarget(day: nil) } label: { Text("Nueva rutina") }
                            .buttonStyle(.pillSecondary)
                    }
                    .padding(20)
                    .surface(Radius.hero)
                } else {
                    RoutineListView(days: model.days,
                                    doneThisWeek: model.doneThisWeek,
                                    doneToday: model.doneTodayKeys,
                                    resumableDay: resumableDay,
                                    routines: AnyView(routinesSection),
                                    onEditPlan: { editing = true },
                                    onPersonalize: { day, name, icon, _ in await personalize(day: day, name: name, icon: icon) }) { day in
                        Task { await open(day) }
                    }
                    Button { Haptics.tap(); routineEditor = RoutineEditorTarget(day: nil) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "plus").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.onGold)
                                .frame(width: 40, height: 40).background(Palette.gold, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Crear rutina").font(.apHeadline).foregroundStyle(Palette.foreground)
                                Text("Tus ejercicios, tus días").font(.apFootnote).foregroundStyle(Palette.muted)
                            }
                            Spacer(minLength: 0)
                        }
                            .padding(.horizontal, 16)
                            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                            .surface(Radius.card)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressableCard(scale: 0.98))
                }
                } // end trainTab == 0

                if trainTab == 1 {
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Comunidad").font(.apTitle2.bold()).accessibilityAddTraits(.isHeader)
                            Text("Rutinas creadas por la comunidad de Autopilot.").font(.apSubhead).foregroundStyle(Palette.muted)
                        }
                        if templates.isEmpty {
                            EmptyStateView(symbol: "person.2", title: "Pronto habrá plantillas",
                                           message: "Las rutinas de la comunidad aparecerán aquí.")
                        } else {
                            ForEach(templates) { t in communityCard(t) }
                        }
                    }
                } // end trainTab == 1
            }
            .padding(.top, wideLayout ? 24 : 8)
            .frame(maxWidth: .infinity)
            .padding(.bottom, wideLayout ? 40 : 104)
            .id("ap-top")
        }
        .screenBackground()
        .sheet(item: $selectedTemplate) { template in
            CommunityRoutineDetail(template: template, isAdmin: session.role == .admin,
                                   onApply: { Task { await applyTemplate(template) } },
                                   onSave: { Task { await addToOwnRoutines(template) } },
                                   onEdited: { edited in
                                       if let i = templates.firstIndex(where: { $0.id == edited.id }) { templates[i] = edited }
                                       selectedTemplate = edited
                                   })
                #if os(macOS)
                .frame(minWidth: 480, minHeight: 560)
                #endif
        }
        .refreshable { await load() }
        .task {
            if Self.pendingStart {
                Self.pendingStart = false
                await openToday()
            }
            if Self.focusRoutines, !model.days.isEmpty { scrollToRoutines(proxy) }
            await load()
            if Self.focusRoutines { scrollToRoutines(proxy) }
        }
        // Re-tocar Entreno en la barra: arriba del todo, como la pestaña de iOS.
        .onReceive(NotificationCenter.default.publisher(for: .tabReselected)) { note in
            guard note.object as? AppSection == .train else { return }
            withAnimation(A11y.reduceMotion ? nil : .snappy) { proxy.scrollTo("ap-top", anchor: .top) }
        }
        }
        .onReceive(NotificationCenter.default.publisher(for: .refreshSection)) { _ in Task { await load() } }
        .onReceive(NotificationCenter.default.publisher(for: .startTodayWorkout)) { _ in
            // RootView marca `pendingStart` en este mismo aviso: se lee al terminar de repartirlo.
            Task { @MainActor in
                await Task.yield()
                guard Self.pendingStart else { return }
                Self.pendingStart = false
                await openToday()
            }
        }
        .sheet(isPresented: $editing) {
            PlanEditorView(original: model.days) { saved in model.days = saved; Task { await loadTrainingDays() } }
                .presentationBackground(Palette.background)
        }
        .sheet(isPresented: $library) {
            ExerciseLibraryView(userId: session.userId)
                .presentationBackground(Palette.background)
                #if os(macOS)
                .frame(minWidth: 680, minHeight: 720)
                #endif
        }
        .sheet(isPresented: $pickingEmpty) {
            ExercisePickerView(existing: []) { picked in Task { await startEmpty(picked) } }
                .presentationBackground(Palette.background)
        }
        .sheet(item: $routineEditor) { target in
            RoutineEditorView(routines: {
                guard let day = target.day, let uid = session.userIdString else { return [] }
                let all = CustomRoutines.mine(userId: uid)
                let base = all.first(where: { $0.day == day })
                let rid = base?.routine_id ?? base.map { CustomRoutines.routineKey($0) }
                return rid.map { r in all.filter { ($0.routine_id ?? CustomRoutines.routineKey($0)) == r } } ?? []
            }(),
                              limitReached: limitReached,
                              existingRoutines: session.userIdString.map { CustomRoutines.mine(userId: $0) } ?? []) { name, routineDays, rid in
                guard let uid = session.userIdString else { return false }
                if target.day != nil {
                    let base = CustomRoutines.mine(userId: uid).first(where: { $0.day == target.day! })
                    let oldDay = base?.day ?? target.day!
                    _ = CustomRoutines.updateRoutine(userId: uid, oldDay: oldDay, name: name, days: routineDays)
                    routines = CustomRoutines.mine(userId: uid)
                    Haptics.success(); A11y.announce("Rutina guardada")
                    return true
                }
                _ = CustomRoutines.addRoutine(userId: uid, name: name, days: routineDays, routine_id: rid)
                routines = CustomRoutines.mine(userId: uid)
                Haptics.success(); A11y.announce("Rutina creada en Mis rutinas")
                return true
            }
            .presentationBackground(Palette.background)
        }
        .fullScreenCoverCompat(item: $active) { workout in
            NavigationStack {
                WorkoutView(workout: workout, userId: session.userId ?? UUID()) { finished in
                    active = nil
                    if finished { Task { await load() } }
                }
            }
        }
        .fullScreenCoverCompat(item: $restDayWarning) { request in
            ScheduledRestWarningView(
                day: request.day,
                completedToday: request.completedToday,
                nextSession: request.nextSession,
                tomorrowSession: request.tomorrowSession,
                onContinue: {
                restDayWarning = nil
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    pickingEmpty = true
                }
            }, onEditPlan: {
                restDayWarning = nil
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    editing = true
                }
            }, onKeepRest: {
                restDayWarning = nil
            })
        }
    }

    /// Tarjeta de plantilla de la comunidad (ref. 05): foto a la izquierda, nombre, descripción,
    /// días y sesiones, y el marcador para guardarla como propia.
    private func communityCard(_ t: RoutineTemplate) -> some View {
        let exerciseCount = t.days.reduce(0) { $0 + ($1.exercises?.count ?? 0) }
        return HStack(spacing: 14) {
            TemplateCover(url: t.cover_url, key: t.name)
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(t.name).font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(2)
                if let d = t.description, !d.isEmpty {
                    Text(d).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                }
                HStack(spacing: 14) {
                    Label(DayPlan.countLabel(t.days.count, "día", "días"), systemImage: "calendar")
                    Label(DayPlan.countLabel(exerciseCount, "ejercicio", "ejercicios"), systemImage: "bolt")
                }
                .font(.apFootnote).foregroundStyle(Palette.muted).padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                Button { Haptics.selection(); Task { await addToOwnRoutines(t) } } label: { Label("Guardar en Mis rutinas", systemImage: "bookmark") }
                Button { Haptics.selection(); Task { await applyTemplate(t) } } label: { Label("Aplicar al plan", systemImage: "checkmark.circle") }
                Button {
                    Haptics.selection()
                    var hidden = UserDefaults.standard.stringArray(forKey: "hidden_templates") ?? []
                    hidden.append(t.id.uuidString)
                    UserDefaults.standard.set(hidden, forKey: "hidden_templates")
                    templates.removeAll { $0.id == t.id }
                } label: { Label("Ocultar", systemImage: "eye.slash") }
            } label: {
                Image(systemName: "bookmark").font(.system(size: 18, weight: .regular)).foregroundStyle(Palette.gold)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Opciones de la plantilla")
            #if os(macOS)
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            #endif
        }
        .padding(10)
        .surface(Radius.card)
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        // Se hunde al tocar como una tarjeta de iOS; el menú de la plantilla sigue siendo suyo.
        .pressFeedback()
        .onTapGesture { Haptics.selection(); selectedTemplate = t }
        .accessibilityAddTraits(.isButton)
    }

    private func openEmptyWorkout() {
        // Con un entreno a medias se continúa ese: empezar otro borraría sus series.
        if let id = session.userIdString, let draft = ActiveWorkout.restore(userId: id) {
            active = ActiveWorkout(draft: draft)
        } else if RoutineOrder.isScheduledRestDay(model.days, day: DayNames.today) {
            let nextSession = RoutineOrder.nextPending(model.sessions, done: model.doneThisWeek)
            let tomorrow = RoutineOrder.nextDay(after: DayNames.today)
            let tomorrowSession = tomorrow.flatMap { key in model.sessions.first {
                $0.day == key && ($0.type == "actividad" || ($0.type == "gimnasio" && !($0.exercises ?? []).isEmpty))
            } }
            let completedToday = model.completions.contains { $0.date == LocalDate.string() }
            restDayWarning = ScheduledRestWarningRequest(
                day: DayNames.today,
                completedToday: completedToday,
                nextSession: nextSession,
                tomorrowSession: tomorrowSession
            )
        } else {
            pickingEmpty = true
        }
    }

    /// Lleva «Mis rutinas» arriba (una sola vez por llegada desde Hoy).
    private func scrollToRoutines(_ proxy: ScrollViewProxy) {
        Self.focusRoutines = false
        withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo("mis-rutinas", anchor: .top) }
    }

    /// «Completar con el autopiloto»: solo con un plan todo tuyo que no llega a tus días de entreno.
    private var autopilotOffer: MyRoutinesSection.Autopilot? {
        guard CustomRoutines.canCompleteWithAutopilot(model.days, frequency: trainingDays), let trainingDays else { return nil }
        return MyRoutinesSection.Autopilot(own: model.sessions.count, frequency: trainingDays) { await completeWithAutopilot() }
    }

    private var routinesSection: some View {
        MyRoutinesSection(routines: routines, limitReached: limitReached, userId: session.userIdString, resumableDay: resumableDay,
                          doneToday: model.doneTodayKeys, autopilot: autopilotOffer,
                          onNew: { routineEditor = RoutineEditorTarget(day: nil) },
                          onStart: { day in Task { await open(day) } },
                          onEdit: { day in routineEditor = RoutineEditorTarget(day: day) },
                          onDuplicate: { day in
                              guard let uid = session.userIdString else { return false }
                              let ok = CustomRoutines.duplicate(userId: uid, day: day)
                              if ok { routines = CustomRoutines.mine(userId: uid); Haptics.success(); A11y.announce("Rutina duplicada") }
                              return ok
                          },
                          onDelete: { day in
                              guard let uid = session.userIdString else { return false }
                              let ok = CustomRoutines.delete(userId: uid, day: day)
                              if ok { routines = CustomRoutines.mine(userId: uid); Haptics.success(); A11y.announce("Rutina borrada") }
                              return ok
                          },
                          onApply: { rid in Task { await applyRoutine(rid) } })
            .id("mis-rutinas")
    }

    // MARK: Cargar, guardar y abrir

    private func load() async {
        await model.load(userId: session.userId)
        // Entreno a medias guardado: la rutina lo ofrece como «Continuar entreno».
        resumableDay = session.userIdString.flatMap { ActiveWorkout.restore(userId: $0)?.day.day }
        await loadTrainingDays()
        let hidden = UserDefaults.standard.stringArray(forKey: "hidden_templates") ?? []
        templates = await TrainingRepo.routineTemplates().filter { !hidden.contains($0.id.uuidString) }
        if let userId = session.userId { await CustomRoutines.pullLibrary(userId: userId) }
        if let uid = session.userIdString { routines = CustomRoutines.mine(userId: uid) }
        // Entrenar y Mis rutinas: las miniaturas de todas las sesiones, por detrás (al abrir una ya están).
        let urls = model.days.flatMap { ($0.exercises ?? []).compactMap(\.image_url) }.compactMap(URL.init(string:))
        MediaPrefetch.thumbnails(urls)
    }

    /// Tus días de entreno (`trainingDays`) mientras el plan no tenga sesiones del piloto automático
    /// (vacío o todo tuyo): así, al crear tu primera rutina o al dejar el plan todo tuyo en el editor,
    /// «Completar con el autopiloto» ya sabe si ofrecerse, como en la web.
    /// Copia una plantilla a las rutinas propias (añade sus días a los días libres, sin reemplazar el plan).
    private func addToOwnRoutines(_ t: RoutineTemplate) async {
        guard let uid = session.userIdString else { return }
        Haptics.tap()
        let rid = UUID().uuidString
        let days = t.days.map { RoutineDay(day: $0.day, title: $0.day_title ?? "", exercises: $0.exercises ?? []) }
        _ = CustomRoutines.addRoutine(userId: uid, name: t.name, days: days, routine_id: rid)
        routines = CustomRoutines.mine(userId: uid)
        A11y.announce("Rutina \(t.name) añadida a tus rutinas")
        Haptics.success()
    }

    private func applyTemplate(_ t: RoutineTemplate) async {
        guard let userId = session.userId else { return }
        Haptics.tap()
        do {
            model.days = try await TrainingRepo.applyRoutine(userId: userId, days: t.days, routineId: t.id.uuidString, name: t.name)
            await load()
            A11y.announce("Rutina \(t.name) aplicada: \(model.days.count) sesiones")
            Haptics.success()
        } catch {
            A11y.announce("No se pudo aplicar la rutina. Comprueba la conexión e inténtalo de nuevo.")
            Haptics.error()
        }
    }

    private func loadTrainingDays() async {
        guard let userId = session.userId, model.sessions.allSatisfy({ $0.custom == true }) else { return }
        trainingDays = await TrainingRepo.trainingFrequency(userId: userId)
    }

    /// «Aplicar al plan»: tu semana pasa a ser esta rutina (antes solo la marcaba, sin tocar el plan).
    private func applyRoutine(_ rid: String) async {
        guard let userId = session.userId, let uid = session.userIdString else { return }
        let days = CustomRoutines.mine(userId: uid).filter { ($0.routine_id ?? CustomRoutines.routineKey($0)) == rid }
        guard let first = days.first else { A11y.announce("Rutina no encontrada"); return }
        Haptics.tap()
        do {
            model.days = try await TrainingRepo.applyRoutine(userId: userId, days: days, routineId: rid, name: first.routine_name)
            await load()
            A11y.announce("Rutina \(CustomRoutines.name(first)) aplicada: \(model.days.count) sesiones")
            Haptics.success()
        } catch {
            A11y.announce("No se pudo aplicar la rutina. Comprueba la conexión e inténtalo de nuevo.")
            Haptics.error()
        }
    }

    /// «Completar con el autopiloto» (web `Dashboard.tsx`, `generatePlanGuarded`): generate-plan prepara
    /// las sesiones que faltan alrededor de tus rutinas (nunca las toca) y el plan se vuelve a leer.
    /// Devuelve cuántas rutinas respetó, o nil si no se pudo.
    private func completeWithAutopilot() async -> Int? {
        guard let userId = session.userId, let kept = await TrainingRepo.generateStarterPlan(userId: userId) else { return nil }
        await load()
        return kept
    }

    /// Rutinas propias: el cambio se guarda sobre el plan guardado y la pantalla se pone al día.
    /// Lo que no cabe se dice (anuncio y nota en «Mis rutinas»); nunca falla en silencio.
    private func commit(_ done: String, _ change: @escaping ([DayPlan]) -> CustomRoutines.Change) async -> Bool {
        guard let userId = session.userId else { return false }
        switch await TrainingRepo.commitRoutine(userId: userId, change) {
        case .ok(let plans, _):
            model.days = plans
            Haptics.success()
            A11y.announce(done)
            return true
        case .limit:
            Haptics.warning()
            A11y.announce(CustomRoutines.limitMessage)
            return false
        case .missing, .failed:
            Haptics.error()
            A11y.announce("No se pudo guardar. Comprueba la conexión e inténtalo de nuevo.")
            return false
        }
    }

    private func personalize(day: String, name: String, icon: String?) async -> Bool {
        guard let userId = session.userId else { return false }
        do {
            model.days = try await TrainingRepo.saveSessionIdentity(userId: userId, plans: model.days, day: day, name: name, icon: icon)
            Haptics.success()
            return true
        } catch {
            Haptics.error()
            return false
        }
    }

    /// Abre la sesión o la rutina elegida: reanuda el entreno a medias, empieza uno nuevo (el mismo
    /// entreno que en Hoy: `ActiveWorkout` y su borrador) o, si es una actividad, la marca como hecha.
    private func open(_ day: String) async {
        guard let plan = model.days.first(where: { $0.day == day }) else { return }
        if let idString = session.userIdString,
           let draft = ActiveWorkout.restore(userId: idString), draft.day.day == plan.day {
            Haptics.tap()
            starting = false
            active = ActiveWorkout(draft: draft)
            return
        }
        guard !starting, !model.completedToday(plan.day) else { return }
        if plan.isGym {
            guard !(plan.exercises ?? []).isEmpty else { return }
            await start(plan)
        } else {
            guard let id = session.userId else { return }
            starting = true
            defer { starting = false }
            Haptics.success()
            try? await TrainingRepo.complete(userId: id, day: plan.day, date: LocalDate.string(), rpe: nil)
            await load()
        }
    }

    /// «Empezar entreno de hoy»: la siguiente sesión que falta esta semana, la misma que propone Hoy.
    private func openToday() async {
        guard active == nil else { return }
        if model.days.isEmpty { await load() }
        guard let next = RoutineOrder.nextPending(model.sessions, done: model.doneThisWeek), next.isGym,
              !model.completedToday(next.day) else { return }
        await open(next.day)
    }

    private func start(_ day: DayPlan) async {
        guard let id = session.userId, let idString = session.userIdString else { return }
        Haptics.tap()
        starting = true
        defer { starting = false }
        let names = (day.exercises ?? []).map(\.name)
        let previous = await TrainingRepo.previousSets(userId: id, exercises: names)
        let workout = ActiveWorkout(userId: idString, day: day, previous: previous)
        workout.previous = previous
        workout.previousRpe = await TrainingRepo.previousRpe(userId: id, exercises: names)
        struct Pref: Decodable { let original_exercise_name: String; let preferred_exercise_name: String? }
        let prefs: [Pref] = (try? await Backend.client.from("exercise_user_preferences").select("original_exercise_name, preferred_exercise_name")
            .eq("user_id", value: id).execute().value) ?? []
        for p in prefs { if let r = p.preferred_exercise_name, names.contains(p.original_exercise_name) { workout.swaps[p.original_exercise_name] = r } }
        workout.draft.currentExercise = 0
        workout.openExercises = [0]
        active = workout
    }

    /// Entreno vacío desde la cabecera: el mismo que en Hoy (`routine_name` «Entrenamiento libre»).
    private func startEmpty(_ exercises: [GymExercise]) async {
        guard !exercises.isEmpty, let id = session.userId, let idString = session.userIdString else { return }
        let day = DayPlan(day: DayNames.today, type: "gimnasio", routine_name: CustomRoutines.freeWorkoutName, muscle_focus: "", exercises: exercises)
        let previous = await TrainingRepo.previousSets(userId: id, exercises: exercises.map(\.name))
        let workout = ActiveWorkout(userId: idString, day: day, previous: previous)
        workout.previous = previous
        workout.previousRpe = await TrainingRepo.previousRpe(userId: id, exercises: exercises.map(\.name))
        workout.draft.currentExercise = 0
        workout.openExercises = [0]
        // La hoja del selector se cierra antes de abrir el entreno a pantalla completa.
        try? await Task.sleep(for: .milliseconds(350))
        active = workout
    }
}

/// Detalle de una rutina de la comunidad (ref. 05): portada, nombre con «Importar», tres datos,
/// descripción y el plan semanal con la letra de cada día.
private struct CommunityRoutineDetail: View {
    @Environment(\.dismiss) private var dismiss
    let template: RoutineTemplate
    var isAdmin = false
    let onApply: () -> Void
    let onSave: () -> Void
    var onEdited: (RoutineTemplate) -> Void = { _ in }
    @State private var editing = false

    private var exerciseCount: Int { template.days.reduce(0) { $0 + ($1.exercises?.count ?? 0) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    TemplateCover(url: template.cover_url, key: template.name)
                        .frame(maxWidth: .infinity).frame(height: 190).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
                    HStack(alignment: .center, spacing: 12) {
                        Text(template.name).font(.heading(26, relativeTo: .title2)).accessibilityAddTraits(.isHeader)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Importar") { Haptics.tap(); onSave(); dismiss() }
                            .buttonStyle(PillButtonStyle(kind: .primary, height: 40)).fixedSize()
                    }
                    HStack(spacing: 0) {
                        stat("calendar", "\(template.days.count) días\n/ semana")
                        Divider().frame(height: 36).overlay(Palette.secondary)
                        stat("dumbbell", "\(exerciseCount) ejercicios")
                        Divider().frame(height: 36).overlay(Palette.secondary)
                        stat("clock", template.days.compactMap(\.estimatedMinutes).max().map { "≈ \($0) min" } ?? "Libre")
                    }
                    .padding(.vertical, 12).surface(Radius.card)
                    if let description = template.description, !description.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Descripción").font(.apTitle3)
                            Text(description).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Plan semanal").font(.apTitle3)
                        VStack(spacing: 0) {
                            ForEach(Array(template.days.enumerated()), id: \.offset) { index, day in
                                if index > 0 { Divider().overlay(Palette.secondary).padding(.leading, 56) }
                                HStack(spacing: 12) {
                                    Text(day.day.hasPrefix("Mi") ? "X" : String(day.day.prefix(1)))
                                        .font(.apFootnote.weight(.bold)).foregroundStyle(Palette.gold)
                                        .frame(width: 30, height: 30).background(Circle().fill(Palette.secondary))
                                    (Text(day.day_title ?? day.routine_name ?? day.day).font(.apSubhead.weight(.semibold))
                                     + Text(day.muscle_focus.map { $0.isEmpty ? "" : " (\($0))" } ?? "").font(.apFootnote).foregroundStyle(Palette.muted))
                                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                    Text(DayPlan.countLabel(day.exercises?.count ?? 0, "ejercicio", "ejercicios"))
                                        .font(.apFootnote).foregroundStyle(Palette.muted)
                                }
                                .padding(.horizontal, 14).frame(minHeight: 52)
                            }
                        }
                        .surface(Radius.card)
                    }
                    Button { Haptics.tap(); onApply(); dismiss() } label: {
                        Label("Aplicar al plan", systemImage: "checkmark")
                    }.buttonStyle(.pillSecondary)
                }
                .padding(20).padding(.bottom, 24).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .screenBackground()
            .toolbar {
                #if os(iOS)
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "chevron.left").font(.system(size: 19, weight: .semibold)) }
                        .foregroundStyle(Palette.foreground).accessibilityLabel("Atrás")
                }.withoutGlass()
                #else
                ToolbarItem(placement: .primaryAction) { Button("Cerrar") { dismiss() } }
                #endif
                if isAdmin {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Editar") { Haptics.tap(); editing = true }.foregroundStyle(Palette.gold)
                    }
                }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .sheet(isPresented: $editing) {
                TemplateEditSheet(template: template) { onEdited($0) }
                    .presentationBackground(Palette.background)
            }
        }
    }

    private func stat(_ symbol: String, _ text: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(Palette.gold)
            Text(text).font(.apFootnote).multilineTextAlignment(.center).foregroundStyle(Palette.foreground)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Portada de una rutina de la comunidad: la suya si la tiene; si no, la foto de marca del gimnasio
/// (nunca la de un ejercicio suelto).
struct TemplateCover: View {
    let url: String?
    var key: String? = nil
    /// Sin portada propia: la del tipo de rutina (Push, Pull, Legs…) o, si no es ninguno, la de marca.
    private var fallback: String { key.flatMap { RoutineTypeCovers.bundled(for: $0) } ?? CoverPhoto.name(for: key) }

    var body: some View {
        Color.clear.overlay {
            if let url, let u = URL(string: url), u.scheme == "https" {
                CachedAsyncImage(url: u, maxSide: 900) { $0.resizable().scaledToFill() } placeholder: {
                    Image(fallback).resizable().scaledToFill()
                }
                .id(u)
            } else {
                Image(fallback).resizable().scaledToFill()
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// Editar una rutina de la comunidad (solo admin): nombre, descripción y foto de portada.
struct TemplateEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var template: RoutineTemplate
    let onSaved: (RoutineTemplate) -> Void
    @State private var photoItem: PhotosPickerItem?
    @State private var busy = false
    @State private var failed: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        TemplateCover(url: template.cover_url, key: template.name)
                            .frame(maxWidth: .infinity).frame(height: 190)
                            .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
                            .overlay(alignment: .bottomTrailing) {
                                Label("Cambiar foto", systemImage: "camera")
                                    .font(.apFootnote.weight(.semibold)).foregroundStyle(.white)
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(Capsule().fill(Color.black.opacity(0.6)))
                                    .padding(12)
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(busy)
                    field("Nombre") {
                        TextField("Nombre", text: $template.name)
                    }
                    field("Descripción (opcional)") {
                        TextField("Descripción", text: Binding(get: { template.description ?? "" },
                                                              set: { template.description = $0.isEmpty ? nil : $0 }), axis: .vertical)
                            .lineLimit(2...5)
                    }
                    if let failed { Text(failed).font(.apFootnote).foregroundStyle(Palette.destructive) }
                }
                .padding(20).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .screenBackground()
            .navigationTitle("Editar rutina")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.foregroundStyle(Palette.foreground)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Guardando…" : "Guardar") { Task { await save() } }
                        .fontWeight(.semibold).foregroundStyle(Palette.gold)
                        .disabled(busy || template.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onChange(of: photoItem) { _, item in Task { await upload(item) } }
        }
    }

    private func field<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted)
            content().font(.apBody).padding(.horizontal, 14).padding(.vertical, 12).surface(Radius.chip)
        }
    }

    private func upload(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self),
              let img = PlatformImage(data: data), let jpg = img.jpegData(maxSide: 1400) else { return }
        busy = true; defer { busy = false }
        if let url = await TrainingRepo.uploadTemplateCover(id: template.id, jpeg: jpg) {
            template.cover_url = url; failed = nil
        } else { failed = "No se pudo subir la foto. Inténtalo de nuevo." }
    }

    private func save() async {
        busy = true; defer { busy = false }
        template.name = template.name.trimmingCharacters(in: .whitespaces)
        if await TrainingRepo.saveTemplate(template) {
            Haptics.success(); onSaved(template); dismiss()
        } else {
            Haptics.error(); failed = "No se pudo guardar. Revisa la conexión."
        }
    }
}

extension ActiveWorkout: Identifiable { nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) } }

/// Fila de ejercicio de la lista (miniatura, nombre, «N series · R reps · descanso»).
struct ExerciseListRow: View {
    let exercise: GymExercise
    let separator: Bool
    let done: Bool

    var body: some View {
        HStack(spacing: 12) {
            ExerciseThumb(url: exercise.image_url, completed: done, name: exercise.name, muscleGroup: exercise.muscle_group, video: exercise.video_url)
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name).font(.apHeadline).lineLimit(2).foregroundStyle(done ? Palette.muted : Palette.foreground)
                Text("\(exercise.series) series · \(exercise.reps) reps · \(exercise.rest)").font(.apFootnote.monospacedDigit())
                    .foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        }
        .padding(.leading, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Miniatura única de ejercicio (como `ExerciseThumb` en la web): la foto (192 px, la misma petición
/// en toda la app) y, sin foto, la silueta con su músculo en dorado. Nunca un cuadro gris vacío. Con
/// clip de técnica, el ejercicio se mueve encima en bucle (`ExerciseLoopView`): la foto y el clip
/// salen de la biblioteca por su nombre (en tandas) y, mientras llegan, del plan.
struct ExerciseThumb: View {
    let url: String?
    var completed = false
    var size: CGFloat = 52
    /// Nombre (busca la foto y el clip en la biblioteca) y grupo muscular (la silueta sin foto).
    /// `pattern`, `stimulus` y `load` se aceptan por compatibilidad: la huella dibujada se retiró.
    var name: String = ""
    var muscleGroup: String? = nil
    var pattern: String? = nil
    var stimulus: String? = nil
    var load: String? = nil
    /// Clip que guarda el plan (el de la biblioteca manda en cuanto llega).
    var video: String? = nil
    /// `false` deja la miniatura quieta (Progreso, donde la cifra es la protagonista).
    var moves = true
    /// La foto y el clip que se pasan ya están al día (Admin): no se buscan por nombre en la biblioteca.
    var fresh = false
    @ObservedObject private var loops = ExerciseLoops.shared
    @ObservedObject private var light = LightMedia.shared
    @Environment(\.colorScheme) private var scheme

    /// La de la biblioteca (o la del plan); en modo claro, su versión clara si la tiene.
    private var ownPhoto: String? {
        let base = fresh || name.isEmpty ? url : loops.images[name] ?? url
        return fresh || name.isEmpty ? base : light.colorThumb(name, fallback: base)
    }
    /// La imagen del ejercicio manda (la de Admin → Ejercicios, por nombre: `exercise_media` o `image_url`).
    /// La figura 3D propia solo rellena el hueco de un ejercicio que no tiene ninguna imagen.
    private var figure: String? {
        guard !fresh, (ownPhoto ?? "").isEmpty else { return nil }
        return ExerciseFigure.image(name: name, pattern: pattern, muscleGroup: muscleGroup)
    }
    private var photo: String? { figure ?? ownPhoto }
    /// Las miniaturas son ilustraciones quietas y limpias: el clip (con su fondo negro) se reserva a la
    /// vista grande del ejercicio.
    private var clip: URL? {
        guard moves, !name.isEmpty, figure == nil, (photo ?? "").isEmpty else { return nil }
        if let p = photo, let u = URL(string: p), AnimatedFrames.isAnimated(u) { return nil }
        return fresh ? LoopRules.url(video) : loops.video(name, plan: video)
    }

    var body: some View {
        ZStack {
            // Fondo neutro; la imagen se muestra entera (máxima fidelidad, sin recorte ni zoom).
            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                .fill(Color.clear)
            ExerciseLoopView(url: clip, paused: completed) {
                if let photo, !photo.isEmpty, let u = URL(string: photo) {
                    // PNG real: fondo transparente y figura adaptada a oscuro/claro (ArtworkKeyer).
                    KeyedArtwork(url: u, maxSide: MediaSizing.thumbSide(size)) { Color.clear }
                        .id(u)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    silhouette
                }
            }
            if completed { ThumbDoneOverlay() }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .accessibilityHidden(true)
        .task(id: name) {
            if moves, !fresh {
                loops.want(name)
                // Al entrar en una lista, lo administrado en Admin → Ejercicios se relee si toca.
                await loops.refreshIfStale()
            }
            await light.load()
        }
    }

    private var silhouette: some View {
        ExerciseSilhouette(muscleGroup: muscleGroup)
            .padding(.vertical, size * 0.1)
            .opacity(completed ? 0.6 : 1)
    }
}

/// Fila que salta de línea (chips).
struct FlowRow: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 400
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
        return CGSize(width: width, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
    }
}


@MainActor
final class PlanModel: ObservableObject {
    @Published var days: [DayPlan] = []
    @Published var completions: [(day: String, date: String)] = []
    @Published var loading = false
    @Published var error: String?
    /// Ya hay una respuesta (red, memoria o disco). Hasta entonces nunca se pinta «sin rutina».
    @Published var loaded = false

    /// Siembra el plan y lo hecho desde la caché (memoria o disco) sin esperar a la red.
    init(userId: UUID? = nil) {
        guard let userId, let cached = TrainingRepo.instantPlan(userId: userId) else { return }
        days = cached
        completions = TrainingRepo.instantCompletions(userId: userId, since: LocalDate.daysAgo(6)) ?? []
        loaded = true
    }

    func load(userId: UUID?) async {
        guard let userId else { return }
        loading = true
        defer { loading = false; loaded = true }
        do {
            let fresh = try await TrainingRepo.plan(userId: userId)
            let rows = await TrainingRepo.completions(userId: userId, since: LocalDate.daysAgo(6))
            // Un único cambio, y solo si algo cambió: sin redibujos de más al refrescar.
            if fresh != days { days = fresh }
            if !rows.elementsEqual(completions, by: { $0.day == $1.day && $0.date == $1.date }) { completions = rows }
            TrainingRepo.saveCompletionsSnapshot(userId: userId, rows)
            error = nil
        } catch {
            self.error = "No se pudo cargar el plan."
        }
    }

    func completedToday(_ day: String) -> Bool {
        completions.contains { $0.day == day && $0.date == LocalDate.string() }
    }

    /// Sesiones de la rutina en orden (sin días de la semana).
    var sessions: [DayPlan] { RoutineOrder.sessions(days) }
    /// Sesiones hechas esta semana (desde el lunes).
    var doneThisWeek: Set<String> { RoutineOrder.doneThisWeek(completions) }
    /// Sesiones hechas hoy: su acción pasa a «completado».
    var doneTodayKeys: Set<String> { Set(completions.filter { $0.date == LocalDate.string() }.map(\.day)) }
}


/// Rutinas del plan como tarjetas de imagen con avance; al abrir una rutina aparecen sus sesiones y
/// cada sesión despliega ejercicios, técnica y acciones. En web, `TrainingPlanView` conserva la misma jerarquía.
struct RoutineListView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let days: [DayPlan]
    /// Sesiones hechas esta semana (su clave `day`).
    var doneThisWeek: Set<String> = []
    /// Sesiones hechas hoy: su acción pasa a ser «completado».
    var doneToday: Set<String> = []
    /// Sesión con un entreno a medias: su acción pasa a ser «Continuar entreno».
    var resumableDay: String? = nil
    /// «Mis rutinas» (rutinas propias con «Empezar» y, en «···», Editar, Duplicar y Borrar): va bajo las sesiones.
    var routines: AnyView? = nil
    var onEditPlan: (() -> Void)? = nil
    /// Guarda el nombre y el icono de una sesión; false si no se pudo.
    var onPersonalize: ((String, String, String?, String?) async -> Bool)? = nil
    var onOpen: (String) -> Void
    @State private var expanded: String?
    /// Sesión que se está personalizando (nombre e icono).
    @State private var personalizing: DayPlan?
    /// Todas plegadas a propósito (se tocó la abierta): no se vuelve a abrir sola la siguiente.
    @State private var collapsedAll = false
    @State private var detail: GymExercise?

    /// Estado de la sesión en la lista (como `SessionState` en la web).
    private enum RowState { case done, today, next }
    private struct RoutineGroup: Identifiable {
        let id: String
        let name: String
        let days: [DayPlan]
    }

    private var sessions: [DayPlan] { RoutineOrder.sessions(days) }
    private var next: DayPlan? { RoutineOrder.nextPending(sessions, done: doneThisWeek) }
    private var routineGroups: [RoutineGroup] {
        var order: [String] = []
        var grouped: [String: [DayPlan]] = [:]
        for plan in sessions {
            let name = plan.routine_name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            // Las sesiones del plan generado (sin `routine_id`: «Full body A», «B», «C») son días de una
            // misma rutina, no rutinas sueltas: van juntas en una tarjeta.
            _ = name
            let key = plan.routine_id.map { "id:\($0)" } ?? "plan"
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(plan)
        }
        return order.compactMap { key in
            guard let group = grouped[key], let first = group.first else { return nil }
            if key == "plan" { return RoutineGroup(id: key, name: RoutineGroupName.forPlan(group.map { $0.routine_name ?? $0.sessionName }), days: group) }
            let name = first.routine_name?.trimmingCharacters(in: .whitespacesAndNewlines)
            return RoutineGroup(id: key, name: (name?.isEmpty == false ? name! : first.sessionName), days: group)
        }
    }
    @State private var selectedRoutineID: String?
    /// Rutina abierta en su pantalla de detalle (ref. 02).
    @State private var pushedRoutine: String?
    /// Transición de zoom (iOS 18+): la tarjeta se abre hacia su pantalla, como en Fotos o Fitness.
    @Namespace private var cardZoom

    /// La sesión abierta pertenece a la tarjeta elegida y empieza por la siguiente pendiente.
    private var openKey: String? {
        if collapsedAll { return nil }
        guard let selectedRoutineID,
              let group = routineGroups.first(where: { $0.id == selectedRoutineID }) else { return nil }
        if let expanded, group.days.contains(where: { $0.day == expanded }) { return expanded }
        return (group.days.first(where: { !doneThisWeek.contains($0.day) }) ?? group.days.first)?.day
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(routineGroups) { group in
                routineCard(group)
            }
            if let routines { routines }
        }
        .sheet(item: $detail) { ex in
            // Sin foto, la ficha abre con la silueta de su músculo (nunca un hueco).
            TechniqueSheet(exercise: ex)
                .presentationBackground(Palette.card)
        }
        .sheet(item: $personalizing) { plan in
            SessionIdentitySheet(plan: plan, number: (sessions.firstIndex { $0.day == plan.day } ?? 0) + 1) { name, icon, image in
                await onPersonalize?(plan.day, name, icon, image) ?? false
            }
            .presentationBackground(Palette.card)
        }
        .onDisappear { TrainView.routinesOnly = false }
        // Re-tocar Entreno en la barra cierra la rutina abierta (como iOS vuelve a su raíz).
        .onReceive(NotificationCenter.default.publisher(for: .tabReselected)) { note in
            guard note.object as? AppSection == .train else { return }
            pushedRoutine = nil
        }
        .navigationDestination(item: $pushedRoutine) { id in
            if let group = routineGroups.first(where: { $0.id == id }) {
                RoutineDetailScreen(name: group.name, days: group.days, doneThisWeek: doneThisWeek, doneToday: doneToday,
                                    resumableDay: resumableDay, onEdit: onEditPlan) { day in onOpen(day) }
                    .modifier(ZoomDestination(id: id, ns: cardZoom))
            }
        }
    }

    /// Tarjeta principal de rutina (estilo Fitness+): portada a sangre arriba y datos debajo, sobre la
    /// superficie del sistema. La foto es una imagen completa, sin máscaras ni filtros, así que se ve igual
    /// de bien en modo oscuro y claro; la portada propia aparece con un fundido sobre la incluida.
    private func routineCard(_ group: RoutineGroup) -> some View {
        let exerciseCount = group.days.reduce(0) { $0 + ($1.exercises?.count ?? 0) }
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        return Button {
            Haptics.selection()
            pushedRoutine = group.id
        } label: {
            // Como la tarjeta de Hoy: la portada llena la tarjeta y el texto va encima, sobre un degradado.
            ZStack(alignment: .bottomLeading) {
                RoutineCardCover(url: group.days.first?.cover_url, key: group.name)
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipped()
                LinearGradient(stops: [.init(color: .clear, location: 0.25), .init(color: .black.opacity(0.85), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(group.days.count) \(group.days.count == 1 ? "sesión" : "sesiones") · \(exerciseCount) \(exerciseCount == 1 ? "ejercicio" : "ejercicios")")
                            .font(.apFootnote.weight(.semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.75))
                        Text(group.name).font(.heading(28, relativeTo: .title2)).foregroundStyle(.white)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        weekProgress(for: group).padding(.top, 4).environment(\.colorScheme, .dark)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 36, height: 36).background(.white.opacity(0.18), in: Circle())
                        .accessibilityHidden(true)
                }
                .padding(18)
            }
            .surface(Radius.card)
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(PressScaleStyle())
        .modifier(ZoomSource(id: group.id, ns: cardZoom))
        .accessibilityLabel("\(group.name), \(group.days.count) sesiones, \(exerciseCount) ejercicios")
        .accessibilityHint("Abre la rutina y su plan semanal")
    }

    /// Progreso por rutina en la tarjeta de lista; cada tramo representa una sesión de ese plan.
    private func weekProgress(for group: RoutineGroup) -> some View {
        let done = group.days.filter { doneThisWeek.contains($0.day) }.count
        let total = group.days.count
        let fraction = total > 0 ? CGFloat(done) / CGFloat(total) : 0
        let percent = Int((fraction * 100).rounded())
        return VStack(alignment: .leading, spacing: 4) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.secondary)
                    Capsule().fill(Palette.gold).frame(width: proxy.size.width * fraction)
                }
            }
            .frame(height: 5)
            HStack(spacing: 6) {
                Text("\(done)/\(total) esta semana").font(.apCaption).foregroundStyle(Palette.muted)
                Spacer(minLength: 4)
                Text("\(percent)%").font(.apCaption.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.muted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Esta semana: \(done) de \(total) sesiones, \(percent) por ciento")
    }

    /// «Hoy» es la siguiente sesión mientras hoy no se haya entrenado (la misma que propone Hoy).
    private func state(of plan: DayPlan) -> RowState? {
        if doneThisWeek.contains(plan.day) { return .done }
        if next?.day == plan.day { return doneToday.isEmpty ? .today : .next }
        return nil
    }

    private func spoken(_ state: RowState?) -> String {
        switch state {
        case .done: return ", hecha esta semana"
        case .today: return ", para hoy"
        case .next: return ", siguiente"
        case nil: return ""
        }
    }

    /// Fila de la lista: miniatura, nombre, músculos y «6 ejercicios · ≈ 45 min», con su estado a la derecha.
    private func sessionRow(_ number: Int, _ plan: DayPlan) -> some View {
        let isExpanded = openKey == plan.day
        let state = state(of: plan)
        let muscles = plan.sessionMuscles
        let line = plan.summaryLine
        return Button {
            Haptics.selection()
            // Tocar la abierta la pliega; tocar otra la abre.
            withAnimation(reduceMotion ? nil : .snappy) {
                if isExpanded { collapsedAll = true; expanded = nil } else { collapsedAll = false; expanded = plan.day }
            }
        } label: {
            HStack(spacing: 14) {
                rowThumb(plan)
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.sessionName).font(.apHeadline).foregroundStyle(Palette.foreground)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    // Con letra grande bajan de línea (hasta dos), nunca se corta una cifra con su unidad.
                    if !muscles.isEmpty {
                        Text(muscles).font(.apSubhead).foregroundStyle(Palette.muted).lineLimit(2)
                    }
                    Text(line).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                stateBadge(state)
                DisclosureChevron()
                    .foregroundStyle(isExpanded ? Palette.foreground : Palette.muted.opacity(0.6))
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SessionRowStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sesión \(number): \(plan.sessionName)\(muscles.isEmpty ? "" : ", \(muscles)"), \(line)\(spoken(state))")
        .accessibilityAddTraits(isExpanded ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(isExpanded ? "Pliega la sesión" : "Abre la sesión y sus ejercicios")
    }

    /// «Hoy» en una píldora dorada tenue, «Hecha» con su check dorado y «Siguiente» en gris.
    @ViewBuilder private func stateBadge(_ state: RowState?) -> some View {
        switch state {
        case .done:
            // El entrenamiento no usa verde: su estado «hecho» es dorado (tokens.md).
            HStack(spacing: 4) {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                Text("Hecha")
            }
            .font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
            .fixedSize()
            .accessibilityHidden(true)
        case .today:
            Text("Hoy").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.gold)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Palette.gold.opacity(0.15), in: Capsule())
                .fixedSize()
                .accessibilityHidden(true)
        case .next:
            Text("Siguiente").font(.apFootnote.weight(.medium)).foregroundStyle(Palette.muted)
                .fixedSize()
                .accessibilityHidden(true)
        case nil:
            EmptyView()
        }
    }

    /// Foto de la fila: su icono, su portada, la del primer ejercicio o la de marca; la actividad, su llama.
    @ViewBuilder private func rowThumb(_ plan: DayPlan) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
        if let emoji = SessionIdentity.clean(plan.session_icon) {
            Text(emoji).font(.system(size: 28))
                .frame(width: 56, height: 56)
                .background(Palette.secondary, in: shape)
                .accessibilityHidden(true)
        } else if plan.isGym {
            let exercise = plan.exercises?.first
            ExerciseThumb(url: exercise?.image_url, size: 56,
                          name: exercise?.name ?? plan.sessionName,
                          muscleGroup: exercise?.muscle_group ?? plan.sessionMuscles,
                          video: exercise?.video_url)
                .clipShape(shape)
        } else {
            Image(systemName: "flame").font(.system(size: 22, weight: .medium))
                .foregroundStyle(Palette.gold)
                .frame(width: 56, height: 56)
                .background(Palette.secondary, in: shape)
                .accessibilityHidden(true)
        }
    }

    /// Lo que se abre bajo la fila elegida, dentro de la misma tarjeta: la acción, los ejercicios y
    /// «Nombre e icono» (lo secundario, tranquilo y al final).
    @ViewBuilder private func session(_ plan: DayPlan) -> some View {
        let exercises = plan.exercises ?? []
        VStack(alignment: .leading, spacing: 0) {
            if hasAction(plan) {
                action(plan).padding(.horizontal, 16).padding(.bottom, 8)
            }
            if plan.isGym {
                if exercises.isEmpty {
                    Text("Añade sus ejercicios con «Editar» y empiézala cuando quieras.")
                        .font(.apSubhead).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16).padding(.bottom, 8)
                } else {
                    ForEach(Array(exercises.enumerated()), id: \.offset) { i, ex in
                        exerciseRow(ex, last: i == exercises.count - 1)
                    }
                }
            } else {
                infoRow("flame", "Intensidad", plan.intensity.flatMap { $0.isEmpty ? nil : $0 } ?? "Libre", last: false)
                infoRow("clock", "Duración", planDurations(plan), last: true)
            }
            if onPersonalize != nil {
                Button { Haptics.selection(); personalizing = plan } label: {
                    Label("Nombre e icono", systemImage: "pencil")
                        .font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                        .padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
                .accessibilityHint("Cambia el nombre y el icono de esta sesión")
            }
        }
        .padding(.bottom, 8)
    }

    /// Ejercicio de la sesión abierta: miniatura (con su clip), nombre, su músculo y el descanso, y «3 × 8».
    private func exerciseRow(_ ex: GymExercise, last: Bool) -> some View {
        Button { detail = ex } label: {
            HStack(spacing: 12) {
                // Miniaturas uniformes (40, como `size="sm"` en la web) y mismo padding en todas las filas.
                ExerciseThumb(url: ex.image_url, size: 40, name: ex.name, muscleGroup: ex.muscle_group, video: ex.video_url)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ex.name).font(.apBody).foregroundStyle(Palette.foreground).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    // Su músculo y el descanso con su unidad («90 s», «2 min»), sin partir; el tipo, en la ficha.
                    let rest = ex.rest.trimmingCharacters(in: .whitespaces).isEmpty ? nil
                        : "Descanso\u{00A0}\(PlanEditorValues.restLabel(ex.rest).replacingOccurrences(of: " ", with: "\u{00A0}"))"
                    let info = [ex.muscle_group, rest].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                    if !info.isEmpty {
                        Text(info).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Ancho propio y números tabulares: la columna queda alineada a la derecha y no se parte nunca.
                Text("\(ex.series)\u{00A0}×\u{00A0}\(ex.reps)").font(.apBody.monospacedDigit())
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                DisclosureChevron()
                    .foregroundStyle(Palette.muted.opacity(0.5))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(minHeight: 56)
            .overlay(alignment: .bottom) {
                // 16 + 40 (foto) + 12: el separador empieza donde el texto.
                if !last {
                    Rectangle().fill(Palette.separator).frame(height: 0.5)
                        .padding(.leading, 68).padding(.trailing, 16)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SessionRowStyle())
        .contextMenu {
            Button { Haptics.tap(); detail = ex } label: {
                Label("Ficha de técnica", systemImage: "info.circle")
            }
        }
        .accessibilityHint("Abre la ficha de técnica del ejercicio")
    }

    /// Hay acción que enseñar arriba: empezar, continuar, marcar la actividad o el estado «hecho».
    private func hasAction(_ plan: DayPlan) -> Bool {
        !plan.isGym || doneToday.contains(plan.day) || !(plan.exercises ?? []).isEmpty
    }

    /// Acción de la sesión elegida: empezar o continuar el entreno, marcar la actividad o el estado hecho.
    @ViewBuilder private func action(_ plan: DayPlan) -> some View {
        let done = doneToday.contains(plan.day)
        if plan.isGym {
            if done {
                completedLabel("Entrenamiento completado")
            } else {
                Button { Haptics.tap(); onOpen(plan.day) } label: {
                    Label(resumableDay == plan.day ? "Continuar entreno" : "Empezar sesión", systemImage: "play.fill")
                }
                .buttonStyle(.pill)
            }
        } else if done {
            completedLabel("Actividad completada")
        } else {
            Button("Marcar actividad como hecha") { Haptics.tap(); onOpen(plan.day) }.buttonStyle(.pill)
        }
    }

    /// Estado «hecho» de la sesión: misma forma y alto que la píldora de acción, en dorado y sin acción.
    private func completedLabel(_ title: String) -> some View {
        Label(title, systemImage: "checkmark.circle.fill")
            .font(.apHeadline).foregroundStyle(Palette.gold)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Palette.gold.opacity(0.14), in: Capsule())
            .accessibilityElement(children: .combine)
    }

    /// Duración del plan; si el campo viene vacío, se estima por series y descansos (o «Libre», como la web).
    private func planDurations(_ plan: DayPlan) -> String {
        if let d = plan.duration?.trimmingCharacters(in: .whitespaces), !d.isEmpty { return d }
        guard let minutes = plan.estimatedMinutes else { return "Libre" }
        return "≈\u{00A0}\(minutes)\u{00A0}min"
    }

    private func infoRow(_ icon: String, _ title: String, _ value: String, last: Bool) -> some View {
        HStack(spacing: 12) {
            Image(icon).renderingMode(.template).resizable().frame(width: 20, height: 20)
                .foregroundStyle(Palette.muted).frame(width: 28)
            Text(title).font(.apBody)
            Spacer(minLength: 8)
            Text(value).font(.apBody).foregroundStyle(Palette.muted)
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }
        .frame(minHeight: 48)
        .padding(.horizontal, 16)
        .overlay(alignment: .bottom) {
            // 16 + 28 (icono) + 12: el separador empieza donde empieza el texto.
            if !last {
                Rectangle().fill(Palette.separator).frame(height: 0.5)
                    .padding(.leading, 56).padding(.trailing, 16)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Plan sin sesiones: tarjeta vacía con su icono, el siguiente paso y «Editar plan».
    private func emptyCard(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(Palette.gold.opacity(0.15)).frame(width: 64, height: 64)
                Image(icon).renderingMode(.template).resizable().frame(width: 26, height: 26).foregroundStyle(Palette.gold)
            }
            .accessibilityHidden(true)
            Text(title).font(.apHeadline).padding(.top, 16)
            Text(message).font(.apSubhead).foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if let onEditPlan {
                Button("Editar plan") { Haptics.tap(); onEditPlan() }
                    .buttonStyle(PillButtonStyle(kind: .secondary, height: 44))
                    .fixedSize()
                    .padding(.top, 20)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 24)
        .frame(maxWidth: .infinity, minHeight: 260)
        .surface(Radius.hero)
    }

}

/// Fila de una lista dentro de una tarjeta: al pulsarla se ilumina con `Palette.accent` (como
/// `active:bg-accent` en la web), sin hundirse.
private struct ZoomSource: ViewModifier {
    let id: String; let ns: Namespace.ID
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *) {
            content.matchedTransitionSource(id: id, in: ns) { $0.clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous)) }
        } else { content }
        #else
        content
        #endif
    }
}

private struct ZoomDestination: ViewModifier {
    let id: String; let ns: Namespace.ID
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *) { content.navigationTransition(.zoom(sourceID: id, in: ns)) } else { content }
        #else
        content
        #endif
    }
}

/// Pulsación de tarjeta con imagen: se hunde un poco con un muelle, sin cambiar de color.
private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

/// Portada de la tarjeta de rutina: la incluida desde el primer fotograma y, si la rutina tiene la suya,
/// esta entra con un fundido (sin saltos ni recuadros vacíos al cargar o al volver atrás).
private struct RoutineCardCover: View {
    let url: String?
    let key: String
    var body: some View {
        Color.clear.overlay {
            ZStack {
                RoutineTypeCoverImage(name: key, fallbackKey: key)
                if let url, let u = URL(string: url), u.scheme == "https" {
                    CachedAsyncImage(url: u, maxSide: 900) { image in
                        image.resizable().scaledToFill().transition(.opacity)
                    } placeholder: { Color.clear }
                    .id(u)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct SessionRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Palette.accent : Color.clear)
    }
}

/// «Personalizar sesión» (`SessionIdentitySheet.tsx`): nombre propio o sugerido y un icono
/// (la foto de la sesión, un emoji propio o el sugerido según sus ejercicios).
struct SessionIdentitySheet: View {
    let plan: DayPlan
    let number: Int
    let onSave: (String, String?, String?) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var icon: String?
    @State private var photoItem: PhotosPickerItem?
    @State private var customImage: String?
    @State private var saving = false
    @State private var failed = false

    init(plan: DayPlan, number: Int, onSave: @escaping (String, String?, String?) async -> Bool) {
        self.plan = plan
        self.number = number
        self.onSave = onSave
        _name = State(initialValue: plan.routine_name ?? "")
        _icon = State(initialValue: SessionIdentity.clean(plan.session_icon))
        _customImage = State(initialValue: plan.cover_url)
    }

    private var suggestedName: String { SessionIdentity.suggestedName(plan) }
    private var suggestedIcon: String { SessionIdentity.suggestedIcon(plan) }
    private var options: [String] { [suggestedIcon] + SessionIdentity.emojis.filter { $0 != suggestedIcon } }
    private let columns = [GridItem(.adaptive(minimum: 48, maximum: 56), spacing: 10)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sesión \(number)").font(.apFootnote.weight(.medium)).foregroundStyle(Palette.muted)
                    Text("Personalizar sesión").font(.inter(size: 22, weight: .bold)).tracking(-0.4)
                        .accessibilityAddTraits(.isHeader)
                }

                if plan.isGym {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Nombre").font(.apSubhead.weight(.semibold))
                        PillField(label: suggestedName, text: $name)
                        if name.trimmingCharacters(in: .whitespaces) != suggestedName {
                            Button { Haptics.selection(); name = suggestedName } label: {
                                (Text("Sugerido: ").foregroundStyle(Palette.muted) + Text(suggestedName).foregroundStyle(Palette.foreground))
                                    .font(.apSubhead)
                                    .padding(.horizontal, 16).frame(minHeight: 44)
                                    .background(Palette.secondary, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Usar el nombre sugerido: \(suggestedName)")
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Icono").font(.apSubhead.weight(.semibold))
                    Text(plan.isGym ? "La foto de la sesión o un emoji. El sugerido, con el punto dorado, sale de sus ejercicios."
                                    : "El icono de la actividad o un emoji. El sugerido lleva el punto dorado.")
                        .font(.apFootnote).foregroundStyle(Palette.muted)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                        iconOption(nil)
                        ForEach(options, id: \.self) { iconOption($0) }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Imagen de portada").font(.apSubhead.weight(.semibold))
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        HStack {
                            if let customImage, let url = URL(string: customImage), url.isFileURL, let img = PlatformImage(contentsOfFile: url.path) {
                                Image(platformImage: img).resizable().scaledToFill().frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: Radius.chip))
                            } else if let customImage, !customImage.isEmpty {
                                Text("Imagen elegida").font(.apBody)
                            } else {
                                Label("Elegir foto de la galería", systemImage: "photo")
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Palette.secondary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .onChange(of: photoItem) { _, item in
                        Task { await savePickedImage(item) }
                    }
                }

                if failed {
                    Text("No se pudo guardar. Inténtalo de nuevo.").font(.apFootnote).foregroundStyle(Palette.destructive)
                        .accessibilityAddTraits(.updatesFrequently)
                }

                Button(saving ? "Guardando…" : "Guardar") {
                    Task {
                        saving = true
                        failed = false
                        let ok = await onSave(name, icon, customImage)
                        saving = false
                        if ok { dismiss() } else { failed = true; A11y.announce("No se pudo guardar") }
                    }
                }
                .buttonStyle(.pill)
                .disabled(saving || (plan.isGym && name.trimmingCharacters(in: .whitespaces).isEmpty))
            }
            .padding(24)
        }
        .presentationDetents([.large])
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 560)
        #endif
    }

    private func savePickedImage(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let url = dir.appendingPathComponent("session-cover-\(plan.day).jpg")
        try? data.write(to: url)
        await MainActor.run { customImage = url.absoluteString }
    }

    /// Una opción del icono: `nil` es la foto de la sesión (o la llama de la actividad).
    private func iconOption(_ value: String?) -> some View {
        let selected = icon == value
        let shape = RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
        return Button { Haptics.selection(); icon = value } label: {
            Group {
                if let value {
                    Text(value).font(.system(size: 24))
                } else {
                    Image(systemName: plan.isGym ? "photo" : "flame")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(plan.isGym ? Palette.muted : Palette.gold)
                }
            }
            .frame(width: 48, height: 48)
            .background(Palette.secondary, in: shape)
            .overlay(shape.strokeBorder(selected ? Palette.gold : .clear, lineWidth: 2))
            .overlay(alignment: .topTrailing) {
                if value == suggestedIcon {
                    Circle().fill(Palette.gold).frame(width: 10, height: 10)
                        .overlay(Circle().stroke(Palette.card, lineWidth: 2)).offset(x: 2, y: -2)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(value.map { $0 == suggestedIcon ? "\($0), sugerido" : $0 } ?? (plan.isGym ? "Foto de la sesión" : "Icono de actividad"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Figura 3D propia de cada ejercicio (Blender, músculo trabajado en dorado), como
/// `exerciseFigure` / `exerciseFigureKey` en la web: mismas reglas por nombre, patrón y grupo muscular.
enum ExerciseFigure {
    static let base = "https://cdn.jsdelivr.net/gh/N1C0SM/Autopilot@main/public/exercise-3d/"
    private static let nameRules: [(String, String)] = [
        ("hip thrust|puente de gluteo|glute bridge", "hipThrust"),
        ("rumano|\\brdl\\b|romanian", "romanianDeadlift"),
        ("peso muerto|deadlift", "deadlift"),
        ("bulgar|split squat", "splitSquat"),
        ("zancada|estocada|lunge", "lunge"),
        ("goblet", "gobletSquat"),
        ("prensa|leg press", "legPress"),
        ("lever|planche|plancha (tuck|straddle|completa|full|lean)|muscle.?up|handstand|\\bpino\\b|l-sit|\\bl sit\\b|bandera|human flag", "skill"),
        ("sentadilla|squat", "squat"),
        ("press (de )?banca|bench", "benchPress"),
        ("press militar|press (de )?hombros?|overhead|press arnold", "overheadPress"),
        ("fondos|\\bdips?\\b", "dips"),
        ("flexion(es)? de brazos|flexiones|push.?ups?", "pushUp"),
        ("dominada|pull.?ups?|chin.?ups?", "pullUp"),
        ("triceps|press frances|pushdown|skull", "triceps"),
        ("jalon|pulldown", "latPulldown"),
        ("face pull", "facePull"),
        ("\\bremo\\b|\\brow\\b", "row"),
        ("elevaci(on|ones) laterale?s?|lateral raise", "lateralRaise"),
        ("curl femoral|femoral|leg curl|hamstring curl", "legCurl"),
        ("extensi(on|ones) de (cuadriceps|pierna)|leg extension", "legExtension"),
        ("\\bcurl\\b", "bicepsCurl"),
        ("apertura|cruce de polea|pec deck|contractora|\\bfly\\b|\\bflyes?\\b", "chestFly"),
        ("rueda|ab wheel|rollout", "rollout"),
        ("elevaci(on|ones) de piernas|leg raise|rodillas al pecho", "legRaise"),
        ("plancha|plank", "plank"),
        ("abdominal|crunch|encogimiento", "crunch"),
        ("gemelo|pantorrilla|calf", "calfRaise"),
    ]
    private static let patterns = ["empuje": "push", "tiron": "pull", "sentadilla": "squat", "bisagra": "hinge", "core": "core"]
    private static let muscles = ["pecho": "push", "hombros": "push", "triceps": "push", "espalda": "pull", "biceps": "pull",
                                  "romboides": "pull", "trapecios": "pull", "antebrazos": "pull", "piernas": "squat",
                                  "aductores": "squat", "abductores": "squat", "gluteos": "hinge", "isquiotibiales": "hinge",
                                  "lumbares": "hinge", "core": "core", "serrato": "core"]
    private static func norm(_ s: String?) -> String {
        (s ?? "").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
    static func key(name: String?, pattern: String? = nil, muscleGroup: String? = nil) -> String? {
        let n = norm(name)
        if !n.isEmpty {
            for (pat, key) in nameRules where n.range(of: pat, options: .regularExpression) != nil { return key }
        }
        if let k = patterns[norm(pattern)] { return k }
        return muscles[norm(muscleGroup)]
    }
    static func image(name: String?, pattern: String? = nil, muscleGroup: String? = nil) -> String? {
        key(name: name, pattern: pattern, muscleGroup: muscleGroup).map { base + $0 + ".webp" }
    }
    static func video(name: String?, pattern: String? = nil, muscleGroup: String? = nil) -> URL? {
        key(name: name, pattern: pattern, muscleGroup: muscleGroup).flatMap { URL(string: base + $0 + ".mp4") }
    }
}

/// Animaciones de Gym Visual con licencia (como `gymVisual.ts` en la web): subidas desde Admin →
/// Biblioteca a `site-assets/exercise-images/gymvisual/`; mandan sobre la figura 3D, sin crédito en
/// pantalla (lo decide la licencia del dueño).
enum GymVisual {
    static let folder = "exercise-images/gymvisual/"
    static func isLicensed(_ url: String?) -> Bool { url?.contains("/" + folder) == true }
}

// Entreno (ref. 02): de la lista de rutinas se entra al detalle de la rutina (portada, avance y
// «Plan semanal») y de ahí al detalle de una sesión (tres cifras, sus ejercicios y «Empezar sesión»).

/// Botón dorado fijo al pie de una pantalla de Entreno, sobre un degradado negro.
struct BottomGoldAction: View {
    let title: String
    var symbol: String? = "play.fill"
    let action: () -> Void

    var body: some View {
        Button { Haptics.tap(); action() } label: {
            if let symbol { Label(title, systemImage: symbol) } else { Text(title) }
        }
        .buttonStyle(.pill)
        .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 12)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Palette.background.opacity(0), Palette.background], startPoint: .top, endPoint: .center))
    }
}

/// Cifra en una tesela: icono dorado, valor y etiqueta (detalle de sesión y de plantilla).
struct StatTile: View {
    let symbol: String
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 20, weight: .regular)).foregroundStyle(Palette.gold)
            Text(value).font(.figure(size: 20)).monospacedDigit().foregroundStyle(Palette.foreground)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 14)
        .surface(Radius.tile)
        .accessibilityElement(children: .combine)
    }
}

struct RoutineDetailScreen: View {
    let name: String
    let days: [DayPlan]
    var doneThisWeek: Set<String> = []
    var doneToday: Set<String> = []
    var resumableDay: String?
    var onEdit: (() -> Void)?
    let onOpen: (String) -> Void
    @State private var pushed: DayPlan?

    private var next: DayPlan? { days.first { !doneThisWeek.contains($0.day) } }
    private var doneCount: Int { days.filter { doneThisWeek.contains($0.day) }.count }
    private var exerciseCount: Int { days.reduce(0) { $0 + ($1.exercises?.count ?? 0) } }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    hero
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Plan semanal").font(.apTitle3).accessibilityAddTraits(.isHeader)
                        VStack(spacing: 0) {
                            ForEach(Array(days.enumerated()), id: \.element.day) { index, plan in
                                if index > 0 { Divider().overlay(Palette.secondary).padding(.leading, 60) }
                                sessionRow(index + 1, plan)
                            }
                        }
                        .surface(Radius.card)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 120)
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            if let next, next.isGym, !(next.exercises ?? []).isEmpty, !doneToday.contains(next.day) {
                let number = (days.firstIndex { $0.day == next.day } ?? 0) + 1
                BottomGoldAction(title: resumableDay == next.day || doneCount > 0 ? "Continuar sesión \(number)" : "Empezar sesión \(number)") {
                    onOpen(next.day)
                }
            }
        }
        .screenBackground()
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        #endif
        .toolbar {
            if let onEdit {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Editar rutina", systemImage: "pencil") { onEdit() }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Palette.foreground)
                            .frame(width: 40, height: 40).background(Circle().fill(Palette.card))
                    }
                    .accessibilityLabel("Más opciones")
                }.withoutGlass()
            }
        }
        // Re-tocar Entreno en la barra cierra la sesión abierta (como iOS vuelve a su raíz).
        .onReceive(NotificationCenter.default.publisher(for: .tabReselected)) { note in
            guard note.object as? AppSection == .train else { return }
            pushed = nil
        }
        .navigationDestination(item: $pushed) { plan in
            SessionDetailScreen(plan: plan, number: (days.firstIndex { $0.day == plan.day } ?? 0) + 1,
                                done: doneToday.contains(plan.day), resumable: resumableDay == plan.day) { onOpen(plan.day) }
        }
    }

    private var hero: some View {
        let fraction = days.isEmpty ? 0 : CGFloat(doneCount) / CGFloat(days.count)
        return VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                cover.frame(height: 190).frame(maxWidth: .infinity).clipped()
                LinearGradient(colors: [.clear, Palette.card.opacity(0.95)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.heading(26, relativeTo: .title2)).foregroundStyle(.white)
                        .lineLimit(2).accessibilityAddTraits(.isHeader)
                    let muscles = days.map(\.sessionMuscles).filter { !$0.isEmpty }.prefix(2).joined(separator: " · ")
                    if !muscles.isEmpty { Text(muscles).font(.apSubhead).foregroundStyle(.white.opacity(0.75)).lineLimit(1) }
                }
                .padding(16)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 18) {
                    Label(DayPlan.countLabel(days.count, "sesión", "sesiones"), systemImage: "calendar")
                    Label(DayPlan.countLabel(exerciseCount, "ejercicio", "ejercicios"), systemImage: "dumbbell")
                }
                .font(.apFootnote).foregroundStyle(Palette.foreground)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Esta semana: \(doneCount) de \(days.count)").font(.apFootnote).foregroundStyle(Palette.muted)
                        Spacer()
                        Text("\(Int((fraction * 100).rounded())) %").font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Palette.secondary)
                            Capsule().fill(Palette.gold).frame(width: proxy.size.width * fraction)
                        }
                    }
                    .frame(height: 5)
                }
                .accessibilityElement(children: .combine)
            }
            .padding(16)
        }
        .surface(Radius.hero)
        .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
    }

    @ViewBuilder private var cover: some View {
        if let raw = days.first?.cover_url, let url = URL(string: raw), url.scheme == "https" {
            CachedAsyncImage(url: url, maxSide: 900) { $0.resizable().scaledToFill() } placeholder: {
                Image(CoverPhoto.name(for: name)).resizable().scaledToFill()
            }
        } else {
            Image(CoverPhoto.name(for: name)).resizable().scaledToFill()
        }
    }

    private func sessionRow(_ number: Int, _ plan: DayPlan) -> some View {
        let done = doneThisWeek.contains(plan.day)
        let isNext = next?.day == plan.day
        return Button { Haptics.selection(); pushed = plan } label: {
            HStack(spacing: 14) {
                ZStack {
                    if done {
                        Circle().fill(Palette.gold)
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.onGold)
                    } else if isNext {
                        Circle().fill(Palette.gold.opacity(0.2))
                        Image(systemName: "play.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.gold)
                    } else {
                        Circle().strokeBorder(Palette.muted.opacity(0.6), lineWidth: 1.5)
                    }
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sesión \(number) · \(plan.sessionName)").font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(2)
                    let sub = plan.sessionMuscles.isEmpty ? plan.summaryLine : plan.sessionMuscles
                    Text(sub).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6))
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 62)
            .background(isNext ? Palette.gold.opacity(0.08) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(done ? "Hecha" : isNext ? "Siguiente" : "")
    }
}

struct SessionDetailScreen: View {
    let plan: DayPlan
    let number: Int
    var done = false
    var resumable = false
    let onStart: () -> Void
    @State private var detail: GymExercise?

    private var exercises: [GymExercise] { plan.exercises ?? [] }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 10) {
                        StatTile(symbol: "dumbbell", value: "\(exercises.count)", label: "Ejercicios")
                        StatTile(symbol: "square.stack.3d.up", value: "\(exercises.reduce(0) { $0 + $1.series })", label: "Series")
                        StatTile(symbol: "clock", value: plan.estimatedMinutes.map { "≈\($0)′" } ?? "—", label: "Duración")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Ejercicios").font(.apTitle3).accessibilityAddTraits(.isHeader)
                        if exercises.isEmpty {
                            Text("Añade sus ejercicios desde «Editar» y empiézala cuando quieras.")
                                .font(.apSubhead).foregroundStyle(Palette.muted)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(exercises.enumerated()), id: \.offset) { index, ex in
                                    if index > 0 { Divider().overlay(Palette.secondary).padding(.leading, 82) }
                                    Button { Haptics.tap(); detail = ex } label: {
                                        HStack(spacing: 14) {
                                            ExerciseThumb(url: ex.image_url, size: 52, name: ex.name, muscleGroup: ex.muscle_group, video: ex.video_url)
                                                .clipShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(ex.name).font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(2)
                                                Text("\(DayPlan.countLabel(ex.series, "serie", "series")) · \(ex.reps) reps")
                                                    .font(.apFootnote).foregroundStyle(Palette.muted)
                                            }
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6))
                                        }
                                        .padding(.horizontal, 14).padding(.vertical, 10)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .surface(Radius.card)
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 120)
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            if plan.isGym, !exercises.isEmpty {
                if done {
                    Label("Entrenamiento completado", systemImage: "checkmark.circle.fill")
                        .font(.apHeadline).foregroundStyle(Palette.gold)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Palette.gold.opacity(0.14), in: Capsule())
                        .padding(.horizontal, 20).padding(.bottom, 12)
                } else {
                    BottomGoldAction(title: resumable ? "Continuar entreno" : "Empezar sesión", action: onStart)
                }
            }
        }
        .screenBackground()
        .navigationTitle("Sesión \(number) · \(plan.sessionName)")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        #endif
        .sheet(item: $detail) { ex in
            TechniqueSheet(exercise: ex).presentationBackground(Palette.card)
        }
    }
}


/// Nombre de la rutina del plan generado a partir de sus sesiones: «Full body A/B/C» → «Full body»;
/// si no comparten nombre (Empuje, Tirón, Pierna), «Mi plan». Igual que `planRoutineName` en la web.
enum RoutineGroupName {
    static func stem(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = t.range(of: #"\s+([A-Za-z]|\d+)$"#, options: .regularExpression) { t.removeSubrange(r) }
        return t
    }
    static func forPlan(_ names: [String]) -> String {
        let stems = Set(names.map { stem($0).lowercased() }.filter { !$0.isEmpty })
        if stems.count == 1, let first = names.first.map(stem), !first.isEmpty { return first }
        return "Mi plan"
    }
}


/// Portada según el tipo de rutina (Push, Pull, Legs, Full Body…), generada una vez en el servidor y
/// compartida por todos. Mientras llega (o sin red), la portada de marca de siempre.
struct RoutineTypeCoverImage: View {
    let name: String
    let fallbackKey: String?
    @State private var url: URL?

    var body: some View {
        ZStack {
            // Portada propia del tipo incluida en la app (Push, Pull, Legs, Upper, Full Body): al instante y sin red.
            Image(RoutineTypeCovers.bundled(for: name) ?? CoverPhoto.name(for: fallbackKey ?? name)).resizable().scaledToFill()
            if RoutineTypeCovers.bundled(for: name) == nil, let url {
                CachedAsyncImage(url: url, maxSide: 900) { $0.resizable().scaledToFill().transition(.opacity) } placeholder: { Color.clear }
            }
        }
        .task(id: name) { url = await RoutineTypeCovers.shared.url(for: name) }
    }
}

/// Una petición por nombre y caché en disco: la portada de cada tipo solo se pide una vez.
actor RoutineTypeCovers {
    static let shared = RoutineTypeCovers()

    /// Tipos con portada incluida y sus palabras (por inicio de palabra: «piernas» cuenta como «pierna»).
    private static let types: [(asset: String, words: [String])] = [
        ("type-push", ["push", "empuje", "empujes", "ppl", "arnold"]),
        ("type-pull", ["pull", "tiron", "tirones", "jalon", "dominad"]),
        ("type-legs", ["leg", "legs", "pierna", "cuadricep", "sentadilla", "squat", "lower", "inferior", "tren inferior"]),
        ("type-upper", ["upper", "torso", "superior", "tren superior"]),
        ("type-full-body", ["full", "fullbody", "cuerpo completo", "total", "fb"]),
    ]

    /// Nombre del asset de la portada del tipo de rutina, o nil si no es uno de los incluidos.
    nonisolated static func bundled(for name: String) -> String? {
        let n = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
        let tokens = n.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        for type in types where type.words.contains(where: { w in w.contains(" ") ? n.contains(w) : tokens.contains { $0.hasPrefix(w) } }) {
            return type.asset
        }
        return nil
    }
    private var inflight: [String: Task<URL?, Never>] = [:]
    private var failedAt: [String: Date] = [:]

    func url(for name: String) async -> URL? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 2 else { return nil }
        let key = "routine-type-cover.v1.\(clean.lowercased())"
        if let saved = UserDefaults.standard.string(forKey: key) { return URL(string: saved) }
        if let running = inflight[key] { return await running.value }
        if let at = failedAt[key], Date().timeIntervalSince(at) < 300 { return nil }
        let task = Task<URL?, Never>.detached(priority: .utility) {
            struct Resp: Decodable { let url: String? }
            let resp: Resp? = try? await Backend.client.functions.invoke("session-cover",
                options: FunctionInvokeOptions(body: ["routine": clean]))
            return resp?.url.flatMap(URL.init(string:))
        }
        inflight[key] = task
        let result = await task.value
        inflight[key] = nil
        if let result { UserDefaults.standard.set(result.absoluteString, forKey: key) } else { failedAt[key] = Date() }
        return result
    }
}
