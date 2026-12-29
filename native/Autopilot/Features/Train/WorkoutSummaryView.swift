import SwiftUI
import CoreText
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Resumen final calcado de `WorkoutSummary.tsx`: «Listo» arriba, páginas que se deslizan
/// (Resumen, Músculos y Comparar) con sus puntos y «Compartir» dorado abajo. Solo se celebran las
/// mejoras: con menos volumen que la última vez, la cifra de hoy habla sola (nada de «−832 kg»).
struct WorkoutSummaryView: View {
    @ObservedObject var workout: ActiveWorkout
    let rpe: Int?
    var onDone: () -> Void
    /// Entreno vacío: «Guardar como rutina» guarda lo hecho en «Mis rutinas» (nil en una sesión del plan).
    var onSaveRoutine: ((String, [GymExercise]) async -> TrainingRepo.RoutineCommit)? = nil
    /// Ya hay siete sesiones en el plan: «Guardar como rutina» lo explica.
    var routineLimitReached = false
    /// Un paso por pantalla: resultado, racha y compartir. El recorrido entra directo a las tarjetas.
    private let steps: Bool
    @State private var step = 0
    @State private var page = 0
    /// Las tarjetas del entreno, fijadas al terminar: es lo único que se ve (como Hevy).
    @State private var cardPack: CardPack?
    private struct CardPack { let cards: [WorkoutCard] }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// El confeti solo se lanza una vez por resumen (y nunca con «Reducir movimiento»).
    @State private var confettiDone = false
    /// Racha leída del StreakStore: disponible aunque Progreso no haya cargado todavía.
    @EnvironmentObject private var session: SessionModel
    private var streakWeeks: Int {
        session.userIdString.map { StreakStore.load(userId: $0) } ?? 0
    }

    init(workout: ActiveWorkout, rpe: Int?, onSaveRoutine: ((String, [GymExercise]) async -> TrainingRepo.RoutineCommit)? = nil,
         routineLimitReached: Bool = false, steps: Bool = true, onDone: @escaping () -> Void) {
        self.workout = workout
        self.rpe = rpe
        self.onDone = onDone
        self.onSaveRoutine = onSaveRoutine
        self.routineLimitReached = routineLimitReached
        self.steps = steps
        #if DEBUG
        // Solo para capturas de QA: `-summaryPage=2` abre esa página del resumen.
        if let arg = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("-summaryPage=") }),
           let n = Int(arg.dropFirst("-summaryPage=".count)) {
            _page = State(initialValue: min(max(n, 0), 2))
        }
        #endif
    }

    enum Trend { case up, same, down, new }
    struct Item { let name: String; let change: String; let today: String; let trend: Trend; let proposal: String }
    private enum Page: Hashable { case summary, muscles, compare }

    // MARK: Datos

    private var title: (String, String) {
        let parts = workout.draft.day.title.components(separatedBy: " · ")
        return (workout.draft.day.sessionName, parts.dropFirst().joined(separator: " · "))
    }
    /// «18 de noviembre», como la web.
    private var dateLabel: String { Date().formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_ES"))) }
    private var volume: Double { workout.volumeKg }
    private var hasVolume: Bool { volume > 0 }
    private var previousVolume: Double {
        func kg(_ text: String) -> Double { Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        return workout.previous.values.joined().filter { $0.done && $0.isWarmup != true }
            .reduce(0) { total, set in
                total + Double(set.reps) * kg(set.weight)
                    + (set.drops ?? []).reduce(0) { $0 + Double($1.reps) * kg($1.weight) }
            }
    }
    /// Solo lo que sube: si hoy hay menos volumen, no se resta nada.
    private var gain: Double { previousVolume > 0 && hasVolume ? volume - previousVolume : 0 }
    /// Ejercicios con todas sus series hechas, como `completedExercises` en la web.
    private var completedExercises: Int {
        workout.exercises.filter { ex in
            let sets = workout.draft.logs[ex.name] ?? []
            return !sets.isEmpty && sets.allSatisfy(\.done)
        }.count
    }
    /// Ejercicios con alguna serie hecha: los que cuentan las tarjetas (parar a medias no es «0 ejercicios»).
    private var startedExercises: Int {
        workout.exercises.filter { ex in (workout.draft.logs[ex.name] ?? []).contains(where: \.done) }.count
    }
    /// Series por músculo (sinergistas a la mitad), como `addExerciseLoad` en la web.
    private var muscleCounts: [String: Double] {
        var counts: [String: Double] = [:]
        for ex in workout.exercises {
            let n = Double((workout.draft.logs[ex.name] ?? []).filter { $0.done && $0.isWarmup != true }.count)
            guard n > 0 else { continue }
            let m = musclesForExercise(name: workout.swaps[ex.name] ?? ex.name, muscleGroup: ex.muscle_group)
            for p in m.primary { counts[p, default: 0] += n }
            for s in m.synergists { counts[s, default: 0] += n * 0.5 }
        }
        return counts
    }
    private var muscles: [String] { muscleCounts.sorted { $0.value > $1.value }.map(\.key) }
    /// «Pecho, hombros y tríceps»: los tres con más series (`muscleLine` en la web).
    private var muscleLine: String {
        let top = muscles.prefix(3).enumerated().map { $0.offset == 0 ? $0.element : $0.element.lowercased() }
        guard let last = top.last else { return "" }
        return top.count > 1 ? "\(top.dropLast().joined(separator: ", ")) y \(last)" : last
    }
    private func fmt(_ n: Double) -> String { NumberText.decimal(n, digits: n.rounded() == n ? 0 : 1) }

    /// «48 min» o «1:05 h», como `durationParts` en la web.
    private var durationParts: (value: String, unit: String)? {
        guard workout.finishedAt != nil else { return nil }
        let minutes = max(1, Int((workout.duration / 60).rounded()))
        return minutes < 60 ? ("\(minutes)", "min") : ("\(minutes / 60):\(String(format: "%02d", minutes % 60))", "h")
    }

    /// `buildWorkoutReview` de la web, con la cifra de hoy para lo que no mejora.
    private var review: [Item] {
        workout.exercises.compactMap { ex in
            func valid(_ s: [SetLog]) -> [SetLog] { s.filter { $0.done && $0.isWarmup != true && $0.reps > 0 } }
            func w(_ s: SetLog) -> Double? { let t = s.weight.trimmingCharacters(in: .whitespaces); return t.isEmpty ? nil : Double(t.replacingOccurrences(of: ",", with: ".")) }
            let now = valid(workout.draft.logs[ex.name] ?? [])
            guard !now.isEmpty else { return nil }
            let before = valid(workout.previous[ex.name] ?? [])
            let weighted = { (s: [SetLog]) in !s.isEmpty && s.allSatisfy { w($0) != nil } }
            let top = { (s: [SetLog]) in s.map { w($0) ?? 0 }.max() ?? 0 }
            let vol = { (s: [SetLog]) in s.reduce(0.0) { $0 + (w($1) ?? 0) * Double($1.reps) } }
            let reps = { (s: [SetLog]) in s.reduce(0) { $0 + $1.reps } }
            var delta: Double? = nil
            var change = "Nuevo"
            func sign(_ d: Double) -> String { d > 0 ? "+" : d < 0 ? "−" : "" }
            if before.isEmpty {
            } else if !weighted(now) || !weighted(before) {
                let d = Double(reps(now) - reps(before)); delta = d; change = "\(sign(d))\(Int(abs(d))) reps"
            } else if top(now) != top(before) {
                let d = top(now) - top(before); delta = d; change = "\(sign(d))\(fmt(abs(d))) kg"
            } else if now.count == before.count && zip(now, before).allSatisfy({ w($0) == w($1) }) {
                let d = Double(reps(now) - reps(before)); delta = d; change = "\(sign(d))\(Int(abs(d))) reps"
            } else {
                let d = vol(now) - vol(before); delta = d
                let pct = vol(before) > 0 ? Int((d / vol(before) * 100).rounded()) : 0
                change = "\(d > 0 ? "+" : "−")\(pct == 0 ? "\(fmt(abs(d))) kg" : "\(abs(pct)) %")"
            }
            let proposal = (rpe ?? 0) >= 9 ? "Revisar esfuerzo y recuperación antes de aumentar la carga."
                : (delta ?? 0) < 0 ? "Mantén la carga y cuida descanso y técnica: la próxima sesión es para subir."
                : (delta ?? 0) > 0 ? "Si la técnica fue sólida, sube un poco la carga en la próxima sesión."
                : "Mantener el plan como referencia y reunir otra sesión comparable."
            let trend: Trend = delta == nil ? .new : delta! > 0 ? .up : delta! < 0 ? .down : .same
            let today = weighted(now) && top(now) > 0 ? "\(fmt(top(now))) kg" : "\(reps(now)) reps"
            return Item(name: workout.swaps[ex.name] ?? ex.name, change: trend == .same ? "=" : change, today: today, trend: trend, proposal: proposal)
        }
    }

    /// Etiqueta de «Frente a la última vez»: las mejoras en dorado; lo demás, la cifra de hoy en gris
    /// (`compareTag` en la web).
    static func compareTag(_ item: Item) -> (text: String, highlight: Bool) {
        switch item.trend {
        case .up: return (item.change, true)
        case .new: return ("Nuevo", false)
        default: return (item.today, false)
        }
    }

    private var pages: [Page] { muscles.isEmpty ? [.summary, .compare] : [.summary, .muscles, .compare] }
    private var currentPage: Page { pages[min(page, pages.count - 1)] }

    var body: some View {
        Group {
            if steps, step < 2 { finishSteps } else { shareStep }
        }
        .background(Palette.background.ignoresSafeArea())
        .overlay(alignment: .top) {
            if !workout.records.isEmpty && !confettiDone {
                CelebrationConfetti()
                    .onAppear {
                        Haptics.success()
                        Task {
                            try? await Task.sleep(for: .seconds(3.2))
                            confettiDone = true
                        }
                    }
            }
        }
        .task { if cardPack == nil { cardPack = CardPack(cards: cards) } }
        .onChange(of: workout.records) { cardPack = CardPack(cards: cards) }
    }

    /// Al terminar, un paso por pantalla y un solo botón (como la web).
    private var finishSteps: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in Capsule().fill(i <= step ? Palette.brandGold : Palette.secondary).frame(height: 4) }
            }
            .padding(.top, 28)
            .accessibilityElement().accessibilityLabel("Paso \(step + 1) de 3")
            GeometryReader { geo in
                ScrollView {
                    Group { if step == 0 { resultStep } else { FinishStreak(userId: session.userIdString) } }
                        .frame(maxWidth: .infinity, minHeight: geo.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .id(step)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            Button("Continuar") {
                Haptics.tap()
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { step += 1 }
            }
            .buttonStyle(PillButtonStyle(kind: .primary, height: 54))
            .keyboardShortcut(.defaultAction)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: 560).frame(maxWidth: .infinity)
    }

    /// La figura, el nombre, tres cifras y los récords si los hay.
    private var resultStep: some View {
        VStack(spacing: 0) {
            SessionFigure(exercises: workout.exercises.map(\.name), mono: true).frame(width: 176, height: 176)
            Text(title.0).font(.apLargeTitle).multilineTextAlignment(.center).padding(.top, 20).accessibilityAddTraits(.isHeader)
            Text("Completado").font(.apBody).foregroundStyle(Palette.muted).padding(.top, 4)
            HStack(spacing: 12) {
                if let time = durationParts { finishFigure(time.value, time.unit == "min" ? "minutos" : "horas") }
                if hasVolume { finishFigure(NumberText.grouped(volume), "kg") }
                finishFigure(NumberText.integer(workout.doneSets), workout.doneSets == 1 ? "serie" : "series")
            }
            .padding(.top, 28)
            if !workout.records.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(workout.records.prefix(3).enumerated()), id: \.offset) { _, name in
                        Rectangle().fill(Palette.separator).frame(height: 0.5)
                        recordRow(name)
                    }
                }
                .padding(.top, 28)
            }
            if workout.savedOffline {
                Label("Guardado en este iPhone. Se subirá solo cuando vuelva la conexión.", systemImage: "icloud.and.arrow.up")
                    .font(.apFootnote).foregroundStyle(Palette.muted).padding(.top, 20)
            }
        }
        .foregroundStyle(Palette.foreground)
        .padding(.vertical, 20)
    }

    private func recordRow(_ name: String) -> some View {
        HStack(spacing: 12) {
            Text(name).font(.apCallout).rowLine().frame(maxWidth: .infinity, alignment: .leading)
            Text("Récord").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.onGold)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(Palette.brandGold, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            if bestWeight(workout.draft.logs[name]) > 0 {
                Text("\(fmt(bestWeight(workout.draft.logs[name]))) kg").font(.apCallout.weight(.semibold).monospacedDigit()).fixedSize()
            }
        }
        .frame(minHeight: 46)
        .accessibilityElement(children: .combine)
    }

    private func finishFigure(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.apTitle1.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var shareStep: some View {
        VStack(spacing: 0) {
            HStack {
                saveRoutine
                Spacer()
                Button { Haptics.success(); onDone() } label: {
                    Text("Listo").font(.apHeadline).foregroundStyle(Palette.gold).frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 12)
            if let inlinePack = cardPack {
                WorkoutCardsView(cards: inlinePack.cards)
            } else {
                Spacer()
                BrandLoader()
                Spacer()
            }
        }
    }

    // MARK: Páginas

    @ViewBuilder private var pager: some View {
        #if os(iOS)
        TabView(selection: $page) {
            ForEach(Array(pages.enumerated()), id: \.offset) { i, p in
                ScrollView { pageBody(p).padding(.horizontal, 20).padding(.bottom, 8) }
                    .scrollIndicators(.hidden)
                    .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        dots
        #else
        // En el Mac las tres páginas, una debajo de otra; «Compartir» usa la del resumen.
        ScrollView {
            VStack(alignment: .leading, spacing: 28) { ForEach(pages, id: \.self) { pageBody($0) } }
                .padding(.horizontal, 24).padding(.bottom, 16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
        }
        #endif
    }

    @ViewBuilder private func pageBody(_ p: Page) -> some View {
        switch p {
        case .summary: summaryPage
        case .muscles: musclesPage
        case .compare: comparePage
        }
    }

    private func hairline() -> some View { Rectangle().fill(Palette.separator).frame(height: 1) }

    /// La misma tarjeta que la historia que se comparte (como `WorkoutSummary.tsx`): la foto del entreno a
    /// sangre con degradado a negro, la marca arriba y la cifra protagonista centrada.
    private var summaryHero: some View {
        heroCard(focus: UnitPoint(x: 0.5, y: 0.3), kicker: "Completado · \(dateLabel)", title: title.0, detail: title.1,
                 label: hasVolume ? "Volumen total" : "Series completadas",
                 value: hasVolume ? NumberText.grouped(volume) : NumberText.integer(workout.doneSets),
                 unit: hasVolume ? "kg" : (workout.doneSets == 1 ? "serie" : "series"),
                 note: gain > 0 ? "+\(NumberText.grouped(gain)) kg más que la última vez" : nil)
    }

    /// Las tres páginas abren con la misma tarjeta (como `WorkoutSummary.tsx`): la foto del entreno a sangre
    /// con degradado a negro, la marca arriba y una cifra protagonista. Cambia el encuadre y el contenido.
    private func heroCard(focus: UnitPoint, kicker: String, title: String, detail: String = "",
                          label: String, value: String, unit: String, note: String?) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)
        return VStack(spacing: 0) {
            Spacer(minLength: 56)
            Text(kicker).font(.apFootnote.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
            Text(title).font(.system(size: 30, weight: .semibold)).foregroundStyle(.white)
                .lineLimit(2).minimumScaleFactor(0.6).multilineTextAlignment(.center).padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            if !detail.isEmpty {
                Text(detail).font(.apSubhead).foregroundStyle(.white.opacity(0.7)).lineLimit(1).padding(.top, 2)
            }
            Text(label).font(.apFootnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.7)).padding(.top, 22)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(value).font(.figure(size: 76)).foregroundStyle(.white)
                Text(unit).font(.figure(size: 22)).foregroundStyle(.white.opacity(0.7))
            }
            .lineLimit(1).minimumScaleFactor(0.5).padding(.top, 2)
            if let note {
                Text(note).font(.apSubhead.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Palette.gold).padding(.top, 6)
            }
        }
        .padding(.horizontal, 20).padding(.bottom, 26)
        .frame(maxWidth: .infinity, minHeight: 380)
        .background {
            ZStack {
                Palette.card
                if let url = sharePhotoURL() {
                    GeometryReader { geo in
                        CachedAsyncImage(url: url, maxSide: MediaSizing.hero) { $0.resizable().scaledToFill() } placeholder: { Palette.card }
                            .frame(width: geo.size.width, height: geo.size.height, alignment: Alignment(horizontal: focus.x < 0.4 ? .leading : focus.x > 0.6 ? .trailing : .center, vertical: .center))
                            .clipped()
                    }
                }
                LinearGradient(stops: [.init(color: .black.opacity(0.15), location: 0), .init(color: .black.opacity(0.7), location: 0.55),
                                       .init(color: .black.opacity(0.94), location: 1)], startPoint: .top, endPoint: .bottom)
                // Velo corto arriba: el logo se lee sobre cualquier foto.
                LinearGradient(stops: [.init(color: .black.opacity(0.5), location: 0), .init(color: .clear, location: 0.25)],
                               startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Palette.brandGold.opacity(0.22), .clear], center: .bottom, startRadius: 0, endRadius: 220)
            }
        }
        .overlay(alignment: .top) {
            HStack(spacing: 8) {
                AppIconMark(size: 24)
                Text("Autopilot").font(.system(size: 16, weight: .semibold)).tracking(-0.3).foregroundStyle(.white)
            }
            .padding(.top, 20).accessibilityHidden(true)
        }
        .clipShape(shape)
        .accessibilityElement(children: .combine)
    }


    // Rediseño 12-2026: la voz de Hoy (antetítulo, titular condensado, cifras grandes y filos)
    // con profundidad: un halo dorado arriba, una cifra protagonista y todo lo demás supeditado.
    private var summaryPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            summaryHero
            if workout.savedOffline {
                // Sin conexión al terminar: nada se ha perdido y no hay que hacer nada.
                Label("Guardado en este iPhone. Se subirá solo cuando vuelva la conexión.", systemImage: "icloud.and.arrow.up")
                    .font(.apFootnote).foregroundStyle(Palette.muted)
                    .padding(.top, 14)
                    .accessibilityElement(children: .combine)
            }
            statsGrid.padding(.top, 28)

            if !workout.records.isEmpty { recordsBlock.padding(.top, 28) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }

    private var recordsBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(workout.records.count == 1 ? "Nuevo récord personal" : "\(workout.records.count) récords personales")
                .font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.gold)
                .padding(.bottom, 8)
            ForEach(Array(workout.records.enumerated()), id: \.offset) { _, name in
                let now = bestWeight(workout.draft.logs[name])
                let before = bestWeight(workout.previous[name])
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(name).font(.apBody.weight(.semibold)).rowLine()
                    Spacer(minLength: 8)
                    if now > 0, before > 0, now > before {
                        Text("+\(fmt(now - before))").font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                    if now > 0 { Text("\(fmt(now)) kg").font(.figure(size: 22)).monospacedDigit().foregroundStyle(Palette.foreground) }
                }
                .frame(minHeight: 50)
                .overlay(alignment: .top) { hairline() }
            }
        }
    }

    private func bestWeight(_ sets: [SetLog]?) -> Double {
        (sets ?? []).filter { $0.done && $0.isWarmup != true }
            .compactMap { Double($0.weight.replacingOccurrences(of: ",", with: ".")) }.max() ?? 0
    }

    private var stats: [(label: String, value: String, unit: String?)] {
        var out: [(label: String, value: String, unit: String?)] = [
            ("Series", NumberText.grouped(Double(workout.doneSets)), nil),
            ("Ejercicios", "\(completedExercises)", "/\(workout.exercises.count)"),
        ]
        if let d = durationParts { out.append(("Duración", d.value, d.unit)) }
        if let rpe { out.append(("Esfuerzo", "\(rpe)", "/10")) }
        return out
    }

    /// Las cifras en una sola tarjeta, de dos en dos, como el resumen de un entreno en Fitness.
    private var statsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 18) {
            ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.label).font(.apSubhead).foregroundStyle(Palette.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(stat.value).font(.figure(size: 30)).monospacedDigit()
                        if let unit = stat.unit { Text(unit).font(.apSubhead).foregroundStyle(Palette.muted) }
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
    }

    /// Músculos como barras de series (sin siluetas): el más trabajado manda la escala.
    private var musclesPage: some View {
        let counts = muscleCounts
        let top = max(counts.values.max() ?? 1, 1)
        let total = muscles.reduce(0.0) { $0 + (counts[$1] ?? 0) }
        let order = muscles.sorted { (counts[$0] ?? 0) > (counts[$1] ?? 0) }
        return VStack(alignment: .leading, spacing: 0) {
            heroCard(focus: UnitPoint(x: 0.3, y: 0.25), kicker: "Músculos trabajados", title: muscleLine.isEmpty ? "Sesión" : muscleLine,
                     label: "Series efectivas", value: fmt(total), unit: total == 1 ? "serie" : "series",
                     note: order.first.map { "Más trabajado: \($0)" })
                .padding(.bottom, 28)
            ForEach(order, id: \.self) { m in
                let v = counts[m] ?? 0
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(m).font(.apBody.weight(.semibold))
                        Spacer()
                        Text(fmt(v)).font(.figure(size: 20)).monospacedDigit().foregroundStyle(v >= 3 ? Palette.gold : Palette.muted)
                        Text(v == 1 ? "serie" : "series").font(.apFootnote).foregroundStyle(Palette.muted)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Palette.secondary)
                            Rectangle().fill(v >= 3 ? Palette.brandGold : Palette.brandGold.opacity(0.45))
                                .frame(width: geo.size.width * v / top)
                        }
                    }
                    .frame(height: 4)
                }
                .padding(.vertical, 12)
                .overlay(alignment: .top) { hairline() }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 4)
    }

    private var comparePage: some View {
        let items = Array(review.prefix(6))
        let improved = review.filter { Self.compareTag($0).highlight }.count
        return VStack(alignment: .leading, spacing: 0) {
            heroCard(focus: UnitPoint(x: 0.7, y: 0.3), kicker: "Frente a la última vez", title: "Comparativa",
                     label: review.isEmpty ? "Ejercicios de referencia" : "Ejercicios que mejoran",
                     value: review.isEmpty ? "\(completedExercises)" : "\(improved)",
                     unit: review.isEmpty ? (completedExercises == 1 ? "ejercicio" : "ejercicios") : "/\(review.count)",
                     note: gain > 0 ? "+\(NumberText.grouped(gain)) kg de volumen" : nil)
                .padding(.bottom, 28)
            if items.isEmpty {
                Text("Esta sesión será tu referencia para la próxima.")
                    .font(.apSubhead).foregroundStyle(Palette.muted)
            } else {
                ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                    let tag = Self.compareTag(it)
                    HStack(spacing: 12) {
                        Text(it.name).font(.apBody.weight(.semibold)).rowLine().frame(maxWidth: .infinity, alignment: .leading)
                        // La mejora no depende solo del dorado: lleva su flecha (Diferenciar sin color).
                        HStack(spacing: 4) {
                            if tag.highlight { Image(systemName: "arrow.up.right").font(.caption2.weight(.bold)) }
                            Text(tag.text)
                        }
                        .font(.apFootnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(tag.highlight ? Palette.gold : Palette.muted)
                        .fixedSize()
                    }
                    .frame(minHeight: 50)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(tag.highlight ? "Mejora" : "")
                    .overlay(alignment: .top) { hairline() }
                }
            }
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Próxima sesión").font(.apFootnote.weight(.semibold))
                        .foregroundStyle(Palette.muted)
                    Text(items.first?.proposal ?? "Mantén tu plan como referencia para la próxima sesión.")
                        .font(.apBody).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 28)
        }
        .padding(.top, 4)
    }

    // MARK: Guardar como rutina, puntos y compartir

    /// Entreno vacío terminado: lo hecho (ejercicios con series hechas) se guarda como rutina.
    @ViewBuilder private var saveRoutine: some View {
        let performed = CustomRoutines.fromWorkout(workout.exercises, logs: workout.draft.logs)
        if let onSaveRoutine, !performed.isEmpty {
            SaveRoutineButton(exercises: performed,
                              suggestedName: SessionIdentity.suggestedName(DayPlan(day: "", type: "gimnasio", exercises: performed)),
                              limitReached: routineLimitReached, onSave: onSaveRoutine)
        }
    }

    private var dots: some View {
        HStack(spacing: 0) {
            ForEach(pages.indices, id: \.self) { i in
                Button { Haptics.selection(); withAnimation(reduceMotion ? nil : .snappy) { page = i } } label: {
                    Rectangle()
                        .fill(i == page ? Palette.brandGold : Palette.foreground.opacity(0.25))
                        .frame(width: i == page ? 20 : 8, height: 2)
                        .frame(width: 28, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Página \(page + 1) de \(pages.count)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: page = min(page + 1, pages.count - 1)
            case .decrement: page = max(page - 1, 0)
            default: break
            }
        }
    }

    /// Foto real para la historia: la del primer ejercicio hecho (sin cambiar) que tenga foto, a
    /// 1000 px (`MediaSizing.hero`). Igual que `sharePhoto` en la web (WorkoutTracker.tsx).
    private func sharePhotoURL() -> URL? {
        let loops = ExerciseLoops.shared
        for ex in workout.exercises where workout.swaps[ex.name] == nil {
            guard (workout.draft.logs[ex.name] ?? []).contains(where: { $0.done && $0.isWarmup != true }),
                  let url = (loops.images[ex.name] ?? ex.image_url).flatMap(URL.init(string:)) else { continue }
            return url
        }
        return nil
    }

    /// Un póster por idea: resumen, récord, músculos, con qué se compara lo levantado y ejercicios.
    /// Los mismos, en el mismo orden, que `workoutCards` en la web.
    private var cards: [WorkoutCard] {
        let name = title.0.isEmpty ? "Entreno" : title.0
        let lines: [WorkoutCard.Line] = workout.exercises.compactMap { ex in
            let sets = (workout.draft.logs[ex.name] ?? []).filter { $0.done && $0.isWarmup != true }
            guard !sets.isEmpty else { return nil }
            let kg = bestWeight(sets)
            return .init(text: workout.swaps[ex.name] ?? ex.name, detail: kg > 0 ? "\(fmt(kg)) kg" : "\(sets.map(\.reps).max() ?? 0) reps", sets: sets.count)
        }
        func figure(_ name: String) -> CGImage? { BundledFigure.slug(name).flatMap { FigurePack.load($0)?.frame(0) } }
        var stats: [WorkoutCard.Stat] = []
        if let time = durationParts { stats.append(.init(label: time.unit == "h" ? "horas" : "minutos", value: time.value)) }
        if hasVolume { stats.append(.init(label: "kg levantados", value: NumberText.grouped(volume))) }
        stats.append(.init(label: workout.doneSets == 1 ? "serie" : "series", value: "\(workout.doneSets)"))
        var out = [WorkoutCard(id: "resumen", content: .summary(
            title: name, sub: WorkoutCard.exerciseCount(startedExercises), stats: stats, figure: lines.lazy.compactMap { figure($0.text) }.first))]
        if let record = workout.records.first {
            let kg = bestWeight(workout.draft.logs[record])
            if kg > 0 { out.append(WorkoutCard(id: "record", content: .record(name: record, value: "\(fmt(kg)) kg", figure: figure(record)))) }
        }
        let order = muscles.sorted { (muscleCounts[$0] ?? 0) > (muscleCounts[$1] ?? 0) }
        if !order.isEmpty {
            out.append(WorkoutCard(id: "musculos", content: .muscles(
                title: name, lines: lines, back: WorkoutCard.showsBack(muscleCounts, order),
                strong: order.filter { (muscleCounts[$0] ?? 0) >= 3 }, soft: order.filter { (muscleCounts[$0] ?? 0) < 3 })))
        }
        if let like = WorkoutCard.equivalence(volume) {
            out.append(WorkoutCard(id: "volumen", content: .lifted(kg: "\(NumberText.grouped(volume)) kg", count: like.count, name: like.name, image: like.image)))
        }
        if !lines.isEmpty { out.append(WorkoutCard(id: "ejercicios", content: .exercises(title: name, lines: lines))) }
        return out
    }
}

/// Icono dorado y texto en el color del título (para «Nuevo récord personal»).
private struct GoldIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.foregroundStyle(Palette.gold)
            configuration.title
        }
    }
}

// MARK: - Tarjetas para compartir

/// Tarjeta vertical (360 × 450 pt a ×3 = 1080 × 1350) con una sola idea. Todas llevan el mismo fondo y la misma plantilla:
/// título, una línea, el dibujo y la cifra. Mismas medidas que `drawWorkoutCard` en la web.
struct WorkoutCard: Identifiable, View {
    struct Stat: Hashable { let label: String; let value: String }
    struct Line: Hashable { let text: String; let detail: String; let sets: Int }
    enum Content {
        case summary(title: String, sub: String, stats: [Stat], figure: CGImage?)
        case record(name: String, value: String, figure: CGImage?)
        case muscles(title: String, lines: [Line], back: Bool, strong: [String], soft: [String])
        case lifted(kg: String, count: Int, name: String, image: String)
        case exercises(title: String, lines: [Line])
    }

    static let size = CGSize(width: 360, height: 450)
    let id: String
    let content: Content
    /// En claro u oscuro según el modo de la app: no se elige.
    var light = false

    private let pad: CGFloat = 26
    private var inner: CGFloat { Self.size.width - pad * 2 }
    private var ink: Color { light ? Color(red: 0.055, green: 0.055, blue: 0.063) : .white }
    private var soft: Color { ink.opacity(0.6) }
    /// En claro, las cifras van en tinta (el amarillo no se lee sobre blanco) y el acento queda para el dibujo.
    private var accent: Color { light ? ink : Palette.brandGold }
    private var worked: Color { light ? Color(red: 0.969, green: 0.796, blue: 0.271) : Palette.brandGold }

    static func exerciseCount(_ n: Int) -> String { "\(n) \(n == 1 ? "ejercicio" : "ejercicios")" }

    /// La cara del cuerpo donde más se ha trabajado (`showsBack` en la web).
    static func showsBack(_ counts: [String: Double], _ muscles: [String]) -> Bool {
        let back: Set<String> = ["Espalda", "Dorsales", "Trapecios", "Romboides", "Lumbares", "Glúteos", "Isquiotibiales", "Gemelos"]
        return muscles.reduce(0.0) { $0 + (back.contains($1) ? 1 : -1) * max(counts[$1] ?? 1, 0.5) } > 0
    }

    /// Con qué se compara lo levantado. Mismos pesos y textos que `EQUIVALENTS` en la web.
    static func equivalence(_ kg: Double) -> (count: Int, name: String, image: String)? {
        let list: [(kg: Double, one: String, many: String, image: String)] = [
            (41000, "un avión", "aviones", "vehiculo-avion"), (12000, "un autobús", "autobuses", "vehiculo-autobus"),
            (5000, "un camión", "camiones", "vehiculo-camion"), (1500, "un coche", "coches", "vehiculo-coche"),
        ]
        guard let item = list.first(where: { kg >= $0.kg }) else { return nil }
        let n = Int(kg / item.kg)
        return (n, n > 1 ? item.many : String(item.one.dropFirst(3)), item.image)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            light ? Color(red: 0.949, green: 0.949, blue: 0.969) : Color(red: 0.043, green: 0.043, blue: 0.051)
            // Una luz tenue detrás, la misma en todas: despega las figuras oscuras del fondo.
            RadialGradient(colors: [.white.opacity(light ? 0.9 : 0.13), .white.opacity(0)], center: UnitPoint(x: 0.5, y: 196.0 / 450), startRadius: 0, endRadius: 190)
            main
            HStack(spacing: 7) {
                if light { ZStack { BrandShape(part: .down).fill(ink.opacity(0.7)); BrandShape(part: .up).fill(ink) }.aspectRatio(BrandShape.ratio, contentMode: .fit).frame(width: 22) }
                else { FoldedA().frame(width: 22) }
                Text("Autopilot").font(.system(size: 16, weight: .bold)).foregroundStyle(ink)
                Spacer()
                Text(ShareStory.urlText).font(.system(size: 12, weight: .medium)).foregroundStyle(soft)
            }
            .frame(width: inner).position(x: 180, y: 416)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .environment(\.colorScheme, light ? .light : .dark)
        .environment(\.dynamicTypeSize, .large)
    }

    @ViewBuilder private var main: some View {
        switch content {
        case let .summary(title, sub, stats, figure):
            header(title, sub)
            art(figure)
            columns(stats.map { stat in
                VStack(spacing: 0) {
                    Text(stat.value).font(.system(size: 34, weight: .heavy)).foregroundStyle(stat.label == "kg levantados" ? accent : ink).minimumScaleFactor(0.6).frame(height: 40)
                    Text(stat.label).font(.system(size: 13, weight: .medium)).foregroundStyle(soft)
                }
            })
        case let .record(name, value, figure):
            header(name, "Nuevo récord")
            art(figure)
            big(value)
        case let .muscles(title, lines, back, strong, softer):
            header(title, "Músculos trabajados")
            // Como Hevy: los ejercicios a la izquierda y el cuerpo, grande, a la derecha.
            BodyShape(back: back, primary: strong, synergists: softer, accent: worked, ink: ink, rest: light ? 0.16 : 0.24).frame(width: 104 * 1.46, height: 204 * 1.46).position(x: 268, y: 238)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.prefix(6).enumerated()), id: \.offset) { _, line in
                    HStack(spacing: 0) {
                        Text("\(line.sets)×").font(.system(size: 17, weight: .heavy)).foregroundStyle(accent).frame(width: 32, alignment: .leading)
                        Text(line.text).font(.system(size: 14, weight: .semibold)).foregroundStyle(ink).lineLimit(2).frame(width: 126, alignment: .leading)
                    }
                    .frame(height: 46)
                }
            }
            .position(x: pad + 79, y: 238)
        case let .lifted(kg, count, name, image):
            header("Has levantado", kg)
            // Uno por cada uno, hasta seis.
            let shown = min(count, 6), cols = shown == 1 ? 1 : shown <= 4 ? 2 : 3, rows = (shown + cols - 1) / cols
            let cell = inner / CGFloat(cols)
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<(row == rows - 1 ? shown - cols * (rows - 1) : cols), id: \.self) { _ in
                            Image(image).resizable().scaledToFit().frame(width: cell * 0.92, height: shown == 1 ? 150 : cell * 0.48)
                                .frame(width: cell, height: shown == 1 ? 190 : cell * 0.52)
                        }
                    }
                }
            }
            .position(x: 180, y: 200)
            big("\(count) \(name)")
        case let .exercises(title, lines):
            header(title, Self.exerciseCount(lines.count))
            VStack(spacing: 0) {
                ForEach(Array(lines.prefix(6).enumerated()), id: \.offset) { _, line in
                    HStack(spacing: 11) {
                        ZStack {
                            Circle().fill(light ? .white : ink.opacity(0.1))
                            if let slug = BundledFigure.slug(line.text) { Image("mini-\(slug)-\(light ? "l" : "d")").resizable().scaledToFit().padding(1) }
                            else { Text(line.text.prefix(1)).font(.system(size: 15, weight: .bold)).foregroundStyle(soft) }
                        }
                        .frame(width: 36, height: 36).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(line.text).font(.system(size: 15, weight: .semibold)).foregroundStyle(ink)
                            Text("\(line.sets) \(line.sets == 1 ? "serie" : "series")").font(.system(size: 12, weight: .medium)).foregroundStyle(soft)
                        }
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        Text(line.detail).font(.system(size: 16, weight: .bold)).foregroundStyle(ink).fixedSize()
                    }
                    .frame(height: 46)
                }
            }
            .frame(width: inner).padding(.top, 95).padding(.leading, pad)
        }
    }

    private func header(_ title: String, _ sub: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 28, weight: .bold)).foregroundStyle(ink).minimumScaleFactor(0.6)
            Text(sub).font(.system(size: 15, weight: .medium)).foregroundStyle(soft)
        }
        .lineLimit(1).frame(width: inner).position(x: 180, y: 57)
    }

    /// La figura del ejercicio; sin ella, la pantera.
    @ViewBuilder private func art(_ figure: CGImage?) -> some View {
        Group {
            if let figure { Image(decorative: figure, scale: 1).resizable().interpolation(.high).scaledToFit() }
            else { Image("mascota-pantera-anima").resizable().scaledToFit() }
        }
        .frame(width: 270, height: 206).position(x: 180, y: 198)
    }

    private func big(_ text: String) -> some View {
        Text(text).font(.system(size: 54, weight: .heavy)).foregroundStyle(accent)
            .lineLimit(1).minimumScaleFactor(0.6).frame(width: inner).position(x: 180, y: 344)
    }

    private func columns<Item: View>(_ items: [Item]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(items.indices, id: \.self) { items[$0].lineLimit(1).padding(.horizontal, 3).frame(maxWidth: .infinity) }
        }
        .frame(width: inner).position(x: 180, y: 350)
    }
}

/// Las semanas seguidas y esta semana, con el día de hoy recién marcado (`FinishStreak` en la web).
struct FinishStreak: View {
    let userId: String?
    @State private var marked = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Day: Identifiable { let id: String; let letter: String; let on: Bool; let isToday: Bool }

    private var days: Set<String> {
        Set(userId.flatMap { Snapshots.load([String].self, StreakStore.daysKey($0)) } ?? []).union([HabitRules.ymd(Date())])
    }

    private func week(_ days: Set<String>) -> [Day] {
        let monday = HabitRules.monday(Date()), today = HabitRules.ymd(Date())
        return Array("LMXJVSD").enumerated().map { i, letter in
            let key = HabitRules.ymd(HabitRules.addDays(i, monday))
            return Day(id: key, letter: String(letter), on: days.contains(key), isToday: key == today)
        }
    }

    var body: some View {
        let days = days
        let weeks = HabitRules.streak(days: days).weeks
        let week = week(days)
        let count = week.filter(\.on).count
        VStack(spacing: 0) {
            Image(systemName: "flame.fill").font(.system(size: 60)).foregroundStyle(Palette.brandGold).accessibilityHidden(true)
            Text("\(weeks)").font(.figure(size: 76)).monospacedDigit().padding(.top, 12)
            Text(weeks == 1 ? "semana seguida" : "semanas seguidas").font(.apTitle2)
            HStack(spacing: 0) { ForEach(week) { cell($0) } }
                .frame(maxWidth: 340).padding(.top, 36)
                .accessibilityElement().accessibilityLabel("\(plural(count, "día entrenado", "días entrenados")) esta semana")
            Text(count == 1 ? "Esta semana ya cuenta." : "\(count) días entrenados esta semana.").font(.apBody).foregroundStyle(Palette.muted).padding(.top, 28)
        }
        .foregroundStyle(Palette.foreground)
        .padding(.vertical, 20)
        .task {
            try? await Task.sleep(for: .milliseconds(400))
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { marked = true }
            Haptics.success()
        }
    }

    private func cell(_ day: Day) -> some View {
        let filled = day.on && (!day.isToday || marked)
        return VStack(spacing: 8) {
            Text(day.letter).font(.apFootnote.weight(day.isToday ? .semibold : .regular)).foregroundStyle(day.isToday ? Palette.foreground : Palette.muted)
            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(filled ? Palette.brandGold : Palette.secondary)
                .frame(width: 36, height: 36)
                .overlay {
                    if filled {
                        Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Palette.onGold)
                            .transition(.scale(scale: 0.4).combined(with: .opacity))
                    }
                }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Las tarjetas se deslizan y se comparten. Nada más.
struct WorkoutCardsView: View {
    let cards: [WorkoutCard]
    @State private var selection = 0
    @State private var url: URL?
    @Environment(\.colorScheme) private var scheme

    private func card(_ i: Int) -> WorkoutCard { var c = cards[i]; c.light = scheme == .light; return c }

    var body: some View {
        VStack(spacing: 20) {
            Text("Comparte tu entreno").font(.heading(28, relativeTo: .title)).foregroundStyle(Palette.foreground)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
            Spacer(minLength: 0)
            TabView(selection: $selection) {
                ForEach(cards.indices, id: \.self) { i in preview(i).tag(i).padding(.horizontal, 20) }
            }
            #if os(iOS)
            .tabViewStyle(.page(indexDisplayMode: .never))
            #endif
            .aspectRatio(0.86, contentMode: .fit)
            HStack(spacing: 7) {
                ForEach(cards.indices, id: \.self) { i in
                    Circle().fill(i == selection ? Palette.foreground : Palette.foreground.opacity(0.22)).frame(width: 7, height: 7)
                }
            }
            .accessibilityElement().accessibilityLabel("Tarjeta \(selection + 1) de \(cards.count)")
            Spacer(minLength: 0)
            Group {
                if let url { ShareLink(item: url) { Label("Compartir", systemImage: "square.and.arrow.up") } }
                else { Button {} label: { Label("Compartir", systemImage: "square.and.arrow.up") }.disabled(true) }
            }
            .buttonStyle(.pill).padding(.horizontal, 20).padding(.bottom, 12)
        }
        .task(id: "\(selection)\(scheme)") {
            guard cards.indices.contains(selection) else { return }
            url = ShareRender.png(card(selection), name: "autopilot-\(cards[selection].id)-\(scheme)", transparent: true, scheme: scheme)
        }
    }

    private func preview(_ i: Int) -> some View {
        GeometryReader { geo in
            let k = min(geo.size.width / WorkoutCard.size.width, geo.size.height / WorkoutCard.size.height)
            card(i).scaleEffect(k).frame(width: WorkoutCard.size.width * k, height: WorkoutCard.size.height * k)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Palette.foreground.opacity(0.12), lineWidth: 0.5) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Celebración

/// Confeti ligero y determinista para el resumen con récords: SwiftUI puro, sin dependencias.
/// Con «Reducir movimiento» no se lanza (nada de partículas ni parpadeos).
struct CelebrationConfetti: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fall = false

    private struct Piece: Identifiable {
        let id: Int
        let x: CGFloat
        let delay: Double
        let duration: Double
        let size: CGFloat
        let spin: Double
        let drift: CGFloat
        let color: Color
    }

    /// Reparto determinista (sin `random` en cada dibujado): mismo confeti en cada apertura.
    private let pieces: [Piece] = (0..<26).map { i in
        let palette: [Color] = [Palette.brandGold, Palette.brandGold.opacity(0.65), Palette.foreground,
                                Palette.muted, Palette.brandGold.opacity(0.4)]
        return Piece(id: i,
                     x: (CGFloat(i) * 0.618).truncatingRemainder(dividingBy: 1),
                     delay: Double(i % 7) * 0.09,
                     duration: 1.9 + Double(i % 5) * 0.16,
                     size: 5 + CGFloat(i % 4),
                     spin: Double(i % 3 == 0 ? 540 : -420),
                     drift: CGFloat(i % 2 == 0 ? 1 : -1) * CGFloat(14 + (i % 5) * 8),
                     color: palette[i % palette.count])
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ForEach(pieces) { piece in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(piece.color)
                        .frame(width: piece.size, height: piece.size * 1.7)
                        .rotationEffect(.degrees(fall ? piece.spin : 0))
                        .offset(x: geo.size.width * piece.x + (fall ? piece.drift : 0),
                                y: fall ? geo.size.height * 1.05 : -32)
                        .opacity(fall ? 0 : 1)
                        .animation(reduceMotion ? nil : .easeIn(duration: piece.duration).delay(piece.delay), value: fall)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { if !reduceMotion { fall = true } }
    }
}


/// Los estilos de una vez: con `sheet(item:)` la hoja recibe siempre los recién dibujados.
struct SharePack: Identifiable {
    let id = UUID()
    let options: [ShareOption]
}

/// Un estilo listo para compartir en la hoja de compartir.
struct ShareOption: Identifiable, Hashable {
    let id: String
    let label: String
    let url: URL
    /// Fondo transparente: la vista previa lo pinta sobre una foto de ejemplo.
    let sticker: Bool
}

/// Hoja de compartir al estilo Hevy: los estilos en un carrusel, la tarjeta real a la vista y un solo botón.
struct WorkoutShareSheet: View {
    let options: [ShareOption]
    var title = "Comparte tu entreno"
    /// Dentro del resumen final (sin botón de cerrar: ya está «Listo» arriba).
    var embedded = false
    @Environment(\.dismiss) private var dismiss
    @State private var selection = 0

    private var current: ShareOption? { options.indices.contains(selection) ? options[selection] : nil }

    var body: some View {
        if embedded { content } else {
            NavigationStack {
                content
                    .navigationTitle(title)
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } } }
            }
        }
    }

    private var content: some View {
        VStack(spacing: 16) {
            if embedded {
                Text(title).font(.heading(28, relativeTo: .title)).foregroundStyle(Palette.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
            }

            TabView(selection: $selection) {
                ForEach(Array(options.enumerated()), id: \.element.id) { i, option in
                    preview(option).tag(i).padding(.horizontal, 44)
                }
            }
            #if os(iOS)
            .tabViewStyle(.page(indexDisplayMode: .never))
            #endif

            if options.count > 1 {
                SegmentedPill(options: options.map(\.label), selection: $selection.animation(.snappy)).padding(.horizontal, 20)
            }

            if current?.sticker == true {
                Text("Cópialo y pégalo sobre tu foto en Instagram.").font(.apFootnote).foregroundStyle(Palette.muted)
            }

            if let current {
                ShareLink(item: current.url) { Label("Compartir", systemImage: "square.and.arrow.up") }
                    .buttonStyle(.pill)
                    .padding(.horizontal, 20).padding(.bottom, 12)
            }
        }
        .background { if !embedded { Palette.background.ignoresSafeArea() } }
    }

    @ViewBuilder private func preview(_ option: ShareOption) -> some View {
        let image = PlatformImage.fromFile(option.url)
        // Marco fijo 9:16 y el contenido encima: una foto suelta con scaledToFill desbordaba la vista previa.
        Color.clear
        .aspectRatio(9.0 / 16.0, contentMode: .fit)
        .overlay {
            if option.sticker {
                // Una «foto» oscura de ejemplo para que se vea cómo queda el sticker encima.
                Image("cover-2").resizable().scaledToFill().overlay(Color.black.opacity(0.25))
            }
        }
        .overlay {
            if let image {
                image.resizable().scaledToFit().padding(option.sticker ? 18 : 0)
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Palette.separator, lineWidth: 0.5))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel(option.label)
    }
}

extension PlatformImage {
    /// Imagen de un archivo como `Image` de SwiftUI (vistas previas de lo que se comparte).
    static func fromFile(_ url: URL) -> Image? {
        #if os(iOS)
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        return Image(uiImage: image)
        #else
        guard let image = NSImage(contentsOf: url) else { return nil }
        return Image(nsImage: image)
        #endif
    }
}
