import SwiftUI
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
    @State private var page = 0
    /// PNG de la historia (1080×1920) de la página visible, listo para compartir.
    @State private var shareURL: URL?
    /// Hoja de compartir con los estilos (historia, sticker, músculos, comparar) ya dibujados.
    @State private var sharePack: SharePack?
    /// La hoja de compartir se abre sola una vez al terminar (como Hevy), no solo con el botón.
    @State private var autoShareShown = false
    /// Al terminar se ve directamente la tarjeta nueva para compartir (sin el resumen antiguo debajo).
    @State private var inlinePack: SharePack?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// El confeti solo se lanza una vez por resumen (y nunca con «Reducir movimiento»).
    @State private var confettiDone = false
    /// Racha leída del StreakStore: disponible aunque Progreso no haya cargado todavía.
    @EnvironmentObject private var session: SessionModel
    private var streakWeeks: Int {
        session.userIdString.map { StreakStore.load(userId: $0) } ?? 0
    }

    init(workout: ActiveWorkout, rpe: Int?, onSaveRoutine: ((String, [GymExercise]) async -> TrainingRepo.RoutineCommit)? = nil,
         routineLimitReached: Bool = false, onDone: @escaping () -> Void) {
        self.workout = workout
        self.rpe = rpe
        self.onDone = onDone
        self.onSaveRoutine = onSaveRoutine
        self.routineLimitReached = routineLimitReached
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
        return (parts.first ?? "", parts.dropFirst().joined(separator: " · "))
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
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button { Haptics.success(); onDone() } label: {
                    Text("Listo").font(.apHeadline).foregroundStyle(Palette.gold).frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 12)
            if let inlinePack {
                WorkoutShareSheet(options: inlinePack.options, title: "¡Entreno completado!", embedded: true)
                if let id = session.userIdString {
                    NextSessionPicker(userId: id).padding(.horizontal, 20).padding(.bottom, 8)
                }
                saveRoutine
            } else {
                Spacer()
                BrandLoader()
                Spacer()
            }
        }
        .background {
            // Profundidad: un halo dorado que cae desde arriba sobre el negro de la app.
            ZStack {
                Palette.background
                RadialGradient(colors: [Palette.brandGold.opacity(0.16), .clear], center: .topLeading, startRadius: 0, endRadius: 420)
            }
            .ignoresSafeArea()
        }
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
        // La historia de la página visible, al momento (con la foto real si ya está en caché, que es
        // lo normal: el entreno la precarga) y, si la foto llega después, rehecha con ella. Así
        // «Compartir» nunca espera a la red, como antes.
        .task(id: page) {
            let source = sharePhotoURL()
            let cached = source.flatMap { ImageCache.shared.cached($0, maxSide: MediaSizing.hero) }
            shareURL = renderStory(photo: cached)
            guard cached == nil, currentPage != .muscles, let source,
                  let photo = await ImageCache.shared.load(source, maxSide: MediaSizing.hero),
                  !Task.isCancelled else { return }
            shareURL = renderStory(photo: photo)
        }
        .task {
            guard !autoShareShown else { return }
            autoShareShown = true
            await openShare(inline: true)
        }
        .sheet(item: $sharePack) { pack in
            WorkoutShareSheet(options: pack.options)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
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
                    Text(name).font(.apBody.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 8)
                    if now > 0, before > 0, now > before {
                        Text("+\(fmt(now - before))").font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                    if now > 0 { Text("\(fmt(now)) kg").font(.figure(size: 22)).monospacedDigit().foregroundStyle(Palette.foreground) }
                }
                .frame(minHeight: 52)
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

    /// Cifras en columnas con filo (como las de Hoy), sin cajas grises.
    private var statsGrid: some View {
        let items = stats
        return HStack(alignment: .top, spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, stat in
                VStack(alignment: .leading, spacing: 4) {
                    Text(stat.label).eyebrow()
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(stat.value).font(.figure(size: 30)).monospacedDigit()
                        if let unit = stat.unit { Text(unit).font(.apFootnote).foregroundStyle(Palette.muted) }
                    }
                    .lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(.horizontal, 10).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Profundidad (12-2026): cada cifra del resumen en su tarjeta.
                .surface(Radius.card)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { hairline() }
        .overlay(alignment: .bottom) { hairline() }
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
                            Rectangle().fill(v >= 3 ? Palette.gold : Palette.gold.opacity(0.45))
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
                        Text(it.name).font(.apBody.weight(.semibold)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        // La mejora no depende solo del dorado: lleva su flecha (Diferenciar sin color).
                        HStack(spacing: 4) {
                            if tag.highlight { Image(systemName: "arrow.up.right").font(.caption2.weight(.bold)) }
                            Text(tag.text)
                        }
                        .font(.apFootnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(tag.highlight ? Palette.gold : Palette.muted)
                        .fixedSize()
                    }
                    .frame(minHeight: 52)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(tag.highlight ? "Mejora" : "")
                    .overlay(alignment: .top) { hairline() }
                }
            }
            HStack(alignment: .top, spacing: 14) {
                Rectangle().fill(Palette.gold).frame(width: 2)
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
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 8)
        }
    }

    private var dots: some View {
        HStack(spacing: 0) {
            ForEach(pages.indices, id: \.self) { i in
                Button { Haptics.selection(); withAnimation(reduceMotion ? nil : .snappy) { page = i } } label: {
                    Rectangle()
                        .fill(i == page ? Palette.gold : Palette.foreground.opacity(0.25))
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

    /// La única acción dorada: compartir la historia de la página visible (resumen o músculos).
    @ViewBuilder private var shareButton: some View {
        Button {
            Haptics.tap()
            Task { await openShare() }
        } label: {
            Label("Compartir", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.pill)
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 20)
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

    /// Historia de 1080 × 1920 con la misma composición que `WorkoutStoryShare` en la web.
    /// Dibuja todos los estilos (como el carrusel de Hevy) y abre la hoja: la foto sale de la caché si ya está.
    @MainActor
    private func openShare(inline: Bool = false) async {
        var photo: PlatformImage? = nil
        var artwork = false
        if let art = await shareArtwork() { photo = art; artwork = true } else {
            let source = sharePhotoURL()
            photo = source.flatMap { ImageCache.shared.cached($0, maxSide: MediaSizing.hero) }
            if photo == nil, let source { photo = await ImageCache.shared.load(source, maxSide: MediaSizing.hero) }
        }
        var options: [ShareOption] = []
        if let url = renderStory(photo: photo, variant: .resumen, artwork: artwork) { options.append(.init(id: "story", label: "Historia", url: url, sticker: false)) }
        if let url = renderSticker() { options.append(.init(id: "sticker", label: "Sticker", url: url, sticker: true)) }
        if !muscles.isEmpty, let url = renderStory(photo: nil, variant: .musculos) { options.append(.init(id: "muscles", label: "Músculos", url: url, sticker: false)) }
        if review.contains(where: { $0.trend == .up }), let url = renderStory(photo: nil, variant: .comparativa) { options.append(.init(id: "compare", label: "Progreso", url: url, sticker: false)) }
        guard !options.isEmpty else { return }
        if inline { inlinePack = SharePack(options: options) } else { sharePack = SharePack(options: options) }
    }

    /// Sticker transparente para pegar sobre tu foto en Instagram (como el de Hevy).
    @MainActor
    private func renderSticker() -> URL? {
        let sticker = WorkoutShareSticker(
            title: workout.draft.day.title, date: dateLabel, volumeKg: volume, sets: workout.doneSets,
            stats: ShareStory.workoutStats(volumeKg: volume, sets: workout.doneSets, exercises: completedExercises,
                                           muscles: muscles.count, durationSeconds: workout.finishedAt != nil ? workout.duration : nil),
            record: workout.records.first)
        let renderer = ImageRenderer(content: sticker)
        renderer.scale = 3
        renderer.isOpaque = false
        #if os(iOS)
        guard let data = renderer.uiImage?.pngData() else { return nil }
        #else
        guard let tiff = renderer.nsImage?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let data = rep.representation(using: .png, properties: [:]) else { return nil }
        #endif
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("autopilot-sticker.png")
        do { try data.write(to: url); return url } catch { return nil }
    }

    /// La figura nueva de un ejercicio hecho (fondo transparente): un fotograma de su animación propia o,
    /// si no la tiene, su imagen transparente. Nunca la foto antigua.
    @MainActor
    private func shareArtwork() async -> PlatformImage? {
        for ex in workout.exercises where workout.swaps[ex.name] == nil {
            guard (workout.draft.logs[ex.name] ?? []).contains(where: { $0.done && $0.isWarmup != true }) else { continue }
            if let slug = BundledFigure.slug(ex.name),
               let cg = await Task.detached(priority: .userInitiated, operation: { () -> CGImage? in
                   guard let pack = FigurePack.load(slug) else { return nil }
                   return pack.frame(pack.ranges.count / 2)
               }).value {
                #if os(iOS)
                return UIImage(cgImage: cg)
                #else
                return NSImage(cgImage: cg, size: .zero)
                #endif
            }
            if let hero = LightMedia.shared.colorHero(ex.name, lightMode: false), !BundledFigure.isFigure(hero.url),
               let url = URL(string: hero.url), !["mp4", "mov", "m4v"].contains(url.pathExtension.lowercased()),
               let image = await ImageCache.shared.load(url, maxSide: MediaSizing.hero) {
                return image
            }
        }
        return nil
    }

    @MainActor
    private func renderStory(photo: PlatformImage?, variant forced: WorkoutShareCard.Variant? = nil, artwork: Bool = false) -> URL? {
        let card = WorkoutShareCard(
            variant: forced ?? (currentPage == .muscles ? .musculos : currentPage == .compare ? .comparativa : .resumen),
            title: title.0.isEmpty ? workout.draft.day.title : title.0, date: dateLabel, volumeKg: volume, sets: workout.doneSets,
            exercises: completedExercises, records: workout.records, muscles: muscles, muscleCounts: muscleCounts,
            previousVolumeKg: previousVolume, streakWeeks: streakWeeks, photo: photo, artwork: artwork,
            durationSeconds: workout.finishedAt != nil ? workout.duration : nil,
            nextStep: review.first?.proposal ?? "Mantén tu plan como referencia para la próxima sesión.",
            compare: review.prefix(5).map { item in
                let tag = Self.compareTag(item)
                return WorkoutShareCard.CompareLine(name: item.name, tag: tag.text, up: tag.highlight)
            }
        )
        // Siempre la historia oscura de marca (como la del escáner): `ImageRenderer` no hereda el modo
        // de la app y la pintaba en claro (gris, con la foto lavada y el dorado apagado).
        .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        #if os(iOS)
        guard let image = renderer.uiImage, let data = image.pngData() else { return nil }
        #else
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let data = rep.representation(using: .png, properties: [:]) else { return nil }
        #endif
        #if DEBUG
        // Solo QA: `-saveCard` deja una copia en Documents para poder inspeccionarla desde el Mac.
        if ProcessInfo.processInfo.arguments.contains("-saveCard"),
           let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? data.write(to: docs.appendingPathComponent("autopilot-entreno.png"))
        }
        #endif
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("autopilot-entreno-\(forced.map { "\($0)" } ?? "page").png")
        do { try data.write(to: url); return url } catch { return nil }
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

/// Historia del entreno para compartir (360 × 640 pt a ×3 = 1080 × 1920), igual que `drawWorkoutStory`
/// en la web (WorkoutStoryShare.tsx) y con la rejilla de `ShareStory`: arriba la foto real de un
/// ejercicio hecho fundida a negro (o, sin foto o en «Músculos», el mapa muscular en dorado); debajo
/// la fecha, el nombre de la sesión y sus músculos, una sola cifra protagonista en Big Shoulders, el
/// logro en dorado (solo si sube), dos o tres cifras de apoyo y el AP con autopilotplan.com al pie.
struct WorkoutShareCard: View {
    enum Variant { case resumen, musculos, comparativa }
    struct CompareLine: Hashable { let name: String; let tag: String; let up: Bool }
    let variant: Variant
    let title: String
    let date: String
    let volumeKg: Double
    let sets: Int
    let exercises: Int
    let records: [String]
    let muscles: [String]
    let muscleCounts: [String: Double]
    let previousVolumeKg: Double
    /// Semanas consecutivas entrenando: aparece en la historia si ≥ 1.
    var streakWeeks: Int = 0
    /// Foto real de un ejercicio hecho (ya descargada: el render no espera a la red).
    var photo: PlatformImage? = nil
    /// `photo` es la figura nueva (transparente): va entera y centrada con su halo, no a sangre.
    var artwork = false
    /// Duración real (sin pausas), para la cifra de apoyo «Minutos».
    var durationSeconds: TimeInterval? = nil
    var nextStep: String? = nil
    var compare: [CompareLine] = []
    @Environment(\.colorScheme) private var scheme
    private var ink: ShareStoryInk { .of(scheme) }

    /// Volumen de hoy, o las series si es peso corporal: nunca «0 kg».
    private var hero: (label: String, value: String, unit: String) {
        if variant == .comparativa, !compare.isEmpty {
            return ("Ejercicios que mejoran", "\(compare.filter(\.up).count)", "/\(compare.count)")
        }
        return volumeKg > 0
            ? ("Volumen total", NumberText.grouped(volumeKg), "kg")
            : ("Series completadas", NumberText.grouped(Double(sets)), sets == 1 ? "serie" : "series")
    }

    /// Un récord o lo que sube el volumen; nunca una bajada (`sessionHighlight` en la web).
    private var highlight: String? {
        if let first = records.first { return "Nuevo récord · \(first)" }
        let gain = volumeKg - previousVolumeKg
        return previousVolumeKg > 0 && gain > 0 ? "+\(NumberText.grouped(gain)) kg más que la última vez" : nil
    }

    /// «Pecho, hombros y tríceps»: los tres con más series (`muscleLine` en la web).
    private var subtitle: String {
        let sorted = muscles.sorted { (muscleCounts[$0] ?? 0) > (muscleCounts[$1] ?? 0) }
        let top = sorted.prefix(3).enumerated().map { $0.offset == 0 ? $0.element : $0.element.lowercased() }
        guard let last = top.last else { return "Sesión completada" }
        return top.count > 1 ? "\(top.dropLast().joined(separator: ", ")) y \(last)" : last
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ShareStoryBackdrop()
            if variant == .comparativa, !compare.isEmpty {
                compareList
            } else if variant == .resumen, let photo, artwork {
                ShareStoryArtwork(image: photo)
            } else if variant == .resumen, let photo {
                // Foto a sangre completa: ocupa toda la historia.
                ShareStoryPhoto(image: photo)
            } else {
                figures
            }

            if variant != .comparativa {
                // Antetítulo dorado: «Completado · 18 nov»
                ShareStoryLine(
                    text: "Completado · \(date)",
                    y: ShareStory.sessionLabel,
                    size: 32 / ShareStory.scale,
                    weight: .bold,
                    color: ShareStoryInk.of(.dark).gold,
                    kicker: true
                )
                // Nombre de la sesión — el protagonista, grande y en negrita.
                ShareStoryLine(
                    text: title.isEmpty ? "Sesión de hoy" : title,
                    y: ShareStory.title,
                    size: 88 / ShareStory.scale,
                    weight: .heavy,
                    display: true
                )
                // Músculos trabajados en gris claro.
                ShareStoryLine(
                    text: subtitle,
                    y: ShareStory.subtitle,
                    size: 38 / ShareStory.scale,
                    weight: .medium,
                    color: ShareStoryInk.of(.dark).secondary
                )
                // Racha si existe (≥1 semana).
                if streakWeeks >= 1 {
                    ShareStoryStreak(weeks: streakWeeks, y: ShareStory.streakY)
                }
                // Label de la cifra protagonista.
                ShareStoryLine(
                    text: hero.label,
                    y: ShareStory.heroLabel,
                    size: 34 / ShareStory.scale,
                    weight: .semibold,
                    color: ShareStoryInk.of(.dark).secondary
                )
                // Cifra protagonista — volumen o series.
                ShareStoryFigure(
                    value: hero.value,
                    unit: hero.unit,
                    baseline: ShareStory.hero,
                    size: ShareStory.heroSize
                )
                // Récord o mejora de volumen en cápsula dorada.
                if let highlight { ShareStoryCapsule(label: highlight, y: ShareStory.highlight) }
                // Stats: Series · Ejercicios · Tiempo.
                ShareStoryStats(stats: ShareStory.workoutStats(
                    volumeKg: volumeKg, sets: sets, exercises: exercises,
                    muscles: muscles.count, durationSeconds: durationSeconds
                ))
            } else {
                // Variante Comparativa.
                ShareStoryLine(
                    text: "Frente a la última vez · \(date)",
                    y: ShareStory.eyebrow,
                    size: 32 / ShareStory.scale,
                    weight: .bold,
                    color: ShareStoryInk.of(.dark).gold,
                    kicker: true
                )
                ShareStoryLine(
                    text: title.isEmpty ? "Sesión de hoy" : title,
                    y: ShareStory.title,
                    size: 88 / ShareStory.scale,
                    weight: .heavy,
                    display: true
                )
                ShareStoryLine(
                    text: subtitle,
                    y: ShareStory.subtitle,
                    size: 38 / ShareStory.scale,
                    weight: .medium,
                    color: ShareStoryInk.of(.dark).secondary
                )
                ShareStoryLine(
                    text: hero.label,
                    y: ShareStory.heroLabel,
                    size: 34 / ShareStory.scale,
                    weight: .semibold,
                    color: ShareStoryInk.of(.dark).secondary
                )
                ShareStoryFigure(value: hero.value, unit: hero.unit, baseline: ShareStory.hero, size: ShareStory.heroSize)
                if let nextStep {
                    HStack(alignment: .top, spacing: 36 / ShareStory.scale) {
                        Rectangle().fill(ShareStoryInk.of(.dark).gold).frame(width: 6 / ShareStory.scale)
                        VStack(alignment: .leading, spacing: 12 / ShareStory.scale) {
                            Text("Próxima sesión")
                                .font(ShareStory.font(32 / ShareStory.scale, .semibold))
                                .foregroundStyle(ShareStoryInk.of(.dark).secondary)
                            Text(nextStep)
                                .font(ShareStory.font(42 / ShareStory.scale, .semibold))
                                .foregroundStyle(ShareStoryInk.of(.dark).primary)
                                .lineLimit(3).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: ShareStory.width - ShareStory.side * 2)
                    .position(x: ShareStory.width / 2, y: (ShareStory.stats + ShareStory.statLabel) / 2 - 10 / ShareStory.scale)
                }
            }

            ShareStorySignature()
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
    }

    /// Comparativa: cada ejercicio con su cambio (las mejoras en dorado con su flecha), arriba de la historia.
    private var compareList: some View {
        let inner = ShareStory.width - ShareStory.side * 2
        return VStack(spacing: 0) {
            ForEach(Array(compare.enumerated()), id: \.offset) { i, line in
                HStack(spacing: 10 / ShareStory.scale * 3) {
                    Text(line.name).font(ShareStory.font(38 / ShareStory.scale, .semibold)).foregroundStyle(ink.primary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 4) {
                        if line.up { Image(systemName: "arrow.up.right").font(.system(size: 30 / ShareStory.scale, weight: .bold)) }
                        Text(line.tag).font(ShareStory.figure(44 / ShareStory.scale))
                    }
                    .foregroundStyle(line.up ? ink.gold : ink.secondary)
                    .fixedSize()
                }
                .frame(height: 84 / ShareStory.scale)
                .overlay(alignment: .top) { if i > 0 { Rectangle().fill(ink.separator).frame(height: 1) } }
            }
        }
        .frame(width: inner, height: ShareStory.figureHeight, alignment: .center)
        .offset(x: ShareStory.side, y: ShareStory.figureTop)
    }

    /// Los músculos como barras doradas (rediseño 12-2026, sin siluetas): el más trabajado manda la escala.
    private var figures: some View {
        let sorted = muscles.sorted { (muscleCounts[$0] ?? 0) > (muscleCounts[$1] ?? 0) }.prefix(5)
        let top = max(muscleCounts.values.max() ?? 1, 1)
        let inner = ShareStory.width - ShareStory.side * 2
        return VStack(alignment: .leading, spacing: 34 / ShareStory.scale) {
            if sorted.isEmpty {
                BrandMark(size: 160 / ShareStory.scale).opacity(0.5).frame(maxWidth: .infinity)
            }
            ForEach(Array(sorted), id: \.self) { m in
                let v = muscleCounts[m] ?? 0
                VStack(alignment: .leading, spacing: 12 / ShareStory.scale) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(m).font(ShareStory.font(40 / ShareStory.scale, .bold))
                            .foregroundStyle(ink.primary)
                        Spacer()
                        Text(NumberText.decimal(v, digits: v.rounded() == v ? 0 : 1))
                            .font(.figure(size: 52 / ShareStory.scale)).foregroundStyle(v >= 3 ? ink.gold : ink.secondary)
                    }
                    ZStack(alignment: .leading) {
                        Capsule().fill(ink.separator)
                        Capsule().fill(LinearGradient(colors: [ink.gold.opacity(v >= 3 ? 1 : 0.5), ink.gold.opacity(v >= 3 ? 0.75 : 0.35)],
                                                      startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(inner * v / top, 24 / ShareStory.scale))
                    }
                    .frame(width: inner, height: 22 / ShareStory.scale)
                }
            }
        }
        .frame(width: inner, height: ShareStory.figureHeight, alignment: .center)
        .offset(x: ShareStory.side, y: ShareStory.figureTop)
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
        let palette: [Color] = [Palette.gold, Palette.gold.opacity(0.65), Palette.foreground,
                                Palette.muted, Palette.gold.opacity(0.4)]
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
        VStack(spacing: 16) {
            HStack {
                Text(title).font(embedded ? .heading(26, relativeTo: .title2) : .apHeadline).foregroundStyle(Palette.foreground)
                Spacer()
                if !embedded { Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.muted)
                        .frame(width: 30, height: 30).background(Palette.secondary, in: Circle())
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain).accessibilityLabel("Cerrar") }
            }
            .padding(.horizontal, 20).padding(.top, embedded ? 0 : 14)

            TabView(selection: $selection) {
                ForEach(Array(options.enumerated()), id: \.element.id) { i, option in
                    preview(option).tag(i).padding(.horizontal, 44)
                }
            }
            #if os(iOS)
            .tabViewStyle(.page(indexDisplayMode: .never))
            #endif

            HStack(spacing: 8) {
                ForEach(Array(options.enumerated()), id: \.element.id) { i, option in
                    Button { Haptics.selection(); withAnimation(.snappy) { selection = i } } label: {
                        Text(option.label).font(.apFootnote.weight(.semibold))
                            .foregroundStyle(i == selection ? Palette.onGold : Palette.foreground)
                            .padding(.horizontal, 14).frame(height: 34)
                            .background(i == selection ? Palette.gold : Palette.secondary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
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
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Palette.foreground.opacity(0.08)))
        .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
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

/// Sticker del entreno: sin fondo, letra blanca con sombra suave para leerse sobre cualquier foto.
struct WorkoutShareSticker: View {
    let title: String
    let date: String
    let volumeKg: Double
    let sets: Int
    let stats: [(value: String, label: String)]
    let record: String?

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                AppIconMark(size: 26)
                Text("AUTOPILOT").font(.system(size: 13, weight: .heavy)).tracking(2.4).foregroundStyle(.white)
            }
            VStack(spacing: 2) {
                Text(title.components(separatedBy: " · ").first.flatMap { $0.isEmpty ? nil : $0 } ?? "Sesión de hoy")
                    .font(ShareStory.figure(44)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(date.uppercased()).font(.system(size: 12, weight: .bold)).tracking(1.8).foregroundStyle(Palette.gold)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(volumeKg > 0 ? NumberText.grouped(volumeKg) : "\(sets)").font(ShareStory.figure(96)).foregroundStyle(.white)
                Text(volumeKg > 0 ? "kg" : (sets == 1 ? "serie" : "series")).font(.system(size: 22, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            HStack(spacing: 0) {
                ForEach(Array(stats.enumerated()), id: \.offset) { i, stat in
                    if i > 0 { Rectangle().fill(.white.opacity(0.35)).frame(width: 1, height: 34) }
                    VStack(spacing: 2) {
                        Text(stat.value).font(ShareStory.figure(30)).foregroundStyle(.white)
                        Text(stat.label).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            if let record {
                Label("Nuevo récord · \(record)", systemImage: "trophy.fill")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(Color.black)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 14).frame(height: 30)
                    .background(Palette.gold, in: Capsule())
            }
        }
        .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
        .padding(28)
        .frame(width: 360)
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
    }
}


/// La figura del ejercicio (fondo transparente) entera en la mitad de arriba, sobre un halo dorado.
struct ShareStoryArtwork: View {
    let image: PlatformImage

    var body: some View {
        let top: CGFloat = 150 / ShareStory.scale
        let height: CGFloat = 760 / ShareStory.scale
        ZStack(alignment: .top) {
            RadialGradient(colors: [Palette.gold.opacity(0.28), .clear], center: .center, startRadius: 0, endRadius: 420 / ShareStory.scale)
                .frame(width: ShareStory.width, height: height + 120 / ShareStory.scale)
                .offset(y: top - 40 / ShareStory.scale)
            Ellipse().fill(Palette.gold.opacity(0.18)).blur(radius: 18 / ShareStory.scale)
                .frame(width: 520 / ShareStory.scale, height: 60 / ShareStory.scale)
                .offset(y: top + height - 50 / ShareStory.scale)
            platformImage.resizable().interpolation(.high).scaledToFit()
                .frame(width: ShareStory.width - ShareStory.side, height: height)
                .shadow(color: .black.opacity(0.5), radius: 20 / ShareStory.scale, y: 10 / ShareStory.scale)
                .offset(y: top)
        }
        .frame(width: ShareStory.width, height: ShareStory.height, alignment: .top)
    }

    private var platformImage: Image {
        #if os(iOS)
        Image(uiImage: image)
        #else
        Image(nsImage: image)
        #endif
    }
}
