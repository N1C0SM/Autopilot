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
                    Capsule().fill(Palette.secondary)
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

    /// Nivel de cada músculo (0 Bronce … 4 Diamante): el mejor de sus ejercicios. Igual que `muscleRanks` en la web.
    var ranks: [String: Int] = [:]

    static func muscleRanks(_ history: [String: [ExerciseEntry]]) -> [String: Int] {
        var out: [String: Int] = [:]
        for (name, list) in history {
            let marks = list.sorted { $0.date < $1.date }.compactMap(\.best1Rm)
            guard let first = marks.first, let best = marks.max(), let level = HabitRules.level(first: first, best: best) else { continue }
            for muscle in musclesForExercise(name: name, muscleGroup: nil).primary { out[muscle] = max(out[muscle] ?? 0, level.index) }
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
        var built = HabitProgress(recap: HabitRules.recap(entries), levels: levels.prefix(5).map(\.item), unlocked: HabitRules.unlocked(stats), stats: stats,
                             muscles: muscleLoads(history))
        built.ranks = muscleRanks(history)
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
    @State private var grown = A11y.reduceMotion

    var body: some View {
        let byKg = weeks.contains { $0.kg > 0 }
        let values = weeks.map { byKg ? $0.kg : Double($0.sessions) }
        if values.count > 1, let top = values.max(), top > 0 {
            let current = values[values.count - 1], previous = values[values.count - 2]
            let change = previous > 0 ? Int(((current - previous) / previous * 100).rounded()) : 0
            Button { Haptics.selection(); action() } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(byKg ? "Volumen esta semana" : "Entrenos esta semana").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(NumberText.grouped(current) + (byKg ? " kg" : "")).font(.apLargeTitle.monospacedDigit()).foregroundStyle(Palette.foreground)
                        if change != 0 {
                            (Text("\(change > 0 ? "↑" : "↓") \(abs(change)) %").fontWeight(.semibold).foregroundStyle(Palette.foreground)
                                + Text(" \(change > 0 ? "más" : "menos") que la anterior").foregroundStyle(Palette.foreground.opacity(0.8))).font(.apSubhead)
                        }
                    }
                    // Una barra por semana: esta, llena; las demás, más suaves; sin entrenos, solo la base.
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(values.indices, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(i == values.count - 1 ? Palette.brandGold : Palette.foreground.opacity(values[i] > 0 ? 0.2 : 0.08))
                                .frame(height: values[i] > 0 ? max(12, 112 * CGFloat(values[i] / top)) : 6)
                                .scaleEffect(y: grown ? 1 : 0, anchor: .bottom)
                                .animation(.smooth(duration: 0.5).delay(Double(i) * 0.035), value: grown)
                        }
                    }
                    .frame(height: 112, alignment: .bottom).padding(.top, 20)
                    .onAppear { grown = true }
                    .accessibilityHidden(true)
                    HStack { Text(label(weeks[0].weekStart)); Spacer(); Text("Esta semana") }
                    .font(.apCaption).foregroundStyle(Palette.foreground.opacity(0.8)).padding(.top, 8)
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
    /// La tarjeta de volumen, arriba en Resumen, abre «Tu semana».
    var weekRequest = 0
    struct Mark { let name: String; let image: String?; let text: String }
    /// Tu mejor marca, en su widget; al tocar, todas.
    var mark: Mark? = nil
    var onMarks: () -> Void = {}
    @State private var data: HabitProgress?
    @State private var celebrating: HabitRules.Achievement?
    @State private var panel: Panel?

    private enum Panel: String, Identifiable {
        case week = "Tu semana", muscles = "Músculos", achievements = "Logros"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 12) {
        // Tu cuerpo, lo primero: cada músculo del color de su nivel y qué tienes mejor.
        if let data, !data.muscles.isEmpty { musclesCard(data) }
        // Dos widgets cuadrados. Los amigos viven en Ajustes, con tu código.
        if let data {
            HStack(spacing: 12) {
                widget("Mejores marcas", action: onMarks) {
                    if let mark {
                        ExerciseThumb(url: mark.image, size: 60, name: mark.name, moves: false)
                        Spacer(minLength: 6)
                        Text(mark.name).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                        Text(mark.text).font(.apTitle3.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                    } else {
                        Spacer(minLength: 0)
                        Text("Registra una serie con peso.").font(.apFootnote).foregroundStyle(Palette.muted)
                    }
                }
                widget("Logros", action: { panel = .achievements }) {
                    if let item = data.unlocked.last ?? HabitRules.achievements.first {
                        AchievementMedal(achievement: item, progress: data.unlocked.isEmpty ? min(HabitRules.value(item, data.stats) / item.target, 1) : 1)
                            .frame(width: 60, height: 60)
                        Spacer(minLength: 6)
                        Text(item.title).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                        Text("\(data.unlocked.count) de \(HabitRules.achievements.count)").font(.apTitle3.monospacedDigit())
                    }
                }
            }
        }
        }
        .task(id: history) {
            let source = history
            let built = await Task.detached(priority: .utility) { HabitProgress.build(history: source) }.value
            guard !Task.isCancelled else { return }
            data = built
            if !built.ranks.isEmpty { await MuscleRank.publish(built.ranks) }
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
                            case .muscles: MuscleRanksView(ranks: data.ranks, loads: data.muscles)
                            case .achievements: AchievementsGrid(stats: data.stats)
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
                Text(title).font(.apHeadline).lineLimit(1).minimumScaleFactor(0.8).padding(.bottom, 10)
                content()
            }
            .foregroundStyle(Palette.foreground)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 172, alignment: .topLeading)
            .surface(Radius.card).contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.pressableCard(scale: 0.98))
    }

    private func musclesCard(_ data: HabitProgress) -> some View {
        let sorted = data.ranks.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        return ProgressPanel(title: "Músculos", action: { panel = .muscles }) {
            HStack(spacing: 16) {
                if let level = MuscleRank.overall(data.ranks) {
                    HStack(spacing: 6) { RankBody(ranks: data.ranks); RankBody(ranks: data.ranks, back: true) }.frame(height: 190).fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 12) {
                        RankBadge(level: level, size: 44)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Tu rango").font(.apFootnote).foregroundStyle(Palette.muted)
                            Text(MuscleRank.names[level]).font(.apTitle2).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            if let best = sorted.first { Text("Mejor: \(best.key.lowercased())") }
                            if let last = sorted.last, sorted.count > 1, last.value < (sorted.first?.value ?? 0) { Text("Sube: \(last.key.lowercased())") }
                        }
                        .font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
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

/// Tu peso: la cifra, su cambio y la curva; al tocar, el registro.
struct WeightPanel: View {
    let weights: [Double]
    let note: String?
    let action: () -> Void

    var body: some View {
        ProgressPanel(title: "Peso", action: action) {
            if let last = weights.last {
                ProgressFigure(value: String(format: "%.1f", last).replacingOccurrences(of: ".", with: ","), unit: "kg", note: note)
                if weights.count > 1 { WeightCurve(values: Array(weights.suffix(12))) }
            } else {
                Text("Añade tu peso y verás aquí cómo cambia.").font(.apSubhead).foregroundStyle(Palette.muted)
            }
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
                Circle().fill(Palette.brandGold)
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
                    Text(HabitRules.badge(achievement)).font(.system(size: side * 0.25, weight: .bold))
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
                    Text("Comparte tu código y veréis quién entrena más cada semana. Solo se ven los días entrenados y tu nivel por músculo: ni kilos ni ejercicios.")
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
                ShareLink(item: FriendCode.invite(code)) {
                    Label("Invitar con mi código #\(code)", systemImage: "person.badge.plus")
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
            let added: Bool = try await Backend.client.rpc("add_friend", params: ["p_code": input.replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespacesAndNewlines)]).execute().value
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

// MARK: - Niveles por músculo

/// Los cinco niveles y su color, como medallas (`muscleRanks.ts` en la web).
enum MuscleRank {
    static let names = HabitRules.levels.map(\.name)
    static let colors: [Color] = [Color(red: 0.75, green: 0.49, blue: 0.32), Color(red: 0.76, green: 0.78, blue: 0.81), Color(red: 0.95, green: 0.73, blue: 0.27),
                                  Color(red: 0.40, green: 0.76, blue: 0.72), Color(red: 0.45, green: 0.66, blue: 0.98)]
    /// Tu nivel general: la media de tus músculos.
    static func overall(_ ranks: [String: Int]) -> Int? { ranks.isEmpty ? nil : Int((Double(ranks.values.reduce(0, +)) / Double(ranks.count)).rounded()) }

    /// Para que tus amigos puedan compararse. Sin la función en el servidor, nada.
    static func publish(_ ranks: [String: Int]) async {
        struct P: Encodable { let p_levels: [String: Int] }
        _ = try? await Backend.client.rpc("set_my_muscle_levels", params: P(p_levels: ranks)).execute()
    }
    static func of(_ friend: UUID) async -> [String: Int]? {
        try? await Backend.client.rpc("get_friend_muscle_levels", params: ["p_friend": friend.uuidString]).execute().value
    }
}

/// La silueta con cada músculo del color de su nivel; lo no entrenado, en gris.
struct RankBody: View {
    let ranks: [String: Int]
    var back = false

    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width / 104, size.height / 204)
            ctx.translateBy(x: (size.width - 100 * k) / 2, y: (size.height - 200 * k) / 2)
            ctx.scaleBy(x: k, y: k)
            var zones: [String: Int] = [:]
            for (muscle, level) in ranks { for zone in BodyMap.regions[muscle] ?? [] { zones[zone] = max(zones[zone] ?? 0, level) } }
            for zone in back ? BodyMap.zones.back : BodyMap.zones.front {
                let color = zones[zone.name].map { MuscleRank.colors[min(max($0, 0), 4)] } ?? Palette.foreground.opacity(0.16)
                ctx.fill(zone.path, with: .color(color))
            }
        }
        .aspectRatio(104.0 / 204, contentMode: .fit).accessibilityHidden(true)
    }
}

/// Medalla de un nivel: hexágono con brillo y estrella.
struct RankBadge: View {
    let level: Int
    var size: CGFloat = 36
    var body: some View {
        ZStack {
            Image(systemName: "hexagon.fill").resizable().scaledToFit().foregroundStyle(MuscleRank.colors[level].gradient)
            Image(systemName: "star.fill").font(.system(size: size * 0.36, weight: .bold)).foregroundStyle(.white.opacity(0.92))
        }
        .frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// «Músculos»: tu silueta por niveles, qué tienes mejor y tú contra un amigo (`MuscleRanks` en la web).
struct MuscleRanksView: View {
    let ranks: [String: Int]
    let loads: [HabitProgress.MuscleLoad]
    @State private var friends: [FriendsSection.Friend] = []
    @State private var code: String?
    @State private var rival: FriendsSection.Friend?
    @State private var rivalRanks: [String: Int]?
    @State private var loading = false

    private var sorted: [(name: String, level: Int)] { ranks.map { ($0.key, $0.value) }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let rival, let rivalRanks { versus(rival, rivalRanks) } else { mine }
            legend
            compare
            if rival == nil {
                VStack(spacing: 0) {
                    ForEach(Array(sorted.enumerated()), id: \.offset) { i, item in
                        HStack(spacing: 12) {
                            RankBadge(level: item.level, size: 28)
                            Text(item.name).font(.apBody)
                            Spacer()
                            Text(MuscleRank.names[item.level]).font(.apSubhead).foregroundStyle(Palette.muted)
                        }
                        .frame(minHeight: 52)
                        .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 16).surface(Radius.card)
                Text("Tu nivel sube con lo que mejoras desde tu primera marca, no con los kilos que mueves.").font(.apFootnote).foregroundStyle(Palette.muted)
            }
        }
        .task {
            code = try? await Backend.client.rpc("get_friend_code").execute().value
            guard code != nil else { return }
            friends = (try? await Backend.client.rpc("get_friends", params: ["p_today": LocalDate.string()]).execute().value) ?? []
        }
    }

    @ViewBuilder private var mine: some View {
        if let level = MuscleRank.overall(ranks) {
            HStack(spacing: 14) {
                RankBadge(level: level, size: 54)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Tu rango").font(.apFootnote).foregroundStyle(Palette.muted)
                    Text(MuscleRank.names[level]).font(.apLargeTitle)
                    if let best = sorted.first { Text("Lo mejor, \(best.name.lowercased())").font(.apSubhead).foregroundStyle(Palette.muted) }
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            Text("Registra dos veces un ejercicio y verás aquí el nivel de cada músculo.").font(.apSubhead).foregroundStyle(Palette.muted)
        }
        HStack(spacing: 18) { RankBody(ranks: ranks); RankBody(ranks: ranks, back: true) }.frame(height: 300).frame(maxWidth: .infinity)
    }

    private func versus(_ friend: FriendsSection.Friend, _ other: [String: Int]) -> some View {
        let muscles = Set(ranks.keys).union(other.keys)
        let wins = muscles.filter { (ranks[$0] ?? -1) > (other[$0] ?? -1) }.count, losses = muscles.filter { (ranks[$0] ?? -1) < (other[$0] ?? -1) }.count
        return VStack(spacing: 16) {
            HStack {
                side("Tú", ranks)
                VStack(spacing: 0) {
                    Text("VS").font(.inter(size: 24, weight: .heavy, relativeTo: .title2)).foregroundStyle(Palette.brandGold)
                    Text("\(wins) – \(losses)").font(.apHeadline.monospacedDigit())
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("Ganas en \(wins) músculos y \(friend.name) en \(losses)")
                side(friend.name, other)
            }
            HStack(spacing: 24) { RankBody(ranks: ranks); RankBody(ranks: other) }.frame(height: 270)
            HStack(spacing: 24) { RankBody(ranks: ranks, back: true); RankBody(ranks: other, back: true) }.frame(height: 150)
        }
        .frame(maxWidth: .infinity)
    }

    private func side(_ name: String, _ ranks: [String: Int]) -> some View {
        let level = MuscleRank.overall(ranks)
        return VStack(spacing: 6) {
            ZStack {
                Circle().fill(Palette.secondary)
                Text(name.prefix(1).uppercased()).font(.apTitle2)
                Circle().strokeBorder(level.map { MuscleRank.colors[$0] } ?? Palette.muted, lineWidth: 3)
            }
            .frame(width: 64, height: 64)
            Text(name).font(.apHeadline).rowLine()
            Text(level.map { MuscleRank.names[$0] } ?? "Sin nivel").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }

    private var legend: some View {
        HStack(spacing: 0) {
            ForEach(MuscleRank.names.indices, id: \.self) { i in
                VStack(spacing: 5) { RankBadge(level: i, size: 30); Text(MuscleRank.names[i]).font(.apCaption).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 14).surface(Radius.card).accessibilityHidden(true)
    }

    @ViewBuilder private var compare: some View {
        if let code {
            VStack(alignment: .leading, spacing: 12) {
                Text("Compárate").font(.apTitle3)
                if friends.isEmpty {
                    ShareLink(item: FriendCode.invite(code)) { Label("Invitar a un amigo", systemImage: "person.badge.plus") }.buttonStyle(.pillSecondary)
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(friends) { friend in
                                let on = rival?.id == friend.id
                                Button {
                                    Haptics.selection()
                                    if on { withAnimation(.smooth) { rival = nil; rivalRanks = nil }; return }
                                    loading = true
                                    Task {
                                        let found = await MuscleRank.of(friend.friend_id) ?? [:]
                                        loading = false
                                        withAnimation(.smooth) { rivalRanks = found; rival = friend }
                                    }
                                } label: {
                                    Text(friend.name).font(.apSubhead.weight(.semibold)).foregroundStyle(on ? Palette.onPrimary : Palette.foreground)
                                        .padding(.horizontal, 16).frame(minHeight: 44).background(on ? Palette.foreground : Palette.secondary, in: Capsule())
                                }
                                .buttonStyle(.plain).disabled(loading).accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    if rival != nil, rivalRanks?.isEmpty == true { Text("Tu amigo aún no tiene niveles. Los verás cuando abra su Progreso.").font(.apFootnote).foregroundStyle(Palette.muted) }
                }
            }
        }
    }
}

// MARK: - Código de amigo

enum FriendCode {
    static func invite(_ code: String) -> String { "Entrena conmigo en Autopilot. Mi código de amigo es #\(code). https://autopilotplan.com" }
}

/// Tu código en Ajustes, como el de un clan: se copia de un toque y se comparte para invitar (`FriendCodeCard` en la web).
/// Sin la función en el servidor no sale.
struct FriendCodeCard: View {
    let onOpen: () -> Void
    @State private var code: String?
    @State private var copied = false

    var body: some View {
        Group {
            if let code {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Tu código de amigo").font(.apSubhead).foregroundStyle(Palette.muted)
                        Spacer()
                        Button("Mis amigos") { Haptics.selection(); onOpen() }.buttonStyle(.plain).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.brandGold)
                    }
                    Button { copy(code) } label: {
                        HStack(spacing: 10) {
                            Text("#\(code)").font(.system(size: 27, weight: .bold, design: .monospaced)).foregroundStyle(Palette.foreground).lineLimit(1).minimumScaleFactor(0.6)
                            Spacer(minLength: 0)
                            Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 18, weight: .medium)).foregroundStyle(copied ? Palette.brandGold : Palette.muted).contentTransition(.symbolEffect(.replace))
                        }
                        .padding(.horizontal, 16).frame(minHeight: 60).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous)).contentShape(Rectangle())
                    }
                    .buttonStyle(.pressableCard)
                    .accessibilityLabel("Copiar tu código \(code)")
                    ShareLink(item: FriendCode.invite(code)) { Label("Invitar amigos", systemImage: "square.and.arrow.up") }.buttonStyle(.pill)
                }
                .padding(16).surface(Radius.card)
            }
        }
        .task { if code == nil { code = try? await Backend.client.rpc("get_friend_code").execute().value } }
    }

    private func copy(_ code: String) {
        #if os(iOS)
        UIPasteboard.general.string = "#\(code)"
        #elseif os(macOS)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString("#\(code)", forType: .string)
        #endif
        Haptics.success()
        withAnimation(.snappy) { copied = true }
        Task { try? await Task.sleep(for: .seconds(1.6)); withAnimation(.snappy) { copied = false } }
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
