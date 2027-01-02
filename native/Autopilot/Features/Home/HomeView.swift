import SwiftUI
import Supabase

/// Hoy (igual que `HomeOverview.tsx`): el saludo, la semana en píldoras que se tocan y cambian la
/// tarjeta, la tarjeta del día elegido (su sesión del plan, el descanso o lo hecho) y las tres cifras del
/// día. Entrenar, «Entrenar sin rutina», «Nueva rutina», «Mis rutinas» y «Editar mi semana» se abren desde el «+»
/// de la cabecera (`HomeQuickMenu`) y desde «Ver plan».
struct HomeView: View {
    /// Menú de la app (macOS): «Empezar entreno de hoy» cambia a Inicio y abre el entreno aquí.
    static var pendingStartToday = false
    @EnvironmentObject private var session: SessionModel
    @EnvironmentObject private var accounts: AccountStore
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
    /// El día que se está enseñando como hoy: si cambia con la app abierta, se vuelve a hoy (`shownDay` en la web).
    @State private var shownDay = LocalDate.string()
    @Environment(\.scenePhase) private var scenePhase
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
    /// Editor de la rutina («Editar mi semana» en el «+») y selector del entreno vacío.
    @State private var planEditorOpen = false
    @State private var pickingEmpty = false
    @State private var restDayWarning: ScheduledRestWarningRequest?
    /// «Nueva rutina» en el «+»: crea una rutina propia (también sin plan todavía).
    @State private var newRoutineOpen = false
    /// Confeti de «día completado»: se enciende una sola vez al día (ver `celebrateIfNeeded`).
    @State private var celebrating = false
    /// Racha semanal (estilo Duolingo): la llama de la cabecera y su hoja.
    @State private var streak = StreakInfo()
    /// Días que cuentan para la racha (entrenos registrados y sesiones marcadas).
    @State private var streakDays: Set<String> = []
    @Namespace private var coverZoom
    @State private var streakOpen = false
    /// Próximo entreno elegido al terminar el anterior, y logro recién conseguido.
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
    private var cardHeight: CGFloat { wideLayout ? 380 : 270 }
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
                    title: "¿Descartar este entreno?", message: "Perderás las series que has anotado.",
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

    private var greeting: String {
        let name = snapshot?.firstName.trimmingCharacters(in: .whitespaces) ?? ""
        return name.isEmpty ? timeGreeting : "\(timeGreeting), \(name)"
    }

    /// Cabecera de Hoy: saludo con el nombre si lo tenemos, racha si existe, título de pantalla.
    private var greetingHeader: some View {
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: 8) {
                Text(greeting)
                    .font(.apSubhead.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .transition(.opacity)
                    .animation(.easeOut(duration: 0.3), value: greeting)
            }
            Text("Hoy")
                .font(.largeTitle.bold())
                .foregroundStyle(Palette.foreground)
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Cabecera con saludo y racha.
    private var headerRow: some View {
        HStack(alignment: .top) {
            greetingHeader
            Spacer(minLength: 12)
            StreakFlameButton(info: streak) { Haptics.selection(); streakOpen = true }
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

    /// La semana: anillo en lo entrenado, un punto en lo que falta y el día elegido sobre su ficha. Cada día se toca y
    /// cambia la tarjeta.
    private var weekStrip: some View {
        let trained = Set(snapshot?.trainedDates ?? [])
        let selected = selectedDay
        let pending = Set((snapshot?.scheduled ?? []).map(\.day)).subtracting(snapshot?.doneDays ?? [])
        // Con letra de accesibilidad los siete días se envuelven en filas en vez de encogerse.
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(FlowRow(spacing: 4)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            ForEach(weekDays, id: \.key) { day in
                let done = trained.contains(day.key)
                let isSelected = day.key == selected.key
                Button { select(day) } label: {
                    // Entrenado: el acento, lleno. Por hacer: un círculo suave. Elegido: la ficha con relieve.
                    let planned = pending.contains(day.planKey)
                    VStack(spacing: 7) {
                        Text(day.letter).font(.apCaption.weight(.semibold)).foregroundStyle(isSelected ? Palette.foreground : Palette.muted)
                        Text("\(day.day)").font(.apCallout.weight(.bold).monospacedDigit())
                            .foregroundStyle(done ? Palette.onGold : planned || day.isToday || isSelected ? Palette.foreground : Palette.muted)
                            .frame(minWidth: 38, minHeight: 38)
                            .background {
                                if done { Circle().fill(Palette.brandGold) }
                                else if planned { Circle().fill(Palette.foreground.opacity(0.10)) }
                            }
                            .overlay { if day.isToday, !done { Circle().strokeBorder(Palette.brandGold, lineWidth: 2) } }
                    }
                    .padding(.vertical, 8)
                    // El día elegido no crece con la pantalla (Mac, iPad): máximo 60 pt, centrado en su hueco.
                    .frame(maxWidth: 60, minHeight: 50)
                    .background {
                        if isSelected { SurfaceBackground(shape: RoundedRectangle(cornerRadius: Radius.media, style: .continuous)) }
                    }
                    .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? nil : .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressableCard(scale: 0.95))
                .tourTarget(day.isToday ? "today" : nil)
                .animation(.snappy, value: isSelected)
                .accessibilityLabel("\(day.name) \(day.day)\(day.isToday ? ", hoy" : "")\(done ? ", entrenaste" : "")")
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Esta semana")
        .onReceive(TourBus.taps) { tap in
            // El recorrido: deslizar la tarjeta (en los extremos de la semana, hacia el otro lado) y volver a hoy.
            guard let i = weekDays.firstIndex(where: { $0.key == selectedDay.key }) else { return }
            switch tap {
            case "day", "day.back":
                let step = tap == "day" ? 1 : -1
                select(weekDays[weekDays.indices.contains(i + step) ? i + step : i - step])
            case "today": select(weekDays[todayIndex])
            default: break
            }
        }
    }

    /// Elegir un día desde la tira: vibración de selección, el carrusel se desliza hasta él y
    /// VoiceOver lee qué hay ese día.
    private func select(_ day: WeekDay) {
        // Mismo ritmo siempre, sea el día de al lado o el de la otra punta de la semana.
        guard day.key != selectedDay.key else { return }
        Haptics.selection()
        withAnimation(reduceMotion ? nil : .daySlide) { selectedDate = day.key }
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
                // La hiciste otro día: aquí no se dice «completado», porque ese día no la entrenaste.
                return .rest(title: "Descanso", line: "\(planned.sessionName) ya está hecha esta semana.")
            }
            return .session(planned, status: .start, doneOn: nil, detail: nil)
        }
        return .rest(title: "Descanso", line: "Recuperar también forma parte del plan.")
    }

    /// La frase es de hoy, elijas el día que elijas (`homeGreeting` en la web).
    private var greetingLine: Greeting? {
        guard let moment = todayMoment else { return nil }
        guard moment == .resume else { return .home(moment) }
        let draft = session.userIdString.flatMap { ActiveWorkout.restore(userId: $0) }
        return .home(.resume, setsLeft: draft?.logs.values.flatMap { $0 }.filter { $0.isWarmup != true && !$0.done }.count ?? 0)
    }

    /// Cómo va el día de hoy, elijas el que elijas en la tira.
    private var todayMoment: Greeting.Moment? {
        switch card(for: weekDays[todayIndex]) {
        case .loading: return nil
        case .starter: return .starter
        case .empty: return .empty
        case .rest: return .week
        case .trained: return .done
        case let .session(_, status, _, _): return status == .done ? .done : status == .resume ? .resume : .start
        }
    }

    /// «3 de 12 series»: lo hecho del entreno a medias, sin calentamientos (el `detail` de «resume» en la web).
    private var resumeDetail: String? {
        guard let id = session.userIdString, let draft = ActiveWorkout.restore(userId: id) else { return nil }
        let sets = draft.logs.values.flatMap { $0 }.filter { $0.isWarmup != true }
        guard !sets.isEmpty else { return nil }
        return "\(sets.filter(\.done).count) de \(plural(sets.count, "serie", "series"))"
    }

    /// «Ahora toca descansar.» o la semana completa, en una línea (como `nextLine` en la web).
    private func nextLine(_ s: TodaySnapshot) -> String? {
        if s.plan != nil { return "Ahora toca descansar." }
        return s.scheduled.isEmpty ? nil : weekDoneLine(s.scheduled.count)
    }

    /// Kilos, series y última vez, de los registros de ocho semanas.

    /// Lo que lee VoiceOver al cambiar de día.
    private func summary(_ card: DayCard) -> String {
        switch card {
        case .loading: "Cargando"
        case .starter: "Prepara tu rutina inicial gratis"
        case .empty: "Tu plan aún no tiene sesiones"
        case let .rest(title, _): title
        case .trained: "Sesión completada"
        case let .session(plan, status, _, _): "\(plan.sessionName)\(status == .done ? ", hecha" : "")"
        }
    }

    /// La tarjeta del día elegido. Deslizar pasa de un día a otro siguiendo el dedo, con la paginación del sistema: al
    /// desplazar, los botones no se pulsan sin querer.
    @ViewBuilder private var daySection: some View {
        let selected = selectedDay, current = card(for: selected)
        switch current {
        case .loading, .starter, .empty: dayCard(current, day: selected)
        default:
            VStack(spacing: 12) {
                dayPager(selected).tourTarget("day")
            }
        }
    }

    private func dayPager(_ selected: WeekDay) -> some View {
        let days = weekDays, edge = wideLayout ? 0 : horizontalPadding
        // Todas miden lo que la más alta de la semana (unas copias ocultas dan el alto): ninguna entra cortada ni mueve lo de debajo.
        return ZStack { ForEach(days, id: \.key) { dayStack($0).fixedSize(horizontal: false, vertical: true) } }
            .environment(\.coverMeasuring, true).hidden().accessibilityHidden(true).overlay(alignment: .top) {
            DayPager(index: selected.index, count: days.count, reduceMotion: reduceMotion) { index in
                Haptics.selection()
                selectedDate = days[index].key
            } page: { slot, shown in
                dayStack(days[shown]).modifier(ZoomSource(id: days[slot].key, ns: coverZoom))
            }
            // Las vecinas entran desde el borde de la pantalla, sin pisar lo de debajo.
            .mask { Rectangle().padding(.horizontal, -edge) }
        }
    }

    private func dayStack(_ day: WeekDay) -> some View { dayCard(card(for: day), day: day) }

    @ViewBuilder private func dayCard(_ card: DayCard, day: WeekDay) -> some View {
        let today = day.isToday, label = today ? nil : dayTitle(day)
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
            calmCard("Sin sesiones", "Edita tu rutina para añadir tus sesiones.", figure: "Press banca") {
                // El mismo botón a todo el ancho que «Empezar» en la sesión.
                Button { Haptics.tap(); planEditorOpen = true } label: {
                    Text("Editar mi semana").font(.apHeadline)
                        .foregroundStyle(Palette.onPrimary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(GoldFill(shape: PillButtonStyle.shape))
                        .contentShape(PillButtonStyle.shape)
                }
                .buttonStyle(.pressableCard(scale: 0.95))
            }
        case let .rest(title, line):
            calmCard(title, line, day: label, figure: title == "Descanso" ? Self.restFigures[day.index % Self.restFigures.count] : "Respiración 90 90") { EmptyView() }
        case let .trained(line):
            calmCard(today ? "Hoy ya has entrenado" : "Entrenaste", doneLine(line, today: today), day: label, figure: "Movilidad torácica", done: true) { EmptyView() }
        case let .session(plan, status, doneOn, detail):
            sessionCard(plan, status: status, doneOn: doneOn, detail: detail, today: today, day: label)
        }
    }

    /// Cada descanso con su figura: dos seguidos no son la misma portada (`REST_FIGURES` en la web).
    private static let restFigures = ["Paseo suave", "Respiración 90 90", "Movilidad torácica"]

    /// «1 ejercicio» / «6 ejercicios», con espacio que no se parte (`plural` en la web): la cifra nunca queda
    /// sola al final de una línea.
    private func plural(_ count: Int, _ one: String, _ many: String) -> String { "\(count)\u{00A0}\(count == 1 ? one : many)" }

    /// La portada del día (como `SessionCard` en la web).
    private func sessionCard(_ plan: DayPlan, status: SessionStatus, doneOn: String?, detail: String?, today: Bool, day: String?) -> some View {
        let name = plan.day_title ?? plan.sessionName
        // Solo informa: deslizar encima no abre nada, el entreno empieza únicamente con su botón (dueño, 29-12-2026).
        return SessionCover(name: name, line: status == .done ? doneLine("Completado.", today: today) : detail ?? plan.coverLine, day: day,
                            exercises: plan.coverFigure(in: snapshot?.scheduled ?? []), done: status == .done) {
            Button { cardAction(plan, status: status) } label: {
                Text(status == .resume ? "Continuar" : plan.isGym ? "Empezar" : "Ver actividad")
            }
            .buttonStyle(PillButtonStyle(kind: .primary, height: 50))
            .tourTarget(today ? "start" : nil)
            .accessibilityLabel("\(status == .resume ? "Continuar" : plan.isGym ? "Empezar" : "Ver la actividad") \(name)")
            // Entreno a medias: «Continuar» o «Descartar» (con popup centrado tipo Symmetry).
            .modifier(ResumeDiscard(show: status == .resume) {
                if let d = pendingDraft {
                    Haptics.selection()
                    IrreversibleConfirmCenter.shared.confirm(
                        title: "¿Descartar este entreno?", message: "Perderás las series que has anotado.",
                        confirmTitle: "Descartar"
                    ) { Haptics.warning(); discardDraft(d) }
                }
            })
        }
        .contextMenu {
            Button { openSheet(plan, done: status == .done, doneOn: doneOn) } label: { Label("Ver el detalle", systemImage: "list.bullet.rectangle") }
            Button { Haptics.selection(); editingDay = plan } label: { Label("Editar sesión", systemImage: "pencil") }
        }
    }

    /// Con lo de hoy hecho, lo próximo en la misma línea: «Completado. Lo próximo, Pull.» (`doneLine` en la web).
    private func doneLine(_ line: String, today: Bool) -> String {
        guard today, snapshot?.completedToday == true, let next = snapshot?.plan else { return line }
        return "\(line) Lo próximo, \(next.day_title ?? next.sessionName)."
    }

    /// Descanso, semana completa o entreno hecho: la misma portada, con una figura de recuperación (`CalmCard` en la web).
    private func calmCard<Action: View>(_ title: String, _ line: String, day: String? = nil, figure: String, done: Bool = false, @ViewBuilder action: () -> Action) -> some View {
        let button = action()
        return SessionCover(name: title, line: line, day: day, exercises: [figure], done: done) { button }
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

    /// Comidas marcadas hoy de las del plan; sin plan de comidas, nil (sin barra).
    private var mealsDone: (done: Int, total: Int)? {
        let total = snapshot?.mealCount ?? 0
        guard total > 0 else { return nil }
        return (min(eatenMeals.count, total), total)
    }

    /// Las comidas que ya has marcado hoy.
    private var eatenMeals: Set<String> { HabitWidget.mealsDone(session.userIdString) }

    // MARK: Pantalla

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

    /// El resumen del día: nutrición y escáner. Debajo de la portada en el iPhone y a su lado en ancho.
    private var extras: some View {
        HomeDashboardExtras(
            userId: session.userId,
            calorieTarget: snapshot?.calories,
            macros: snapshot?.macros,
            mealsDone: mealsDone?.done ?? 0,
            mealCount: snapshot?.mealCount ?? 0,
            onNutrition: { onNavigate(.nutrition) },
            onScan: { ProgressModel.shared.opensBody = true; onNavigate(.progress) }
        )
    }

    /// Todo lo de Hoy, dentro del `ScrollViewReader` de su pestaña.
    private var mainContent: some View {
        ScrollView {
            // Hoy sigue la referencia en iPhone; en iPad y Mac el resumen del día acompaña a la tarjeta.
            VStack(alignment: .leading, spacing: 20) {
                if wideLayout { headerRow }
                // «Hoy» y la fecha.
                if let greetingLine { GreetingHeader(greetingLine) }
                // La semana a la vista (como Fitness o Hevy): toca un día y la tarjeta cambia.
                weekStrip
                if wideLayout {
                    HStack(alignment: .top, spacing: 24) {
                        daySection.frame(maxWidth: .infinity, alignment: .leading)
                        extras.frame(width: 360, alignment: .topLeading)
                    }
                } else {
                    daySection
                    extras
                }
            }
            .frame(maxWidth: wideLayout ? .infinity : 680, alignment: .leading)
            .padding(.horizontal, horizontalPadding)
            .padding(.top, wideLayout ? 24 : 8)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 24)
            .tourScroll()
            .id("ap-top")
        }
        .screenBackground()
        #if os(iOS)
        .toolbar {
            if !wideLayout {
                // Cristal del sistema: la racha a la izquierda; tu foto, que abre Ajustes, la pone cada pestaña (`tabRoot`).
                ToolbarItem(placement: .topBarLeading) {
                    StreakFlameButton(info: streak) { Haptics.selection(); streakOpen = true }
                }
            }
        }
        #endif
        // El popup centrado vive en la raíz (RootView): aquí no se coloca otro o saldría duplicado.
        // La primera aparición la carga `.task`; `onAppear` solo refresca al volver a Hoy. Antes cargaban los dos a
        // la vez al abrir la app y el perfil, la nutrición y el cuestionario se pedían dos veces (13 → 10 peticiones).
        .onAppear {
            if !hasAppeared { MediaTiming.begin("Hoy") }
            if let uid = session.userIdString {
                if streak.weeks == 0 { streak = StreakStore.loadInfo(userId: uid) }
                if streakDays.isEmpty { streakDays = Set(Snapshots.load([String].self, StreakStore.daysKey(uid)) ?? []) }
            }
            guard hasAppeared else { hasAppeared = true; return }
            Task { await load() }
        }
        .refreshable { await load() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { startNewDay() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in startNewDay() }
        .task {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-previewHome") {
                todayState = Self.mockSnapshot()
                return
            }
            #endif
            // Hoy: cuenta hasta la primera foto (Instruments) y precarga la sesión de hoy por detrás,
            // primero con lo guardado y, al llegar la red, con lo nuevo. Como `todayMedia` en la web.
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
            case .myRoutines: onNavigate(.train)
            case .editPlan: planEditorOpen = true
            case .nutrition: onNavigate(.nutrition)
            }
        }
        .onChange(of: snapshot?.completedToday ?? false) { _, done in
            guard done else { return }
            // Al terminar se vuelve a hoy, aunque el entreno se abriera desde la portada de otro día.
            selectedDate = LocalDate.string()
            celebrateIfNeeded()
        }
        .sheet(item: $sheetRequest, onDismiss: {
            guard startAfterDismiss else { return }
            startAfterDismiss = false
            if let plan = sheetPlan { Task { await startRoutine(plan) } }
        }) { request in sheetView(request) }
        .keeping(streakDays)
        .sheet(isPresented: $streakOpen) {
            StreakSheet(info: streak, days: streakDays, userId: session.userId, plans: model.sessions)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $pickingEmpty) {
            ExercisePickerView(existing: []) { picked in Task { await startEmptyWorkout(picked) } }
                .presentationBackground(Palette.background)
        }
        .sheet(isPresented: $newRoutineOpen) {
            RoutineEditorView(limitReached: false, existingRoutines: session.userIdString.map { CustomRoutines.mine(userId: $0) } ?? [], problem: { days in
                session.userIdString.flatMap { CustomRoutines.twin(in: CustomRoutines.mine(userId: $0), of: days) }.map { CustomRoutines.twinMessage($0.name) + " Cambia algo para guardarla." }
            }) { name, routineDays, rid in
                guard let uid = session.userIdString else { return false }
                _ = CustomRoutines.addRoutine(userId: uid, name: name, days: routineDays, routine_id: rid)
                // Sin nada en la semana, la rutina nueva ya es tu plan (como en Entreno).
                if model.sessions.isEmpty, let rid, let userId = session.userId {
                    _ = try? await TrainingRepo.applyRoutine(userId: userId, days: CustomRoutines.sessions(userId: uid, key: rid), routineId: rid, name: name)
                }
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
            // El entreno nace de su portada y vuelve a ella; solo se minimiza con su botón.
            .modifier(ZoomDestination(id: selectedDay.key, ns: coverZoom))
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
        // Las figuras de la semana, listas antes de deslizar.
        FigureStill.preload(DayPlan.coverFigures(snapshot?.scheduled ?? []) + ["Paseo suave", "Respiración 90 90", "Movilidad torácica"])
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
        activeWorkout = await ActiveWorkout.prepared(userId: id, day: day)
    }

    /// «Entrenar sin rutina» del «+» (como en Hevy y en la web): se eligen los ejercicios y se empieza, sin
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

    /// Entrenar sin rutina: sesión de hoy solo con los ejercicios elegidos (igual que «Entrenar sin rutina» en
    /// la web, `routine_name` «Entrenamiento libre»). Se registra como cualquier entreno.
    private func startEmptyWorkout(_ exercises: [GymExercise]) async {
        guard !exercises.isEmpty, let id = session.userId else { return }
        let day = DayPlan(day: DayNames.today, type: "gimnasio", routine_name: "Entrenamiento libre", muscle_focus: "", exercises: exercises)
        activeWorkout = await ActiveWorkout.prepared(userId: id, day: day, withSwaps: false, afterSheet: true)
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

    /// Ha cambiado el día con la app abierta (o dormida): Hoy vuelve a ser hoy, no se queda en «Ayer».
    private func startNewDay() {
        let today = LocalDate.string()
        guard today != shownDay else { return }
        shownDay = today
        selectedDate = today
        Task { await load() }
    }

    private func load() async {
        guard let id = session.userId else { return }
        // Lo de la última visita ya se pinta desde `TodayCache` (memoria o disco); la red lo sustituye sin parpadeo.
        // Plan (sesiones y días hechos), perfil, nutrición y resultado de hoy, todo a la vez.
        async let planLoad: Void = model.load(userId: id)
        async let name = fetchFirstName(userId: id)
        async let kcal = fetchCalories(userId: id)
        async let trainedFetch = fetchTrainedDays(userId: id)
        let (firstName, nutrition) = await (name, kcal)
        await planLoad
        // La racha con el historial de un año más lo hecho esta semana (sale aunque Progreso no se haya abierto).
        let fetched = await trainedFetch
        var days = fetched ?? []
        days.formUnion(model.completions.map { $0.date })
        if let uid = session.userIdString {
            streakDays = days
            if fetched != nil { Snapshots.save(days.sorted(), StreakStore.daysKey(uid)); NotificationCenter.default.post(name: .habitDaysChanged, object: nil) }
            let info = StreakInfo.compute(days: days)
            if fetched != nil || info.weeks > streak.weeks { streak = info; StreakStore.save(info, userId: uid) }
        }
        // Tu nivel por músculo, al día para tus amigos sin abrir Progreso.
        let stamp = model.completions.filter { $0.date == LocalDate.string() }.map(\.day).joined(separator: ",")
        Task.detached(priority: .utility) { await MuscleRank.sync(userId: id, stamp: stamp) }
        Task { await AppLook.applyDefaultIcon() }
        // Progreso, listo antes de tocarlo.
        Task { await ProgressModel.shared.preload(userId: id) }
        // Un único estado (y a la caché) al terminar la fase: sin redibujados en cadena.
        var snap = makeSnapshot(firstName: firstName, calories: nutrition.kcal)
        snap.macros = nutrition.macros
        snap.mealCount = nutrition.meals.count
        snap.meals = nutrition.meals
        todayState = snap
        TodayCache.shared.save(snap, userId: id)
        Snapshots.save(snap, Self.cacheKey(id))
        Snapshots.save(snap, Self.latestKey(id))
        // Sin historial fiable (sin red) se dejan los avisos que ya hubiera.
        let next = snap.plan ?? snap.scheduled.first
        if session.userIdString != nil {
            #if os(iOS)
            var widget = WidgetSnapshot()
            widget.weeks = streak.weeks
            widget.name = snap.firstName
            widget.trained = Array(days.sorted().suffix(14))
            widget.planned = snap.scheduled.compactMap { DayNames.all.firstIndex(of: $0.day) }
            widget.session = next?.sessionName
            widget.line = next?.coverLine
            widget.sessionsDone = snap.doneDays?.count ?? 0
            widget.sessionsTotal = snap.scheduled.count
            let gym = next?.exercises ?? []
            let last = await TrainingRepo.previousSets(userId: id, exercises: gym.map(\.name))
            widget.exercises = gym.prefix(4).map { exercise in
                let kg = last[exercise.name]?.last { $0.done && $0.isWarmup != true }.flatMap { Progression.weight($0.weight) }
                return .init(name: exercise.name, goal: "\(exercise.series) × \(exercise.reps)" + (kg.map { " · \(Progression.kgText($0)) kg" } ?? ""), kg: kg.map { "\(Progression.kgText($0)) kg" })
            }
            widget.meals = NutritionAccess.shared.isOn ? snap.meals : []
            _ = HabitWidget.collectMeals(session.userIdString)
            widget.mealsEaten = Array(eatenMeals)
            widget.mealsDay = WidgetSnapshot.dayKey()
            widget.kcal = snap.calories
            widget.protein = snap.macros.map { Int($0.p.rounded()) }
            widget.carbs = snap.macros.map { Int($0.c.rounded()) }
            widget.fats = snap.macros.map { Int($0.f.rounded()) }
            HabitWidget.save(widget, figure: next.flatMap { $0.coverFigure(in: snap.scheduled).first })
            #endif
        }
        if fetched != nil {
            if !days.isEmpty { await HabitReminders.askOnce() }
            await HabitReminders.reschedule(userId: id, sessions: snap.scheduled, done: Set(snap.doneDays ?? []), trained: days, streak: streak)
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

    private func fetchCalories(userId: UUID) async -> (kcal: Int?, macros: MacroSum?, meals: [DayMeal]) {
        struct M: Decodable { let calories: Double?; let protein: Double?; let carbs: Double?; let fats: Double? }
        struct N: Decodable { let macros_json: M?; let meals_json: [NutritionView.Meal]? }
        // La estimación sale a la vez que el plan (antes iba detrás): sin Plus no hay que esperar dos viajes.
        async let estimate = MacroEstimate.load(userId: userId)
        let rows: [N] = (try? await Backend.client.from("nutrition_plan").select("macros_json, meals_json").eq("user_id", value: userId).limit(1).execute().value) ?? []
        guard let m = rows.first?.macros_json, m.protein != nil || m.calories != nil else {
            // Sin Plus no se puede leer el plan: los macros se estiman con el onboarding (siempre gratis).
            if let e = await estimate { return (Int(e.kcal), MacroSum(p: e.p, c: e.c, f: e.f), []) }
            return (snapshot?.calories, snapshot?.macros, snapshot?.meals ?? [])
        }
        let kcal = Int(NutritionMath.kcal(calories: m.calories, energy: (m.protein ?? 0) * 4 + (m.carbs ?? 0) * 4 + (m.fats ?? 0) * 9).rounded())
        let macros = m.protein.map { MacroSum(p: $0, c: m.carbs ?? 0, f: m.fats ?? 0) }
        let plates = rows.first?.meals_json ?? []
        let portions = NutritionView.mealMacros(plates, kcal: Double(kcal), protein: m.protein ?? 0, carbs: m.carbs ?? 0, fats: m.fats ?? 0)
        let meals = zip(plates, portions).map { DayMeal(name: $0.name ?? "Comida", dish: NutritionView.dish($0), kcal: $1.kcal, protein: $1.protein) }
        return (kcal, macros, meals)
    }

}

/// Debajo de la sesión, lo importante del día en tarjetas: nutrición (con lo que añade Plus) y escáner (`HomeExtras` en la web).
private struct HomeDashboardExtras: View {
    let userId: UUID?
    let calorieTarget: Int?
    let macros: MacroSum?
    let mealsDone: Int
    let mealCount: Int
    let onNutrition: () -> Void
    let onScan: () -> Void
    @ObservedObject private var nutrition = NutritionAccess.shared

    var body: some View {
        VStack(spacing: 14) {
            HomeNutritionCard(kcal: calorieTarget, macros: macros, mealsDone: mealsDone, mealCount: nutrition.isOn ? mealCount : 0, offersPlus: !nutrition.isOn, action: onNutrition)
            HomeScanCard(userId: userId, action: onScan)
        }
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

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "flame.fill").font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(info.trainedThisWeek ? Palette.flame : Palette.muted)
                    .symbolEffect(.pulse, options: .repeating, isActive: info.atRisk && !reduceMotion)
                Text("\(info.weeks)").font(.apHeadline.monospacedDigit()).foregroundStyle(Palette.foreground)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 4)
        }
        .accessibilityLabel(info.atRisk ? "Racha de \(info.weeks) semanas en peligro: entrena esta semana"
                                        : "Racha de \(info.weeks) \(info.weeks == 1 ? "semana" : "semanas")")
    }
}

/// La racha en las pestañas que no son Hoy: lee los días que Hoy deja guardados y abre la misma hoja.
struct HeaderStreak: View {
    @EnvironmentObject private var session: SessionModel
    @State private var days: Set<String> = []
    @State private var plans: [DayPlan] = []
    @State private var open = false

    var body: some View {
        let info = StreakInfo.compute(days: days)
        StreakFlameButton(info: info) {
            Haptics.selection()
            plans = (session.userId.flatMap { TrainingRepo.cachedPlan(userId: $0) } ?? []).filter { $0.exercises?.isEmpty == false }
            open = true
        }
        .task(id: session.userIdString) { load() }
        .onReceive(NotificationCenter.default.publisher(for: .habitDaysChanged)) { _ in load() }
        .keeping(plans)
        .sheet(isPresented: $open) {
            StreakSheet(info: info, days: days, userId: session.userId, plans: plans)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private func load() {
        days = Set(session.userIdString.flatMap { Snapshots.load([String].self, StreakStore.daysKey($0)) } ?? [])
    }
}

/// Hoja de la racha: la misma cifra y el mismo calendario que Progreso, el próximo hito y el comodín del mes.
struct StreakSheet: View {
    let info: StreakInfo
    let days: Set<String>
    var userId: UUID? = nil
    var plans: [DayPlan] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                StreakSummary(info: info, days: days, userId: userId, plans: plans).padding(16).surface(Radius.hero)
                StreakMilestones(info: info)
            }
            .padding(.horizontal, 16).padding(.top, 28).padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            Button(info.trainedThisWeek ? "Listo" : "Vamos a entrenar") { Haptics.tap(); dismiss() }
                .buttonStyle(.pill).padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(Palette.background.ignoresSafeArea())
    }
}

/// La próxima meta: el camino de la racha con sus llamas, la siguiente a medio encender (`StreakMilestones` en la web).
private struct StreakMilestones: View {
    let info: StreakInfo

    var body: some View {
        let path = info.path, left = path.next - info.weeks
        VStack(alignment: .leading, spacing: 0) {
            Text(left == 1 ? "Te falta 1 semana" : "Te faltan \(left) semanas").font(.apHeadline)
            Text(path.next == 1 ? "para encender tu racha" : "para llegar a \(path.next) seguidas").font(.apSubhead).foregroundStyle(Palette.muted)
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(path.stops.enumerated()), id: \.element) { index, stop in
                    node(stop, path.next, path.progress)
                        .background(alignment: .top) {
                            if index > 0 {
                                GeometryReader { geo in
                                    Rectangle().fill(path.stops[index - 1] == path.got && stop == path.next ? Palette.flame : Palette.foreground.opacity(0.1))
                                        .frame(width: geo.size.width, height: 3).offset(x: -geo.size.width / 2, y: 26.5)
                                }
                            }
                        }
                        // La línea sale por la izquierda: cada parada tapa la que viene detrás.
                        .zIndex(Double(path.stops.count - index) * -1)
                }
            }
            .padding(.top, 20)
            Divider().overlay(Palette.foreground.opacity(0.1)).padding(.top, 16)
            Label(info.freezeAvailable ? "Comodín listo: salva una semana sin entrenar." : "Comodín usado. Vuelve el mes que viene.", systemImage: "snowflake")
                .font(.apFootnote).foregroundStyle(Palette.muted).padding(.top, 12).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).surface(Radius.card)
    }

    private func node(_ stop: Int, _ next: Int, _ progress: Double) -> some View {
        let done = stop <= info.weeks, now = stop == next
        return VStack(spacing: 6) {
            ZStack {
                if now {
                    Circle().fill(Palette.card)
                    Circle().strokeBorder(Palette.foreground.opacity(0.12), lineWidth: 4)
                    // El anillo se llena con las semanas que llevas desde el último hito.
                    Circle().inset(by: 2).trim(from: 0, to: max(progress, 0.04)).stroke(Palette.flame, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                    Image(systemName: "flame.fill").font(.system(size: 24)).foregroundStyle(Palette.flame)
                } else if done {
                    Circle().fill(Palette.flame)
                    Image(systemName: "flame.fill").font(.system(size: 17)).foregroundStyle(.white)
                } else {
                    Circle().fill(Palette.card)
                    Circle().strokeBorder(Palette.foreground.opacity(0.12), lineWidth: 2)
                    Image(systemName: "flame").font(.system(size: 17)).foregroundStyle(Palette.muted.opacity(0.6))
                }
            }
            .frame(width: now ? 56 : 40, height: now ? 56 : 40).frame(height: 56)
            Text("\(stop)").font((now ? Font.apHeadline : .apSubhead).monospacedDigit()).foregroundStyle(now ? Palette.foreground : Palette.muted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stop) \(stop == 1 ? "semana" : "semanas")\(done ? ", conseguido" : now ? ", el próximo" : "")")
    }
}
