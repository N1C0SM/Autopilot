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
        #if os(iOS)
        ToolbarItem(placement: .topBarTrailing) { moreMenu }.withoutGlass()
        #else
        ToolbarItem(placement: .primaryAction) { moreMenu }
        #endif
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
                            .foregroundStyle(Palette.gold)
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

/// Ejercicio en sesión, como en `WorkoutTracker.tsx`. En foco: el nombre grande (Title 1) con su
/// línea en gris y «···», y debajo solo su tabla de series en una tarjeta. En la lista: tarjeta
/// plegable con la miniatura numerada, el nombre, «···» y la tabla dentro. Lo secundario (técnica,
/// cambiar y superserie) vive detrás de «···».
struct SessionExerciseCard: View {
    @ObservedObject var workout: ActiveWorkout
    let exercise: GymExercise
    let index: Int
    let userId: UUID
    /// En «ejercicio a ejercicio» la foto ya está arriba: sin miniatura repetida (como la web).
    var focused = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("workout-advanced") private var advanced = false

    private var sets: [SetLog] { workout.draft.logs[exercise.name] ?? [] }
    private var allDone: Bool { !sets.isEmpty && sets.allSatisfy(\.done) }
    /// Desplegado por defecto (se anota sin pulsar antes); en la lista se puede plegar.
    private var isOpen: Bool { focused || !workout.closedExercises.contains(index) }
    /// El primer ejercicio con series pendientes: su número va en dorado.
    private var isCurrentExercise: Bool {
        workout.exercises.firstIndex { ex in
            let s = workout.draft.logs[ex.name] ?? []
            return s.isEmpty || !s.allSatisfy(\.done)
        } == index
    }
    private var firstPending: Int? { sets.firstIndex { !$0.done } }
    private var displayName: String { workout.swaps[exercise.name] ?? exercise.name }
    /// El siguiente de la lista, con el que se puede hacer superserie.
    private var nextExerciseName: String? {
        guard let i = workout.exercises.firstIndex(where: { $0.name == exercise.name }), i + 1 < workout.exercises.count else { return nil }
        let next = workout.exercises[i + 1].name
        return workout.swaps[next] ?? next
    }
    @State private var technique = false
    @State private var exerciseMenuOpen = false
    @ObservedObject private var loops = ExerciseLoops.shared
    /// Celebración breve al completar todas las series del ejercicio.
    @State private var justCompleted = false
    @State private var swapSheet = false
    @State private var swapOptions: [String] = []

    private var indexBadge: some View {
        Text("\(index + 1)")
            .font(.apFootnote.weight(.bold).monospacedDigit())
            .foregroundStyle(allDone || isCurrentExercise ? Palette.background : Palette.foreground)
            .frame(width: 24, height: 24)
            .background(allDone || isCurrentExercise ? Palette.gold : Palette.secondary, in: Circle())
            .overlay(Circle().strokeBorder(Palette.card, lineWidth: 2))
            .offset(x: -6, y: -6)
            .accessibilityHidden(true)
    }

    /// Lo secundario, detrás de «···»: técnica, cambiar y superserie (como el «···» del ejercicio en la web).
    private var exerciseMenu: some View {
        // Rediseño 12-2026: hoja de la app en vez del menú del sistema.
        Button { Haptics.tap(); exerciseMenuOpen = true } label: {
            Image(systemName: "ellipsis").resizable().scaledToFit().frame(width: 24, height: 24).foregroundStyle(Palette.foreground)
                .frame(width: 30, height: 30)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("Opciones de \(displayName)")
        .sheet(isPresented: $exerciseMenuOpen) { exerciseMenuSheet }
    }

    private var exerciseMenuSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Ejercicio \(index + 1)").eyebrow()
                Text(displayName).font(.heading(30, relativeTo: .title)).lineLimit(2).minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.bottom, 16)
            menuRow("Técnica", detail: "Cómo se hace y qué trabaja") { technique = true }
            if !allDone {
                menuRow("Cambiar ejercicio", detail: "Por una alternativa; tus series se mantienen") { Task { await openSwapSheet() } }
            }
            if workout.supersetPosition(of: exercise.name) != nil {
                menuRow("Quitar de la superserie", detail: "Vuelve a ir por separado", gold: true) {
                    Haptics.selection(); workout.toggleSuperset(exercise.name)
                }
            } else if let next = nextExerciseName {
                menuRow("Superserie", detail: "Con \(next)") { Haptics.selection(); workout.toggleSuperset(exercise.name) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.top, 28)
        .presentationDetents([.height(360)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.background)
        .presentationCornerRadius(Radius.hero)
    }

    private func menuRow(_ title: String, detail: String, gold: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            exerciseMenuOpen = false
            // La hoja se cierra antes de abrir la siguiente.
            Task { @MainActor in try? await Task.sleep(for: .milliseconds(350)); action() }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.heading(22, relativeTo: .title3))
                        .foregroundStyle(gold ? Palette.gold : Palette.foreground)
                    Text(detail).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// En foco: el nombre grande con su línea en gris y, debajo, las acciones del ejercicio como
    /// píldoras a la vista (técnica, cambiar y superserie) en vez de escondidas en «···».
    private var focusedHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            exerciseInfo
            actionPills
        }
    }

    /// Técnica, cambiar y superserie: la misma píldora compacta que ya usa el pie del entreno
    /// (descanso −15 s/+15 s/Saltar), para que el estilo sea uno solo en toda la pantalla.
    /// Rediseño 12-2026: acciones como las etiquetas de la app (mayúsculas pequeñas y espaciadas), sin
    /// iconos ni cajas; la activa (superserie puesta) en dorado. `spoken` es lo que oye VoiceOver.
    private func actionPill(_ title: String, spoken: String? = nil, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.apFootnote.weight(.bold))
                .foregroundStyle(active ? Palette.gold : Palette.foreground.opacity(0.85))
                .lineLimit(1)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(spoken ?? title)
    }

    private var actionPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                actionPill("Técnica") { Haptics.tap(); technique = true }
                if !allDone {
                    actionPill("Cambiar", spoken: "Cambiar ejercicio") { Task { await openSwapSheet() } }
                }
                if workout.supersetPosition(of: exercise.name) != nil {
                    actionPill("Superserie", spoken: "Quitar superserie", active: true) { Haptics.selection(); workout.toggleSuperset(exercise.name) }
                } else if let next = nextExerciseName {
                    actionPill("Superserie", spoken: "Superserie con \(next)") { Haptics.selection(); workout.toggleSuperset(exercise.name) }
                }
            }
        }
    }

    /// En la lista: toca la cabecera (miniatura y nombre) para plegar o desplegar.
    private var listHeader: some View {
        HStack(spacing: 2) {
            Button(action: toggleOpen) {
                HStack(spacing: 12) {
                    // Sin check ni chapa encima (rediseño 12-2026): lo hecho lo dicen las series en dorado.
                    WorkoutThumb(url: exercise.image_url, completed: false, muscleGroup: exercise.muscle_group,
                                 video: loops.video(exercise.name, plan: exercise.video_url))
                    exerciseInfo
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint(isOpen ? "Pliega sus series" : "Despliega sus series")
            exerciseMenu
            Image(systemName: "chevron.down").font(.inter(size: 15, weight: .semibold))
                .foregroundStyle(Palette.muted)
                .rotationEffect(.degrees(isOpen ? 180 : 0))
                .frame(width: 28, height: 44)
                .contentShape(Rectangle())
                .onTapGesture(perform: toggleOpen)
                .accessibilityHidden(true)
        }
        .padding(.leading, 12).padding(.trailing, 4).padding(.vertical, 10)
        .frame(minHeight: 72)
    }

    private func toggleOpen() {
        Haptics.selection()
        withAnimation(reduceMotion ? nil : .snappy) { workout.toggleCollapsed(index) }
    }

    /// Nombre, «En lugar de…», «4 series · 10 reps · 90 s» y la superserie, como la web.
    private var exerciseInfo: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(displayName)
                .font(focused ? .heading(34, relativeTo: .title) : .apHeadline)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(allDone && !focused ? Palette.muted : Palette.foreground)
                .accessibilityAddTraits(focused ? .isHeader : [])
            if workout.swaps[exercise.name] != nil {
                Text("En lugar de \(exercise.name)").font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
            }
            HStack(spacing: 8) {
                Text("\(plural(exercise.series, "serie", "series")) · \(exercise.reps) reps · \(exercise.rest)")
                    .font((focused ? Font.apSubhead : Font.apFootnote).monospacedDigit())
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.85)
                if let pos = workout.supersetPosition(of: exercise.name) {
                    // Rediseño 12-2026: la superserie como etiqueta dorada, sin cápsula.
                    Text("Superserie \((pos.members.firstIndex(of: exercise.name) ?? 0) + 1)/\(pos.members.count)")
                        .font(.apFootnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Palette.muted)
                        .fixedSize()
                }
            }
        }
    }

    /// Tabla de series (Serie · Anterior · kg · Reps · ✓) y «Añadir serie».
    private var setTable: some View {
        VStack(spacing: 6) {
            SetTableHeader(advanced: advanced, inset: focused ? 12 : 6)
            VStack(spacing: 4) {
                ForEach(sets.indices, id: \.self) { si in
                    SetLine(workout: workout, exercise: exercise, index: si, set: sets[si],
                            previous: workout.previous[exercise.name]?[safe: si],
                            isCurrent: si == firstPending)
                }
            }
            // Rediseño 12-2026: las series entre filos, sin tarjeta.
            .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }

            Button { workout.addSet(exercise.name) } label: {
                Text("+ Añadir serie")
                    .font(.apSubhead.weight(.semibold))
                    .foregroundStyle(Palette.gold)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
    }

    var body: some View {
        Group {
            if focused {
                VStack(alignment: .leading, spacing: 16) {
                    focusedHeader
                    setTable
                }
                .padding(.top, 4)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    listHeader
                    // Desplegado por defecto: cero fricción para anotar (nada de tocar dos veces).
                    if isOpen {
                        setTable.padding(.horizontal, 8).padding(.bottom, 12)
                    }
                }
                // Profundidad (12-2026): cada ejercicio en su tarjeta.
                .surface(Radius.card)
                .overlay(alignment: .leading) {
                    // Aviso breve (1,2 s) al completar: la raya dorada de la app; sin animación con Reduce Motion.
                    Rectangle().fill(Palette.gold.opacity(justCompleted ? 1 : 0)).frame(width: 3).padding(.vertical, 12)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: justCompleted)
                        .allowsHitTesting(false)
                }
            }
        }
        .sensoryFeedback(.success, trigger: allDone) { _, done in done }
        .onChange(of: allDone) { _, done in
            guard done else { justCompleted = false; return }
            withAnimation(reduceMotion ? nil : .snappy) { justCompleted = true }
            if focused, workout.exercises.indices.contains(index) {
                let count = workout.exercises.count
                let candidates = Array((index + 1)..<count) + Array(0..<index)
                if let next = candidates.first(where: { candidate in
                    let pending = workout.draft.logs[workout.exercises[candidate].name] ?? []
                    return pending.isEmpty || !pending.allSatisfy(\.done)
                }) {
                    workout.draft.currentExercise = next
                    workout.openExercises.insert(next)
                    workout.persist()
                }
            }
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) { justCompleted = false }
            }
        }
        .contextMenu {
            Button { technique = true } label: { Label("Ver técnica", systemImage: "info.circle") }
            Button { Task { await openSwapSheet() } } label: { Label("Cambiar ejercicio", systemImage: "arrow.left.arrow.right") }
            if workout.supersetPosition(of: exercise.name) != nil {
                Button { Haptics.selection(); workout.toggleSuperset(exercise.name) } label: { Label("Quitar de la superserie", systemImage: "link") }
            } else if let next = nextExerciseName {
                Button { Haptics.selection(); workout.toggleSuperset(exercise.name) } label: {
                    Label("Superserie con \(next)", systemImage: "link")
                }
            }
            Divider()
            Button { Haptics.tap(); workout.addSet(exercise.name) } label: { Label("Añadir serie", systemImage: "plus") }
            if allDone {
                Button { Haptics.tap(); sets.indices.forEach { si in workout.update(exercise.name, set: si) { $0.done = false } } } label: {
                    Label("Desmarcar todas las series", systemImage: "arrow.uturn.backward")
                }
            } else {
                Button { Haptics.success(); sets.indices.forEach { si in workout.update(exercise.name, set: si) { $0.done = true } } } label: {
                    Label("Marcar todas las series", systemImage: "checkmark.circle")
                }
            }
        }
        .sheet(isPresented: $technique) { TechniqueSheet(exercise: exercise) }
        .sheet(isPresented: $swapSheet) { swapSheetContent }
        .task(id: exercise.name) { loops.want(exercise.name) }
    }

    private func openSwapSheet() async {
        if let group = exercise.muscle_group {
            swapOptions = await ExerciseSwapOptions.options(for: group).filter { $0 != exercise.name }
        }
        Haptics.tap()
        swapSheet = true
    }

    private func applySwap(_ name: String?) {
        Haptics.selection()
        workout.swap(exercise.name, to: name, userId: userId)
        swapSheet = false
    }

    private var swapSheetContent: some View {
        VStack(spacing: 0) {
            // Rediseño 12-2026: la cabecera de la app (antetítulo + titular condensado), a la izquierda.
            VStack(alignment: .leading, spacing: 4) {
                Text("Cambiar ejercicio").eyebrow()
                Text("Alternativas").font(.heading(34, relativeTo: .title))
                    .accessibilityAddTraits(.isHeader)
                Text("Tus series se mantienen.").font(.apSubhead).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 28).padding(.horizontal, 20)
            ScrollView {
                VStack(spacing: 0) {
                    if workout.swaps[exercise.name] != nil {
                        swapRow("Volver a \(exercise.name)", gold: true) { applySwap(nil) }
                    }
                    ForEach(swapOptions, id: \.self) { name in
                        swapRow(name, selected: workout.swaps[exercise.name] == name) { applySwap(name) }
                    }
                    if swapOptions.isEmpty {
                        // Las alternativas ya se cargaron al abrir: sin ninguna, el mismo aviso que la web.
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Sin alternativas").font(.heading(22, relativeTo: .title3))
                            Text("Sigue con este ejercicio: aún no hay otro equivalente en la biblioteca.")
                                .font(.apSubhead).foregroundStyle(Palette.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 20)
                    }
                }
                .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }
                .padding(.horizontal, 20).padding(.top, 16)
            }
            Button("Cerrar") { Haptics.tap(); swapSheet = false }.buttonStyle(.pillSecondary).padding(20)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Palette.background)
    }

    private func swapRow(_ title: String, selected: Bool = false, gold: Bool = false, action: @escaping () -> Void) -> some View {
        Button { action() } label: {
            HStack(spacing: 12) {
                Text(title).font(.apBody).multilineTextAlignment(.leading)
                    .foregroundStyle(gold ? Palette.gold : Palette.foreground)
                Spacer(minLength: 8)
                if selected {
                    Image(systemName: "checkmark").resizable().scaledToFit().frame(width: 13, height: 13).foregroundStyle(Palette.onGold)
                        .frame(width: 24, height: 24).background(Palette.gold, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Hoja de confirmación (Drawer de la web): título, texto, acción principal y «Seguir entrenando».
struct ChoiceSheet: View {
    let title: String
    let message: String
    let primary: String
    let destructive: Bool
    /// Salida sin hacer nada («Seguir entrenando» en el entreno, «Cancelar» al borrar una rutina).
    var cancel: String = "Seguir entrenando"
    var onPrimary: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text(title).font(.heading(30, relativeTo: .title2)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Text(message).font(.apSubhead).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            Button(primary) { Haptics.tap(); onPrimary() }
                .buttonStyle(destructive ? .pillDestructive : .pill)
                .padding(.top, 8)
            Button(cancel) { Haptics.selection(); onCancel() }
                .font(.apHeadline).foregroundStyle(Palette.foreground).frame(maxWidth: .infinity, minHeight: 50)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 12)
        .presentationDetents([.height(320)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.background)
    }
}

/// Ejercicio a ejercicio, como el visor de `WorkoutTracker.tsx`: los ejercicios numerados arriba (el
/// que ves con aro dorado, los hechos con su check) y el ejercicio en grande debajo, en una portada
/// de 28 (desliza para cambiar): su clip en bucle sobre la foto o, sin foto, su músculo en la
/// silueta. La ficha de técnica, a un toque en la esquina de la foto.
struct FocusViewer: View {
    @ObservedObject var workout: ActiveWorkout
    let index: Int
    /// Abre el mismo selector que «Añadir ejercicio» del menú «···» (la miniatura «+» al final del carrusel).
    var onAddExercise: () -> Void
    @ObservedObject private var loops = ExerciseLoops.shared
    @ObservedObject private var policy = LoopPolicy.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    /// Página visible del carrusel. Se sincroniza en los dos sentidos con el ejercicio actual.
    @State private var page: Int?

    /// Alto del ejercicio en grande: como `aspect-[16/10] max-h-[32dvh]` (y 340 en ancho) de la web.
    private var mediaHeight: CGFloat {
        #if os(iOS)
        sizeClass == .regular ? 340 : 230
        #else
        340
        #endif
    }

    private func go(_ i: Int) {
        guard workout.exercises.indices.contains(i), i != workout.draft.currentExercise else { return }
        workout.draft.currentExercise = i
        workout.openExercises.insert(i)
        workout.persist()
        Haptics.selection()
    }

    var body: some View {
        let ex = workout.exercises[index]
        VStack(spacing: 12) {
            // Los ejercicios numerados: tocar uno lo abre; deslizar la foto hace lo mismo.
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(workout.exercises.indices, id: \.self) { i in
                            step(i).id(i)
                        }
                        addStep
                    }
                    .padding(.vertical, 2)
                }
                .onAppear { proxy.scrollTo(index, anchor: .center) }
                .onChange(of: index) { _, new in
                    withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(new, anchor: .center) }
                }
            }

            // Carrusel paginado nativo: al deslizar, la página sigue al dedo y encaja sola
            // (sin gestos que esperan al final del arrastre). Una foto por ejercicio.
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(Array(workout.exercises.enumerated()), id: \.element.id) { i, item in
                        photoPage(item, current: i == index)
                            .containerRelativeFrame(.horizontal)
                            .id(i)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page)
            .frame(height: mediaHeight)
            .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
            .onAppear { if page == nil { page = index } }
            // Deslizar cambia de ejercicio sin rehacer la vista entera: solo la tarjeta de abajo.
            .onChange(of: page) { _, new in
                guard let new, new != index else { return }
                go(new)
            }
            // Tocar un número (o el ajuste de VoiceOver) mueve el carrusel con una animación corta.
            .onChange(of: index) { _, new in
                guard page != new else { return }
                withAnimation(reduceMotion ? nil : .snappy) { page = new }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(workout.swaps[ex.name] ?? ex.name). Desliza para cambiar de ejercicio")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: go(index + 1)
                case .decrement: go(index - 1)
                default: break
                }
            }
            .task(id: index) {
                // Las fotos vecinas ya están decodificadas: el deslizamiento no espera a la red.
                let urls = [-1, 0, 1].compactMap { offset -> URL? in
                    guard workout.exercises.indices.contains(index + offset) else { return nil }
                    return workout.exercises[index + offset].image_url.flatMap(URL.init(string:))
                }
                ImageCache.shared.prefetch(urls, maxSide: MediaSizing.hero)
                preloadNext()
            }
        }
        .task {
            await loops.load(workout.exercises.map(\.name))
            preloadNext()
        }
    }

    /// Un número del carrusel: el que ves con aro dorado, los hechos con su check sobre el tinte
    /// dorado y el resto en gris. 44 pt, como el círculo de la web.
    private func step(_ i: Int) -> some View {
        let item = workout.exercises[i]
        let sets = workout.draft.logs[item.name] ?? []
        let done = !sets.isEmpty && sets.allSatisfy(\.done)
        let active = i == index
        return Button { go(i) } label: {
            Group {
                // Hecho: su número en dorado, sin check encima.
                Text("\(i + 1)").font(.figure(size: 24)).monospacedDigit()
            }
            // Rediseño 12-2026: tira fina como la semana de Hoy; el activo con raya dorada, sin burbujas.
            .foregroundStyle(active ? Palette.foreground : done ? Palette.gold : Palette.muted)
            .frame(width: 44, height: 44)
            .overlay(alignment: .bottom) { Rectangle().fill(active ? Palette.gold : .clear).frame(width: 22, height: 2) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(i + 1). \(workout.swaps[item.name] ?? item.name)\(done ? ", hecho" : "")")
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// Miniatura circular al final del carrusel, mismo tamaño que los números: abre el mismo selector
    /// que «Añadir ejercicio» del menú «···».
    private var addStep: some View {
        Button { Haptics.selection(); onAddExercise() } label: {
            Image(systemName: "plus").font(.inter(size: 17, weight: .bold))
                .foregroundStyle(Palette.muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Añadir ejercicio a esta sesión")
    }

    /// El siguiente ejercicio ya tiene el principio de su vídeo cargado: pasar a él es instantáneo
    /// (como `preloadExerciseLoop` en la web). Con la foto fija (reducir movimiento…), nada.
    private func preloadNext() {
        guard policy.allows(reduceMotion: reduceMotion),
              let next = LoopRules.next(after: index, total: workout.exercises.count) else { return }
        let item = workout.exercises[next]
        if let url = loops.video(item.name, plan: item.video_url) { ExerciseLoopPool.shared.preload(url) }
    }

    /// Una página del carrusel: la foto del ejercicio a todo el visor (1000 px, la que precargó el
    /// inicio del entreno) o, sin foto, la silueta con su músculo. El ejercicio actual se mueve encima
    /// en bucle (mudo, sin controles) en cuanto su primer fotograma está listo; sin vídeo, la foto
    /// sola. Como la web.
    /// La foto va en un `overlay` del fondo: así «rellenar» se recorta al tamaño de la página y no
    /// invade la foto vecina del carrusel.
    @ViewBuilder private func photoPage(_ item: GymExercise, current: Bool) -> some View {
        // La figura 3D propia (músculo en dorado, en movimiento) manda sobre la foto, como en la web.
        let own = loops.images[item.name] ?? item.image_url
        let licensed = GymVisual.isLicensed(own)
        let figure = licensed ? nil : ExerciseFigure.image(name: item.name, muscleGroup: item.muscle_group)
        let photo = (figure ?? own).flatMap(URL.init(string:))
        let clip = figure != nil ? ExerciseFigure.video(name: item.name, muscleGroup: item.muscle_group)
            : photo.map(AnimatedFrames.isAnimated) == true ? nil : loops.video(item.name, plan: item.video_url)
        (figure != nil && !licensed ? Color.black : Palette.card)
            .overlay {
                ExerciseLoopView(url: current ? clip : nil, hero: true) {
                    if let url = photo {
                        CachedAsyncImage(url: url, maxSide: MediaSizing.hero) { img in
                            if figure != nil || licensed { img.resizable().scaledToFit() } else { img.resizable().scaledToFill() }
                        } placeholder: { Palette.card }
                    } else {
                        // Mismo tratamiento que `groupTile` en ExerciseLibraryView: un tamaño fijo
                        // (aquí proporcional al alto del héroe, no un padding plano) centrado en toda
                        // la caja, nunca flotando en una esquina.
                        ExerciseSilhouette(muscleGroup: item.muscle_group)
                            .frame(height: mediaHeight * 0.55)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .clipped()
    }
}

/// Alternativas por grupo muscular: cada tarjeta pedía su lista al aparecer (varias consultas
/// repetidas al abrir la sesión). Ahora se comparten por grupo, con dedupe de la petición en vuelo.
private final class ExerciseSwapCache: @unchecked Sendable {
    static let shared = ExerciseSwapCache()

    private let lock = NSLock()
    private var values: [String: (names: [String], at: Date)] = [:]
    private var inflight: [String: Task<[String], Never>] = [:]
    private let ttl: TimeInterval = 10 * 60

    func cached(_ group: String) -> [String]? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = values[group], Date().timeIntervalSince(entry.at) < ttl else { return nil }
        return entry.names
    }

    func store(_ names: [String], group: String) {
        lock.lock(); defer { lock.unlock() }
        values[group] = (names, Date())
    }

    func inflight(_ group: String) -> Task<[String], Never>? {
        lock.lock(); defer { lock.unlock() }
        return inflight[group]
    }

    func setInflight(_ task: Task<[String], Never>, group: String) {
        lock.lock(); defer { lock.unlock() }
        inflight[group] = task
    }

    func clearInflight(group: String) {
        lock.lock(); defer { lock.unlock() }
        inflight[group] = nil
    }
}

/// Alternativas del mismo músculo para «Cambiar ejercicio» (como `ExerciseSwap` en la web): la hoja
/// de la tarjeta las pide aquí, compartidas por grupo y sin repetir la petición en vuelo.
enum ExerciseSwapOptions {
    static func options(for group: String) async -> [String] {
        let cache = ExerciseSwapCache.shared
        if let hit = cache.cached(group) { return hit }
        let task: Task<[String], Never>
        if let existing = cache.inflight(group) {
            task = existing
        } else {
            task = Task { await fetchOptions(for: group) }
            cache.setInflight(task, group: group)
        }
        let names = await task.value
        cache.clearInflight(group: group)
        cache.store(names, group: group)
        return names
    }

    private static func fetchOptions(for group: String) async -> [String] {
        struct E: Decodable { let name: String }
        let rows: [E] = (try? await Backend.client.from("exercises").select("name")
            .eq("muscle_group", value: group).limit(40).execute().value) ?? []
        return rows.map(\.name)
    }
}

/// Ficha de técnica del ejercicio (ExerciseFocus): imagen o vídeo, series, reps, descanso y músculo.
struct TechniqueSheet: View {
    let exercise: GymExercise
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var loops = ExerciseLoops.shared
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // El mismo héroe que la ficha de la biblioteca: el clip en bucle sobre su foto, la foto o,
                // sin foto, la silueta con su músculo; nunca un bloque vacío.
                ExerciseHeroMedia(
                    name: exercise.name,
                    image: loops.images[exercise.name] ?? exercise.image_url,
                    video: loops.video(exercise.name, plan: exercise.video_url)?.absoluteString,
                    muscleGroup: exercise.muscle_group
                )
                // Rediseño 12-2026, la voz de la app: el grupo como antetítulo y el nombre condensado.
                VStack(alignment: .leading, spacing: 4) {
                    if let g = exercise.muscle_group { Text(g).eyebrow() }
                    Text(exercise.name).font(.heading(34, relativeTo: .title))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }

                // Mapa muscular: mismo comportamiento que en la web (MuscleMap.tsx)
                let muscles = musclesForExercise(name: exercise.name, muscleGroup: exercise.muscle_group)
                if !muscles.primary.isEmpty {
                    // Sin el mapa de silueta (rediseño 12-2026): los músculos como texto, con la voz de la app.
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Músculos").eyebrow()
                            Text(muscles.primary.joined(separator: ", ")).font(.heading(24, relativeTo: .title2))
                            if !muscles.synergists.isEmpty {
                                Text("Sinergistas: \(muscles.synergists.joined(separator: ", "))")
                                    .font(.apSubhead).foregroundStyle(Palette.muted)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 14)
                    .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }
                }

                // Tres cifras en tarjetas, como las de Hoy (profundidad 12-2026).
                HStack(alignment: .top, spacing: 10) {
                    techniqueFigure("Series", "\(exercise.series)").surface(Radius.card)
                    techniqueFigure("Reps", exercise.reps).surface(Radius.card)
                    techniqueFigure("Descanso", exercise.rest).surface(Radius.card)
                }
                .fixedSize(horizontal: false, vertical: true)
                Button("Cerrar") { dismiss() }.buttonStyle(.pillSecondary)
            }
            .padding(20)
        }
        .frame(minWidth: 420, minHeight: 520)
        .presentationDetents([.large])
        .presentationBackground(Palette.background)
        .task { await loops.load([exercise.name]) }
    }

    private func techniqueFigure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).eyebrow()
            Text(value).font(.figure(size: 28)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 12).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Columnas de la tabla de series, como la web: Serie · Anterior · kg · Reps · ✓ (y RPE con «Más
/// opciones por serie»). Mismos anchos que `SET_GRID`: 32 · 64 · 1fr · 1fr · 44.
enum SetGrid {
    static let number: CGFloat = 32
    static let previous: CGFloat = 64
    static let check: CGFloat = 44
    static let rpe: CGFloat = 44
    static let spacing: CGFloat = 8
}

/// Cabecera de la tabla de series (oculta a VoiceOver: cada campo ya dice qué es).
struct SetTableHeader: View {
    let advanced: Bool
    /// Margen lateral para alinear con las filas: el de cada fila (6) y, en foco, el de la tarjeta.
    var inset: CGFloat = 6

    var body: some View {
        HStack(spacing: SetGrid.spacing) {
            Text("Serie").frame(width: SetGrid.number)
            Text("Anterior").frame(width: SetGrid.previous)
            Text("kg").frame(maxWidth: .infinity)
            Text("Reps").frame(maxWidth: .infinity)
            if advanced { Text("RPE").frame(width: SetGrid.rpe) }
            Image(systemName: "checkmark").font(.inter(size: 12, weight: .semibold)).frame(width: SetGrid.check)
        }
        .font(.apCaption.weight(.medium))
        .lineLimit(1).minimumScaleFactor(0.7)
        .foregroundStyle(Palette.muted)
        .padding(.horizontal, inset)
        .accessibilityHidden(true)
    }
}

/// Fila de serie como Hevy: número («C» si es de calentamiento), la serie anterior, kg, reps y el
/// círculo de hecha. Hecha, la fila entera se tiñe de dorado; la actual lleva un filo dorado.
struct SetLine: View {
    @ObservedObject var workout: ActiveWorkout
    let exercise: GymExercise
    let index: Int
    let set: SetLog
    let previous: SetLog?
    let isCurrent: Bool

    private var isWarmup: Bool { self.set.isWarmup == true }
    @AppStorage("workout-advanced") private var advanced = false

    /// «62,5 × 10» con espacios finos que no se parten, como la web.
    private var previousText: String {
        guard let previous, previous.done else { return "—" }
        let weight = previous.weight.isEmpty ? "—" : previous.weight.replacingOccurrences(of: ".", with: ",")
        return "\(weight)\u{202F}×\u{202F}\(previous.reps)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: SetGrid.spacing) {
            Group {
                if isWarmup {
                    // Calentamiento: «C» en gris (se guarda aparte de tus cifras).
                    Text("C")
                        .font(.apHeadline)
                        .foregroundStyle(isCurrent ? Palette.gold : Palette.muted)
                } else {
                    Text("\(index + 1)")
                        .font(.apHeadline.monospacedDigit())
                        .foregroundStyle(self.set.failure == true ? Palette.destructive : (isCurrent ? Palette.gold : Palette.muted))
                        .overlay(alignment: .bottom) {
                            if self.set.failure == true {
                                Circle().fill(Palette.destructive).frame(width: 4, height: 4).offset(y: 5)
                            }
                        }
                }
            }
            .frame(width: SetGrid.number)
            .accessibilityHidden(true)
            Text(previousText)
                .font(.apCaption.monospacedDigit()).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: SetGrid.previous)
                .accessibilityLabel(previous?.done == true
                    ? "Anterior: \(previous!.weight.replacingOccurrences(of: ".", with: ",")) por \(previous!.reps)"
                    : "Sin serie anterior")
            NumberField(value: set.weight,
                        placeholder: (previous?.weight.nilIfEmpty ?? exercise.weight.nilIfEmpty ?? "kg").replacingOccurrences(of: ".", with: ","),
                        decimal: true, done: set.done,
                        ghost: isWarmup || (!set.done && previous?.done == true && set.weight == previous?.weight)) { v in
                workout.update(exercise.name, set: index) { $0.weight = v }
            }
                .accessibilityLabel("Peso de la serie \(index + 1) de \(exercise.name)\(isWarmup ? ", calentamiento" : "")")
            NumberField(value: set.reps > 0 ? String(set.reps) : "",
                        placeholder: String(exercise.repsTarget),
                        decimal: false, done: set.done,
                        ghost: isWarmup || (!set.done && previous?.done == true && set.reps == previous?.reps)) { v in
                if let n = Int(v) { workout.update(exercise.name, set: index) { $0.reps = n } }
            }
                .accessibilityLabel("Repeticiones de la serie \(index + 1) de \(exercise.name)")
            if advanced {
            Menu {
                ForEach(6...10, id: \.self) { v in
                    Button("RPE \(v)") {
                        Haptics.selection()
                        workout.update(exercise.name, set: index) { $0.rpe = v }
                    }
                }
                if set.rpe != nil {
                    Divider()
                    Button("Quitar RPE", role: .destructive) {
                        workout.update(exercise.name, set: index) { $0.rpe = nil }
                    }
                }
            } label: {
                Text(set.rpe.map(String.init) ?? "—")
                    .font(.apFootnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(set.rpe == nil ? Palette.muted : Palette.gold)
                    .contentTransition(.numericText())
                    .frame(width: 40, height: 32)
                    .background(set.rpe == nil ? Palette.secondary : Palette.gold.opacity(0.16), in: Capsule())
                    .frame(width: SetGrid.rpe, height: 44)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .accessibilityLabel("RPE de la serie \(index + 1) de \(exercise.name)")
            .accessibilityValue(set.rpe.map { "\($0) de 10" } ?? "sin definir")
            }
            // ✓: marca la serie (bajadas incluidas) y arranca el descanso.
            Button { workout.toggleDone(exercise, set: index) } label: {
                ZStack {
                    // El mismo check cuadrado que las comidas (rediseño 12-2026).
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(set.done ? (isWarmup ? Palette.muted : Palette.gold) : Palette.secondary)
                    Image(systemName: "checkmark").font(.inter(size: 16, weight: .bold))
                        .foregroundStyle(set.done ? Palette.onGold : Palette.muted)
                        .scaleEffect(set.done ? 1 : 0.85)
                        .animation(A11y.reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.6), value: set.done)
                }
                .frame(width: 36, height: 36)
                .frame(width: SetGrid.check, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(set.done ? "Desmarcar" : "Marcar") serie \(index + 1) de \(exercise.name)")
        }
        // Bajadas del dropset: dentro de la misma serie, sin descanso.
        ForEach(Array((set.drops ?? []).enumerated()), id: \.offset) { di, drop in
            HStack(spacing: SetGrid.spacing) {
                Image(systemName: "arrow.down.right").font(.inter(size: 13)).foregroundStyle(Palette.muted).frame(width: SetGrid.number)
                    .accessibilityHidden(true)
                Color.clear.frame(width: SetGrid.previous, height: 1)
                NumberField(value: drop.weight, placeholder: "kg", decimal: true, done: set.done) { v in
                    workout.updateDrop(exercise.name, set: index, drop: di) { $0.weight = v }
                }
                    .accessibilityLabel("Peso de la bajada \(di + 1) de la serie \(index + 1)")
                NumberField(value: drop.reps > 0 ? String(drop.reps) : "", placeholder: "reps", decimal: false, done: set.done) { v in
                    if let n = Int(v) { workout.updateDrop(exercise.name, set: index, drop: di) { $0.reps = n } }
                }
                    .accessibilityLabel("Repeticiones de la bajada \(di + 1) de la serie \(index + 1)")
                if advanced { Color.clear.frame(width: SetGrid.rpe, height: 1) }
                Button { workout.removeDrop(exercise.name, set: index, drop: di) } label: {
                    Image(systemName: "xmark").font(.inter(size: 11, weight: .bold)).frame(width: 26, height: 26).background(Palette.secondary, in: Circle())
                        .frame(width: SetGrid.check, height: 44)
                }
                .buttonStyle(.plain).foregroundStyle(Palette.muted)
                .accessibilityLabel("Quitar la bajada \(di + 1) de la serie \(index + 1)")
            }
        }
        if isCurrent && advanced {
            HStack(spacing: 8) {
                Button { Haptics.tap(); workout.addDrop(exercise.name, set: index) } label: {
                    Label("Bajada", systemImage: "arrow.down.right").font(.apSubhead.weight(.medium)).lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RaisedFill(shape: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)))
                }
                .accessibilityLabel("Añadir una bajada a la serie \(index + 1)")
                Button { Haptics.selection(); workout.toggleWarmup(exercise.name, set: index) } label: {
                    Label("Calentamiento", systemImage: isWarmup ? "flame.fill" : "flame").font(.apSubhead.weight(.medium)).lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(isWarmup ? Palette.gold : Palette.foreground)
                        .background { if isWarmup { Capsule().fill(Palette.gold.opacity(0.15)) } else { RaisedFill(shape: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)) } }
                }
                .accessibilityLabel("\(isWarmup ? "Quitar" : "Marcar") la serie \(index + 1) como calentamiento")
                .accessibilityAddTraits(isWarmup ? .isSelected : [])
                Button { Haptics.selection(); workout.update(exercise.name, set: index) { $0.failure = (set.failure == true) ? nil : true } } label: {
                    Label("Fallo", systemImage: "bolt.fill").font(.apSubhead.weight(.medium)).lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(set.failure == true ? Palette.destructive : Palette.foreground)
                        .background { if set.failure == true { Capsule().fill(Palette.destructive.opacity(0.15)) } else { RaisedFill(shape: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)) } }
                }
                .accessibilityLabel("\(set.failure == true ? "Quitar" : "Marcar") la serie \(index + 1) como llevada al fallo")
                .accessibilityAddTraits(set.failure == true ? .isSelected : [])
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.foreground)
            .padding(.leading, SetGrid.number + SetGrid.spacing)
        }
        if isWarmup && isCurrent {
            Text("Calentamiento: se guarda aparte de tus cifras.").font(.apFootnote).foregroundStyle(Palette.muted)
                .padding(.leading, SetGrid.number + SetGrid.spacing)
        }
        }
        .padding(.horizontal, 6).padding(.vertical, 6)
        // Rediseño 12-2026: la serie activa con una raya dorada a la izquierda (no un recuadro) y la hecha
        // con un dorado muy tenue; el filo de abajo como el resto de listas.
        .background(set.done && !isWarmup ? Palette.gold.opacity(0.07) : .clear)
        .overlay(alignment: .leading) { Rectangle().fill(isCurrent && !set.done ? Palette.gold : .clear).frame(width: 2) }
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 1) }
        .animation(A11y.reduceMotion ? nil : .easeOut(duration: 0.3), value: set.done)
        .accessibilityAction(named: "Quitar serie") { workout.removeSet(exercise.name, at: index) }
        .contextMenu {
            Button(role: .destructive) { Haptics.warning(); workout.removeSet(exercise.name, at: index) } label: {
                Label("Quitar serie", systemImage: "trash")
            }
            Button { Haptics.selection(); workout.toggleWarmup(exercise.name, set: index) } label: {
                Label(isWarmup ? "Quitar calentamiento" : "Marcar como calentamiento", systemImage: "flame")
            }
            Button { Haptics.selection(); workout.update(exercise.name, set: index) { $0.failure = (set.failure == true) ? nil : true } } label: {
                Label(set.failure == true ? "Quitar fallo" : "Marcar al fallo", systemImage: "bolt.fill")
            }
            if set.done {
                Button { Haptics.tap(); workout.toggleDone(exercise, set: index) } label: {
                    Label("Desmarcar serie", systemImage: "arrow.uturn.backward")
                }
            }
        }
    }
}

/// Celda numérica de la tabla (`NUMBER_FIELD` en la web): 44 pt, gris, 14 pt de radio y cifra
/// tabular. En una serie hecha queda sin caja sobre el tinte dorado; la cifra que repite la de la
/// sesión anterior (o la de calentamiento) va en gris hasta que la cambias.
///
/// Mantiene su propio texto mientras se escribe y avisa al modelo 350 ms después de la última
/// pulsación. Antes cada tecla publicaba la sesión entera (JSON incluido) y redibujaba todas las
/// series: era el principal tirón al anotar kg/reps.
struct NumberField: View {
    /// Valor del modelo, ya formateado a texto.
    let value: String
    let placeholder: String
    let decimal: Bool
    var done = false
    var ghost = false
    var onCommit: (String) -> Void

    @State private var text: String
    @State private var commitTask: Task<Void, Never>?
    @FocusState private var focused: Bool

    init(value: String, placeholder: String, decimal: Bool, done: Bool = false, ghost: Bool = false, onCommit: @escaping (String) -> Void) {
        self.value = value
        self.placeholder = placeholder
        self.decimal = decimal
        self.done = done
        self.ghost = ghost
        self.onCommit = onCommit
        _text = State(initialValue: value)
    }

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .multilineTextAlignment(.center)
            .font(.figure(size: 22)).monospacedDigit()
            .foregroundStyle(ghost && !focused ? Palette.muted : Palette.foreground)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(done && !focused ? Color.clear : (focused ? Palette.accent : Palette.fieldSurface),
                        in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).strokeBorder(Palette.gold.opacity(0.4), lineWidth: 1)
                }
            }
            #if os(iOS)
            .keyboardType(decimal ? .decimalPad : .numberPad)
            #endif
            .focused($focused)
            #if os(iOS)
            // Ajuste rápido sobre el teclado (solo el campo activo): ±2,5 kg o ±1 rep, y «Listo».
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    if focused {
                        keyStep(decimal ? "−2,5" : "−1", by: decimal ? -2.5 : -1)
                        keyStep(decimal ? "+2,5" : "+1", by: decimal ? 2.5 : 1)
                        Spacer()
                        Button { focused = false } label: {
                            Text("Listo").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.gold)
                        }
                    }
                }
            }
            #endif
            .onChange(of: text) { _, newValue in scheduleCommit(newValue) }
            .onChange(of: focused) { _, isFocused in if !isFocused { commitNow() } }
            .onChange(of: value) { _, newValue in
                // El modelo cambió desde fuera (p. ej. «Aplicar» progresión): sincroniza sin editar.
                guard !focused, text != newValue else { return }
                commitTask?.cancel()
                commitTask = nil
                text = newValue
            }
            .onDisappear { commitNow() }
    }

    private func keyStep(_ title: String, by delta: Double) -> some View {
        Button {
            let base = Double((text.isEmpty ? placeholder : text).replacingOccurrences(of: ",", with: ".")) ?? 0
            let v = max(0, base + delta)
            text = decimal
                ? (v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ","))
                : String(Int(v))
            Haptics.selection()
        } label: {
            Text(title).font(.figure(size: 20)).monospacedDigit().foregroundStyle(Palette.foreground)
                .frame(minWidth: 56, minHeight: 36)
        }
        .accessibilityLabel(delta > 0 ? "Sumar \(title.dropFirst())" : "Restar \(title.dropFirst())")
    }

    private func scheduleCommit(_ newValue: String) {
        commitTask?.cancel()
        let commit = onCommit
        commitTask = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            commit(newValue)
        }
    }

    private func commitNow() {
        commitTask?.cancel()
        commitTask = nil
        onCommit(text)
    }
}

/// Miniatura de ejercicio de la sesión: misma apariencia que `ExerciseThumb` (TrainView.swift) y la
/// misma foto de 192 px (`MediaSizing.thumbSide`), decodificada a ese tamaño: la que ya precargó
/// `MediaPrefetch.workout` al empezar, sin volver a la red ni decodificar fotos grandes.
private struct WorkoutThumb: View {
    let url: String?
    var completed = false
    var size: CGFloat = 52
    /// Grupo muscular: sin foto, la silueta con ese músculo (nunca un hueco ni un icono repetido).
    var muscleGroup: String? = nil
    /// Clip de técnica: miniatura de lista, siempre quieta (el protagonista animado es el `hero` del
    /// carrusel de arriba, no esta fila).
    var video: URL? = nil

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(Color.clear)
            ExerciseLoopView(url: video, paused: true) {
                if let u = url.flatMap(URL.init(string:)) {
                    CachedAsyncImage(url: u, maxSide: MediaSizing.thumbSide(size)) { $0.resizable().scaledToFill() } placeholder: { Palette.secondary }
                } else {
                    fallback
                }
            }
            if completed {
                Color.black.opacity(0.5)
                Image(systemName: "checkmark").font(.inter(.headline).weight(.bold)).foregroundStyle(Palette.gold)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .accessibilityHidden(true)
    }

    private var fallback: some View {
        ExerciseSilhouette(muscleGroup: muscleGroup)
            .padding(.vertical, size * 0.1)
            .opacity(completed ? 0.6 : 1)
    }
}

/// Descanso, fijo encima de la barra de abajo y sin tapar las series (como la web): la cuenta atrás
/// («1:24», en Big Shoulders) con «Descanso», una barra dorada tranquila que se vacía y −15 s, +15 s
/// y «Saltar». Al llegar a cero, aviso háptico y fuera.
struct RestTimerRow: View {
    let end: Date
    @ObservedObject var workout: ActiveWorkout

    private func stepButton(_ title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.apSubhead.weight(.semibold).monospacedDigit())
                .foregroundStyle(Palette.foreground)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(label)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            // En pausa el descanso se congela en la marca de pausa.
            let left = max(0, Int(end.timeIntervalSince(workout.draft.pausedAt ?? ctx.date).rounded(.up)))
            let target = max(workout.restTarget, 1)
            let progress = min(1.0, Double(left) / Double(target))

            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(left / 60):\(String(format: "%02d", left % 60))")
                            .font(.figure(size: 34))
                            .foregroundStyle(Palette.gold)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .contentTransition(.numericText(countsDown: true))
                            .transaction { $0.animation = nil }
                        Text("Descanso").font(.apCaption.weight(.bold))
                            
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1).truncationMode(.tail)
                            .layoutPriority(-1)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Palette.separator)
                            Rectangle().fill(Palette.gold).frame(width: geo.size.width * progress)
                                .animation(A11y.reduceMotion ? nil : .linear(duration: 1), value: progress)
                        }
                    }
                    .frame(height: 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 2)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(left == 1 ? "Descanso, queda 1 segundo" : "Descanso, quedan \(left) segundos")

                stepButton("Saltar", label: "Saltar descanso") { Haptics.tap(); workout.skipRest() }
            }
            .frame(maxWidth: .infinity)
            .onChange(of: left == 0) { _, done in if done { Haptics.success(); workout.skipRest() } }
            // Un descanso que ya acabó (p. ej. al volver a la app) no se queda en «0:00».
            .onAppear { if workout.draft.pausedAt == nil, end <= Date() { workout.skipRest() } }
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}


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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// El confeti solo se lanza una vez por resumen (y nunca con «Reducir movimiento»).
    @State private var confettiDone = false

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
        workout.previous.values.joined().filter { $0.done && $0.isWarmup != true }
            .reduce(0) { $0 + Double($1.reps) * (Double($1.weight.replacingOccurrences(of: ",", with: ".")) ?? 0) }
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
            pager
            saveRoutine
            shareButton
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
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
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
                RadialGradient(colors: [Palette.brandGold.opacity(0.22), .clear], center: .bottom, startRadius: 0, endRadius: 220)
            }
        }
        .overlay(alignment: .top) { BrandMark(size: 26).padding(.top, 20).accessibilityHidden(true) }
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
                Rectangle()
                    .fill(i == page ? Palette.gold : Palette.foreground.opacity(0.25))
                    .frame(width: i == page ? 20 : 8, height: 2)
                    .frame(width: 28, height: 44)
                    .contentShape(Rectangle())
                    .onTapGesture { Haptics.selection(); withAnimation(reduceMotion ? nil : .snappy) { page = i } }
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
        Group {
            if let shareURL {
                ShareLink(item: shareURL) { Text("Compartir") }
            } else {
                Button {} label: { Text("Compartir") }.disabled(true)
            }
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
    @MainActor
    private func renderStory(photo: PlatformImage?) -> URL? {
        let card = WorkoutShareCard(
            variant: currentPage == .muscles ? .musculos : .resumen,
            title: workout.draft.day.title, date: dateLabel, volumeKg: volume, sets: workout.doneSets,
            exercises: completedExercises, records: workout.records, muscles: muscles, muscleCounts: muscleCounts,
            previousVolumeKg: previousVolume, photo: photo,
            durationSeconds: workout.finishedAt != nil ? workout.duration : nil
        )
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
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("autopilot-entreno.png")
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
    enum Variant { case resumen, musculos }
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
    /// Foto real de un ejercicio hecho (ya descargada: el render no espera a la red).
    var photo: PlatformImage? = nil
    /// Duración real (sin pausas), para la cifra de apoyo «Minutos».
    var durationSeconds: TimeInterval? = nil

    /// Volumen de hoy, o las series si es peso corporal: nunca «0 kg».
    private var hero: (label: String, value: String, unit: String) {
        volumeKg > 0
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
            if variant == .resumen, let photo {
                ShareStoryPhoto(image: photo)
            } else {
                figures
            }
            ShareStoryLine(text: "Completado · \(date)", y: ShareStory.eyebrow, size: 32 / ShareStory.scale, weight: .bold, color: Palette.gold, kicker: true)
            ShareStoryLine(text: title.isEmpty ? "Sesión de hoy" : title, y: ShareStory.title, size: 76 / ShareStory.scale, weight: .heavy, display: true)
            ShareStoryLine(text: subtitle, y: ShareStory.subtitle, size: 38 / ShareStory.scale, weight: .medium, color: ShareStory.secondary)
            ShareStoryLine(text: hero.label, y: ShareStory.heroLabel, size: 32 / ShareStory.scale, weight: .semibold, color: ShareStory.secondary)
            ShareStoryFigure(value: hero.value, unit: hero.unit, baseline: ShareStory.hero, size: ShareStory.heroSize)
            if let highlight { ShareStoryCapsule(label: highlight, y: ShareStory.highlight) }
            ShareStoryStats(stats: ShareStory.workoutStats(volumeKg: volumeKg, sets: sets, exercises: exercises,
                                                           muscles: muscles.count, durationSeconds: durationSeconds))
            ShareStorySignature()
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
    }

    /// Los músculos como barras doradas (rediseño 12-2026, sin siluetas): el más trabajado manda la escala.
    private var figures: some View {
        let sorted = muscles.sorted { (muscleCounts[$0] ?? 0) > (muscleCounts[$1] ?? 0) }.prefix(5)
        let top = max(muscleCounts.values.max() ?? 1, 1)
        let inner = ShareStory.width - ShareStory.side * 2
        return VStack(alignment: .leading, spacing: 28 / ShareStory.scale) {
            if sorted.isEmpty {
                BrandMark(size: 160 / ShareStory.scale).opacity(0.5).frame(maxWidth: .infinity)
            }
            ForEach(Array(sorted), id: \.self) { m in
                let v = muscleCounts[m] ?? 0
                VStack(alignment: .leading, spacing: 12 / ShareStory.scale) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(m).font(ShareStory.font(30 / ShareStory.scale, .bold)).tracking(30 / ShareStory.scale * 0.12)
                            .foregroundStyle(ShareStory.body)
                        Spacer()
                        Text(NumberText.decimal(v, digits: v.rounded() == v ? 0 : 1))
                            .font(.figure(size: 40 / ShareStory.scale)).foregroundStyle(v >= 3 ? Palette.gold : ShareStory.secondary)
                    }
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.white.opacity(0.10))
                        Rectangle().fill(v >= 3 ? Palette.gold : Palette.gold.opacity(0.45)).frame(width: inner * v / top)
                    }
                    .frame(width: inner, height: 8 / ShareStory.scale)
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
