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
    /// La figura en movimiento, dentro de la misma tarjeta.
    var media: AnyView?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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
            .background(allDone || isCurrentExercise ? Palette.brandGold : Palette.secondary, in: Circle())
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
                    Text(detail).font(.apFootnote).foregroundStyle(Palette.muted).rowLine()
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
        // Rediseño 12-2026 (menos ruido): el nombre manda; técnica, cambiar y superserie van al «···».
        HStack(alignment: .top, spacing: 8) {
            exerciseInfo
            Spacer(minLength: 0)
            exerciseMenu.padding(.top, 2)
        }
    }

    /// En la lista: toca la cabecera (miniatura y nombre) para plegar o desplegar.
    private var listHeader: some View {
        HStack(spacing: 2) {
            Button(action: toggleOpen) {
                HStack(spacing: 12) {
                    // Sin check ni chapa encima (rediseño 12-2026): lo hecho lo dicen las series en dorado.
                    // La misma figura que en la tira de «uno a uno», en su ficha clara.
                    if BundledFigure.slug(displayName) != nil { HueTile(exercises: [displayName], size: 52) }
                    else {
                        WorkoutThumb(url: loops.images[displayName] ?? exercise.image_url, muscleGroup: exercise.muscle_group,
                                     video: loops.video(exercise.name, plan: exercise.video_url))
                    }
                    exerciseInfo
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint(isOpen ? "Pliega sus series" : "Despliega sus series")
            exerciseMenu
            Button(action: toggleOpen) {
                Image(systemName: "chevron.down").font(.inter(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                    .frame(width: 28, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
                .font(focused ? .apTitle2 : .apHeadline)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(allDone && !focused ? Palette.muted : Palette.foreground)
                .accessibilityAddTraits(focused ? .isHeader : [])
            if workout.swaps[exercise.name] != nil {
                Text("En lugar de \(exercise.name)").font(.apFootnote).foregroundStyle(Palette.muted).rowLine()
            }
            HStack(spacing: 8) {
                Text("\(plural(exercise.series, "serie", "series")) · \(exercise.reps) reps · \(exercise.rest)")
                    .font((focused ? Font.apSubhead : Font.apFootnote).monospacedDigit())
                    .foregroundStyle(Palette.muted)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.85)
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
        guard workout.advice else { return nil }
        return Progression.suggestion(exercise, previous: workout.previous[exercise.name], previousRpe: nil)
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
    /// ¿Hay sesión anterior de este ejercicio? Sin ella, la columna «Anterior» sobra.
    private var hasPrevious: Bool { workout.previous[exercise.name]?.contains(where: \.done) == true }

    /// Alguna serie marcada sin kilos: se dice cómo cuenta (`WorkoutTracker` en la web).
    @ViewBuilder private var noWeightHint: some View {
        if sets.contains(where: { $0.done && $0.isWarmup != true && $0.weight.trimmingCharacters(in: .whitespaces).isEmpty }) {
            Text("Sin kilos cuenta como récord de repeticiones.").font(.apFootnote).foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.top, 8)
        }
    }

    @ViewBuilder private var setTable: some View {
        if focused { focusedSetTable } else { listSetTable }
    }

    /// En foco: las series dentro de la misma tarjeta que el nombre, la actual resaltada y «Añadir serie» al pie.
    private var focusedSetTable: some View {
        VStack(spacing: 10) {
            progressionLine
            VStack(spacing: 0) {
                SetTableHeader(advanced: advanced, inset: 6, showPrevious: hasPrevious)
                    .padding(.bottom, 6)
                VStack(spacing: 0) {
                    ForEach(sets.indices, id: \.self) { si in
                        SetLine(workout: workout, exercise: exercise, index: si, set: sets[si],
                                previous: workout.previous[exercise.name]?[safe: si],
                                isCurrent: si == firstPending, showPrevious: hasPrevious, raised: true)
                    }
                }
                noWeightHint
                Button { Haptics.selection(); workout.addSet(exercise.name) } label: { Label("Añadir serie", systemImage: "plus") }
                    .buttonStyle(PillButtonStyle(kind: .secondary, height: 44))
                    .padding(.top, 12).padding(.bottom, 16)
            }
        }
    }

    private var listSetTable: some View {
        VStack(spacing: 6) {
            progressionLine
            SetTableHeader(advanced: advanced, inset: 6, showPrevious: hasPrevious)
            VStack(spacing: 0) {
                ForEach(sets.indices, id: \.self) { si in
                    SetLine(workout: workout, exercise: exercise, index: si, set: sets[si],
                            previous: workout.previous[exercise.name]?[safe: si],
                            isCurrent: si == firstPending, showPrevious: hasPrevious, raised: true)
                }
            }

            noWeightHint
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
            .tourTarget(workout.isTour && exercise.name == workout.exercises.first?.name ? "addSet" : nil)
            .padding(.top, 10)
        }
    }

    var body: some View {
        Group {
            if focused {
                // Sin caja, como un cuaderno: la figura, el nombre y sus series directamente sobre el fondo.
                VStack(alignment: .leading, spacing: 14) {
                    if let media { media }
                    focusedHeader.padding(.leading, 4)
                    setTable
                }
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
                    Rectangle().fill(Palette.brandGold.opacity(justCompleted ? 1 : 0)).frame(width: 3).padding(.vertical, 12)
                        .animation(reduceMotion ? nil : .snappy, value: justCompleted)
                        .allowsHitTesting(false)
                }
            }
        }
        .sensoryFeedback(.success, trigger: allDone) { _, done in done }
        .onChange(of: allDone) { _, done in
            guard done else { justCompleted = false; return }
            withAnimation(reduceMotion ? nil : .snappy) { justCompleted = true }
            // También en la lista: la pantalla te lleva al siguiente (las superseries llevan su propio orden).
            if focused || workout.supersetPosition(of: exercise.name) == nil, workout.exercises.indices.contains(index) {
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
                withAnimation(reduceMotion ? nil : .snappy) { justCompleted = false }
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
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    if !swapOptions.isEmpty { Text("Tus series se mantienen.").font(.apSubhead).foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 8) }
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
                .padding(.horizontal, 20).padding(.top, 8)
            }
            .navigationTitle("Cambiar ejercicio")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { swapSheet = false } } }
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
                        .frame(width: 24, height: 24).background(Palette.brandGold, in: Circle())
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

/// Confirmación de lo que no se puede deshacer: la alerta del sistema. Se pide desde cualquier sitio con
/// `IrreversibleConfirmCenter.shared.confirm(...)` y sale en el último sitio abierto que lleve
/// `.irreversiblePopup()` (la raíz de la app o la hoja que esté encima).
@MainActor final class IrreversibleConfirmCenter: ObservableObject {
    static let shared = IrreversibleConfirmCenter()

    struct Request {
        let title: String
        let message: String
        let confirmTitle: String
        let action: () -> Void
    }

    @Published private(set) var request: Request?
    /// Sitios donde puede salir, del más antiguo al que está encima.
    @Published fileprivate var hosts: [UUID] = []

    /// El título es la pregunta y el mensaje, lo que se pierde (como las alertas de iOS).
    func confirm(title: String, message: String, confirmTitle: String, _ action: @escaping () -> Void) {
        request = Request(title: title, message: message, confirmTitle: confirmTitle, action: action)
    }

    func cancel() { request = nil }

    func perform() {
        let action = request?.action
        request = nil
        action?()
    }
}

private struct IrreversiblePopupModifier: ViewModifier {
    @ObservedObject private var center = IrreversibleConfirmCenter.shared
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { if !center.hosts.contains(id) { center.hosts.append(id) } }
            .onDisappear { center.hosts.removeAll { $0 == id } }
            .alert(center.request?.title ?? "", isPresented: Binding(
                get: { center.request != nil && center.hosts.last == id },
                set: { if !$0, center.hosts.last == id { center.cancel() } }
            ), presenting: center.request) { request in
                Button(request.confirmTitle, role: .destructive) { Haptics.warning(); request.action() }
                Button("Cancelar", role: .cancel) {}
            } message: { Text($0.message) }
    }
}

extension View {
    /// Alerta de confirmación del sistema (ver `IrreversibleConfirmCenter`).
    func irreversiblePopup() -> some View { modifier(IrreversiblePopupModifier()) }
}

/// Ejercicio a ejercicio, como el visor de `WorkoutTracker.tsx`: los ejercicios numerados arriba (el
/// que ves con aro dorado, los hechos con su check) y el ejercicio en grande debajo, en una portada
/// de 28 (desliza para cambiar): su clip en bucle sobre la foto o, sin foto, su músculo en la
/// silueta. La ficha de técnica, a un toque en la esquina de la foto.
struct FocusViewer: View {
    @ObservedObject var workout: ActiveWorkout
    let index: Int
    let userId: UUID
    var onAddExercise: () -> Void
    @ObservedObject private var loops = ExerciseLoops.shared
    @ObservedObject private var light = LightMedia.shared
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var policy = LoopPolicy.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    /// Alto de cada tarjeta: la sección mide lo que la que se ve.
    @State private var heights: [Int: CGFloat] = [:]

    /// La figura deja sitio para las series.
    private var mediaHeight: CGFloat {
        #if os(iOS)
        sizeClass == .regular ? 280 : 168
        #else
        300
        #endif
    }

    private func go(_ i: Int) {
        guard workout.exercises.indices.contains(i), i != workout.draft.currentExercise else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { workout.draft.currentExercise = i }
        workout.openExercises.insert(i)
        workout.persist()
        Haptics.selection()
    }

    private func name(_ item: GymExercise) -> String { workout.swaps[item.name] ?? item.name }

    var body: some View {
        VStack(spacing: 14) {
            strip
            pager
        }
        .task(id: index) {
            // Las figuras vecinas ya están decodificadas: el deslizamiento no espera a la red.
            let urls = [-1, 0, 1].compactMap { offset -> URL? in
                guard workout.exercises.indices.contains(index + offset) else { return nil }
                return workout.exercises[index + offset].image_url.flatMap(URL.init(string:))
            }
            ImageCache.shared.prefetch(urls, maxSide: MediaSizing.hero)
            preloadNext()
        }
        .task {
            await loops.load(workout.exercises.map(\.name))
            // Entrar en el entreno relee lo administrado en Admin → Ejercicios si toca (sin reinstalar).
            await loops.refreshIfStale()
            preloadNext()
        }
    }

    /// Los ejercicios de la sesión en miniatura, como Symmetry: el que toca, marcado; los hechos, con su check. Al final, añadir otro.
    private var strip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(Array(workout.exercises.enumerated()), id: \.offset) { i, item in
                        let sets = workout.draft.logs[item.name] ?? []
                        let done = !sets.isEmpty && sets.allSatisfy(\.done), current = i == index
                        Button { go(i) } label: {
                            Group {
                                if BundledFigure.slug(name(item)) != nil { HueTile(exercises: [name(item)], size: 64) }
                                else {
                                    WorkoutThumb(url: loops.images[name(item)] ?? item.image_url, size: 52, muscleGroup: item.muscle_group)
                                        .padding(6).background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                }
                            }
                                .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.foreground, lineWidth: 2.5).opacity(current ? 1 : 0) }
                                .opacity(done && !current ? 0.55 : 1)
                                .overlay(alignment: .bottomTrailing) {
                                    if done {
                                        Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(Palette.onGold)
                                            .frame(width: 20, height: 20).background(Palette.brandGold, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                            .offset(x: 3, y: 3).transition(.scale.combined(with: .opacity))
                                    }
                                }
                        }
                        .buttonStyle(.plain).id(i)
                        .accessibilityLabel("\(i + 1). \(name(item))\(done ? ", hecho" : "")")
                        .accessibilityAddTraits(current ? .isSelected : [])
                    }
                    Button { Haptics.selection(); onAddExercise() } label: {
                        Image(systemName: "plus").font(.system(size: 20, weight: .regular)).foregroundStyle(Palette.muted)
                            .frame(width: 64, height: 64).background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain).accessibilityLabel("Añadir ejercicio")
                }
                .padding(.horizontal, 16).padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -16)
            .onChange(of: index, initial: true) { _, i in withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { proxy.scrollTo(i, anchor: .center) } }
        }
        .animation(reduceMotion ? nil : .snappy, value: workout.doneSets)
    }

    /// Las tarjetas, con la paginación del sistema: se deslizan enteras, figura y series juntas.
    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 16) {
                ForEach(Array(workout.exercises.enumerated()), id: \.offset) { i, item in
                    SessionExerciseCard(workout: workout, exercise: item, index: i, userId: userId, focused: true,
                                        media: AnyView(photoPage(item, current: i == index).frame(height: mediaHeight)))
                        .containerRelativeFrame(.horizontal)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[i] = $0 }
                        .accessibilityHidden(i != index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollPosition(id: Binding(get: { index }, set: { if let i = $0 { go(i) } }))
        .scrollClipDisabled()
        .frame(height: heights[index], alignment: .top)
        .mask { Rectangle().padding(.horizontal, -16) }
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: heights[index])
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
        // Siempre la versión de referencia (figura clara sobre negro): la ilustración fija se recorta como
        // PNG y el clip se adapta fotograma a fotograma, así en oscuro y en claro el ejercicio flota sobre
        // la pantalla, sin caja, y foto y vídeo tienen el mismo tono (sin salto al arrancar el bucle).
        // En claro, si el ejercicio tiene su versión de modo claro (Admin), manda esa tal cual, en su
        // tarjeta blanca: son los colores buenos. Si no, la de referencia adaptada.
        // La versión a color (la misma que las miniaturas) manda en oscuro y en claro.
        let color = light.colorHero(item.name, lightMode: LightMedia.resolved(scheme) == .light)
        let ownLight = color != nil
        let own = color?.url ?? light.pick(item.name, fallback: loops.images[item.name] ?? item.image_url, scheme: .dark, hero: true)
        let figure = (own ?? "").isEmpty ? ExerciseFigure.image(name: item.name, muscleGroup: item.muscle_group) : nil
        let photo = (figure ?? own).flatMap(URL.init(string:))
        let animated = photo.map(AnimatedFrames.isAnimated) == true
        let clip = figure != nil ? ExerciseFigure.video(name: item.name, muscleGroup: item.muscle_group)
            : animated ? nil : loops.video(item.name, plan: item.video_url)
        // Transparente: la figura se ve sobre la propia tarjeta, sin otra caja.
        Color.clear
            .overlay {
                ExerciseLoopView(url: current ? clip : nil, hero: true, adaptive: !ownLight) {
                    if let url = photo {
                        if animated || ownLight {
                            CachedAsyncImage(url: url, maxSide: MediaSizing.hero) { $0.resizable().scaledToFit() } placeholder: { silhouette(item) }
                        } else {
                            KeyedArtwork(url: url, maxSide: MediaSizing.hero, video: clip != nil) { silhouette(item) }
                                .id(url)
                        }
                    } else {
                        silhouette(item)
                    }
                }
            }
            .background { if BundledFigure.slug(name(item)) != nil { Rectangle().fill(Beige.fill) } }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .accessibilityHidden(true)
    }

    private func silhouette(_ item: GymExercise) -> some View {
        ExerciseSilhouette(muscleGroup: item.muscle_group)
            .frame(height: mediaHeight * 0.78)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        NavigationStack {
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
                    // El grupo ya lo dice «Músculos» justo debajo: no se repite.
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
                                Text("También trabajan: \(muscles.synergists.joined(separator: ", "))")
                                    .font(.apSubhead).foregroundStyle(Palette.muted)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 14)
                }

                // Las tres cifras en una sola tarjeta, como en el resto de la app.
                HStack(alignment: .top, spacing: 0) {
                    techniqueFigure("Series", "\(exercise.series)")
                    techniqueFigure("Reps", exercise.reps)
                    techniqueFigure("Descanso", exercise.rest)
                }
                .surface(Radius.card)
                .fixedSize(horizontal: false, vertical: true)
                // La técnica (ExerciseTechnique en la web): pasos 1., 2., …; en qué fijarte y qué evitar.
                ExerciseTechniqueView(name: exercise.name, muscleGroup: exercise.muscle_group)
            }
            .padding(20)
        }
        .background(Palette.background.ignoresSafeArea())
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } } }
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
            ExerciseLoopView(url: video, paused: true) {
                if let u = url.flatMap(URL.init(string:)) {
                    KeyedArtwork(url: u, maxSide: MediaSizing.thumbSide(size), tile: true) { Color.clear }.id(u)
                } else {
                    fallback
                }
            }
            .padding(BundledFigure.isFigure(url) ? 0 : size * inset)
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
