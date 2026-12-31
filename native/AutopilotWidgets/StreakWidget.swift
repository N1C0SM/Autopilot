import SwiftUI
import UIKit
import WidgetKit

// Widgets de Autopilot: racha (llama y semana), próximo entreno (sus ejercicios con lo que levantaste) y la comida que toca. Los datos los deja la
// app en el App Group (`HabitWidget.save` → `WidgetSnapshot`); aquí no se usa la red.

private enum W {
    static let flame = Color(red: 1.0, green: 0.584, blue: 0.243), ember = Color(red: 0.93, green: 0.30, blue: 0.16)
    static let letters = ["L", "M", "X", "J", "V", "S", "D"]
    /// Los colores de la app: carbón, beige y el naranja de la racha.
    static let cream = Color(red: 0.985, green: 0.960, blue: 0.900), ink = Color(red: 0.10, green: 0.09, blue: 0.08)
    static var beige: LinearGradient { LinearGradient(colors: [Color(red: 0.946, green: 0.929, blue: 0.894), Color(red: 0.866, green: 0.842, blue: 0.794)], startPoint: .topLeading, endPoint: .bottomTrailing) }
    static var carbon: LinearGradient { LinearGradient(colors: [Color(red: 0.145, green: 0.138, blue: 0.122), Color(red: 0.071, green: 0.067, blue: 0.059)], startPoint: .top, endPoint: .bottom) }
    static var fire: LinearGradient { LinearGradient(colors: [Color(red: 1.0, green: 0.68, blue: 0.27), ember], startPoint: .topLeading, endPoint: .bottomTrailing) }
}

struct HabitEntry: TimelineEntry {
    let date: Date
    var data = WidgetSnapshot()

    private static let ymd: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"; return f
    }()
    static func key(_ date: Date) -> String { ymd.string(from: date) }

    /// Los siete días de esta semana, de lunes a domingo.
    var week: [Date] {
        var iso = Calendar(identifier: .iso8601); iso.timeZone = .current
        let monday = iso.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        return (0..<7).compactMap { iso.date(byAdding: .day, value: $0, to: monday) }
    }
    func trained(_ day: Date) -> Bool { data.trained.contains(Self.key(day)) }
    var trainedThisWeek: Bool { week.contains(where: trained) }
    var trainedToday: Bool { trained(date) }
    var sessionsDone: Int { trainedThisWeek ? data.sessionsDone : 0 }
    /// Lo que te queda esta semana, dicho en corto.
    var left: String {
        let n = data.sessionsTotal - sessionsDone
        return data.sessionsTotal == 0 ? weeksText : n <= 0 ? "Semana cumplida" : n == 1 ? "Te queda 1 entreno" : "Te quedan \(n) entrenos"
    }
    /// La comida que toca a esta hora; las marcadas son de hoy: mañana empieza de cero.
    var meal: DayMeal? { DayMeal.next(data.meals ?? [], done: Calendar.current.isDateInToday(date) ? Set(data.mealsEaten ?? []) : [], at: date) }
    var weeksText: String { data.weeks == 1 ? "semana" : "semanas" }
}

struct HabitProvider: TimelineProvider {
    func placeholder(in context: Context) -> HabitEntry {
        var data = WidgetSnapshot()
        data.weeks = 12; data.planned = [0, 2, 4]; data.session = "Push"; data.line = "Pecho y tríceps · 45 min"
        data.sessionsDone = 2; data.sessionsTotal = 3; data.kcal = 2_366; data.protein = 154; data.carbs = 280; data.fats = 70
        data.exercises = [.init(name: "Press banca", goal: "3 × 10 · 60 kg", kg: "60 kg"), .init(name: "Press inclinado", goal: "3 × 10 · 22,5 kg", kg: "22,5 kg"), .init(name: "Fondos", goal: "3 × 12")]
        data.meals = [DayMeal(name: "Comida", dish: "Pollo con arroz y verduras", kcal: 680, protein: 48), DayMeal(name: "Cena", dish: "Salmón con patata", kcal: 610, protein: 42)]
        var entry = HabitEntry(date: Date(), data: data)
        entry.data.trained = entry.week.prefix(3).enumerated().filter { $0.offset != 1 }.map { HabitEntry.key($0.element) }
        return entry
    }
    func getSnapshot(in context: Context, completion: @escaping (HabitEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : HabitEntry(date: Date(), data: .load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HabitEntry>) -> Void) {
        let now = Date(), tomorrow = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400)), data = WidgetSnapshot.load()
        // Las horas en que cambia la comida que toca.
        let turns = [11, 13, 16, 17, 20].compactMap { Calendar.current.date(bySettingHour: $0, minute: 0, second: 0, of: now) }.filter { $0 > now }
        completion(Timeline(entries: ([now] + turns + [tomorrow]).map { HabitEntry(date: $0, data: data) }, policy: .after(tomorrow.addingTimeInterval(3600))))
    }
}

// MARK: - Racha

private struct WeekDots: View {
    let entry: HabitEntry
    var side: CGFloat
    var letters = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(entry.week.enumerated()), id: \.offset) { i, day in
                let done = entry.trained(day), today = Calendar.current.isDate(day, inSameDayAs: entry.date)
                VStack(spacing: 6) {
                    if letters { Text(W.letters[i]).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(today ? 1 : 0.65)) }
                    ZStack {
                        Circle().fill(.white.opacity(done ? 1 : 0.2))
                        if done {
                            Image(systemName: "checkmark").font(.system(size: side * 0.46, weight: .heavy)).foregroundStyle(W.ember)
                        } else if today {
                            Circle().strokeBorder(.white, lineWidth: 1.5)
                        } else if entry.data.planned.contains(i) {
                            Circle().fill(.white.opacity(0.75)).frame(width: side * 0.24, height: side * 0.24)
                        }
                    }
                    .frame(width: side, height: side)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

struct StreakWidgetView: View {
    let entry: HabitEntry
    @Environment(\.widgetFamily) private var family

    private var flame: some View {
        Image(systemName: "flame.fill").resizable().scaledToFit()
            .foregroundStyle(entry.trainedThisWeek ? AnyShapeStyle(LinearGradient(colors: [.white, Color(red: 1, green: 0.90, blue: 0.62)], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(.white.opacity(0.28)))
    }


    var body: some View {
        switch family {
        case .accessoryInline:
            Label("\(entry.data.weeks) \(entry.weeksText) de racha", systemImage: "flame.fill")
        case .accessoryCircular:
            Gauge(value: Double(min(entry.sessionsDone, max(entry.data.sessionsTotal, 1))), in: 0...Double(max(entry.data.sessionsTotal, 1))) {
                Image(systemName: "flame.fill")
            } currentValueLabel: { Text("\(entry.data.weeks)").monospacedDigit() }
            .gaugeStyle(.accessoryCircular)
            .accessibilityLabel("Racha de \(entry.data.weeks) \(entry.weeksText)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("\(entry.data.weeks) \(entry.weeksText)", systemImage: "flame.fill").font(.headline).widgetAccentable()
                Text(entry.trainedToday ? "Hecho por hoy" : entry.data.session.map { "Toca \($0)" } ?? "Abre Autopilot").font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(entry.left).font(.caption).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            HStack(spacing: 18) {
                HStack(spacing: 8) {
                    flame.frame(height: 62)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(entry.data.weeks)").font(.system(size: 50, weight: .heavy)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                        Text(entry.weeksText).font(.system(size: 13, weight: .semibold)).opacity(0.85)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.trainedToday ? "Hecho por hoy" : entry.data.session.map { "Toca \($0)" } ?? "Esta semana").font(.system(size: 17, weight: .bold)).lineLimit(1)
                        Text(entry.left).font(.system(size: 13, weight: .semibold)).opacity(0.85).lineLimit(1)
                    }
                    WeekDots(entry: entry, side: 21, letters: true)
                }
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)
        default:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text("\(entry.data.weeks)").font(.system(size: 58, weight: .heavy)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                    Spacer(minLength: 4)
                    flame.frame(width: 42, height: 52)
                }
                Text(entry.left).font(.system(size: 13, weight: .semibold)).opacity(0.9).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 6)
                WeekDots(entry: entry, side: 15).padding(.horizontal, -3)
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Racha de \(entry.data.weeks) \(entry.weeksText)")
        }
    }
}

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StreakWidget", provider: HabitProvider()) { entry in
            StreakWidgetView(entry: entry)
                // Encendida cuando la semana ya cuenta; de noche mientras no.
                .containerBackground(entry.trainedThisWeek ? W.fire : W.carbon, for: .widget)
        }
        .configurationDisplayName("Racha")
        .description("Tus semanas seguidas y lo que te queda esta semana.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Próximo entreno

struct SessionWidgetView: View {
    let entry: HabitEntry
    @Environment(\.widgetFamily) private var family

    private var ink: Color { W.ink }

    private var figure: some View {
        Group {
            if let path = WidgetSnapshot.figureURL?.path, let image = UIImage(contentsOfFile: path) {
                Image(uiImage: image).resizable().scaledToFit().hueRotation(.degrees(28)).saturation(0.62)
            } else {
                Image(systemName: "dumbbell.fill").resizable().scaledToFit().foregroundStyle(ink).padding(16)
            }
        }
        .accessibilityHidden(true)
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(entry.trainedToday ? "Lo próximo" : "Te toca").font(.system(size: 12, weight: .semibold)).foregroundStyle(ink.opacity(0.8))
            Text(entry.data.session ?? "Tu entreno").font(.system(size: family == .systemSmall ? 20 : 26, weight: .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    /// Lo que vas a hacer, con los kilos de la última vez: se mira y se carga la barra.
    private var list: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array((entry.data.exercises ?? []).prefix(3).enumerated()), id: \.offset) { _, exercise in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(exercise.name).font(.system(size: 13)).opacity(0.8).lineLimit(1)
                    Spacer(minLength: 0)
                    if let kg = exercise.kg { Text(kg).font(.system(size: 13, weight: .bold)).monospacedDigit().lineLimit(1).fixedSize() }
                }
                .foregroundStyle(ink)
            }
        }
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.data.session ?? "Tu entreno").font(.headline).lineLimit(1).widgetAccentable()
                    ForEach(Array((entry.data.exercises ?? []).prefix(2).enumerated()), id: \.offset) { _, exercise in
                        Text("\(exercise.name)  \(exercise.goal)").font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .systemMedium:
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 0) {
                        titles
                        Spacer(minLength: 6)
                        list
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    figure.frame(maxWidth: 142, maxHeight: .infinity)
                }
            default:
                VStack(alignment: .leading, spacing: 6) {
                    figure.frame(maxWidth: .infinity, maxHeight: .infinity)
                    titles
                }
            }
        }
        .accessibilityElement(children: .combine)
        // Un toque y ya estás entrenando; con lo de hoy hecho, solo abre la app.
        .widgetURL(entry.trainedToday || entry.data.session == nil ? nil : URL(string: "autopilot://entrenar"))
    }
}

struct SessionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SessionWidget", provider: HabitProvider()) { entry in
            SessionWidgetView(entry: entry).containerBackground(W.beige, for: .widget)
        }
        .configurationDisplayName("Próximo entreno")
        .description("Tus ejercicios con lo que levantaste la última vez. Un toque y empiezas.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

// MARK: - Comida

/// Qué comer ahora. Sin comidas en el plan, lo que hay que llegar a comer hoy.
struct MealWidgetView: View {
    let entry: HabitEntry
    @Environment(\.widgetFamily) private var family

    private var numbers: String {
        if let meal = entry.meal { return "\(meal.kcal) kcal · \(meal.protein) g prot." }
        return entry.data.protein.map { "\($0) g de proteína" } ?? ""
    }
    private var title: String { entry.meal?.name ?? "Hoy" }
    private var dish: String {
        entry.meal?.dish ?? ((entry.data.meals ?? []).isEmpty ? entry.data.kcal.map { "\($0) kcal" } ?? "Calcula tus calorías" : "Todo comido")
    }

    private static let colors = [W.cream, Color(red: 0.686, green: 0.745, blue: 0.471), Color(red: 0.56, green: 0.52, blue: 0.45)]

    /// Las calorías del día, repartidas por macros: el mismo anillo que en Hoy.
    private func ring(_ width: CGFloat, number: CGFloat) -> some View {
        let d = entry.data
        let parts = [Double(d.protein ?? 0) * 4, Double(d.carbs ?? 0) * 4, Double(d.fats ?? 0) * 9], total = max(parts.reduce(0, +), 1)
        let starts = parts.indices.map { parts.prefix($0).reduce(0, +) / total }
        return ZStack {
            if parts.reduce(0, +) > 0 {
                ForEach(parts.indices, id: \.self) { i in
                    Circle().trim(from: starts[i] + 0.024, to: max(starts[i] + 0.025, starts[i] + parts[i] / total - 0.024))
                        .stroke(Self.colors[i], style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
                }
            } else { Circle().stroke(W.cream.opacity(0.18), lineWidth: width) }
            VStack(spacing: 0) {
                Text(d.kcal.map { $0.formatted(.number.locale(Locale(identifier: "es_ES")).grouping(.automatic)) } ?? "–").font(.system(size: number, weight: .bold)).monospacedDigit().foregroundStyle(W.cream).lineLimit(1).minimumScaleFactor(0.6)
                Text("kcal").font(.system(size: 11, weight: .medium)).foregroundStyle(W.cream.opacity(0.65))
            }
            .padding(width + 4)
        }
        .padding(width / 2).aspectRatio(1, contentMode: .fit)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.headline).widgetAccentable()
                    Text(dish).font(.caption).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .systemMedium:
                HStack(spacing: 18) {
                    ring(12, number: 24)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Self.colors[1])
                        Text(dish).font(.system(size: 17, weight: .bold)).foregroundStyle(W.cream).lineLimit(3).minimumScaleFactor(0.8)
                        Text(numbers).font(.system(size: 13)).monospacedDigit().foregroundStyle(W.cream.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            default:
                ring(12, number: 24).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(dish). \(numbers)")
        .widgetURL(URL(string: "autopilot://comer"))
    }
}

/// Conserva el identificador de los antiguos «Anillos»: quien los tenía puestos ve esto en su lugar.
struct MealWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RingsWidget", provider: HabitProvider()) { entry in
            MealWidgetView(entry: entry).containerBackground(W.carbon, for: .widget)
        }
        .configurationDisplayName("Comida")
        .description("Lo que toca comer ahora, con sus calorías y su proteína.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
