import SwiftUI
import Supabase
import PhotosUI

/// Entrenar (`TrainingPlanView` + la sección «training» de la web): el modo del plan en una frase con
/// «Entrenar sin rutina» y «Ejercicios» en píldoras tranquilas, «Esta semana» (las sesiones en una sola lista,
/// con «Hoy» y «Hecha») y «Mis rutinas». No es una pestaña, como en la web: se llega desde el «+» de Hoy.
/// En iPad y Mac, la misma columna centrada de 680 que Hoy y Nutrición.
struct TrainView: View {
    /// «Empezar entreno de hoy» (menú del Mac) con Entrenar delante: lo abre aquí, sin cambiar de pantalla.
    static var pendingStart = false
    /// «Ver todas» en «Mis rutinas» de Hoy: Entrenar se abre con «Mis rutinas» arriba.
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
    @State private var templates: [RoutineTemplate] = []
    /// Tu nombre de autor y cuáles tienes publicadas; nil si aún no se puede publicar.
    @State private var community: CommunityStatus?
    @State private var communityFailure: String?
    @State private var communityDone: String?
    @State private var selectedTemplate: RoutineTemplate?
    var onNavigate: (AppSection) -> Void = { _ in }

    /// `key`: la rutina propia que se edita; nil, una nueva.
    struct RoutineEditorTarget: Identifiable {
        let key: String?
        /// Las sesiones de una copia, para cambiarlas antes de guardarla.
        var copy: [DayPlan] = []
        var id: String { key ?? copy.first?.routine_id ?? "nueva" }
    }
    /// Lo que te han pasado tus amigos; nil si aún no se puede compartir.
    @State private var shared: [SharedRoutine]?
    /// Con quién tienes cada rutina.
    @State private var routineFriends: [RoutineFriend] = []
    /// La que se está pasando a un amigo.
    @State private var sharing: RoutineListView.RoutineGroup?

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
        // Tus rutinas ya están en el iPhone: salen en el primer fotograma, sin esperar a la red.
        _routines = State(initialValue: userId.map { CustomRoutines.mine(userId: $0.uuidString.lowercased()) } ?? [])
        self.onNavigate = onNavigate
    }

    @State private var routines: [DayPlan]
    @State private var trainTab = 0

    private func roundIcon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.foreground)
            .frame(width: 44, height: 44).background(Palette.secondary, in: Circle()).contentShape(Circle())
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GreetingHeader(.training)
                HStack(spacing: 8) {
                    SegmentedPill(options: ["Mis rutinas", "Comunidad"], selection: $trainTab, gold: true)
                        .tourTarget("trainTab")
                        .onReceive(TourBus.taps) { if $0 == "train.community" { withAnimation { trainTab = 1 } } else if $0 == "train.routines" { trainTab = 0 } }
                    // Junto a las pestañas, como en la web: arriba solo van la racha, la pregunta y tu foto.
                    Button { Haptics.tap(); routineEditor = RoutineEditorTarget(key: nil) } label: { roundIcon("plus") }
                        .buttonStyle(.plain).accessibilityLabel("Crear rutina")
                    Menu {
                        Button("Entrenar sin rutina", systemImage: "play") { Haptics.tap(); openEmptyWorkout() }
                        Button("Biblioteca de ejercicios", systemImage: "book") { Haptics.tap(); library = true }
                        Button("Editar mi semana", systemImage: "slider.horizontal.3") { Haptics.tap(); editing = true }
                    } label: { roundIcon("ellipsis") }
                        .menuStyle(.button).buttonStyle(.plain).accessibilityLabel("Más opciones de Entreno")
                }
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
                } else if model.days.isEmpty, routines.isEmpty {
                    // Sin rutina: la misma invitación que Inicio y la web, con su botón, y la tuya desde cero.
                    VStack(spacing: 12) {
                        StarterRoutineCard { await load() }
                        Button { Haptics.tap(); routineEditor = RoutineEditorTarget(key: nil) } label: { Text("Nueva rutina") }
                            .buttonStyle(.pillSecondary)
                    }
                    .padding(16)
                    .surface(Radius.hero)
                } else {
                    ForEach(shared ?? []) { routine in
                        SharedRoutineCard(routine: routine) { keep in keepShared(routine, keep) }
                    }
                    RoutineListView(days: model.days,
                                    doneThisWeek: model.doneThisWeek,
                                    doneToday: model.doneTodayKeys,
                                    resumableDay: resumableDay,
                                    own: ownGroups, ownActions: ownActions,
                                    onEditPlan: { editing = true },
                                    onPersonalize: { day, name, icon, _ in await personalize(day: day, name: name, icon: icon) }) { day in
                        Task { await open(day) }
                    }
                }
                } // end trainTab == 0

                if trainTab == 1 {
                    VStack(alignment: .leading, spacing: 14) {
                        // El nombre de la sección ya lo dice la pestaña de arriba: no se repite.
                        VStack(alignment: .leading, spacing: 4) {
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
            .padding(.horizontal, pagePadding).padding(.top, wideLayout ? 24 : 8)
            .frame(maxWidth: .infinity)
            .padding(.bottom, wideLayout ? 40 : 24)
            .id("ap-top")
        }
        .screenBackground()
        .sheet(item: $selectedTemplate) { template in
            CommunityRoutineDetail(template: template, isAdmin: session.role == .admin,
                                   saved: CustomRoutines.twin(in: routines, of: template.days.map { $0.exercises ?? [] }) != nil,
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
        .alert("No se ha podido", isPresented: Binding(get: { communityFailure != nil }, set: { if !$0 { communityFailure = nil } })) {
            Button("Entendido", role: .cancel) {}
        } message: { Text(communityFailure ?? "") }
        .alert("Rutina enviada", isPresented: Binding(get: { communityDone != nil }, set: { if !$0 { communityDone = nil } })) {
            Button("Entendido", role: .cancel) {}
        } message: { Text(communityDone ?? "") }
        .task {
            if Self.pendingStart {
                Self.pendingStart = false
                await openToday()
            }
            await load()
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
            PlanEditorView(original: model.days) { saved in model.days = saved }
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
            RoutineEditorView(routines: target.key.map(sessions) ?? target.copy, problem: { days in
                CustomRoutines.twin(in: routines, of: days, except: target.key).map { CustomRoutines.twinMessage($0.name) + " Cambia algo para guardarla." }
            }) { name, routineDays, rid in
                guard let uid = session.userIdString else { return false }
                if let key = target.key {
                    CustomRoutines.updateRoutine(userId: uid, key: key, name: name, days: routineDays)
                    // La que está en tu semana cambia también en Hoy.
                    if model.days.contains(where: { $0.routine_id == key }) {
                        let updated = CustomRoutines.sessions(userId: uid, key: key)
                        _ = await commit("Rutina guardada") { CustomRoutines.replacing($0, key: key, with: updated) }
                    }
                } else {
                    CustomRoutines.addRoutine(userId: uid, name: name, days: routineDays, routine_id: rid)
                    // Sin nada en la semana, la rutina nueva ya es tu plan.
                    if model.sessions.isEmpty, let rid { await applyRoutine(rid) }
                }
                routines = CustomRoutines.mine(userId: uid)
                Haptics.success(); A11y.announce(target.key == nil ? "Rutina creada en Mis rutinas" : "Rutina guardada")
                return true
            }
            .presentationBackground(Palette.background)
        }
        .sheet(item: $sharing) { group in
            ShareRoutineSheet(name: group.name, days: group.days.filter { $0.isGym && !($0.exercises ?? []).isEmpty },
                              key: group.key, shared: routineFriends) { await loadShared() }
                .presentationDetents([.medium, .large]).presentationBackground(Palette.background)
        }
        .fullScreenCoverCompat(item: $active) { workout in
            NavigationStack {
                WorkoutView(workout: workout, userId: session.userId ?? UUID()) { finished in
                    active = nil
                    if finished { Task { await load() } }
                }
            }
            // Solo se minimiza con su botón.
            .interactiveDismissDisabled()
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

    /// «Push, Pull, Legs»: los nombres de sus sesiones, sin repetir.
    private func sessionNames(_ t: RoutineTemplate) -> String {
        t.days.compactMap { $0.day_title?.nilIfEmpty }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(4).joined(separator: ", ")
    }

    /// Tarjeta de plantilla de la comunidad (ref. 05): foto a la izquierda, nombre, descripción,
    /// días y sesiones, y el marcador para guardarla como propia.
    private func communityCard(_ t: RoutineTemplate) -> some View {
        // Un botón de verdad: se hunde al tocar y deja desplazar la lista empezando sobre la tarjeta.
        return Button { Haptics.selection(); selectedTemplate = t } label: {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if t.cover_url?.nilIfEmpty != nil { TemplateCover(url: t.cover_url, exercises: t.exerciseNames) }
                else { RoutineCover(days: t.days) }
            }
            .frame(maxWidth: .infinity).frame(height: 128).clipped()
            VStack(alignment: .leading, spacing: 2) {
                Text(t.name).font(.apTitle2).foregroundStyle(Palette.foreground).lineLimit(2)
                Text(([DayPlan.countLabel(t.days.count, "sesión", "sesiones")] + [sessionNames(t)].filter { !$0.isEmpty }).joined(separator: " · "))
                    .font(.apSubhead).foregroundStyle(Palette.muted).lineLimit(2)
                Text(t.authorLine).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1).padding(.top, 2)
            }
            .multilineTextAlignment(.leading)
            .padding(.leading, 16).padding(.trailing, 56).padding(.top, 10).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.pressableCard(scale: 0.985))
        .overlay(alignment: .bottomTrailing) {
            Menu {
                Button { Haptics.selection(); Task { await addToOwnRoutines(t) } } label: { Label("Guardar en Mis rutinas", systemImage: "bookmark") }
                Button { Haptics.selection(); Task { await applyTemplate(t) } } label: { Label("Poner en mi semana", systemImage: "checkmark.circle") }
                Button {
                    Haptics.selection()
                    var hidden = UserDefaults.standard.stringArray(forKey: "hidden_templates") ?? []
                    hidden.append(t.id.uuidString)
                    UserDefaults.standard.set(hidden, forKey: "hidden_templates")
                    templates.removeAll { $0.id == t.id }
                } label: { Label("Ocultar", systemImage: "eye.slash") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.muted)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Opciones de la plantilla")
            #if os(macOS)
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            #endif
            .padding(.trailing, 6)
        }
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

    /// Las sesiones de una rutina propia: como están en tu semana si es la aplicada (lleva tus últimos cambios) o, si no, las guardadas.
    private func sessions(_ key: String) -> [DayPlan] {
        let applied = model.days.filter { $0.routine_id == key && $0.isGym }
        if !applied.isEmpty { return applied }
        return session.userIdString.map { CustomRoutines.sessions(userId: $0, key: key) } ?? []
    }

    /// Tus rutinas que no están en la semana: se enseñan igual que la del plan.
    private var ownGroups: [RoutineListView.RoutineGroup] {
        let inPlan = Set(model.days.compactMap(\.routine_id))
        var order: [String] = [], grouped: [String: [DayPlan]] = [:]
        for plan in routines {
            let key = CustomRoutines.routineKey(plan)
            guard !inPlan.contains(key) else { continue }
            if grouped[key] == nil { order.append(key) }
            grouped[key, default: []].append(plan)
        }
        return order.compactMap { key in
            guard let days = grouped[key], let first = days.first else { return nil }
            return .init(id: "own:\(key)", name: CustomRoutines.name(first), days: CustomRoutines.ownSessions(days), ownKey: key, inPlan: false)
        }
    }

    private var ownActions: RoutineListView.OwnActions {
        .init(keys: Set(routines.map(CustomRoutines.routineKey)),
              edit: { routineEditor = RoutineEditorTarget(key: $0) },
              apply: { key in Task { await applyRoutine(key) } },
              duplicate: { key in
                  // Una copia es para cambiarla: se abre en el editor y se guarda cuando ya es distinta.
                  routineEditor = RoutineEditorTarget(key: nil, copy: CustomRoutines.copy(of: sessions(key)))
              },
              delete: { key in
                  guard let uid = session.userIdString, CustomRoutines.delete(userId: uid, key: key) else { return }
                  routines = CustomRoutines.mine(userId: uid); Haptics.success(); A11y.announce("Rutina borrada")
                  if routineFriends.contains(where: { $0.routine_key == key }) { Task { await SharedRoutine.leave(key); routineFriends = await RoutineFriend.load() } }
              },
              community: community,
              friends: routineFriends,
              share: shared == nil ? nil : { sharing = $0 },
              publish: { key in Task { await publishRoutine(key) } },
              unpublish: { key in
                  Task {
                      if await CommunityStatus.unpublish(key: key) { Haptics.success() } else {
                          Haptics.error(); communityFailure = "No se pudo quitar. Inténtalo de nuevo."
                      }
                      await loadCommunity()
                  }
              },
              save: { group in
                  guard let uid = session.userIdString else { return }
                  let days = group.days.filter(\.isGym).map { RoutineDay(day: $0.day, title: $0.day_title?.nilIfEmpty ?? $0.sessionName, exercises: $0.exercises ?? [], cover: $0.cover_url) }
                  guard !days.isEmpty, CustomRoutines.twin(in: routines, of: days.map(\.exercises)) == nil else { return }
                  // Con su misma clave si la tiene: pasa a ser tuya sin salir repetida.
                  _ = CustomRoutines.addRoutine(userId: uid, name: group.name, days: days, routine_id: group.days.compactMap(\.routine_id).first ?? UUID().uuidString)
                  routines = CustomRoutines.mine(userId: uid); Haptics.success(); A11y.announce("\(group.name) está en Mis rutinas")
              })
    }

    /// «Publicar en la comunidad»: con todos sus ejercicios animados y tu nombre de autor.
    private func publishRoutine(_ key: String) async {
        let days = sessions(key)
        guard let first = days.first else { return }
        let problems = PublishRules.problems(name: CustomRoutines.name(first), days: days, limits: await RoutineLimits.load())
        if !problems.isEmpty { Haptics.warning(); communityFailure = "Antes de publicarla: " + problems.joined(separator: " "); return }
        let missing = RoutineTemplate(id: UUID(), name: "", description: nil, days: days).withoutAnimation
        if !missing.isEmpty {
            communityFailure = "Para publicarla, todos sus ejercicios necesitan animación. Falta la de \(missing.joined(separator: ", "))."
            return
        }
        if let twin = templates.first(where: { t in community?.routines[key] == nil && CustomRoutines.print(t.days.map { $0.exercises ?? [] }) == CustomRoutines.print(days.map { $0.exercises ?? [] }) }) {
            Haptics.warning(); communityFailure = "Ya hay una igual en la comunidad: «\(twin.name)»."
            return
        }
        let result = await CommunityStatus.publish(key: key, name: CustomRoutines.name(first), days: days)
        if let failure = result.failure { Haptics.error(); communityFailure = failure; return }
        Haptics.success()
        communityDone = result.state == "public" ? "Ya está en la pestaña Comunidad, con tu nombre." : "La revisamos y saldrá en la pestaña Comunidad. Mientras tanto verás «En revisión» junto a su nombre."
        await loadCommunity()
    }

    private func loadCommunity() async {
        community = await CommunityStatus.load()
        let hidden = UserDefaults.standard.stringArray(forKey: "hidden_templates") ?? []
        templates = await TrainingRepo.routineTemplates().filter { !hidden.contains($0.id.uuidString) }
    }

    // MARK: Cargar, guardar y abrir

    private func load() async {
        await model.load(userId: session.userId)
        // Entreno a medias guardado: la rutina lo ofrece como «Continuar entreno».
        resumableDay = session.userIdString.flatMap { ActiveWorkout.restore(userId: $0)?.day.day }
        // A la vez: cada cosa se pinta en cuanto llega.
        async let library: Void = loadLibrary()
        async let templates: Void = loadCommunity()
        async let friends: Void = loadShared()
        _ = await (library, templates, friends)
        // Entrenar y Mis rutinas: las miniaturas de todas las sesiones, por detrás (al abrir una ya están).
        let urls = model.days.flatMap { ($0.exercises ?? []).compactMap(\.image_url) }.compactMap(URL.init(string:))
        MediaPrefetch.thumbnails(urls)
    }

    private func loadLibrary() async {
        if let userId = session.userId { await CustomRoutines.pullLibrary(userId: userId) }
        if let uid = session.userIdString { routines = CustomRoutines.mine(userId: uid) }
    }

    /// Ya contestadas: una lectura en marcha no las vuelve a enseñar.
    @State private var answered: Set<UUID> = []
    private func loadShared() async { shared = await SharedRoutine.load()?.filter { !answered.contains($0.id) }
        routineFriends = await RoutineFriend.load()
    }

    /// Lo que te pasa un amigo: desaparece al tocar y, si la guardas, ya está en tu lista.
    private func keepShared(_ routine: SharedRoutine, _ keep: Bool) {
        guard let uid = session.userIdString else { return }
        answered.insert(routine.id)
        withAnimation(reduceMotion ? nil : .snappy) { shared?.removeAll { $0.id == routine.id } }
        var key = routine.id.uuidString
        if keep {
            if let twin = CustomRoutines.twin(in: routines, of: routine.days.map { $0.exercises ?? [] }) {
                key = twin.key
                communityFailure = CustomRoutines.twinMessage(twin.name)
            } else {
                let days = routine.days.map { RoutineDay(day: $0.day, title: $0.day_title ?? "", exercises: $0.exercises ?? [], cover: routine.cover_url) }
                CustomRoutines.addRoutine(userId: uid, name: routine.name, days: days, routine_id: routine.id.uuidString)
                withAnimation(reduceMotion ? nil : .snappy) { routines = CustomRoutines.mine(userId: uid) }
                Haptics.success(); A11y.announce("\(routine.name) está en Mis rutinas")
            }
        } else { Haptics.selection() }
        Task { [key] in
            if keep { await SharedRoutine.accept(routine.id, key: key); routineFriends = await RoutineFriend.load() } else { await SharedRoutine.dismiss(routine.id) }
        }
    }

    /// Copia una plantilla a las rutinas propias (añade sus días a los días libres, sin reemplazar el plan).
    private func addToOwnRoutines(_ t: RoutineTemplate) async {
        guard let uid = session.userIdString else { return }
        guard CustomRoutines.twin(in: routines, of: t.days.map { $0.exercises ?? [] }) == nil else { return }
        Haptics.tap()
        // La misma clave que al ponerla en tu semana: sigue siendo una sola tarjeta.
        let rid = routines.contains { $0.routine_id == t.id.uuidString } ? UUID().uuidString : t.id.uuidString
        let days = t.days.map { RoutineDay(day: $0.day, title: $0.day_title ?? "", exercises: $0.exercises ?? [], cover: t.cover_url) }
        _ = CustomRoutines.addRoutine(userId: uid, name: t.name, days: days, routine_id: rid)
        routines = CustomRoutines.mine(userId: uid)
        A11y.announce("Rutina \(t.name) añadida a tus rutinas")
        Haptics.success()
    }

    private func applyTemplate(_ t: RoutineTemplate) async {
        // Si ya la tienes, es esa la que pasa a tu semana: nunca dos iguales.
        if let twin = CustomRoutines.twin(in: routines, of: t.days.map { $0.exercises ?? [] }) { await applyRoutine(twin.key); return }
        await putInWeek(days: t.days, routineId: t.id.uuidString, name: t.name)
    }

    /// «Poner en mi semana»: tu semana pasa a ser esta rutina (antes solo la marcaba, sin tocar el plan).
    private func applyRoutine(_ rid: String) async {
        guard let uid = session.userIdString else { return }
        let days = CustomRoutines.mine(userId: uid).filter { ($0.routine_id ?? CustomRoutines.routineKey($0)) == rid }
        guard let first = days.first else { A11y.announce("Rutina no encontrada"); return }
        await putInWeek(days: days, routineId: rid, name: CustomRoutines.name(first))
    }

    /// Tu semana cambia al tocar; se guarda por detrás y, si falla, vuelve a estar como antes.
    private func putInWeek(days: [DayPlan], routineId: String, name: String) async {
        guard let userId = session.userId else { return }
        let before = model.days, next = TrainingRepo.routinePlans(days: days, routineId: routineId, name: name)
        guard !next.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .snappy) { model.days = next }
        Haptics.success()
        do {
            model.days = try await TrainingRepo.applyRoutine(userId: userId, days: days, routineId: routineId, name: name)
            A11y.announce("Rutina \(name) en tu semana: \(model.days.count) sesiones")
            await load()
        } catch {
            withAnimation(reduceMotion ? nil : .snappy) { model.days = before }
            communityFailure = "Comprueba la conexión e inténtalo de nuevo. Tu semana sigue como estaba."
            Haptics.error()
        }
    }

    /// Tus rutinas: el cambio se guarda sobre el plan guardado y la pantalla se pone al día.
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
        guard let plan = model.days.first(where: { $0.day == day }) ?? ownGroups.flatMap(\.days).first(where: { $0.day == day }) else { return }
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
        guard let id = session.userId else { return }
        Haptics.tap()
        starting = true
        defer { starting = false }
        active = await ActiveWorkout.prepared(userId: id, day: day)
    }

    /// Entrenar sin rutina desde la cabecera: el mismo que en Hoy (`routine_name` «Entrenamiento libre»).
    private func startEmpty(_ exercises: [GymExercise]) async {
        guard !exercises.isEmpty, let id = session.userId else { return }
        let day = DayPlan(day: DayNames.today, type: "gimnasio", routine_name: CustomRoutines.freeWorkoutName, muscle_focus: "", exercises: exercises)
        active = await ActiveWorkout.prepared(userId: id, day: day, withSwaps: false, afterSheet: true)
    }
}

/// Detalle de una rutina de la comunidad (ref. 05): portada, nombre con «Importar», tres datos,
/// descripción y el plan semanal con la letra de cada día.
/// La primera rutina de la comunidad, abierta: la enseña el recorrido.
struct TourTemplate: View {
    @State private var template: RoutineTemplate?

    var body: some View {
        Group {
            if let template { CommunityRoutineDetail(template: template, onApply: {}, onSave: {}) } else { BrandLoader().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .task { template = await TrainingRepo.routineTemplates().first }
    }
}

private struct CommunityRoutineDetail: View {
    @Environment(\.dismiss) private var dismiss
    let template: RoutineTemplate
    var isAdmin = false
    /// Ya tienes una igual en Mis rutinas.
    var saved = false
    let onApply: () -> Void
    let onSave: () -> Void
    var onEdited: (RoutineTemplate) -> Void = { _ in }
    @State private var editing = false
    @State private var detail: GymExercise?

    private var exerciseCount: Int { template.days.reduce(0) { $0 + ($1.exercises?.count ?? 0) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Group {
                        if template.cover_url?.nilIfEmpty != nil { TemplateCover(url: template.cover_url, exercises: template.exerciseNames) }
                        else { RoutineCover(days: template.days) }
                    }
                        .frame(maxWidth: .infinity).frame(height: 190).clipped()
                        .surface(Radius.hero)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(template.name).font(.apLargeTitle).accessibilityAddTraits(.isHeader)
                        Text(template.authorLine).font(.apBody).foregroundStyle(Palette.muted)
                        Text([DayPlan.countLabel(template.days.count, "sesión", "sesiones"), DayPlan.countLabel(exerciseCount, "ejercicio", "ejercicios"),
                              template.days.compactMap(\.estimatedMinutes).max().map { "\($0) min" }].compactMap { $0 }.joined(separator: " · "))
                            .font(.apBody.monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if let description = template.description, !description.isEmpty {
                        Text(description).font(.apBody).fixedSize(horizontal: false, vertical: true)
                    }
                    // Cada sesión con todos sus ejercicios: al tocar uno, su animación y cómo se hace.
                    ForEach(Array(template.days.enumerated()), id: \.offset) { _, day in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(day.day_title ?? day.routine_name ?? day.day).font(.apTitle3).accessibilityAddTraits(.isHeader)
                                Spacer(minLength: 8)
                                Text(day.day).font(.apFootnote).foregroundStyle(Palette.muted)
                            }
                            SessionExerciseRows(exercises: day.exercises ?? []) { detail = $0 }
                        }
                    }
                    Button(saved ? "Ya está en Mis rutinas" : "Guardar en Mis rutinas") { Haptics.tap(); onSave(); dismiss() }.buttonStyle(.pillSecondary).disabled(saved)
                }
                .padding(16).padding(.bottom, 24).frame(maxWidth: 680).frame(maxWidth: .infinity).tourScroll()
            }
            // Siempre a mano, por larga que sea la rutina.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                BottomGoldAction(title: "Poner en mi semana", symbol: nil) { onApply(); dismiss() }.tourTarget("apply")
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } }
                if isAdmin {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Editar") { Haptics.tap(); editing = true }.tint(Palette.foreground)
                    }
                }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .sheet(item: $detail) { ex in TechniqueSheet(exercise: ex).presentationBackground(Palette.card) }
            .sheet(isPresented: $editing) {
                TemplateEditSheet(template: template) { onEdited($0) }
                    .presentationBackground(Palette.background)
            }
        }
    }
}

extension RoutineTemplate {
    var exerciseNames: [String] { days.flatMap { ($0.exercises ?? []).map(\.name) } }
}

/// Portada de una rutina de la comunidad: la suya si la tiene; si no, la figura de su primer ejercicio, como las sesiones.
struct TemplateCover: View {
    let url: String?
    var exercises: [String] = []

    var body: some View {
        Color.clear.overlay {
            if let url, let u = URL(string: url), u.scheme == "https" {
                CachedAsyncImage(url: u, maxSide: 900) { $0.resizable().scaledToFill() } placeholder: { SessionFigure(exercises: exercises) }
                .id(u)
            } else {
                SessionFigure(exercises: exercises).padding(4)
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
                        TemplateCover(url: template.cover_url, exercises: template.exerciseNames)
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
                .padding(16).frame(maxWidth: 680).frame(maxWidth: .infinity)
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
            content().font(.apBody).padding(.horizontal, 16).padding(.vertical, 12).surface(Radius.chip)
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
                    KeyedArtwork(url: u, maxSide: MediaSizing.thumbSide(size), tile: true) { Color.clear }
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


/// Cada rutina es una portada, como en Comunidad; al tocarla se abre su página con sus sesiones y
/// cada sesión enseña ejercicios, técnica y acciones. En web, `TrainingPlanView` conserva la misma jerarquía.
struct RoutineListView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let days: [DayPlan]
    /// Sesiones hechas esta semana (su clave `day`).
    var doneThisWeek: Set<String> = []
    /// Sesiones hechas hoy: su acción pasa a ser «completado».
    var doneToday: Set<String> = []
    /// Sesión con un entreno a medias: su acción pasa a ser «Continuar entreno».
    var resumableDay: String? = nil
    /// Tus rutinas que no están en la semana: mismas filas y misma pantalla que la del plan.
    var own: [RoutineGroup] = []
    var ownActions = OwnActions()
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
    struct RoutineGroup: Identifiable {
        let id: String
        let name: String
        let days: [DayPlan]
        /// Clave de la rutina propia; nil en las del piloto automático y la comunidad.
        var ownKey: String? = nil
        var inPlan = true
        /// La clave con la que se comparte; nil en la del piloto automático.
        var key: String? { ownKey ?? days.first?.routine_id }
    }
    /// Lo que se puede hacer con una rutina tuya, en su pantalla.
    struct OwnActions {
        /// Las que tienes guardadas.
        var keys: Set<String> = []
        var edit: (String) -> Void = { _ in }
        var apply: (String) -> Void = { _ in }
        var duplicate: (String) -> Void = { _ in }
        var delete: (String) -> Void = { _ in }
        /// nil: aún no se puede publicar.
        var community: CommunityStatus?
        /// Con quién tienes cada rutina: «Con Diego».
        var friends: [RoutineFriend] = []
        /// Pasarla a un amigo; nil: aún no se puede.
        var share: ((RoutineGroup) -> Void)?
        var publish: (String) -> Void = { _ in }
        var unpublish: (String) -> Void = { _ in }
        /// Guarda la rutina del plan con las tuyas.
        var save: (RoutineGroup) -> Void = { _ in }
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
            let ownKey = first.routine_id.flatMap { ownActions.keys.contains($0) ? $0 : nil }
            return RoutineGroup(id: key, name: (name?.isEmpty == false ? name! : first.sessionName), days: group, ownKey: ownKey)
        }
    }
    @State private var selectedRoutineID: String?
    /// Rutina abierta en su pantalla de detalle (ref. 02).
    @State private var pushedRoutine: String?
    /// Transición de zoom (iOS 18+): la tarjeta se abre hacia su pantalla, como en Fotos o Fitness.
    @Namespace private var cardZoom

    /// La que es igual a la de tu semana no sale dos veces.
    private var distinctOwn: [RoutineGroup] {
        let week = Set(routineGroups.map { CustomRoutines.print($0.days.map { $0.exercises ?? [] }) })
        return own.filter { !week.contains(CustomRoutines.print($0.days.map { $0.exercises ?? [] })) }
    }
    /// La sesión abierta pertenece a la tarjeta elegida y empieza por la siguiente pendiente.
    private var openKey: String? {
        if collapsedAll { return nil }
        guard let selectedRoutineID,
              let group = routineGroups.first(where: { $0.id == selectedRoutineID }) else { return nil }
        if let expanded, group.days.contains(where: { $0.day == expanded }) { return expanded }
        return (group.days.first(where: { !doneThisWeek.contains($0.day) }) ?? group.days.first)?.day
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Una sola lista: primero lo que está en tu semana; luego las demás, sean guardadas de Comunidad o hechas por ti.
            ForEach(routineGroups + distinctOwn) { routineCard($0) }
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
            if let group = (routineGroups + own).first(where: { $0.id == id }) {
                RoutineDetailScreen(name: group.name, days: group.days, doneThisWeek: doneThisWeek, doneToday: doneToday,
                                    resumableDay: resumableDay,
                                    onEdit: group.ownKey.map { key in { ownActions.edit(key) } } ?? onEditPlan,
                                    menu: group.ownKey == nil ? nil : AnyView(OwnRoutineMenu(group: group, actions: ownActions) { pushedRoutine = nil })) { day in onOpen(day) }
                    .modifier(ZoomDestination(id: id, ns: cardZoom))
            }
        }
    }

    /// Una rutina: su portada, como en Comunidad (`renderCard` en la web). Al tocarla se abre su página con las sesiones.
    private func routineCard(_ group: RoutineGroup) -> some View {
        let done = doneCount(group), status = status(group), cover = group.days.first?.cover_url
        let names = group.days.map(\.sessionName).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(4).joined(separator: ", ")
        return Button { Haptics.selection(); pushedRoutine = group.id } label: {
            VStack(alignment: .leading, spacing: 0) {
                Group {
                    if cover?.nilIfEmpty != nil { RoutineCardCover(url: cover, key: group.name) } else { RoutineCover(days: group.days) }
                }
                .frame(maxWidth: .infinity).frame(height: 128).clipped()
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name).font(.apTitle2).foregroundStyle(Palette.foreground).lineLimit(2)
                    Text([DayPlan.countLabel(group.days.count, "sesión", "sesiones"), names].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.apSubhead).foregroundStyle(Palette.muted).lineLimit(2)
                    if !status.isEmpty { Text(status).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted).lineLimit(1).padding(.top, 2) }
                }
                .multilineTextAlignment(.leading)
                .padding(.leading, 16).padding(.trailing, 56).padding(.top, 10).padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(Radius.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.pressableCard(scale: 0.985))
        .modifier(ZoomSource(id: group.id, ns: cardZoom))
        .accessibilityLabel("\(group.name), \(DayPlan.countLabel(group.days.count, "sesión", "sesiones")), \(done) de \(doable(group).count) esta semana")
        .accessibilityHint("Abre la rutina y sus sesiones")
        .overlay(alignment: .bottomTrailing) {
            Group { if group.ownKey != nil { OwnRoutineMenu(group: group, actions: ownActions) } else { planMenu(group) } }
                .padding(.trailing, 6).padding(.bottom, 6)
        }
    }

    /// Las que se pueden hacer: una sesión aún sin ejercicios no cuenta en la semana.
    private func doable(_ group: RoutineGroup) -> [DayPlan] { group.days.filter { !$0.isGym || !($0.exercises ?? []).isEmpty } }
    private func doneCount(_ group: RoutineGroup) -> Int { doable(group).filter { doneThisWeek.contains($0.day) }.count }

    /// «En tu semana · 1 de 3», «En revisión» o nada.
    private func status(_ group: RoutineGroup) -> String {
        let done = doneCount(group), total = doable(group).count
        let review = group.ownKey.map { ownActions.community?.routines[$0] == "review" } ?? false
        return [RoutineFriend.line(ownActions.friends, key: group.key), review ? "En revisión" : "", group.inPlan ? "En tu semana · \(done) de \(total)" : done > 0 ? "\(done) de \(total) esta semana" : ""]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// «···» de la rutina del plan: cambiarla o guardarla con las tuyas.
    private func planMenu(_ group: RoutineGroup) -> some View {
        Menu {
            if let onEditPlan { Button("Editar", systemImage: "pencil") { onEditPlan() } }
            if let share = ownActions.share { Button("Compartir con un amigo", systemImage: "paperplane") { share(group) } }
            if distinctOwn.count == own.count { Button("Guardar en mis rutinas", systemImage: "bookmark") { ownActions.save(group) } }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.foreground)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Más acciones de \(group.name)")
        #if os(macOS)
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        #endif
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
            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.onGold)
                .frame(width: 24, height: 24).background(Palette.brandGold, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
        case .today:
            Text("Hoy").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.gold)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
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
                .frame(width: 48, height: 48)
                .background(Palette.secondary, in: shape)
                .accessibilityHidden(true)
        } else if plan.isGym {
            // El ejercicio con figura, como la portada; si no hay, el primero.
            let exercise = plan.exercises?.first { BundledFigure.slug($0.name) != nil } ?? plan.exercises?.first
            ExerciseThumb(url: exercise?.image_url, size: 48,
                          name: exercise?.name ?? plan.sessionName,
                          muscleGroup: exercise?.muscle_group ?? plan.sessionMuscles,
                          video: exercise?.video_url)
                .clipShape(shape)
        } else {
            Image(systemName: "flame").font(.system(size: 22, weight: .medium))
                .foregroundStyle(Palette.gold)
                .frame(width: 48, height: 48)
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
            .frame(minHeight: 50)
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
            .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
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

    /// Plan sin sesiones: tarjeta vacía con su icono, el siguiente paso y «Editar mi semana».
    private func emptyCard(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(Palette.secondary).frame(width: 64, height: 64)
                Image(icon).renderingMode(.template).resizable().frame(width: 26, height: 26).foregroundStyle(Palette.foreground)
            }
            .accessibilityHidden(true)
            Text(title).font(.apHeadline).padding(.top, 16)
            Text(message).font(.apSubhead).foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if let onEditPlan {
                Button("Editar mi semana") { Haptics.tap(); onEditPlan() }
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
struct ZoomSource: ViewModifier {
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

struct ZoomDestination: ViewModifier {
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
/// Portada de una rutina (en Entreno y al abrirla): foto a sangre, nombre grande, una línea y un tramo por
/// sesión, dorado al hacerla. El mismo dibujo que la sesión de Hoy.
struct RoutineHero: View {
    let name: String
    let days: [DayPlan]
    let doneThisWeek: Set<String>

    var body: some View {
        // Las que se pueden hacer, como en Hoy: una sesión aún sin ejercicios no cuenta en la semana.
        let days = self.days.filter { !$0.isGym || !($0.exercises ?? []).isEmpty }
        let exercises = days.reduce(0) { $0 + ($1.exercises?.count ?? 0) }
        let done = days.filter { doneThisWeek.contains($0.day) }.count
        // La misma portada que en Comunidad: sus figuras y, debajo, el nombre y la semana. Con portada propia, la suya.
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if self.days.first?.cover_url?.nilIfEmpty != nil { RoutineCardCover(url: self.days.first?.cover_url, key: name) }
                else { RoutineCover(days: days) }
            }
            .frame(maxWidth: .infinity).frame(height: 150).clipped()
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.apLargeTitle).foregroundStyle(Palette.foreground)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text("\(DayPlan.countLabel(days.count, "sesión", "sesiones")) · \(DayPlan.countLabel(exercises, "ejercicio", "ejercicios"))")
                    .font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                HStack(spacing: 6) {
                    ForEach(days, id: \.day) { plan in
                        Capsule().fill(doneThisWeek.contains(plan.day) ? Palette.brandGold : Palette.secondary).frame(height: 4)
                    }
                }
                .padding(.top, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Esta semana: \(done) de \(days.count) sesiones")
            }
            .padding(16)
        }
        .surface(Radius.card)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

struct RoutineCardCover: View {
    let url: String?
    let key: String
    var body: some View {
        Color.clear.overlay {
            ZStack {
                Palette.secondary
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
            .overlay(shape.strokeBorder(selected ? Palette.foreground : .clear, lineWidth: 2.5))
            .overlay(alignment: .topTrailing) {
                if value == suggestedIcon {
                    Circle().fill(Palette.brandGold).frame(width: 10, height: 10)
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
    /// Figuras grises retiradas (28-12-2026): convivían con las nuevas de `BundledFigure` y parecían de otra app.
    /// Sin imagen ni figura nueva se ve el mapa muscular. `key` sigue eligiendo la guía de técnica.
    static func image(name: String?, pattern: String? = nil, muscleGroup: String? = nil) -> String? { nil }
    static func video(name: String?, pattern: String? = nil, muscleGroup: String? = nil) -> URL? { nil }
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

/// «···» de una rutina tuya, en la lista y en su pantalla: ponerla en tu semana, publicarla, editarla, copiarla o borrarla.
struct OwnRoutineMenu: View {
    let group: RoutineListView.RoutineGroup
    let actions: RoutineListView.OwnActions
    /// Al hacer algo que la cambia de sitio, su pantalla se cierra.
    var close: () -> Void = {}
    private enum Ask { case apply, publish, unpublish, delete }
    @State private var asking: Ask?

    private var key: String { group.ownKey ?? "" }
    private func showing(_ ask: Ask) -> Binding<Bool> { Binding(get: { asking == ask }, set: { if !$0 { asking = nil } }) }

    var body: some View {
        Menu {
            if !group.inPlan { Button("Poner en mi semana", systemImage: "calendar") { asking = .apply } }
            if let share = actions.share { Button("Compartir con un amigo", systemImage: "paperplane") { share(group) } }
            if let community = actions.community {
                switch community.routines[key] {
                case "review": Button("En revisión: retirar", systemImage: "person.2.slash") { asking = .unpublish }
                case "public":
                    Button("Actualizar en la comunidad", systemImage: "person.2") { asking = .publish }
                    Button("Quitar de la comunidad", systemImage: "eye.slash") { asking = .unpublish }
                default: Button("Publicar en la comunidad", systemImage: "person.2") { asking = .publish }
                }
            }
            Divider()
            Button("Editar", systemImage: "pencil") { actions.edit(key) }
            Button("Hacer una copia", systemImage: "plus.square.on.square") { close(); actions.duplicate(key) }
            Button("Borrar", systemImage: "trash", role: .destructive) { asking = .delete }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.foreground)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Más acciones de \(group.name)")
        #if os(macOS)
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        #endif
        .confirmationDialog("¿Poner «\(group.name)» en tu semana?", isPresented: showing(.apply), titleVisibility: .visible) {
            Button("Poner en mi semana") { Haptics.success(); close(); actions.apply(key) }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Tu semana pasa a ser esta rutina: sus sesiones aparecen en Hoy desde ahora. Tu historial y tus récords no cambian.")
        }
        .confirmationDialog("¿Publicar «\(group.name)»?", isPresented: showing(.publish), titleVisibility: .visible) {
            if actions.community?.author != nil { Button("Publicar") { actions.publish(key) } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            if let author = actions.community?.author {
                Text("Cualquiera en Autopilot podrá verla y guardarla, con tu nombre: \(author). Tus kilos no se publican.\(actions.community?.direct == true ? "" : " La revisamos antes de que aparezca.")")
            } else {
                Text(CommunityStatus.nameNeeded)
            }
        }
        .confirmationDialog("¿Quitar «\(group.name)» de la comunidad?", isPresented: showing(.unpublish), titleVisibility: .visible) {
            Button("Quitar", role: .destructive) { actions.unpublish(key) }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Deja de verse. Sigue en tus rutinas, y quien ya la guardó la conserva.")
        }
        .confirmationDialog("¿Borrar «\(group.name)»?", isPresented: showing(.delete), titleVisibility: .visible) {
            Button("Borrar rutina", role: .destructive) { Haptics.warning(); close(); actions.delete(key) }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Se quita de tus rutinas. Tu semana, tu historial y tus récords se quedan como están.")
        }
    }
}

struct RoutineDetailScreen: View {
    let name: String
    let days: [DayPlan]
    var doneThisWeek: Set<String> = []
    var doneToday: Set<String> = []
    var resumableDay: String?
    var onEdit: (() -> Void)?
    /// «···» de una rutina tuya (`OwnRoutineMenu`).
    var menu: AnyView?
    let onOpen: (String) -> Void
    @State private var pushed: DayPlan?

    /// La misma que propone Hoy: la primera pendiente que ya tiene ejercicios.
    private var next: DayPlan? { days.first { !doneThisWeek.contains($0.day) && (!$0.isGym || !($0.exercises ?? []).isEmpty) } }
    private var doneCount: Int { days.filter { doneThisWeek.contains($0.day) }.count }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    RoutineHero(name: name, days: days, doneThisWeek: doneThisWeek)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Sesiones").font(.apTitle3).accessibilityAddTraits(.isHeader)
                        VStack(spacing: 0) {
                            ForEach(Array(days.enumerated()), id: \.element.day) { index, plan in
                                if index > 0 { Divider().overlay(Palette.secondary).padding(.leading, 84) }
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
        #endif
        .toolbar {
            if let onEdit {
                ToolbarItem(placement: .primaryAction) {
                    // Una sola acción no necesita un menú.
                    Button("Editar") { onEdit() }.tint(Palette.foreground).accessibilityLabel("Editar rutina")
                }
            }
            if let menu { ToolbarItem(placement: .primaryAction) { menu } }
        }
        // Re-tocar Entreno en la barra cierra la sesión abierta (como iOS vuelve a su raíz).
        .onReceive(NotificationCenter.default.publisher(for: .tabReselected)) { note in
            guard note.object as? AppSection == .train else { return }
            pushed = nil
        }
        .navigationDestination(item: $pushed) { plan in
            SessionDetailScreen(plan: plan, number: (days.firstIndex { $0.day == plan.day } ?? 0) + 1,
                                done: doneToday.contains(plan.day), resumable: resumableDay == plan.day, onEdit: onEdit) { onOpen(plan.day) }
        }
    }

    private func sessionRow(_ number: Int, _ plan: DayPlan) -> some View {
        let done = doneThisWeek.contains(plan.day)
        let isNext = next?.day == plan.day
        return Button { Haptics.selection(); pushed = plan } label: {
            HStack(spacing: 14) {
                HueTile(exercises: plan.coverFigure(in: days))
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.sessionName).font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(2)
                    // La misma línea que su portada: qué trabajas y cuánto dura.
                    Text(plan.coverLine).font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if done {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.onGold)
                        .frame(width: 24, height: 24).background(Palette.brandGold, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .accessibilityHidden(true)
                }
                if isNext { Text("Siguiente").font(.apSubhead).foregroundStyle(Palette.muted).fixedSize() }
                DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6))
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(done ? "Hecha" : isNext ? "Siguiente" : "")
    }
}

/// Los ejercicios de una sesión, cada uno con su figura; al tocarlo, su ficha con la animación.
struct SessionExerciseRows: View {
    let exercises: [GymExercise]
    let onOpen: (GymExercise) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(exercises.enumerated()), id: \.offset) { index, ex in
                if index > 0 { Divider().overlay(Palette.secondary).padding(.leading, 82) }
                Button { Haptics.tap(); onOpen(ex) } label: {
                    HStack(spacing: 14) {
                        ExerciseThumb(url: ex.image_url, size: 46, name: ex.name, muscleGroup: ex.muscle_group, video: ex.video_url)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ex.name).font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(2)
                            Text("\(DayPlan.countLabel(ex.series, "serie", "series")) · \(ex.reps) reps")
                                .font(.apFootnote).foregroundStyle(Palette.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .surface(Radius.card)
    }
}

struct SessionDetailScreen: View {
    let plan: DayPlan
    let number: Int
    var done = false
    var resumable = false
    var onEdit: (() -> Void)?
    let onStart: () -> Void
    @State private var detail: GymExercise?

    private var exercises: [GymExercise] { plan.exercises ?? [] }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Título grande y una línea, sin fichas de cifras.
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.sessionName).font(.apLargeTitle).accessibilityAddTraits(.isHeader)
                        if !exercises.isEmpty {
                            Text([plan.estimatedMinutes.map { "\($0) min" }, DayPlan.countLabel(exercises.count, "ejercicio", "ejercicios"),
                                  DayPlan.countLabel(exercises.reduce(0) { $0 + $1.series }, "serie", "series")].compactMap { $0 }.joined(separator: " · "))
                                .font(.apBody.monospacedDigit()).foregroundStyle(Palette.muted)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 10) {
                        if exercises.isEmpty {
                            VStack(spacing: 0) {
                                EmptyStateView(symbol: "dumbbell", title: "Sin ejercicios",
                                               message: "Añade los de esta sesión y empiézala cuando quieras.")
                                if let onEdit {
                                    Button("Añadir ejercicios") { Haptics.tap(); onEdit() }.buttonStyle(.pill).fixedSize()
                                }
                            }
                            .frame(maxWidth: .infinity).padding(.top, 60)
                        } else {
                            Text("Ejercicios").font(.apTitle3).accessibilityAddTraits(.isHeader)
                            SessionExerciseRows(exercises: exercises) { detail = $0 }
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
                        .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                        .padding(.horizontal, 20).padding(.bottom, 12)
                } else {
                    BottomGoldAction(title: resumable ? "Continuar entreno" : "Empezar sesión", action: onStart)
                }
            }
        }
        .screenBackground()
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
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
        return "Mi rutina"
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
