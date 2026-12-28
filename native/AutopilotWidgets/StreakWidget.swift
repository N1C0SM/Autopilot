import SwiftUI
import WidgetKit

/// Racha y próximo entreno en la pantalla de inicio y de bloqueo. Los datos los deja la app en el App Group
/// (`HabitWidget.save`); el widget no usa la red.
struct StreakEntry: TimelineEntry {
    let date: Date
    var weeks = 0
    var trainedThisWeek = false
    var session: String?
    var appointment: Date?
}

struct StreakProvider: TimelineProvider {
    func placeholder(in context: Context) -> StreakEntry { StreakEntry(date: Date(), weeks: 4, trainedThisWeek: true, session: "Empuje") }
    func getSnapshot(in context: Context, completion: @escaping (StreakEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StreakEntry>) -> Void) {
        let now = Date()
        // Al cambiar el día pueden cambiar la semana y la cita.
        let tomorrow = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400))
        completion(Timeline(entries: [entry(at: now), entry(at: tomorrow)], policy: .after(tomorrow.addingTimeInterval(3600))))
    }

    private func entry(at date: Date) -> StreakEntry {
        let shared = UserDefaults(suiteName: WorkoutActivityThumbnail.appGroupID)
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = .current
        let monday = iso.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        let c = iso.dateComponents([.year, .month, .day], from: monday)
        let week = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let appointment = (shared?.object(forKey: "widget.appointment") as? Date).flatMap { $0 >= iso.startOfDay(for: date) ? $0 : nil }
        return StreakEntry(date: date, weeks: shared?.integer(forKey: "widget.streak") ?? 0,
                           trainedThisWeek: shared?.string(forKey: "widget.trainedWeek") == week,
                           session: shared?.string(forKey: "widget.session"), appointment: appointment)
    }
}

struct StreakWidgetView: View {
    let entry: StreakEntry
    @Environment(\.widgetFamily) private var family
    private let gold = Color(red: 0.776, green: 0.631, blue: 0.357)

    private var weeksText: String { entry.weeks == 1 ? "semana" : "semanas" }
    private var next: String {
        if let date = entry.appointment {
            return date.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(Locale(identifier: "es_ES")))
        }
        return entry.session ?? "Abre Autopilot"
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            VStack(spacing: 0) {
                Image(systemName: "flame.fill").font(.caption)
                Text("\(entry.weeks)").font(.title2.bold()).monospacedDigit()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Racha de \(entry.weeks) \(weeksText)")
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Label("\(entry.weeks) \(weeksText)", systemImage: "flame.fill").font(.headline)
                Text(next).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: "flame.fill").font(.title3)
                    .foregroundStyle(entry.trainedThisWeek ? gold : Color.white.opacity(0.4))
                Spacer(minLength: 4)
                Text("\(entry.weeks)").font(.system(size: 46, weight: .bold)).monospacedDigit()
                    .foregroundStyle(.white).minimumScaleFactor(0.6)
                Text(weeksText).font(.footnote).foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 4)
                Text(next).font(.footnote.weight(.semibold)).foregroundStyle(gold).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StreakWidget", provider: StreakProvider()) { entry in
            StreakWidgetView(entry: entry).containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("Racha")
        .description("Tus semanas seguidas y tu próximo entreno.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}
