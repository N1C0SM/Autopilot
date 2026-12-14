import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Campo enfocado en la sesión: identifica el input activo para la barra del teclado.
struct WorkoutField: Hashable {
    enum Kind { case weight, reps }
    let exercise: String
    let set: Int
    let kind: Kind
    var drop: Int? = nil

    var rowID: String { "\(exercise)_\(set)" }
}

/// «1 serie» / «3 series»: el plural va con la cifra (como `plural` en `WorkoutTracker.tsx`).
func plural(_ n: Int, _ one: String, _ many: String) -> String {
    "\(NumberText.integer(n)) \(n == 1 ? one : many)"
}

/// Sesión en curso, calcada de `WorkoutTracker.tsx`: barra «Salir · sesión · ···», los ejercicios
/// numerados y el que toca en grande (ejercicio a ejercicio) o tarjetas plegables (toda la sesión)
/// con la tabla Serie · Anterior · kg · Reps · ✓, y el pie fijo con el descanso (−15 s, +15 s y
/// «Saltar») y Pausar · tiempo («3 de 12 series») · Finalizar, la única acción dorada.
struct WorkoutView: View {
    @ObservedObject var workout: ActiveWorkout
    let userId: UUID
    var onClose: (_ finished: Bool) -> Void

    @State private var rpeOpen = false
    @State private var finishIncompleteOpen = false
    /// Encadenado de hojas: no se puede abrir una mientras la anterior se cierra; se hace en onDismiss.
    @State private var pendingRPE = false
    @State private var pendingSummary = false
    @State private var discardOpen = false
    @State private var moreOpen = false
    @State private var rpe = 7
    /// Esfuerzo guardado al cerrar (nil = «Completar sin valorar esfuerzo»): lo enseña el resumen.
    @State private var savedRpe: Int?
    @State private var summaryOpen = false
    /// Campo numérico enfocado: mueve la barra del teclado (anterior/siguiente, ± y «Listo»)
    /// y permite centrar la serie sin que el teclado la tape.
    @FocusState private var focus: WorkoutField?
    @State private var addingExercise = false
    /// Vista elegida en «···» o en Ajustes: lista de toda la sesión (por defecto) o ejercicio a ejercicio.
    @AppStorage("workout-view") private var workoutView = "focus"
    @AppStorage("workout-layout") private var workoutLayout = "rows"
    private var focusMode: Bool { workoutView == "focus" }
    /// RPE, bajadas, calentamiento y fallo: ocultos por defecto para que anotar sea serie, kg y reps.
    @AppStorage("workout-advanced") private var advanced = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// Ancla fija del reloj del cronómetro: si se recalculara con `.now` en cada `body` (p. ej. al
    /// escribir en un peso/reps, que publica `workout.draft` cada 350 ms), el `TimelineView` reiniciaría
    /// su fase y el tiempo parpadearía en vez de avanzar segundo a segundo.
    @State private var elapsedClock = Date()

    private var progress: Double { workout.totalSets > 0 ? Double(workout.doneSets) / Double(workout.totalSets) : 0 }

    private func handleScenePhase(_ phase: ScenePhase) {
        if phase != .active { workout.persistNow() }
    }

    private func handleFinishWorkout(_ n: Notification) { finish() }
    private func handleSkipRest(_ n: Notification) { workout.skipRest() }
    private func handleRestPlus(_ n: Notification) { workout.adjustRest(by: 30) }
    private func handleRestMinus(_ n: Notification) { workout.adjustRest(by: -30) }
    /// Live Activity: +15 s y «Serie hecha» (la primera serie pendiente, en orden).
    private func handleLiveRestPlus(_ n: Notification) { workout.adjustRest(by: 15) }
    private func handleLiveNudge(_ n: Notification) {
        // El nombre del botón de la Live Activity (`LiveActivityCommand.rawValue`).
        switch n.object as? String {
        case "weightUp": workout.nudgePendingSet(weightBy: 2.5)
        case "weightDown": workout.nudgePendingSet(weightBy: -2.5)
        case "repsUp": workout.nudgePendingSet(repsBy: 1)
        case "repsDown": workout.nudgePendingSet(repsBy: -1)
        default: break
        }
    }
    private func handleLiveCompleteSet(_ n: Notification) { workout.completeLiveTarget() }

    private var sessionScrollView: some View {
        ScrollView {
            // Columna centrada de 680 en iPad y Mac, como Hoy y Nutrición (y la web ancha).
            LazyVStack(alignment: .leading, spacing: 12) {
                sessionContent
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
            // Transición entre ejercicios con física de avance (entrada derecha, salida izquierda).
            .animation(
                reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.82),
                value: workout.draft.currentExercise
            )
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var addingExerciseChoice: some View {
        ExercisePickerView(existing: Set(workout.exercises.map(\.name))) { workout.addExercises($0) }
    }

    @ViewBuilder private var exerciseCards: some View {
        let exercises = Array(workout.exercises.enumerated())
        if workoutLayout == "columns" {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 12)], spacing: 12) {
                ForEach(exercises, id: \.element.id) { i, ex in
                    SessionExerciseCard(workout: workout, exercise: ex, index: i, userId: userId)
                }
            }
        } else {
            ForEach(exercises, id: \.element.id) { i, ex in
                SessionExerciseCard(workout: workout, exercise: ex, index: i, userId: userId)
            }
        }
    }

    private var discardChoice: some View {
        ChoiceSheet(title: "¿Descartar entrenamiento?",
                    message: "Se borrarán las series de esta sesión y no contará como hecha. Podrás empezarla de nuevo cuando quieras.",
                    primary: "Descartar entrenamiento", destructive: true) {
            // Cierra solo la actividad de esta sesión antes de borrar el borrador.
            WorkoutActivityController.shared.discard(sessionID: WorkoutActivityController.sessionID(workout.draft))
            workout.skipRest()
            workout.discard()
            discardOpen = false
            onClose(false)
        } onCancel: { discardOpen = false }
    }

    private var progressLine: some View {
        GeometryReader { geo in
            Rectangle().fill(Palette.gold).frame(width: geo.size.width * progress, height: 2)
        }
        .frame(height: 2)
        .accessibilityLabel("Progreso de la sesión")
        .accessibilityValue(String(Int(progress * 100)) + " %")
    }

    /// Avance discreto de la barra de abajo: «3 de 12 series» (como `seriesProgress` en la web).
    private var allSetsDone: Bool { workout.totalSets > 0 && workout.doneSets >= workout.totalSets }

    private var seriesProgress: String {
        "\(NumberText.integer(workout.doneSets)) de \(plural(workout.totalSets, "serie", "series"))"
    }

    private var finishIncompleteMessage: String {
        "Llevas \(seriesProgress). Puedes terminar ahora y guardar lo hecho, o seguir entrenando."
    }

    private func handleFinishIncompleteDismiss() {
        if pendingRPE { pendingRPE = false; rpeOpen = true }
    }

    private func handleRpeDismiss() {
        if pendingSummary { pendingSummary = false; summaryOpen = true }
    }

    private func handleSummaryDismiss() { onClose(true) }

    /// Fotos y clips del entreno, con lo más nuevo de la biblioteca si ya llegó (`ExerciseLoops`).
    private func prefetchWorkout() {
        let loops = ExerciseLoops.shared
        MediaPrefetch.workout(
            photos: workout.exercises.compactMap { (loops.images[$0.name] ?? $0.image_url).flatMap(URL.init(string:)) },
            videos: workout.exercises.compactMap { loops.video($0.name, plan: $0.video_url) })
    }

    private var finishIncompleteChoice: some View {
        ChoiceSheet(title: "¿Terminar con series pendientes?",
                    message: finishIncompleteMessage,
                    primary: "Terminar y guardar", destructive: false) {
            pendingRPE = true
            finishIncompleteOpen = false
        } onCancel: { finishIncompleteOpen = false }
    }
    private var sessionTitle: String {
        workout.draft.day.routine_name?.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? workout.draft.day.title
    }
    private var doneExercises: Int {
        workout.exercises.filter { ex in
            let sets = workout.draft.logs[ex.name] ?? []
            return !sets.isEmpty && sets.allSatisfy(\.done)
        }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            sessionScrollView
            footer
        }
        .screenBackground()
        .task {
            // En el hilo principal (sin `async let`, que corría fuera de él): la Live Activity arranca
            // al instante (no espera a nada) y las fotos se piden antes de llegar al primer ejercicio.
            WorkoutActivityController.shared.track(workout, title: sessionTitle)
            MediaTiming.begin("Entreno")
            prefetchWorkout()                                       // fotos del plan ya en memoria
            await ExerciseLoops.shared.load(workout.exercises.map(\.name)) // biblioteca
            prefetchWorkout()                                       // reemplaza con URLs mejores
        }
        .navigationTitle(workout.draft.day.routine_name?.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? workout.draft.day.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        #endif
        .toolbar { workoutToolbar }
        .overlay(alignment: .top) { progressLine }
        // Hojas que suben desde abajo, como los Drawer de la web (y siempre con «Seguir entrenando»).
        .sheet(isPresented: $discardOpen) { discardChoice }
        .sheet(isPresented: $finishIncompleteOpen, onDismiss: handleFinishIncompleteDismiss) {
            finishIncompleteChoice
        }
        .sheet(isPresented: $rpeOpen, onDismiss: handleRpeDismiss) { rpeSheet }
        .sheet(isPresented: $summaryOpen, onDismiss: handleSummaryDismiss) { summarySheet }
        .sheet(isPresented: $addingExercise) { addingExerciseChoice }
        .onChange(of: scenePhase) { _, phase in handleScenePhase(phase) }
        // Al salir sin terminar, la Live Activity sigue (la sesión queda guardada y el tiempo corre solo).
        .onDisappear { WorkoutActivityController.shared.stopTracking() }
        .onReceive(NotificationCenter.default.publisher(for: .finishWorkout), perform: handleFinishWorkout)
        .onReceive(NotificationCenter.default.publisher(for: .skipRest), perform: handleSkipRest)
        .onReceive(NotificationCenter.default.publisher(for: .restPlus), perform: handleRestPlus)
        .onReceive(NotificationCenter.default.publisher(for: .restMinus), perform: handleRestMinus)
        .onReceive(NotificationCenter.default.publisher(for: .liveRestPlus), perform: handleLiveRestPlus)
        .onReceive(NotificationCenter.default.publisher(for: .liveCompleteSet), perform: handleLiveCompleteSet)
        .onReceive(NotificationCenter.default.publisher(for: .liveNudge), perform: handleLiveNudge)
    }

    /// «05:12» o «1:05:12», como `formatElapsed` en la web; en pausa se queda quieto.
    private func elapsed(_ now: Date) -> String {
        let reference = workout.draft.pausedAt ?? now
        let total = max(0, Int(reference.timeIntervalSince(workout.draft.startedAt)))
        let h = total / 3600, m = (total % 3600) / 60, sec = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }

    private func finish() {
        guard workout.doneSets > 0 else { return }
        Haptics.tap()
        // Terminar en pausa la reanuda antes: la duración no cuenta el tiempo parado.
        if workout.isPaused { workout.togglePause() }
        if workout.doneSets < workout.totalSets { finishIncompleteOpen = true } else { rpeOpen = true }
    }

    /// Píldora de la barra inferior con icono; la dorada es «Finalizar» (la única dorada de la pantalla).
    /// El botón dorado de Hoy («Continuar»): mismo radio, misma letra. Sin series hechas, apagado
    /// en gris (nunca un dorado translúcido).
    private func barLabel(_ title: String, symbol: String, primary: Bool = false, enabled: Bool = true) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.media, style: .continuous)
        return Text(title).font(.apSubhead.weight(.semibold)).lineLimit(1)
        .foregroundStyle(!enabled ? Palette.muted : primary ? Palette.onGold : Palette.foreground)
        .padding(.horizontal, 22)
        .frame(height: 48)
        .background {
            if primary && enabled { GoldFill(shape: shape) } else { shape.fill(Palette.secondary) }
        }
        .contentShape(shape)
    }

    /// «Finalizar» en la barra de abajo, a la derecha del tiempo (como la web).
    private var finishButton: some View {
        Button { finish() } label: {
            if workout.saving {
                BrandLoader(color: Palette.onGold)
                    .frame(width: 120, height: 48)
                    .background(GoldFill(shape: RoundedRectangle(cornerRadius: Radius.media, style: .continuous)))
            } else {
                barLabel("Finalizar", symbol: "checkmark", primary: true, enabled: workout.doneSets > 0)
            }
        }
        .buttonStyle(.plain)
        .disabled(workout.saving || workout.doneSets == 0)
        .accessibilityLabel("Finalizar entrenamiento")
        .keyboardShortcut(.return, modifiers: .command)
    }

    /// Pausa real: congela el tiempo y el descanso y se guarda en el borrador.
    private var pauseButton: some View {
        Button { Haptics.tap(); workout.togglePause() } label: {
            Image(systemName: workout.isPaused ? "play.fill" : "pause.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Palette.foreground)
                .frame(width: 36, height: 48, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(workout.isPaused ? "Reanudar" : "Pausar")
        .accessibilityHint(workout.isPaused ? "Vuelven a correr el tiempo y el descanso" : "Se congelan el tiempo y el descanso")
    }

    /// Pausar · tiempo · Finalizar, igual en las dos vistas; bajo el tiempo, el avance discreto
    /// («3 de 12 series») o «En pausa».
    private var controlBar: some View {
        HStack(spacing: 12) {
            if let end = workout.draft.restEndsAt, !allSetsDone {
                RestTimerRow(end: end, workout: workout)
                    .disabled(workout.isPaused)
                    .opacity(workout.isPaused ? 0.4 : 1)
                    .transition(.opacity)
            } else {
                sessionClock.transition(.opacity)
            }
            finishButton
        }
    }

    private var sessionClock: some View {
        HStack(spacing: 12) {
            pauseButton
            TimelineView(.periodic(from: elapsedClock, by: 1)) { context in
                // Rediseño 12-2026: el tiempo a la izquierda, como las cifras de Hoy (cifra y su línea).
                VStack(alignment: .leading, spacing: 0) {
                    Text(elapsed(context.date))
                        .font(.figure(size: 30)).monospacedDigit()
                        .foregroundStyle(Palette.foreground)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(workout.isPaused ? "En pausa" : seriesProgress)
                        .font(workout.isPaused ? .apFootnote.weight(.semibold) : .apFootnote.monospacedDigit())
                        .foregroundStyle(workout.isPaused ? Palette.foreground : Palette.muted)
                        .contentTransition(.numericText())
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Tiempo de sesión \(elapsed(context.date)), \(workout.isPaused ? "en pausa" : seriesProgress)")
            }
        }
    }

    /// Opciones de la sesión: añadir, cambiar de vista y de detalle; descartar, al final y en rojo.
    private var moreMenu: some View {
        // Rediseño 12-2026: una hoja con la voz de la app en vez del menú del sistema.
        Button { Haptics.tap(); moreOpen = true } label: {
            Image(systemName: "ellipsis").resizable().scaledToFit().frame(width: 24, height: 24).foregroundStyle(Palette.foreground)
                .frame(width: 30, height: 30)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Más acciones")
        .sheet(isPresented: $moreOpen) { moreSheet }
    }

    private var moreSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Entreno").eyebrow()
                Text(sessionTitle).font(.heading(34, relativeTo: .title)).lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.bottom, 20)
            Text("Vista").sectionKicker().padding(.bottom, 4)
            moreRow("Ejercicio a ejercicio", detail: "Uno cada vez, a pantalla completa", on: focusMode) { workoutView = "focus" }
            moreRow("Toda la sesión", detail: "Todos los ejercicios en una lista", on: !focusMode) { workoutView = "list" }
            Text("Series").sectionKicker().padding(.top, 20).padding(.bottom, 4)
            moreRow("Más opciones por serie", detail: "RPE y fallo en cada serie", on: advanced) { advanced.toggle() }
            Spacer(minLength: 16)
            if workout.doneSets > 0 {
                Button {
                    moreOpen = false
                    Task { @MainActor in try? await Task.sleep(for: .milliseconds(350)); finish() }
                } label: { Text("Finalizar entrenamiento") }
                .buttonStyle(.pill)
                .padding(.bottom, 4)
            }
            Button { moreOpen = false; discardOpen = true } label: {
                Text("Descartar entrenamiento").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.destructive)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 8)
        .presentationDetents([.height(workout.doneSets > 0 ? 500 : 440)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.background)
        .presentationCornerRadius(Radius.hero)
    }

    private func moreRow(_ title: String, detail: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button { Haptics.selection(); action() } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground)
                    Text(detail).font(.apFootnote).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 8)
                ZStack {
                    if on {
                        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Palette.gold)
                        Image(systemName: "checkmark").resizable().scaledToFit().frame(width: 13, height: 13).foregroundStyle(Palette.onGold)
                    } else {
                        RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Palette.muted.opacity(0.4), lineWidth: 1.5)
                    }
                }
                .frame(width: 24, height: 24)
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Teclado (‹ › y ±)

    private var orderedFields: [WorkoutField] {
        var out: [WorkoutField] = []
        let indices = focusMode
            ? [min(workout.draft.currentExercise, max(workout.exercises.count - 1, 0))]
            : Array(workout.exercises.indices).filter { !workout.closedExercises.contains($0) }
        for i in indices where workout.exercises.indices.contains(i) {
            let name = workout.exercises[i].name
            for (si, set) in (workout.draft.logs[name] ?? []).enumerated() {
                out.append(WorkoutField(exercise: name, set: si, kind: .weight))
                out.append(WorkoutField(exercise: name, set: si, kind: .reps))
                for di in 0..<(set.drops?.count ?? 0) {
                    out.append(WorkoutField(exercise: name, set: si, kind: .weight, drop: di))
                    out.append(WorkoutField(exercise: name, set: si, kind: .reps, drop: di))
                }
            }
        }
        return out
    }

    private func moveFocus(_ direction: Int) {
        let fields = orderedFields
        guard !fields.isEmpty else { return }
        let current = focus.flatMap { fields.firstIndex(of: $0) }
        let next = min(max((current ?? -1) + direction, 0), fields.count - 1)
        Haptics.selection()
        focus = fields[next]
    }

    private func adjustFocused(_ direction: Int) {
        guard let field = focus else { return }
        let name = field.exercise
        let si = field.set
        guard var sets = workout.draft.logs[name], sets.indices.contains(si) else { return }
        if field.kind == .weight {
            let current = Double(sets[si].weight) ?? 0
            let next = max(0, current + Double(direction) * 2.5)
            sets[si].weight = next > 0 ? String(next) : "0"
        } else {
            let current = sets[si].reps
            sets[si].reps = max(1, current + direction)
        }
        workout.draft.logs[name] = sets
    }

    // MARK: Cabecera de la lista: el nombre grande y el avance por ejercicios

    private var listHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(sessionTitle)
                .font(.heading(44, relativeTo: .largeTitle))
                .lineLimit(2).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            // Avance por ejercicios; el tiempo, las series y «Pausar» viven en la barra de abajo.
            HStack(spacing: 12) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Palette.separator)
                        Rectangle().fill(Palette.gold).frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 2)
                .accessibilityLabel("Avance de la sesión")
                .accessibilityValue("\(Int(progress * 100)) por ciento")
                Text("\(doneExercises) de \(plural(workout.exercises.count, "ejercicio", "ejercicios"))")
                    .font(.apFootnote.monospacedDigit())
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 4).padding(.bottom, 8)
    }

    // MARK: Contenido de la sesión

    @ViewBuilder private var sessionContent: some View {
        if !focusMode { listHeader }
        let currentIdx = min(workout.draft.currentExercise, max(workout.exercises.count - 1, 0))
        if focusMode, let ex = workout.exercises[safe: currentIdx] {
            // Ejercicio a ejercicio: los números arriba, el ejercicio en grande y solo su tabla.
            FocusViewer(workout: workout, index: currentIdx, onAddExercise: { addingExercise = true })
            SessionExerciseCard(workout: workout, exercise: ex, index: currentIdx, userId: userId, focused: true)
                .onAppear { workout.openExercises.insert(currentIdx) }
                .id(ex.id)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal:   .move(edge: .leading).combined(with: .opacity)
                ))
                // En pausa no se anota (como la web): la tabla se atenúa hasta reanudar.
                .disabled(workout.isPaused)
                .opacity(workout.isPaused ? 0.4 : 1)
        } else {
            exerciseCards
                .disabled(workout.isPaused)
                .opacity(workout.isPaused ? 0.4 : 1)
            // En la lista, «Añadir ejercicio» también va al final; en foco, en «···».
            Button { Haptics.selection(); addingExercise = true } label: {
                Label("Añadir ejercicio a esta sesión", systemImage: "plus")
            }
            .buttonStyle(.pillSecondary)
            .disabled(workout.isPaused)
            .padding(.top, 4)
        }
        if let error = workout.saveError {
            Text(error).font(.apFootnote).foregroundStyle(Palette.destructive)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder private var workoutToolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button { Haptics.tap(); workout.persistNow(); onClose(false) } label: {
                HStack(spacing: 2) { Image(systemName: "chevron.left").fontWeight(.semibold); Text("Salir") }
            }
            .foregroundStyle(Palette.foreground)
            .accessibilityHint("El entrenamiento queda guardado")
        }
        .withoutGlass()
        ToolbarItem(placement: .principal) {
            // Solo el nombre de la sesión: el avance vive, discreto, en la barra de abajo.
            if focusMode {
                Text(sessionTitle).font(.apHeadline).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        // «Finalizar» vive en la barra de abajo: arriba solo quedan «Salir» y «···».
        // Terminar arriba, en píldora neutra (como Hevy y Symmetry): acceso rápido sin robar el dorado del pie.
        #if os(iOS)
        ToolbarItem(placement: .topBarTrailing) { finishTopButton }.withoutGlass()
        ToolbarItem(placement: .topBarTrailing) { moreMenu }.withoutGlass()
        #else
        ToolbarItem(placement: .primaryAction) { finishTopButton }
        ToolbarItem(placement: .primaryAction) { moreMenu }
        #endif
    }

    /// «Terminar» arriba: píldora clara, apagada sin series hechas.
    private var finishTopButton: some View {
        Button { finish() } label: {
            Text("Terminar").font(.apSubhead.weight(.semibold))
                .lineLimit(1).fixedSize()
                .foregroundStyle(Palette.background)
                .padding(.horizontal, 14).frame(height: 34)
                .background(Palette.foreground, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(workout.saving || workout.doneSets == 0)
        .opacity(workout.doneSets == 0 ? 0.35 : 1)
        .accessibilityLabel("Terminar entrenamiento")
    }

    // MARK: Pie fijo: descanso + Pausar · tiempo · Finalizar

    /// En el iPhone, mientras se escribe una cifra, la barra del teclado (‹ › y «Listo») ocupa el
    /// sitio de Pausar · tiempo · Finalizar: el teclado no deja sitio para las dos. En el Mac la
    /// barra se queda siempre.
    private var editingField: Bool {
        #if os(iOS)
        focus != nil
        #else
        false
        #endif
    }

    @ViewBuilder private var footer: some View {
        VStack(spacing: 12) {
            // Una sola barra (rediseño 12-2026): a la izquierda el tiempo o, en el descanso, la cuenta
            // atrás con +15 s y Saltar; «Finalizar» siempre a la derecha.
            if !editingField { controlBar }
            if focus != nil {
                HStack(spacing: 8) {
                    Button { moveFocus(-1) } label: {
                        Label("Anterior", systemImage: "chevron.left")
                            .font(.apSubhead.weight(.medium))
                            .padding(.horizontal, 14).frame(height: 40)
                            .background(RaisedFill(shape: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Campo anterior")
                    Button { moveFocus(1) } label: {
                        Label("Siguiente", systemImage: "chevron.right")
                            .font(.apSubhead.weight(.medium))
                            .padding(.horizontal, 14).frame(height: 40)
                            .background(RaisedFill(shape: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Campo siguiente")
                    Spacer(minLength: 0)
                    Button { Haptics.tap(); focus = nil } label: {
                        Text("Listo")
                            .font(.apSubhead.weight(.semibold))
                            .foregroundStyle(Palette.foreground)
                            .padding(.horizontal, 16).frame(height: 40)
                            .background(RaisedFill(shape: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cerrar el teclado")
                }
                .foregroundStyle(Palette.foreground)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: 680)
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        // Barra plana con filo, como las pestañas (sin cristal).
        .background(Palette.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.9), value: workout.draft.restEndsAt)
    }

    // MARK: Resumen final (WorkoutSummary)

    private var summarySheet: some View {
        WorkoutSummaryView(workout: workout, rpe: savedRpe,
                           onSaveRoutine: workout.draft.day.routine_name == CustomRoutines.freeWorkoutName ? { name, exercises in
                               await TrainingRepo.commitRoutine(userId: userId) { CustomRoutines.add($0, name: name, exercises: exercises) }
                           } : nil,
                           routineLimitReached: !CustomRoutines.canAdd(TrainingRepo.cachedPlan(userId: userId) ?? [])) { summaryOpen = false }
            .frame(minWidth: 380)
            #if os(macOS)
            // Solo en el Mac la hoja toma el tamaño del contenido; en el iPhone, un mínimo fijo
            // dejaría «Compartir» fuera de la hoja en pantallas bajas.
            .frame(minHeight: 640)
            #endif
            .presentationDetents([.large])
            .presentationBackground(Palette.card)
    }

    // MARK: Esfuerzo (RPEDialog): mismos textos, escala 1–10 y las dos salidas de la web

    private static let rpeLabels: [Int: String] = [
        1: "Muy fácil", 2: "Muy fácil", 3: "Fácil", 4: "Algo fácil", 5: "Moderado",
        6: "Algo duro", 7: "Duro", 8: "Muy duro", 9: "Casi al fallo", 10: "Al fallo total",
    ]

    private func complete(rpe value: Int?) {
        Haptics.tap()
        Task {
            savedRpe = value
            if await workout.finish(userId: userId, rpe: value) {
                // «Entreno completado» con el tiempo quieto en la pantalla de bloqueo, unos minutos.
                WorkoutActivityController.shared.finish(workout)
                pendingSummary = true
                rpeOpen = false
            }
        }
    }

    // Rediseño 12-2026: la voz de Hoy. Una cifra protagonista, la escala como una regla del 1 al 10
    // (con la zona ideal 7–8 marcada) y el consejo con la raya dorada.
    private var rpeSheet: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Esfuerzo").eyebrow()
                Text("¿Cómo de duro fue?").font(.heading(40, relativeTo: .largeTitle))
                    .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 4)
                    .accessibilityAddTraits(.isHeader)
                Text("Del 1 al 10. Así ajustamos tu próximo plan.")
                    .font(.apSubhead).foregroundStyle(Palette.muted).padding(.top, 2)

                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(rpe)").font(.figure(size: 120))
                        .foregroundStyle(Palette.foreground)
                        .contentTransition(.numericText())
                    Text(Self.rpeLabels[rpe] ?? "").font(.figure(size: 28)).foregroundStyle(Palette.foreground)
                }
                .padding(.top, 20)
                .accessibilityElement(children: .combine)

                // La regla: diez marcas, la elegida en dorado; 7–8 subrayado como zona ideal.
                HStack(spacing: 0) {
                    ForEach(1...10, id: \.self) { value in
                        let selected = value == rpe
                        Button { if !selected { Haptics.selection(); withAnimation(.snappy) { rpe = value } } } label: {
                            VStack(spacing: 8) {
                                Capsule().fill(selected ? Palette.gold : value <= rpe ? Palette.foreground.opacity(0.4) : Palette.foreground.opacity(0.12))
                                    .frame(height: selected ? 28 : 18)
                                    .padding(.horizontal, 3)
                                    .frame(height: 28, alignment: .bottom)
                                Text("\(value)").font(.figure(size: 20)).monospacedDigit()
                                    .foregroundStyle(selected ? Palette.gold : Palette.muted)
                            }
                            .padding(.horizontal, 3)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(value), \((Self.rpeLabels[value] ?? "").lowercased())")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.top, 16)

                HStack(alignment: .top, spacing: 14) {
                    Rectangle().fill(Palette.gold).frame(width: 2)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Apunta a un 7 u 8").font(.apFootnote.weight(.semibold))
                            .foregroundStyle(Palette.muted)
                        Text("Es lo ideal en la mayoría de sesiones. Si llevas tres días seguidos en 9 o 10, tu próximo plan bajará un poco la intensidad.")
                            .font(.apSubhead).foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 28)

                VStack(spacing: 4) {
                    Button { complete(rpe: rpe) } label: {
                        if workout.saving { BrandLoader(color: Palette.onGold) } else { Text("Guardar y completar") }
                    }
                    .buttonStyle(.pill)
                    .disabled(workout.saving)
                    Button { complete(rpe: nil) } label: {
                        Text("Completar sin valorar").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.plain)
                    .disabled(workout.saving)
                }
                .padding(.top, 32)
                if let error = workout.saveError { Text(error).font(.apFootnote).foregroundStyle(Palette.destructive) }
            }
            .padding(.horizontal, 20).padding(.top, 32).padding(.bottom, 16)
        }
        .frame(minWidth: 360)
        .presentationDetents([.large])
        .presentationBackground {
            ZStack {
                Palette.background
                RadialGradient(colors: [Palette.brandGold.opacity(0.14), .clear], center: .topLeading, startRadius: 0, endRadius: 380)
            }
        }
        .interactiveDismissDisabled(true)
    }
}


extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
