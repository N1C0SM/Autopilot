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
            StreakCalendar(days: days)
        }
    }
}

/// El mes de la racha: cada semana con entreno queda unida por una banda, los días entrenados van en dorado
/// y la semana que salvó el comodín, en gris.
struct StreakCalendar: View {
    let days: Set<String>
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
                Group { if let date { day(date) } else { Color.clear } }.frame(maxWidth: .infinity).frame(height: side)
            }
        }
        .background {
            if on || frozen {
                GeometryReader { geo in
                    let cell = geo.size.width / 7
                    Capsule().fill(on ? Palette.goldTint : Palette.secondary)
                        .frame(width: cell * CGFloat(length) - (cell - side), height: side)
                        .offset(x: cell * CGFloat(first) + (cell - side) / 2)
                }
            }
        }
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

// MARK: - Progreso: resumen, niveles, logros y amigos

struct HabitProgress {
    struct ExerciseLevel: Identifiable { let id: String; let level: HabitRules.Level }
    var recap: HabitRules.Recap?
    var levels: [ExerciseLevel] = []
    var unlocked: [HabitRules.Achievement] = []
    var stats = HabitRules.Stats()
    /// Músculos trabajados en los últimos 30 días, de más a menos (0-1 respecto al que más).
    var muscles: [MuscleLoad] = []

    struct MuscleLoad: Identifiable { let id: String; let share: Double }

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
        let days = Set(entries.map(\.day))
        var levels: [(sessions: Int, item: ExerciseLevel)] = []
        for (name, list) in history {
            let marks = list.sorted { $0.date < $1.date }.compactMap(\.best1Rm)
            guard marks.count > 1, let first = marks.first, let best = marks.max(),
                  let level = HabitRules.level(first: first, best: best) else { continue }
            levels.append((marks.count, ExerciseLevel(id: name, level: level)))
        }
        levels.sort { $0.sessions != $1.sessions ? $0.sessions > $1.sessions : $0.item.id < $1.item.id }
        let stats = HabitRules.Stats(sessions: days.count, volumeKg: entries.reduce(0) { $0 + $1.volumeKg },
                                     longestStreak: HabitRules.longestStreak(days: days),
                                     bestLevel: levels.map(\.item.level.index).max() ?? -1)
        return HabitProgress(recap: HabitRules.recap(entries), levels: levels.prefix(5).map(\.item), unlocked: HabitRules.unlocked(stats), stats: stats,
                             muscles: muscleLoads(history))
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

/// Cuatro columnas de círculos con su nombre (logros, récords, niveles y amigos): con menos, se alinean a la izquierda.
struct ProgressCircles<Item: Identifiable, Circle: View>: View {
    let items: [Item]
    let caption: (Item) -> (text: String, detail: String?, on: Bool)
    @ViewBuilder let circle: (Item) -> Circle

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(items.prefix(4)) { item in
                let label = caption(item)
                VStack(spacing: 8) {
                    circle(item).frame(width: 54, height: 54)
                    VStack(spacing: 2) {
                        Text(label.text).font(.apFootnote).foregroundStyle(label.on ? Palette.foreground : Palette.muted).lineLimit(2)
                        if let detail = label.detail { Text(detail).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8) }
                    }
                    .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
            ForEach(0..<max(0, 4 - items.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
        }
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
                    Capsule().fill(Palette.secondary).frame(height: 5)
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in Capsule().fill(Palette.brandGold.opacity(load.share >= 0.5 ? 1 : 0.55)).frame(width: max(5, geo.size.width * load.share)) }
                        }
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Ocho semanas en barras a todo el ancho; la actual, en dorado pleno.
private struct WeekBars: View {
    let values: [Double]

    var body: some View {
        let top = max(values.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(v > 0 ? Palette.brandGold.opacity(i == values.count - 1 ? 1 : 0.4) : Palette.secondary)
                    .frame(height: max(6, 72 * CGFloat(v / top)))
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 72, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// La curva del peso, sin ejes: la forma y dónde estás hoy.
private struct WeightCurve: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            // Sin cambios (o casi), la línea va por el centro, no pegada al suelo.
            let mid = ((values.min() ?? 0) + (values.max() ?? 0)) / 2
            let span = max((values.max() ?? 0) - (values.min() ?? 0), 1), lo = mid - span / 2
            let w = geo.size.width - 8, h = geo.size.height - 12
            let pts = values.enumerated().map { i, v in
                CGPoint(x: w * CGFloat(i) / CGFloat(max(values.count - 1, 1)), y: 6 + h * (1 - CGFloat((v - lo) / span)))
            }
            let line = Path { p in
                guard let first = pts.first else { return }
                p.move(to: first)
                for (a, b) in zip(pts, pts.dropFirst()) {
                    let mid = (a.x + b.x) / 2
                    p.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
                }
            }
            if let first = pts.first, let last = pts.last {
                Path { p in
                    p.addPath(line)
                    p.addLine(to: CGPoint(x: last.x, y: geo.size.height)); p.addLine(to: CGPoint(x: first.x, y: geo.size.height)); p.closeSubpath()
                }
                .fill(LinearGradient(colors: [Palette.brandGold.opacity(0.28), Palette.brandGold.opacity(0)], startPoint: .top, endPoint: .bottom))
                line.stroke(Palette.brandGold, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                Circle().fill(Palette.brandGold).frame(width: 10, height: 10).position(last)
            }
        }
        .frame(height: 84)
        .accessibilityHidden(true)
    }
}

/// Lo de Progreso bajo la racha: logros, la semana, el peso, los récords, los niveles y los amigos.
/// Volumen de ocho semanas: la cifra de la actual, su cambio y la línea (`VolumeCard` en la web). Sin kilos, los entrenos.
struct VolumeCard: View {
    let weeks: [(weekStart: String, sessions: Int, kg: Double)]
    let action: () -> Void

    var body: some View {
        let byKg = weeks.contains { $0.kg > 0 }
        let values = weeks.map { byKg ? $0.kg : Double($0.sessions) }
        if values.count > 1, let top = values.max(), top > 0 {
            let current = values[values.count - 1], previous = values[values.count - 2]
            let change = previous > 0 ? Int(((current - previous) / previous * 100).rounded()) : 0
            Button { Haptics.selection(); action() } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(byKg ? "Volumen esta semana" : "Entrenos esta semana").font(.apFootnote).foregroundStyle(Palette.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(NumberText.grouped(current) + (byKg ? " kg" : "")).font(.apLargeTitle.monospacedDigit()).foregroundStyle(Palette.foreground)
                        if change != 0 {
                            (Text("\(change > 0 ? "↑" : "↓") \(abs(change)) %").fontWeight(.semibold).foregroundStyle(change > 0 ? Palette.success : Palette.muted)
                                + Text(" \(change > 0 ? "más" : "menos") que la anterior").foregroundStyle(Palette.muted)).font(.apSubhead)
                        }
                    }
                    GeometryReader { geo in
                        let points = values.enumerated().map { i, v in
                            CGPoint(x: geo.size.width * CGFloat(i) / CGFloat(values.count - 1), y: geo.size.height - 6 - CGFloat(v / top) * (geo.size.height - 16))
                        }
                        ForEach([0.09, 0.45, 0.8], id: \.self) { y in
                            Rectangle().fill(Palette.separator).frame(height: 0.5).offset(y: geo.size.height * y)
                        }
                        Path { $0.addLines(points) }.stroke(Palette.brandGold, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        Circle().fill(Palette.brandGold).frame(width: 9, height: 9).position(points[points.count - 1])
                    }
                    .frame(height: 116).padding(.top, 16)
                    HStack {
                        Text(label(weeks[0].weekStart)); Spacer(); Text(label(weeks[weeks.count / 2].weekStart)); Spacer(); Text("Ahora")
                    }
                    .font(.apCaption).foregroundStyle(Palette.muted).padding(.top, 8)
                }
                .padding(18)
                .surface(Radius.card)
            }
            .buttonStyle(.pressableCard(scale: 0.985))
            .accessibilityElement(children: .combine)
            .accessibilityHint("Abre el resumen de tu semana")
        }
    }

    private func label(_ ymd: String) -> String { HabitRules.parse(ymd).map(ProgressCompute.dayLabel) ?? "" }
}

struct HabitProgressSection: View {
    let history: [String: [ExerciseEntry]]
    let userId: String?
    /// Entrenos y kilos por semana, la última es la actual.
    let weeks: [(sessions: Int, kg: Double)]
    /// Los pesos registrados, del más antiguo al último, y su cambio ya escrito.
    let weights: [Double]
    let weightNote: String?
    let records: [ProgressModel.Record]
    let onWeight: () -> Void
    let onRecords: () -> Void
    /// La tarjeta de volumen, arriba en Resumen, abre «Tu semana».
    var weekRequest = 0
    @State private var data: HabitProgress?
    @State private var celebrating: HabitRules.Achievement?
    @State private var panel: Panel?
    /// El servidor ya tiene la función de amigos: sin ella no se enseña la fila.
    @State private var friendsReady = false
    @State private var friends: [FriendsSection.Friend] = []
    @State private var ranking: [Ranked] = []

    private enum Panel: String, Identifiable {
        case week = "Tu semana", muscles = "Músculos", levels = "Niveles de fuerza", achievements = "Logros", friends = "Amigos"
        var id: String { rawValue }
    }

    private struct RecordItem: Identifiable { let id: String; let kg: String }
    private struct FriendItem: Identifiable { let id: String; let name: String; let trained: Bool; var invite = false }

    var body: some View {
        VStack(spacing: 16) {
            if let data { achievements(data) }
            muscles
            weight
            if let data, !data.levels.isEmpty {
                ProgressPanel(title: "Niveles de fuerza", icon: "chart.line.uptrend.xyaxis", action: { panel = .levels }) {
                    ProgressCircles(items: data.levels, caption: { ($0.id, $0.level.name, true) }) { item in
                        Circle().fill(Palette.secondary)
                            .overlay { Circle().trim(from: 0, to: max(item.level.progress, 0.02)).stroke(Palette.brandGold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                .rotationEffect(.degrees(-90)).padding(1.5) }
                            .overlay { Image(systemName: "dumbbell.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.foreground) }
                    }
                }
            }
            if friendsReady { friendsPanel }
        }
        .task {
            let code: String? = try? await Backend.client.rpc("get_friend_code").execute().value
            friendsReady = code != nil
            guard code != nil, let list: [FriendsSection.Friend] = try? await Backend.client.rpc("get_friends", params: ["p_today": LocalDate.string()]).execute().value else { return }
            friends = list
            ranking = await Ranked.load()
        }
        .task(id: history) {
            let source = history
            let built = await Task.detached(priority: .utility) { HabitProgress.build(history: source) }.value
            guard !Task.isCancelled else { return }
            data = built
            if let userId, !source.isEmpty { celebrating = AchievementStore.takeNew(built.unlocked, userId: userId).last }
        }
        .onChange(of: weekRequest) { panel = .week }
        .sheet(item: $celebrating) { AchievementSheet(achievement: $0) }
        .sheet(item: $panel) { item in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let data {
                            switch item {
                            case .week:
                                if let recap = data.recap { WeeklyRecapCard(recap: recap) } else {
                                    ContentUnavailableView("Aún no hay resumen", systemImage: "calendar",
                                                           description: Text("Registra las series de un entreno y aquí verás tu semana."))
                                }
                            case .muscles: MuscleBars(loads: data.muscles)
                            case .levels: levels(data.levels)
                            case .achievements: AchievementsGrid(stats: data.stats)
                            case .friends: FriendsSection()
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

    /// El cuerpo por delante y por detrás con lo trabajado este mes, y los que más.
    @ViewBuilder private var muscles: some View {
        if let loads = data?.muscles, !loads.isEmpty {
            let strong = loads.filter { $0.share >= 0.5 }.map(\.id), soft = loads.filter { $0.share < 0.5 }.map(\.id)
            ProgressPanel(title: "Músculos", icon: "figure.arms.open", detail: "30 días", action: { panel = .muscles }) {
                HStack(spacing: 20) {
                    HStack(spacing: 4) {
                        MuscleBodyFigure(back: false, primary: strong, synergists: soft)
                        MuscleBodyFigure(back: true, primary: strong, synergists: soft)
                    }
                    .frame(height: 150)
                    MuscleBars(loads: Array(loads.prefix(4)))
                }
            }
        }
    }

    private var weight: some View {
        ProgressPanel(title: "Peso", icon: "scalemass", action: onWeight) {
            if let last = weights.last {
                ProgressFigure(value: String(format: "%.1f", last).replacingOccurrences(of: ".", with: ","), unit: "kg", note: weightNote)
                if weights.count > 1 { WeightCurve(values: Array(weights.suffix(12))) }
            } else {
                Text("Añade tu peso y verás aquí cómo cambia.").font(.apSubhead).foregroundStyle(Palette.muted)
            }
        }
    }

    private var friendsPanel: some View {
        let shown = friends.prefix(3).map { FriendItem(id: $0.friend_id.uuidString, name: $0.name, trained: $0.trained_this_week) }
            + [FriendItem(id: "invitar", name: "Invitar", trained: false, invite: true)]
        return ProgressPanel(title: "Amigos", icon: "person.2", detail: ranking.count > 1 ? "Esta semana" : nil, action: { panel = .friends }) {
            if ranking.count > 1 { RankingRows(ranking: ranking, limit: 3) { _ in EmptyView() } } else { ProgressCircles(items: shown, caption: { ($0.name, nil, $0.trained || $0.invite) }) { item in
                if item.invite {
                    Circle().strokeBorder(Palette.muted.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                        .overlay { Image(systemName: "plus").font(.system(size: 22, weight: .semibold)).foregroundStyle(Palette.gold) }
                } else {
                    // Dorado si ha entrenado esta semana, como el día en el calendario.
                    MedalDisc(earned: item.trained).overlay {
                        Text(item.name.prefix(1).uppercased()).font(.figure(size: 26)).foregroundStyle(item.trained ? Color.black.opacity(0.8) : Palette.muted)
                    }
                }
            } }
        }
    }

    private struct AchievementItem: Identifiable { let item: HabitRules.Achievement; let progress: Double; var id: String { item.id } }

    /// Los dos últimos conseguidos y los más cercanos; el resto, al tocar.
    private func achievements(_ data: HabitProgress) -> some View {
        let done = data.unlocked.suffix(2).reversed().map { AchievementItem(item: $0, progress: 1) }
        let pending = HabitRules.achievements.filter { item in !data.unlocked.contains { $0.id == item.id } }
            .map { AchievementItem(item: $0, progress: max(0, HabitRules.value($0, data.stats) / $0.target)) }
            .sorted { $0.progress > $1.progress }
        return ProgressPanel(title: "Logros", icon: "medal", detail: "\(data.unlocked.count) de \(HabitRules.achievements.count)", action: { panel = .achievements }) {
            ProgressCircles(items: done + pending.prefix(4 - done.count), caption: { ($0.item.title, nil, $0.progress >= 1) }) {
                AchievementMedal(achievement: $0.item, progress: $0.progress)
            }
        }
    }

    private func levels(_ items: [HabitProgress.ExerciseLevel]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 0) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.id).font(.apBody.weight(.semibold)).rowLine()
                            Spacer()
                            Text(item.level.name).font(.apSubhead.weight(.bold)).foregroundStyle(Palette.gold)
                        }
                        ProgressView(value: item.level.progress).tint(Palette.brandGold).accessibilityHidden(true)
                        Text(item.level.next.map { "Te faltan \(Progression.kgText(item.level.remainingKg)) kg para \($0)" } ?? "Nivel máximo")
                            .font(.apFootnote).foregroundStyle(Palette.muted)
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 16)
            .surface(Radius.card)
            Text("Según tu 1RM estimado frente a tu primera marca.").font(.apFootnote).foregroundStyle(Palette.muted)
        }
    }
}

/// Todos los logros a la vista: los conseguidos en dorado y los demás apagados, con lo que falta.
struct AchievementsGrid: View {
    let stats: HabitRules.Stats

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 12, alignment: .top)], spacing: 24) {
            ForEach(HabitRules.achievements) { item in
                let value = HabitRules.value(item, stats)
                let done = value >= item.target
                VStack(spacing: 4) {
                    AchievementMedal(achievement: item, progress: min(value / item.target, 1))
                        .frame(width: 88, height: 88).padding(.bottom, 4)
                    Text(item.title).font(.apSubhead.weight(.semibold)).foregroundStyle(done ? Palette.foreground : Palette.muted)
                    Text(done ? item.detail : remaining(item, value)).font(.apFootnote).foregroundStyle(Palette.muted)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(item.title). \(item.detail). \(done ? "Conseguido" : "Pendiente, \(remaining(item, value))")")
            }
        }
        .padding(.vertical, 8)
    }

    private func remaining(_ item: HabitRules.Achievement, _ value: Double) -> String {
        item.kind == .level ? item.detail : "\(NumberText.grouped(value.rounded(.down))) de \(NumberText.grouped(item.target))\(item.kind == .volume ? " kg" : "")"
    }
}

/// La moneda sola: dorada con su canto o, sin conseguir, gris.
struct MedalDisc: View {
    let earned: Bool

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            if earned {
                Circle().fill(LinearGradient(colors: [Color(red: 1, green: 0.925, blue: 0.66), Color(red: 1, green: 0.863, blue: 0.4)], startPoint: .top, endPoint: .bottom))
                Circle().stroke(.black.opacity(0.1), lineWidth: side * 0.02).padding(side * 0.09)
            } else {
                Circle().fill(Palette.secondary)
            }
        }
    }
}

/// Medalla de Autopilot: moneda dorada con su cifra; pendiente, gris con el avance en el borde.
struct AchievementMedal: View {
    let achievement: HabitRules.Achievement
    /// 1 = conseguida.
    let progress: Double

    private var symbol: String {
        switch achievement.kind {
        case .sessions: "dumbbell.fill"
        case .volume: "scalemass.fill"
        case .streak: "flame.fill"
        case .level: "trophy.fill"
        }
    }

    var body: some View {
        let done = progress >= 1
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                if done {
                    MedalDisc(earned: true)
                } else {
                    Circle().fill(Palette.secondary)
                    Circle().stroke(Palette.foreground.opacity(0.1), lineWidth: side * 0.045).padding(side * 0.0225)
                    Circle().trim(from: 0, to: progress).stroke(Palette.brandGold, style: StrokeStyle(lineWidth: side * 0.045, lineCap: .round))
                        .rotationEffect(.degrees(-90)).padding(side * 0.0225)
                }
                VStack(spacing: side * 0.02) {
                    Image(systemName: symbol).font(.system(size: side * 0.2, weight: .semibold))
                    Text(HabitRules.badge(achievement)).font(.system(size: side * 0.25, weight: .bold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .foregroundStyle(done ? Color.black.opacity(0.82) : Palette.muted)
                .padding(.horizontal, side * 0.14)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

struct AchievementSheet: View {
    let achievement: HabitRules.Achievement
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            AchievementMedal(achievement: achievement, progress: 1).frame(width: 128, height: 128)
            Text("Logro desbloqueado").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.gold)
            Text(achievement.title).font(.heading(30, relativeTo: .title)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Text(achievement.detail).font(.apBody).foregroundStyle(Palette.muted)
            Spacer(minLength: 0)
            Button("Seguir") { Haptics.tap(); dismiss() }.buttonStyle(.pill)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background.ignoresSafeArea())
        .overlay(alignment: .top) { CelebrationConfetti() }
        .presentationDetents([.medium])
        .onAppear { Haptics.success() }
    }
}

struct WeeklyRecapCard: View {
    let recap: HabitRules.Recap
    @State private var shareURL: URL?

    private var title: String {
        guard let monday = HabitRules.parse(recap.monday) else { return "Tu semana" }
        let es = Locale(identifier: "es_ES")
        let end = HabitRules.addDays(6, monday)
        return "Semana del \(monday.formatted(.dateTime.day().month(.wide).locale(es))) al \(end.formatted(.dateTime.day().month(.wide).locale(es)))"
    }
    private var gain: Double { recap.previousVolumeKg > 0 ? recap.volumeKg - recap.previousVolumeKg : 0 }
    private var muscles: String {
        var count: [String: Int] = [:]
        for name in recap.exercises { for m in musclesForExercise(name: name, muscleGroup: nil).primary { count[m, default: 0] += 1 } }
        return count.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(3).map(\.key).joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                RecapFigures(title: title, recap: recap, gain: gain, muscles: muscles)
                if let shareURL {
                    ShareLink(item: shareURL) { Label("Compartir mi semana", systemImage: "square.and.arrow.up") }
                        .buttonStyle(.pillSecondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface(Radius.card)
        }
        .task(id: recap.monday + "\(recap.volumeKg)") { shareURL = render() }
    }

    /// Historia de 1080 × 1920, siempre oscura como el resto de lo que se comparte.
    @MainActor private func render() -> URL? {
        let hasKg = recap.volumeKg > 0
        let sessions = recap.sessions == 1 ? "Entreno" : "Entrenos"
        var stats: [(value: String, label: String)] = [("\(recap.sessions)", sessions)]
        if !recap.records.isEmpty { stats.append(("\(recap.records.count)", recap.records.count == 1 ? "Récord" : "Récords")) }
        let photo = BrandPhotos.fallbackURL.flatMap { PlatformImage(contentsOfFile: $0.path) }
        let card = ZStack(alignment: .topLeading) {
            ShareStoryBackdrop()
            if let photo { ShareStoryPhoto(image: photo) }
            ShareStoryText(eyebrow: title, title: "Mi semana", subtitle: muscles.isEmpty ? "Resumen semanal" : muscles,
                           label: hasKg ? "Volumen total" : sessions,
                           value: hasKg ? NumberText.grouped(recap.volumeKg) : "\(recap.sessions)", unit: hasKg ? "kg" : "",
                           highlight: gain > 0 ? "+\(NumberText.grouped(gain)) kg más que la anterior" : nil, stats: stats)
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        #if os(iOS)
        let png = renderer.uiImage?.pngData()
        #else
        let png = renderer.nsImage?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:))?.representation(using: .png, properties: [:])
        #endif
        guard let png else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("autopilot-semana.png")
        do { try png.write(to: url); return url } catch { return nil }
    }
}

private struct RecapFigures: View {
    let title: String
    let recap: HabitRules.Recap
    let gain: Double
    let muscles: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.apFootnote).foregroundStyle(Palette.muted)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(recap.volumeKg > 0 ? NumberText.grouped(recap.volumeKg) : "\(recap.sessions)").font(.figure(size: 48)).monospacedDigit()
                Text(recap.volumeKg > 0 ? "kg" : recap.sessions == 1 ? "entreno" : "entrenos").font(.apTitle3).foregroundStyle(Palette.muted)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            // Solo se celebra lo que sube.
            if gain > 0 { Text("+\(NumberText.grouped(gain)) kg más que la anterior").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.gold) }
            if recap.volumeKg > 0 { Text("\(recap.sessions) \(recap.sessions == 1 ? "entreno" : "entrenos")").font(.apSubhead) }
            if !recap.records.isEmpty {
                Text("\(recap.records.count) \(recap.records.count == 1 ? "récord" : "récords"): \(recap.records.prefix(2).joined(separator: ", "))")
                    .font(.apSubhead).lineLimit(2)
            }
            if !muscles.isEmpty { Text(muscles).font(.apFootnote).foregroundStyle(Palette.muted) }
        }
        .foregroundStyle(Palette.foreground)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Amigos

/// Solo aparece si el servidor ya tiene la función (`20261228170000_friends.sql`); si no, no se enseña nada.
/// Un puesto del ranking de la semana (`get_friend_ranking`): días entrenados desde el lunes, nada más.
struct Ranked: Decodable, Identifiable {
    let user_id: UUID; let name: String; let workouts: Int; let is_me: Bool
    var id: UUID { user_id }

    /// Vacío si el servidor aún no tiene la función.
    static func load() async -> [Ranked] {
        (try? await Backend.client.rpc("get_friend_ranking", params: ["p_today": LocalDate.string()]).execute().value) ?? []
    }
}

/// El ranking: puesto (con empates), nombre y entrenos; tú, destacado (`RankingRows` en la web).
struct RankingRows<Accessory: View>: View {
    let ranking: [Ranked]
    var limit = Int.max
    @ViewBuilder let accessory: (Ranked) -> Accessory

    /// Si no estás entre los que se ven, tu puesto ocupa la última fila.
    private var shown: [Ranked] {
        let top = Array(ranking.prefix(limit))
        guard let me = ranking.first(where: \.is_me), !top.contains(where: \.is_me) else { return top }
        return Array(top.dropLast()) + [me]
    }

    var body: some View {
        VStack(spacing: 4) {
            ForEach(shown) { item in
                let place = 1 + ranking.filter { $0.workouts > item.workouts }.count, first = place == 1 && item.workouts > 0
                HStack(spacing: 12) {
                    Text("\(place)").font(.figure(size: 24)).foregroundStyle(first ? Palette.gold : Palette.muted).fixedSize().frame(minWidth: 24)
                    ZStack {
                        if first { MedalDisc(earned: true) } else { Circle().fill(Palette.foreground.opacity(0.1)) }
                        Text(item.name.prefix(1).uppercased()).font(.system(size: 15, weight: .bold)).foregroundStyle(first ? Color.black.opacity(0.8) : Palette.foreground)
                    }
                    .frame(width: 36, height: 36).accessibilityHidden(true)
                    Text(item.is_me ? "Tú" : item.name).font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground).rowLine()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    (Text("\(item.workouts)").font(.apHeadline).foregroundColor(Palette.foreground) + Text(item.workouts == 1 ? " entreno" : " entrenos").font(.apSubhead).foregroundColor(Palette.muted))
                        .monospacedDigit().fixedSize()
                    accessory(item)
                }
                .padding(.horizontal, 8).frame(minHeight: 52)
                .background { if item.is_me { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.secondary) } }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Puesto \(place)")
            }
        }
    }
}

struct FriendsSection: View {
    struct Friend: Decodable, Identifiable {
        let friend_id: UUID; let name: String; let trained_this_week: Bool; let shared_weeks: Int
        var id: UUID { friend_id }
    }
    @State private var code: String?
    @State private var friends: [Friend] = []
    @State private var ranking: [Ranked] = []
    @State private var input = ""
    @State private var message: String?
    @State private var busy = false
    @State private var removing: Friend?

    var body: some View {
        Group {
            if let code { content(code) } else { Color.clear.frame(height: 0) }
        }
        .task { await load() }
    }

    private func content(_ code: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 12) {
                if ranking.count > 1, !friends.isEmpty {
                    RankingRows(ranking: ranking) { item in
                        if let friend = friends.first(where: { $0.friend_id == item.user_id }) {
                            Button { removing = friend } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).frame(width: 44, height: 44).contentShape(Rectangle()) }
                                .buttonStyle(.plain).foregroundStyle(Palette.muted).accessibilityLabel("Quitar a \(friend.name)")
                        } else { Color.clear.frame(width: 44, height: 1) }
                    }
                    Text("Cuentan los días entrenados desde el lunes. Cada semana se empieza de cero.").font(.apFootnote).foregroundStyle(Palette.muted)
                } else { ForEach(friends) { friend in
                    HStack(spacing: 12) {
                        Image(systemName: friend.trained_this_week ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(friend.trained_this_week ? Palette.gold : Palette.muted).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(friend.name).font(.apBody.weight(.semibold)).rowLine()
                            Text(friend.trained_this_week ? "Ya ha entrenado esta semana" : "Aún no ha entrenado esta semana")
                                .font(.apFootnote).foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 0)
                        if friend.shared_weeks > 0 {
                            Text("\(friend.shared_weeks) sem. juntos").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.gold)
                        }
                        Button { removing = friend } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).frame(width: 44, height: 44) }
                            .buttonStyle(.plain).foregroundStyle(Palette.muted).accessibilityLabel("Quitar a \(friend.name)")
                    }
                } }
                if friends.isEmpty {
                    Text("Comparte tu código y veréis quién entrena más cada semana. Solo se ven los días entrenados: ni kilos ni ejercicios.")
                        .font(.apFootnote).foregroundStyle(Palette.muted)
                }
                HStack(spacing: 8) {
                    TextField("Código de tu amigo", text: $input).textFieldStyle(.plain).autocorrectionDisabled()
                        .padding(.horizontal, 16).frame(minHeight: 44).background(Palette.secondary, in: Capsule())
                    Button("Añadir") { Task { await add() } }
                        .font(.apSubhead.weight(.semibold)).buttonStyle(.plain).foregroundStyle(Palette.gold)
                        .frame(minWidth: 60, minHeight: 44)
                        .disabled(busy || input.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let message { Text(message).font(.apFootnote).foregroundStyle(Palette.muted) }
                ShareLink(item: "Entrena conmigo en Autopilot. Mi código de amigo es \(code). https://autopilotplan.com") {
                    Label("Compartir mi código: \(code)", systemImage: "person.badge.plus")
                }
                .buttonStyle(.pillSecondary)
            }
            .padding(16)
            .surface(Radius.card)
        }
        .confirmationDialog("¿Quitar a este amigo?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { friend in
            Button("Quitar a \(friend.name)", role: .destructive) { Task { await remove(friend) } }
        }
    }

    private func load() async {
        code = try? await Backend.client.rpc("get_friend_code").execute().value
        guard code != nil else { return }
        friends = (try? await Backend.client.rpc("get_friends", params: ["p_today": LocalDate.string()]).execute().value) ?? friends
        ranking = await Ranked.load()
    }

    private func add() async {
        busy = true
        defer { busy = false }
        do {
            let added: Bool = try await Backend.client.rpc("add_friend", params: ["p_code": input]).execute().value
            message = added ? "Ya entrenáis juntos." : "Ese código no existe. Revísalo."
            if added { Haptics.success(); input = ""; await load() } else { Haptics.error() }
        } catch {
            message = "No se pudo añadir. Inténtalo de nuevo."
            Haptics.error()
        }
    }

    private func remove(_ friend: Friend) async {
        do {
            try await Backend.client.rpc("remove_friend", params: ["p_friend": friend.friend_id.uuidString]).execute()
            friends.removeAll { $0.id == friend.id }
            ranking.removeAll { $0.id == friend.id }
        } catch { message = "No se pudo quitar. Inténtalo de nuevo." }
    }
}

// MARK: - Widget

/// Deja en el App Group lo que pinta el widget de racha (`AutopilotWidgets/StreakWidget.swift`).
enum HabitWidget {
    static func save(streak: StreakInfo, session: String?) {
        #if os(iOS)
        guard let shared = UserDefaults(suiteName: WorkoutActivityThumbnail.appGroupID) else { return }
        shared.set(streak.weeks, forKey: "widget.streak")
        shared.set(streak.trainedThisWeek ? HabitRules.ymd(HabitRules.monday(Date())) : nil, forKey: "widget.trainedWeek")
        shared.set(session, forKey: "widget.session")
        WidgetCenter.shared.reloadTimelines(ofKind: "StreakWidget")
        #endif
    }

    static func clear() { save(streak: StreakInfo(), session: nil) }
}

/// La frase que te recibe en cada pestaña: grande, cercana y sin personajes (`GreetingHeader` en la web).
struct GreetingHeader: View {
    let greeting: Greeting

    init(_ greeting: Greeting) { self.greeting = greeting }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(greeting.detail).font(.apSubhead).foregroundStyle(Palette.muted)
            Text(greeting.title).font(.apLargeTitle).foregroundStyle(Palette.foreground).accessibilityAddTraits(.isHeader)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }
}
