import SwiftUI
import UserNotifications
#if os(iOS)
import UIKit
import WidgetKit
#else
import AppKit
#endif

// Piezas del hábito: próxima cita, reto, resumen semanal, niveles, logros y amigos. Las reglas viven en
// `Core/Habit.swift`; en la web son `src/app/components/habit/*`.

// MARK: - Próxima cita

enum NextSession {
    private static func key(_ userId: String) -> String { "next-session.\(userId)" }

    static func save(_ date: Date, userId: String) { UserDefaults.standard.set(date, forKey: key(userId)) }
    static func clear(userId: String) { UserDefaults.standard.removeObject(forKey: key(userId)) }

    /// La cita, si aún no ha pasado su día.
    static func load(userId: String) -> Date? {
        guard let date = UserDefaults.standard.object(forKey: key(userId)) as? Date,
              date >= Calendar.current.startOfDay(for: Date()) else { return nil }
        return date
    }

    /// «Mañana, 18:00» o «Jueves 31, 18:00».
    static func text(_ date: Date) -> String {
        let es = Locale(identifier: "es_ES")
        let time = date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(es))
        return "\(dayText(date)), \(time)"
    }

    static func dayText(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "Hoy" }
        if Calendar.current.isDateInTomorrow(date) { return "Mañana" }
        let es = Locale(identifier: "es_ES")
        let name = date.formatted(.dateTime.weekday(.wide).locale(es))
        return "\(name.prefix(1).uppercased())\(name.dropFirst()) \(Calendar.current.component(.day, from: date))"
    }
}

/// «¿Cuándo vuelves?» al terminar: un toque en el día deja la cita puesta y, en el iPhone, su aviso.
struct NextSessionPicker: View {
    let userId: String
    @State private var selected: Date?
    @State private var time = Date()
    @State private var note: String?

    private var days: [Date] {
        let today = Calendar.current.startOfDay(for: Date())
        return (1...5).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("¿Cuándo vuelves?").font(.apHeadline).accessibilityAddTraits(.isHeader)
                Spacer()
                DatePicker("Hora", selection: $time, displayedComponents: .hourAndMinute).labelsHidden().tint(Palette.gold)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(days, id: \.self) { day in
                        let on = selected == day
                        Button { selected = day; commit() } label: {
                            Text(NextSession.dayText(day)).font(.apSubhead.weight(.semibold)).lineLimit(1)
                                .foregroundStyle(on ? Palette.onGold : Palette.foreground)
                                .padding(.horizontal, 16).frame(minHeight: 44)
                                .background(on ? Palette.gold : Palette.secondary, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            if let note { Text(note).font(.apFootnote).foregroundStyle(Palette.muted) }
        }
        .padding(16)
        .surface(Radius.card)
        .onAppear {
            let minutes = HabitReminders.usualStart
            time = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        }
        .onChange(of: time) { _, _ in if selected != nil { commit() } }
    }

    private func commit() {
        guard let selected else { return }
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        guard let date = Calendar.current.date(bySettingHour: c.hour ?? 18, minute: c.minute ?? 0, second: 0, of: selected) else { return }
        Haptics.selection()
        NextSession.save(date, userId: userId)
        note = "\(NextSession.text(date)). Apuntado."
        Task {
            if await HabitReminders.scheduleAppointment(date) { note = "\(NextSession.text(date)). Te avisamos media hora antes." }
        }
    }
}

/// La cita puesta, en Hoy.
struct NextSessionRow: View {
    let date: Date
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.gold).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Próximo entreno").font(.apFootnote).foregroundStyle(Palette.muted)
                Text(NextSession.text(date)).font(.apBody.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button("Quitar") { Haptics.selection(); onCancel() }
                .font(.apSubhead).foregroundStyle(Palette.muted).buttonStyle(.plain)
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .surface(Radius.card)
    }
}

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

// MARK: - Progreso: resumen, niveles, logros y amigos

struct HabitProgress {
    struct ExerciseLevel: Identifiable { let id: String; let level: HabitRules.Level }
    var recap: HabitRules.Recap?
    var levels: [ExerciseLevel] = []
    var unlocked: [HabitRules.Achievement] = []
    var stats = HabitRules.Stats()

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
        return HabitProgress(recap: HabitRules.recap(entries), levels: levels.prefix(5).map(\.item), unlocked: HabitRules.unlocked(stats), stats: stats)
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

struct HabitProgressSection: View {
    let history: [String: [ExerciseEntry]]
    let userId: String?
    @State private var data: HabitProgress?
    @State private var celebrating: HabitRules.Achievement?
    @State private var panel: Panel?
    /// El servidor ya tiene la función de amigos: sin ella no se enseña la fila.
    @State private var friendsReady = false

    private enum Panel: String, Identifiable {
        case week = "Tu semana", levels = "Niveles de fuerza", achievements = "Logros", friends = "Amigos"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .week: "calendar"
            case .levels: "chart.line.uptrend.xyaxis"
            case .achievements: "medal"
            case .friends: "person.2"
            }
        }
    }

    /// Una fila por cosa; el detalle, en su hoja.
    var body: some View {
        VStack(spacing: 0) {
            if let data {
                if let recap = data.recap {
                    row(.week, recap.volumeKg > 0 ? "\(NumberText.grouped(recap.volumeKg)) kg" : "\(recap.sessions) \(recap.sessions == 1 ? "entreno" : "entrenos")")
                }
                if let top = data.levels.map(\.level).max(by: { $0.index < $1.index }) { row(.levels, top.name) }
                row(.achievements, "\(data.unlocked.count) de \(HabitRules.achievements.count)")
                if friendsReady { row(.friends, "") }
            }
        }
        .padding(.horizontal, 16)
        .surface(Radius.card)
        .task {
            let code: String? = try? await Backend.client.rpc("get_friend_code").execute().value
            friendsReady = code != nil
        }
        .task(id: history) {
            let source = history
            let built = await Task.detached(priority: .utility) { HabitProgress.build(history: source) }.value
            guard !Task.isCancelled else { return }
            data = built
            if let userId, !source.isEmpty { celebrating = AchievementStore.takeNew(built.unlocked, userId: userId).last }
        }
        .sheet(item: $celebrating) { AchievementSheet(achievement: $0) }
        .sheet(item: $panel) { item in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let data {
                            switch item {
                            case .week: if let recap = data.recap { WeeklyRecapCard(recap: recap) }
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
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { panel = nil }.foregroundStyle(Palette.gold) } }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private func row(_ item: Panel, _ value: String) -> some View {
        Button { Haptics.selection(); panel = item } label: {
            HStack(spacing: 12) {
                Image(systemName: item.symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(Palette.muted).frame(width: 24)
                    .accessibilityHidden(true)
                Text(item.rawValue).font(.apBody).foregroundStyle(Palette.foreground)
                Spacer(minLength: 8)
                Text(value).font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func levels(_ items: [HabitProgress.ExerciseLevel]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 0) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.id).font(.apBody.weight(.semibold)).lineLimit(1)
                            Spacer()
                            Text(item.level.name).font(.apSubhead.weight(.bold)).foregroundStyle(Palette.gold)
                        }
                        ProgressView(value: item.level.progress).tint(Palette.gold).accessibilityHidden(true)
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
                    Circle().fill(LinearGradient(colors: [Color(red: 0.91, green: 0.79, blue: 0.51), Palette.brandGold, Color(red: 0.55, green: 0.42, blue: 0.19)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    Circle().stroke(.black.opacity(0.22), lineWidth: side * 0.02).padding(side * 0.09)
                } else {
                    Circle().fill(Palette.secondary)
                    Circle().stroke(Palette.foreground.opacity(0.1), lineWidth: side * 0.045).padding(side * 0.0225)
                    Circle().trim(from: 0, to: progress).stroke(Palette.gold, style: StrokeStyle(lineWidth: side * 0.045, lineCap: .round))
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
        .padding(20)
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
        let card = VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                AppIconMark(size: 28)
                Text("Autopilot").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
            }
            Spacer()
            RecapFigures(title: title, recap: recap, gain: gain, muscles: muscles)
            Spacer()
            Text("autopilotplan.com").font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.6))
        }
        .padding(36).padding(.vertical, 40)
        .frame(width: 360, height: 640, alignment: .leading)
        .background(Color.black)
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
struct FriendsSection: View {
    struct Friend: Decodable, Identifiable {
        let friend_id: UUID; let name: String; let trained_this_week: Bool; let shared_weeks: Int
        var id: UUID { friend_id }
    }
    @State private var code: String?
    @State private var friends: [Friend] = []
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
                ForEach(friends) { friend in
                    HStack(spacing: 12) {
                        Image(systemName: friend.trained_this_week ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(friend.trained_this_week ? Palette.gold : Palette.muted).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(friend.name).font(.apBody.weight(.semibold)).lineLimit(1)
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
                }
                if friends.isEmpty {
                    Text("Comparte tu código. Solo veréis si el otro ha entrenado esta semana y vuestra racha juntos.")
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
        } catch { message = "No se pudo quitar. Inténtalo de nuevo." }
    }
}

// MARK: - Widget

/// Deja en el App Group lo que pinta el widget de racha (`AutopilotWidgets/StreakWidget.swift`).
enum HabitWidget {
    static func save(streak: StreakInfo, session: String?, appointment: Date?) {
        #if os(iOS)
        guard let shared = UserDefaults(suiteName: WorkoutActivityThumbnail.appGroupID) else { return }
        shared.set(streak.weeks, forKey: "widget.streak")
        shared.set(streak.trainedThisWeek ? HabitRules.ymd(HabitRules.monday(Date())) : nil, forKey: "widget.trainedWeek")
        shared.set(session, forKey: "widget.session")
        shared.set(appointment, forKey: "widget.appointment")
        WidgetCenter.shared.reloadTimelines(ofKind: "StreakWidget")
        #endif
    }

    static func clear() { save(streak: StreakInfo(), session: nil, appointment: nil) }
}
