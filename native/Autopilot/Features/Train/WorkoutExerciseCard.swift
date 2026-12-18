import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Ejercicio en sesión, como en `WorkoutTracker.tsx`. En foco: foto, nombre grande, controles de técnica
/// y cambio, sugerencia de progresión y tabla de series. En la lista: tarjeta plegable con miniatura,
/// nombre y menú de opciones, con la tabla dentro.
struct SessionExerciseCard: View {
    @ObservedObject var workout: ActiveWorkout
    let exercise: GymExercise
    let index: Int
    let userId: UUID
    /// En «ejercicio a ejercicio» la foto ya está arriba: sin miniatura repetida (como la web).
    var focused = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// El tipo de serie va a un toque en el número (sin opciones avanzadas aparte).
    private let advanced = false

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
                DisclosureChevron().foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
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
    /// Píldora con icono (rediseño 12-2026), como los botones secundarios de Fitness: antes era texto suelto.
    private func actionPill(_ title: String, spoken: String? = nil, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: Self.pillSymbol[title] ?? "circle")
                .labelStyle(.titleAndIcon)
                .font(.apFootnote.weight(.semibold))
                .foregroundStyle(active ? Palette.gold : Palette.foreground)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Capsule().fill(active ? Palette.gold.opacity(0.16) : Palette.secondary))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(spoken ?? title)
    }

    private static let pillSymbol = ["Técnica": "book", "Cambiar": "arrow.triangle.2.circlepath", "Superserie": "link"]

    private var actionPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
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

    /// Qué toca hoy y por qué (sobrecarga progresiva, `Progression.suggestion`): el plan se explica solo.
    private var progressionHint: ProgressionSuggestion? {
        Progression.suggestion(exercise, previous: workout.previous[exercise.name], previousRpe: nil)
    }

    @ViewBuilder private var progressionLine: some View {
        if let hint = progressionHint, !allDone {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: hint.canApply ? "arrow.up.right" : "scope")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(hint.canApply ? Palette.gold : Palette.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hint.headline).font(.apSubhead.weight(.semibold))
                        .foregroundStyle(hint.canApply ? Palette.gold : Palette.foreground)
                    Text(hint.reason).font(.apFootnote).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, focused ? 12 : 6)
            .padding(.bottom, 4)
            .accessibilityElement(children: .combine)
        }
    }

    /// Tabla de series (Serie · Anterior · kg · Reps · ✓) y «Añadir serie».
    private var setTable: some View {
        VStack(spacing: 6) {
            progressionLine
            SetTableHeader(advanced: advanced, inset: focused ? 12 : 6)
            VStack(spacing: 4) {
                ForEach(sets.indices, id: \.self) { si in
                    SetLine(workout: workout, exercise: exercise, index: si, set: sets[si],
                            previous: workout.previous[exercise.name]?[safe: si],
                            isCurrent: si == firstPending)
                }
            }

            // Justo debajo de las series y con ellas (como Symmetry): píldora ancha y centrada, nunca fija.
            Button { Haptics.selection(); workout.addSet(exercise.name) } label: {
                Label("Añadir serie", systemImage: "plus")
                    .font(.apSubhead.weight(.semibold))
                    .foregroundStyle(Palette.foreground)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Palette.secondary, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.pressableCard(scale: 0.98))
            .padding(.top, 10)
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
                        .frame(width: 24, height: 24).background(Palette.gold, in: Circle())
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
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

/// Centro único del popup «¡Esta acción es irreversible!» (como Symmetry): tarjeta centrada en
/// medio de la pantalla, no la hoja de sistema. Se pide desde cualquier sitio con
/// `IrreversibleConfirmCenter.shared.confirm(...)` y se enseña donde esté colocado
/// `.irreversiblePopup()` (la raíz de la app y la de cada hoja a pantalla completa).
@MainActor final class IrreversibleConfirmCenter: ObservableObject {
    static let shared = IrreversibleConfirmCenter()

    struct Request {
        let title: String
        let message: String
        let confirmTitle: String
        let action: () -> Void
    }

    @Published private(set) var request: Request?

    /// Pide confirmación. Si ya hay una pedida, la nueva la sustituye.
    func confirm(title: String = "¡Esta acción es irreversible!", message: String, confirmTitle: String, _ action: @escaping () -> Void) {
        request = Request(title: title, message: message, confirmTitle: confirmTitle, action: action)
    }

    func cancel() { request = nil }

    func perform() {
        let action = request?.action
        request = nil
        action?()
    }
}

/// Tarjeta centrada del popup: fondo oscuro, título y mensaje centrados y dos botones lado a lado
/// (Cancelar en blanco a la izquierda, la acción destructiva en rojo a la derecha), como Symmetry.
private struct IrreversiblePopupCard: View {
    let request: IrreversibleConfirmCenter.Request
    @ObservedObject private var center = IrreversibleConfirmCenter.shared

    var body: some View {
        VStack(spacing: 10) {
            Text(request.title)
                .font(.apBody.weight(.bold))
                .foregroundStyle(Palette.foreground)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(request.message)
                .font(.apSubhead)
                .foregroundStyle(Palette.foreground.opacity(0.72))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button { Haptics.selection(); center.cancel() } label: {
                    Text("Cancelar")
                        .font(.apBody.weight(.semibold))
                        .foregroundStyle(Palette.foreground)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(Palette.secondary, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                }
                .buttonStyle(.pressableCard(scale: 0.97))
                Button { Haptics.warning(); center.perform() } label: {
                    Text(request.confirmTitle)
                        .font(.apBody.weight(.semibold))
                        .foregroundStyle(Palette.destructive)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(Palette.secondary, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
                }
                .buttonStyle(.pressableCard(scale: 0.97))
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, 22).padding(.vertical, 24)
        .frame(maxWidth: 400)
        // Liquid Glass en iOS 26+ (el material del sistema); antes, la tarjeta plana.
        .background { GlassSurface(shape: RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)) }
        .shadow(color: Color.black.opacity(0.35), radius: 24, y: 10)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(request.title) \(request.message)")
    }
}

/// Modificador que enseña el popup centrado sobre la vista donde se coloca. Colocarlo en la raíz
/// de cada contexto (app, hojas de edición) para que siempre salga en medio de la pantalla.
private struct IrreversiblePopupModifier: ViewModifier {
    @ObservedObject private var center = IrreversibleConfirmCenter.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                if let request = center.request {
                    ZStack {
                        // Solo la tarjeta: sin fondo oscuro ni efecto sobre la pantalla.
                        // La capa transparente solo sirve para cancelar tocando fuera.
                        Color.clear
                            .ignoresSafeArea()
                            .contentShape(Rectangle())
                            .onTapGesture { Haptics.selection(); center.cancel() }
                        IrreversiblePopupCard(request: request)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.94)))
                    }
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.85), value: center.request == nil)
    }
}

extension View {
    /// Popup centrado «¡Esta acción es irreversible!» (ver `IrreversibleConfirmCenter`).
    func irreversiblePopup() -> some View { modifier(IrreversiblePopupModifier()) }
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
    @ObservedObject private var light = LightMedia.shared
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var policy = LoopPolicy.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    /// Página visible del carrusel. Se sincroniza en los dos sentidos con el ejercicio actual.
    @State private var page: Int?

    /// La portada deja sitio para las series, como en la referencia maestra de Figma.
    private var mediaHeight: CGFloat {
        #if os(iOS)
        sizeClass == .regular ? 300 : 220
        #else
        300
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
            // Foto del ejercicio dentro de una tarjeta con radio de sistema.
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
            // Entrar en el entreno relee lo administrado en Admin → Ejercicios si toca (sin reinstalar).
            await loops.refreshIfStale()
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
            // Círculo con la figura del ejercicio (como Symmetry): el activo con aro dorado; el resto, atenuado.
            // Como Symmetry: todos a color con su aro fino; el que ves, aro dorado; el hecho, su check.
            WorkoutThumb(url: item.image_url, completed: done && !active, size: 64, muscleGroup: item.muscle_group, inset: 0.12)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(active ? Palette.gold : Palette.muted.opacity(0.3), lineWidth: active ? 2 : 1))
                .frame(width: 64, height: 64)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(i + 1). \(workout.swaps[item.name] ?? item.name)\(done ? ", hecho" : "")")
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// Miniatura circular al final del carrusel, mismo tamaño que los números: abre el mismo selector
    /// que «Añadir ejercicio» del menú «···».
    private var addStep: some View {
        Button { Haptics.selection(); onAddExercise() } label: {
            Image(systemName: "plus").font(.inter(size: 20, weight: .bold))
                .foregroundStyle(Palette.muted)
                .frame(width: 64, height: 64)
                .overlay(Circle().strokeBorder(Palette.muted.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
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
        // La imagen del ejercicio manda (la de la biblioteca o, mientras llega, la que guarda el plan);
        // la figura 3D propia (músculo en dorado, en movimiento) solo si el ejercicio no tiene imagen.
        let own = light.pick(item.name, fallback: loops.images[item.name] ?? item.image_url, scheme: scheme, hero: true)
        let themed = light.hasThemed(item.name, scheme: scheme) || light.hasPlain(item.name)
        let licensed = GymVisual.isLicensed(own) || themed
        let figure = (own ?? "").isEmpty ? ExerciseFigure.image(name: item.name, muscleGroup: item.muscle_group) : nil
        let artwork = ExerciseArtwork.isArtwork(own)
        let photo = (figure ?? own).flatMap(URL.init(string:))
        let clip = figure != nil ? ExerciseFigure.video(name: item.name, muscleGroup: item.muscle_group)
            : photo.map(AnimatedFrames.isAnimated) == true ? nil : loops.video(item.name, plan: item.video_url)
        (themed ? (LightMedia.resolved(scheme) == .light ? Color.white : Color.black) : figure != nil && !licensed ? Color.black : Palette.card)
            .overlay {
                ExerciseLoopView(url: current ? clip : nil, hero: true) {
                    if let url = photo {
                        CachedAsyncImage(url: url, maxSide: MediaSizing.hero) { img in
                            if figure != nil || licensed || artwork { img.resizable().scaledToFit() } else { img.resizable().scaledToFill() }
                        } placeholder: {
                            // Mientras llega (o si no carga) la animación grande, la foto fija del ejercicio,
                            // la misma de la miniatura: nunca un hueco gris vacío.
                            let still = light.pick(item.name, fallback: loops.images[item.name] ?? item.image_url, scheme: scheme, hero: false)
                            if let s = still.flatMap(URL.init(string:)), s != url {
                                CachedAsyncImage(url: s, maxSide: MediaSizing.hero) { $0.resizable().scaledToFit() } placeholder: {
                                    ExerciseSilhouette(muscleGroup: item.muscle_group)
                                        .frame(height: mediaHeight * 0.55).frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                            } else {
                                ExerciseSilhouette(muscleGroup: item.muscle_group)
                                    .frame(height: mediaHeight * 0.55).frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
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
            .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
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
                }

                // Tres cifras en tarjetas, como las de Hoy (profundidad 12-2026).
                HStack(alignment: .top, spacing: 10) {
                    techniqueFigure("Series", "\(exercise.series)").surface(Radius.card)
                    techniqueFigure("Reps", exercise.reps).surface(Radius.card)
                    techniqueFigure("Descanso", exercise.rest).surface(Radius.card)
                }
                .fixedSize(horizontal: false, vertical: true)
                // La técnica (ExerciseTechnique en la web): pasos 1., 2., …; en qué fijarte y qué evitar.
                ExerciseTechniqueView(name: exercise.name, muscleGroup: exercise.muscle_group)
                Button("Cerrar") { dismiss() }.buttonStyle(.pillSecondary)
            }
            .padding(20)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            // «‹» arriba como la ficha de la referencia: la hoja se cierra también sin bajar hasta «Cerrar».
            HStack {
                Button { Haptics.tap(); dismiss() } label: {
                    Image(systemName: "chevron.down").font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.foreground)
                        .frame(width: 40, height: 40).background(Circle().fill(Palette.card))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cerrar")
                Spacer()
            }
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 4)
        }
        .frame(minWidth: 420, minHeight: 520)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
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


/// Miniatura de ejercicio de la sesión: misma apariencia que `ExerciseThumb` (TrainView.swift) y la
/// misma foto de 192 px (`MediaSizing.thumbSide`), decodificada a ese tamaño: la que ya precargó
/// `MediaPrefetch.workout` al empezar, sin volver a la red ni decodificar fotos grandes.
struct WorkoutThumb: View {
    let url: String?
    var completed = false
    var size: CGFloat = 52
    /// Grupo muscular: sin foto, la silueta con ese músculo (nunca un hueco ni un icono repetido).
    var muscleGroup: String? = nil
    /// Clip de técnica: miniatura de lista, siempre quieta (el protagonista animado es el `hero` del
    /// carrusel de arriba, no esta fila).
    var video: URL? = nil
    /// Aire alrededor de la figura (fracción del lado): en un círculo, la figura entera y centrada.
    var inset: CGFloat = 0

    var body: some View {
        ZStack {
            // Fondo neutro y figura entera: máxima fidelidad (sin recorte).
            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(inset > 0 ? Palette.card : Color.clear)
            ExerciseLoopView(url: video, paused: true) {
                if let u = url.flatMap(URL.init(string:)) {
                    CachedAsyncImage(url: u, maxSide: MediaSizing.thumbSide(size)) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
                } else {
                    fallback
                }
            }
            .padding(size * inset)
            if completed { ThumbDoneOverlay() }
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
