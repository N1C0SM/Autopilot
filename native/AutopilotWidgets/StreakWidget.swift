import AppIntents
import SwiftUI
import UIKit
import WidgetKit

// Widgets de Autopilot: racha (llama y semana), próximo entreno (sus ejercicios con lo que levantaste) y la comida que toca. Los datos los deja la
// app en el App Group (`HabitWidget.save` → `WidgetSnapshot`); aquí no se usa la red.

private enum W {
    static let letters = ["L", "M", "X", "J", "V", "S", "D"]
    /// Los colores de la app: carbón, beige y el naranja de la racha.
    static let cream = Color(red: 0.985, green: 0.960, blue: 0.900), ink = Color(red: 0.10, green: 0.09, blue: 0.08)
    static let beige = Color(red: 0.949, green: 0.933, blue: 0.894), carbon = Color(red: 0.106, green: 0.101, blue: 0.090)
}

struct HabitEntry: TimelineEntry {
    let date: Date
    var data = WidgetSnapshot()

    private static let ymd: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"; return f
    }()
    static func key(_ date: Date) -> String { ymd.string(from: date) }
    static func day(_ key: String) -> Date? { ymd.date(from: key) }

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
    /// La comida que toca a esta hora; las marcadas valen solo su día: mañana empieza de cero.
    var meal: DayMeal? { DayMeal.next(data.meals ?? [], done: data.eaten(on: date), at: date) }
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
        let now = Date(), calendar = Calendar.current, data = WidgetSnapshot.load(), today = calendar.startOfDay(for: now)
        // Las horas en que cambia la comida que toca o lo que dice la pantera, hoy y los dos días siguientes.
        let turns = (0..<3).flatMap { offset -> [Date] in
            let day = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            return [(0, 0), (6, 0), (11, 0), (12, 0), (13, 0), (16, 0), (17, 0), (18, 0), (20, 0), (21, 30)].compactMap { calendar.date(bySettingHour: $0.0, minute: $0.1, second: 0, of: day) }
        }.filter { $0 > now }
        completion(Timeline(entries: ([now] + turns).map { HabitEntry(date: $0, data: data) }, policy: .atEnd))
    }
}

// MARK: - Racha

private struct WeekDots: View {
    let entry: HabitEntry
    var side: CGFloat
    var ink = Color.white

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(entry.week.enumerated()), id: \.offset) { i, day in
                let done = entry.trained(day), today = Calendar.current.isDate(day, inSameDayAs: entry.date)
                VStack(spacing: 3) {
                    Text(W.letters[i]).font(.system(size: 11, weight: .semibold)).foregroundStyle(ink.opacity(today ? 1 : 0.65))
                    ZStack {
                        Circle().fill(ink.opacity(done ? 1 : 0.16))
                        if done {
                            Image(systemName: "checkmark").font(.system(size: side * 0.46, weight: .heavy)).foregroundStyle(entry.mood.background)
                        } else if today {
                            Circle().strokeBorder(ink, lineWidth: 1.5)
                        } else if entry.data.planned.contains(i) {
                            Circle().fill(ink.opacity(0.7)).frame(width: side * 0.24, height: side * 0.24)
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
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(mood.line).font(.system(size: 21, weight: .heavy)).lineLimit(3).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    weeks(24)
                    WeekDots(entry: entry, side: 19, ink: mood.ink).padding(.leading, -3).padding(.top, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 16).padding(.leading, 18)
                MascotImage(pose: mood.pose).frame(width: 128).padding(.top, 10).padding(.trailing, 8)
            }
            .foregroundStyle(mood.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(mood.line). Racha de \(entry.data.weeks) \(entry.weeksText). \(entry.left)")
        default:
            // La frase arriba y el personaje en lo que quede: nunca se pisan.
            VStack(alignment: .leading, spacing: 2) {
                Text(mood.line).font(.system(size: 16, weight: .heavy)).lineLimit(3).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.top, 14)
                HStack(alignment: .bottom, spacing: 0) {
                    weeks(22).padding(.leading, 14).padding(.bottom, 14)
                    Spacer(minLength: 0)
                    MascotImage(pose: mood.pose).frame(maxHeight: .infinity, alignment: .bottomTrailing).padding(.trailing, 8)
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .foregroundStyle(mood.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(mood.line). Racha de \(entry.data.weeks) \(entry.weeksText)")
        }
    }

    private var mood: Mood { entry.mood }

    private func weeks(_ size: CGFloat) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "flame.fill").font(.system(size: size * 0.8, weight: .bold))
            Text("\(entry.data.weeks)").font(.system(size: size, weight: .heavy)).monospacedDigit()
        }
        .lineLimit(1).fixedSize()
    }
}

/// Qué personaje sale, qué te dice y de qué color va el widget. Cambia con la hora y con lo que hayas hecho, como lo haría
/// alguien que te conoce: con tu nombre, algo útil y sin reproches.
struct Mood {
    let pose: String, line: String, background: Color, ink: Color

    static let olive = Color(red: 0.686, green: 0.745, blue: 0.471), orange = Color(red: 1.0, green: 0.62, blue: 0.28)
    static func dark(_ pose: String, _ line: String) -> Mood { Mood(pose: pose, line: line, background: Color(red: 0.12, green: 0.115, blue: 0.10), ink: W.cream) }
}

extension HabitEntry {
    private var hour: Double { let c = Calendar.current.dateComponents([.hour, .minute], from: date); return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60 }
    private var plannedToday: Bool { data.planned.contains((Calendar.current.component(.weekday, from: date) + 5) % 7) }
    private var daysAway: Int {
        guard let last = data.trained.max(), let day = Self.day(last) else { return 0 }
        return Calendar.current.dateComponents([.day], from: day, to: Calendar.current.startOfDay(for: date)).day ?? 0
    }

    var mood: Mood {
        let session = data.session ?? "tu entreno"
        // Una frase distinta cada día, la misma durante todo el día.
        func say(_ lines: [String]) -> String { lines[(Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0) % lines.count] }
        /// «Nico, hoy toca Push» o, sin nombre, «Hoy toca Push».
        func you(_ line: String) -> String {
            guard let name = data.name, !name.isEmpty, name.count <= 10 else { return line.prefix(1).uppercased() + line.dropFirst() }
            return "\(name), \(line)"
        }
        if trainedToday { return Mood(pose: say(["choca", "tortuga-salta", "choca"]), line: say([you("¡así se hace!"), "¡Hecho! Ahora, a comer bien", "Hecho por hoy. Bebe agua"]), background: Mood.olive, ink: W.ink) }
        if data.sessionsTotal == 0 { return Mood(pose: "pantera-explica", line: "Abre la app y empezamos", background: W.cream, ink: W.ink) }
        if sessionsDone >= data.sessionsTotal { return Mood(pose: "tortuga-selfie", line: say(["Semana cumplida. Qué orgullo", you("semana hecha. Disfruta"), "Semana cumplida. A descansar"]), background: W.cream, ink: W.ink) }
        guard plannedToday else {
            if daysAway >= 5 { return Mood(pose: "pantera-explica", line: say([you("¿volvemos? Con 20 minutos vale"), "Cuando quieras, te espero"]), background: W.cream, ink: W.ink) }
            return .dark("tortuga-movil", say(["Hoy descansas. Da un paseo", "Descansar también cuenta", you("hoy toca dormir bien")]))
        }
        switch hour {
        case ..<6: return .dark("tortuga-movil", "A dormir, que hoy toca \(session)")
        case ..<12: return Mood(pose: "pantera-senala", line: say([you("hoy toca \(session)"), "Prepara la bolsa: hoy, \(session)", "Buenos días. Hoy, \(session)"]), background: Mood.olive, ink: W.ink)
        case ..<18: return Mood(pose: "pantera-anima", line: say(["¡Vamos! Te espera \(session)", "Come algo y a por \(session)", you("¿vamos a por \(session)?")]), background: W.cream, ink: W.ink)
        case ..<21.5: return Mood(pose: "pantera-alto", line: say(["¿Y \(session)? Aún te da tiempo", you("un rato y lo tienes hecho"), "Eh, que hoy toca \(session)"]), background: Mood.orange, ink: W.ink)
        default: return .dark("tortuga-duda", say(["Hoy no ha podido ser. Mañana", "Descansa. Mañana lo hacemos"]))
        }
    }
}

struct MascotImage: View {
    let pose: String
    var body: some View {
        if let path = WidgetSnapshot.mascotURL(pose)?.path, let image = UIImage(contentsOfFile: path) {
            Group {
                if #available(iOS 18.0, *) { Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFit() } else { Image(uiImage: image).resizable().scaledToFit() }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        } else {
            Image(systemName: "flame.fill").resizable().scaledToFit().frame(width: 44).opacity(0.8)
        }
    }
}

struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StreakWidget", provider: HabitProvider()) { entry in
            StreakWidgetView(entry: entry)
                .containerBackground(entry.mood.background, for: .widget)
        }
        // El personaje sale del borde de abajo.
        .contentMarginsDisabled()
        .configurationDisplayName("Racha")
        .description("Tu racha, con la pantera: cambia con la hora y con lo que hayas hecho.")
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
                        Text(dish).font(.system(size: 16, weight: .bold)).foregroundStyle(W.cream).lineLimit(entry.meal == nil ? 3 : 2).minimumScaleFactor(0.8)
                        Text(numbers).font(.system(size: 13)).monospacedDigit().foregroundStyle(W.cream.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.8)
                        if let meal = entry.meal {
                            Button(intent: EatMealIntent(meal: meal.name)) {
                                Label("Ya la he comido", systemImage: "checkmark").font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                                    .foregroundStyle(W.cream).frame(maxWidth: .infinity, minHeight: 34)
                                    .background(W.cream.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain).padding(.top, 5).accessibilityLabel("Marcar \(meal.name) como comida")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            default:
                ring(12, number: 24).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title): \(dish). \(numbers)")
        .widgetURL(URL(string: "autopilot://comer"))
    }
}

/// Marca la comida sin abrir la app: el widget pasa a la siguiente y la app la recoge al abrirse.
struct EatMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Marcar comida"
    static let isDiscoverable = false
    @Parameter(title: "Comida") var meal: String

    init() {}
    init(meal: String) { self.meal = meal }

    func perform() async throws -> some IntentResult {
        var data = WidgetSnapshot.load()
        let today = WidgetSnapshot.dayKey()
        if data.mealsDay != today { data.mealsEaten = []; data.mealsTicked = []; data.mealsDay = today }
        if !(data.mealsEaten ?? []).contains(meal) {
            data.mealsEaten = (data.mealsEaten ?? []) + [meal]
            data.mealsTicked = (data.mealsTicked ?? []) + [meal]
        }
        data.save()
        return .result()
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

// MARK: - Dinero (solo admin)

struct MoneyEntry: TimelineEntry { let date: Date; let money: MoneySnapshot? }

struct MoneyProvider: TimelineProvider {
    func placeholder(in context: Context) -> MoneyEntry { MoneyEntry(date: Date(), money: MoneySnapshot()) }
    func getSnapshot(in context: Context, completion: @escaping (MoneyEntry) -> Void) { completion(MoneyEntry(date: Date(), money: .load())) }
    // Cambia cuando la app deja cifras nuevas.
    func getTimeline(in context: Context, completion: @escaping (Timeline<MoneyEntry>) -> Void) { completion(Timeline(entries: [MoneyEntry(date: Date(), money: .load())], policy: .never)) }
}

struct MoneyWidgetView: View {
    let entry: MoneyEntry
    @Environment(\.widgetFamily) private var family

    private func euro(_ value: Double, digits: Int = 2) -> String {
        (abs(value) < 0.005 ? 0 : value).formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "es_ES"))) + " €"
    }

    var body: some View {
        if let money = entry.money {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Te quedan al mes").font(.system(size: 13, weight: .semibold)).foregroundStyle(W.cream.opacity(0.7)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(euro(money.net, digits: abs(money.net) >= 1000 ? 0 : 2)).font(.system(size: 30, weight: .bold)).monospacedDigit().foregroundStyle(W.cream).lineLimit(1).minimumScaleFactor(0.5)
                    Spacer(minLength: 0)
                    Text("\(money.payers) de pago").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(red: 0.686, green: 0.745, blue: 0.471))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if family == .systemMedium {
                    VStack(spacing: 8) {
                        row("Pagan", money.gross); row("IVA", -money.vat); row("Apple", -money.apple); row("Gastos", -money.costs)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .combine)
            .widgetURL(URL(string: "autopilot://dinero"))
        } else {
            Text("Abre Autopilot con tu cuenta de administrador").font(.system(size: 13, weight: .semibold)).foregroundStyle(W.cream)
        }
    }

    private func row(_ label: String, _ value: Double) -> some View {
        HStack(spacing: 6) {
            Text(label).foregroundStyle(W.cream.opacity(0.7))
            Spacer(minLength: 0)
            Text(euro(value)).fontWeight(.semibold).monospacedDigit().foregroundStyle(W.cream)
        }
        .font(.system(size: 13)).lineLimit(1).minimumScaleFactor(0.7)
    }
}

struct MoneyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MoneyWidget", provider: MoneyProvider()) { entry in
            MoneyWidgetView(entry: entry).containerBackground(W.carbon, for: .widget)
        }
        .configurationDisplayName("Dinero")
        .description("Lo que te queda cada mes, con el IVA, Apple y tus gastos ya restados.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
