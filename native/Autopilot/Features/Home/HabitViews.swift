import PhotosUI
import SwiftUI
import UserNotifications
#if os(iOS)
import UIKit
import WidgetKit
#else
import AppKit
#endif

// Piezas del hábito: reto, resumen semanal, niveles, logros y amigos. Las reglas viven en
// `Core/Habit.swift`; en la web son `src/app/components/habit/*`.

// MARK: - Reto de la sesión

struct ChallengeStrip: View {
    let challenge: HabitRules.Challenge
    let met: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var target: String {
        challenge.kg > 0 ? "\(Progression.kgText(challenge.kg)) kg × \(challenge.reps)" : "\(challenge.reps) repeticiones"
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: met ? "checkmark.circle.fill" : "target").font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Palette.gold).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(met ? "Reto superado" : "Reto de hoy").font(.apFootnote.weight(.semibold))
                    .foregroundStyle(met ? Palette.gold : Palette.muted)
                Text("\(target) en \(challenge.exercise)").font(.apSubhead.weight(.semibold)).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .surface(Radius.card)
        .animation(reduceMotion ? nil : .snappy, value: met)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Racha: la cifra y su calendario

/// La racha tal y como se ve en Progreso y en su hoja de Hoy (`StreakSummary` en la web).
struct StreakSummary: View {
    let info: StreakInfo
    let days: Set<String>
    /// Con cuenta, al tocar un día entrenado sale lo que hiciste; sin ella (recorrido), solo los días.
    var userId: UUID? = nil
    var plans: [DayPlan] = []

    private var message: String {
        if info.weeks == 0 { return "Entrena esta semana y enciéndela." }
        if !info.atRisk { return "Esta semana ya cuenta." }
        return info.freezeAvailable ? "Entrena antes del domingo. Si no puedes, te salva el comodín." : "Entrena antes del domingo para no perderla."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(info.weeks)").font(.figure(size: 56)).monospacedDigit().contentTransition(.numericText())
                        Text(info.weeks == 1 ? "semana seguida" : "semanas seguidas").font(.apTitle3).foregroundStyle(Palette.muted)
                    }
                    Text(message).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "flame.fill").font(.system(size: 34))
                    .foregroundStyle(info.trainedThisWeek ? Palette.flame : Palette.muted.opacity(0.5))
                    .padding(.top, 12).accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            if userId == nil { StreakCalendar(days: days) } else { WorkoutCalendar(userId: userId, plans: plans, known: days) }
        }
    }
}

/// El mes de la racha: cada semana con entreno queda unida por una banda, los días entrenados van en dorado
/// y la semana que salvó el comodín, en gris.
struct StreakCalendar: View {
    let days: Set<String>
    var selected: String? = nil
    /// Los días entrenados se pueden tocar.
    var onSelect: ((String) -> Void)? = nil
    @State private var offset = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let es = Locale(identifier: "es_ES")
    private let side: CGFloat = 36

    private var month: Date {
        let cal = HabitRules.calendar
        let start = cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()
        return cal.date(byAdding: .month, value: offset, to: start) ?? start
    }

    /// Semanas de lunes a domingo; los huecos son días de otro mes.
    private var weeks: [[Date?]] {
        let cal = HabitRules.calendar
        let count = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        let lead = (cal.component(.weekday, from: month) + 5) % 7
        var cells: [Date?] = Array(repeating: nil, count: lead) + (0..<count).map { HabitRules.addDays($0, month) }
        while cells.count % 7 != 0 { cells.append(nil) }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    var body: some View {
        let trained = Set(days.compactMap(HabitRules.parse).map { HabitRules.ymd(HabitRules.monday($0)) })
        let frozen = Set(HabitRules.streak(days: days).frozen)
        let rows = weeks
        let count = rows.joined().compactMap { $0 }.filter { days.contains(HabitRules.ymd($0)) }.count
        let saved = rows.contains { $0.compactMap { $0 }.first.map { frozen.contains(HabitRules.ymd(HabitRules.monday($0))) } ?? false }
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(month.formatted(.dateTime.month(.wide).year().locale(Self.es)).replacingOccurrences(of: " de ", with: " ").progressCapitalizedFirst)
                        .font(.apHeadline)
                    Text(count == 1 ? "1 entreno" : "\(count) entrenos").font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                arrow("chevron.left", -1, "Mes anterior")
                arrow("chevron.right", 1, "Mes siguiente").disabled(offset == 0).opacity(offset == 0 ? 0.3 : 1)
                    .padding(.trailing, -14)
            }
            HStack(spacing: 0) {
                ForEach(["L", "M", "X", "J", "V", "S", "D"], id: \.self) {
                    Text($0).font(.apFootnote).foregroundStyle(Palette.muted).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            VStack(spacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, week in
                    let key = week.compactMap { $0 }.first.map { HabitRules.ymd(HabitRules.monday($0)) } ?? ""
                    row(week, on: trained.contains(key), frozen: frozen.contains(key))
                }
            }
            .id(offset)
            .transition(.opacity)
            if saved {
                Label("El comodín salvó esa semana", systemImage: "snowflake").font(.apFootnote).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
            }
        }
        // Sin gesto de deslizar: un `DragGesture` aquí dejaba clavado el scroll de toda la pantalla.
    }

    private func row(_ week: [Date?], on: Bool, frozen: Bool) -> some View {
        let first = week.firstIndex { $0 != nil } ?? 0
        let length = week.filter { $0 != nil }.count
        return HStack(spacing: 0) {
            ForEach(Array(week.enumerated()), id: \.offset) { _, date in
                Group { if let date { cell(date) } else { Color.clear } }.frame(maxWidth: .infinity).frame(height: side)
            }
        }
        .background {
            if on || frozen {
                GeometryReader { geo in
                    let cell = geo.size.width / 7
                    Capsule().fill(Palette.secondary)
                        .frame(width: cell * CGFloat(length) - (cell - side), height: side)
                        .offset(x: cell * CGFloat(first) + (cell - side) / 2)
                }
            }
        }
    }

    @ViewBuilder private func cell(_ date: Date) -> some View {
        let key = HabitRules.ymd(date)
        if let onSelect, days.contains(key) {
            Button { Haptics.selection(); onSelect(key) } label: {
                day(date).frame(maxWidth: .infinity).contentShape(Rectangle().inset(by: -4))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Muestra el entreno de ese día")
        } else { day(date) }
    }

    private func day(_ date: Date) -> some View {
        let done = days.contains(HabitRules.ymd(date))
        let today = HabitRules.calendar.isDateInToday(date)
        let future = !today && date > Date()
        return Text("\(HabitRules.calendar.component(.day, from: date))")
            .font(.apSubhead.weight(done || today ? .semibold : .regular).monospacedDigit())
            .foregroundStyle(done ? Palette.onGold : future ? Palette.muted.opacity(0.5) : Palette.foreground)
            .frame(width: side, height: side)
            .background { if done { Circle().fill(Palette.brandGold) } }
            .overlay { if done, HabitRules.ymd(date) == selected { Circle().inset(by: -4).strokeBorder(Palette.foreground, lineWidth: 2) } }
            .overlay { if today && !done { Circle().strokeBorder(Palette.gold, lineWidth: 1.5) } }
            .accessibilityLabel("\(date.formatted(.dateTime.day().month(.wide).locale(Self.es)))\(done ? ", entrenaste" : "")")
    }

    private func arrow(_ symbol: String, _ step: Int, _ label: String) -> some View {
        Button { move(step) } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.foreground)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }

    private func move(_ step: Int) {
        guard offset + step <= 0 else { return }
        Haptics.selection()
        withAnimation(reduceMotion ? nil : .snappy) { offset += step }
    }
}

// MARK: - Calendario de entrenos

/// Un entreno ya hecho, como se cuenta en el calendario de la racha. Mismas reglas que `recentSessions.ts` en la web: cambia los dos a la vez.
struct RecentSession: Identifiable {
    struct Row: Codable { let exercise_name: String; let day_label: String?; let logged_at: String; let sets_completed: [SetLog]? }
    struct Exercise: Identifiable { let id = UUID(); let name: String; let sets: Int; let best: String }
    let id: String, date: String, title: String
    let volumeKg: Double, sets: Int
    let exercises: [Exercise]

    private static func kilos(_ text: String) -> Double {
        let value = Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
        return value.isFinite && value > 0 ? value : 0
    }

    /// Los últimos, del más nuevo al más viejo. El nombre es el de la sesión con la que comparte al menos la mitad de los ejercicios (a igualdad, la del día con que se guardó).
    static func build(_ rows: [Row], plans: [DayPlan], limit: Int = .max) -> [RecentSession] {
        var order: [String] = []
        var groups: [String: [Row]] = [:]
        for row in rows where row.logged_at.count >= 10 && !row.exercise_name.isEmpty {
            let key = "\(row.logged_at.prefix(10))|\(row.day_label ?? "")"
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(row)
        }
        let sessions = order.compactMap { key -> RecentSession? in
            var volume = 0.0, sets = 0
            var exercises: [Exercise] = []
            for row in groups[key] ?? [] {
                let done = (row.sets_completed ?? []).filter { $0.done && $0.isWarmup != true }
                guard let first = done.first else { continue }
                sets += done.count
                for set in done {
                    volume += kilos(set.weight) * Double(max(0, set.reps))
                    for drop in set.drops ?? [] { volume += kilos(drop.weight) * Double(max(0, drop.reps)) }
                }
                let best = done.dropFirst().reduce(first) { top, set in
                    let a = kilos(set.weight), b = kilos(top.weight)
                    return a > b || (a == b && set.reps > top.reps) ? set : top
                }
                let kg = kilos(best.weight)
                let text = kg.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "es_ES")))
                exercises.append(Exercise(name: row.exercise_name, sets: done.count,
                                          best: kg > 0 ? "\(text)\u{00A0}kg\u{00A0}×\u{00A0}\(best.reps)" : "\(best.reps)\u{00A0}reps"))
            }
            guard !exercises.isEmpty else { return nil }
            let names = Set(exercises.map(\.name))
            var title = "Entreno", shared = 0
            for plan in plans {
                let common = (plan.exercises ?? []).filter { names.contains($0.name) }.count
                if common > shared || (common > 0 && common == shared && plan.day == String(key.dropFirst(11))) { shared = common; title = plan.day_title ?? plan.sessionName }
            }
            return RecentSession(id: key, date: String(key.prefix(10)), title: shared * 2 >= names.count ? title : "Entreno",
                                 volumeKg: volume, sets: sets, exercises: exercises)
        }
        return Array(sessions.sorted { $0.date > $1.date }.prefix(limit))
    }

    /// «Hoy», «Ayer» o «Lunes 21 dic».
    static func day(_ date: String) -> String {
        if date == LocalDate.string() { return "Hoy" }
        if date == LocalDate.daysAgo(1) { return "Ayer" }
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let value = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return date }
        let es = Locale(identifier: "es_ES")
        let month = value.formatted(.dateTime.month(.abbreviated).locale(es)).replacingOccurrences(of: ".", with: "")
        let text = "\(value.formatted(.dateTime.weekday(.wide).locale(es))) \(parts[2]) \(month)"
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// Todos tus entrenos en un calendario, en la hoja de la racha: al tocar un día, una línea dice qué hiciste; al entrar en ella, todo el detalle (`WorkoutCalendar.tsx`).
struct WorkoutCalendar: View {
    let userId: UUID?
    let plans: [DayPlan]
    /// Días que ya cuenta la racha: el mismo número en la cifra y en el calendario.
    let known: Set<String>

    private struct Done: Codable { let day: String; let date: String }
    private struct Saved: Codable { let rows: [RecentSession.Row]; let done: [Done] }
    private struct Picked: Identifiable { let id: String }
    @State private var sessions: [RecentSession] = []
    @State private var done: [Done] = []
    @State private var days: Set<String> = []
    /// El día tocado y, al entrar, el que se abre.
    @State private var shown: String?
    @State private var picked: Picked?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            StreakCalendar(days: known.union(days), selected: shown) { day in
                withAnimation(reduceMotion ? nil : .snappy) { shown = shown == day ? nil : day }
            }
            if let shown { summary(shown).transition(.opacity) }
        }
        .task { await load() }
        .sheet(item: $picked) { sheet($0.id) }
    }

    private func load() async {
        guard let userId else { return }
        let key = "workout-calendar|\(userId.uuidString.lowercased())"
        if days.isEmpty, let saved = Snapshots.load(Saved.self, key) { apply(saved) }
        let since = LocalDate.daysAgo(370)
        let fresh: [RecentSession.Row]? = try? await Backend.client.from("workout_logs")
            .select("exercise_name, day_label, logged_at, sets_completed").eq("user_id", value: userId).gte("logged_at", value: since)
            .order("logged_at", ascending: false).order("created_at", ascending: true).limit(1000).execute().value
        guard let fresh, !Task.isCancelled else { return }
        let completed = await TrainingRepo.completions(userId: userId, since: since)
        guard !Task.isCancelled else { return }
        let saved = Saved(rows: fresh, done: completed.map { Done(day: $0.day, date: String($0.date.prefix(10))) })
        apply(saved)
        Snapshots.save(saved, key)
    }

    private func apply(_ saved: Saved) {
        sessions = RecentSession.build(saved.rows, plans: plans)
        done = saved.done
        days = Set(sessions.map(\.date)).union(done.map(\.date))
    }

    /// Qué hiciste ese día, y nada más: el detalle se abre al tocarlo.
    private func summary(_ date: String) -> some View {
        let list = sessions.filter { $0.date == date }
        // Hecho sin series apuntadas (una actividad, un entreno marcado a mano): al menos, su nombre.
        var bare = list.isEmpty ? Set(done.filter { $0.date == date }.map { item in
            plans.first { $0.day == item.day }.map { $0.day_title ?? $0.sessionName } ?? "Entreno"
        }).sorted() : []
        if list.isEmpty, bare.isEmpty { bare = ["Entreno"] }
        return VStack(alignment: .leading, spacing: 0) {
            Divider().overlay(Palette.foreground.opacity(0.1)).padding(.bottom, 4)
            ForEach(list) { session in
                Button { Haptics.selection(); picked = Picked(id: date) } label: {
                    HStack(spacing: 12) {
                        HueTile(exercises: session.exercises.map(\.name), size: 48)
                        dayLine(session.title, date)
                        Spacer(minLength: 0)
                        DisclosureChevron().foregroundStyle(Palette.muted)
                    }
                    .padding(.vertical, 8).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityHint("Abre el detalle")
            }
            ForEach(bare, id: \.self) { dayLine($0, date).padding(.vertical, 12) }
        }
    }

    private func dayLine(_ title: String, _ date: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(1)
            Text(RecentSession.day(date)).font(.apFootnote).foregroundStyle(Palette.muted)
        }
    }

    private func sheet(_ date: String) -> some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(sessions.filter { $0.date == date }) { card($0) }
                }
                .padding(16)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(RecentSession.day(date))
            .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { picked = nil } } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func card(_ session: RecentSession) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(session.title).font(.apTitle3).foregroundStyle(Palette.foreground).accessibilityAddTraits(.isHeader)
            HStack(spacing: 32) {
                if session.volumeKg > 0 { stat("Volumen", "\(NumberText.grouped(session.volumeKg)) kg") }
                stat("Series", "\(session.sets)")
                stat("Ejercicios", "\(session.exercises.count)")
            }
            VStack(spacing: 12) {
                ForEach(session.exercises) { exercise in
                    HStack(spacing: 12) {
                        ExerciseThumb(url: image(exercise.name), size: 44, name: exercise.name, moves: false).accessibilityHidden(true)
                        Text("\(exercise.sets) × \(exercise.name)").font(.apSubhead).foregroundStyle(Palette.foreground)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(exercise.best).font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .surface(Radius.card)
    }

    private func image(_ name: String) -> String? {
        plans.lazy.flatMap { $0.exercises ?? [] }.first { $0.name == name }?.image_url
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.apCaption).foregroundStyle(Palette.muted)
            Text(value).font(.apSubhead.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.foreground)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Progreso: resumen, niveles, logros y amigos

struct HabitProgress {
    /// Lo último calculado de cada cuenta: al entrar en Progreso ya está hecho.
    @MainActor static var ready: [String: HabitProgress] = [:]

    struct ExerciseLevel: Identifiable { let id: String; let level: HabitRules.Level }
    var levels: [ExerciseLevel] = []
    var unlocked: [HabitRules.Achievement] = []
    var stats = HabitRules.Stats()
    /// Músculos trabajados en los últimos 30 días, de más a menos (0-1 respecto al que más).
    var muscles: [MuscleLoad] = []

    struct MuscleLoad: Identifiable { let id: String; let share: Double }

    /// Nivel de cada músculo (0 Bronce … 4 Diamante): el mejor de sus ejercicios contra tu primera marca. Sin kilos cuentan las
    /// repeticiones; todo músculo que trabajas está al menos en Bronce, también los que ayudan. Igual que `muscleRanks` en la web.
    var ranks: [String: Int] = [:]

    /// Lo que falta para el siguiente nivel de un músculo, con el ejercicio que más cerca está (`muscleSteps` en la web).
    struct Step { var level = 0; var progress = 0.0; var exercise: String? = nil; var text = "Entrénalo directo para subir" }
    var steps: [String: Step] = [:]

    static func muscleSteps(_ history: [String: [ExerciseEntry]]) -> [String: Step] {
        var out: [String: Step] = [:]
        for name in history.keys.sorted() {
            let days = (history[name] ?? []).sorted { $0.date < $1.date }
            guard !days.isEmpty else { continue }
            let kilos = days.compactMap(\.best1Rm)
            let marks = kilos.isEmpty ? days.compactMap(\.topReps).filter { $0 > 0 }.map { 1 + Double($0) / 30 } : kilos
            let muscles = musclesForExercise(name: name, muscleGroup: nil)
            if let first = marks.first, let best = marks.max(), let level = HabitRules.level(first: first, best: best) {
                var text = "Lo máximo, en \(name)"
                if let next = level.next {
                    let reps = max(1, Int(((first * HabitRules.levels[level.index + 1].ratio - best) * 30 - 1e-6).rounded(.up)))
                    let missing = kilos.isEmpty ? "\(reps) \(reps == 1 ? "repetición" : "repeticiones")"
                        : "\(NumberText.decimal(level.remainingKg, digits: level.remainingKg.rounded() == level.remainingKg ? 0 : 1)) kg"
                    text = "A \(missing) de \(next) en \(name)"
                }
                for muscle in muscles.primary {
                    if let old = out[muscle], old.exercise != nil, (old.level, old.progress) >= (level.index, level.progress) { continue }
                    out[muscle] = Step(level: level.index, progress: level.progress, exercise: name, text: text)
                }
            }
            for muscle in muscles.primary + muscles.synergists where out[muscle] == nil { out[muscle] = Step() }
        }
        return out
    }

    static func muscleRanks(_ history: [String: [ExerciseEntry]]) -> [String: Int] {
        var out: [String: Int] = [:]
        for (name, list) in history {
            guard !list.isEmpty else { continue }
            let days = list.sorted { $0.date < $1.date }
            let kilos = days.compactMap(\.best1Rm)
            let marks = kilos.isEmpty ? days.compactMap(\.topReps).filter { $0 > 0 }.map { 1 + Double($0) / 30 } : kilos
            let level = marks.first.flatMap { HabitRules.level(first: $0, best: marks.max() ?? $0)?.index } ?? 0
            let muscles = musclesForExercise(name: name, muscleGroup: nil)
            for muscle in muscles.primary { out[muscle] = max(out[muscle] ?? 0, level) }
            for muscle in muscles.synergists { out[muscle] = out[muscle] ?? 0 }
        }
        return out
    }

    /// Cada día con un ejercicio suma uno a sus músculos y medio a los que ayudan. Igual que `muscleLoads` en la web.
    static func muscleLoads(_ history: [String: [ExerciseEntry]], today: Date = Date()) -> [MuscleLoad] {
        let from = HabitRules.ymd(HabitRules.addDays(-29, today))
        var total: [String: Double] = [:]
        for (name, list) in history {
            let times = Double(Set(list.map { HabitRules.ymd($0.date) }).filter { $0 >= from }.count)
            guard times > 0 else { continue }
            let muscles = musclesForExercise(name: name, muscleGroup: nil)
            muscles.primary.forEach { total[$0, default: 0] += times }
            muscles.synergists.forEach { total[$0, default: 0] += times / 2 }
        }
        let top = total.values.max() ?? 1
        return total.map { MuscleLoad(id: $0.key, share: $0.value / top) }.sorted { $0.share != $1.share ? $0.share > $1.share : $0.id < $1.id }
    }

    static func build(history: [String: [ExerciseEntry]]) -> HabitProgress {
        let entries = history.flatMap { name, list in
            list.map { HabitRules.Entry(exercise: name, day: HabitRules.ymd($0.date), volumeKg: $0.volumeKg, best1Rm: $0.best1Rm) }
        }
        var levels: [(sessions: Int, item: ExerciseLevel)] = []
        for (name, list) in history {
            let marks = list.sorted { $0.date < $1.date }.compactMap(\.best1Rm)
            guard marks.count > 1, let first = marks.first, let best = marks.max(),
                  let level = HabitRules.level(first: first, best: best) else { continue }
            levels.append((marks.count, ExerciseLevel(id: name, level: level)))
        }
        levels.sort { $0.sessions != $1.sessions ? $0.sessions > $1.sessions : $0.item.id < $1.item.id }
        let stats = HabitRules.stats(entries, bestLevel: levels.map(\.item.level.index).max() ?? -1)
        var built = HabitProgress(levels: levels.prefix(5).map(\.item), unlocked: HabitRules.unlocked(stats), stats: stats,
                             muscles: muscleLoads(history))
        built.ranks = muscleRanks(history)
        built.steps = muscleSteps(history)
        return built
    }
}

/// Logros ya celebrados en este aparato: cada uno se anuncia una sola vez.
enum AchievementStore {
    private static func key(_ userId: String) -> String { "achievements-seen.\(userId)" }

    /// Los nuevos desde la última vez. La primera vez no se anuncia lo que ya se tenía.
    static func takeNew(_ unlocked: [HabitRules.Achievement], userId: String) -> [HabitRules.Achievement] {
        let stored = UserDefaults.standard.stringArray(forKey: key(userId))
        let seen = Set(stored ?? [])
        UserDefaults.standard.set(Array(seen.union(unlocked.map(\.id))).sorted(), forKey: key(userId))
        return stored == nil ? [] : unlocked.filter { !seen.contains($0.id) }
    }

    /// Los que ya tienes: los vistos en este móvil y los de tu historial.
    @MainActor static func owned(_ userId: String) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key(userId)) ?? []).union((HabitProgress.ready[userId]?.unlocked ?? []).map(\.id))
    }
}

/// Tarjeta de Progreso, siempre igual: título, dato a la derecha y su contenido a todo el ancho.
struct ProgressPanel<Content: View>: View {
    let title: String
    /// Icono de línea, suelto.
    var icon: String? = nil
    var detail: String? = nil
    /// El dato es la noticia: en tinta.
    var strong = false
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button { Haptics.selection(); action() } label: {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    if let icon {
                        Image(systemName: icon).font(.system(size: 19, weight: .regular)).foregroundStyle(Palette.foreground)
                            .frame(width: 26, height: 26).accessibilityHidden(true)
                    }
                    Text(title).font(.apHeadline).foregroundStyle(Palette.foreground)
                    Spacer()
                    if let detail { Text(detail).font((strong ? Font.apHeadline : .apSubhead).monospacedDigit()).foregroundStyle(strong ? Palette.foreground : Palette.muted) }
                    DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.7)).accessibilityHidden(true)
                }
                content
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(Radius.card)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
}

/// Cifra grande con su unidad y una línea debajo.
struct ProgressFigure: View {
    let value: String
    let unit: String
    var note: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value).font(.figure(size: 44)).monospacedDigit().foregroundStyle(Palette.foreground).contentTransition(.numericText())
                Text(unit).font(.apTitle3).foregroundStyle(Palette.muted)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            if let note { Text(note).font(.apSubhead).foregroundStyle(Palette.muted) }
        }
    }
}

/// Músculos con su barra, de más a menos trabajado.
private struct MuscleBars: View {
    let loads: [HabitProgress.MuscleLoad]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(loads) { load in
                VStack(alignment: .leading, spacing: 6) {
                    Text(load.id).font(.apSubhead).foregroundStyle(Palette.foreground).rowLine()
                    Capsule().fill(Palette.foreground.opacity(0.16)).frame(height: 5)
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in Capsule().fill(Palette.foreground.opacity(load.share >= 0.5 ? 1 : 0.5)).frame(width: max(5, geo.size.width * load.share)) }
                        }
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HabitProgressSection: View {
    let history: [String: [ExerciseEntry]]
    let userId: String?
    struct Mark { let name: String; let text: String }
    /// Tu mejor marca, en su widget; al tocar, todas.
    var mark: Mark? = nil
    var onMarks: () -> Void = {}
    @State private var built: HabitProgress?
    private var data: HabitProgress? { built ?? userId.flatMap { HabitProgress.ready[$0] } }
    @State private var celebrating: Celebration?
    @State private var panel: Panel?
    @State private var challenges: [Challenge] = []
    private var won: [HabitRules.Achievement] { challenges.filter { $0.done != nil }.reversed().map(\.medal) }

    private enum Panel: String, Identifiable {
        case muscles = "Músculos", achievements = "Logros"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 12) {
        // Tu cuerpo, lo primero: cada músculo del color de su nivel y qué tienes mejor.
        if let data, !data.muscles.isEmpty { musclesCard(data) }
        // Tu marca en un disco y tu último logro en una medalla. Los amigos viven en su icono, arriba.
        if let data {
            HStack(spacing: 12) {
                widget("Mejores marcas", action: onMarks) {
                    if let mark {
                        // «80 kg × 5» → «80» y «kg», grabados en el disco.
                        let parts = mark.text.split(whereSeparator: \.isWhitespace).map(String.init)
                        PlateArt(value: parts.first ?? "", unit: parts.count > 1 ? parts[1] : "")
                            .frame(width: 96, height: 96).frame(maxWidth: .infinity).padding(.bottom, 12)
                        Text(mark.text).font(.apHeadline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                        Text(mark.name).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1).padding(.top, 2)
                    } else {
                        Spacer(minLength: 0)
                        Text("Registra una serie con peso.").font(.apFootnote).foregroundStyle(Palette.muted)
                    }
                }
                widget("Logros", action: { panel = .achievements }) {
                    let total = HabitRules.achievements.count + won.count
                    // El que tienes más cerca: dice qué falta, no solo lo que ya está.
                    let next = HabitRules.achievements.filter { item in !data.unlocked.contains { $0.id == item.id } }
                        .max { HabitRules.value($0, data.stats) / $0.target < HabitRules.value($1, data.stats) / $1.target }
                    if let medal = won.first ?? data.unlocked.last ?? next {
                        MedalArt(achievement: medal, progress: won.isEmpty ? min(1, HabitRules.value(medal, data.stats) / medal.target) : 1)
                            .frame(width: 96, height: 96).frame(maxWidth: .infinity).padding(.bottom, 12)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("\(data.unlocked.count + won.count)").font(.apHeadline.monospacedDigit())
                        Text("de \(total)").font(.apHeadline.weight(.regular).monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                    Text(next.map { "Siguiente: \($0.title.lowercased())" } ?? "Todos conseguidos").font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                }
            }
        }
        }
        .task(id: history) {
            let source = history
            let built = await Task.detached(priority: .userInitiated) { HabitProgress.build(history: source) }.value
            guard !Task.isCancelled else { return }
            self.built = built
            if !built.ranks.isEmpty { await MuscleRank.publish(built.ranks) }
            await FriendShowcase.publish(built.unlocked)
            if let userId, !source.isEmpty { celebrating = Celebration(AchievementStore.takeNew(built.unlocked, userId: userId)) }
            // Los retos se dan por hechos solos en cuanto tus series lo dicen.
            guard let userId else { return }
            if challenges.isEmpty { challenges = ChallengeStore.local(userId) }
            let settled = Challenge.settle(await ChallengeStore.load(userId), source, today: LocalDate.string())
            guard !Task.isCancelled else { return }
            challenges = settled.list
            if !settled.fresh.isEmpty { ChallengeStore.save(settled.list, userId); celebrating = Celebration(settled.fresh.map(\.medal)) }
        }
        .sheet(item: $celebrating) { MedalReveal(items: $0.items) { celebrating = nil } }
        .sheet(item: $panel) { item in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let data {
                            switch item {
                            case .muscles: MuscleRanksView(ranks: data.ranks, steps: data.steps)
                            case .achievements:
                                VStack(alignment: .leading, spacing: 32) {
                                    if let userId { ChallengesSection(history: history, items: $challenges, userId: userId) }
                                    AchievementsGrid(stats: data.stats, won: won)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 12)
                }
                .background(Palette.background.ignoresSafeArea())
                .navigationTitle(item.rawValue)
                .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { panel = nil } } }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    /// Un widget cuadrado: título, dibujo y dato.
    private func widget(_ title: String, action: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        Button { Haptics.selection(); action() } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.apSubhead).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8).padding(.bottom, 8)
                content()
            }
            .foregroundStyle(Palette.foreground)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
            .surface(Radius.card).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.pressableCard(scale: 0.98))
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted)
            Text(value).font(.apSubhead.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func musclesCard(_ data: HabitProgress) -> some View {
        let sorted = data.ranks.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        return ProgressPanel(title: "Músculos", action: { panel = .muscles }) {
            HStack(spacing: 16) {
                if let level = MuscleRank.overall(data.ranks) {
                    HStack(spacing: 6) { RankBody(ranks: data.ranks); RankBody(ranks: data.ranks, back: true) }.frame(height: 190).fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(MuscleRank.names[level]).font(.apTitle2).lineLimit(1).minimumScaleFactor(0.7)
                            RankBadge(level: level, size: 96)
                        }
                        // Con todo al mismo nivel no hay un «más fuerte»: se dice lo que más entrenas.
                        if let best = sorted.first, best.value > (sorted.last?.value ?? 0) || sorted.count == 1 { fact("Lo más fuerte", best.key) }
                        else if let most = data.muscles.first { fact("Lo que más entrenas", most.id) }
                        if let last = sorted.last, sorted.count > 1, last.value < (sorted.first?.value ?? 0) { fact("Por mejorar", last.key) }
                    }
                    .foregroundStyle(Palette.foreground)
                } else {
                    bodyPair(data.muscles).frame(height: 156).fixedSize(horizontal: true, vertical: false)
                    MuscleBars(loads: Array(data.muscles.prefix(4)))
                }
                Spacer(minLength: 0)
            }
        }
    }

    /// Por delante y por detrás; lo más trabajado, en pleno.
    private func bodyPair(_ loads: [HabitProgress.MuscleLoad], accent: Color = Palette.brandGold) -> some View {
        let strong = loads.filter { $0.share >= 0.5 }.map(\.id), soft = loads.filter { $0.share < 0.5 }.map(\.id)
        return HStack(spacing: 8) {
            MuscleBodyFigure(back: false, primary: strong, synergists: soft, accent: accent)
            MuscleBodyFigure(back: true, primary: strong, synergists: soft, accent: accent)
        }
    }
}

/// Todos los logros a la vista: los conseguidos en dorado y los demás apagados, con lo que falta.
/// Todos los logros: su medalla, cuánto llevas y su barra. Los retos conseguidos, los primeros.
struct AchievementsGrid: View {
    let stats: HabitRules.Stats
    var won: [HabitRules.Achievement] = []
    @State private var story = false
    @State private var again: Celebration?

    var body: some View {
        let items = won + HabitRules.achievements
        VStack(alignment: .leading, spacing: 12) {
            Text("Logros").font(.apTitle3).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    let value = i < won.count ? item.target : HabitRules.value(item, stats)
                    let done = value >= item.target, progress = min(value / item.target, 1)
                    HStack(spacing: 12) {
                        // Una ganada se puede volver a ver.
                        MedalArt(achievement: item, progress: progress).frame(width: 64, height: 64)
                            .contentShape(Rectangle()).onTapGesture { if done { Haptics.selection(); again = Celebration([item]) } }
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(item.title).font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground).frame(maxWidth: .infinity, alignment: .leading)
                                if !done, item.target > 1 { Text(count(item, value)).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted) }
                            }
                            Text(item.detail).font(.apFootnote).foregroundStyle(Palette.muted)
                            if let reward = Reward.of(item.id) { Text(reward.line(done)).font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.foreground) }
                            GoalBar(progress: progress).padding(.top, 6)
                            if done, Reward.of(item.id)?.kind == .card {
                                Button("Ver mi tarjeta") { Haptics.selection(); story = true }
                                    .font(.apSubhead.weight(.semibold)).buttonStyle(.plain).foregroundStyle(Palette.foreground)
                                    .padding(.horizontal, 16).frame(minHeight: 40).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.top, 10)
                            }
                        }
                    }
                    .padding(.vertical, 14)
                    .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                    .accessibilityElement(children: Reward.of(item.id)?.kind == .card && done ? .contain : .ignore)
                    .accessibilityLabel("\(item.title). \(item.detail). \(done ? "Conseguido" : "Pendiente, \(count(item, value))")")
                }
            }
            .padding(.horizontal, 16).surface(Radius.card)
        }
        .sheet(item: $again) { MedalReveal(items: $0.items) { again = nil } }
        .sheet(isPresented: $story) { WorkoutCardsView(cards: [.story(stats)], title: "Mi historia").padding(.top, 24).background(Palette.background) }
    }

    private func count(_ item: HabitRules.Achievement, _ value: Double) -> String {
        item.kind == .level ? "Vas por \(HabitRules.levels[min(max(stats.bestLevel, 0), 4)].name)"
            : "\(NumberText.grouped(value.rounded(.down))) de \(NumberText.grouped(item.target))\(item.kind == .volume || item.id == "f_bestia" ? " kg" : "")"
    }
}

/// La barra de un logro o de un reto.
struct GoalBar: View {
    let progress: Double
    var body: some View {
        GeometryReader { geo in
            Capsule().fill(Palette.foreground.opacity(0.1))
                .overlay(alignment: .leading) { Capsule().fill(Palette.brandGold).frame(width: geo.size.width * min(max(progress, 0), 1)) }
        }
        .frame(height: 6).accessibilityHidden(true)
    }
}

/// «Tus retos»: los que tienes en marcha, uno que escribes tú y los que te proponemos (`Challenges.tsx` en la web).
struct ChallengesSection: View {
    let history: [String: [ExerciseEntry]]
    @Binding var items: [Challenge]
    let userId: String
    @State private var input = ""
    @State private var message: String?
    @State private var removing: Challenge?
    @FocusState private var writing: Bool

    private var today: String { LocalDate.string() }
    private static let known = TrainingRepo.builtinTemplates.flatMap { $0.days.flatMap { ($0.exercises ?? []).map(\.name) } }

    var body: some View {
        let open = items.filter { $0.done == nil }, ideas = Challenge.suggest(history, active: items)
        VStack(alignment: .leading, spacing: 12) {
            Text("Tus retos").font(.apTitle3).accessibilityAddTraits(.isHeader)
            if !open.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(open.enumerated()), id: \.element.id) { i, item in
                        row(item).overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                    }
                }
                .padding(.horizontal, 16).surface(Radius.card)
            }
            if open.count >= Challenge.limit {
                Text("Tienes \(Challenge.limit) en marcha. Termina o quita uno para ponerte otro.").font(.apFootnote).foregroundStyle(Palette.muted)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        TextField("100 kg en press banca", text: $input).textFieldStyle(.plain).focused($writing)
                            .submitLabel(.done).onSubmit(write)
                            .padding(.horizontal, 16).frame(minHeight: 48).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .accessibilityLabel("Tu reto")
                        Button("Añadir", action: write)
                            .font(.apSubhead.weight(.semibold)).buttonStyle(.plain).foregroundStyle(Palette.foreground)
                            .padding(.horizontal, 18).frame(minHeight: 48).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .disabled(short).opacity(short ? 0.5 : 1)
                    }
                    if let message { Text(message).font(.apFootnote).foregroundStyle(Palette.muted).padding(.top, 8) }
                    if !ideas.isEmpty {
                        Text("Para ti, por lo que entrenas").font(.apFootnote).foregroundStyle(Palette.muted).padding(.top, 16).padding(.bottom, 4)
                        ForEach(Array(ideas.enumerated()), id: \.element.title) { i, idea in
                            Button { _ = add(idea) } label: {
                                HStack(spacing: 12) {
                                    MedalArt(achievement: idea.medal, progress: 0).frame(width: 56, height: 56)
                                    Text(idea.title).font(.apBody).frame(maxWidth: .infinity, alignment: .leading)
                                    Image(systemName: "plus").font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
                                }
                                .foregroundStyle(Palette.foreground).padding(.vertical, 10).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityHint("Añade este reto")
                            .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                        }
                    }
                }
                .padding(16).surface(Radius.card)
            }
        }
    }

    private var short: Bool { input.trimmingCharacters(in: .whitespaces).count < 3 }

    private func row(_ item: Challenge) -> some View {
        let value = item.value(history), progress = min(value / item.target, 1)
        return HStack(spacing: 12) {
            MedalArt(achievement: item.medal, progress: progress).frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title).font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground)
                if item.kind != .manual { GoalBar(progress: progress) }
                Text(item.progressText(value)).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                if item.kind == .manual {
                    Button("Lo he hecho") {
                        Haptics.success()
                        save(items.map { var next = $0; if next.id == item.id { next.done = today }; return next })
                    }
                    .buttonStyle(PillButtonStyle(kind: .secondary, height: 44)).fixedSize()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { removing = item } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).frame(width: 36, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).foregroundStyle(Palette.muted).accessibilityLabel("Quitar «\(item.title)»")
                // En su propio botón: iOS lo abre desde donde cuelga, y en la lista salía arriba del todo.
                .confirmationDialog("¿Quitar este reto?", isPresented: Binding(get: { removing?.id == item.id }, set: { if !$0 { removing = nil } })) {
                    Button("Quitar «\(item.title)»", role: .destructive) { save(items.filter { $0.id != item.id }) }
                }
        }
        .padding(.vertical, 14)
    }

    private func write() {
        guard let draft = Challenge.parse(input, exercises: Array(history.keys).sorted() + Self.known) else { message = "Escribe tu reto, por ejemplo «100 kg en press banca»."; return }
        if add(draft) { input = ""; writing = false }
    }

    private func add(_ draft: Challenge) -> Bool {
        var next = draft
        next.from = today
        if next.kind != .manual, next.value(history) >= next.target { message = "Eso ya lo has hecho. Ponte uno más alto."; Haptics.error(); return false }
        message = nil
        Haptics.selection()
        save(items + [next])
        return true
    }

    private func save(_ list: [Challenge]) { withAnimation(.snappy) { items = list }; ChallengeStore.save(list, userId) }
}

/// Medalla con su cinta: la de tu último logro; si aún no hay, la que tienes más cerca, apagada y con su avance (`MedalArt` en la web).
struct MedalArt: View {
    let achievement: HabitRules.Achievement
    let progress: Double
    /// El reverso: lo que se gana, en vez de la cifra.
    var reward: Reward? = nil

    var body: some View {
        let done = progress >= 1
        GeometryReader { geo in
            let k = min(geo.size.width, geo.size.height) / 96
            ZStack {
                Self.strip([(22, 2), (41, 2), (57, 34), (41, 42)], k).fill(Color(red: 0.545, green: 0.514, blue: 0.439))
                Self.strip([(74, 2), (55, 2), (39, 34), (55, 42)], k).fill(Color(red: 0.659, green: 0.624, blue: 0.541))
                ZStack {
                    Circle().fill(done ? Palette.brandGold : Palette.secondary)
                    Circle().stroke(done ? Color.black.opacity(0.25) : Palette.foreground.opacity(0.1), lineWidth: 1.5 * k).padding(5.5 * k)
                    if !done, progress > 0 {
                        Circle().trim(from: 0, to: progress).stroke(Palette.brandGold, style: StrokeStyle(lineWidth: 3 * k, lineCap: .round))
                            .rotationEffect(.degrees(-90)).padding(1.5 * k)
                    }
                    if let reward { prize(reward, k) } else {
                    Text(HabitRules.badge(achievement)).font(.inter(size: 26 * k, weight: .bold)).lineLimit(1).minimumScaleFactor(0.35)
                        .foregroundStyle(done ? Color(red: 0.09, green: 0.086, blue: 0.067) : Palette.muted)
                        .frame(width: 46 * k)
                    }
                }
                .frame(width: 66 * k, height: 66 * k).position(x: 48 * k, y: 61 * k)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func prize(_ reward: Reward, _ k: CGFloat) -> some View {
        if let image = reward.image {
            let side = (reward.kind == .face ? 48 : 36) * k
            Image(image).resizable().scaledToFill().frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: reward.kind == .face ? side / 2 : side * 0.224, style: .continuous))
        } else {
            Image(systemName: reward.kind == .sound ? "waveform" : "chart.bar.doc.horizontal").font(.system(size: 28 * k, weight: .semibold)).foregroundStyle(Color(red: 0.09, green: 0.086, blue: 0.067))
        }
    }

    private static func strip(_ points: [(CGFloat, CGFloat)], _ k: CGFloat) -> Path {
        Path { p in
            p.addLines(points.map { CGPoint(x: $0.0 * k, y: $0.1 * k) })
            p.closeSubpath()
        }
    }
}

/// Un disco de gimnasio con tu mejor marca grabada (`PlateArt` en la web).
struct PlateArt: View {
    let value: String
    let unit: String

    private static let edge = Color(red: 0.357, green: 0.341, blue: 0.298)

    var body: some View {
        GeometryReader { geo in
            let k = min(geo.size.width, geo.size.height) / 96
            ZStack {
                Circle().fill(Color(red: 0.271, green: 0.259, blue: 0.227)).padding(2 * k)
                Circle().fill(Color(red: 0.208, green: 0.196, blue: 0.173)).overlay(Circle().stroke(Self.edge, lineWidth: k)).padding(6 * k)
                // Las cuatro asas.
                ForEach(0..<4, id: \.self) { i in
                    Circle().trim(from: 0.0825, to: 0.1675)
                        .stroke(Color(red: 0.106, green: 0.102, blue: 0.086), style: StrokeStyle(lineWidth: 5 * k, lineCap: .round))
                        .padding(12 * k).rotationEffect(.degrees(Double(i) * 90))
                }
                Circle().fill(Color(red: 0.149, green: 0.141, blue: 0.122)).overlay(Circle().stroke(Self.edge, lineWidth: k)).padding(20 * k)
                VStack(spacing: 0) {
                    Text(value).font(.inter(size: 25 * k, weight: .bold).monospacedDigit()).foregroundStyle(Color(red: 0.961, green: 0.941, blue: 0.91))
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(unit).font(.inter(size: 10 * k, weight: .semibold)).foregroundStyle(Color(red: 0.667, green: 0.718, blue: 0.463))
                }
                .frame(width: 48 * k)
            }
        }
        .accessibilityHidden(true)
    }
}

extension Reward {
    /// Su miniatura, si es algo que se ve.
    var image: String? { switch kind { case .icon: AvatarChoice(rawValue: id)?.image ?? "icono-\(id)"; case .face: "cara-\(id)"; case .sound, .card: nil } }
    /// Dónde se usa (`rewardPlace` en la web).
    var place: String {
        switch kind {
        case .icon: "Un icono para la app. Está en Ajustes, Apariencia."
        case .face: "Una foto para tu perfil. Póntela en Ajustes, tocando tu nombre."
        case .sound: "Un sonido para el final del descanso. Está en Ajustes, Tu forma de entrenar."
        case .card: "Todo lo que llevas, en una tarjeta para compartir. Está en Progreso, Logros."
        }
    }
}

/// Las dos caras de la medalla: gira de verdad, y la de atrás solo se ve cuando toca.
private struct MedalCoin: View, Animatable {
    let achievement: HabitRules.Achievement
    let reward: Reward?
    var angle: Double
    var animatableData: Double { get { angle } set { angle = newValue } }

    var body: some View {
        let back = reward != nil && cos(angle * .pi / 180) < 0
        MedalArt(achievement: achievement, progress: 1, reward: back ? reward : nil)
            .rotation3DEffect(.degrees(back ? 180 : 0), axis: (0, 1, 0))
            .rotation3DEffect(.degrees(angle), axis: (0, 1, 0), perspective: 0.45)
    }
}

/// Una medalla recién ganada: sale, se da la vuelta y detrás está lo que has desbloqueado (`MedalReveal` en la web).
/// Si has ganado varias, una detrás de otra.
struct MedalReveal: View {
    let items: [HabitRules.Achievement]
    let onDone: () -> Void
    @State private var index = 0
    @State private var shown = false
    @State private var angle = 0.0
    @State private var told = false
    @State private var worn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var item: HabitRules.Achievement { items[min(index, items.count - 1)] }
    private var reward: Reward? { Reward.of(item.id) }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            MedalCoin(achievement: item, reward: reward, angle: angle)
                .frame(width: 240, height: 240)
                .scaleEffect(shown ? 1 : 0.82).offset(y: shown ? 0 : -40).opacity(shown ? 1 : 0)
                .contentShape(Rectangle())
                .onTapGesture { if reward != nil, shown { Haptics.tap(); turn(told: !told) } }
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(told ? "Has desbloqueado" : item.badge == nil ? "Logro conseguido" : "Reto conseguido").font(.apSubhead).foregroundStyle(Palette.muted)
                Text(told ? reward?.title ?? item.title : item.title).font(.heading(30, relativeTo: .title)).foregroundStyle(Palette.foreground).accessibilityAddTraits(.isHeader)
                Text(told ? reward?.place ?? item.detail : item.detail).font(.apBody).foregroundStyle(Palette.muted)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 320, minHeight: 130, alignment: .top)
            .id("\(index)\(told)").transition(.opacity)
            .opacity(shown ? 1 : 0)
            .padding(.top, 24)
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                if told, let reward, wearable(reward) {
                    Button(worn ? "Puesto" : "Ponérmelo ahora") { wear(reward) }
                        .font(.apBody.weight(.semibold)).buttonStyle(.plain).foregroundStyle(worn ? Palette.muted : Palette.foreground)
                        .frame(maxWidth: .infinity, minHeight: 50).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .disabled(worn).transition(.opacity)
                }
                Button(index == items.count - 1 ? "Seguir" : "La siguiente") {
                    Haptics.tap()
                    RestAlarm.stop()
                    if index == items.count - 1 { onDone() } else { shown = false; angle = 0; told = false; worn = false; index += 1 }
                }
                .buttonStyle(.pill)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background.ignoresSafeArea())
        .task(id: index) {
            Haptics.success()
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.6)) { shown = true }
            guard reward != nil else { return }
            do { try await Task.sleep(for: .seconds(reduceMotion ? 1.2 : 0.9)) } catch { return }
            if !told { turn(told: true) }
        }
    }

    private func turn(told next: Bool) {
        withAnimation(reduceMotion ? nil : .timingCurve(0.45, 0.05, 0.2, 1, duration: 1.1)) { angle += 180 }
        withAnimation(.easeInOut(duration: 0.3).delay(reduceMotion ? 0 : 0.6)) { told = next }
        if next { Task { try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 0.55)); Haptics.success() } }
    }

    private func wearable(_ reward: Reward) -> Bool {
        #if os(iOS)
        reward.kind == .sound || (reward.kind == .icon && UIApplication.shared.supportsAlternateIcons)
        #else
        reward.kind == .sound
        #endif
    }

    private func wear(_ reward: Reward) {
        Haptics.selection()
        if reward.kind == .sound {
            UserDefaults.standard.set(reward.id, forKey: RestAlarm.soundKey)
            RestAlarm.play(reward.id)
            withAnimation { worn = true }
            return
        }
        #if os(iOS)
        Task {
            guard (try? await UIApplication.shared.setAlternateIconName(AppIconChoice(rawValue: reward.id)?.appIcon)) != nil else { Haptics.error(); return }
            AppLook.chosenByUser()
            withAnimation { worn = true }
        }
        #endif
    }
}

/// Las medallas que se enseñan ahora, para una hoja.
struct Celebration: Identifiable {
    let items: [HabitRules.Achievement]
    var id: String { items.map(\.id).joined() }
    init?(_ items: [HabitRules.Achievement]) { if items.isEmpty { return nil }; self.items = Array(items.suffix(3)) }
}

/// Administración → «Probar las medallas»: todas, y al tocar una se ve como al ganarla (`MedalTester` en la web). No se gana nada.
struct MedalTester: View {
    @State private var testing: Celebration?
    @Environment(\.dismiss) private var dismiss
    /// Un reto tuyo también tiene su medalla, sin premio detrás.
    private let items = HabitRules.achievements + [.init(id: "reto", title: "Un reto tuyo", detail: "100 kg en press banca", kind: .level, target: 100, badge: "100")]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12, alignment: .top)], spacing: 20) {
                    ForEach(items) { item in
                        Button { Haptics.selection(); testing = Celebration([item]) } label: {
                            VStack(spacing: 8) {
                                MedalArt(achievement: item, progress: 1).frame(width: 84, height: 84)
                                Text(item.title).font(.apFootnote).foregroundStyle(Palette.foreground).multilineTextAlignment(.center).lineLimit(2)
                            }
                            .frame(maxWidth: .infinity).contentShape(Rectangle())
                        }
                        .buttonStyle(.pressableCard(scale: 0.94))
                    }
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Probar las medallas")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
        .sheet(item: $testing) { MedalReveal(items: $0.items) { testing = nil } }
    }
}

// MARK: - Amigos

/// Solo aparece si el servidor ya tiene la función (`20261228170000_friends.sql`); si no, no se enseña nada.
/// Un puesto del ranking de la semana (`get_friend_ranking`): días entrenados desde el lunes, nada más.
struct Ranked: Decodable, Identifiable {
    let user_id: UUID; let name: String; let workouts: Int; let is_me: Bool
    var id: UUID { user_id }

    /// El de la semana, para los avisos: vacío sin Plus o si el servidor no responde.
    static func load() async -> [Ranked] {
        guard let board = await RankBoard.load() else { return [] }
        return board.ranking(.week, await Face.load())
    }
}

/// El ranking por días entrenados de tus amigos o de un grupo (`RankBoard` en la web; `20261231237000_social_plus.sql`).
struct RankBoard: Decodable, Equatable {
    enum Period: Int, CaseIterable {
        case week, month, total
        var label: String { ["Semana", "Mes", "Siempre"][rawValue] }
        var title: String { ["Esta semana", "Este mes", "Desde siempre"][rawValue] }
        /// Lo que queda, contando hoy; «Siempre» no acaba.
        func left(_ now: Date = Date()) -> String {
            switch self {
            case .week: return Ranked.weekLeft(now)
            case .total: return ""
            case .month:
                let calendar = Calendar.current
                let days = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
                let left = days - calendar.component(.day, from: now) + 1
                return left == 1 ? "Acaba hoy" : "Quedan \(left) días"
            }
        }
    }
    /// En qué se compite: los días que entrenas, los niveles que sumas entre todos tus músculos (Bronce, 1; Diamante, 5) o tus medallas (`RANK_METRICS` en la web).
    enum Metric: Int, CaseIterable {
        case days, muscles, medals
        var label: String { ["Días", "Músculos", "Medallas"][rawValue] }
        var title: String { ["", "Niveles de todos los músculos", "Medallas ganadas"][rawValue] }
        var none: String { ["Nadie ha entrenado aún. Quien empiece se pone arriba.", "Nadie tiene niveles aún. Salen al entrenar.", "Nadie tiene medallas aún. Quien gane la primera se pone arriba."][rawValue] }
        func unit(_ n: Int) -> String { n == 1 ? ["día", "nivel", "medalla"][rawValue] : ["días", "niveles", "medallas"][rawValue] }
    }
    struct Row: Decodable, Equatable {
        let user_id: UUID; let is_me: Bool; let week: Int; let month: Int; let total: Int; let last_week: Int
        /// Solo si el servidor ya los cuenta.
        var muscles: Int? = nil; var medals: Int? = nil
        func days(_ period: Period) -> Int { period == .week ? week : period == .month ? month : total }
    }
    /// Falso: es de Plus y no llega ninguna cifra.
    let plus: Bool
    let rows: [Row]

    /// `nil` si el servidor aún no tiene la función: no se enseña nada.
    static func load(_ group: UUID? = nil) async -> RankBoard? {
        var params = ["p_today": LocalDate.string()]
        if let group { params["p_group"] = group.uuidString }
        return try? await Backend.client.rpc("social_ranking", params: params).execute().value
    }

    private static func name(_ id: UUID, _ faces: [Face]) -> String { faces.first { $0.friend_id == id }?.name ?? "Tu amigo" }

    var counts: Bool { rows.contains { $0.muscles != nil } }

    /// De más a menos; a igualdad, por nombre.
    func ranking(_ period: Period, _ faces: [Face], _ metric: Metric = .days) -> [Ranked] {
        let list: [Ranked] = rows.map { Ranked(user_id: $0.user_id, name: Self.name($0.user_id, faces), workouts: metric == .days ? $0.days(period) : (metric == .muscles ? $0.muscles : $0.medals) ?? 0, is_me: $0.is_me) }
        return list.sorted { a, b in a.workouts != b.workouts ? a.workouts > b.workouts : a.name.localizedCompare(b.name) == .orderedAscending }
    }

    /// Quién ganó la semana pasada; `nil` si nadie entrenó (`lastWeekLine` en la web).
    func lastWeek(_ faces: [Face]) -> String? {
        let best = rows.map(\.last_week).max() ?? 0
        guard best > 0, rows.count > 1 else { return nil }
        let won: [Row] = rows.filter { $0.last_week == best }
        let others: [String] = won.filter { !$0.is_me }.map { String(Self.name($0.user_id, faces).split(separator: " ").first ?? "tu amigo") }.sorted()
        let mine = won.contains { $0.is_me }, days = Ranked.days(best)
        if won.count == 1 { return mine ? "La semana pasada ganaste tú, con \(days)." : "La semana pasada ganó \(others[0]), con \(days)." }
        if won.count == 2 { return mine ? "La semana pasada empatasteis tú y \(others[0]), con \(days)." : "La semana pasada empataron \(others[0]) y \(others[1]), con \(days)." }
        return "La semana pasada empataron \(won.count) personas, con \(days)."
    }
}

/// Sin Plus, en el sitio del ranking y la comparación: qué es y dónde se ve (`SocialPlusCard` en la web).
struct SocialPlusCard: View {
    enum Place: String {
        case friends = "Quién entrena más, quién sube más sus músculos y quién tiene más medallas."
        case group = "Quién va primero en días, en músculos y en medallas."
        case versus = "Compara tus músculos con los suyos, uno a uno."
    }
    let place: Place
    /// Con nombres, habla de vosotros.
    var names: [String] = []
    /// Ya con Plus, se vuelve a pedir lo que faltaba.
    var onClose: () async -> Void = {}
    @State private var open = false

    private var line: String {
        guard place != .group, let against = PlusFacts.rivals(names) else { return place.rawValue }
        return place == .versus ? "\(against): quién gana en cada músculo y por cuántos niveles."
            : "\(against): quién entrena más, quién gana en cada músculo y quién tiene más medallas."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text("Ranking y músculos").font(.apTitle3).accessibilityAddTraits(.isHeader); Spacer(); PlusBadge() }
            Text(line).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            Button("Ver Autopilot Plus") { Haptics.tap(); open = true }.buttonStyle(.pillSecondary).padding(.top, 12)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
        .sheet(isPresented: $open, onDismiss: { Task { await onClose() } }) { PlusView() }
    }
}

// MARK: - Bloquear y denunciar

/// Lo mismo que `safety.ts` en la web.
enum Safety {
    struct Blocked: Decodable, Identifiable, Equatable { let user_id: UUID; let name: String; var id: UUID { user_id } }
    /// A quién se denuncia: una persona, un grupo o una persona dentro de un grupo.
    struct Target: Identifiable { let name: String; var user: UUID?; var group: UUID?; /** El mensaje del chat. */ var chat: UUID?; var id: String { "\(user?.uuidString ?? "")-\(group?.uuidString ?? "")-\(chat?.uuidString ?? "")" } }
    static let reasons: [(id: String, title: String)] = [("offensive", "Es ofensivo"), ("harass", "Me molesta"), ("fake", "Se hace pasar por otro"), ("other", "Otra cosa")]
    static let blockHint = "Dejáis de ser amigos, no os veis en los grupos y no puede volver a pedírtelo. No se lo decimos."

    static func block(_ user: UUID, _ on: Bool = true) async -> Bool {
        struct Params: Encodable { let p_user: UUID; let p_on: Bool }
        return (try? await Backend.client.rpc("block_user", params: Params(p_user: user, p_on: on)).execute().value) ?? false
    }
    /// Vacío también si el servidor aún no tiene la función.
    static func blocks() async -> [Blocked] { (try? await Backend.client.rpc("my_blocks").execute().value) ?? [] }
    static func report(_ reason: String, _ message: String, _ target: Target) async -> Bool {
        struct Params: Encodable { let p_reason: String; let p_message: String; let p_user: UUID?; let p_group: UUID?; let p_chat: UUID? }
        let text = String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600))
        return (try? await Backend.client.rpc("report_abuse", params: Params(p_reason: reason, p_message: text, p_user: target.user, p_group: target.group, p_chat: target.chat)).execute().value) ?? false
    }
}

/// Denunciar a alguien o a un grupo (`ReportSheet.tsx` en la web).
struct ReportSheet: View {
    let target: Safety.Target
    var onBlocked: () async -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var reason: String?
    @State private var text = ""
    @State private var block = true
    @State private var busy = false
    @State private var sent = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if sent { Text("Gracias. Lo revisamos cuanto antes.").font(.apTitle3).frame(maxWidth: .infinity, minHeight: 160) } else { form }
                }
                .padding(20)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Denunciar a \(target.name)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder private var form: some View {
        Text("Lo revisamos nosotros. La otra persona no se entera.").font(.apSubhead).foregroundStyle(Palette.muted)
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
            ForEach(Safety.reasons, id: \.id) { item in choice(item.id, item.title) }
        }
        TextField("Cuéntanos más, si quieres", text: $text, axis: .vertical).lineLimit(3...6).textFieldStyle(.plain)
            .padding(16).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        if target.user != nil {
            Toggle(isOn: $block) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bloquear también").font(.apBody)
                    Text("Dejáis de ser amigos y no os veis en los grupos.").font(.apFootnote).foregroundStyle(Palette.muted)
                }
            }
            .tint(Palette.brandGold)
        }
        Button(busy ? "Enviando…" : "Enviar", action: send).buttonStyle(.pill).disabled(reason == nil || busy)
        if failed { Text("No se pudo enviar. Inténtalo de nuevo.").font(.apFootnote).foregroundStyle(Palette.muted) }
    }

    private func choice(_ id: String, _ title: String) -> some View {
        let on = reason == id
        return Button { Haptics.selection(); reason = id } label: {
            Text(title).font(.apSubhead.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundStyle(on ? Palette.background : Palette.foreground)
                .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Palette.foreground : Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func send() {
        guard let reason else { return }
        busy = true; failed = false
        Task {
            guard await Safety.report(reason, text, target) else { busy = false; failed = true; Haptics.error(); return }
            var blocked = false
            if block, let user = target.user { blocked = await Safety.block(user) }
            busy = false; Haptics.success()
            withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.3)) { sent = true }
            A11y.announce("Gracias. Lo revisamos cuanto antes.")
            try? await Task.sleep(for: .seconds(1.2))
            dismiss()
            if blocked { await onBlocked() }
        }
    }
}

/// El nombre completo y la cara de cada amigo, y lo tuyo (`get_friend_faces`); `visible`, si los demás ven lo tuyo.
struct Face: Decodable {
    let friend_id: UUID; let name: String?; let avatar_url: String?; let is_me: Bool; let visible: Bool

    /// Vacío si el servidor aún no tiene la función: se ven las iniciales.
    static func load() async -> [Face] { (try? await Backend.client.rpc("get_friend_faces").execute().value) ?? [] }
}

/// Si tus amigos no ven tu nombre o tu foto, un botón para enseñarlos (los dos interruptores de Tu perfil).
struct ShowMyFace: View {
    let faces: [Face]
    let hasFriends: Bool
    let onDone: () async -> Void
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        if hasFriends, let me = faces.first(where: \.is_me), !me.visible {
            VStack(alignment: .leading, spacing: 8) {
                Button("Que mis amigos vean mi nombre y mi foto") {
                    busy = true
                    Task {
                        do {
                            try await Backend.client.from("profiles").update(["name_public": true, "avatar_public": true]).eq("user_id", value: me.friend_id).execute()
                            Haptics.success(); failed = false
                            await onDone()
                        } catch { failed = true; Haptics.error() }
                        busy = false
                    }
                }
                .buttonStyle(.pillSecondary).disabled(busy)
                if failed { Text("No se pudo cambiar. Inténtalo de nuevo.").font(.apFootnote).foregroundStyle(Palette.muted) }
            }
        }
    }
}

extension Ranked {
    private var first: String { String(name.split(separator: " ").first ?? "tu amigo") }
    static func days(_ n: Int) -> String { "\(n) \(n == 1 ? "día" : "días")" }

    /// Cómo vas y qué te falta, en una frase (`rankingLine` en la web).
    static func line(_ list: [Ranked], _ metric: RankBoard.Metric = .days) -> String {
        func count(_ n: Int) -> String { "\(n) \(metric.unit(n))" }
        guard let me = list.first(where: \.is_me) else { return "" }
        let others = list.filter { !$0.is_me }
        guard !others.isEmpty else { return "" }
        if list.allSatisfy({ $0.workouts == 0 }) { return metric.none }
        if let ahead = others.filter({ $0.workouts > me.workouts }).min(by: { ($0.workouts, $0.name) < ($1.workouts, $1.name) }) {
            let gap = ahead.workouts - me.workouts
            return "Te \(gap == 1 ? "falta" : "faltan") \(count(gap)) para alcanzar a \(ahead.first)."
        }
        let tied = others.filter { $0.workouts == me.workouts }
        if let one = tied.first { return tied.count == 1 ? "Vas primero, empatas con \(one.first)." : "Vas primero, con empate." }
        return "Vas primero, con \(count(me.workouts - (others.map(\.workouts).max() ?? 0))) de ventaja."
    }

    /// Lo que queda de semana, contando hoy.
    static func weekLeft(_ now: Date = Date()) -> String {
        let left = 7 - (Calendar.current.component(.weekday, from: now) + 5) % 7
        return left == 1 ? "Acaba hoy" : "Quedan \(left) días"
    }
}

/// El ranking por días entrenados, en la semana, el mes o siempre; tocar a un amigo os compara (`RankingCard` en la web).
struct RankingCard: View {
    let board: RankBoard
    let faces: [Face]
    /// En un grupo hay quien no es amigo tuyo: ese no se abre.
    var opens: (UUID) -> Bool = { _ in true }
    let onOpen: (UUID) -> Void
    @State private var period = RankBoard.Period.week
    @State private var chosen = 0
    private var metric: RankBoard.Metric { RankBoard.Metric(rawValue: chosen) ?? .days }
    private var ranking: [Ranked] { board.ranking(period, faces, metric) }

    var body: some View {
        let ranking = self.ranking
        return VStack(alignment: .leading, spacing: 0) {
            // Un servidor de antes solo cuenta los días.
            if board.counts { SegmentedPill(options: RankBoard.Metric.allCases.map(\.label), selection: $chosen).padding(.bottom, 16) }
            if metric == .days {
                HStack(alignment: .firstTextBaseline) {
                    Menu {
                        Picker("Periodo", selection: $period) { ForEach(RankBoard.Period.allCases, id: \.self) { Text($0.title).tag($0) } }
                    } label: {
                        HStack(spacing: 5) {
                            Text(period.title).font(.apTitle3)
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.muted).accessibilityHidden(true)
                        }
                        .foregroundStyle(Palette.foreground).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).padding(.vertical, -10)
                    Spacer()
                    Text(period.left()).font(.apFootnote).foregroundStyle(Palette.muted)
                }
            } else { Text(metric.title).font(.apTitle3).accessibilityAddTraits(.isHeader) }
            Text(Ranked.line(ranking, metric)).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true).padding(.top, 4).padding(.bottom, 8)
            ForEach(Array(ranking.enumerated()), id: \.element.id) { i, item in
                // Sin `disabled`: apagaba tu propia fila justo en tu ranking.
                Button { Haptics.selection(); onOpen(item.user_id) } label: { row(item) }
                    .buttonStyle(.plain).allowsHitTesting(!item.is_me && opens(item.user_id))
                    .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                    .accessibilityHint(item.is_me || !opens(item.user_id) ? "" : "Os compara músculo a músculo")
            }
            if metric == .days, period == .week, let last = board.lastWeek(faces) {
                Text(last).font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                    .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
            }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 8).surface(Radius.card)
    }

    private func row(_ item: Ranked) -> some View {
        let place = 1 + ranking.filter { $0.workouts > item.workouts }.count
        return HStack(spacing: 12) {
            Text("\(place)").font(.figure(size: 20)).foregroundStyle(place == 1 && item.workouts > 0 ? Palette.brandGold : Palette.muted).frame(width: 24)
            AvatarView(name: item.name.replacingOccurrences(of: "@", with: ""), url: faces.first { $0.friend_id == item.user_id }?.avatar_url, size: 40)
            Text(item.is_me ? "Tú" : item.name).font(.apBody.weight(item.is_me ? .bold : .semibold)).foregroundStyle(Palette.foreground).rowLine()
                .frame(maxWidth: .infinity, alignment: .leading)
            (Text("\(item.workouts)").font(.apHeadline).foregroundColor(Palette.foreground) + Text(" \(metric.unit(item.workouts))").font(.apSubhead).foregroundColor(Palette.muted))
                .monospacedDigit().fixedSize()
            DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6)).opacity(item.is_me || !opens(item.user_id) ? 0 : 1).accessibilityHidden(true)
        }
        .frame(minHeight: 60).contentShape(Rectangle())
        .accessibilityElement(children: .combine).accessibilityLabel("Puesto \(place), \(item.is_me ? "tú" : item.name), \(item.workouts) \(metric.unit(item.workouts))")
    }
}

/// Un amigo en una lista: su cara, su nombre y se abre (`FriendRow` en la web).
struct FriendRow: View {
    let name: String
    let url: String?
    let onOpen: () -> Void
    var body: some View {
        Button { Haptics.selection(); onOpen() } label: {
            HStack(spacing: 12) {
                AvatarView(name: name, url: url, size: 36)
                Text(name).font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground).rowLine().frame(maxWidth: .infinity, alignment: .leading)
                DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
            }
            .frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// «Amigos» en Ajustes: cómo vais esta semana y, debajo, cómo añadir a alguien (`FriendsPanel` en la web).
struct FriendsSection: View {
    struct Friend: Decodable, Identifiable {
        let friend_id: UUID; let name: String; let trained_this_week: Bool; let shared_weeks: Int
        var id: UUID { friend_id }
        func shown(_ faces: [Face]) -> String { faces.first { $0.friend_id == friend_id }?.name ?? name }
    }
    @EnvironmentObject private var session: SessionModel
    @ObservedObject private var social = Friends.shared
    @State private var ranks: [String: Int] = [:]
    @State private var rival: Friend?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) { if social.username != nil { content } }
            .frame(maxWidth: .infinity)
            .task { await social.load(session.userId) }
            .task(id: session.userIdString) {
                guard let id = session.userId else { return }
                ranks = HabitProgress.ready[id.uuidString.lowercased()]?.ranks ?? [:]
                guard let logs = await ProgressModel.allLogs(userId: id) else { return }
                ranks = HabitProgress.muscleRanks(ProgressCompute.detail(allLogs: logs, recordRows: [], weightRows: []).history)
            }
            .keeping(ranks)
            .sheet(item: $rival) { friend in FriendVersus(friend: friend, ranks: ranks, faces: social.faces) { await social.load(session.userId) } }
    }

    @ViewBuilder private var content: some View {
        FriendRequests()
        if !social.friends.isEmpty {
            if let board = social.board, board.plus, board.rows.count > 1 {
                RankingCard(board: board, faces: social.known) { id in rival = social.friends.first { $0.friend_id == id } }
            } else {
                FriendsList { rival = $0 }
            }
            if social.board?.plus == false { SocialPlusCard(place: .friends, names: social.friends.map { $0.shown(social.faces) }) { await social.load(session.userId) } }
        }
        FriendGroupsSection { id in rival = social.friends.first { $0.friend_id == id } }
        ShowMyFace(faces: social.faces, hasFriends: !social.friends.isEmpty) { await social.load(session.userId) }
        AddFriendCard()
        Text("Tus amigos ven los días que entrenas y tu nivel por músculo. Tus medallas y tus rutinas, solo si las enciendes en Privacidad. Nunca tus kilos.").font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 4)
    }
}

/// Un grupo de amigos con su ranking (`friendGroups.ts` en la web; `20261231234000_group_admins.sql`).
struct FriendGroup: Decodable, Identifiable, Equatable {
    struct Person: Decodable, Equatable {
        let user_id: UUID; let name: String; let avatar_url: String?; let workouts: Int; let is_me: Bool; var is_admin: Bool?
        /// Quien lo creó: nadie lo saca.
        var is_creator: Bool?
    }
    struct Guest: Decodable, Equatable { let user_id: UUID; let name: String; let avatar_url: String? }
    /// `mine`: lo administras.
    let id: UUID; let name: String; var description: String?; var photo_url: String?; let mine: Bool; let joined: Bool; let from_name: String?; let size: Int; var people: [Person]
    /// Invitados que aún no han dicho nada.
    var waiting: [UUID]
    var pending: [Guest]?

    var faces: [Face] { people.map { Face(friend_id: $0.user_id, name: $0.name, avatar_url: $0.avatar_url, is_me: $0.is_me, visible: true) } }
    /// Los demás, también los que aún no han respondido.
    var inside: [UUID] { people.filter { !$0.is_me }.map(\.user_id) + waiting }
    /// «Puesto 2 de 5»; sin Plus no se sabe el puesto: cuántos sois.
    func place(_ plus: Bool) -> String {
        if !plus, people.count > 1 { return "\(people.count) personas" }
        guard people.count > 1, let me = people.first(where: \.is_me) else { return "Solo estás tú, de momento" }
        return "Puesto \(1 + people.filter { $0.workouts > me.workouts }.count) de \(people.count)"
    }
    var invite: String { "\(from_name ?? "Un amigo") te invita. " + (size == 1 ? "Hay 1 persona." : "Sois \(size + 1) contigo.") }
    static let limit = "Ya estás en diez grupos. Sal de uno para crear otro."
    static let failed = "No se pudo guardar. Inténtalo de nuevo."

    /// `nil` si el servidor aún no tiene las funciones: no se enseña nada.
    static func load() async -> [FriendGroup]? {
        let next: [FriendGroup]? = try? await Backend.client.rpc("my_friend_groups", params: ["p_today": LocalDate.string()]).execute().value
        if let next { await GroupChats.shared.keep(next) }
        return next
    }
    static func answer(_ id: UUID, _ accept: Bool) async -> Bool {
        struct Params: Encodable { let p_group: UUID; let p_accept: Bool }
        return (try? await Backend.client.rpc("answer_group_invite", params: Params(p_group: id, p_accept: accept)).execute().value) ?? false
    }
    static func leave(_ id: UUID, _ user: UUID? = nil) async -> Bool {
        var params = ["p_group": id.uuidString]
        if let user { params["p_user"] = user.uuidString }
        return (try? await Backend.client.rpc("leave_friend_group", params: params).execute().value) ?? false
    }

    /// Un administrador nombra o quita a otro.
    static func setAdmin(_ id: UUID, _ user: UUID, _ admin: Bool) async -> Bool {
        struct Params: Encodable { let p_group: UUID; let p_user: UUID; let p_admin: Bool }
        return (try? await Backend.client.rpc("set_group_admin", params: Params(p_group: id, p_user: user, p_admin: admin)).execute().value) ?? false
    }
    /// Pedirle amistad a alguien del grupo, sin saber su usuario; una de `Friends.answers`.
    static func ask(_ id: UUID, _ user: UUID) async -> String {
        let answer: String? = try? await Backend.client.rpc("request_group_friend", params: ["p_group": id.uuidString, "p_user": user.uuidString]).execute().value
        return answer.flatMap { Friends.answers[$0] == nil ? nil : $0 } ?? "error"
    }
    static func invite(_ id: UUID, _ friends: Set<UUID>) async -> Bool {
        struct Params: Encodable { let p_group: UUID; let p_friends: [UUID] }
        return (try? await Backend.client.rpc("invite_to_group", params: Params(p_group: id, p_friends: Array(friends))).execute().value) ?? false
    }

    /// Crea el grupo (con su gente) o guarda su nombre, descripción y foto; `nil` si ha ido bien.
    static func save(_ group: FriendGroup?, name: String, description: String, photo: String?, picked: Set<UUID>) async -> String? {
        struct Create: Encodable { let p_name: String; let p_friends: [UUID]; let p_description: String; let p_photo: String? }
        guard let group else {
            do {
                let id: UUID? = try await Backend.client.rpc("create_friend_group", params: Create(p_name: name, p_friends: Array(picked), p_description: description, p_photo: photo)).execute().value
                return id == nil ? limit : nil
            } catch { return failed }
        }
        var params = ["p_group": group.id.uuidString, "p_name": name, "p_description": description]
        // Solo viaja la foto si ha cambiado; vacía, se quita.
        if photo != group.photo_url { params["p_photo"] = photo ?? "" }
        let good: Bool = (try? await Backend.client.rpc("update_friend_group", params: params).execute().value) ?? false
        return good ? nil : failed
    }
}

/// Tus grupos en Amigos: invitaciones, cómo vas en cada uno y crear otro (`FriendGroups.tsx` en la web).
struct FriendGroupsSection: View {
    let onOpenFriend: (UUID) -> Void
    @EnvironmentObject private var session: SessionModel
    @ObservedObject private var social = Friends.shared
    @ObservedObject private var chats = GroupChats.shared
    @State private var groups: [FriendGroup]?
    @State private var open: FriendGroup?
    @State private var creating = false
    @State private var note: String?

    var body: some View {
        // Con un contenedor de verdad: en un `Group` vacío la carga no llegaría a arrancar.
        VStack(alignment: .leading, spacing: 16) {
            if let groups, !groups.isEmpty || !social.friends.isEmpty {
                ForEach(groups.filter { !$0.joined }) { invitation($0) }
                card(groups.filter(\.joined))
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: session.userIdString) {
            async let lines: Void = chats.refresh(session.userIdString)
            if groups == nil { groups = chats.groups }
            await load()
            _ = await lines
        }
        .sheet(item: $open) { group in
            GroupScreen(group: group, reload: load, onOpenFriend: { id in open = nil; Task { try? await Task.sleep(for: .seconds(0.45)); onOpenFriend(id) } })
        }
        .sheet(isPresented: $creating) { GroupEditor(mode: .new, group: nil) { await load() } }
    }

    /// Lo último que se ha dicho o, sin nada, cómo vas.
    private func under(_ group: FriendGroup) -> String {
        let line = chats.info(group.id)?.line ?? ""
        return line.isEmpty ? group.place(social.board?.plus != false) : line
    }

    @discardableResult private func load() async -> [FriendGroup] {
        if let next = await FriendGroup.load() { withAnimation(.smooth(duration: 0.3)) { groups = next } }
        return groups ?? []
    }

    private func invitation(_ group: FriendGroup) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                AvatarView(name: group.name, url: group.photo_url, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name).font(.apTitle3).rowLine().accessibilityAddTraits(.isHeader)
                    Text(group.invite).font(.apSubhead).foregroundStyle(Palette.muted)
                }
            }
            if let about = group.description, !about.isEmpty { Text(about).font(.apSubhead).fixedSize(horizontal: false, vertical: true).padding(.top, 8) }
            Text("Dentro hay un chat, y veis cuándo entrenáis, qué sesión y el nivel de cada músculo. El ranking cuenta días, músculos y medallas. Nunca los kilos.").font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            HStack(spacing: 8) {
                Button("Ahora no") { answer(group, false) }.buttonStyle(PillButtonStyle(kind: .secondary, height: 44))
                Button("Entrar") { answer(group, true) }.buttonStyle(PillButtonStyle(kind: .primary, height: 44))
            }
            .padding(.top, 8)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
    }

    private func card(_ mine: [FriendGroup]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Grupos").font(.apTitle3).accessibilityAddTraits(.isHeader)
            if mine.isEmpty { Text("Para hablar, animaros y pasaros rutinas entre unos cuantos.").font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true).padding(.top, 4) }
            ForEach(mine) { group in
                Button { Haptics.selection(); open = group } label: {
                    HStack(spacing: 12) {
                        AvatarView(name: group.name, url: group.photo_url, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(group.name).font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground).rowLine()
                            Text(under(group)).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if let count = chats.info(group.id)?.unread, count > 0 {
                            Text("\(count)").font(.apFootnote.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.onGold)
                                .padding(.horizontal, 7).frame(minWidth: 24, minHeight: 24).background(Palette.brandGold, in: Capsule()).accessibilityLabel("\(count) sin leer")
                        }
                        DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
                    }
                    .frame(minHeight: 64).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
            }
            if !social.friends.isEmpty {
                Button { Haptics.tap(); creating = true } label: {
                    HStack { Text("Crear un grupo").font(.apBody); Spacer(); Image(systemName: "plus").font(.system(size: 17, weight: .medium)).accessibilityHidden(true) }
                        .foregroundStyle(Palette.foreground).frame(minHeight: 52).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let note { Text(note).font(.apFootnote).foregroundStyle(Palette.muted).padding(.bottom, 12) }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 4).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
    }

    /// Responde al tocar; si falla, vuelve.
    private func answer(_ group: FriendGroup, _ accept: Bool) {
        let before = groups
        Haptics.tap()
        withAnimation(.snappy) { groups?.removeAll { $0.id == group.id } }
        Task {
            guard await FriendGroup.answer(group.id, accept) else { Haptics.error(); withAnimation(.snappy) { groups = before; note = "No se pudo responder. Inténtalo de nuevo." }; return }
            note = nil
            if accept { Haptics.success(); await load() }
        }
    }
}

/// Un músculo en todo el grupo: quién manda y en qué puesto vas (`groupMuscles.ts` en la web; `20261231233000_group_muscle_levels.sql`).
struct GroupMuscle: Identifiable {
    struct Row: Identifiable { let person: FriendGroup.Person; let level: Int; let place: Int; var id: UUID { person.user_id } }
    let name: String
    /// Quien lo entrena, de más a menos nivel; a igualdad, tú primero.
    let rows: [Row]
    var id: String { name }
    var leaders: [FriendGroup.Person] { rows.filter { $0.place == 1 }.map(\.person) }
    private var me: Row? { rows.first(where: \.person.is_me) }
    var mine: Bool { rows.count > 1 && me?.place == 1 }
    var text: String {
        let top = leaders, who = top.first.map { $0.is_me ? "tú" : $0.name } ?? ""
        if rows.count == 1 { return "Solo \(who)" }
        if mine { return top.count == 1 ? "Mandas tú" : "Empatas en cabeza" }
        let lead: String = top.count == 1 ? "Manda \(who)" : "Empatan \(top.count) en cabeza"
        guard let me else { return lead }
        return "\(lead). Vas \(me.place).º de \(rows.count)"
    }

    /// Cada músculo que entrena alguien: primero los que más compartís. Lo que uno no entrena no es perder.
    static func of(_ people: [FriendGroup.Person], _ levels: [UUID: [String: Int]]) -> [GroupMuscle] {
        var names = Set<String>()
        for person in people { names.formUnion((levels[person.user_id] ?? [:]).keys) }
        let muscles: [GroupMuscle] = names.map { GroupMuscle(name: $0, rows: rows($0, people, levels)) }
        return muscles.sorted { (a: GroupMuscle, b: GroupMuscle) -> Bool in
            if a.rows.count != b.rows.count { return a.rows.count > b.rows.count }
            return a.name.localizedCompare(b.name) == .orderedAscending
        }
    }
    private static func rows(_ name: String, _ people: [FriendGroup.Person], _ levels: [UUID: [String: Int]]) -> [Row] {
        var found: [Row] = []
        for person in people {
            if let level = levels[person.user_id]?[name] { found.append(Row(person: person, level: min(max(level, 0), 4), place: 1)) }
        }
        found.sort { (a: Row, b: Row) -> Bool in
            if a.level != b.level { return a.level > b.level }
            if a.person.is_me != b.person.is_me { return a.person.is_me }
            return a.person.name < b.person.name
        }
        return found.map { (row: Row) -> Row in
            let above = found.filter { $0.level > row.level }.count
            return Row(person: row.person, level: row.level, place: above + 1)
        }
    }
    /// Lo que lleva la imagen del grupo por cada lado del cuerpo (`groupSides` en la web).
    struct Side {
        struct Person: Identifiable {
            let id: UUID; let name: String; let ranks: [String: Int]; let level: Int?
            /// Los músculos en los que va solo en cabeza.
            let wins: [String]
            /// Hasta tres líneas: «Pecho», «Bíceps», «y 2 más».
            var lines: [String] { wins.count > 3 ? Array(wins.prefix(2)) + ["y \(wins.count - 2) más"] : wins }
        }
        let back: Bool
        /// «Gana Nico», para entenderla de un vistazo.
        let verdict: String
        let people: [Person]
    }
    /// Una imagen por lado, primero el que más entrenáis; hasta cuatro personas, tú siempre, de la que más músculos gana a la que menos.
    static func sides(_ people: [FriendGroup.Person], _ levels: [UUID: [String: Int]]) -> [Side] {
        let shared: [GroupMuscle] = of(people, levels).filter { $0.rows.count > 1 }
        let me = people.first(where: \.is_me)?.user_id
        var all: [Side.Person] = people.map { person in
            let ranks = levels[person.user_id] ?? [:]
            let won = shared.filter { $0.leaders.count == 1 && $0.leaders[0].user_id == person.user_id }.map(\.name)
            return Side.Person(id: person.user_id, name: person.name, ranks: ranks, level: MuscleRank.overall(ranks), wins: won)
        }
        all.sort { (a: Side.Person, b: Side.Person) -> Bool in
            if a.wins.count != b.wins.count { return a.wins.count > b.wins.count }
            let x = a.level ?? -1, y = b.level ?? -1
            if x != y { return x > y }
            if (a.id == me) != (b.id == me) { return a.id == me }
            return a.name.localizedCompare(b.name) == .orderedAscending
        }
        var shown = Array(all.prefix(4))
        if let mine = all.first(where: { $0.id == me }), !shown.contains(where: { $0.id == me }) { shown[3] = mine }
        let first = all.first?.wins.count ?? 0, second = all.count > 1 ? all[1].wins.count : 0
        let verdict = first > second ? "Gana \(all[0].name)" : "Vais empatados"
        let trained = Set(shown.flatMap { Array($0.ranks.keys) })
        func count(_ back: Bool) -> Int { trained.filter { WorkoutCard.back.contains($0) == back }.count }
        let order: [Bool] = count(true) > count(false) ? [true, false] : [false, true]
        return order.filter { count($0) > 0 }.map { Side(back: $0, verdict: verdict, people: shown) }
    }
    static func line(_ muscles: [GroupMuscle]) -> String {
        let shared = muscles.filter { $0.rows.count > 1 }
        guard !shared.isEmpty else { return "Aún no entrenáis los mismos músculos." }
        let ahead = shared.filter { $0.mine }.count, word = shared.count == 1 ? "músculo" : "músculos"
        return "Vas en cabeza en \(ahead) de \(shared.count) \(word)."
    }
    /// `nil` si el servidor aún no tiene la función: no se enseña nada.
    static func load(_ group: UUID) async -> [UUID: [String: Int]]? {
        struct Item: Decodable { let user_id: UUID; let levels: [String: Int] }
        let items: [Item]? = try? await Backend.client.rpc("group_muscle_levels", params: ["p_group": group.uuidString]).execute().value
        return items.map { Dictionary($0.map { ($0.user_id, $0.levels) }, uniquingKeysWith: { a, _ in a }) }
    }
}

/// Todo el grupo, músculo a músculo: la silueta de cada uno, quién manda y, al tocar, la clasificación (`GroupMuscles.tsx` en la web).
private struct GroupMusclesCard: View {
    let group: FriendGroup
    let levels: [UUID: [String: Int]]
    let muscles: [GroupMuscle]
    /// 0, delante; 1, detrás.
    @State private var turned = 0
    @State private var open: String?
    @State private var sharing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Músculos").font(.apTitle3).accessibilityAddTraits(.isHeader).padding(.horizontal, 16)
            Text(GroupMuscle.line(muscles)).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16).padding(.top, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 20) { ForEach(group.people, id: \.user_id) { person($0) } }.padding(.horizontal, 16)
            }
            .padding(.top, 16)
            SegmentedPill(options: ["Delante", "Detrás"], selection: $turned).frame(maxWidth: 240).frame(maxWidth: .infinity).padding(.vertical, 16)
            legend
            Button { Haptics.tap(); sharing = true } label: { Label("Compartir imagen", systemImage: "square.and.arrow.up") }
                .buttonStyle(.pillSecondary).padding(.horizontal, 16).padding(.vertical, 16)
            ForEach(muscles) { muscle in
                VStack(spacing: 0) {
                    header(muscle)
                    if open == muscle.name { VStack(spacing: 0) { ForEach(muscle.rows) { place($0) } }.padding(.bottom, 12).transition(.opacity) }
                }
                .padding(.horizontal, 16)
                .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.horizontal, 16) }
            }
        }
        .padding(.top, 16).padding(.bottom, 4).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
        .sheet(isPresented: $sharing) {
            WorkoutCardsView(cards: GroupMuscle.sides(group.people, levels).map { WorkoutCard(id: $0.back ? "grupo-detras" : "grupo-delante", content: .group(title: group.name, side: $0)) }, title: group.name)
                .padding(.top, 24).background(Palette.background).presentationDragIndicator(.visible)
        }
    }

    /// Qué quiere decir cada color, de menos a más.
    private var legend: some View {
        HStack(spacing: 0) {
            ForEach(MuscleRank.names.indices, id: \.self) { i in
                VStack(spacing: 6) {
                    Capsule().fill(MuscleRank.colors[i]).frame(width: 32, height: 6)
                    Text(MuscleRank.names[i]).font(.apCaption).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8).accessibilityHidden(true)
    }

    private func person(_ item: FriendGroup.Person) -> some View {
        let ranks = levels[item.user_id] ?? [:], level = MuscleRank.overall(ranks)
        return VStack(spacing: 2) {
            RankBody(ranks: ranks, back: turned == 1).frame(height: 190).padding(.bottom, 6)
            Text(item.is_me ? "Tú" : item.name).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground).rowLine()
            Text(level.map { MuscleRank.names[$0] } ?? "Sin nivel").font(.apFootnote).foregroundStyle(Palette.muted)
        }
        .frame(width: 104).accessibilityElement(children: .combine)
    }

    private func header(_ muscle: GroupMuscle) -> some View {
        Button { Haptics.selection(); withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.25)) { open = open == muscle.name ? nil : muscle.name } } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(muscle.name).font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground)
                    Text(muscle.text).font(.apFootnote.weight(muscle.mine ? .semibold : .regular)).foregroundStyle(muscle.mine ? Palette.brandGold : Palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: -8) {
                    ForEach(muscle.leaders.prefix(3), id: \.user_id) { face($0).overlay(Circle().strokeBorder(Palette.card, lineWidth: 2)) }
                }
                .accessibilityHidden(true)
                Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted.opacity(0.6))
                    .rotationEffect(.degrees(open == muscle.name ? 180 : 0)).accessibilityHidden(true)
            }
            .frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityHint(open == muscle.name ? "Oculta la clasificación" : "Enseña la clasificación")
    }

    private func place(_ row: GroupMuscle.Row) -> some View {
        HStack(spacing: 12) {
            Text("\(row.place)").font(.apSubhead.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.muted).frame(width: 20)
            face(row.person)
            Text(row.person.is_me ? "Tú" : row.person.name).font(.apSubhead.weight(row.person.is_me ? .semibold : .regular)).foregroundStyle(Palette.foreground).rowLine().frame(maxWidth: .infinity, alignment: .leading)
            Text(MuscleRank.names[row.level]).font(.apFootnote).foregroundStyle(Palette.muted)
            RankBadge(level: row.level, size: 56)
        }
        .frame(minHeight: 44).accessibilityElement(children: .combine)
    }

    private func face(_ person: FriendGroup.Person) -> some View {
        AvatarView(name: person.name.replacingOccurrences(of: "@", with: ""), url: person.avatar_url, size: 28)
    }
}

// MARK: - Chat de grupo

/// Un mensaje del grupo, o el aviso de que alguien ha entrenado (`groupChat.ts` en la web; `20270101150000_group_chat.sql`).
struct GroupMessage: Decodable, Identifiable, Equatable {
    enum State { case sending, failed }
    let id: UUID; let user_id: UUID; let name: String; let kind: String; let body: String; let at: String; let is_me: Bool
    var cheers: Int; var cheered: Bool
    /// Ancho entre alto de una imagen.
    var ratio: Double? = nil
    /// Cuántas imágenes lleva: con varias, se deslizan.
    var pages: Int? = nil
    /// La rutina que pasa: de quién es y lo justo para dibujarla.
    struct Routine: Decodable, Equatable { let author: String; let cover_url: String?; let days: [DayPlan] }
    var routine: Routine? = nil
    /// Solo en el móvil de quien lo escribe, hasta que llega.
    var state: State?
    private enum CodingKeys: String, CodingKey { case id, user_id, name, kind, body, at, is_me, cheers, cheered, ratio, pages, routine }

    /// Lo que sale solo: un entreno o una medalla recién ganada.
    var event: Bool { kind == "workout" || kind == "medal" }
    /// La medalla que ha ganado, si enseña las suyas.
    static func medal(_ id: String) -> HabitRules.Achievement? { HabitRules.achievements.first { $0.id == id } }
    static func medalLine(_ name: String, mine: Bool, _ id: String) -> String { (mine ? "Has" : "\(name) ha") + " ganado " + (medal(id).map { "«\($0.title)»" } ?? "una medalla") }
    var date: Date { ISODate.parse(at) ?? Date() }
    static func workoutLine(_ name: String, mine: Bool, _ body: String) -> String { (mine ? "Has" : "\(name) ha") + " entrenado" + (body.isEmpty ? "" : " \(body)") }
    var line: String { kind == "medal" ? Self.medalLine(name, mine: is_me, body) : Self.workoutLine(name, mine: is_me, body) }
    func follows(_ other: GroupMessage?) -> Bool {
        guard let other else { return false }
        return other.is_me == is_me && other.kind == kind && (is_me || other.user_id == user_id) && Calendar.current.isDate(other.date, inSameDayAs: date)
    }

    /// Lo nuevo manda; se conserva lo anterior que ya se había cargado y lo que aún está saliendo.
    static func merge(_ old: [GroupMessage], _ latest: [GroupMessage]) -> [GroupMessage] {
        let known = Set(latest.map(\.id))
        var before: [GroupMessage] = []
        if let first = latest.first?.date { before = old.filter { $0.state == nil && !known.contains($0.id) && $0.date < first } }
        return before + latest + old.filter { $0.state != nil && !known.contains($0.id) }
    }
}

/// Cómo está cada chat: un solo sitio para la foto de la barra, Ajustes y la lista de grupos.
@MainActor final class GroupChats: ObservableObject {
    static let shared = GroupChats()
    struct Info: Decodable, Identifiable, Equatable {
        let group_id: UUID; let name: String; let photo_url: String?; var unread: Int; let last_name: String?; let last_kind: String?; let last_body: String?; let last_at: String?; let muted: Bool
        var id: UUID { group_id }
        /// «Ana: nos vemos a las 7»; vacío si nadie ha dicho nada.
        var line: String {
            guard let last_kind, let who = last_name else { return "" }
            let text = last_body ?? ""
            switch last_kind {
            case "workout": return GroupMessage.workoutLine(who, mine: who == "Tú", text)
            case "medal": return GroupMessage.medalLine(who, mine: who == "Tú", text)
            case "routine": return "\(who): rutina «\(text)»"
            default: return "\(who): \(text)"
            }
        }
    }
    struct Thread: Decodable { let messages: [GroupMessage]; let more: Bool; let muted: Bool }
    enum Answer: String { case sent, limit, missing, error }

    /// `nil`: el servidor aún no lo tiene y no se enseña nada.
    @Published private(set) var all: [Info]?
    /// Los últimos leídos: el chat se abre al tocar, sin esperar a la red.
    private(set) var groups: [FriendGroup]?
    private var userId: String?
    func keep(_ next: [FriendGroup]) { groups = next }

    var unread: Int { (all ?? []).reduce(0) { $0 + $1.unread } }
    func info(_ group: UUID) -> Info? { all?.first { $0.group_id == group } }
    /// Con un solo grupo (o uno solo que leer) y ninguna invitación, el icono de arriba abre su chat; si no, Amigos.
    var direct: FriendGroup? {
        guard let groups, groups.allSatisfy(\.joined) else { return nil }
        if groups.count == 1 { return groups[0] }
        let waiting = (all ?? []).filter { $0.unread > 0 }
        return waiting.count == 1 ? groups.first { $0.id == waiting[0].group_id } : nil
    }
    var unreadText: String { unread == 1 ? "1 mensaje nuevo" : "\(unread) mensajes nuevos" }

    func refresh(_ user: String?) async {
        if user != userId { userId = user; all = nil; groups = nil }
        guard user != nil, let next: [Info] = try? await Backend.client.rpc("my_group_chats").execute().value, user == userId else { return }
        if next != all { all = next }
        // La primera vez, y cuando entras o sales de uno desde otro sitio.
        if groups == nil || Set(next.map(\.group_id)) != Set((groups ?? []).filter(\.joined).map(\.id)) { _ = await FriendGroup.load() }
    }
    func refresh() async { await refresh(userId) }
    func markRead(_ group: UUID) {
        guard let i = all?.firstIndex(where: { $0.group_id == group && $0.unread > 0 }) else { return }
        all?[i].unread = 0
    }

    /// Falla si no se pudo leer; `nil` si ya no estás dentro.
    nonisolated static func thread(_ group: UUID, before: String? = nil) async throws -> Thread? {
        var params = ["p_group": group.uuidString]
        if let before { params["p_before"] = before }
        return try await Backend.client.rpc("group_chat", params: params).execute().value
    }
    nonisolated static func send(_ group: UUID, _ message: GroupMessage) async -> Answer {
        let params = ["p_group": group.uuidString, "p_id": message.id.uuidString, "p_body": message.body]
        let answer: String? = try? await Backend.client.rpc("send_group_message", params: params).execute().value
        return answer.flatMap(Answer.init) ?? .error
    }
    /// Una imagen en el chat (`20270101200000_group_sharing.sql`): JPEG de 1440 px como mucho. Solo la ve el grupo.
    static func send(_ group: UUID, image: PlatformImage) async -> Answer {
        struct Params: Encodable { let p_group: UUID; let p_id: UUID; let p_image: String; let p_ratio: Double }
        let ratio = Double(image.size.width / max(image.size.height, 1))
        guard let data = await Task.detached(priority: .userInitiated, operation: { image.jpegData(maxSide: 1440) }).value else { return .error }
        let answer: String? = try? await Backend.client.rpc("send_group_image", params: Params(p_group: group, p_id: UUID(), p_image: data.base64EncodedString(), p_ratio: ratio)).execute().value
        return answer.flatMap(Answer.init) ?? .error
    }
    /// Varias en un solo mensaje, que se deslizan: las tarjetas de un entreno (`20270102060000_group_carousel.sql`).
    static func send(_ group: UUID, images: [PlatformImage]) async -> Answer {
        guard images.count > 1, let first = images.first else { return images.isEmpty ? .error : await send(group, image: images[0]) }
        struct Params: Encodable { let p_group: UUID; let p_id: UUID; let p_images: [String]; let p_ratio: Double }
        let chosen = Array(images.prefix(12)), ratio = Double(first.size.width / max(first.size.height, 1))
        let made = await Task.detached(priority: .userInitiated) { chosen.compactMap { $0.jpegData(maxSide: 1440)?.base64EncodedString() } }.value
        guard made.count == chosen.count else { return .error }
        let answer: String? = try? await Backend.client.rpc("send_group_images", params: Params(p_group: group, p_id: UUID(), p_images: made, p_ratio: ratio)).execute().value
        return answer.flatMap(Answer.init) ?? .error
    }
    private static let images = NSCache<NSString, PlatformImage>()
    private static func key(_ id: UUID, _ page: Int) -> NSString { "\(id.uuidString)#\(page)" as NSString }
    static func ready(_ id: UUID, page: Int = 0) -> PlatformImage? { images.object(forKey: key(id, page)) }
    static func image(_ id: UUID, page: Int = 0) async -> PlatformImage? {
        struct Params: Encodable { let p_id: UUID; let p_page: Int }
        if let known = ready(id, page: page) { return known }
        let text: String? = page == 0 ? try? await Backend.client.rpc("group_image", params: ["p_id": id.uuidString]).execute().value
            : try? await Backend.client.rpc("group_image", params: Params(p_id: id, p_page: page)).execute().value
        guard let text, let data = Data(base64Encoded: text, options: .ignoreUnknownCharacters), let image = PlatformImage.downscaled(from: data, maxSide: 1440) else { return nil }
        images.setObject(image, forKey: key(id, page))
        return image
    }
    /// Lo que alguien elimina no deja rastro: tampoco su imagen guardada aquí (`forgetMessages` en la web).
    static func forget(_ ids: [UUID]) { for id in ids { for page in 0..<12 { images.removeObject(forKey: key(id, page)) } } }
    /// De lo anterior que ya se había cargado, lo que sigue en el chat. Sin respuesta, todo.
    nonisolated static func left(_ ids: [UUID]) async -> Set<UUID> {
        guard let left: [UUID] = try? await Backend.client.rpc("group_messages_left", params: ["p_ids": ids.map(\.uuidString)]).execute().value else { return Set(ids) }
        return Set(left)
    }
    /// Una rutina del chat queda en Mis rutinas; `twin`, si ya tenías una igual (`saveChatRoutine` en la web).
    static func saveRoutine(_ id: UUID, userId: UUID) async -> (name: String, twin: Bool)? {
        struct Found: Decodable { let name: String; let days: [DayPlan]; let cover_url: String? }
        guard let found: Found = try? await Backend.client.rpc("save_group_routine", params: ["p_id": id.uuidString]).execute().value else { return nil }
        await CustomRoutines.pullLibrary(userId: userId)
        let uid = userId.uuidString, key = UUID().uuidString
        if let twin = CustomRoutines.twin(in: CustomRoutines.mine(userId: uid), of: found.days.map { $0.exercises ?? [] }) { return (twin.name, true) }
        CustomRoutines.addRoutine(userId: uid, name: found.name, days: found.days.map { RoutineDay(day: $0.day, title: $0.day_title ?? "", exercises: $0.exercises ?? [], cover: found.cover_url) }, routine_id: key)
        // «Compartida por Ana», en Mis rutinas.
        _ = try? await Backend.client.rpc("keep_group_routine", params: ["p_id": id.uuidString, "p_key": key]).execute()
        NotificationCenter.default.post(name: .libraryChanged, object: nil)
        return (found.name, false)
    }
    nonisolated static func delete(_ id: UUID) async -> Bool {
        (try? await Backend.client.rpc("delete_group_message", params: ["p_id": id.uuidString]).execute().value) ?? false
    }
    nonisolated static func cheer(_ id: UUID, _ on: Bool) async -> Bool {
        struct Params: Encodable { let p_id: UUID; let p_on: Bool }
        return (try? await Backend.client.rpc("cheer_workout", params: Params(p_id: id, p_on: on)).execute().value) ?? false
    }
    nonisolated static func mute(_ group: UUID, _ on: Bool) async -> Bool {
        struct Params: Encodable { let p_group: UUID; let p_on: Bool }
        return (try? await Backend.client.rpc("mute_group", params: Params(p_group: group, p_on: on)).execute().value) ?? false
    }
}

/// Mensajes, quién ha entrenado y respuestas de un toque (`GroupChat.tsx` en la web). Con él abierto, lo nuevo entra solo.
private struct GroupChatView: View {
    let group: FriendGroup
    let onReport: (Safety.Target) -> Void
    @EnvironmentObject private var session: SessionModel
    /// Lo que se ve en grande, por la imagen que has tocado.
    private struct Viewing: Identifiable { let message: GroupMessage; var page = 0; var id: UUID { message.id } }
    @State private var viewing: Viewing?
    @State private var drafting: ChatDraft.Kind?
    @State private var picking = false
    @State private var picked: PhotosPickerItem?
    /// La rutina que se está guardando.
    @State private var saving: UUID?
    @State private var messages: [GroupMessage]?
    @State private var more = false
    @State private var failed = false
    @State private var gone = false
    @State private var text = ""
    @State private var note: String?
    /// Los que has eliminado: no reaparecen con una lectura que ya venía de camino y, si aún se estaban enviando, se eliminan al llegar.
    @State private var cancelled: Set<UUID> = []
    @State private var turn = 0
    /// Sube al escribir tú o al llegar algo nuevo: baja al último.
    @State private var bottom = 0
    @FocusState private var writing: Bool

    private static let replies = ["¿Quién entrena hoy?", "Voy para el gym", "Bien hecho", "Hoy descanso"]

    var body: some View {
        ScrollViewReader { proxy in
            // Vacío, sin lista: sobre un `ScrollView` sin contenido el texto no llegaba a pintarse.
            Group {
                if let messages, !messages.isEmpty, !gone {
                    ScrollView { thread(messages) }.defaultScrollAnchor(.bottom).scrollDismissesKeyboard(.interactively)
                } else { blank.frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .onChange(of: bottom) { withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.3)) { proxy.scrollTo("end", anchor: .bottom) } }
            .onChange(of: writing) { if writing { bottom += 1 } }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !gone { composer } }
        .task(id: group.id) {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .onChange(of: messages) { old, now in
            let here = Set((now ?? []).map(\.id))
            GroupChats.forget((old ?? []).filter { $0.state == nil && !here.contains($0.id) }.map(\.id))
            if let open = viewing, !here.contains(open.id) { viewing = nil }
        }
        .onDisappear { Task { await GroupChats.shared.refresh() } }
        .photosPicker(isPresented: $picking, selection: $picked, matching: .images)
        .onChange(of: picked) {
            guard let item = picked else { return }
            picked = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), let image = PlatformImage.downscaled(from: data, maxSide: 1440) else { tell(ChatDraft.failed); return }
                drafting = .photo(image)
            }
        }
        .sheet(item: $drafting) { kind in ChatDraft(group: group, kind: kind) { await load(); bottom += 1 } }
        .fullScreenCoverCompat(item: $viewing) { open in ChatImageViewer(id: open.id, pages: open.message.pages ?? 1, start: open.page) { viewing = nil } }
    }

    @ViewBuilder private var blank: some View {
        if gone { Text("Ya no estás en este grupo.").font(.apSubhead).foregroundStyle(Palette.muted) }
        else if messages != nil { Text("Aún no hay mensajes. Escribe el primero.").font(.apSubhead).foregroundStyle(Palette.muted) }
        else if failed {
            VStack(spacing: 12) {
                Text("No se ha podido cargar el chat.").font(.apSubhead).foregroundStyle(Palette.muted)
                Button("Reintentar") { Task { await load() } }.buttonStyle(.pillSecondary).frame(maxWidth: 200)
            }
        } else { ProgressView() }
    }

    private func thread(_ list: [GroupMessage]) -> some View {
        VStack(spacing: 0) {
            if more { Button("Ver anteriores") { Task { await older() } }.font(.apSubhead.weight(.semibold)).buttonStyle(.plain).frame(minHeight: 44) }
            ForEach(Array(list.enumerated()), id: \.element.id) { i, message in
                let before = i > 0 ? list[i - 1] : nil, after = i + 1 < list.count ? list[i + 1] : nil
                let newDay = before.map { !Calendar.current.isDate($0.date, inSameDayAs: message.date) } ?? true
                VStack(spacing: 0) {
                    if newDay { Text(Self.day(message.date)).font(.apFootnote).foregroundStyle(Palette.muted).padding(.vertical, 12) }
                    if message.event { trained(message) }
                    else { bubble(message, first: !message.follows(before), last: after?.follows(message) != true) }
                }
            }
            Color.clear.frame(height: 1).id("end")
        }
        .padding(.horizontal, 16).padding(.bottom, 8).frame(maxWidth: 680).frame(maxWidth: .infinity)
    }

    private static func day(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Hoy" }
        if Calendar.current.isDateInYesterday(date) { return "Ayer" }
        return date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_ES")))
    }
    private static func time(_ date: Date) -> String { date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "es_ES"))) }

    private func face(_ message: GroupMessage, _ size: CGFloat) -> some View {
        AvatarView(name: message.name.replacingOccurrences(of: "@", with: ""), url: group.people.first { $0.user_id == message.user_id }?.avatar_url, size: size)
    }

    @ViewBuilder private func options(_ message: GroupMessage) -> some View {
        if message.kind == "text" { Button("Copiar") { copy(message.body) } }
        if message.kind == "image" { Button("Ver en grande") { viewing = .init(message: message) } }
        if !message.is_me { Button("Denunciar") { onReport(.init(name: message.name, user: message.user_id, group: group.id, chat: message.id)) } }
        if message.is_me || group.mine { Button(message.state == nil ? "Eliminar para todos" : "Borrar", role: .destructive) { remove(message) } }
    }

    private func bubble(_ message: GroupMessage, first: Bool, last: Bool) -> some View {
        VStack(alignment: message.is_me ? .trailing : .leading, spacing: 4) {
        HStack(alignment: .bottom, spacing: 8) {
            if message.is_me { Spacer(minLength: 56) } else { ZStack { if last { face(message, 28) } }.frame(width: 28).accessibilityHidden(true) }
            VStack(alignment: message.is_me ? .trailing : .leading, spacing: 4) {
                if first, !message.is_me { Text(message.name).font(.apFootnote).foregroundStyle(Palette.muted).padding(.leading, 4) }
                if message.kind == "image" { picture(message) } else if let routine = message.routine { routineCard(message, routine) } else {
                Text(message.body).font(.apBody).foregroundStyle(message.is_me ? Palette.onPrimary : Palette.foreground)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(message.is_me ? Palette.foreground : Palette.secondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .opacity(message.state == .sending ? 0.6 : 1)
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contextMenu { if message.state != .sending { options(message) } }
                    .accessibilityLabel("\(message.is_me ? "Tú" : message.name): \(message.body)")
                }
            }
            if !message.is_me { Spacer(minLength: 40) }
        }
            // Debajo, para que la cara quede a la altura del mensaje.
            Group {
                if message.state == .failed {
                    Button("No se ha enviado. Toca para reintentar.") { retry(message) }.font(.apFootnote.weight(.semibold)).buttonStyle(.plain).foregroundStyle(Palette.destructive).frame(minHeight: 44)
                } else if last {
                    Text(message.state == .sending ? "Enviando…" : Self.time(message.date)).font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 4)
                }
            }
            .padding(.leading, message.is_me ? 0 : 36)
        }
        .padding(.top, first ? 10 : 4)
    }

    private func picture(_ message: GroupMessage) -> some View {
        let pages = message.pages ?? 1
        return Group {
            if pages > 1 {
                ChatCarousel(count: pages, ratio: message.ratio ?? 0.8, onOpen: { Haptics.selection(); viewing = .init(message: message, page: $0) }) { ChatImage(id: message.id, page: $0, ratio: message.ratio) }
                    .frame(width: 240).contentShape(Rectangle())
            } else {
                Button { Haptics.selection(); viewing = .init(message: message) } label: { ChatImage(id: message.id, ratio: message.ratio).frame(width: 224) }.buttonStyle(.plain)
            }
        }
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contextMenu { options(message) }
            .accessibilityLabel("\(message.is_me ? "Has" : "\(message.name) ha") enviado \(pages > 1 ? "\(pages) imágenes" : "una imagen")")
    }
    /// Una rutina entera: su portada, de quién es y un botón para quedártela.
    private func routineCard(_ message: GroupMessage, _ routine: GroupMessage.Routine) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Group { if routine.cover_url?.nilIfEmpty != nil { RoutineCardCover(url: routine.cover_url, key: message.body) } else { RoutineCover(days: routine.days) } }
                .frame(maxWidth: .infinity).frame(height: 112).clipped()
            VStack(alignment: .leading, spacing: 2) {
                Text(message.body).font(.apHeadline).foregroundStyle(Palette.foreground)
                Text(ChatDraft.line(routine.days)).font(.apFootnote).foregroundStyle(Palette.muted)
                Text("Por \(routine.author)").font(.apFootnote).foregroundStyle(Palette.muted)
                if message.is_me {
                    if message.cheers > 0 { Text(message.cheers == 1 ? "1 la ha guardado" : "\(message.cheers) la han guardado").font(.apFootnote).foregroundStyle(Palette.muted) }
                } else {
                    Button { save(message) } label: {
                        if saving == message.id { ProgressView() } else if message.cheered { Label("Guardada", systemImage: "checkmark") } else { Text("Guardar en mis rutinas") }
                    }
                    .buttonStyle(PillButtonStyle(kind: message.cheered ? .secondary : .primary, height: 44)).disabled(saving != nil).padding(.top, 10)
                }
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 12)
        }
        .frame(width: 244).background(Palette.card).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contextMenu { options(message) }
    }
    private func save(_ message: GroupMessage) {
        guard let userId = session.userId else { return }
        Haptics.tap(); saving = message.id
        Task {
            let done = await GroupChats.saveRoutine(message.id, userId: userId)
            saving = nil
            guard let done else { Haptics.error(); tell("No se pudo guardar. Inténtalo de nuevo."); return }
            Haptics.success()
            tell(done.twin ? CustomRoutines.twinMessage(done.name) : "«\(done.name)» está en Mis rutinas.")
            await load()
        }
    }

    private func trained(_ message: GroupMessage) -> some View {
        HStack(spacing: 12) {
            if message.kind == "medal", let medal = GroupMessage.medal(message.body) { MedalArt(achievement: medal, progress: 1).frame(width: 44, height: 44) }
            else { face(message, 36).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 2) {
                Text(message.line).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground).fixedSize(horizontal: false, vertical: true)
                Text(under(message)).font(.apFootnote).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
            if !message.is_me { cheerButton(message) }
        }
        .padding(12).background(Palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contextMenu { options(message) }
        .padding(.vertical, 8)
    }
    private func under(_ message: GroupMessage) -> String {
        let time = Self.time(message.date)
        guard message.is_me, message.cheers > 0 else { return time }
        return "\(time) · " + (message.cheers == 1 ? "1 te anima" : "\(message.cheers) te animan")
    }
    private func cheerButton(_ message: GroupMessage) -> some View {
        Button { cheer(message) } label: {
            HStack(spacing: 6) {
                Image(systemName: message.cheered ? "checkmark" : "dumbbell").font(.system(size: 14, weight: message.cheered ? .bold : .medium))
                    .foregroundStyle(message.cheered ? Palette.brandGold : Palette.foreground).accessibilityHidden(true)
                Text(message.cheered ? "Animado" : "Animar")
                if message.cheers > 0 { Text("\(message.cheers)").monospacedDigit().contentTransition(.numericText()) }
            }
            .font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(message.cheered ? Palette.doneRow : Palette.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain).accessibilityAddTraits(message.cheered ? .isSelected : [])
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let note { Text(note).font(.apFootnote).foregroundStyle(Palette.muted).transition(.opacity) }
            if text.isEmpty, messages != nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Self.replies, id: \.self) { reply in
                            Button(reply) { say(reply) }.font(.apSubhead.weight(.semibold)).buttonStyle(.plain).foregroundStyle(Palette.foreground)
                                .padding(.horizontal, 16).frame(height: 44).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                Menu {
                    Button("Foto") { picking = true }
                    Button("Mi último entreno") { drafting = .workout }
                    Button("Mi último escáner") { drafting = .scan }
                    Button("Una rutina") { drafting = .routine }
                } label: {
                    Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.foreground)
                        .frame(width: 48, height: 48).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .menuOrder(.fixed).buttonStyle(.plain).accessibilityLabel("Enviar algo")
                TextField("Escribe al grupo", text: $text, axis: .vertical).lineLimit(1...5).font(.apBody).textFieldStyle(.plain).focused($writing)
                    .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 48)
                    .background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button { let words = text; text = ""; say(words) } label: {
                    Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.onPrimary)
                        .frame(width: 48, height: 48).background(Palette.foreground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain).disabled(clean(text).isEmpty).opacity(clean(text).isEmpty ? 0.4 : 1).accessibilityLabel("Enviar")
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 10).frame(maxWidth: 680).frame(maxWidth: .infinity).background(Palette.background)
    }

    private func clean(_ words: String) -> String { String(words.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500)) }

    private func load() async {
        do {
            guard let next = try await GroupChats.thread(group.id) else { gone = true; return }
            let old = messages ?? [], merged = GroupMessage.merge(old, next.messages.filter { !cancelled.contains($0.id) }), last = old.last?.id
            failed = false
            more = more || next.more
            GroupChats.shared.markRead(group.id)
            if merged != old || messages == nil {
                let fresh = messages != nil && merged.last?.id != last
                withAnimation(fresh && !A11y.reduceMotion ? .smooth(duration: 0.3) : nil) { messages = merged }
                if fresh { bottom += 1 }
            }
            await review(before: next.messages.first?.date)
        } catch { if !Task.isCancelled { failed = true } }
    }
    /// Lo anterior que ya se había cargado se repasa cada quince segundos: lo eliminado se quita también de aquí.
    private func review(before first: Date?) async {
        guard let first else { return }
        let before = (messages ?? []).filter { $0.state == nil && $0.date < first }.map(\.id)
        guard !before.isEmpty else { return }
        turn += 1
        guard turn % 5 == 0 else { return }
        let left = await GroupChats.left(before), gone = Set(before).subtracting(left)
        if !gone.isEmpty { messages?.removeAll { gone.contains($0.id) } }
    }
    private func older() async {
        guard let first = messages?.first(where: { $0.state == nil }) else { return }
        Haptics.tap()
        guard let next = try? await GroupChats.thread(group.id, before: first.at) else { tell("No se pudo cargar. Inténtalo de nuevo."); return }
        more = next.more
        messages = next.messages + (messages ?? [])
    }
    private func say(_ words: String) {
        let body = clean(words)
        guard !body.isEmpty else { return }
        Haptics.tap()
        let message = GroupMessage(id: UUID(), user_id: UUID(), name: "Tú", kind: "text", body: body, at: ISODate.string(), is_me: true, cheers: 0, cheered: false, state: .sending)
        withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.25)) { messages = (messages ?? []) + [message] }
        bottom += 1
        Task { await deliver(message) }
    }
    private func retry(_ message: GroupMessage) { Haptics.tap(); edit(message.id) { $0.state = .sending }; Task { await deliver(message) } }
    private func deliver(_ message: GroupMessage) async {
        let answer = await GroupChats.send(group.id, message)
        if cancelled.contains(message.id) {
            if answer == .sent || answer == .error { _ = await GroupChats.delete(message.id); await load() }
            return
        }
        if answer == .sent { await load(); return }
        Haptics.error()
        edit(message.id) { $0.state = .failed }
        if answer == .missing { gone = true } else { tell(answer == .limit ? "Vas muy rápido. Espera un minuto." : "No se pudo enviar. Inténtalo de nuevo.") }
    }
    private func edit(_ id: UUID, _ change: (inout GroupMessage) -> Void) {
        guard let i = messages?.firstIndex(where: { $0.id == id }) else { return }
        change(&messages![i])
    }
    private func remove(_ message: GroupMessage) {
        Haptics.selection()
        withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.25)) { messages?.removeAll { $0.id == message.id } }
        cancelled.insert(message.id)
        // Sin enviar del todo: si acaba llegando, también se elimina.
        guard message.state == nil else { Task { _ = await GroupChats.delete(message.id) }; return }
        Task { if !(await GroupChats.delete(message.id)) { cancelled.remove(message.id); Haptics.error(); tell("No se pudo eliminar. Inténtalo de nuevo."); await load() } }
    }
    private func cheer(_ message: GroupMessage) {
        let on = !message.cheered
        Haptics.tap()
        withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.25)) { edit(message.id) { $0.cheered = on; $0.cheers = max(0, $0.cheers + (on ? 1 : -1)) } }
        Task { if !(await GroupChats.cheer(message.id, on)) { Haptics.error(); await load() } }
    }
    private func tell(_ words: String) {
        withAnimation { note = words }
        A11y.announce(words)
        Task { try? await Task.sleep(for: .seconds(4)); withAnimation { if note == words { note = nil } } }
    }
    private func copy(_ words: String) {
        #if os(iOS)
        UIPasteboard.general.string = words
        #else
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(words, forType: .string)
        #endif
        Haptics.selection()
    }
}

/// La imagen de un mensaje (`ChatImage.tsx` en la web): guarda su sitio mientras llega.
struct ChatImage: View {
    let id: UUID
    var page = 0
    var ratio: Double?
    @State private var image: PlatformImage?
    @State private var failed = false

    var body: some View {
        Color.clear.aspectRatio(CGFloat(ratio ?? 0.8), contentMode: .fit)
            .overlay {
                if let image = image ?? GroupChats.ready(id, page: page) { Image(platformImage: image).resizable().scaledToFill().transition(.opacity) }
                else if failed { Text("No se ha podido cargar").font(.apFootnote).foregroundStyle(Palette.muted).multilineTextAlignment(.center).padding(16) }
            }
            .background(Palette.secondary).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).contentShape(Rectangle())
            .task(id: id) {
                let next = await GroupChats.image(id, page: page)
                guard !Task.isCancelled else { return }
                withAnimation(.smooth(duration: 0.2)) { image = next; failed = next == nil }
            }
    }
}

/// Varias que se deslizan con el dedo, con sus puntos debajo (`Carousel` en la web).
struct ChatCarousel<Page: View>: View {
    let count: Int
    let ratio: Double
    var onOpen: ((Int) -> Void)?
    @ViewBuilder let page: (Int) -> Page
    @State private var selection: Int? = 0
    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) { ForEach(0..<count, id: \.self) { page($0).containerRelativeFrame(.horizontal) } }.scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging).scrollPosition(id: $selection).aspectRatio(CGFloat(ratio), contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            HStack(spacing: 6) { ForEach(0..<count, id: \.self) { Circle().fill($0 == (selection ?? 0) ? Palette.foreground : Palette.foreground.opacity(0.22)).frame(width: 6, height: 6) } }
        }
        .onTapGesture { onOpen?(selection ?? 0) }
        .accessibilityElement(children: .ignore).accessibilityLabel("Imagen \((selection ?? 0) + 1) de \(count)")
        .accessibilityAdjustableAction { selection = min(count - 1, max(0, (selection ?? 0) + ($0 == .increment ? 1 : -1))) }
    }
}

/// Las imágenes de un mensaje, a pantalla completa.
private struct ChatImageViewer: View {
    let id: UUID
    let pages: Int
    let start: Int
    let onClose: () -> Void
    @State private var selection: Int?
    private struct Full: View {
        let id: UUID, page: Int
        @State private var image: PlatformImage?
        var body: some View {
            Group { if let image { Image(platformImage: image).resizable().scaledToFit().accessibilityLabel("Imagen") } else { ProgressView().tint(.white) } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .task { image = GroupChats.ready(id, page: page); if image == nil { image = await GroupChats.image(id, page: page) } }
        }
    }
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if pages > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) { ForEach(0..<pages, id: \.self) { Full(id: id, page: $0).containerRelativeFrame([.horizontal, .vertical]) } }.scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging).scrollPosition(id: $selection)
                .onAppear { selection = start }
                .overlay(alignment: .bottom) {
                    HStack(spacing: 6) { ForEach(0..<pages, id: \.self) { Circle().fill(.white.opacity($0 == (selection ?? start) ? 1 : 0.3)).frame(width: 6, height: 6) } }.padding(.bottom, 24)
                }
            } else { Full(id: id, page: 0) }
        }
        .overlay(alignment: .topLeading) {
            Button { Haptics.selection(); onClose() } label: { Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).padding(.leading, 8).accessibilityLabel("Cerrar")
        }
    }
}

/// Lo que se va a enviar desde el «+» del chat, a la vista antes de mandarlo (`ChatAttach.tsx` en la web).
struct ChatDraft: View {
    enum Kind: Identifiable {
        case photo(PlatformImage), workout, scan, routine
        var title: String { switch self { case .photo: "Foto"; case .workout: "Mi último entreno"; case .scan: "Mi último escáner"; case .routine: "Una rutina" } }
        var id: String { title }
    }
    struct Own: Identifiable { let id: String; let name: String; let days: [DayPlan] }
    static let failed = "No se pudo preparar. Inténtalo de nuevo."
    static let notSent = "No se pudo enviar. Inténtalo de nuevo."
    static let limit = "Hoy ya has enviado veinte imágenes. Mañana, más."

    let group: FriendGroup
    let kind: Kind
    let onSent: () async -> Void
    @EnvironmentObject private var session: SessionModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var images: [PlatformImage]?
    @State private var routines: [Own]?
    /// Por qué no hay nada que enseñar.
    @State private var empty: String?
    @State private var busy: String?
    @State private var note: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let empty { Text(empty).font(.apSubhead).foregroundStyle(Palette.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity) }
                else if let routines { list(routines) }
                else if let images, images.count > 1 {
                    ChatCarousel(count: images.count, ratio: 0.8) { Image(platformImage: images[$0]).resizable().scaledToFit() }.frame(maxWidth: .infinity, maxHeight: .infinity).transition(.opacity)
                } else if let image = images?.first {
                    Image(platformImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityLabel("Lo que vas a enviar").transition(.opacity)
                } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
                if let note { Text(note).font(.apFootnote).foregroundStyle(Palette.muted) }
                if let images {
                    Button { send("image") { await GroupChats.send(group.id, images: images) } } label: { if busy != nil { ProgressView().tint(Palette.onPrimary) } else { Text("Enviar") } }
                        .buttonStyle(.pill).disabled(busy != nil)
                }
            }
            .padding(20).screenBackground()
            .navigationTitle(kind.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
        .task { await prepare() }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 560)
        #endif
    }

    private func list(_ routines: [Own]) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(routines.enumerated()), id: \.element.id) { i, routine in
                    HStack(spacing: 12) {
                        Group { if let url = routine.days.compactMap(\.cover_url).first(where: { !$0.isEmpty }) { RoutineCardCover(url: url, key: routine.name) } else { RoutineCover(days: routine.days) } }
                            .frame(width: 80, height: 56).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(routine.name).font(.apHeadline).foregroundStyle(Palette.foreground).rowLine()
                            Text(Self.line(routine.days)).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Button { send(routine.id) { await SharedRoutine.send(toGroup: group.id, name: routine.name, days: routine.days, key: routine.id) ? .sent : .error } } label: { if busy == routine.id { ProgressView().tint(Palette.onPrimary) } else { Text("Enviar") } }
                            .buttonStyle(PillButtonStyle(kind: .primary, height: 44)).fixedSize().disabled(busy != nil).accessibilityLabel("Enviar \(routine.name)")
                    }
                    .padding(.vertical, 10)
                    .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                }
            }
            .padding(.horizontal, 16).surface(Radius.card)
        }
    }

    private func send(_ key: String, _ job: @escaping () async -> GroupChats.Answer) {
        Haptics.tap(); busy = key; note = nil
        Task {
            let answer = await job()
            busy = nil
            guard answer == .sent else { Haptics.error(); note = answer == .limit ? Self.limit : Self.notSent; return }
            Haptics.success(); dismiss(); await onSent()
        }
    }

    private func prepare() async {
        guard images == nil, routines == nil, let userId = session.userId else { return }
        switch kind {
        case .photo(let chosen): images = [chosen]
        case .workout: await card(none: "Aún no tienes ningún entreno.") { try await Self.lastWorkout(userId, light: scheme == .light) }
        case .scan: await card(none: "Aún no tienes ningún escáner.") { try await Self.lastScan(userId).map { [$0] } }
        case .routine:
            let found = await Self.own(userId)
            withAnimation(.smooth(duration: 0.2)) { if found.isEmpty { empty = "Aún no tienes rutinas." } else { routines = found } }
        }
    }
    private func card(none: String, _ make: () async throws -> [PlatformImage]?) async {
        do {
            let made = try await make()
            withAnimation(.smooth(duration: 0.2)) { images = made; if made == nil { empty = none } }
        } catch { if !Task.isCancelled { empty = Self.failed } }
    }

    /// «3 sesiones · Push, Pull, Legs» (`chatRoutineLine` en la web).
    static func line(_ days: [DayPlan]) -> String {
        let names = days.compactMap { $0.day_title?.nilIfEmpty }.joined(separator: ", ")
        return "\(days.count) \(days.count == 1 ? "sesión" : "sesiones")" + (names.isEmpty ? "" : " · \(names)")
    }
    /// El carrusel de tu último entreno, el mismo que salió al terminarlo (`lastWorkoutCards` en la web); `nil` si aún no hay.
    private static func lastWorkout(_ userId: UUID, light: Bool) async throws -> [PlatformImage]? {
        let rows: [RecentSession.Row] = try await Backend.client.from("workout_logs").select("exercise_name, day_label, logged_at, sets_completed")
            .eq("user_id", value: userId).order("logged_at", ascending: false).order("created_at", ascending: true).limit(40).execute().value
        let plans = (try? await TrainingRepo.plan(userId: userId)) ?? []
        guard let last = RecentSession.build(rows, plans: plans, limit: 1).first else { return nil }
        let names = Set(last.exercises.map(\.name))
        let logs = Dictionary(rows.filter { $0.logged_at.hasPrefix(last.date) && names.contains($0.exercise_name) }.map { ($0.exercise_name, $0.sets_completed ?? []) }, uniquingKeysWith: { $0 + $1 })
        let groups = Dictionary(plans.flatMap { $0.exercises ?? [] }.map { ($0.name, $0.muscle_group) }, uniquingKeysWith: { a, _ in a })
        // Series por músculo, como al terminar: los que ayudan cuentan la mitad.
        var counts: [String: Double] = [:]
        for exercise in last.exercises {
            let worked = musclesForExercise(name: exercise.name, muscleGroup: groups[exercise.name] ?? nil)
            for muscle in worked.primary { counts[muscle, default: 0] += Double(exercise.sets) }
            for muscle in worked.synergists { counts[muscle, default: 0] += Double(exercise.sets) * 0.5 }
        }
        let wins = await WorkoutWins.of(logs, date: last.date, userId: userId, celebrate: false)
        let cards = WorkoutCard.carousel(name: last.title, exercises: last.exercises.count, lines: last.exercises.map { .init(text: $0.name, detail: $0.best, sets: $0.sets) },
                                         time: nil, volume: last.volumeKg, sets: last.sets, counts: counts, wins: wins, record: nil)
        let made = await ShareRender.cards(cards, light: light)
        return made.isEmpty ? nil : made
    }
    /// La tarjeta de tu último escáner, con su foto; `nil` si aún no hay.
    private static func lastScan(_ userId: UUID) async throws -> PlatformImage? {
        struct Row: Decodable { let id: String }
        let rows: [Row] = try await Backend.client.from("scan_history").select("id").eq("user_id", value: userId).order("taken_at", ascending: false).limit(1).execute().value
        guard let id = rows.first?.id, case .loaded(let info) = await PhotoScanInfo.load(scanId: id), let result = info.result else { return nil }
        var photo: PlatformImage?
        if let url = await ProgressModel.scanPhoto(id, userId: userId) { photo = await ImageCache.shared.load(url, maxSide: MediaSizing.hero) }
        return ShareRender.png(ScanShareCardView(result: result, photo: photo), name: "autopilot-chat-escaner").flatMap(PlatformImage.saved)
    }
    /// Las de tu semana y las guardadas, sin repetir.
    static func own(_ userId: UUID) async -> [Own] {
        async let plans = try? TrainingRepo.plan(userId: userId)
        await CustomRoutines.pullLibrary(userId: userId)
        let week = (await plans ?? []).filter { $0.isGym && !($0.exercises ?? []).isEmpty }
        var out: [Own] = [], seen: Set<String> = []
        // Las sesiones del autopiloto (sin `routine_id`) son días de una misma rutina, como en Mis rutinas.
        let auto = week.filter { $0.routine_id == nil }.map { plan in var copy = plan; copy.day_title = plan.day_title?.nilIfEmpty ?? plan.routine_name?.nilIfEmpty; return copy }
        if !auto.isEmpty, seen.insert(CustomRoutines.print(auto.map { $0.exercises ?? [] })).inserted {
            out.append(Own(id: "", name: RoutineGroupName.forPlan(auto.map { $0.day_title ?? $0.sessionName }), days: auto))
        }
        for source in [week.filter { $0.routine_id != nil }, CustomRoutines.mine(userId: userId.uuidString)] {
            let keys = source.map(CustomRoutines.routineKey).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            for key in keys {
                let days = source.filter { CustomRoutines.routineKey($0) == key }, mark = CustomRoutines.print(days.map { $0.exercises ?? [] })
                guard !mark.isEmpty, seen.insert(mark).inserted, let first = days.first else { continue }
                out.append(Own(id: key.isEmpty ? mark : key, name: CustomRoutines.name(first), days: days))
            }
        }
        return out
    }
}

/// «Enviar a un grupo», debajo de «Compartir» (`SendToGroup.tsx` en la web). Sin grupos no se enseña.
struct SendToGroupButton: View {
    /// Lo que se manda: una imagen o todas las del carrusel.
    let make: () async -> [PlatformImage]
    @State private var making = false
    @ObservedObject private var chats = GroupChats.shared
    @State private var sending: SendToGroupSheet.Picture?
    var body: some View {
        if chats.all != nil, chats.groups?.contains(where: \.joined) == true {
            Button {
                guard !making else { return }
                Haptics.tap(); making = true
                Task { let images = await make(); making = false; if !images.isEmpty { sending = .init(images: images) } }
            } label: { Label("Enviar a un grupo", systemImage: "person.2") }
                .buttonStyle(.pillSecondary)
                .sheet(item: $sending) { SendToGroupSheet(images: $0.images) }
        }
    }
}

struct SendToGroupSheet: View {
    struct Picture: Identifiable { let id = UUID(); let images: [PlatformImage] }
    let images: [PlatformImage]
    @Environment(\.dismiss) private var dismiss
    @State private var sending: Set<UUID> = []
    @State private var sent: Set<UUID> = []
    @State private var note: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Sale en su chat y solo la ven quienes están dentro. Puedes borrarla cuando quieras.").font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(Array((GroupChats.shared.groups ?? []).filter(\.joined).enumerated()), id: \.element.id) { i, group in
                            row(group).overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                        }
                    }
                    .surface(Radius.card)
                    if let note { Text(note).font(.apFootnote).foregroundStyle(Palette.destructive) }
                }
                .padding(20)
            }
            .screenBackground()
            .navigationTitle("Enviar a un grupo")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ group: FriendGroup) -> some View {
        HStack(spacing: 12) {
            AvatarView(name: group.name, url: group.photo_url, size: 40)
            Text(group.name).font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            if sent.contains(group.id) {
                Label("Enviada", systemImage: "checkmark").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted).frame(minHeight: 44)
            } else {
                Button { send(group.id) } label: { if sending.contains(group.id) { ProgressView().tint(Palette.onPrimary) } else { Text("Enviar") } }
                    .buttonStyle(PillButtonStyle(kind: .primary, height: 44)).fixedSize().disabled(sending.contains(group.id)).accessibilityLabel("Enviar a \(group.name)")
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }
    private func send(_ group: UUID) {
        Haptics.tap(); note = nil; sending.insert(group)
        Task {
            let answer = await GroupChats.send(group, images: images)
            sending.remove(group)
            guard answer == .sent else { Haptics.error(); note = answer == .limit ? ChatDraft.limit : ChatDraft.notSent; return }
            Haptics.success()
            withAnimation(.snappy) { _ = sent.insert(group) }
            await GroupChats.shared.refresh()
        }
    }
}

/// Tus amigos y tu grupo, arriba en todas las pestañas (`FriendsButton.tsx` en la web): un toque y estás en el chat.
struct FriendsButton: View {
    /// Abre la página «Amigos».
    let onOpenPage: () -> Void
    @EnvironmentObject private var session: SessionModel
    @ObservedObject private var chats = GroupChats.shared
    @ObservedObject private var social = Friends.shared
    @State private var open: FriendGroup?
    @State private var rival: FriendsSection.Friend?

    var body: some View {
        Button { Haptics.selection(); if let group = chats.direct { open = group } else { onOpenPage() } } label: {
            Image(systemName: "person.2")
                .overlay(alignment: .topTrailing) { if chats.unread > 0 { Circle().fill(Palette.brandGold).frame(width: 9, height: 9).offset(x: 3, y: -3) } }
        }
        .tint(Palette.foreground)
        .accessibilityLabel(chats.unread > 0 ? "Amigos y grupos, \(chats.unreadText)" : "Amigos y grupos")
        .sheet(item: $open) { group in
            GroupScreen(group: group, reload: { await FriendGroup.load() ?? chats.groups ?? [] }, onOpenFriend: { id in after { rival = social.friends.first { $0.friend_id == id } } }, onAll: { after(onOpenPage) })
                .task { if !social.loaded { await social.load(session.userId) } }
        }
        .sheet(item: $rival) { friend in FriendVersus(friend: friend, ranks: session.userIdString.flatMap { HabitProgress.ready[$0]?.ranks } ?? [:], faces: social.faces) { await social.load(session.userId) } }
    }
    /// Primero se cierra el chat.
    private func after(_ next: @escaping () -> Void) { open = nil; Task { try? await Task.sleep(for: .seconds(0.45)); next() } }
}

/// La página «Amigos», abierta desde arriba: el único sitio donde viven.
struct FriendsPage: View {
    var body: some View {
        ScrollView {
            FriendsSection().padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 16)
                .frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .navigationTitle("Amigos")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// Un grupo abierto: su chat y, en «Grupo», el ranking, quién está, editarlo y salir.
private struct GroupScreen: View {
    @State var group: FriendGroup
    let reload: () async -> [FriendGroup]
    let onOpenFriend: (UUID) -> Void
    /// Abierto desde arriba: a tus amigos y los demás grupos.
    var onAll: (() -> Void)?
    @ObservedObject private var social = Friends.shared
    @Environment(\.dismiss) private var dismiss
    @State private var editing: GroupEditor.Mode?
    @State private var leaving = false
    @State private var removing: FriendGroup.Guest?
    @State private var blocking: FriendGroup.Guest?
    @State private var reporting: Safety.Target?
    @State private var board: RankBoard?
    /// A quién le acabas de pedir amistad, y lo que se te dice.
    @State private var asked: Set<UUID> = []
    @State private var note: String?
    @State private var failed = false
    @EnvironmentObject private var session: SessionModel
    @State private var levels: [UUID: [String: Int]] = [:]
    @State private var muscles: [GroupMuscle] = []
    @ObservedObject private var chats = GroupChats.shared
    /// 0, el chat; 1, el grupo. Sin nadie más dentro, al revés.
    @State private var tab = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if chats.all != nil { SegmentedPill(options: ["Chat", "Grupo"], selection: $tab).padding(.horizontal, 16).padding(.vertical, 8) }
                if chats.all != nil, tab == 0 { GroupChatView(group: group) { reporting = $0 } } else { content }
            }
            .onAppear { if group.people.count < 2 { tab = 1 } }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(group.name)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
                if let onAll { ToolbarItem(placement: .primaryAction) { Button("Amigos") { Haptics.selection(); onAll() } } }
            }
        }
        .sheet(item: $editing) { mode in GroupEditor(mode: mode, group: group) { await refresh() } }
        .confirmationDialog("¿Sacar a \(removing?.name ?? "") de «\(group.name)»?", isPresented: asksRemoval, titleVisibility: .visible, presenting: removing) { person in
            Button("Sacar del grupo", role: .destructive) { remove(person.user_id) }
        }
        .task(id: group.people.map(\.user_id)) { await loadLevels() }
        .sheet(item: $reporting) { target in ReportSheet(target: target) { await gone() } }
        .confirmationDialog("¿Bloquear a \(blocking?.name ?? "")?", isPresented: asksBlock, titleVisibility: .visible, presenting: blocking) { person in
            Button("Bloquear", role: .destructive) {
                Task {
                    guard await Safety.block(person.user_id) else { Haptics.error(); failed = true; return }
                    Haptics.success(); await gone()
                }
            }
        } message: { _ in Text(Safety.blockHint) }
        .confirmationDialog("¿Salir de «\(group.name)»?", isPresented: $leaving, titleVisibility: .visible) {
            Button("Salir del grupo", role: .destructive) {
                Task {
                    guard await FriendGroup.leave(group.id) else { Haptics.error(); failed = true; return }
                    dismiss(); _ = await reload()
                }
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                if group.people.count > 1 {
                    compare
                } else {
                    Text("\(group.place(true)). Empieza cuando entre alguien más.").font(.apSubhead).foregroundStyle(Palette.muted)
                }
                if !muscles.isEmpty { GroupMusclesCard(group: group, levels: levels, muscles: muscles).transition(.opacity) }
                GroupPeopleCard(group: group, asked: asked, onFriend: onOpenFriend, onAsk: ask, onAdd: { Haptics.tap(); editing = .add }, onAdmin: setAdmin, onRemove: { removing = $0 },
                                onReport: { reporting = .init(name: $0.name, user: $0.user_id, group: group.id) }, onBlock: { blocking = $0 })
                if let note { Text(note).font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 4).transition(.opacity) }
                if let muted = chats.info(group.id)?.muted {
                    Button(muted ? "Activar avisos" : "Silenciar avisos") { mute(!muted) }.font(.apBody).buttonStyle(.plain).foregroundStyle(Palette.foreground).frame(maxWidth: .infinity, minHeight: 48)
                }
                Button("Denunciar grupo") { Haptics.tap(); reporting = .init(name: "«\(group.name)»", group: group.id) }.font(.apBody).buttonStyle(.plain).foregroundStyle(Palette.foreground).frame(maxWidth: .infinity, minHeight: 48)
                Button("Salir del grupo", role: .destructive) { leaving = true }.font(.apBody).foregroundStyle(Palette.destructive).frame(maxWidth: .infinity, minHeight: 48)
                if failed { Text(FriendGroup.failed).font(.apFootnote).foregroundStyle(Palette.muted) }
            }
            .padding(20)
        }
    }

    /// El ranking y los músculos; sin Plus, qué añade (`GroupCompare` en la web).
    @ViewBuilder private var compare: some View {
        if let board, board.plus, board.rows.count > 1 {
            RankingCard(board: board, faces: group.faces, opens: { id in social.friends.contains { $0.friend_id == id } }, onOpen: onOpenFriend).transition(.opacity)
        } else if board?.plus == false {
            SocialPlusCard(place: .group) { await social.load(session.userId); await loadLevels() }
        }
    }
    private func loadLevels() async {
        guard group.people.count > 1 else { return }
        async let next = RankBoard.load(group.id)
        async let found = GroupMuscle.load(group.id)
        let (ranking, value) = await (next, found)
        withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.3)) {
            if let ranking { board = ranking }
            if let value { levels = value; muscles = GroupMuscle.of(group.people, value) }
        }
    }
    private func mute(_ on: Bool) {
        Haptics.tap()
        Task {
            let done = await GroupChats.mute(group.id, on)
            if done { Haptics.success() } else { Haptics.error() }
            await chats.refresh()
            withAnimation(.smooth(duration: 0.3)) { note = !done ? FriendGroup.failed : on ? "No te avisaremos de este grupo." : "Te avisaremos de lo que se diga." }
            if let note { A11y.announce(note) }
        }
    }
    /// Ya no os veis: ni aquí ni entre tus amigos.
    private func gone() async { await refresh(); await social.load(session.userId) }
    private var asksBlock: Binding<Bool> { Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }) }

    private var asksRemoval: Binding<Bool> { Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }) }

    private var hero: some View {
        VStack(spacing: 8) {
            AvatarView(name: group.name, url: group.photo_url, size: 84)
            if let about = group.description, !about.isEmpty { Text(about).font(.apSubhead).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
            if group.mine { Button("Editar grupo") { Haptics.tap(); editing = .edit }.font(.apSubhead.weight(.semibold)).buttonStyle(.plain).frame(minHeight: 44) }
        }
        .frame(maxWidth: .infinity)
    }

    /// Se ve al momento; si el servidor dice que no, vuelve.
    private func change(_ edit: (inout FriendGroup) -> Void, _ job: @escaping () async -> Bool) {
        let before = group
        withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.3)) { edit(&group); failed = false }
        Task {
            if await job() { Haptics.success(); await refresh() } else { Haptics.error(); withAnimation { group = before; failed = true } }
        }
    }
    private func ask(_ user: UUID) {
        Haptics.tap(); asked.insert(user)
        Task {
            let answer = await FriendGroup.ask(group.id, user), good = ["sent", "added", "friends"].contains(answer)
            if good { Haptics.success() } else { Haptics.error(); asked.remove(user) }
            withAnimation(.smooth(duration: 0.3)) { note = Friends.answers[answer] }
            if let note { A11y.announce(note) }
            if answer == "added" || answer == "friends" { await social.load(session.userId) }
        }
    }
    private func setAdmin(_ user: UUID, _ on: Bool) {
        let id = group.id
        change({ group in if let i = group.people.firstIndex(where: { $0.user_id == user }) { group.people[i].is_admin = on } }, { await FriendGroup.setAdmin(id, user, on) })
    }
    private func remove(_ user: UUID) {
        let id = group.id
        change({ group in group.people.removeAll { $0.user_id == user }; group.waiting.removeAll { $0 == user }; group.pending?.removeAll { $0.user_id == user } }, { await FriendGroup.leave(id, user) })
    }

    private func refresh() async {
        if let next = await reload().first(where: { $0.id == group.id }) { withAnimation(.smooth(duration: 0.3)) { group = next } }
    }
}

/// Quién está y quién administra; al tocar a alguien, compararos o añadirlo a amigos y, si administras tú, nombrarlo y sacarlo (`GroupPeople` en la web).
private struct GroupPeopleCard: View {
    let group: FriendGroup
    let asked: Set<UUID>
    let onFriend: (UUID) -> Void
    let onAsk: (UUID) -> Void
    let onAdd: () -> Void
    let onAdmin: (UUID, Bool) -> Void
    let onRemove: (FriendGroup.Guest) -> Void
    let onReport: (FriendGroup.Guest) -> Void
    let onBlock: (FriendGroup.Guest) -> Void
    @ObservedObject private var social = Friends.shared

    private var people: [FriendGroup.Person] {
        group.people.sorted { a, b in
            if a.is_me != b.is_me { return a.is_me }
            let x = a.is_admin == true, y = b.is_admin == true
            return x != y ? x : a.name.localizedCompare(b.name) == .orderedAscending
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(group.people.count == 1 ? "1 persona" : "\(group.people.count) personas").font(.apTitle3).accessibilityAddTraits(.isHeader).padding(.bottom, 4)
            ForEach(Array(people.enumerated()), id: \.element.user_id) { i, person in
                row(person).overlay(alignment: .top) { if i > 0 { line } }
            }
            ForEach(group.pending ?? [], id: \.user_id) { guest in
                HStack(spacing: 12) {
                    face(guest.name, guest.avatar_url).opacity(0.5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(guest.name).font(.apBody).rowLine()
                        Text("Sin responder").font(.apFootnote)
                    }
                    .foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
                    if group.mine {
                        Button { onRemove(guest) } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted).frame(width: 44, height: 44).contentShape(Rectangle()) }
                            .buttonStyle(.plain).accessibilityLabel("Quitar la invitación de \(guest.name)")
                    }
                }
                .frame(minHeight: 60).overlay(alignment: .top) { line }
            }
            if group.mine {
                Button(action: onAdd) {
                    HStack { Text("Añadir personas").font(.apBody); Spacer(); Image(systemName: "plus").font(.system(size: 17, weight: .medium)).accessibilityHidden(true) }
                        .foregroundStyle(Palette.foreground).frame(minHeight: 52).contentShape(Rectangle())
                }
                .buttonStyle(.plain).overlay(alignment: .top) { line }
            }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 4).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
    }

    private var line: some View { Rectangle().fill(Palette.separator).frame(height: 0.5) }
    private func face(_ name: String, _ url: String?) -> some View { AvatarView(name: name.replacingOccurrences(of: "@", with: ""), url: url, size: 36) }

    @ViewBuilder private func row(_ person: FriendGroup.Person) -> some View {
        if !person.is_me {
            let id = person.user_id, sent = asked.contains(id), guest = FriendGroup.Guest(user_id: person.user_id, name: person.name, avatar_url: person.avatar_url)
            Menu {
                if social.friends.contains(where: { $0.friend_id == id }) { Button("Comparar músculos") { Haptics.selection(); onFriend(id) } }
                else { Button(sent ? "Solicitud enviada" : "Añadir a amigos") { onAsk(id) }.disabled(sent) }
                if group.mine, person.is_creator != true {
                    Button(person.is_admin == true ? "Quitar como administrador" : "Hacer administrador") { Haptics.selection(); onAdmin(id, person.is_admin != true) }
                    Button("Sacar del grupo", role: .destructive) { onRemove(guest) }
                }
                Button("Denunciar") { onReport(guest) }
                Button("Bloquear", role: .destructive) { onBlock(guest) }
            } label: { label(person, options: true) }
            .buttonStyle(.plain).accessibilityHint("Opciones")
        } else { label(person, options: false) }
    }

    private func label(_ person: FriendGroup.Person, options: Bool) -> some View {
        HStack(spacing: 12) {
            face(person.name, person.avatar_url)
            Text(person.is_me ? "Tú" : person.name).font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground).rowLine().frame(maxWidth: .infinity, alignment: .leading)
            if person.is_admin == true { Text("Administrador").font(.apFootnote).foregroundStyle(Palette.muted) }
            if options { Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.muted).accessibilityHidden(true) }
        }
        .frame(minHeight: 60).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// Foto, nombre, descripción y gente: el mismo sitio para crear, editar y añadir (`GroupEditor` en la web).
private struct GroupEditor: View {
    enum Mode: String, Identifiable { case new, edit, add; var id: String { rawValue } }
    let mode: Mode
    let group: FriendGroup?
    let onSaved: () async -> Void
    @EnvironmentObject private var session: SessionModel
    @ObservedObject private var social = Friends.shared
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var about: String
    @State private var photo: String?
    @State private var item: PhotosPickerItem?
    @State private var picked: Set<UUID> = []
    @State private var uploading = false
    @State private var busy = false
    @State private var note: String?

    init(mode: Mode, group: FriendGroup?, onSaved: @escaping () async -> Void) {
        self.mode = mode; self.group = group; self.onSaved = onSaved
        _name = State(initialValue: group?.name ?? ""); _about = State(initialValue: group?.description ?? ""); _photo = State(initialValue: group?.photo_url)
    }

    private var friends: [FriendsSection.Friend] { mode == .edit ? [] : social.friends.filter { friend in !(group?.inside.contains(friend.friend_id) ?? false) } }
    private var clean: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30)) }
    private var cleanAbout: String { String(about.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)) }
    private var ready: Bool { mode == .add ? !picked.isEmpty : !clean.isEmpty && (mode == .edit || !picked.isEmpty) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if mode != .add {
                        photoPicker
                        field("Nombre del grupo") { TextField("Los del gym", text: $name).submitLabel(.done).frame(minHeight: 48) }
                        field("Descripción") { TextField("De qué va el grupo (si quieres)", text: $about, axis: .vertical).lineLimit(2...5).padding(.vertical, 12) }
                    }
                    if mode == .add, friends.isEmpty { Text("Tus amigos ya están en el grupo.").font(.apSubhead).foregroundStyle(Palette.muted) }
                    if !friends.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(Array(friends.enumerated()), id: \.element.id) { i, friend in
                                row(friend).overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                            }
                        }
                        .padding(.horizontal, 16).surface(Radius.card)
                    }
                    if let note { Text(note).font(.apFootnote).foregroundStyle(Palette.muted) }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                if mode != .add || !friends.isEmpty {
                    Button(mode == .new ? "Crear grupo" : mode == .add ? "Invitar" : "Guardar") { Task { await save() } }.buttonStyle(.pill)
                        .disabled(busy || uploading || !ready).padding(.horizontal, 20).padding(.vertical, 12).background(Palette.background)
                }
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(mode == .new ? "Grupo nuevo" : mode == .add ? "Añadir personas" : "Editar grupo")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
        .onChange(of: item) { _, item in Task { await upload(item) } }
    }

    private var photoPicker: some View {
        VStack(spacing: 4) {
            PhotosPicker(selection: $item, matching: .images) {
                VStack(spacing: 8) {
                    AvatarView(name: clean.isEmpty ? "G" : clean, url: photo, size: 84)
                    Text(uploading ? "Subiendo…" : photo == nil ? "Poner foto" : "Cambiar foto").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(uploading).accessibilityLabel(photo == nil ? "Poner foto" : "Cambiar foto")
            if photo != nil, !uploading {
                Button("Quitar la foto") { Haptics.selection(); photo = nil }.font(.apSubhead).buttonStyle(.plain).foregroundStyle(Palette.muted).frame(minHeight: 44)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func field(_ title: String, @ViewBuilder _ input: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.apFootnote).foregroundStyle(Palette.muted)
            input().textFieldStyle(.plain).padding(.horizontal, 16).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func row(_ friend: FriendsSection.Friend) -> some View {
        let id = friend.friend_id, on = picked.contains(id)
        return Button { Haptics.selection(); if on { picked.remove(id) } else { picked.insert(id) } } label: {
            HStack(spacing: 12) {
                AvatarView(name: friend.shown(social.faces), url: social.faces.first { $0.friend_id == id }?.avatar_url, size: 36)
                Text(friend.shown(social.faces)).font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground).rowLine().frame(maxWidth: .infinity, alignment: .leading)
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? Palette.brandGold : Palette.foreground.opacity(0.1)).frame(width: 28, height: 28)
                    .overlay { if on { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.onGold) } }
            }
            .frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func upload(_ picked: PhotosPickerItem?) async {
        guard let picked, let userId = session.userId else { return }
        uploading = true; note = nil
        defer { uploading = false; item = nil }
        guard let data = try? await picked.loadTransferable(type: Data.self), let jpeg = PlatformImage(data: data)?.jpegData(maxSide: 800),
              let url = await RoutineCoverUpload.upload(userId: userId, routineId: "group-\(UUID().uuidString.lowercased())", jpeg: jpeg) else {
            Haptics.error(); note = "No se pudo subir la foto. Inténtalo de nuevo."; return
        }
        photo = url
        Haptics.success()
    }

    private func save() async {
        guard !busy, ready else { return }
        busy = true
        defer { busy = false }
        var problem: String?
        if mode == .add, let group { problem = await FriendGroup.invite(group.id, picked) ? nil : FriendGroup.failed }
        else { problem = await FriendGroup.save(group, name: clean, description: cleanAbout, photo: photo, picked: picked) }
        if let problem { Haptics.error(); note = problem; return }
        Haptics.success()
        await onSaved()
        dismiss()
    }
}

/// Tus amigos en una tarjeta: cara y nombre, y se abren.
private struct FriendsList: View {
    let onOpen: (FriendsSection.Friend) -> Void
    @ObservedObject private var social = Friends.shared
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(social.friends.enumerated()), id: \.element.id) { i, friend in
                FriendRow(name: friend.shown(social.faces), url: social.faces.first { $0.friend_id == friend.friend_id }?.avatar_url) { onOpen(friend) }
                    .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
            }
        }
        .padding(.horizontal, 16).surface(Radius.card)
    }
}

/// Tú y un amigo, frente a frente: se abre tocándolo en el ranking o en Músculos (`FriendVersus.tsx` en la web).
struct FriendVersus: View {
    @Environment(\.dismiss) private var dismiss
    let friend: FriendsSection.Friend
    let ranks: [String: Int]
    let faces: [Face]
    let onRemoved: () async -> Void
    @State private var found: [String: Int]?
    /// 0, delante; 1, detrás.
    @State private var turned = 0
    @State private var removing = false
    @State private var blocking = false
    @State private var reporting: Safety.Target?
    @State private var failed = false
    @ObservedObject private var social = Friends.shared
    @EnvironmentObject private var session: SessionModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if social.board?.plus == false { free } else if let found { versus(friend, found) } else { ProgressView().frame(maxWidth: .infinity, minHeight: 240) }
                    if found != nil { FriendShowcaseView(friend: friend.friend_id, name: String(friend.shown(faces).split(separator: " ").first ?? "Tu amigo")) }
                    if failed { Text("No se pudo hacer. Inténtalo de nuevo.").font(.apFootnote).foregroundStyle(Palette.muted) }
                    VStack(spacing: 0) {
                        Button("Denunciar") { Haptics.tap(); reporting = .init(name: friend.shown(faces), user: friend.friend_id) }.foregroundStyle(Palette.foreground).frame(minHeight: 44)
                        Button("Bloquear") { blocking = true }.foregroundStyle(Palette.destructive).frame(minHeight: 44)
                        Button("Quitar de amigos") { removing = true }.foregroundStyle(Palette.destructive).frame(minHeight: 44)
                    }
                    .font(.apBody).buttonStyle(.plain)
                }
                .padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .background(Palette.background.ignoresSafeArea())
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } } }
            .confirmationDialog("¿Quitar a \(friend.shown(faces)) de tus amigos?", isPresented: $removing, titleVisibility: .visible) {
                Button("Quitar", role: .destructive) { Task { await remove() } }
            }
            .confirmationDialog("¿Bloquear a \(friend.shown(faces))?", isPresented: $blocking, titleVisibility: .visible) {
                Button("Bloquear", role: .destructive) {
                    Task {
                        guard await Safety.block(friend.friend_id) else { failed = true; Haptics.error(); return }
                        Haptics.success(); dismiss(); await onRemoved()
                    }
                }
            } message: { Text(Safety.blockHint) }
            .sheet(item: $reporting) { target in ReportSheet(target: target) { dismiss(); await onRemoved() } }
        }
        .presentationDragIndicator(.visible)
        .task { await loadRanks() }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 640)
        #endif
    }

    private func loadRanks() async { found = await MuscleRank.of(friend.friend_id) ?? [:] }

    /// Compararse es de Plus: sin él, su cara, qué añade Plus y lo que enseña.
    private var free: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                AvatarView(name: friend.shown(faces), url: faces.first { $0.friend_id == friend.friend_id }?.avatar_url, size: 84)
                Text(friend.shown(faces)).font(.apTitle2).rowLine().accessibilityAddTraits(.isHeader)
                if friend.shared_weeks > 0 { Text("Lleváis \(friend.shared_weeks) \(friend.shared_weeks == 1 ? "semana" : "semanas") entrenando los dos").font(.apSubhead).foregroundStyle(Palette.muted) }
            }
            SocialPlusCard(place: .versus, names: [friend.shown(faces)]) { await social.load(session.userId); await loadRanks() }
        }
    }

    private func remove() async {
        do {
            try await Backend.client.rpc("remove_friend", params: ["p_friend": friend.friend_id.uuidString]).execute()
            dismiss()
            await onRemoved()
        } catch { failed = true; Haptics.error() }
    }

    private func versus(_ friend: FriendsSection.Friend, _ other: [String: Int]) -> some View {
        // Solo los músculos que entrenáis los dos: lo que uno no entrena no es ganar.
        let gaps = ranks.compactMap { name, mine in other[name].map { (name: name, by: mine - $0) } }.sorted { $0.by != $1.by ? $0.by > $1.by : $0.name < $1.name }
        let wins = gaps.filter { $0.by > 0 }.count, losses = gaps.filter { $0.by < 0 }.count
        let onlyMe = ranks.keys.filter { other[$0] == nil }.sorted(), onlyThem = other.keys.filter { ranks[$0] == nil }.sorted()
        let first = String(friend.shown(faces).split(separator: " ").first ?? "tu amigo")
        return VStack(spacing: 16) {
            HStack {
                side("Tú", ranks, face: faces.first(where: \.is_me)?.avatar_url)
                VStack(spacing: 0) {
                    Text("VS").font(.inter(size: 24, weight: .heavy, relativeTo: .title2)).foregroundStyle(Palette.brandGold)
                    Text("\(wins) – \(losses)").font(.apHeadline.monospacedDigit())
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("Ganas en \(wins) músculos y \(friend.name) en \(losses)")
                side(friend.shown(faces), other, face: faces.first { $0.friend_id == friend.friend_id }?.avatar_url)
            }
            if friend.shared_weeks > 0 { Text("Lleváis \(friend.shared_weeks) \(friend.shared_weeks == 1 ? "semana" : "semanas") entrenando los dos").font(.apSubhead).foregroundStyle(Palette.muted) }
            // Una silueta por persona; el mando la gira.
            HStack(spacing: 24) { RankBody(ranks: ranks, back: turned == 1); RankBody(ranks: other, back: turned == 1) }.frame(height: 300)
            SegmentedPill(options: ["Delante", "Detrás"], selection: $turned).frame(maxWidth: 240)
            // Músculo a músculo: quién gana y por cuánto; tu nivel a la izquierda y el suyo a la derecha.
            if !gaps.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(gaps.enumerated()), id: \.element.name) { i, item in
                        row(item.name, by: item.by, other[item.name] ?? 0, rival: first)
                            .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                    }
                }
                .padding(.horizontal, 16).surface(Radius.card)
            } else if !other.isEmpty {
                Text("Aún no habéis entrenado los mismos músculos.").font(.apSubhead).foregroundStyle(Palette.muted)
            }
            if other.isEmpty { Text("\(first) aún no tiene niveles. Los verás cuando entrene con Autopilot.").font(.apSubhead).foregroundStyle(Palette.muted).multilineTextAlignment(.center) }
            if !other.isEmpty, !onlyMe.isEmpty || !onlyThem.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    if !onlyMe.isEmpty { Text("Solo tú: \(onlyMe.joined(separator: ", ").lowercased()).") }
                    if !onlyThem.isEmpty { Text("Solo \(first): \(onlyThem.joined(separator: ", ").lowercased()).") }
                }
                .font(.apFootnote).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Un músculo: quién gana y por cuántos niveles, entre el tuyo y el suyo.
    private func row(_ name: String, by: Int, _ theirs: Int, rival: String) -> some View {
        let mine = ranks[name] ?? 0, n = abs(by)
        let text = by == 0 ? "Empate" : "\(by > 0 ? "Ganas" : "Gana \(rival)") por \(n) \(n == 1 ? "nivel" : "niveles")"
        return HStack(spacing: 8) {
            mark(mine).frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 1) {
                Text(name).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
                Text(text).font(.apFootnote.weight(by > 0 ? .semibold : .regular)).foregroundStyle(by > 0 ? Palette.brandGold : Palette.muted)
            }
            .multilineTextAlignment(.center).layoutPriority(1)
            mark(theirs, right: true).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(minHeight: 64)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(text). Tú, \(MuscleRank.names[mine]); \(rival), \(MuscleRank.names[theirs])")
    }

    private func mark(_ level: Int, right: Bool = false) -> some View {
        HStack(spacing: 8) {
            if !right { Circle().fill(MuscleRank.colors[level]).frame(width: 10, height: 10) }
            Text(MuscleRank.names[level]).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.7)
            if right { Circle().fill(MuscleRank.colors[level]).frame(width: 10, height: 10) }
        }
    }

    private func side(_ name: String, _ ranks: [String: Int], face: String?) -> some View {
        let level = MuscleRank.overall(ranks)
        return VStack(spacing: 6) {
            AvatarView(name: name, url: face, size: 76)
                .overlay { Circle().strokeBorder(level.map { MuscleRank.colors[$0] } ?? Palette.muted, lineWidth: 3) }
            Text(name).font(.apHeadline).rowLine()
            Text(level.map { MuscleRank.names[$0] } ?? "Sin nivel").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}

// MARK: - Lo que enseña un amigo

/// Sus medallas y sus rutinas (`friendShowcase.ts` en la web; `20261231236000_friend_showcase.sql`). `nil` en lo que no enseña.
struct FriendShowcase: Decodable {
    struct Routine: Decodable, Identifiable { let key: String; let name: String; let cover_url: String?; let days: [DayPlan]; var id: String { key } }
    struct Mine: Codable, Equatable { var medals_public: Bool; var routines_public: Bool; /** «Ana ha entrenado Push» en tus grupos. */ var workouts_public: Bool?
        var postsWorkouts: Bool { get { workouts_public ?? true } set { workouts_public = newValue } }
    }
    let medals: [String]?
    let routines: [Routine]?

    static let answers = ["added": "Te espera en Entreno para guardarla.", "have": "Ya la tienes en Mis rutinas.", "missing": "Ya no la enseña.", "error": "No se pudo guardar. Inténtalo de nuevo."]

    /// `nil` si el servidor aún no tiene las funciones: no se enseña nada.
    static func mine() async -> Mine? {
        let rows: [Mine]? = try? await Backend.client.rpc("my_showcase").execute().value
        return rows?.first
    }
    static func save(_ value: Mine) async -> Bool {
        var params = ["p_medals": value.medals_public, "p_routines": value.routines_public]
        if let workouts = value.workouts_public { params["p_workouts"] = workouts }
        return (try? await Backend.client.rpc("set_my_showcase", params: params).execute()) != nil
    }
    static func publish(_ medals: [HabitRules.Achievement]) async {
        guard !medals.isEmpty else { return }
        _ = try? await Backend.client.rpc("set_my_medals", params: ["p_ids": medals.map(\.id)]).execute()
    }
    static func of(_ friend: UUID) async -> FriendShowcase? {
        try? await Backend.client.rpc("get_friend_showcase", params: ["p_friend": friend.uuidString]).execute().value
    }
    static func claim(_ friend: UUID, _ key: String) async -> String {
        let answer: String? = try? await Backend.client.rpc("claim_friend_routine", params: ["p_friend": friend.uuidString, "p_key": key]).execute().value
        return answer.flatMap { answers[$0] == nil ? nil : $0 } ?? "error"
    }
    /// Lo que no enseña, dicho en una línea.
    func hidden(_ name: String) -> String? {
        let what = [medals == nil ? "sus medallas" : nil, routines == nil ? "sus rutinas" : nil].compactMap { $0 }
        return what.isEmpty ? nil : "\(name) no enseña \(what.joined(separator: " ni "))."
    }
}

/// Las medallas y las rutinas que enseña un amigo, bajo la comparación (`FriendShowcase.tsx` en la web).
struct FriendShowcaseView: View {
    let friend: UUID
    let name: String
    @State private var show: FriendShowcase?
    @State private var open: String?
    @State private var taken: Set<String> = []
    @State private var note: String?

    var body: some View {
        // Con un contenedor de verdad: en un `Group` vacío la carga no llegaría a arrancar.
        VStack(alignment: .leading, spacing: 24) {
            if let show {
                if let ids = show.medals { medals(HabitRules.achievements.filter { ids.contains($0.id) }) }
                if let list = show.routines { routines(list) }
                if let hidden = show.hidden(name) { Text(hidden).font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 4) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
        .task {
            let found = await FriendShowcase.of(friend)
            withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.3)) { show = found }
        }
    }

    private func medals(_ list: [HabitRules.Achievement]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Sus medallas").font(.apTitle3).accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(list.count) de \(HabitRules.achievements.count)").font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
            }
            if list.isEmpty { Text("Aún no tiene ninguna.").font(.apSubhead).foregroundStyle(Palette.muted) }
            else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 3), spacing: 16) {
                    ForEach(list, id: \.id) { item in
                        VStack(spacing: 6) {
                            MedalArt(achievement: item, progress: 1).frame(width: 64, height: 64)
                            Text(item.title).font(.apFootnote.weight(.semibold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 16).surface(Radius.card)
            }
        }
    }

    private func routines(_ list: [FriendShowcase.Routine]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sus rutinas").font(.apTitle3).accessibilityAddTraits(.isHeader)
            if list.isEmpty { Text("Aún no tiene ninguna.").font(.apSubhead).foregroundStyle(Palette.muted) }
            ForEach(list) { card($0) }
            if let note { Text(note).font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 4) }
        }
    }

    private func card(_ routine: FriendShowcase.Routine) -> some View {
        let opened = open == routine.key
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if routine.cover_url?.nilIfEmpty != nil { RoutineCardCover(url: routine.cover_url, key: routine.name) } else { RoutineCover(days: routine.days) }
            }
            .frame(maxWidth: .infinity).frame(height: 128).clipped()
            Button { Haptics.selection(); withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.25)) { open = opened ? nil : routine.key } } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(routine.name).font(.apHeadline).foregroundStyle(Palette.foreground).rowLine()
                        Text(DayPlan.countLabel(routine.days.count, "sesión", "sesiones")).font(.apSubhead).foregroundStyle(Palette.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted.opacity(0.6))
                        .rotationEffect(.degrees(opened ? 180 : 0)).accessibilityHidden(true)
                }
                .padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint(opened ? "Oculta sus sesiones" : "Enseña sus sesiones")
            if opened { sessions(routine).transition(.opacity) }
        }
        .surface(Radius.card).clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private func sessions(_ routine: FriendShowcase.Routine) -> some View {
        let mine = taken.contains(routine.key)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(routine.days.enumerated()), id: \.offset) { i, day in
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.day_title?.nilIfEmpty ?? "Sesión \(i + 1)").font(.apSubhead.weight(.semibold))
                    Text((day.exercises ?? []).map(\.name).joined(separator: ", ")).font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
            }
            Button(mine ? "Te espera en Entreno" : "Quedármela") { take(routine.key) }.buttonStyle(PillButtonStyle(kind: .primary, height: 44)).disabled(mine)
        }
        .padding(.horizontal, 16).padding(.bottom, 16)
    }

    /// Responde al tocar; si falla, vuelve.
    private func take(_ key: String) {
        Haptics.tap(); taken.insert(key)
        Task {
            let answer = await FriendShowcase.claim(friend, key)
            if answer == "added" || answer == "have" { Haptics.success() } else { Haptics.error(); taken.remove(key) }
            withAnimation(.smooth(duration: 0.3)) { note = FriendShowcase.answers[answer] }
            if let note { A11y.announce(note) }
        }
    }
}

// MARK: - Niveles por músculo

/// Los cinco niveles en los tonos de la app: tierra, piedra, arena, oliva y oliva claro (`muscleRanks.ts` en la web).
enum MuscleRank {
    static let names = HabitRules.levels.map(\.name)
    static let colors: [Color] = [Color(red: 0.620, green: 0.467, blue: 0.353), Color(red: 0.678, green: 0.659, blue: 0.588), Color(red: 0.400, green: 0.455, blue: 0.235),
                                  Color(red: 0.584, green: 0.659, blue: 0.353), Color(red: 0.796, green: 0.855, blue: 0.627)]
    /// Tu nivel general: la media de tus músculos.
    static func overall(_ ranks: [String: Int]) -> Int? { ranks.isEmpty ? nil : Int((Double(ranks.values.reduce(0, +)) / Double(ranks.count)).rounded()) }

    /// Para que tus amigos puedan compararse. Sin la función en el servidor, nada.
    static func publish(_ ranks: [String: Int]) async {
        struct P: Encodable { let p_levels: [String: Int] }
        _ = try? await Backend.client.rpc("set_my_muscle_levels", params: P(p_levels: ranks)).execute()
    }
    /// Tu nivel por músculo, al día para tus amigos sin abrir Progreso: al abrir la app y tras cada entreno (`syncMuscleRanks` en la web).
    static func sync(userId: UUID, stamp: String) async {
        let key = "ranks-synced-3.\(userId.uuidString.lowercased())", value = "\(LocalDate.string())|\(stamp)"
        guard UserDefaults.standard.string(forKey: key) != value, let logs = await ProgressModel.allLogs(userId: userId), !logs.isEmpty else { return }
        let history = ProgressCompute.detail(allLogs: logs, recordRows: [], weightRows: []).history
        let ranks = HabitProgress.muscleRanks(history)
        guard !ranks.isEmpty else { return }
        await publish(ranks)
        await FriendShowcase.publish(HabitProgress.build(history: history).unlocked)
        UserDefaults.standard.set(value, forKey: key)
    }
    static func of(_ friend: UUID) async -> [String: Int]? {
        try? await Backend.client.rpc("get_friend_muscle_levels", params: ["p_friend": friend.uuidString]).execute().value
    }
}

/// La silueta con cada músculo del color de su nivel; lo no entrenado, en gris.
struct RankBody: View {
    let ranks: [String: Int]
    var back = false
    /// Lo no entrenado; en una imagen para compartir, la tinta de la imagen.
    var rest: Color?

    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width / 104, size.height / 204)
            ctx.translateBy(x: (size.width - 100 * k) / 2, y: (size.height - 200 * k) / 2)
            ctx.scaleBy(x: k, y: k)
            var zones: [String: Int] = [:]
            for (muscle, level) in ranks { for zone in BodyMap.regions[muscle] ?? [] { zones[zone] = max(zones[zone] ?? 0, level) } }
            for zone in back ? BodyMap.zones.back : BodyMap.zones.front {
                let color = zones[zone.name].map { MuscleRank.colors[min(max($0, 0), 4)] } ?? rest ?? Palette.foreground.opacity(0.16)
                ctx.fill(zone.path, with: .color(color))
            }
        }
        .aspectRatio(104.0 / 204, contentMode: .fit).accessibilityHidden(true)
    }
}

/// El rango en cinco pasos: se ve de un vistazo dónde estás y cuánto queda (`RankBadge` en la web).
struct RankBadge: View {
    let level: Int
    var size: CGFloat = 36
    /// Avance hacia el siguiente, 0–1: se llena el paso que toca.
    var toward = 0.0
    var body: some View {
        HStack(spacing: 3) {
            ForEach(MuscleRank.colors.indices, id: \.self) { i in
                Capsule().fill(i <= level ? MuscleRank.colors[level] : Palette.foreground.opacity(0.14)).frame(height: 6)
                    .overlay { if i == level + 1, toward > 0 { GeometryReader { geo in Capsule().fill(MuscleRank.colors[level].opacity(0.45)).frame(width: geo.size.width * min(toward, 1)) } } }
            }
        }
        .frame(width: size).accessibilityHidden(true)
    }
}

/// «Músculos»: tu silueta por niveles, qué tienes mejor y tú contra un amigo (`MuscleRanks` en la web).
struct MuscleRanksView: View {
    let ranks: [String: Int]
    var steps: [String: HabitProgress.Step] = [:]
    @EnvironmentObject private var session: SessionModel
    @ObservedObject private var social = Friends.shared
    @State private var rival: FriendsSection.Friend?

    /// De más a menos nivel y, a igualdad, el que antes sube.
    private var sorted: [(name: String, level: Int)] {
        ranks.map { (name: $0.key, level: $0.value) }.sorted { a, b in
            if a.level != b.level { return a.level > b.level }
            let x = steps[a.name]?.progress ?? 0, y = steps[b.name]?.progress ?? 0
            return x != y ? x > y : a.name < b.name
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            mine
            legend
            compare
            if !sorted.isEmpty { muscles }
        }
        .task { await social.load(session.userId) }
        .sheet(item: $rival) { friend in FriendVersus(friend: friend, ranks: ranks, faces: social.faces) { await social.load(session.userId) } }
    }

    /// Cada músculo con lo que le falta y en qué ejercicio.
    private var muscles: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Músculo a músculo").font(.apTitle3).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(sorted.enumerated()), id: \.element.name) { i, item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.apBody)
                            if let step = steps[item.name] { Text(step.text).font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .trailing, spacing: 6) {
                            Text(MuscleRank.names[item.level]).font(.apSubhead).foregroundStyle(Palette.muted)
                            RankBadge(level: item.level, size: 64, toward: steps[item.name]?.progress ?? 0)
                        }
                    }
                    .padding(.vertical, 10).frame(minHeight: 64)
                    .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 16).surface(Radius.card)
            Text("Tu nivel sube con lo que mejoras desde tu primera marca. Los kilos son los que podrías levantar una vez; sin kilos, cuentan las repeticiones.").font(.apFootnote).foregroundStyle(Palette.muted)
        }
    }

    @ViewBuilder private var mine: some View {
        if let level = MuscleRank.overall(ranks) {
            VStack(alignment: .leading, spacing: 6) {
                Text(MuscleRank.names[level]).font(.apLargeTitle)
                if let best = sorted.first, sorted.count == 1 || best.level > (sorted.last?.level ?? 0) { Text("Lo mejor, \(best.name.lowercased())").font(.apSubhead).foregroundStyle(Palette.muted) }
                RankBadge(level: level, size: 132).padding(.top, 6)
            }
            .accessibilityElement(children: .combine)
        } else {
            Text("Haz tu primer entreno y verás aquí el nivel de cada músculo.").font(.apSubhead).foregroundStyle(Palette.muted)
        }
        HStack(spacing: 18) { RankBody(ranks: ranks); RankBody(ranks: ranks, back: true) }.frame(height: 300).frame(maxWidth: .infinity)
    }

    private var legend: some View {
        HStack(spacing: 0) {
            ForEach(MuscleRank.names.indices, id: \.self) { i in
                VStack(spacing: 5) { Capsule().fill(MuscleRank.colors[i]).frame(width: 32, height: 6); Text(MuscleRank.names[i]).font(.apCaption).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 14).surface(Radius.card).accessibilityHidden(true)
    }

    @ViewBuilder private var compare: some View {
        if social.username != nil {
            VStack(alignment: .leading, spacing: 12) {
                Text("Compárate").font(.apTitle3).accessibilityAddTraits(.isHeader)
                if !social.friends.isEmpty { FriendsList { rival = $0 } }
                FriendRequests()
                AddFriendCard()
                ShowMyFace(faces: social.faces, hasFriends: !social.friends.isEmpty) { await social.load(session.userId) }
            }
        }
    }
}

// MARK: - Amigos por nombre de usuario

/// Tus amigos, quién te lo ha pedido y tu nombre de usuario (`useFriends` y `friendInvites.ts` en la web).
/// Sin las funciones en el servidor, `username` queda en nil y no se enseña nada.
@MainActor final class Friends: ObservableObject {
    static let shared = Friends()
    struct Request: Decodable, Identifiable, Equatable { let user_id: UUID; let username: String; let name: String?; let avatar_url: String?; var id: UUID { user_id } }
    @Published var username: String?
    @Published private(set) var requests: [Request] = []
    @Published private(set) var friends: [FriendsSection.Friend] = []
    /// El ranking con tus amigos; `plus` falso, es de Plus.
    @Published private(set) var board: RankBoard?
    @Published private(set) var faces: [Face] = []
    @Published private(set) var loaded = false
    private var userId: UUID?

    private static func key(_ id: UUID) -> String { "username-\(id.uuidString.lowercased())" }

    func load(_ id: UUID?) async {
        guard let id else { return }
        if id != userId {
            userId = id
            // El último, guardado: la tarjeta sale en el primer instante. Es de esta cuenta.
            username = UserDefaults.standard.string(forKey: Self.key(id))
            requests = []; friends = []; board = nil; faces = []; loaded = false
        }
        // En su propia tarea: repintar la pantalla no corta la petición.
        await Task {
            async let own: String? = try? await Backend.client.rpc("my_username").execute().value
            async let asked: [Request]? = try? await Backend.client.rpc("my_friend_requests").execute().value
            async let list: [FriendsSection.Friend]? = try? await Backend.client.rpc("get_friends", params: ["p_today": LocalDate.string()]).execute().value
            async let week = RankBoard.load()
            async let seen = Face.load()
            let (name, pending, found, places, people) = await (own, asked, list, week, seen)
            guard id == userId else { return }
            if let name { username = name; UserDefaults.standard.set(name, forKey: Self.key(id)) }
            requests = pending ?? requests
            faces = people
            if let places { board = places }
            friends = found ?? friends
            loaded = true
        }.value
    }

    /// Todos con nombre: el que enseñan o, si no, su inicial.
    var known: [Face] {
        faces.map { face in
            guard face.name == nil, let friend = friends.first(where: { $0.friend_id == face.friend_id }) else { return face }
            return Face(friend_id: face.friend_id, name: friend.name, avatar_url: face.avatar_url, is_me: face.is_me, visible: face.visible)
        }
    }

    /// Lo que se le dice a quien añade a alguien (`ADD_ANSWERS` en la web).
    nonisolated static let answers = [
        "sent": "Se lo hemos pedido. En cuanto acepte, entrenáis juntos.",
        "added": "Ya entrenáis juntos.",
        "friends": "Ya sois amigos.",
        "self": "Ese eres tú.",
        "missing": "No hay nadie con ese nombre.",
        "limit": "Has llegado al límite. Prueba mañana.",
        "error": "No se pudo enviar. Inténtalo de nuevo.",
    ]
    static let nameAnswers = [
        "taken": "Ese nombre ya está cogido.",
        "invalid": "De 3 a 20 letras o números, sin espacios.",
        "error": "No se pudo cambiar. Inténtalo de nuevo.",
    ]

    /// «@Nico San» → «nicosan» (`cleanUsername` en la web).
    static func clean(_ text: String) -> String {
        String(text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }.prefix(20))
    }
    /// El código que lleva un enlace pegado (o la invitación entera); nil si no es un enlace.
    static func linkCode(_ text: String) -> String? {
        guard let range = text.range(of: "amigo/", options: .caseInsensitive) else { return nil }
        let code = text[range.upperBound...].prefix { $0.isASCII && ($0.isLetter || $0.isNumber) }.uppercased()
        return (6...16).contains(code.count) ? code : nil
    }

    /// Un nombre se pide; un enlace pegado añade directamente, porque te lo ha dado su dueño.
    func add(_ text: String) async -> String {
        if let code = Self.linkCode(text) {
            guard let added: Bool = try? await Backend.client.rpc("add_friend", params: ["p_code": code]).execute().value else { return "error" }
            if added { await load(userId) }
            return added ? "added" : "missing"
        }
        let answer: String? = try? await Backend.client.rpc("request_friend", params: ["p_username": Self.clean(text)]).execute().value
        if answer == "added" { await load(userId) }
        return answer.flatMap { Self.answers[$0] == nil ? nil : $0 } ?? "error"
    }

    func rename(_ name: String) async -> String {
        guard name.range(of: "^[a-z0-9][a-z0-9_.]{1,18}[a-z0-9]$", options: .regularExpression) != nil else { return "invalid" }
        guard let answer: String = try? await Backend.client.rpc("set_username", params: ["p_username": name]).execute().value else { return "error" }
        if answer == "ok" { username = name; if let userId { UserDefaults.standard.set(name, forKey: Self.key(userId)) } }
        return answer
    }

    /// Responde al tocar; si falla, vuelve.
    func answer(_ request: Request, accept: Bool) {
        let before = requests
        withAnimation(.snappy) { requests.removeAll { $0.id == request.id } }
        Haptics.tap()
        Task {
            struct Params: Encodable { let p_from: String; let p_accept: Bool }
            let done: Bool = (try? await Backend.client.rpc("answer_friend_request", params: Params(p_from: request.user_id.uuidString, p_accept: accept)).execute().value) ?? false
            guard done else { Haptics.error(); withAnimation(.snappy) { requests = before }; return }
            if accept { Haptics.success(); await load(userId) }
        }
    }
}

/// Quién quiere entrenar contigo (`FriendRequests` en la web).
struct FriendRequests: View {
    @ObservedObject private var social = Friends.shared
    var body: some View {
        if !social.requests.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(social.requests.count == 1 ? "Quiere entrenar contigo" : "Quieren entrenar contigo").font(.apTitle3).accessibilityAddTraits(.isHeader)
                ForEach(social.requests) { item in
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            AvatarView(name: item.name ?? item.username, url: item.avatar_url, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name ?? "@\(item.username)").font(.apBody.weight(.semibold)).rowLine()
                                if item.name != nil { Text("@\(item.username)").font(.apFootnote).foregroundStyle(Palette.muted).rowLine() }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        HStack(spacing: 8) {
                            Button("Ahora no") { social.answer(item, accept: false) }.buttonStyle(PillButtonStyle(kind: .secondary, height: 44)).accessibilityLabel("Ahora no a \(item.username)")
                            Button("Aceptar") { social.answer(item, accept: true) }.buttonStyle(PillButtonStyle(kind: .primary, height: 44)).accessibilityLabel("Aceptar a \(item.username)")
                        }
                    }
                    .padding(.vertical, 12)
                    .overlay(alignment: .top) { if item.id != social.requests.first?.id { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                }
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 4).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
        }
    }
}

/// «Añadir amigo»: por su nombre de usuario. Igual en Amigos y en Músculos (`AddFriendCard` en la web).
struct AddFriendCard: View {
    /// Cuando la pantalla ya dice para qué es.
    var title: String? = nil
    @ObservedObject private var social = Friends.shared
    @State private var input = ""
    @State private var note: String?
    @State private var busy = false
    private var ready: Bool { Friends.linkCode(input) != nil || Friends.clean(input).count >= 3 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title ?? (social.friends.isEmpty ? "Entrena con un amigo" : "Añadir amigo")).font(.apTitle3).accessibilityAddTraits(.isHeader)
            if social.friends.isEmpty {
                Text("Escribe su nombre de usuario. Os pasáis rutinas y montáis grupos.").font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                UsernameField(placeholder: "@usuario", text: $input) { Task { await add() } }
                Button("Añadir") { Task { await add() } }.buttonStyle(PillButtonStyle(kind: .primary, height: 48)).fixedSize().disabled(busy || !ready)
            }
            // El tuyo, para poder decírselo; se cambia en Perfil.
            if let note { Text(note).font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true).transition(.opacity) }
            else if let mine = social.username { Text("El tuyo es @\(mine)").font(.apFootnote).foregroundStyle(Palette.muted).textSelection(.enabled) }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
        .onChange(of: input) { _, new in if !new.isEmpty { note = nil } }
    }

    private func add() async {
        guard !busy, ready else { return }
        busy = true
        let answer = await social.add(input)
        busy = false
        let good = answer == "sent" || answer == "added"
        good ? Haptics.success() : Haptics.error()
        if good { input = "" }
        withAnimation(.smooth(duration: 0.3)) { note = Friends.answers[answer] }
        A11y.announce(note ?? "")
    }
}

/// Tras tu primer entreno, al tocar «Listo»: con quién entrenas (`TrainTogether.tsx` en la web). Una sola vez y solo sin amigos ni grupos.
struct TrainTogether: View {
    struct Invite: Equatable { let name: String; let text: String; let days: [DayPlan] }
    let userId: UUID
    let invite: Invite
    let onDone: () -> Void
    @ObservedObject private var social = Friends.shared
    @State private var sent = false

    private static func key(_ id: UUID) -> String { "train-together-\(id.uuidString.lowercased())" }

    /// Se prepara mientras miras tus tarjetas; `nil` si no toca o si no ha llegado: otro día.
    static func prepare(_ userId: UUID, day: DayPlan) async -> Invite? {
        guard !UserDefaults.standard.bool(forKey: key(userId)), !(day.exercises ?? []).isEmpty else { return nil }
        let social = Friends.shared
        await social.load(userId)
        guard social.loaded, social.friends.isEmpty, let username = social.username, let groups = await FriendGroup.load(), groups.isEmpty else { return nil }
        // Sin leerlos de verdad no se sabe que no hay amigos.
        let friends: [FriendsSection.Friend]? = try? await Backend.client.rpc("get_friends", params: ["p_today": LocalDate.string()]).execute().value
        guard friends?.isEmpty == true else { return nil }
        // La rutina entera de la que sale; un entreno suelto va tal cual.
        let routine = await ChatDraft.own(userId).first { $0.days.contains { $0.day == day.day } } ?? .init(id: "", name: day.sessionName, days: [day])
        guard let link = await RoutineLink.text(name: routine.name, days: routine.days) else { return nil }
        return Invite(name: routine.name, text: "\(link) Añádeme en Amigos: soy @\(username).", days: routine.days)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No entrenes solo").font(.apTitle1).accessibilityAddTraits(.isHeader)
                    Text("Mándale «\(invite.name)» a quien entrena contigo. La abre con un enlace y la guarda de un toque, sin tus kilos.").font(.apBody).foregroundStyle(Palette.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
                // Lo que mandas, a la vista.
                Group { if let url = invite.days.compactMap(\.cover_url).first(where: { !$0.isEmpty }) { RoutineCardCover(url: url, key: invite.name) } else { RoutineCover(days: invite.days) } }
                    .frame(maxWidth: .infinity).frame(height: 190).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                ShareLink(item: invite.text) { Label("Mandar mi rutina", systemImage: "square.and.arrow.up") }.buttonStyle(.pill)
                    .simultaneousGesture(TapGesture().onEnded { Haptics.tap(); withAnimation { sent = true } })
                AddFriendCard(title: "¿Ya usa Autopilot?")
                Button(sent || !social.friends.isEmpty ? "Listo" : "Ahora no") { Haptics.tap(); onDone() }
                    .font(.apHeadline).buttonStyle(.plain).foregroundStyle(Palette.foreground).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
            }
            .padding(.horizontal, 20).padding(.top, 36).padding(.bottom, 16).frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { UserDefaults.standard.set(true, forKey: Self.key(userId)) }
    }
}

/// Campo para un nombre de usuario: sin mayúsculas ni corrector.
private struct UsernameField: View {
    let placeholder: String
    @Binding var text: String
    let onSubmit: () -> Void
    var body: some View {
        TextField(placeholder, text: $text).textFieldStyle(.plain).autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .submitLabel(.done).onSubmit(onSubmit)
            .padding(.horizontal, 16).frame(minHeight: 48).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Tu nombre de usuario, debajo de tu nombre en Perfil; se cambia ahí mismo (`UsernameRow` en la web).
struct UsernameRow: View {
    @ObservedObject private var social = Friends.shared
    @State private var draft: String?
    @State private var note: String?
    @State private var busy = false

    var body: some View {
        if let username = social.username {
            VStack(spacing: 0) {
                if draft == nil {
                    Button { Haptics.tap(); withAnimation(.snappy) { draft = username } } label: {
                        HStack(spacing: 12) {
                            Text("Usuario").font(.apBody).foregroundStyle(Palette.foreground)
                            Spacer(minLength: 0)
                            Text("@\(username)").font(.apBody).foregroundStyle(Palette.foreground).rowLine()
                            Text("Cambiar").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityLabel("Tu usuario, \(username). Cambiarlo")
                } else {
                    editor
                }
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                UsernameField(placeholder: "nombre", text: Binding(get: { draft ?? "" }, set: { draft = Friends.clean($0); note = nil })) { Task { await save() } }
                Button("Guardar") { Task { await save() } }.buttonStyle(PillButtonStyle(kind: .primary, height: 48)).fixedSize().disabled(busy || (draft ?? "").count < 3)
            }
            Text(note ?? "Con este nombre te encuentran tus amigos.").font(.apFootnote).foregroundStyle(Palette.muted)
        }
        .padding(.vertical, 12)
    }

    private func save() async {
        guard !busy, let name = draft else { return }
        if name == social.username { withAnimation(.snappy) { draft = nil }; return }
        busy = true
        let answer = await social.rename(name)
        busy = false
        if answer == "ok" { Haptics.success(); withAnimation(.snappy) { draft = nil; note = nil } } else { Haptics.error(); note = Friends.nameAnswers[answer] ?? Friends.nameAnswers["error"] }
    }
}

// MARK: - Widget

/// Deja en el App Group lo que pintan los widgets (`AutopilotWidgets/StreakWidget.swift`): racha, próximo entreno y anillos.
enum HabitWidget {
    #if os(iOS)
    static func save(_ snapshot: WidgetSnapshot, figure: String?) {
        snapshot.save()
        let slug = figure.flatMap { BundledFigure.slug($0) }
        Task.detached(priority: .utility) {
            exportMascots()
            if let url = WidgetSnapshot.figureURL {
                if let slug, let still = FigurePack.load(slug)?.frame(0) {
                    // 420 px: un widget no dibuja imágenes enormes.
                    let scale = min(1, 420 / CGFloat(max(still.width, still.height)))
                    let size = CGSize(width: CGFloat(still.width) * scale, height: CGFloat(still.height) * scale)
                    let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
                    let data = UIGraphicsImageRenderer(size: size, format: format).pngData { _ in UIImage(cgImage: still).draw(in: CGRect(origin: .zero, size: size)) }
                    try? data.write(to: url, options: .atomic)
                } else { try? FileManager.default.removeItem(at: url) }
            }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
    #endif

    #if os(iOS)
    /// 400 px de alto bastan para un widget; solo se escriben las que falten.
    private static func exportMascots() {
        for pose in WidgetSnapshot.poses {
            guard let url = WidgetSnapshot.mascotURL(pose), !FileManager.default.fileExists(atPath: url.path), let image = UIImage(named: "mascota-\(pose)") else { continue }
            let scale = min(1, 400 / max(image.size.width, image.size.height))
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
            try? UIGraphicsImageRenderer(size: size, format: format).pngData { _ in image.draw(in: CGRect(origin: .zero, size: size)) }.write(to: url, options: .atomic)
        }
    }
    #endif

    /// Dónde se guardan las comidas marcadas hoy.
    static func mealsKey(_ userId: String?) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "meals_done_\(userId ?? "")_\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    static func mealsDone(_ userId: String?) -> Set<String> {
        Set(UserDefaults.standard.data(forKey: mealsKey(userId)).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? [])
    }

    /// Recoge lo marcado desde el widget de Comida; dice si había algo.
    static func collectMeals(_ userId: String?) -> Bool {
        #if os(iOS)
        var snapshot = WidgetSnapshot.load()
        guard userId != nil, let ticked = snapshot.mealsTicked, !ticked.isEmpty else { return false }
        let today = snapshot.mealsDay == WidgetSnapshot.dayKey()
        snapshot.mealsTicked = nil
        snapshot.save()
        guard today, let data = try? JSONEncoder().encode(Array(mealsDone(userId).union(ticked))) else { return false }
        UserDefaults.standard.set(data, forKey: mealsKey(userId))
        return true
        #else
        return false
        #endif
    }

    /// Una comida marcada en Nutrición: el widget pasa a la siguiente al momento.
    static func eaten(_ names: [String]) {
        #if os(iOS)
        var snapshot = WidgetSnapshot.load()
        snapshot.mealsEaten = names
        snapshot.mealsDay = WidgetSnapshot.dayKey()
        snapshot.mealsTicked = nil
        snapshot.save()
        WidgetCenter.shared.reloadTimelines(ofKind: "RingsWidget")
        #endif
    }

    static func clear() {
        #if os(iOS)
        save(WidgetSnapshot(), figure: nil)
        #endif
    }
}

/// La frase que te recibe en cada pestaña: grande, cercana y sin personajes (`GreetingHeader` en la web).
struct GreetingHeader: View {
    let greeting: Greeting

    init(_ greeting: Greeting) { self.greeting = greeting }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !greeting.detail.isEmpty { Text(greeting.detail).font(.apSubhead).foregroundStyle(Palette.muted) }
            Text(greeting.title).font(.apLargeTitle).foregroundStyle(Palette.foreground).accessibilityAddTraits(.isHeader)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }
}
