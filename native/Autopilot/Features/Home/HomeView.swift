import SwiftUI
import Supabase

/// Hoy (igual que `HomeOverview.tsx`): el saludo, la semana en píldoras que se tocan y cambian la
/// tarjeta, la tarjeta del día elegido (su sesión del plan, el descanso o lo hecho) y las tres cifras del
/// día. Entrenar, «Entreno vacío», «Nueva rutina», «Mis rutinas» y «Editar plan» se abren desde el «+»
/// de la cabecera (`HomeQuickMenu`) y desde «Ver plan».
struct HomeView: View {
    /// Menú de la app (macOS): «Empezar entreno de hoy» cambia a Inicio y abre el entreno aquí.
    static var pendingStartToday = false
    @EnvironmentObject private var session: SessionModel
    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var model = PlanModel()
    /// «Empezar» en la hoja de la sesión: el entreno se abre al terminar de cerrarse la hoja.
    @State private var startAfterDismiss = false
    /// Todo lo de hoy en un único valor: se publica de golpe y se cachea por usuario y día.
    @State private var todayState: TodaySnapshot?
    /// Ya apareció una vez (la primera carga es de `.task`): `onAppear` solo refresca al volver.
    @State private var hasAppeared = false
    /// Día elegido en la tira (yyyy-MM-dd): hoy al entrar. Cambiarlo no vuelve a pedir nada a la red.
    @State private var selectedDate = LocalDate.string()
    /// Página visible del carrusel de la tarjeta del día (yyyy-MM-dd), atada a la tira: deslizar
    /// actualiza el día elegido y tocar un día desliza hasta él.
    @State private var pageID: String? = LocalDate.string()
    /// Hoja de la sesión: la sesión que se ve, si ya está hecha y su título («Sesión de hoy»…).
    /// La hoja se presenta con su contenido ya decidido (`sheet(item:)`): con `isPresented` y el plan en
    /// otro estado, la primera vez salía la hoja vacía («Actividad de hoy · Sesión completada»).
    private struct SheetRequest: Identifiable { let id = UUID(); let plan: DayPlan?; let done: Bool; let title: String }
    @State private var sheetRequest: SheetRequest?
    private var sheetOpen: Bool {
        get { sheetRequest != nil }
        nonmutating set { if !newValue { sheetRequest = nil } }
    }
    @State private var sheetPlan: DayPlan?
    @State private var sheetDone = false
    @State private var sheetTitle = ""
    /// Sesión que se edita desde Inicio («Editar sesión» al mantener pulsada la tarjeta).
    @State private var editingDay: DayPlan? = nil
    /// Entreno en curso abierto directamente desde Inicio (sin pasar por Entrenar).
    @State private var activeWorkout: ActiveWorkout? = nil
    /// Editor de la rutina («Editar plan» en el «+») y selector del entreno vacío.
    @State private var planEditorOpen = false
    @State private var pickingEmpty = false
    @State private var restDayWarning: ScheduledRestWarningRequest?
    /// «Nueva rutina» en el «+»: crea una rutina propia (también sin plan todavía).
    @State private var newRoutineOpen = false
    /// Confeti de «día completado»: se enciende una sola vez al día (ver `celebrateIfNeeded`).
    @State private var celebrating = false
    /// Racha semanal (estilo Duolingo): la llama de la cabecera y su hoja.
    @State private var streak = StreakInfo()
    @State private var streakOpen = false
    /// Próximo entreno elegido al terminar el anterior, y logro recién conseguido.
    @State private var appointment: Date?
    @State private var newAchievement: HabitRules.Achievement?
    /// Instante de inicio del confeti: se guarda aquí para que un redibujado de Inicio no
    /// reinicie las partículas a mitad de la caída.
    @State private var confettiStart = Date()
    var onNavigate: (AppSection) -> Void = { _ in }

    /// Paridad con la web: en iPhone (y ventanas estrechas) una columna; en iPad y Mac, lienzo ancho,
    /// tarjeta del día a la izquierda y cifras en una columna a la derecha (`lg:` en `HomeOverview.tsx`).
    private var wideLayout: Bool {
        #if os(macOS)
        return true
        #else
        return sizeClass == .regular
        #endif
    }

    /// En Mac el lienzo y su padding los pone `SectionView` (como `<main>` con `lg:p-10`); así no
    /// se suma dos veces. En iPad el lienzo es de la propia pantalla, como antes.
    private var horizontalPadding: CGFloat {
        #if os(macOS)
        return 0
        #else
        return wideLayout ? 32 : 16
        #endif
    }

    /// Alto de la tarjeta del día: la sesión, el descanso, la invitación y el esqueleto miden lo mismo
    /// (`min-h-[196px] sm:min-h-[248px]` en la web), así la pantalla no salta al cambiar de día.
    // Más alta en iPhone: la tarjeta del día llena la pantalla (antes quedaba hueco bajo las cifras).
    private var cardHeight: CGFloat { wideLayout ? 320 : 300 }
    private var cardPadding: CGFloat { wideLayout ? 28 : 20 }

    /// Foto de hoy: la recién cargada o, si aún no hay, la cacheada en memoria para este usuario.
    /// Así Inicio pinta al instante al volver a la pestaña, sin esperar a la red.
    private var snapshot: TodaySnapshot? {
        if let todayState { return todayState }
        guard let id = session.userId else { return nil }
        return TodayCache.shared.snapshot(userId: id)
    }

    // MARK: Entreno a medias

    /// Banner muy visible cuando hay un entreno sin finalizar: reanudar o descartar, para que no se
    /// pierda entre la tarjeta del día.
    private func resumedBanner(_ draft: ActiveWorkout) -> some View {
        // Una fila fina entre filos (rediseño 12-2026), no una tarjeta: el nombre y dos acciones de texto.
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Entreno a medias").sectionKicker().accessibilityAddTraits(.isHeader)
                Text(((draft.draft.day.routine_name ?? "").isEmpty ? "Entreno libre" : (draft.draft.day.routine_name ?? "")))
                    .font(.heading(22, relativeTo: .title3)).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button {
                Haptics.selection()
                IrreversibleConfirmCenter.shared.confirm(
                    message: "¿Estás seguro de que quieres descartar este entreno? Se perderá toda la información asociada a él.",
                    confirmTitle: "Descartar"
                ) { Haptics.warning(); discardDraft(draft) }
            } label: {
                Text("Descartar").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { Haptics.tap(); startEmpty() } label: {
                Text("Reanudar").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.gold)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        // Premium: una tarjeta propia con su superficie, separada de la barra de pestañas.
        .padding(16)
        .surface(Radius.card)
        .padding(.bottom, 8)
    }

    private func discardDraft(_ workout: ActiveWorkout) {
        guard let id = session.userIdString, id == workout.draft.userId else { return }
        // Al momento y definitivo (sin aviso ni «Deshacer»): el mismo descarte en toda la app.
        WorkoutActivityController.shared.discard(sessionID: WorkoutActivityController.sessionID(workout.draft))
        workout.discard()
        Task { await load() }
    }

    /// Aplica una rutina (por clave) al plan: tu semana pasa a ser esa rutina (`TrainingRepo.applyRoutine`).
    private func applyRoutine(_ key: String) async {
        guard let userId = session.userId else { return }
        let ownRoutines = session.userIdString.map { CustomRoutines.mine(userId: $0) } ?? []
        let routineDays = ownRoutines.filter { CustomRoutines.routineKey($0) == key }
        guard let first = routineDays.first else { A11y.announce("Rutina no encontrada"); return }
        Haptics.tap()
        do {
            model.days = try await TrainingRepo.applyRoutine(userId: userId, days: routineDays, routineId: first.routine_id ?? key, name: first.routine_name)
            appliedKey = first.routine_id ?? key
            await load()
            A11y.announce("Rutina \(CustomRoutines.name(first)) aplicada: \(model.days.count) sesiones")
            Haptics.success()
        } catch {
            A11y.announce("No se pudo aplicar la rutina. Comprueba la conexión e inténtalo de nuevo.")
            Haptics.error()
        }
    }

    // MARK: Saludo

    /// Saludo de la hora del día («Buenos días», «Buenas tardes», «Buenas noches»).
    private var timeGreeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 6..<14: return "Buenos días"
        case 14..<21: return "Buenas tardes"
        default:    return "Buenas noches"
        }
    }

    /// Cabecera de Hoy: saludo con el nombre si lo tenemos, racha si existe, título de pantalla.
    private var greetingHeader: some View {
        let name = snapshot?.firstName.trimmingCharacters(in: .whitespaces) ?? ""
        let kicker = name.isEmpty ? "Autopilot" : "\(timeGreeting), \(name)"
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: 8) {
                Text(kicker)
                    .font(.apSubhead.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .transition(.opacity)
                    .animation(.easeOut(duration: 0.3), value: name)
            }
            Text("Hoy")
                .font(.largeTitle.bold())
                .foregroundStyle(Palette.foreground)
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Cabecera con saludo y campana de notificaciones (F4, ref. 01).
    private var headerRow: some View {
        HStack(alignment: .top) {
            greetingHeader
            Spacer(minLength: 12)
            StreakFlameButton(info: streak) { Haptics.selection(); streakOpen = true }
                .padding(.top, 4)
            NotificationsBell()
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: La semana

    private struct WeekDay {
        let letter: String
        let name: String
        let day: Int
        /// Fecha local yyyy-MM-dd.
        let key: String
        /// 0 = lunes … 6 = domingo.
        let index: Int
        /// Clave de la sesión de ese día en el plan (`DayPlan.day`: «Lunes»…«Domingo»).
        let planKey: String
        let isToday: Bool
    }

    private static let weekNames: [(String, String)] = [
        ("L", "lunes"), ("M", "martes"), ("X", "miércoles"), ("J", "jueves"), ("V", "viernes"), ("S", "sábado"), ("D", "domingo"),
    ]

    /// La semana en curso, de lunes a domingo (como `weekDays` en la web).
    private var weekDays: [WeekDay] {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date()
        let offset = (calendar.component(.weekday, from: now) + 5) % 7 // domingo = 1 → 6; lunes = 2 → 0
        let monday = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: now)) ?? now
        let today = LocalDate.string(now)
        return Self.weekNames.enumerated().map { index, names in
            let date = calendar.date(byAdding: .day, value: index, to: monday) ?? monday
            let key = LocalDate.string(date)
            return WeekDay(letter: names.0, name: names.1, day: calendar.component(.day, from: date), key: key,
                           index: index, planKey: DayNames.all[index], isToday: key == today)
        }
    }

    private var todayIndex: Int { weekDays.firstIndex { $0.isToday } ?? 0 }
    private var selectedDay: WeekDay {
        let days = weekDays
        return days.first { $0.key == selectedDate } ?? days[todayIndex]
    }

    /// «Hoy», «Ayer», «Mañana» o «Lunes 24»: el título del día elegido (como `dayTitle` en la web).
    private func dayTitle(_ day: WeekDay) -> String {
        if day.isToday { return "Hoy" }
        if day.index == todayIndex - 1 { return "Ayer" }
        if day.index == todayIndex + 1 { return "Mañana" }
        return "\(day.name.prefix(1).uppercased())\(day.name.dropFirst()) \(day.day)"
    }

    /// Antetítulo de la tarjeta del día elegido: «Hoy», «Ayer», «Mañana» o «Sábado 5».
    private var dayKicker: String { dayTitle(selectedDay) }

    /// «hoy», «ayer», «mañana» o «el lunes 24», para las frases («Completado el lunes 24»).
    private func dayPhrase(_ day: WeekDay) -> String {
        if day.isToday { return "hoy" }
        if day.index == todayIndex - 1 { return "ayer" }
        if day.index == todayIndex + 1 { return "mañana" }
        return "el \(day.name) \(day.day)"
    }

    /// «Sesión de hoy», «Sesión del lunes 24».
    private func ofDay(_ day: WeekDay) -> String {
        let phrase = dayPhrase(day)
        return phrase.hasPrefix("el ") ? "del \(phrase.dropFirst(3))" : "de \(phrase)"
    }

    /// La semana en píldoras: cada día se toca y cambia la tarjeta. El elegido en dorado, hoy con un aro
    /// discreto si se elige otro y un punto en los días entrenados (como la tira de `HomeOverview.tsx`).
    private var weekStrip: some View {
        let trained = Set(snapshot?.trainedDates ?? [])
        let selected = selectedDay
        // `gap-1 sm:gap-2` en la web: 4 pt en el iPhone y 8 en la columna ancha.
        // Rediseño 12-2026 (que acompañe al logo): el día elegido es una tesela dorada plana (sin brillo), como el
        // propio icono de la app; hoy con la letra en dorado y un punto en los días entrenados. Sin filos.
        // Con letra de accesibilidad los siete días se envuelven en filas en vez de encogerse.
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(FlowRow(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            ForEach(weekDays, id: \.key) { day in
                let done = trained.contains(day.key)
                let isSelected = day.key == selected.key
                Button { select(day) } label: {
                    VStack(spacing: 3) {
                        Text(day.letter).font(.caption.weight(.semibold))
                            .foregroundStyle(isSelected ? Palette.onGold.opacity(0.7) : (day.isToday ? Palette.gold : Palette.muted))
                        Text("\(day.day)").font(.figure(size: 20)).monospacedDigit()
                            .foregroundStyle(isSelected ? Palette.onGold : Palette.foreground)
                        // Día entrenado: un punto dorado, discreto.
                        Circle().fill(done ? (isSelected ? Palette.onGold : Palette.gold) : Color.clear).frame(width: 5, height: 5)
                    }
                    // El día elegido no crece con la pantalla (Mac, iPad): máximo 60 pt, centrado en su hueco.
                    // Con letra de accesibilidad, el hueco lo pone el texto y el área táctil sigue siendo ≥ 44 pt.
                    .frame(minWidth: dynamicTypeSize.isAccessibilitySize ? 44 : nil,
                           maxWidth: dynamicTypeSize.isAccessibilitySize ? nil : 60, minHeight: 56)
                    .background {
                        if isSelected {
                            GoldGlass(cornerRadius: Radius.media)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressableCard(scale: 0.95))
                .animation(.snappy, value: isSelected)
                .accessibilityLabel("\(day.name) \(day.day)\(day.isToday ? ", hoy" : "")\(done ? ", entrenaste" : "")")
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Esta semana")
    }

    /// «Tu plan esta semana»: cada sesión con su portada, sus ejercicios y si ya está hecha. Es el
    /// resumen que da contexto a la tarjeta del día (qué queda y qué toca), como en las apps de entreno.
    @ViewBuilder private var weekPlanSection: some View {
        let sessions = snapshot?.scheduled ?? []
        if !sessions.isEmpty {
            let done = Set(snapshot?.doneDays ?? [])
            let next = sessions.first { !done.contains($0.day) }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Tu plan esta semana").font(.apHeadline).foregroundStyle(Palette.foreground)
                    Spacer()
                    Text("\(sessions.filter { done.contains($0.day) }.count)/\(sessions.count)")
                        .font(.apFootnote.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.muted)
                }
                VStack(spacing: 0) {
                    ForEach(Array(sessions.enumerated()), id: \.offset) { index, plan in
                        let isDone = done.contains(plan.day)
                        let isNext = plan.day == next?.day
                        Button { Haptics.selection(); onNavigate(.train) } label: {
                            HStack(spacing: 12) {
                                Image(CoverPhoto.name(for: plan.routine_name ?? plan.title)).resizable().scaledToFill()
                                    .frame(width: 46, height: 46)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .opacity(isDone ? 0.6 : 1)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(plan.day_title?.nilIfEmpty ?? plan.sessionName)
                                        .font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground).lineLimit(1)
                                    let count = DayPlan.countLabel(plan.exercises?.count ?? 0, "ejercicio", "ejercicios")
                                    let muscles = plan.sessionMuscles
                                    Text([isNext ? "Siguiente" : nil, muscles.isEmpty ? nil : muscles, count].compactMap { $0 }.joined(separator: " · "))
                                        .font(.apFootnote).foregroundStyle(isNext ? Palette.gold : Palette.muted).lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                if isDone {
                                    Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(Palette.gold)
                                } else {
                                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
                                }
                            }
                            .padding(.horizontal, 14).frame(minHeight: 66)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Sesión \(index + 1)\(isDone ? ", hecha" : isNext ? ", la siguiente" : "")")
                        if index < sessions.count - 1 { Divider().overlay(Palette.separator.opacity(0.35)).padding(.leading, 72) }
                    }
                }
                .surface(Radius.card)
            }
        }
    }

    /// Elegir un día desde la tira: vibración de selección, el carrusel se desliza hasta él y
    /// VoiceOver lee qué hay ese día.
    private func select(_ day: WeekDay) {
        guard day.key != selectedDay.key else { return }
        Haptics.selection()
        selectedDate = day.key
        A11y.announce("\(dayTitle(day)): \(summary(card(for: day)))")
    }

    // MARK: La tarjeta del día

    private enum SessionStatus { case start, resume, done }

    private var todayShowsResume: Bool {
        guard let s = snapshot, s.noPlan != true, !s.completedToday, s.plan != nil else { return false }
        return s.resumable
    }

    /// Lo que dice la tarjeta del día elegido. Es `DayCard` en `HomeOverview.tsx`.
    private enum DayCard {
        case loading
        case starter
        case empty
        case rest(title: String, line: String)
        case trained(line: String)
        case session(DayPlan, status: SessionStatus, doneOn: String?, detail: String?)
    }

    /// Hoy, la siguiente sesión de la rutina que falta esta semana, sea el día que sea (nunca «descanso»
    /// solo por el día de la semana). Los demás días, lo hecho esa fecha o la sesión del plan para ese día.
    private func card(for day: WeekDay) -> DayCard {
        guard let s = snapshot else { return .loading }
        if s.noPlan == true { return .starter }
        let sessions = s.scheduled
        if sessions.isEmpty { return .empty }
        let doneByDate = s.doneByDate ?? [:]
        let doneThere = sessions.first { (doneByDate[day.key] ?? []).contains($0.day) }
        if day.isToday {
            if s.completedToday {
                if let doneThere { return .session(doneThere, status: .done, doneOn: day.key, detail: nextLine(s)) }
                return .trained(line: nextLine(s) ?? "Buen trabajo. Hoy toca recuperar.")
            }
            if let plan = s.plan {
                return .session(plan, status: s.resumable ? .resume : .start, doneOn: nil, detail: s.resumable ? resumeDetail : nil)
            }
            return .rest(title: "Semana completa", line: "\(weekDoneLine(sessions.count)) El lunes empieza otra vuelta.")
        }
        if let doneThere { return .session(doneThere, status: .done, doneOn: day.key, detail: nil) }
        if (s.trainedDates ?? []).contains(day.key) { return .trained(line: "Ya cuenta en tu semana.") }
        if let planned = sessions.first(where: { $0.day == day.planKey }) {
            if Set(s.doneDays ?? []).contains(planned.day) {
                let date = doneByDate.first { $0.value.contains(planned.day) }?.key
                return .session(planned, status: .done, doneOn: date, detail: nil)
            }
            return .session(planned, status: .start, doneOn: nil, detail: nil)
        }
        return .rest(title: "Descanso", line: "Recuperar también forma parte del plan.")
    }

    /// «3 de 12 series»: lo hecho del entreno a medias, sin calentamientos (el `detail` de «resume» en la web).
    private var resumeDetail: String? {
        guard let id = session.userIdString, let draft = ActiveWorkout.restore(userId: id) else { return nil }
        let sets = draft.logs.values.flatMap { $0 }.filter { $0.isWarmup != true }
        guard !sets.isEmpty else { return nil }
        return "\(sets.filter(\.done).count) de \(plural(sets.count, "serie", "series"))"
    }

    /// «Siguiente: Upper B.» o la semana completa, en una línea (como `nextLine` en la web).
    private func nextLine(_ s: TodaySnapshot) -> String? {
        if let plan = s.plan { return "Siguiente: \(plan.title.components(separatedBy: " · ")[0])." }
        return s.scheduled.isEmpty ? nil : weekDoneLine(s.scheduled.count)
    }

    /// Lo que lee VoiceOver al cambiar de día.
    private func summary(_ card: DayCard) -> String {
        switch card {
        case .loading: "Cargando"
        case .starter: "Prepara tu rutina inicial gratis"
        case .empty: "Tu plan aún no tiene sesiones"
        case let .rest(title, _): title
        case .trained: "Sesión completada"
        case let .session(plan, status, _, _): "\(plan.title.components(separatedBy: " · ")[0])\(status == .done ? ", hecha" : "")"
        }
    }

    /// La tarjeta del día como carrusel paginado nativo: la página sigue al dedo 1:1, hereda la
    /// velocidad del gesto, encaja sola y rebota en los extremos, como cualquier scroll de iOS (el
    /// mismo patrón que el carrusel de fotos de `WorkoutExerciseCard`). Una página por día.
    private var daySection: some View {
        let days = weekDays
        return ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(days, id: \.key) { day in
                    dayCard(card(for: day))
                        .frame(maxWidth: .infinity, alignment: .top)
                        .containerRelativeFrame(.horizontal)
                        .id(day.key)
                        // Solo la página visible recibe toques y la lee VoiceOver.
                        .allowsHitTesting(day.key == selectedDay.key)
                        .accessibilityHidden(day.key != selectedDay.key)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        // Una página por gesto: un día, sin saltarse varios de un tirón.
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollPosition(id: $pageID)
        // Deslizar cambia el día elegido (la tira se actualiza sola) con su vibración de selección.
        .onChange(of: pageID) { _, new in
            guard let new, new != selectedDate else { return }
            Haptics.selection()
            selectedDate = new
        }
        // Tocar un día de la tira desliza el carrusel hasta su página.
        .onChange(of: selectedDate) { _, new in
            guard pageID != new else { return }
            withAnimation(reduceMotion ? nil : .snappy) { pageID = new }
        }
    }

    @ViewBuilder private func dayCard(_ card: DayCard) -> some View {
        switch card {
        case .loading:
            todaySkeleton
        case .starter:
            // Sin rutina todavía (web `!hasPlan`): invitación con botón, nunca «descansa».
            StarterRoutineCard { await load() }
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: cardHeight)
                .surface(Radius.hero)
        case .empty:
            RestCard(title: "Sin sesiones", message: "Edita tu rutina para añadir tus sesiones.", wide: wideLayout, kicker: "Tu plan", imageName: "home-gym-hero") {
                // El mismo botón dorado a todo el ancho que «Empezar» en la sesión.
                Button { Haptics.tap(); planEditorOpen = true } label: {
                    Text("Editar plan").font(.apHeadline)
                        .foregroundStyle(Palette.onGold)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(GoldFill(shape: Capsule(style: .continuous)))
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.pressableCard(scale: 0.95))
            }
        case let .rest(title, line):
            RestCard(title: title, message: line, wide: wideLayout, kicker: dayKicker, imageName: "rest-sunset")
        case let .trained(line):
            RestCard(title: "Entreno hecho", message: line, done: true, wide: wideLayout, kicker: dayKicker, imageName: CoverPhoto.name(for: dayKicker))
        case let .session(plan, status, doneOn, detail):
            sessionCard(plan, status: status, doneOn: doneOn, detail: detail)
                // Portada oscura en los dos modos: la foto se funde en negro, como el icono y la landing.
                .environment(\.colorScheme, .dark)
        }
    }

    /// «1 ejercicio» / «6 ejercicios», con espacio que no se parte (`plural` en la web): la cifra nunca queda
    /// sola al final de una línea.
    private func plural(_ count: Int, _ one: String, _ many: String) -> String { "\(count)\u{00A0}\(count == 1 ? one : many)" }

    /// La sesión del día (como `SessionCard` en la web): «Entrenamiento», el nombre grande, sus músculos y
    /// «45 min · 6 ejercicios», con la foto (o el ejercicio en movimiento) fundida a la derecha. La tarjeta
    /// abre la hoja con los ejercicios; la píldora dorada empieza a un toque. Hecha, la marca «Hecha».
    private func sessionCard(_ plan: DayPlan, status: SessionStatus, doneOn: String?, detail: String?) -> some View {
        let name = plan.title.components(separatedBy: " · ")[0]
        // Músculos y duración: la misma regla que Entrenar (`DayPlan.sessionMuscles`, `estimatedMinutes`).
        let muscles = plan.sessionMuscles
        let count = plan.exercises?.count ?? 0
        let line = detail ?? (plan.isGym
            ? [plan.estimatedMinutes.map { "\($0)\u{00A0}min" }, count > 0 ? plural(count, "ejercicio", "ejercicios") : nil]
                .compactMap { $0 }.joined(separator: " · ")
            : [plan.intensity, plan.duration].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
        let shape = RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)
        let actionTitle = status == .resume ? "Continuar" : plan.isGym ? "Empezar" : "Ver actividad"
        return ZStack(alignment: .bottomLeading) {
            Button { openSheet(plan, done: status == .done, doneOn: doneOn) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    // Kicker dorado y nombre condensado en mayúsculas, como el AP (rediseño 12-2026).
                    // Hecha: el antetítulo lo dice («✓ SESIÓN HECHA»), sin marca encima del texto.
                    HStack(spacing: 8) {
                        if status == .done {
                            // 12-2026: sin dorado (en Hoy el dorado es solo el día elegido y el botón).
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Palette.foreground.opacity(0.85))
                        }
                        Text(status == .done ? (plan.isGym ? "Sesión hecha" : "Actividad hecha") : plan.isGym ? (selectedDay.isToday ? "Sesión de hoy" : "Sesión · \(dayKicker)") : "Actividad")
                            .font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.foreground.opacity(0.8))
                    }
                    Text(plan.day_title ?? name)
                        .font(.figure(size: wideLayout ? 48 : 34, relativeTo: .largeTitle))
                        .foregroundStyle(Palette.foreground)
                        .lineLimit(2).minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                    if !muscles.isEmpty {
                        Text(muscles).font(.apSubhead).foregroundStyle(Palette.foreground.opacity(0.75))
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                    }
                    if !line.isEmpty {
                        // Los datos de la sesión en chips de cristal sobre la foto (min, ejercicios o series hechas).
                        HStack(spacing: 6) {
                            ForEach(line.components(separatedBy: " · "), id: \.self) { part in
                                Text(part).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.foreground.opacity(0.8))
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(Palette.foreground.opacity(0.1), in: Capsule())
                            }
                        }
                        .padding(.top, 8)
                    }
                }
                .padding(cardPadding)
                // Hueco para el botón a todo el ancho (50 pt y su margen; apilados con letra grande).
                .padding(.bottom, status == .done ? 0 : (dynamicTypeSize.isAccessibilitySize ? 160 : 66))
                // Portada a sangre (rediseño 12-2026): la foto ocupa la tarjeta entera y se funde a negro
                // abajo, donde va el texto, como la landing y el icono.
                // Misma altura que el descanso: todas las tarjetas del día miden igual (salvo con letra enorme).
                .frame(maxWidth: .infinity, minHeight: cardHeight, maxHeight: dynamicTypeSize.isAccessibilitySize ? .infinity : cardHeight, alignment: .bottomLeading)
                .background {
                    ZStack {
                        Palette.card
                        if plan.isGym {
                            Color.clear.overlay { sessionCover(plan) }.clipped()
                        }
                        LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.35),
                                               .init(color: .black.opacity(0.55), location: 0.65),
                                               .init(color: Palette.background.opacity(0.92), location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .clipShape(shape)
                .background(SurfaceBackground(shape: shape))
                .contentShape(shape)
            }
            .buttonStyle(.pressableCard)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Ver la sesión \(plan.title)\(status == .done ? ", hecha" : "")")
            .accessibilityHint(status == .done ? "Abre lo registrado" : "Abre los ejercicios de la sesión")

            if status != .done {
                // F4 (ref. 01): doble botón — acción gold + "Ver sesión" secundario. Con letra de
                // accesibilidad se apilan para que el texto no se recorte.
                let actions = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 10))
                    : AnyLayout(HStackLayout(spacing: 10))
                actions {
                    Button { cardAction(plan, status: status) } label: {
                        HStack(spacing: 8) {
                            if plan.isGym { Image(systemName: "play.fill").font(.system(size: 14, weight: .bold)) }
                            Text(actionTitle).font(.apHeadline)
                        }
                        .foregroundStyle(Palette.onGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(GoldFill(shape: Capsule(style: .continuous)))
                        .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.pressableCard(scale: 0.95))
                    .accessibilityLabel("\(status == .resume ? "Continuar" : plan.isGym ? "Empezar" : "Ver la actividad") \(name)")

                    // Con un entreno a medias solo «Continuar» y «Descartar» (tres botones no cabían).
                    if status != .resume {
                    Button { openSheet(plan, done: false, doneOn: nil) } label: {
                        Text("Ver sesión").font(.apHeadline)
                            .foregroundStyle(Palette.foreground)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Palette.secondary, in: Capsule(style: .continuous))
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.pressableCard(scale: 0.95))
                    .accessibilityLabel("Ver sesión \(name)")
                    }
                }
                // Entreno a medias: «Continuar» o «Descartar» (con popup centrado tipo Symmetry).
                .modifier(ResumeDiscard(show: status == .resume) {
                    if let d = pendingDraft {
                        Haptics.selection()
                        IrreversibleConfirmCenter.shared.confirm(
                            message: "¿Estás seguro de que quieres descartar este entreno? Se perderá toda la información asociada a él.",
                            confirmTitle: "Descartar"
                        ) { Haptics.warning(); discardDraft(d) }
                    }
                })
                .padding(cardPadding)
            }
        }
        .contextMenu {
            Button { openSheet(plan, done: status == .done, doneOn: doneOn) } label: { Label("Ver el detalle", systemImage: "list.bullet.rectangle") }
            Button { Haptics.selection(); editingDay = plan } label: { Label("Editar sesión", systemImage: "pencil") }
        }
    }

    /// Portada de la sesión: la suya (foto propia o IA) y, sin ella, la foto de su primer ejercicio en
    /// movimiento; sin fotos, la de marca (siempre hay una foto real en una sesión de gimnasio). Mientras
    /// llega, nada: la tarjeta se ve limpia, nunca un cuadro gris (como el `<img>` de la web).
    @ViewBuilder private func sessionCover(_ plan: DayPlan) -> some View {
        // La portada propia de la sesión gana; en su ausencia, la foto de discos de peso de la referencia.
        if let cover = plan.cover_url, let url = URL(string: cover) {
            CachedAsyncImage(url: url, maxSide: MediaSizing.hero) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                .modifier(SoftCover())
        } else {
            // Sin portada propia: la del tipo de sesión (Push, Pull, Legs, Upper, Full Body) o la de marca.
            let typeCover = [plan.day_title, plan.routine_name, plan.title].compactMap { $0 }.lazy
                .compactMap { RoutineTypeCovers.bundled(for: $0) }.first
            Image(typeCover ?? CoverPhoto.name(for: plan.routine_name ?? plan.title)).resizable().scaledToFill()
                .modifier(SoftCover())
        }
    }

    /// La acción dorada: empezar (o continuar) el entreno a un toque; una actividad abre su hoja.
    private func cardAction(_ plan: DayPlan, status: SessionStatus) {
        Haptics.tap()
        if plan.isGym { Task { await startRoutine(plan) } } else { openSheet(plan, done: false, doneOn: nil) }
    }

    /// Esqueleto con la misma altura que la tarjeta final: Inicio no salta al terminar de cargar.
    private var todaySkeleton: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)
        // Sin barras grises (rediseño 12-2026): la tarjeta en calma con el antetítulo, como una app nativa.
        return VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 16)
            Text("Sesión de hoy").sectionKicker()
        }
        .padding(cardPadding)
        .frame(maxWidth: .infinity, minHeight: cardHeight, alignment: .topLeading)
        .background(SurfaceBackground(shape: shape))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cargando tu sesión de hoy")
        .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: Las cifras del día

    /// Tu día en tres cifras: objetivo de kcal y de proteína (la barra = comidas marcadas hoy) y las
    /// sesiones de la semana (como `DayFigure` en la web).
    private var dayFigures: some View {
        let sessions = snapshot?.scheduled ?? []
        let done = Set(snapshot?.doneDays ?? [])
        let doneCount = sessions.filter { done.contains($0.day) }.count
        let kcal = snapshot?.calories.flatMap { $0 > 0 ? NumberText.grouped(Double($0)) : nil }
        let protein = snapshot?.macros.flatMap { $0.p > 0 ? NumberText.grouped($0.p) : nil }
        let meals = mealsDone
        let mealsDetail = meals.map { "\($0.done) de \(plural($0.total, "comida hecha", "comidas hechas")) hoy" }
        let mealsProgress = meals.map { Double($0.done) / Double($0.total) }
        // En iPhone, las cifras se leen juntas en una fila. En ancho grande, forman
        // la columna lateral junto a la sesión, como la web de escritorio.
        // En ventana ancha o con letra de accesibilidad, una cifra por fila (en fila se montarían).
        let vertical = wideLayout || dynamicTypeSize.isAccessibilitySize
        let layout = vertical
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        return layout {
            dayFigure(label: "Calorías", value: kcal, unit: "kcal al día", progress: kcal == nil ? nil : mealsProgress,
                      detail: mealsDetail) { onNavigate(.nutrition) }
            dayFigure(label: "Proteína", value: protein, unit: "g al día", progress: protein == nil ? nil : mealsProgress,
                      detail: mealsDetail) { onNavigate(.nutrition) }
            dayFigure(label: "Sesiones", value: sessions.isEmpty ? nil : "\(doneCount)/\(sessions.count)", unit: "esta semana",
                      progress: sessions.isEmpty ? nil : Double(doneCount) / Double(sessions.count),
                      spoken: "\(doneCount) de \(sessions.count) esta semana", empty: "Por planificar") { onNavigate(.train) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tu día")
    }

    /// Comidas marcadas hoy de las del plan; sin plan de comidas, nil (sin barra).
    private var mealsDone: (done: Int, total: Int)? {
        let total = snapshot?.mealCount ?? 0
        guard total > 0 else { return nil }
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        let key = "meals_done_\(session.userIdString ?? "")_\(c.year!)-\(c.month!)-\(c.day!)"
        let done = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([String].self, from: $0) }?.count ?? 0
        return (min(done, total), total)
    }

    /// Cifra del día: su nombre, la cifra en Big Shoulders, la unidad en gris y una barra fina. Sin cifra,
    /// «Por calcular» (o «Por planificar»), nunca un guion.
    private func dayFigure(label: String, value: String?, unit: String, progress: Double?, detail: String? = nil,
                           spoken: String? = nil, empty: String = "Por calcular", action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Group {
                    if let value {
                        Text(value).font(.figure(size: wideLayout ? 36 : 32)).foregroundStyle(Palette.foreground)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    } else {
                        Text(empty).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                            .lineLimit(2).minimumScaleFactor(0.8)
                    }
                }
                .frame(minHeight: wideLayout ? 44 : 36, alignment: .bottomLeading)
                .padding(.top, 8)
                if value != nil {
                    // La unidad baja de línea con la letra grande (nunca «kcal al…»), como `line-clamp-2` en la web.
                    Text(unit).font(.apFootnote).foregroundStyle(Palette.muted)
                        .lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                }
                Spacer(minLength: 12)
                if let progress {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Palette.foreground.opacity(0.08))
                            Capsule().fill(progress >= 1 ? Palette.gold : Palette.foreground.opacity(0.85))
                                .frame(width: geo.size.width * min(1, max(0, progress)))
                        }
                    }
                    .frame(height: 4)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: wideLayout ? 140 : 118, alignment: .topLeading)
            .surface(Radius.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressableCard)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(value.map { "\(label): \(spoken ?? "\($0) \(unit)")\(detail.map { ", \($0)" } ?? "")" } ?? "\(label): \(empty.lowercased())")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Pantalla

    /// Rutina aplicada al plan (su clave), para mostrarla en el desplegable de Inicio.
    @State private var appliedKey: String? = nil

    /// Día del plan del entreno a medias; nil si es un entreno vacío o de una rutina guardada. Antes el
    /// entreno vacío de hoy contaba como la sesión de hoy (mismo día) y, con la sesión ya hecha, quedaba
    /// escondido sin forma de volver a él.
    nonisolated static func planDraftDay(_ draft: WorkoutDraft) -> String? {
        draft.day.routine_name == "Entrenamiento libre" || draft.day.custom == true ? nil : draft.day.day
    }

    /// Entreno a medias guardado en este dispositivo: hay que reanudarlo o descartarlo, y conviene
    /// que se vea arriba del todo, no escondido en la tarjeta del día.
    private var pendingDraft: ActiveWorkout? {
        guard let id = session.userIdString, let draft = ActiveWorkout.restore(userId: id) else { return nil }
        return ActiveWorkout(draft: draft)
    }

    /// Desplegable de rutinas aplicadas: saber en qué rutina estás.
    private var routinePicker: some View {
        let ownRoutines = session.userIdString.map { CustomRoutines.mine(userId: $0) } ?? []
        let groups = Dictionary(grouping: ownRoutines, by: { CustomRoutines.routineKey($0) })
        let keys = groups.keys.sorted()
        guard !keys.isEmpty else { return AnyView(EmptyView()) }
        let appliedName = appliedKey.flatMap { k in groups[k]?.first.map { CustomRoutines.name($0) } } ?? groups[keys.first!]?.first.map { CustomRoutines.name($0) } ?? "Rutina"
        return AnyView(Menu {
            ForEach(keys, id: \.self) { key in
                let name = groups[key]?.first.map { CustomRoutines.name($0) } ?? key
                Button {
                    Haptics.selection()
                    Task { await applyRoutine(key) }
                } label: { Text(name) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(appliedName).font(.apSubhead.weight(.semibold))
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(Palette.gold)
            .padding(.horizontal, 12).frame(height: 36)
            .background(Palette.secondary, in: Capsule())
        })
    }

    var body: some View {
        ScrollViewReader { proxy in
            mainContent
                // Re-tocar Hoy en la barra: arriba del todo, como la pestaña de iOS.
                .onReceive(NotificationCenter.default.publisher(for: .tabReselected)) { note in
                    guard note.object as? AppSection == .home else { return }
                    withAnimation(A11y.reduceMotion ? nil : .snappy) { proxy.scrollTo("ap-top", anchor: .top) }
                }
        }
    }

    /// Todo lo de Hoy, dentro del `ScrollViewReader` de su pestaña.
    private var mainContent: some View {
        ScrollView {
            // Hoy sigue la referencia en iPhone; en iPad y Mac el resumen del día acompaña a la tarjeta.
            VStack(alignment: .leading, spacing: 20) {
                headerRow
                // La semana a la vista (como Fitness o Hevy): toca un día y la tarjeta cambia.
                weekStrip
                // La referencia de Hoy prioriza sesión, resumen semanal, récords y accesos.
                // Las cifras laterales se mantienen en iPad/Mac; en iPhone quedan recogidas en los accesos.
                if wideLayout {
                    HStack(alignment: .top, spacing: 24) {
                        daySection.frame(maxWidth: .infinity, alignment: .leading)
                        dayFigures.frame(width: 280, alignment: .topLeading)
                    }
                } else {
                    daySection
                }
                if let appointment {
                    NextSessionRow(date: appointment) {
                        guard let uid = session.userIdString else { return }
                        NextSession.clear(userId: uid)
                        self.appointment = nil
                        Task { await load() }
                    }
                }
                let sessions = snapshot?.scheduled ?? []
                let done = Set(snapshot?.doneDays ?? [])
                HomeDashboardExtras(
                    userId: session.userId,
                    weekDone: sessions.filter { done.contains($0.day) }.count,
                    weekTotal: sessions.count,
                    calorieTarget: snapshot?.calories,
                    mealsDone: mealsDone?.done ?? 0,
                    mealCount: snapshot?.mealCount ?? 0,
                    onWeek: { onNavigate(.train) },
                    onRecords: {
                        ProgressScreen.pendingRecordsOpen = true
                        onNavigate(.progress)
                        NotificationCenter.default.post(name: .openRecords, object: nil)
                    },
                    onScan: { onNavigate(.scan) },
                    onNutrition: { onNavigate(.nutrition) }
                )
            }
            .frame(maxWidth: wideLayout ? .infinity : 680, alignment: .leading)
            .padding(.horizontal, horizontalPadding)
            .padding(.top, wideLayout ? 24 : 8)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 40)
            .id("ap-top")
        }
        .screenBackground()
        // El popup centrado vive en la raíz (RootView): aquí no se coloca otro o saldría duplicado.
        // La primera aparición la carga `.task`; `onAppear` solo refresca al volver a Hoy. Antes cargaban los dos a
        // la vez al abrir la app y el perfil, la nutrición y el cuestionario se pedían dos veces (13 → 10 peticiones).
        .onAppear {
            if let uid = session.userIdString {
                appliedKey = CustomRoutines.applied(userId: uid)
                if streak.weeks == 0 { streak = StreakStore.loadInfo(userId: uid) }
                appointment = NextSession.load(userId: uid)
            }
            guard hasAppeared else { hasAppeared = true; return }
            Task { await load() }
        }
        .refreshable { await load() }
        .task {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-previewHome") {
                todayState = Self.mockSnapshot()
                return
            }
            #endif
            // Hoy: cuenta hasta la primera foto (Instruments) y precarga la sesión de hoy por detrás,
            // primero con lo guardado y, al llegar la red, con lo nuevo. Como `todayMedia` en la web.
            MediaTiming.begin("Hoy")
            if let uid = session.userIdString { appliedKey = CustomRoutines.applied(userId: uid) }
            prefetchToday()
            await load()
            prefetchToday()
            if Self.pendingStartToday {
                Self.pendingStartToday = false
                if let plan = snapshot?.plan { await startRoutine(plan) }
            }
            if snapshot?.completedToday == true { celebrateIfNeeded() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .refreshSection)) { _ in Task { await load() } }
        // ¿La tarjeta de hoy ya enseña «Continuar»? Si no (semana completa, entreno libre u otra sesión),
        // RootView muestra también en Hoy el aviso del entreno activo: nunca desaparece.
        .task(id: todayShowsResume) { UserDefaults.standard.set(todayShowsResume, forKey: "home.showsResume") }
        .onReceive(NotificationCenter.default.publisher(for: .resumeActiveWorkout)) { _ in
            if let draft = pendingDraft { activeWorkout = draft }
        }
        .onReceive(NotificationCenter.default.publisher(for: .startTodayWorkout)) { _ in
            if let plan = snapshot?.plan { Task { await startRoutine(plan) } }
        }
        // El «+» de la cabecera (`HomeQuickMenu`): cada opción abre aquí su hoja o Entrenar.
        .onReceive(NotificationCenter.default.publisher(for: .homeQuickAction)) { note in
            guard let action = note.object as? HomeQuickAction else { return }
            switch action {
            case .emptyWorkout: startEmpty()
            case .newRoutine: newRoutineOpen = true
            case .myRoutines:
                TrainView.focusRoutines = true
                onNavigate(.train)
            case .editPlan: planEditorOpen = true
            case .nutrition: onNavigate(.nutrition)
            }
        }
        .onChange(of: snapshot?.completedToday ?? false) { _, done in if done { celebrateIfNeeded() } }
        .sheet(item: $sheetRequest, onDismiss: {
            guard startAfterDismiss else { return }
            startAfterDismiss = false
            if let plan = sheetPlan { Task { await startRoutine(plan) } }
        }) { request in sheetView(request) }
        .sheet(item: $newAchievement) { AchievementSheet(achievement: $0) }
        .sheet(isPresented: $streakOpen) {
            StreakSheet(info: streak,
                        days: weekDays.map { (letter: $0.letter, done: Set(snapshot?.trainedDates ?? []).contains($0.key), today: $0.isToday) })
                .presentationDetents([.height(560), .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $pickingEmpty) {
            ExercisePickerView(existing: []) { picked in Task { await startEmptyWorkout(picked) } }
                .presentationBackground(Palette.background)
        }
        .sheet(isPresented: $newRoutineOpen) {
            RoutineEditorView(limitReached: false, existingRoutines: session.userIdString.map { CustomRoutines.mine(userId: $0) } ?? []) { name, routineDays, rid in
                guard let uid = session.userIdString else { return false }
                _ = CustomRoutines.addRoutine(userId: uid, name: name, days: routineDays, routine_id: rid)
                Haptics.success()
                A11y.announce("Rutina creada en Mis rutinas")
                Task { await load() }
                return true
            }
            .presentationBackground(Palette.background)
        }
        .sheet(isPresented: $planEditorOpen) {
            PlanEditorView(original: model.days) { saved in
                model.days = saved
                Task { await load() }
            }
            .presentationBackground(Palette.background)
        }
        .sheet(item: $editingDay) { day in
            RoutineDetailSheet(day: day, plans: snapshot?.scheduled ?? []) { updated in
                // Refresca el snapshot para que se vea el cambio al instante.
                if session.userId != nil { Task { await load() } }
            }
            .environmentObject(session)
        }
        .fullScreenCoverCompat(item: $activeWorkout) { workout in
            // NavigationStack para que la barra superior exista: «Finalizar» arriba a la derecha.
            NavigationStack {
                WorkoutView(workout: workout, userId: session.userId ?? UUID()) { finished in
                    activeWorkout = nil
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
                    planEditorOpen = true
                }
            }, onKeepRest: {
                restDayWarning = nil
            })
        }
        .overlay(alignment: .top) {
            if celebrating {
                ConfettiView(start: confettiStart)
                    .frame(height: 560).transition(.opacity)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }

    /// Primera foto de la sesión de hoy (la portada que usa la web).
    private var todayCover: URL? {
        (snapshot?.plan?.exercises ?? []).compactMap { $0.image_url }.first.flatMap(URL.init(string:))
    }

    /// La sesión de hoy: miniaturas, la foto grande del primer ejercicio (la portada de la tarjeta y
    /// la primera del entreno) y su clip. Nunca bloquea: la tarjeta ya se pinta mientras tanto.
    private func prefetchToday() {
        guard let plan = snapshot?.plan, plan.isGym else { return }
        let exercises = plan.exercises ?? []
        let loops = ExerciseLoops.shared
        MediaPrefetch.today(photos: exercises.compactMap { (loops.images[$0.name] ?? $0.image_url).flatMap(URL.init(string:)) },
                            hero: todayCover,
                            videos: exercises.compactMap { loops.video($0.name, plan: $0.video_url) })
    }

    // MARK: Hoja de la sesión

    @ViewBuilder private func sheetView(_ request: SheetRequest) -> some View {
        let content = TodaySessionSheet(plan: request.plan, completed: request.done, result: nil,
                                        resumable: !request.done && snapshot?.resumable == true && request.plan?.day == snapshot?.plan?.day,
                                        eyebrow: request.title,
                                        onStart: startToday,
                                        onActivityDone: markActivityDone,
                                        onProgress: openProgress,
                                        onClose: closeSheet)
        #if os(iOS)
        content
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(Palette.background)
            .presentationCornerRadius(Radius.hero)
        #else
        content.frame(minWidth: 470, minHeight: 620)
        #endif
    }

    /// Abre la hoja de una sesión del día elegido: sus ejercicios y su acción, o lo registrado si está hecha.
    private func openSheet(_ plan: DayPlan?, done: Bool, doneOn: String?) {
        // Una sesión ya hecha no abre nada (la hoja «Sesión completada» no aportaba): el día ya lo
        // dice la tarjeta y el detalle está en Progreso.
        guard snapshot != nil, !done else { return }
        Haptics.tap()
        let day = selectedDay
        let doneDay = doneOn.flatMap { key in weekDays.first { $0.key == key } } ?? day
        sheetPlan = plan
        sheetDone = done
        sheetTitle = done ? "Completado \(dayPhrase(doneDay))" : "\(plan?.isGym == false ? "Actividad" : "Sesión") \(ofDay(day))"
        sheetRequest = SheetRequest(plan: plan, done: done, title: sheetTitle)
    }

    private func closeSheet() { sheetOpen = false }

    /// El aviso lo recoge Inicio: abre (o reanuda) el entreno de la hoja sin pasar por Entrenar.
    private func startToday() {
        Haptics.tap()
        // Se avisa al cerrarse la hoja (onDismiss), sin esperas fijas: el entreno se abre en cuanto se puede.
        startAfterDismiss = true
        sheetOpen = false
    }

    private func startRoutine(_ day: DayPlan) async {
        guard day.isGym else { return }
        guard let id = session.userId, let idString = session.userIdString else { return }
        if let draft = ActiveWorkout.restore(userId: idString), draft.day.day == day.day {
            Haptics.tap()
            activeWorkout = ActiveWorkout(draft: draft)
            return
        }
        guard !(day.exercises ?? []).isEmpty else { return }
        Haptics.tap()
        let previous = await TrainingRepo.previousSets(userId: id, exercises: (day.exercises ?? []).map(\.name))
        let workout = ActiveWorkout(userId: idString, day: day, previous: previous)
        workout.previous = previous
        workout.previousRpe = await TrainingRepo.previousRpe(userId: id, exercises: (day.exercises ?? []).map(\.name))
        struct Pref: Decodable { let original_exercise_name: String; let preferred_exercise_name: String? }
        let prefs: [Pref] = (try? await Backend.client.from("exercise_user_preferences").select("original_exercise_name, preferred_exercise_name")
            .eq("user_id", value: id).execute().value) ?? []
        for p in prefs { if let r = p.preferred_exercise_name, (day.exercises ?? []).contains(where: { $0.name == p.original_exercise_name }) { workout.swaps[p.original_exercise_name] = r } }
        workout.draft.currentExercise = 0
        workout.openExercises = [0]
        activeWorkout = workout
    }

    /// «Entreno vacío» del «+» (como en Hevy y en la web): se eligen los ejercicios y se empieza, sin
    /// rutina. Con un entreno a medias se continúa ese: empezar otro borraría sus series.
    private func startEmpty() {
        if let id = session.userIdString, let draft = ActiveWorkout.restore(userId: id) {
            activeWorkout = ActiveWorkout(draft: draft)
        } else {
            let day = DayNames.today
            let plans = snapshot?.scheduled ?? model.days
            if RoutineOrder.isScheduledRestDay(plans, day: day) {
                let tomorrow = RoutineOrder.nextDay(after: day)
                let tomorrowSession = tomorrow.flatMap { key in
                    plans.first {
                        $0.day == key && ($0.type == "actividad" || ($0.type == "gimnasio" && !($0.exercises ?? []).isEmpty))
                    }
                }
                restDayWarning = ScheduledRestWarningRequest(
                    day: day,
                    completedToday: snapshot?.completedToday ?? false,
                    nextSession: snapshot?.plan,
                    tomorrowSession: tomorrowSession
                )
            } else {
                pickingEmpty = true
            }
        }
    }

    /// Entreno vacío: sesión de hoy solo con los ejercicios elegidos (igual que «Entreno vacío» en
    /// la web, `routine_name` «Entrenamiento libre»). Se registra como cualquier entreno.
    private func startEmptyWorkout(_ exercises: [GymExercise]) async {
        guard !exercises.isEmpty, let id = session.userId, let idString = session.userIdString else { return }
        let day = DayPlan(day: DayNames.today, type: "gimnasio", routine_name: "Entrenamiento libre", muscle_focus: "", exercises: exercises)
        let previous = await TrainingRepo.previousSets(userId: id, exercises: exercises.map(\.name))
        let workout = ActiveWorkout(userId: idString, day: day, previous: previous)
        workout.previous = previous
        workout.previousRpe = await TrainingRepo.previousRpe(userId: id, exercises: exercises.map(\.name))
        workout.draft.currentExercise = 0
        workout.openExercises = [0]
        // La hoja del selector se cierra antes de abrir el entreno a pantalla completa.
        try? await Task.sleep(for: .milliseconds(350))
        activeWorkout = workout
    }

    /// Actividad de la hoja: se marca como hecha hoy y la propia hoja pasa a mostrar el estado hecho.
    private func markActivityDone() {
        guard let id = session.userId, let plan = sheetPlan else { return }
        Haptics.success()
        Task {
            try? await TrainingRepo.complete(userId: id, day: plan.day, date: LocalDate.string(), rpe: nil)
            await load()
            sheetDone = true
            sheetTitle = "Completado hoy"
        }
    }

    private func openProgress() {
        Haptics.tap()
        sheetOpen = false
        onNavigate(.progress)
    }

    // MARK: Celebración

    /// Confeti de un solo uso al completar el día: como máximo una vez por usuario y día, para
    /// que no se repita al cambiar de pestaña ni al volver a abrir la app. Con «Reducir
    /// movimiento» no se lanza y VoiceOver recibe el premio como anuncio de texto.
    private func celebrateIfNeeded() {
        let key = "celebrated-\(session.userIdString ?? "anon")-\(LocalDate.string())"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        A11y.announce("Sesión completada. ¡Buen trabajo!")
        guard !reduceMotion else { return }
        Haptics.tap()
        confettiStart = Date()
        withAnimation(.easeOut(duration: 0.2)) { celebrating = true }
        Task {
            try? await Task.sleep(for: .seconds(2.6))
            withAnimation(.easeOut(duration: 0.35)) { celebrating = false }
        }
    }

    /// Semana completa, en una frase (como la web).
    private func weekDoneLine(_ count: Int) -> String {
        count == 1 ? "Has hecho tu sesión de esta semana." : "Has hecho tus \(count) sesiones de esta semana."
    }

    // MARK: Datos

    private func load() async {
        guard let id = session.userId else { return }
        // Lo de la última visita ya se pinta desde `TodayCache` (memoria o disco); la red lo sustituye sin parpadeo.
        // Plan (sesiones y días hechos), perfil, nutrición y resultado de hoy, todo a la vez.
        async let planLoad: Void = model.load(userId: id)
        async let name = fetchFirstName(userId: id)
        async let kcal = fetchCalories(userId: id)
        async let streakDays = fetchTrainedDays(userId: id)
        let (firstName, nutrition) = await (name, kcal)
        await planLoad
        // La racha con el historial de un año más lo hecho esta semana (sale aunque Progreso no se haya abierto).
        let fetched = await streakDays
        var days = fetched ?? []
        days.formUnion(model.completions.map { $0.date })
        if let uid = session.userIdString {
            let info = StreakInfo.compute(days: days)
            if fetched != nil || info.weeks > streak.weeks { streak = info; StreakStore.save(info, userId: uid) }
        }
        // Un único estado (y a la caché) al terminar la fase: sin redibujados en cadena.
        var snap = makeSnapshot(firstName: firstName, calories: nutrition.kcal)
        snap.macros = nutrition.macros
        snap.mealCount = nutrition.meals
        todayState = snap
        TodayCache.shared.save(snap, userId: id)
        Snapshots.save(snap, Self.cacheKey(id))
        Snapshots.save(snap, Self.latestKey(id))
        // Sin historial fiable (sin red) se dejan los avisos que ya hubiera.
        let next = snap.plan ?? snap.scheduled.first
        if let uid = session.userIdString {
            appointment = NextSession.load(userId: uid)
            // La cita de hoy ya está cumplida.
            if snap.completedToday, let date = appointment, Calendar.current.isDateInToday(date) {
                NextSession.clear(userId: uid)
                appointment = nil
            }
            HabitWidget.save(streak: streak, session: next?.title.components(separatedBy: " · ").first, appointment: appointment)
            if fetched != nil {
                let stats = HabitRules.Stats(sessions: days.count, longestStreak: HabitRules.longestStreak(days: days))
                newAchievement = AchievementStore.takeNew(HabitRules.unlocked(stats), userId: uid).last ?? newAchievement
            }
        }
        if fetched != nil {
            await HabitReminders.reschedule(userId: id, next: next, trained: days, streak: streak, appointment: appointment)
        }
    }

    private func makeSnapshot(firstName: String, calories: Int?) -> TodaySnapshot {
        Self.buildSnapshot(days: model.days, completions: model.completions, planFailed: model.error != nil,
                           draftDay: session.userIdString.flatMap { ActiveWorkout.restore(userId: $0).flatMap(HomeView.planDraftDay) },
                           firstName: firstName, calories: calories)
    }

    #if DEBUG
    /// Vista previa para el simulador: datos de muestra, sin red ni cuenta.
    static func mockSnapshot() -> TodaySnapshot {
        let day1 = DayPlan(day: "Lunes", type: "gimnasio", sport: nil, intensity: nil, duration: nil,
                          routine_name: "Full Body B",
                          muscle_focus: "Hombros, piernas, glúteos, isquiotibiales y core",
                          custom: nil, exercises: [
                            GymExercise(exercise_id: "1", name: "Press militar con barra de pie estricto", series: 4, reps: "4-6", weight: "40", rest: "180s", image_url: BrandPhotos.string(.gym), muscle_group: "Hombros"),
                            GymExercise(exercise_id: "2", name: "Sentadilla con barra", series: 4, reps: "6", weight: "60", rest: "180s", muscle_group: "Piernas"),
                            GymExercise(exercise_id: "3", name: "Remo con barra", series: 3, reps: "10", weight: "50", rest: "90s", muscle_group: "Espalda"),
                          ])
        let day2 = DayPlan(day: "Miércoles", type: "gimnasio", sport: nil, intensity: nil, duration: nil,
                          routine_name: "Upper Push",
                          muscle_focus: "Pecho, hombros y tríceps",
                          custom: nil, exercises: [
                            GymExercise(exercise_id: "4", name: "Press banca", series: 4, reps: "6-8", weight: "70", rest: "180s", muscle_group: "Pecho"),
                            GymExercise(exercise_id: "5", name: "Press inclinado", series: 3, reps: "8-10", weight: "50", rest: "120s", muscle_group: "Pecho"),
                            GymExercise(exercise_id: "6", name: "Elevaciones laterales", series: 3, reps: "12-15", weight: "10", rest: "60s", muscle_group: "Hombros"),
                          ])
        let day3 = DayPlan(day: "Viernes", type: "gimnasio", sport: nil, intensity: nil, duration: nil,
                          routine_name: "Lower Body",
                          muscle_focus: "Piernas y glúteos",
                          custom: nil, exercises: [
                            GymExercise(exercise_id: "7", name: "Peso muerto", series: 4, reps: "5", weight: "100", rest: "240s", muscle_group: "Piernas"),
                            GymExercise(exercise_id: "8", name: "Prensa", series: 3, reps: "10", weight: "120", rest: "120s", muscle_group: "Piernas"),
                          ])
        let scheduled = [day1, day2, day3]
        let completions: [(day: String, date: String)] = []
        return buildSnapshot(days: scheduled, completions: completions, planFailed: false,
                             draftDay: nil, firstName: "Nico", calories: 2100)
    }
    #endif

    static func buildSnapshot(days: [DayPlan], completions: [(day: String, date: String)], planFailed: Bool,
                                          draftDay: String?, firstName: String, calories: Int?) -> TodaySnapshot {
        // La rutina en orden (sin sesiones vacías) y la siguiente que falta esta semana, sea el día que sea.
        let scheduled = RoutineOrder.sessions(days).filter { $0.type == "actividad" || !($0.exercises ?? []).isEmpty }
        let done = RoutineOrder.doneThisWeek(completions)
        let plan = RoutineOrder.nextPending(scheduled, done: done)
        let completed = completions.contains { $0.date == LocalDate.string() }
        let doneDays = Array(done)
        // Días de esta semana con algo hecho (el punto de la tira) y qué sesión se hizo cada día (la
        // tarjeta de un día pasado), como `trainedDates` y `doneByDate` en la web.
        let weekStart = RoutineOrder.weekStart
        let week = completions.filter { $0.date >= weekStart }
        let trainedDates = Array(Set(week.map(\.date))).sorted()
        let doneByDate = Dictionary(grouping: week, by: \.date).mapValues { rows in rows.map(\.day) }
        return TodaySnapshot(plan: plan,
                             scheduled: scheduled,
                             completedToday: completed,
                             doneDays: doneDays,
                             resumable: plan != nil && draftDay == plan?.day,
                             firstName: firstName,
                             calories: calories,
                             noPlan: !planFailed && days.isEmpty,
                             trainedDates: trainedDates,
                             doneByDate: doneByDate)
    }

    /// Clave de la copia en disco: por usuario y día (lo de hoy caduca al cambiar el día).
    static func cacheKey(_ id: UUID) -> String {
        "home|\(id.uuidString.lowercased())|\(LocalDate.string())"
    }

    /// Última copia, sin fecha: la primera apertura de cada día pinta el nombre y la nutrición al instante.
    static func latestKey(_ id: UUID) -> String { "home|\(id.uuidString.lowercased())|latest" }

    /// Días con algún entreno en el último año (una fila por ejercicio; nos quedamos con la fecha).
    private func fetchTrainedDays(userId: UUID) async -> Set<String>? {
        struct L: Decodable { let logged_at: String? }
        let since = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-370 * 86_400))
        guard let rows: [L] = try? await Backend.client.from("workout_logs").select("logged_at")
            .eq("user_id", value: userId).gte("logged_at", value: since).limit(5000).execute().value else { return nil }
        return Set(rows.compactMap { $0.logged_at.map { String($0.prefix(10)) } })
    }

    private func fetchFirstName(userId: UUID) async -> String {
        struct P: Decodable { let name: String? }
        guard let p: P = try? await Backend.client.from("profiles").select("name").eq("user_id", value: userId).single().execute().value else {
            return snapshot?.firstName ?? ""
        }
        return (p.name ?? "").components(separatedBy: " ").first ?? ""
    }

    private func fetchCalories(userId: UUID) async -> (kcal: Int?, macros: MacroSum?, meals: Int) {
        struct M: Decodable { let calories: Double?; let protein: Double?; let carbs: Double?; let fats: Double? }
        struct N: Decodable { let macros_json: M?; let meals_json: [Meal]? ; struct Meal: Decodable { let name: String? } }
        // La estimación sale a la vez que el plan (antes iba detrás): sin Plus no hay que esperar dos viajes.
        async let estimate = MacroEstimate.load(userId: userId)
        let rows: [N] = (try? await Backend.client.from("nutrition_plan").select("macros_json, meals_json").eq("user_id", value: userId).limit(1).execute().value) ?? []
        guard let m = rows.first?.macros_json, m.protein != nil || m.calories != nil else {
            // Sin Plus no se puede leer el plan: los macros se estiman con el onboarding (siempre gratis).
            if let e = await estimate { return (Int(e.kcal), MacroSum(p: e.p, c: e.c, f: e.f), 0) }
            return (snapshot?.calories, snapshot?.macros, snapshot?.mealCount ?? 0)
        }
        let kcal = Int(NutritionMath.kcal(calories: m.calories, energy: (m.protein ?? 0) * 4 + (m.carbs ?? 0) * 4 + (m.fats ?? 0) * 9).rounded())
        let macros = m.protein.map { MacroSum(p: $0, c: m.carbs ?? 0, f: m.fats ?? 0) }
        return (kcal, macros, rows.first?.meals_json?.count ?? 0)
    }

}

/// Extensiones de Hoy de la referencia principal: carga marcas y último escáner del propio usuario.
private struct HomeDashboardExtras: View {
    private struct Record: Decodable, Identifiable {
        let exercise_name: String
        let exercise_id: String?
        let weight: Double
        let reps: Int
        let estimated_1rm: Double?
        var id: String { "\(exercise_id ?? exercise_name)-\(weight)-\(reps)" }
    }
    private struct Scan: Decodable {
        let taken_at: String
        let physique: Double?
    }

    let userId: UUID?
    let weekDone: Int
    let weekTotal: Int
    let calorieTarget: Int?
    let mealsDone: Int
    let mealCount: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let onWeek: () -> Void
    let onRecords: () -> Void
    let onScan: () -> Void
    let onNutrition: () -> Void
    @State private var records: [Record] = []
    @State private var plusOpen = false
    @State private var hasLoadedRecords = false
    @State private var recordsFailed = false
    @State private var latestScan: Scan?
    @State private var hasLoadedScan = false
    @State private var scanFailed = false

    private var bestRecords: [Record] {
        var seen = Set<String>()
        return records.filter { seen.insert($0.exercise_id ?? $0.exercise_name.lowercased()).inserted }.prefix(3).map { $0 }
    }

    private var scanLabel: String? {
        guard let value = latestScan?.taken_at else { return nil }
        let date = ISO8601DateFormatter().date(from: value) ?? DateFormatter.ymd.date(from: String(value.prefix(10)))
        guard let date else { return nil }
        let days = max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: date), to: Calendar.current.startOfDay(for: Date())).day ?? 0)
        if days == 0 { return "Hoy" }
        if days == 1 { return "Ayer" }
        return "Hace \(days) días"
    }

    private var scanDescription: String {
        guard let scanLabel else { return "Aún no has hecho tu primer escáner" }
        // La nota de físico es sobre 10 (7,2/10), no un porcentaje: antes salía «7 % físico».
        if let physique = latestScan?.physique { return "Físico \(NumberText.decimal(physique, digits: 1))/10 · \(scanLabel)" }
        return scanLabel
    }

    var body: some View {
        // Con letra de accesibilidad, las dos tarjetas de arriba van una debajo de otra.
        let topCards = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        VStack(alignment: .leading, spacing: 14) {
            // Nutrición a la vista, justo bajo la sesión del día: con Plus, tus comidas de hoy; sin Plus,
            // lo que desbloquea (Plus no queda escondido en un acceso rápido).
            // Tres cifras de un vistazo, mismo tamaño (como el resumen de Fitness o Symmetry).
            topCards {
                if hasPlus {
                    glanceTile(icon: "fork.knife", value: mealCount > 0 ? "\(mealsDone)/\(mealCount)" : "—", label: "Comidas",
                               progress: mealCount > 0 ? Double(mealsDone) / Double(mealCount) : nil) { Haptics.selection(); onNutrition() }
                } else {
                    glanceTile(icon: "fork.knife", value: "Plus", label: "Comidas", detail: "7 días gratis", highlighted: true) {
                        Haptics.tap(); plusOpen = true
                    }
                }
                glanceTile(icon: "chart.bar.fill", value: weekTotal > 0 ? "\(weekDone)/\(weekTotal)" : "—", label: "Semana",
                           progress: weekTotal > 0 ? Double(weekDone) / Double(weekTotal) : nil, action: onWeek)
                glanceTile(icon: "viewfinder",
                           value: latestScan?.physique.map { NumberText.decimal($0, digits: 1) } ?? (hasLoadedScan ? "—" : "…"),
                           label: "Físico", detail: scanFailed ? "Sin conexión" : (scanLabel ?? "Escanéate"), action: onScan)
            }

            // Sin marcas todavía, la sección no ocupa sitio (menos ruido en Hoy): aparece con la primera.
            if !(hasLoadedRecords && !recordsFailed && bestRecords.isEmpty) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Mejores marcas").font(.apHeadline).foregroundStyle(Palette.foreground)
                    Spacer()
                    Button(action: onRecords) { HStack(spacing: 3) { Text("Ver todas"); Image(systemName: "chevron.right") }.font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted) }
                        .buttonStyle(.plain)
                }
                VStack(spacing: 0) {
                    if !hasLoadedRecords {
                        Text("Cargando tus marcas…").font(.apFootnote).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading).padding(16)
                    } else if recordsFailed {
                        Text("No se pudieron cargar tus marcas.").font(.apFootnote).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading).padding(16)
                    } else if bestRecords.isEmpty {
                        Button(action: onRecords) { Label(userId == nil ? "Inicia sesión para consultar tus marcas." : "Registra tus entrenos para ver aquí tus mejores marcas.", systemImage: "trophy").font(.apFootnote).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, minHeight: 58, alignment: .leading).padding(.horizontal, 16) }
                            .buttonStyle(.plain)
                    } else {
                        ForEach(Array(bestRecords.enumerated()), id: \.element.id) { index, record in
                            Button(action: onRecords) {
                                HStack(spacing: 10) {
                                    Image(systemName: "trophy").font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.gold)
                                    Text(record.exercise_name).font(.apSubhead).foregroundStyle(Palette.foreground).lineLimit(1)
                                    Spacer(minLength: 4)
                                    Text("\(Progression.kgText(record.weight)) kg × \(record.reps)").font(.apSubhead.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.foreground)
                                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted)
                                }.padding(.horizontal, 15).frame(minHeight: 52)
                            }.buttonStyle(.plain)
                            if index < bestRecords.count - 1 { Divider().overlay(Palette.separator.opacity(0.35)).padding(.leading, 42) }
                        }
                    }
                }.surface(Radius.card)
            }
            }

        }
        .task(id: userId) { await load() }
        .sheet(isPresented: $plusOpen) { PlusView() }
    }

    /// Cifra compacta: icono, número grande y etiqueta. Sin Plus, la de comidas lleva un leve tono dorado.
    private func glanceTile(icon: String, value: String, label: String, detail: String? = nil, progress: Double? = nil,
                            highlighted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.gold)
                Spacer(minLength: 10)
                Text(value).font(.figure(size: 24)).monospacedDigit()
                    .foregroundStyle(highlighted ? Palette.gold : Palette.foreground).lineLimit(1).minimumScaleFactor(0.7)
                Text(label).font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.foreground).lineLimit(1)
                Group {
                    if let progress {
                        ProgressView(value: min(1, max(0, progress))).tint(Palette.gold).padding(.top, 6)
                    } else {
                        Text(detail ?? " ").font(.apCaption).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
            .padding(12)
            .background {
                if highlighted {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .fill(LinearGradient(colors: [Palette.gold.opacity(0.2), Palette.gold.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                }
            }
            .surface(Radius.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressableCard(scale: 0.97))
        .accessibilityElement(children: .combine)
    }

    /// Con comidas, el servidor ya confirmó Plus (la RLS solo las deja leer con Plus); si no, lo último que
    /// recordó Nutrición para este usuario.
    private var hasPlus: Bool {
        if mealCount > 0 { return true }
        guard let userId else { return false }
        return UserDefaults.standard.bool(forKey: "nutrition-access.\(userId.uuidString.lowercased())")
    }

    /// Una sola fila, como las tarjetas de Symmetry: con Plus, el anillo de hoy; sin Plus, la invitación a probarlo.
    @ViewBuilder private var nutritionBlock: some View {
        if hasPlus { plusNutritionCard } else { freeNutritionCard }
    }

    /// Plus: anillo de comidas hechas, objetivo del día y a un toque de Nutrición.
    private var plusNutritionCard: some View {
        let progress = mealCount > 0 ? Double(mealsDone) / Double(mealCount) : 0
        return Button { Haptics.selection(); onNutrition() } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Palette.secondary, lineWidth: 5)
                    Circle().trim(from: 0, to: progress).stroke(Palette.gold, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: "fork.knife").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.gold)
                }
                .frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Comidas de hoy").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
                    Text(nutritionDetail).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(Radius.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressableCard(scale: 0.98))
        .accessibilityLabel("Comidas de hoy, \(mealsDone) de \(mealCount) hechas")
    }

    /// Sin Plus: una fila dorada que abre la pantalla de Plus (nunca un enlace externo).
    private var freeNutritionCard: some View {
        Button { Haptics.tap(); plusOpen = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "fork.knife").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.onGold)
                    .frame(width: 46, height: 46)
                    .background(Palette.gold, in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text("Comidas para ti").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground).lineLimit(1)
                    Text("Plus · 7 días gratis").font(.apFootnote.weight(.medium)).foregroundStyle(Palette.gold).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text("Probar").font(.apFootnote.weight(.bold)).foregroundStyle(Palette.onGold)
                    .padding(.horizontal, 14).frame(height: 32)
                    .background(Palette.gold, in: Capsule())
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.gold.opacity(0.18), Palette.gold.opacity(0.04)], startPoint: .leading, endPoint: .trailing))
            }
            .surface(Radius.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressableCard(scale: 0.98))
        .accessibilityLabel("Comidas para ti, incluido en Plus. Probar Plus 7 días gratis")
    }

    private static let examples: [(String, String, String)] = [
        ("Desayuno", "Avena con yogur griego y arándanos", "580"),
        ("Comida", "Pollo a la plancha con arroz y verduras", "720"),
        ("Cena", "Salmón al horno con patata", "640"),
    ]

    private var nutritionDetail: String {
        let target = calorieTarget.map { "\(NumberText.grouped(Double($0))) kcal" }
        if mealCount > 0 { return "\(mealsDone)/\(mealCount) comidas" + (target.map { " · \($0)" } ?? "") }
        return target ?? "Diario y objetivos"
    }

    private func quickLink(_ title: String, detail: String, icon: String, progress: Double? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 18, weight: .medium)).foregroundStyle(Palette.gold)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
                    Text(detail).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                    if let progress { ProgressView(value: min(1, max(0, progress))).tint(Palette.gold).padding(.top, 2) }
                }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, minHeight: 64, alignment: .leading).padding(.horizontal, 13).surface(Radius.card)
        }.buttonStyle(.plain)
    }

    @MainActor private func load() async {
        records = []; latestScan = nil; hasLoadedRecords = false; hasLoadedScan = false; recordsFailed = false; scanFailed = false
        guard let userId else { hasLoadedRecords = true; hasLoadedScan = true; return }
        async let recordResult = fetchRecords(userId)
        async let scanResult = fetchScan(userId)
        let (recordRows, recordError) = await recordResult
        let (scanRows, scanError) = await scanResult
        records = recordRows
        latestScan = scanRows.first
        recordsFailed = recordError
        scanFailed = scanError
        hasLoadedRecords = true
        hasLoadedScan = true
    }

    private func fetchRecords(_ userId: UUID) async -> ([Record], Bool) {
        do {
            let rows: [Record] = try await Backend.client.from("personal_records")
                .select("exercise_name, weight, reps, estimated_1rm")
                .eq("user_id", value: userId).order("estimated_1rm", ascending: false).limit(30).execute().value
            return (rows, false)
        } catch { return ([], true) }
    }

    private func fetchScan(_ userId: UUID) async -> ([Scan], Bool) {
        do {
            let rows: [Scan] = try await Backend.client.from("scan_history")
                .select("taken_at, physique").eq("user_id", value: userId)
                .order("taken_at", ascending: false).limit(1).execute().value
            return (rows, false)
        } catch { return ([], true) }
    }
}

// MARK: - Estado y caché de «hoy»


// MARK: - Racha (estilo Duolingo)

/// La llama de la cabecera de Hoy: encendida y dorada si esta semana ya cuenta; apagada (gris) si la racha
/// está en peligro o aún no hay; con el número de semanas al lado.
struct StreakFlameButton: View {
    let info: StreakInfo
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text("🔥").font(.system(size: 18))
                    .grayscale(info.trainedThisWeek ? 0 : 1).opacity(info.trainedThisWeek ? 1 : 0.55)
                    .scaleEffect(info.atRisk && pulse ? 1.12 : 1)
                Text("\(info.weeks)").font(.figure(size: 20)).monospacedDigit()
                    .foregroundStyle(info.trainedThisWeek ? Palette.gold : Palette.foreground)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 10).frame(height: 36)
            .background(Palette.card, in: Capsule())
            .overlay(Capsule().stroke(info.atRisk ? Color.orange.opacity(0.55) : Palette.foreground.opacity(0.08), lineWidth: 1))
            .frame(minHeight: 44)
        }
        .buttonStyle(.pressableCard(scale: 0.94))
        .onAppear {
            guard info.atRisk, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        }
        .accessibilityLabel(info.atRisk ? "Racha de \(info.weeks) semanas en peligro: entrena esta semana"
                                        : "Racha de \(info.weeks) \(info.weeks == 1 ? "semana" : "semanas")")
    }
}

/// Hoja de la racha: la llama grande, las semanas seguidas, la semana con un fuego por cada día entrenado y
/// el próximo hito. El mensaje cambia según si la racha ya está a salvo, en peligro o por empezar.
struct StreakSheet: View {
    let info: StreakInfo
    let days: [(letter: String, done: Bool, today: Bool)]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow = false

    private var message: (title: String, body: String) {
        if info.weeks == 0 { return ("Enciende tu racha", "Entrena esta semana y empieza a sumar semanas seguidas.") }
        if info.atRisk, info.freezeAvailable { return ("Aún no has entrenado esta semana", "Un solo entreno basta. Si no puedes, el comodín de este mes salva tu racha.") }
        if info.atRisk { return ("Tu racha está en peligro", "Ya has usado el comodín de este mes. Entrena antes de que acabe el domingo.") }
        return ("¡Racha a salvo esta semana!", "Vuelve la semana que viene para llegar a \(info.weeks + 1).")
    }

    var body: some View {
        VStack(spacing: 18) {
            // Como Duolingo: el número enorme y la llama al lado, sin nada cortado arriba.
            HStack(alignment: .center, spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(info.weeks)").font(.figure(size: 88)).monospacedDigit()
                        .foregroundStyle(info.trainedThisWeek ? Palette.gold : Palette.foreground)
                    Text(info.weeks == 1 ? "semana seguida" : "semanas seguidas")
                        .font(.apHeadline).foregroundStyle(info.trainedThisWeek ? Palette.gold : Palette.muted)
                }
                Spacer(minLength: 0)
                Text("🔥").font(.system(size: 86))
                    .grayscale(info.trainedThisWeek ? 0 : 1).opacity(info.trainedThisWeek ? 1 : 0.45)
                    .scaleEffect(glow ? 1.06 : 0.97)
                    .shadow(color: Color.orange.opacity(info.trainedThisWeek ? (glow ? 0.55 : 0.25) : 0), radius: 24)
            }
            .padding(.top, 28)
            .onAppear {
                Haptics.success()
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { glow = true }
            }

            HStack(spacing: 6) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    VStack(spacing: 6) {
                        Text(day.letter).font(.caption.weight(.semibold)).foregroundStyle(day.today ? Palette.gold : Palette.muted)
                        ZStack {
                            Circle().fill(day.done ? Palette.gold.opacity(0.18) : Palette.secondary)
                            if day.done { Text("🔥").font(.system(size: 17)) }
                        }
                        .frame(width: 36, height: 36)
                        .overlay(Circle().stroke(day.today ? Palette.gold : .clear, lineWidth: 1.5))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(14)
            .surface(Radius.card)

            VStack(alignment: .leading, spacing: 8) {
                Text(message.title).font(.apHeadline).foregroundStyle(info.atRisk ? Color.orange : Palette.foreground)
                Text(message.body).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("Próximo hito").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
                    Spacer()
                    Text("\(info.nextMilestone) semanas").font(.apFootnote.weight(.bold).monospacedDigit()).foregroundStyle(Palette.gold)
                }
                .padding(.top, 4)
                ProgressView(value: Double(info.weeks), total: Double(info.nextMilestone)).tint(Palette.gold)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(Radius.card)

            Button(info.trainedThisWeek ? "Seguir así" : "Vamos a entrenar") { Haptics.tap(); dismiss() }
                .buttonStyle(.pill)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.background.ignoresSafeArea())
    }
}
