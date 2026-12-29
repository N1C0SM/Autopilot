import SwiftUI
import UIKit
import WidgetKit

// Widgets de Autopilot: racha (llama y semana), próximo entreno (su figura) y anillos del día. Los datos los deja la
// app en el App Group (`HabitWidget.save` → `WidgetSnapshot`); aquí no se usa la red.

private enum W {
    static let flame = Color(red: 1.0, green: 0.584, blue: 0.243), ember = Color(red: 0.93, green: 0.30, blue: 0.16)
    static let letters = ["L", "M", "X", "J", "V", "S", "D"]
    /// Los tonos de la app (`Tone`): bloque de color con su tinta.
    static func tone(_ name: String?) -> (top: Color, bottom: Color, ink: Color) {
        let cream = Color(red: 0.985, green: 0.960, blue: 0.900), black = Color(red: 0.08, green: 0.08, blue: 0.08)
        return switch name {
        case "granate": (Color(red: 0.655, green: 0.165, blue: 0.265), Color(red: 0.455, green: 0.080, blue: 0.170), cream)
        case "cielo": (Color(red: 0.655, green: 0.835, blue: 0.955), Color(red: 0.490, green: 0.725, blue: 0.900), black)
        case "oliva": (Color(red: 0.530, green: 0.580, blue: 0.290), Color(red: 0.365, green: 0.415, blue: 0.170), cream)
        case "rosa": (Color(red: 0.975, green: 0.755, blue: 0.800), Color(red: 0.925, green: 0.610, blue: 0.690), black)
        default: (Color(red: 0.965, green: 0.930, blue: 0.850), Color(red: 0.910, green: 0.855, blue: 0.745), black)
        }
    }
    static func fill(_ name: String?) -> LinearGradient {
        let t = tone(name); return LinearGradient(colors: [t.top, t.bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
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
    /// Las comidas marcadas son de hoy: la entrada de mañana empieza a cero.
    var mealsDone: Int { Calendar.current.isDateInToday(date) ? data.mealsDone : 0 }
    var weeksText: String { data.weeks == 1 ? "semana" : "semanas" }
}

struct HabitProvider: TimelineProvider {
    func placeholder(in context: Context) -> HabitEntry {
        var data = WidgetSnapshot()
        data.weeks = 12; data.planned = [0, 2, 4]; data.session = "Push"; data.hue = "granate"; data.line = "Pecho y tríceps · 45 min"
        data.sessionsDone = 2; data.sessionsTotal = 3; data.mealsDone = 3; data.mealsTotal = 4; data.scan = 7.4
        var entry = HabitEntry(date: Date(), data: data)
        entry.data.trained = entry.week.prefix(3).enumerated().filter { $0.offset != 1 }.map { HabitEntry.key($0.element) }
        return entry
    }
    func getSnapshot(in context: Context, completion: @escaping (HabitEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : HabitEntry(date: Date(), data: .load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<HabitEntry>) -> Void) {
        let now = Date(), tomorrow = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400)), data = WidgetSnapshot.load()
        completion(Timeline(entries: [HabitEntry(date: now, data: data), HabitEntry(date: tomorrow, data: data)], policy: .after(tomorrow.addingTimeInterval(3600))))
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

    private var status: String { entry.trainedThisWeek ? (entry.data.weeks == 1 ? "semana seguida" : "semanas seguidas") : "entrena y sigue" }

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
                Text(entry.data.session ?? "Abre Autopilot").font(.subheadline.weight(.semibold)).lineLimit(1)
                if let line = entry.data.line { Text(line).font(.caption).lineLimit(1) }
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
                    Text(entry.trainedToday ? "Hecho por hoy" : entry.data.session.map { "Toca \($0)" } ?? "Esta semana").font(.system(size: 16, weight: .bold)).lineLimit(1)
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
                Text(status).font(.system(size: 13, weight: .semibold)).opacity(0.9).lineLimit(1).minimumScaleFactor(0.8)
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
                .containerBackground(entry.trainedThisWeek ? W.fire : W.fill("granate"), for: .widget)
        }
        .configurationDisplayName("Racha")
        .description("Tus semanas seguidas y los días que has entrenado.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Próximo entreno

struct SessionWidgetView: View {
    let entry: HabitEntry
    @Environment(\.widgetFamily) private var family

    private var ink: Color { W.tone(entry.data.hue).ink }

    private var figure: some View {
        Group {
            if let path = WidgetSnapshot.figureURL?.path, let image = UIImage(contentsOfFile: path) {
                Image(uiImage: image).resizable().scaledToFit().brightness(0.1)
            } else {
                Image(systemName: "dumbbell.fill").resizable().scaledToFit().foregroundStyle(ink).padding(16)
            }
        }
        .accessibilityHidden(true)
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(entry.trainedToday ? "Lo próximo" : "Te toca").font(.system(size: 12, weight: .semibold)).foregroundStyle(ink.opacity(0.8))
            Text(entry.data.session ?? "Tu entreno").font(.system(size: family == .systemMedium ? 26 : 19, weight: .bold)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
            if family == .systemMedium, let line = entry.data.line { Text(line).font(.system(size: 13)).foregroundStyle(ink.opacity(0.8)).lineLimit(2) }
        }
    }

    var body: some View {
        if family == .systemMedium {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    titles
                    Spacer(minLength: 8)
                    Label(entry.trainedToday ? "Hecho" : "Empezar", systemImage: entry.trainedToday ? "checkmark" : "play.fill")
                        .font(.system(size: 14, weight: .bold)).foregroundStyle(W.tone(entry.data.hue).bottom)
                        .padding(.horizontal, 14).frame(height: 34)
                        .background(ink, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                figure.frame(maxWidth: 150, maxHeight: .infinity)
            }
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                figure.frame(maxWidth: .infinity, maxHeight: .infinity)
                titles
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct SessionWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SessionWidget", provider: HabitProvider()) { entry in
            SessionWidgetView(entry: entry).containerBackground(W.fill(entry.data.hue), for: .widget)
        }
        .configurationDisplayName("Próximo entreno")
        .description("La sesión que te toca, con su ejercicio.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Anillos

struct RingsWidgetView: View {
    let entry: HabitEntry
    @Environment(\.widgetFamily) private var family

    private struct Item { let name: String, value: String, share: Double, color: Color }
    private var items: [Item] {
        let d = entry.data
        var list = [Item(name: "Entrenos", value: "\(entry.sessionsDone) de \(d.sessionsTotal)", share: d.sessionsTotal > 0 ? Double(entry.sessionsDone) / Double(d.sessionsTotal) : 0, color: W.tone("granate").top)]
        if d.mealsTotal > 0 { list.append(Item(name: "Comidas", value: "\(entry.mealsDone) de \(d.mealsTotal)", share: Double(entry.mealsDone) / Double(d.mealsTotal), color: W.tone("oliva").top)) }
        list.append(Item(name: "Físico", value: d.scan.map { String(format: "%.1f", $0).replacingOccurrences(of: ".", with: ",") } ?? "Sin escanear", share: (d.scan ?? 0) / 10, color: Color(red: 0.300, green: 0.580, blue: 0.800)))
        return list
    }

    private func rings(_ width: CGFloat) -> some View {
        ZStack {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                ZStack {
                    Circle().stroke(item.color.opacity(0.22), lineWidth: width)
                    Circle().trim(from: 0, to: max(0.001, min(1, item.share)))
                        .stroke(item.color, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
                }
                .padding(CGFloat(i) * (width + 3) + width / 2)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .widgetAccentable()
    }

    var body: some View {
        Group {
            if family == .systemMedium {
                HStack(spacing: 22) {
                    rings(15)
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            VStack(alignment: .leading, spacing: 0) {
                                Text(item.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(W.tone("crema").ink)
                                Text(item.value).font(.system(size: 19, weight: .bold)).monospacedDigit().foregroundStyle(item.color).lineLimit(1).minimumScaleFactor(0.7)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                rings(15).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(items.map { "\($0.name): \($0.value)" }.joined(separator: ", "))
    }
}

struct RingsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RingsWidget", provider: HabitProvider()) { entry in
            RingsWidgetView(entry: entry).containerBackground(W.fill("crema"), for: .widget)
        }
        .configurationDisplayName("Anillos")
        .description("Entrenos de la semana, comidas de hoy y tu físico.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
