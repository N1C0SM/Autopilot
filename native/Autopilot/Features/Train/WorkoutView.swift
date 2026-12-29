import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Campo enfocado en la sesión: identifica el input activo para la barra del teclado.

/// «1 serie» / «3 series»: el plural va con la cifra (como `plural` en `WorkoutTracker.tsx`).
func plural(_ n: Int, _ one: String, _ many: String) -> String {
    "\(NumberText.integer(n)) \(n == 1 ? one : many)"
}

/// Sesión en curso, calcada de `WorkoutTracker.tsx`: barra «Salir · sesión · ···», los ejercicios
/// numerados y el que toca en grande (ejercicio a ejercicio) o tarjetas plegables (toda la sesión)
/// con la tabla Serie · Anterior · kg · Reps · ✓, el tiempo total arriba y, cuando toca descansar,
/// una cápsula inferior con el temporizador, ±15 s y saltar.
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
    @State private var rpe = 7
    /// Esfuerzo guardado al cerrar (nil = «Completar sin valorar esfuerzo»): lo enseña el resumen.
    @State private var savedRpe: Int?
    @State private var summaryOpen = false
    /// Campo numérico enfocado: mueve la barra del teclado (anterior/siguiente, ± y «Listo»)
    /// y permite centrar la serie sin que el teclado la tape.
    @State private var addingExercise = false
    /// Vista elegida en «···» o en Ajustes: lista de toda la sesión (por defecto) o ejercicio a ejercicio.
    @AppStorage("workout-view") private var workoutView = "list"
    @AppStorage("workout-layout") private var workoutLayout = "rows"
    private var focusMode: Bool { workoutView == "focus" }
    /// RPE, bajadas, calentamiento y fallo: ocultos por defecto para que anotar sea serie, kg y reps.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    /// Ancla fija para que cambios de borrador mientras se edita no reinicien la fase del reloj.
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
        ScrollViewReader { proxy in
            sessionScroll
                .onChange(of: workout.draft.currentExercise) { _, next in
                    guard !focusMode, !workout.isTour, workout.exercises.indices.contains(next) else { return }
                    Task {
                        try? await Task.sleep(for: .milliseconds(150))
                        withAnimation(reduceMotion ? nil : .smooth(duration: 0.45)) { proxy.scrollTo(workout.exercises[next].id, anchor: .top) }
                    }
                }
        }
    }

    private var sessionScroll: some View {
        ScrollView {
            // Columna centrada de 680 en iPad y Mac, como Hoy y Nutrición (y la web ancha).
            Group {
                if workout.isTour {
                    // En el recorrido, todo pintado desde el principio: la tortuga busca los controles.
                    VStack(alignment: .leading, spacing: 12) { sessionContent }.tourScroll()
                } else {
                    LazyVStack(alignment: .leading, spacing: 12) { sessionContent }
                }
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

    /// Avance discreto del diálogo para terminar antes: «3 de 12 series» (como `seriesProgress` en la web).
    private var allSetsDone: Bool { workout.totalSets > 0 && workout.doneSets >= workout.totalSets }

    private var seriesProgress: String {
        "\(NumberText.integer(workout.doneSets)) de \(plural(workout.totalSets, "serie", "series"))"
    }

    private var finishIncompleteMessage: String {
        "Llevas \(seriesProgress). Puedes terminar ahora y guardar lo hecho, o seguir entrenando."
    }

    private func handleFinishIncompleteDismiss() {
        if pendingRPE { pendingRPE = false; finishNow() }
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
            #if os(iOS)
            NumberKeyBar()
            #endif
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.35, dampingFraction: 0.9), value: workout.draft.restEndsAt)
        .screenBackground()
        .task {
            // En el hilo principal (sin `async let`, que corría fuera de él): la Live Activity arranca
            // al instante (no espera a nada) y las fotos se piden antes de llegar al primer ejercicio.
            if !workout.isTour { WorkoutActivityController.shared.track(workout, title: sessionTitle) }
            MediaTiming.begin("Entreno")
            prefetchWorkout()                                       // fotos del plan ya en memoria
            await ExerciseLoops.shared.load(workout.exercises.map(\.name)) // biblioteca
            // La Activity nace antes de que la biblioteca de ejercicios termine de cargar. Renovamos
            // ahora la miniatura con la foto administrada y publicamos el estado para redibujar la isla.
            if !workout.isTour { WorkoutActivityController.shared.refreshThumbnail(for: workout) }
            prefetchWorkout()                                       // reemplaza con URLs mejores
        }
        .navigationTitle(workout.draft.day.routine_name?.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? workout.draft.day.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        #endif
        .toolbar { workoutToolbar }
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
        .onDisappear { if !workout.isTour { WorkoutActivityController.shared.stopTracking() } }
        .onReceive(NotificationCenter.default.publisher(for: .finishWorkout), perform: handleFinishWorkout)
        .onReceive(NotificationCenter.default.publisher(for: .skipRest), perform: handleSkipRest)
        .onReceive(NotificationCenter.default.publisher(for: .restPlus), perform: handleRestPlus)
        .onReceive(NotificationCenter.default.publisher(for: .restMinus), perform: handleRestMinus)
        .onReceive(NotificationCenter.default.publisher(for: .liveRestPlus), perform: handleLiveRestPlus)
        .onReceive(NotificationCenter.default.publisher(for: .liveCompleteSet), perform: handleLiveCompleteSet)
        .onReceive(NotificationCenter.default.publisher(for: .liveNudge), perform: handleLiveNudge)
    }

    private func finish() {
        guard workout.doneSets > 0 else { return }
        Haptics.tap()
        // Terminar en pausa la reanuda antes: la duración no cuenta el tiempo parado.
        if workout.isPaused { workout.togglePause() }
        // Sin la pregunta «¿Cómo de duro fue?» (sobraba): se guarda y se va directo al resumen.
        if workout.doneSets < workout.totalSets { finishIncompleteOpen = true } else { finishNow() }
    }

    /// «05:12» o «1:05:12»; en pausa se queda quieto.
    private func elapsed(_ now: Date) -> String {
        let reference = workout.draft.pausedAt ?? now
        let total = max(0, Int(reference.timeIntervalSince(workout.draft.startedAt)))
        let h = total / 3600, m = (total % 3600) / 60, sec = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }

    /// «Finalizar» arriba a la derecha (como Symmetry): la única acción dorada de la pantalla.
    private var finishButton: some View {
        Button { finish() } label: {
            if workout.saving { BrandLoader(color: Palette.onPrimary) }
            else { Text("Finalizar").fontWeight(.semibold).foregroundStyle(workout.doneSets > 0 ? Palette.onPrimary : Palette.muted) }
        }
        .prominentBarButton()
        .disabled(workout.saving || workout.doneSets == 0)
        .accessibilityLabel("Finalizar entrenamiento")
        .keyboardShortcut(.return, modifiers: .command)
    }

    /// Tiempo total del entreno arriba; tocarlo pausa/reanuda, sin iconos añadidos.
    private var headerClock: some View {
        Button { Haptics.tap(); workout.togglePause() } label: {
            TimelineView(.periodic(from: elapsedClock, by: 1)) { context in
                Text(elapsed(context.date))
                    .font(.apHeadline.monospacedDigit())
                    .foregroundStyle(workout.isPaused ? Palette.muted : Palette.foreground)
                    .contentTransition(.numericText())
                    .lineLimit(1).fixedSize()
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(workout.isPaused ? "Tiempo en pausa. Reanudar" : "Tiempo de sesión. Pausar")
        .accessibilityHint(workout.isPaused ? "Vuelven a correr el tiempo y el descanso" : "Se congelan el tiempo y el descanso")
    }

    private var resting: Bool { workout.draft.restEndsAt != nil && !allSetsDone }

    @ViewBuilder private var controlBar: some View {
        if let end = workout.draft.restEndsAt, !allSetsDone {
            RestTimerRow(end: end, workout: workout).tourTarget(workout.isTour ? "rest" : nil)
                .disabled(workout.isPaused)
                .opacity(workout.isPaused ? 0.4 : 1)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: Cabecera de la lista: el nombre y tres datos que cambian con cada serie (como la web)

    private var listHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(workout.draft.day.day_title?.nilIfEmpty ?? sessionTitle).font(.apTitle1).lineLimit(2).accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 12) {
                stat("Volumen", "\(NumberText.grouped(workout.volumeKg)) kg")
                stat("Series", "\(workout.doneSets) de \(workout.totalSets)")
                stat("Ejercicios", "\(doneExercises) de \(workout.exercises.count)")
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.secondary)
                    Capsule().fill(Palette.brandGold).frame(width: geo.size.width * progress)
                }
            }
            .frame(height: 3)
            .accessibilityLabel("Avance de la sesión")
            .accessibilityValue("\(Int(progress * 100)) por ciento")
        }
        .padding(.horizontal, 4).padding(.bottom, 4)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.apCaption).foregroundStyle(Palette.muted)
            Text(value).font(.apHeadline.monospacedDigit()).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Contenido de la sesión

    @ViewBuilder private var sessionContent: some View {
        if !workout.isTour, let challenge = workout.challenge { ChallengeStrip(challenge: challenge, met: workout.challengeMet) }
        if !focusMode { listHeader }
        let currentIdx = min(workout.draft.currentExercise, max(workout.exercises.count - 1, 0))
        if focusMode, !workout.exercises.isEmpty {
            // Ejercicio a ejercicio: el avance, una sola tarjeta por ejercicio que se desliza entera y lo que viene después.
            FocusViewer(workout: workout, index: currentIdx, userId: userId, onAddExercise: { addingExercise = true })
                // En pausa no se anota (como la web): se atenúa hasta reanudar.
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
        // Cabecera como Symmetry: minimizar y tiempo total a la izquierda, «Finalizar» a la derecha.
        // Nada de líneas ni menús: la vista se elige en Ajustes y descartar va al final del entreno.
        ToolbarItem(placement: .cancellationAction) {
            Button { Haptics.tap(); workout.persistNow(); onClose(false) } label: { Image(systemName: "chevron.down") }
            .tint(Palette.foreground)
            .accessibilityLabel("Minimizar")
            .accessibilityHint("El entrenamiento sigue guardado")
        }
        ToolbarItem(placement: .cancellationAction) { headerClock }
        // Sin título en medio: el ejercicio ya se nombra en grande debajo y así nada se aprieta.
        ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        #if os(iOS)
        ToolbarItem(placement: .topBarTrailing) { finishButton }
        #else
        ToolbarItem(placement: .primaryAction) { finishButton }
        #endif
    }

    // MARK: Pie fijo

    @ViewBuilder private var footer: some View {
        // El descanso aparece en su cápsula; con todo hecho, terminar queda bajo el pulgar.
        if resting || allSetsDone {
            Group {
                if allSetsDone {
                    Button { finish() } label: {
                        if workout.saving { BrandLoader(color: Palette.onPrimary) } else { Text("Terminar entreno") }
                    }
                    .buttonStyle(PillButtonStyle(kind: .primary, height: 54)).disabled(workout.saving)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                } else { controlBar }
            }
            .frame(maxWidth: 680)
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 12)
            .frame(maxWidth: .infinity)
            // Sin bloque: los controles flotan sobre el contenido, con solo un fundido corto encima.
            .background(alignment: .top) {
                LinearGradient(colors: [Palette.background.opacity(0), Palette.background.opacity(0.9)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 28)
                    .offset(y: -28)
                    .allowsHitTesting(false)
            }
        }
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

    private func finishNow() {
        Haptics.tap()
        Task {
            savedRpe = nil
            if await workout.finish(userId: userId, rpe: nil) {
                WorkoutActivityController.shared.finish(workout)
                summaryOpen = true
            }
        }
    }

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
                Text("¿Cómo de duro fue?").font(.heading(40, relativeTo: .largeTitle))
                    .lineLimit(1).minimumScaleFactor(0.6)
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

                // Lo que acabas de hacer: la pregunta no cae en el vacío.
                HStack(spacing: 6) {
                    Text("\(workout.doneSets) \(workout.doneSets == 1 ? "serie" : "series")")
                    Text("·")
                    Text("\(workout.exercises.count) \(workout.exercises.count == 1 ? "ejercicio" : "ejercicios")")
                    if workout.volumeKg > 0 {
                        Text("·")
                        Text("\(NumberText.grouped(workout.volumeKg)) kg")
                    }
                }
                .font(.apFootnote.monospacedDigit())
                .foregroundStyle(Palette.muted)
                .padding(.top, 6)

                // La regla: diez marcas, la elegida en dorado; 7–8 subrayado como zona ideal.
                HStack(spacing: 0) {
                    ForEach(1...10, id: \.self) { value in
                        let selected = value == rpe
                        Button { if !selected { Haptics.selection(); withAnimation(.snappy) { rpe = value } } } label: {
                            VStack(spacing: 8) {
                                Capsule().fill(selected ? Palette.brandGold : value <= rpe ? Palette.foreground.opacity(0.4) : Palette.foreground.opacity(0.12))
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

                HStack {
                    Text("Fácil")
                    Spacer()
                    Text("Al fallo")
                }
                .font(.apFootnote)
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 3)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Apunta a un 7 u 8").font(.apHeadline)
                    Text("Es lo ideal en la mayoría de sesiones. Si llevas tres días seguidos en 9 o 10, tu próximo plan bajará un poco la intensidad.")
                        .font(.apSubhead).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
                .padding(.top, 28)

                VStack(spacing: 4) {
                    Button { complete(rpe: rpe) } label: {
                        if workout.saving { BrandLoader(color: Palette.onPrimary) } else { Text("Guardar y completar") }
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
        .presentationBackground(Palette.background)
        .interactiveDismissDisabled(true)
    }
}


extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
