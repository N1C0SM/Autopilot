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
    @StateObject private var model = PlanModel()
    /// «Empezar» en la hoja de la sesión: el entreno se abre al terminar de cerrarse la hoja.
    @State private var startAfterDismiss = false
    /// Todo lo de hoy en un único valor: se publica de golpe y se cachea por usuario y día.
    @State private var todayState: TodaySnapshot?
    /// Día elegido en la tira (yyyy-MM-dd): hoy al entrar. Cambiarlo no vuelve a pedir nada a la red.
    @State private var selectedDate = LocalDate.string()
    /// Hacia dónde entra la tarjeta nueva al cambiar de día (de la derecha si el día es posterior).
    @State private var slideForward = true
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
    /// «Nueva rutina» en el «+»: crea una rutina propia (también sin plan todavía).
    @State private var newRoutineOpen = false
    /// Confeti de «día completado»: se enciende una sola vez al día (ver `celebrateIfNeeded`).
    @State private var celebrating = false
    /// Instante de inicio del confeti: se guarda aquí para que un redibujado de Inicio no
    /// reinicie las partículas a mitad de la caída.
    @State private var confettiStart = Date()
    var onNavigate: (AppSection) -> Void = { _ in }

    /// Paridad con la web: en iPhone (y ventanas estrechas) la columna del móvil; en iPad y Mac, la
    /// misma columna centrada de 680 con la tarjeta y las cifras más grandes (`sm:` en `HomeOverview.tsx`).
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
    private var cardHeight: CGFloat { wideLayout ? 248 : 196 }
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
            Button { Haptics.warning(); discardDraft(draft) } label: {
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
        .padding(.vertical, 8)
        .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 1) }
    }

    private func discardDraft(_ workout: ActiveWorkout) {
        guard let id = session.userIdString, id == workout.draft.userId else { return }
        let saved = workout.draft
        WorkoutActivityController.shared.discard(sessionID: WorkoutActivityController.sessionID(workout.draft))
        workout.discard()
        Task { await load() }
        UndoCenter.shared.show("Entreno descartado") {
            ActiveWorkout(draft: saved).persistNow()
            NotificationCenter.default.post(name: .refreshSection, object: nil)
        }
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

    /// Saludo: la fecha pequeña, el nombre grande y una línea en gris («Hoy» titula la tarjeta del día).
    private var greetingHeader: some View {
        let name = snapshot?.firstName ?? ""
        return VStack(alignment: .leading, spacing: 2) {
            // Kicker de fecha en mayúsculas espaciadas y titular condensado, como el AP (rediseño 12-2026).
            Text(Self.dateLabel()).font(.apFootnote.weight(.semibold))
                .foregroundStyle(Palette.muted)
                .accessibilityAddTraits(.isHeader)
            Text((name.isEmpty ? "Hola" : "Hola, \(name)"))
                .font(.heading(44, relativeTo: .largeTitle))
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 4)
            if let headline {
                Text(headline).font(.apSubhead).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// «Domingo, 4 de octubre» (como el `Intl.DateTimeFormat` de la web).
    private static func dateLabel(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.dateFormat = "EEEE, d 'de' MMMM"
        return formatter.string(from: date).capitalizedFirst
    }

    /// Solo cuando dice algo real del día; sin lema de relleno.
    private var headline: String? {
        guard let s = snapshot else { return nil }
        if s.completedToday { return "Buen trabajo hoy." }
        if s.plan == nil && !s.scheduled.isEmpty { return "Semana completa." }
        return nil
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
        return ""
    }

    /// Antetítulo de la tarjeta del día elegido: «Hoy», «Ayer», «Mañana» o «Sábado 5».
    private var dayKicker: String {
        let day = selectedDay
        if day.isToday { return "Hoy" }
        if day.index == todayIndex - 1 { return "Ayer" }
        if day.index == todayIndex + 1 { return "Mañana" }
        return "\(day.name.prefix(1).uppercased())\(day.name.dropFirst()) \(day.day)"
    }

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
        return HStack(spacing: 4) {
            ForEach(weekDays, id: \.key) { day in
                let done = trained.contains(day.key)
                let isSelected = day.key == selected.key
                Button { select(day) } label: {
                    VStack(spacing: 3) {
                        Text(day.letter).font(.apCaption.weight(.semibold))
                            .foregroundStyle(isSelected ? Palette.foreground.opacity(0.75) : (day.isToday ? Palette.gold : Palette.muted))
                        Text("\(day.day)").font(.figure(size: 22)).monospacedDigit()
                            .foregroundStyle(Palette.foreground)
                        Circle().fill(done ? (isSelected ? Palette.foreground : Palette.gold) : Color.clear).frame(width: 4, height: 4)
                    }
                    // El día elegido no crece con la pantalla (Mac, iPad): máximo 64 pt, centrado en su hueco.
                    .frame(maxWidth: 64, minHeight: 64)
                    .background {
                        if isSelected {
                            GoldGlass(cornerRadius: 16)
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
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Esta semana")
    }

    /// Elegir un día: vibración de selección, la tarjeta entra desde su lado (fundido con «Reducir
    /// movimiento») y VoiceOver lee qué hay ese día.
    private func select(_ day: WeekDay) {
        let current = selectedDay
        guard day.key != current.key else { return }
        Haptics.selection()
        slideForward = day.index > current.index
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { selectedDate = day.key }
        A11y.announce("\(dayTitle(day)): \(summary(card(for: day)))")
    }

    // MARK: La tarjeta del día

    private enum SessionStatus { case start, resume, done }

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

    /// El título del día y «Ver plan» (Entrenar), y debajo su tarjeta, que entra con un fundido corto.
    private var daySection: some View {
        let day = selectedDay
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if !dayTitle(day).isEmpty {
                    Text(dayTitle(day)).font(.apTitle3).lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: 8)
            }
            ZStack {
                dayCard(card(for: day))
                    .id(day.key)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .opacity.combined(with: .offset(x: slideForward ? 20 : -20)),
                        removal: .opacity))
            }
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
            RestCard(title: "Sin sesiones", message: "Edita tu rutina para añadir tus sesiones.", wide: wideLayout, kicker: "Tu plan") {
                // El mismo botón dorado a todo el ancho que «Empezar» en la sesión.
                Button { Haptics.tap(); planEditorOpen = true } label: {
                    Text("Editar plan").font(.apHeadline)
                        .foregroundStyle(Palette.onGold)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(GoldFill(shape: RoundedRectangle(cornerRadius: 10, style: .continuous)))
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.pressableCard(scale: 0.95))
            }
        case let .rest(title, line):
            RestCard(title: title, message: line, wide: wideLayout, kicker: dayKicker)
        case let .trained(line):
            RestCard(title: "Entreno hecho", message: line, done: true, wide: wideLayout, kicker: dayKicker)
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
                        .font(.figure(size: wideLayout ? 64 : 48, relativeTo: .largeTitle))
                        .foregroundStyle(Palette.foreground)
                        .lineLimit(2).minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                    if !muscles.isEmpty {
                        Text(muscles).font(.apSubhead).foregroundStyle(Palette.foreground.opacity(0.75))
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                    }
                    if !line.isEmpty {
                        Text(line).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                    }
                }
                .padding(cardPadding)
                // Hueco para el botón a todo el ancho (50 pt y su margen).
                .padding(.bottom, status == .done ? 0 : 66)
                // Portada a sangre (rediseño 12-2026): la foto ocupa la tarjeta entera y se funde a negro
                // abajo, donde va el texto, como la landing y el icono.
                .frame(maxWidth: .infinity, minHeight: wideLayout ? 360 : 296, alignment: .bottomLeading)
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
                // Empezar a un toque: la píldora dorada, la única acción dorada de la pantalla.
                Button { cardAction(plan, status: status) } label: {
                    HStack(spacing: 8) {
                        if plan.isGym { Image(systemName: "play.fill").font(.system(size: 14, weight: .bold)) }
                        Text(actionTitle).font(.apHeadline)
                    }
                    .foregroundStyle(Palette.onGold)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(GoldFill(shape: RoundedRectangle(cornerRadius: 10, style: .continuous)))
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.pressableCard(scale: 0.95))
                .accessibilityLabel("\(status == .resume ? "Continuar" : plan.isGym ? "Empezar" : "Ver la actividad") \(name)")
                // Entreno a medias: «Continuar» o «Descartar», aquí mismo (rediseño 12-2026), sin aviso aparte.
                .modifier(ResumeDiscard(show: status == .resume) { if let d = pendingDraft { Haptics.warning(); discardDraft(d) } })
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
        // Rediseño 12-2026: la portada propia de la sesión o, sin ella, la foto de marca (el atleta de la
        // landing, incluida en la app). Nunca la figura 3D del ejercicio: la portada es de marca.
        if let cover = plan.cover_url, let url = URL(string: cover) {
            CachedAsyncImage(url: url, maxSide: MediaSizing.hero) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                .modifier(SoftCover())
        } else {
            CachedAsyncImage(url: BrandPhotos.fallbackURL, maxSide: MediaSizing.hero) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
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
        // Profundidad (12-2026): cada cifra en su tarjeta, encima del fondo, como el AP sobre el icono.
        return HStack(alignment: .top, spacing: 10) {
            dayFigure(label: "Calorías", value: kcal, unit: "kcal al día", progress: kcal == nil ? nil : mealsProgress,
                      detail: mealsDetail) { onNavigate(.nutrition) }
            dayFigure(label: "Proteína", value: protein, unit: "g al día", progress: protein == nil ? nil : mealsProgress,
                      detail: mealsDetail) { onNavigate(.nutrition) }
            dayFigure(label: "Sesiones", value: sessions.isEmpty ? nil : "\(doneCount)/\(sessions.count)", unit: "esta semana",
                      progress: sessions.isEmpty ? nil : Double(doneCount) / Double(sessions.count),
                      spoken: "\(doneCount) de \(sessions.count) esta semana", empty: "Por planificar") { onNavigate(.train) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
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
                        Text(value).font(.figure(size: wideLayout ? 34 : 28)).foregroundStyle(Palette.foreground)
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
                            Capsule().fill(Palette.foreground.opacity(0.85))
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
        ScrollView {
            // La misma columna en el iPhone y, más grande y centrada, en iPad y Mac (como la web ancha):
            // saludo, semana, la tarjeta del día y las cifras del día. Nada más.
            VStack(alignment: .leading, spacing: 20) {
                greetingHeader
                // Rediseño 12-2026: si el entreno a medias es la sesión de hoy, ya lo dice su tarjeta
                // («Continuar» y el avance); el aviso solo sale para otro entreno (p. ej. uno vacío).
                // El entreno a medias se avisa abajo, en la barra flotante (un solo sitio).
                // 1. Selector de rutinas y Ver rutina en la misma línea, separados.
                routinePicker
                // 2. Píldoras.
                weekStrip
                // 3. Tarjetas.
                daySection
                dayFigures
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(.horizontal, horizontalPadding)
            .padding(.top, wideLayout ? 24 : 8)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 40)
        }
        .screenBackground()
        .onAppear { Task { await load(); if let uid = session.userIdString { appliedKey = CustomRoutines.applied(userId: uid) } } }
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
            }
        }
        .onChange(of: snapshot?.completedToday ?? false) { _, done in if done { celebrateIfNeeded() } }
        .sheet(item: $sheetRequest, onDismiss: {
            guard startAfterDismiss else { return }
            startAfterDismiss = false
            if let plan = sheetPlan { Task { await startRoutine(plan) } }
        }) { request in sheetView(request) }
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
            pickingEmpty = true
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
        let (firstName, nutrition) = await (name, kcal)
        await planLoad
        // Un único estado (y a la caché) al terminar la fase: sin redibujados en cadena.
        var snap = makeSnapshot(firstName: firstName, calories: nutrition.kcal)
        snap.macros = nutrition.macros
        snap.mealCount = nutrition.meals
        todayState = snap
        TodayCache.shared.save(snap, userId: id)
        Snapshots.save(snap, Self.cacheKey(id))
        Snapshots.save(snap, Self.latestKey(id))
    }

    private func makeSnapshot(firstName: String, calories: Int?) -> TodaySnapshot {
        Self.buildSnapshot(days: model.days, completions: model.completions, planFailed: model.error != nil,
                           draftDay: session.userIdString.flatMap { ActiveWorkout.restore(userId: $0).flatMap(HomeView.planDraftDay) },
                           firstName: firstName, calories: calories)
    }

    #if DEBUG
    /// Vista previa para el simulador: datos de muestra, sin red ni cuenta.
    fileprivate static func mockSnapshot() -> TodaySnapshot {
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

    fileprivate static func buildSnapshot(days: [DayPlan], completions: [(day: String, date: String)], planFailed: Bool,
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

// MARK: - Estado y caché de «hoy»

/// Lo de hoy, en un único valor: se publica de golpe y se cachea por usuario y día.
/// Gramos de proteína, carbos y grasas del plan (Codable para poder guardarlos en disco).
struct MacroSum: Codable, Equatable {
    var p: Double
    var c: Double
    var f: Double
}

private struct TodaySnapshot: Codable {
    /// Siguiente sesión de la rutina que falta esta semana (entreno o actividad); nil si están todas.
    var plan: DayPlan?
    /// Sesiones de la rutina en orden.
    var scheduled: [DayPlan] = []
    var completedToday = false
    /// Sesiones (su clave `day`) hechas esta semana, desde el lunes.
    var doneDays: [String]?
    /// Hay un entreno a medias de hoy: la acción pasa a ser «Continuar entreno».
    var resumable = false
    var firstName = ""
    var calories: Int?
    /// Aún no hay rutina (ni sesiones ni descansos): Inicio invita a prepararla.
    var noPlan: Bool?
    /// Gramos de proteína, carbos y grasas del plan (la cifra de Proteína).
    var macros: MacroSum?
    /// Número de comidas del plan (la barra de las cifras de Calorías y Proteína).
    var mealCount = 0
    /// Fechas (yyyy-MM-dd) de esta semana con algún entreno o actividad hecha (tira de días).
    var trainedDates: [String]? = nil
    /// Sesiones (`day_label`) hechas cada fecha de esta semana: la tarjeta de un día pasado.
    var doneByDate: [String: [String]]? = nil
}

/// Cache (por usuario y día) de lo de hoy: Inicio pinta sin esperar a la red, también en frío.
/// Si falta en memoria, o hubo un cambio local (sesión hecha, rutina guardada), se rehace al momento
/// con la rutina y lo hecho de la caché de Entrenar y el nombre y la nutrición de la última copia.
@MainActor
private final class TodayCache {
    static let shared = TodayCache()
    private var items: [String: (snapshot: TodaySnapshot?, revision: Int)] = [:]

    func snapshot(userId: UUID) -> TodaySnapshot? {
        let k = key(userId)
        let revision = TrainingRepo.revision(userId: userId)
        if let hit = items[k], hit.revision == revision { return hit.snapshot }
        let rebuilt = rebuild(userId: userId)
        items[k] = (rebuilt, revision)
        return rebuilt
    }

    func save(_ snapshot: TodaySnapshot, userId: UUID) {
        items[key(userId)] = (snapshot, TrainingRepo.revision(userId: userId))
    }

    private func rebuild(userId: UUID) -> TodaySnapshot? {
        let today = Snapshots.load(TodaySnapshot.self, HomeView.cacheKey(userId))
        guard let base = today ?? Snapshots.load(TodaySnapshot.self, HomeView.latestKey(userId)),
              let days = TrainingRepo.instantPlan(userId: userId),
              let done = TrainingRepo.instantCompletions(userId: userId, since: LocalDate.daysAgo(6))
        else { return today }
        var snap = HomeView.buildSnapshot(days: days, completions: done, planFailed: false,
                                          draftDay: ActiveWorkout.restore(userId: userId.uuidString.lowercased()).flatMap(HomeView.planDraftDay),
                                          firstName: base.firstName, calories: base.calories)
        snap.macros = base.macros
        snap.mealCount = base.mealCount
        return snap
    }

    private func key(_ userId: UUID) -> String {
        "\(userId.uuidString.lowercased())|\(LocalDate.string())"
    }
}

/// Cifras del entreno de hoy ya completado (mismo cálculo que el resumen de `WorkoutView`).
private struct TodayResult {
    var exercises: Int
    var sets: Int
    var volume: Double
    var records: [String]
}

// MARK: - Piezas compartidas de los resultados

/// Cifras del entrenamiento completado en filas equilibradas: 3 columnas iguales o 2, sin huecos.
private struct ResultMetrics: View {
    let result: TodayResult
    /// Dentro de una tarjeta (Inicio) el tile va en gris secundario: sobre `Palette.card` se
    /// fundiría con el fondo. Suelto sobre el negro de la hoja, va en el gris de tarjeta.
    var onCard = false
    /// Alto común de los tres tiles, escalado con el texto: las cifras quedan siempre alineadas,
    /// aunque una etiqueta ocupe dos líneas con Dynamic Type grande.
    @ScaledMetric(relativeTo: .footnote) private var tileHeight: CGFloat = 78

    private struct Item: Identifiable {
        let label: String
        let value: String
        var unit: String?
        var accent = false
        var id: String { label }
    }

    private var items: [Item] {
        var out: [Item] = []
        if result.volume > 0 {
            out.append(Item(label: "Volumen", value: NumberText.integer(Int(result.volume.rounded())), unit: "kg", accent: true))
        }
        out.append(Item(label: "Series", value: "\(result.sets)"))
        out.append(Item(label: "Ejercicios", value: "\(result.exercises)"))
        return out
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(items) { item in tile(item) }
        }
    }

    /// Cifra compacta, con el lenguaje de las tarjetas del resumen de `WorkoutView`.
    /// El valor va a 24 pt (no `apFigureSmall`) para que «12.345 kg» y «12» tengan el mismo
    /// tamaño en columnas estrechas y no salten escalados distintos en cada tile.
    private func tile(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.label).font(.apFootnote.weight(.semibold))
                .foregroundStyle(item.accent ? Palette.gold : Palette.muted)
                .lineLimit(1).minimumScaleFactor(0.6)
            (Text(item.value).foregroundColor(item.accent ? Palette.gold : Palette.foreground)
                + Text(item.unit.map { " \($0)" } ?? "").font(.inter(size: 13, weight: .semibold)).foregroundColor(Palette.muted))
                .font(.inter(size: 24, weight: .bold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Alto común (escalado con el texto) y contenido centrado: los tres tiles quedan
        // perfectamente alineados y con el mismo aire arriba y abajo.
        .frame(height: tileHeight)
        .background(onCard ? Palette.secondary : Palette.card, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Récords batidos hoy (como la tarjeta del resumen de `WorkoutView`).
private struct RecordsCard: View {
    let names: [String]
    /// Igual que en `ResultMetrics`: dentro de la tarjeta de resultados necesita el gris
    /// secundario para no desaparecer sobre `Palette.card`.
    var onCard = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "trophy.fill").resizable().scaledToFit().frame(width: 20, height: 20)
                .foregroundStyle(Palette.gold).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(names.count == 1 ? "Nuevo récord" : "\(names.count) récords nuevos")
                    .font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.gold)
                Text(names.joined(separator: " · ")).font(.apSubhead).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(onCard ? Palette.secondary : Palette.card, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Hoja de detalle de la sesión de hoy

/// Detalle de la sesión de hoy en una hoja (estilo Hevy, con nuestra identidad): cabecera,
/// ejercicios con sus fotos, los resultados si ya está hecho y la acción principal abajo.
private struct TodaySessionSheet: View {
    let plan: DayPlan?
    let completed: Bool
    let result: TodayResult?
    let resumable: Bool
    /// «Sesión de hoy», «Sesión del lunes 24», «Completado hoy»… (como el título de la hoja en la web).
    var eyebrow = ""
    var onStart: () -> Void = {}
    var onActivityDone: () -> Void = {}
    var onProgress: () -> Void = {}
    var onClose: () -> Void = {}

    private var parts: [String] { (plan?.title ?? "Sesión completada").components(separatedBy: " · ") }
    /// «1 ejercicio · 3 series» / «6 ejercicios · 18 series».
    private var summary: String {
        "\(exercises.count)\u{00A0}\(exercises.count == 1 ? "ejercicio" : "ejercicios") · \(totalSets)\u{00A0}\(totalSets == 1 ? "serie" : "series")"
    }
    private var exercises: [GymExercise] { plan?.exercises ?? [] }
    private var totalSets: Int { exercises.reduce(0) { $0 + max($1.series, 1) } }
    private var activityDetail: String {
        guard let plan, !plan.isGym else { return "" }
        return [plan.intensity, plan.duration].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if completed {
                        resultsSection
                    } else if plan?.isGym == true {
                        if exercises.isEmpty {
                            Text("Añade ejercicios a esta sesión desde Entrenar.")
                                .font(.apSubhead).foregroundStyle(Palette.muted)
                        } else {
                            exerciseList
                        }
                    } else {
                        activityRows
                    }
                }
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            actionBar
        }
        .background(Palette.background)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(eyebrow.isEmpty ? (completed ? "Completado hoy" : plan?.isGym == true ? "Sesión de hoy" : "Actividad de hoy") : eyebrow)
                    .font(.apFootnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                Text(parts[0]).font(.apTitle1).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if parts.count > 1 {
                    Text(parts.dropFirst().joined(separator: " · ")).font(.apSubhead).foregroundStyle(Palette.muted).lineLimit(2)
                }
                if plan?.isGym == true, !exercises.isEmpty {
                    Text(summary)
                        .font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                } else if !activityDetail.isEmpty {
                    Text(activityDetail).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                }
            }
            Spacer(minLength: 8)
            Button(action: onClose) {
                Image(systemName: "xmark").font(.inter(size: 12, weight: .bold))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 32, height: 32)
                    .background(Palette.secondary, in: Circle())
                    // Área táctil de 44 pt (mínimo de Apple) alrededor del círculo visual de 32.
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar")
            .accessibilityHint("Cierra el detalle de la sesión")
        }
    }

    /// Lista de ejercicios con su foto y sus series × reps. Filas de altura y márgenes idénticos
    /// (miniatura de 48, padding 16 · 10) y separador alineado con el texto, no con la foto.
    private var exerciseList: some View {
        VStack(spacing: 0) {
            ForEach(Array(exercises.enumerated()), id: \.offset) { i, ex in
                HStack(spacing: 12) {
                    ExerciseThumb(url: ex.image_url, size: 48, name: ex.name, muscleGroup: ex.muscle_group, video: ex.video_url)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ex.name).font(.apHeadline).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        let info = [ex.rest, ex.muscle_group].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                        if !info.isEmpty {
                            Text(info).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Columna de series × reps con ancho propio: los números quedan alineados a la
                    // derecha en todas las filas y nunca se parten.
                    Text("\(ex.series) × \(ex.reps)")
                        .font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(minHeight: 68)
                .overlay(alignment: .bottom) {
                    // 16 + 48 (foto) + 12: el separador arranca donde arranca el texto.
                    if i < exercises.count - 1 {
                        Rectangle().fill(Palette.separator).frame(height: 0.5)
                            .padding(.leading, 76).padding(.trailing, 16)
                    }
                }
                .accessibilityElement(children: .ignore)
                // Se lee como una ficha: nombre y, después, series × reps y descanso.
                .accessibilityLabel(accessibilityLabel(for: ex))
            }
        }
        .surface()
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    /// Lectura de VoiceOver de una fila: «Press banca, 4 series de 10 repeticiones, 90s, Pecho».
    private func accessibilityLabel(for ex: GymExercise) -> String {
        var parts = ["\(ex.name), \(ex.series) \(ex.series == 1 ? "serie" : "series") de \(ex.reps) repeticiones"]
        let info = [ex.rest, ex.muscle_group].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        if !info.isEmpty { parts.append(info) }
        return parts.joined(separator: ". ")
    }

    private var activityRows: some View {
        VStack(spacing: 0) {
            sheetInfoRow("flame", "Intensidad", plan?.intensity ?? "Libre", last: false)
            sheetInfoRow("clock", "Duración", planDuration, last: true)
        }
        .surface()
    }

    /// Duración: la del plan o, si falta, estimada por series y descansos.
    private var planDuration: String {
        if let d = plan?.duration?.trimmingCharacters(in: .whitespaces), !d.isEmpty { return d }
        let exercises = plan?.exercises ?? []
        guard !exercises.isEmpty else { return "Libre" }
        let seconds = exercises.reduce(0.0) { total, e in
            let rest = Double(e.rest.filter { $0.isNumber }) ?? 60
            return total + Double(max(e.series, 1)) * (rest + 40)
        }
        return "≈ \(Int((seconds / 60).rounded())) min"
    }

    private func sheetInfoRow(_ icon: String, _ title: String, _ value: String, last: Bool) -> some View {
        HStack(spacing: 12) {
            Image(icon).renderingMode(.template).resizable().frame(width: 20, height: 20)
                .foregroundStyle(Palette.muted).frame(width: 28)
                .accessibilityHidden(true)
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

    @ViewBuilder private var resultsSection: some View {
        if let r = result, r.sets > 0 {
            ResultMetrics(result: r)
            if !r.records.isEmpty { RecordsCard(names: r.records) }
        } else {
            Text(completedNote).font(.apSubhead).foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var completedNote: String {
        guard let plan else { return "Tu sesión de hoy ya está registrada." }
        let summary = plan.isGym
            ? (exercises.isEmpty ? "" : self.summary)
            : activityDetail
        let label = plan.isGym ? "Sesión completada" : "Actividad completada"
        return summary.isEmpty ? "\(label)." : "\(label) · \(summary)"
    }

    /// Barra inferior fija de la hoja: misma altura y mismos márgenes en los tres estados y con
    /// un filete superior, para que el contenido que se desplaza no se corte «a hueso».
    @ViewBuilder private var actionBar: some View {
        if completed || plan != nil {
            VStack(spacing: 0) {
                Rectangle().fill(Palette.separator).frame(height: 0.5)
                Group {
                    if completed {
                        Button("Ver mi progreso", action: onProgress)
                            .buttonStyle(PillButtonStyle(kind: .primary, height: 54))
                            .accessibilityHint("Abre el histórico de tus entrenamientos")
                    } else if plan?.isGym == true {
                        Button(action: onStart) {
                            Label(resumable ? "Continuar entreno" : "Empezar entrenamiento", systemImage: "play.fill")
                        }
                        .buttonStyle(PillButtonStyle(kind: .primary, height: 54))
                        .accessibilityHint(resumable ? "Retoma el entreno que dejaste a medias" : "Abre el entreno de hoy para registrar series")
                    } else {
                        Button("Marcar actividad como hecha", action: onActivityDone)
                            .buttonStyle(PillButtonStyle(kind: .primary, height: 54))
                            .accessibilityHint("Marca la actividad de hoy como completada")
                    }
                }
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 20)
            }
            .background(Palette.background)
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Celebración

/// Confeti ligero de «día completado»: SwiftUI puro (`Canvas` + `TimelineView`), sin dependencias
/// ni archivos nuevos. Las partículas se calculan a partir de su índice con ruido determinista,
/// así que no hace falta `@State` por partícula ni `Random` (que daría valores distintos en cada
/// frame). El llamador lo retira de la jerarquía a los 2,6 s y nunca lo lanza con «Reducir
/// movimiento» activado.
private struct ConfettiView: View {
    /// Caída máxima de una partícula.
    private static let lifetime: Double = 2.2
    private static let pieceCount = 44
    private static let colors: [Color] = [Palette.gold, .white, Palette.gold.opacity(0.65), Palette.gold.opacity(0.4)]
    /// Lo fija quien lo lanza: así los redibujados de la pantalla no reinician la caída.
    let start: Date

    /// Ruido determinista en 0…1 por partícula (hash entero): idéntico en cada frame.
    private static func noise(_ index: Int, _ salt: Int) -> Double {
        var h = UInt64(truncatingIfNeeded: index &* 2_654_435_761 &+ salt &* 40_503)
        h ^= h >> 33
        h = h &* 0xff51_afd7_ed55_8ccd
        h ^= h >> 33
        h = h &* 0xc4ce_b9fe_1a85_ec53
        h ^= h >> 33
        return Double(h % 10_000) / 10_000
    }

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { ctx, size in
                let t = context.date.timeIntervalSince(start)
                guard t >= 0, t <= Self.lifetime else { return }
                for i in 0..<Self.pieceCount {
                    let delay = Self.noise(i, 1) * 0.45
                    let local = t - delay
                    guard local > 0 else { continue }
                    let fall = 1.25 + Self.noise(i, 2) * 0.75
                    let p = min(local / fall, 1)
                    // Cae acelerando y con una deriva lateral muy leve.
                    let x = size.width * (0.06 + 0.88 * Self.noise(i, 3))
                        + (Self.noise(i, 4) - 0.5) * 120 * p
                    let y = -18 + (size.height + 48) * (p * p * 0.82 + p * 0.18)
                    let w = 5 + Self.noise(i, 5) * 6
                    let h = w * (0.5 + Self.noise(i, 6) * 0.7)
                    let spin = Self.noise(i, 7) * 360 + p * 540
                    // Se desvanecen en el último cuarto del recorrido.
                    ctx.opacity = 1 - max(0, (p - 0.78) / 0.22)
                    let piece = Path(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerRadius: 1.5)
                        .applying(CGAffineTransform(rotationAngle: spin * .pi / 180))
                        .offsetBy(dx: x, dy: y)
                    ctx.fill(piece, with: .color(Self.colors[i % Self.colors.count]))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// «Descartar» junto a «Continuar» en la tarjeta del día cuando hay un entreno a medias (rediseño 12-2026).
private struct ResumeDiscard: ViewModifier {
    let show: Bool
    let onDiscard: () -> Void
    func body(content: Content) -> some View {
        if show {
            HStack(spacing: 12) {
                content
                Button(action: onDiscard) {
                    Text("Descartar").font(.apHeadline).foregroundStyle(Palette.foreground.opacity(0.8))
                        .padding(.horizontal, 12).frame(height: 50).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Borra el entreno a medias sin guardarlo")
            }
        } else {
            content
        }
    }
}

/// Tratamiento amable de la portada (12-2026): un punto más clara, cálida y con menos contraste, para que
/// acompañe al tono del icono en vez de ir «a lo gimnasio duro».
private struct SoftCover: ViewModifier {
    func body(content: Content) -> some View {
        content.brightness(0.05).contrast(0.92).saturation(1.05)
    }
}
