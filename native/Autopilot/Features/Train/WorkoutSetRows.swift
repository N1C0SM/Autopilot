import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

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
    /// Sin sesión anterior no se pinta la columna «Anterior».
    var showPrevious = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: SetGrid.spacing) {
            // Con letra grande, «Serie» no cabe en 32 pt: la columna se explica sola con sus números.
            Text("Serie").frame(width: SetGrid.number)
                .opacity(dynamicTypeSize.isAccessibilitySize ? 0 : 1)
            if showPrevious { Text("Anterior").frame(width: SetGrid.previous) }
            Text("kg").frame(maxWidth: .infinity)
            Text("Reps").frame(maxWidth: .infinity)
            if advanced { Text("RPE").frame(width: SetGrid.rpe) }
            Color.clear.frame(width: SetGrid.check, height: 1)
        }
        // Cabeceras tranquilas, sin mayúsculas, como la referencia maestra (Serie · Anterior · kg · reps).
        .font(.apFootnote)
        .lineLimit(1).minimumScaleFactor(0.7)
        .foregroundStyle(Palette.muted)
        .padding(.horizontal, inset)
        .accessibilityHidden(true)
    }
}

/// Fila de serie como Hevy: número («C» si es de calentamiento), la serie anterior, kg, reps y el
/// círculo de hecha. Hecha, la fila entera se tiñe de dorado; la actual lleva un filo dorado.
/// Tipo de serie, como en Hevy: una letra en el número y su color.
enum SetKind: CaseIterable {
    case warmup, normal, failure, drop
    var letter: String { switch self { case .warmup: "C"; case .normal: "1"; case .failure: "F"; case .drop: "D" } }
    var title: String { switch self { case .warmup: "Calentamiento"; case .normal: "Normal"; case .failure: "Al fallo"; case .drop: "Drop set" } }
    var detail: String {
        switch self {
        case .warmup: "Para entrar en calor. No cuenta en tus cifras."
        case .normal: "Una serie de trabajo."
        case .failure: "Hasta que no sale ni una repetición más."
        case .drop: "Bajas el peso y sigues, sin descanso."
        }
    }
    var color: Color { switch self { case .warmup: Palette.gold; case .normal: Palette.foreground; case .failure: Palette.brandGold; case .drop: Palette.drop } }
    /// La letra sobre su color macizo.
    var ink: Color { switch self { case .warmup: Palette.background; case .normal: Palette.foreground; case .failure, .drop: Palette.onGold } }
}

/// Hoja «Tipo de serie»: cuatro tipos, «Eliminar serie» y, si hay un siguiente ejercicio, la
/// superserie (que enlaza el ejercicio entero, no la serie: va aquí porque es el mismo sitio donde
/// se elige el dropset).
struct SetTypeSheet: View {
    @Environment(\.tourDemo) private var demo
    let current: SetKind
    var inSuperset = false
    var nextExercise: String? = nil
    var onSuperset: (() -> Void)? = nil
    /// Con una sola serie no hay nada que eliminar.
    var canRemove = true
    var onPick: (SetKind?) -> Void   // nil = quitar la serie

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Tipo de serie").font(.apTitle1).accessibilityAddTraits(.isHeader).padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 12)
            ForEach(SetKind.allCases, id: \.self) { k in
                Button { Haptics.selection(); onPick(k) } label: {
                    HStack(spacing: 14) {
                        Text(k.letter).font(.apHeadline).foregroundStyle(k.ink)
                            .frame(width: 34, height: 34).background(k == .normal ? Palette.secondary : k.color, in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(k.title).font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground)
                            Text(k.detail).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if k == current { Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(Palette.brandGold) }
                    }
                    .padding(.horizontal, 20).frame(minHeight: 58).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .tourTarget(demo ? "kind-\(k)" : nil)
                .accessibilityAddTraits(k == current ? .isSelected : [])
            }
            if inSuperset || nextExercise != nil {
                Divider().padding(.horizontal, 20).padding(.vertical, 6)
                Button { onSuperset?() } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "link").font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(inSuperset ? Palette.onGold : Palette.foreground)
                            .frame(width: 34, height: 34)
                            .background(inSuperset ? Palette.brandGold : Palette.secondary, in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(inSuperset ? "Quitar de la superserie" : "Superserie")
                                .font(.apBody.weight(.semibold)).foregroundStyle(Palette.foreground)
                            Text(inSuperset ? "Vuelve a ir por separado." : "Con \(nextExercise ?? ""): sin descanso entre los dos.")
                                .font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 20).frame(minHeight: 58).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(inSuperset ? .isSelected : [])
            }
            if canRemove { Button(role: .destructive) { Haptics.warning(); onPick(nil) } label: {
                HStack(spacing: 14) {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 34, height: 34).background(Palette.destructive, in: Circle())
                    Text("Eliminar serie").font(.apBody.weight(.semibold)).foregroundStyle(Palette.destructive)
                    Spacer()
                }
                .padding(.horizontal, 20).frame(minHeight: 58).contentShape(Rectangle())
            }
            .buttonStyle(.plain) }
            Spacer(minLength: 0)
        }
    }
}

struct SetLine: View {
    @ObservedObject var workout: ActiveWorkout
    let exercise: GymExercise
    let index: Int
    let set: SetLog
    let previous: SetLog?
    let isCurrent: Bool
    var showPrevious = true
    /// Dentro de la tarjeta del foco: la actual con un tinte suave y las hechas en dorado tenue.
    var raised = false

    private var isWarmup: Bool { self.set.isWarmup == true }
    /// El tipo de serie va a un toque en el número (sin opciones avanzadas aparte).
    private let advanced = false
    /// Hoja «Tipo de serie» (como Hevy): se abre tocando el número.
    @State private var choosingType = false

    private var kind: SetKind { SetKind.of(self.set) }
    private func tourID(_ part: String) -> String? {
        workout.isTour && exercise.name == workout.exercises.first?.name ? "\(part)\(index)" : nil
    }

    /// Superserie del ejercicio (es del ejercicio entero, no de la serie) y con cuál va.
    private var inSuperset: Bool { workout.supersetPosition(of: exercise.name) != nil }
    private var nextExerciseName: String? {
        guard let i = workout.exercises.firstIndex(where: { $0.name == exercise.name }), i + 1 < workout.exercises.count else { return nil }
        let next = workout.exercises[i + 1].name
        return workout.swaps[next] ?? next
    }

    /// «62,5 × 10» con espacios finos que no se parten, como la web.
    private func tinted(_ i: Int) -> Bool {
        guard let log = workout.draft.logs[exercise.name]?[safe: i] else { return false }
        return log.done && log.isWarmup != true
    }
    private var joinsAbove: Bool { tinted(index) && index > 0 && tinted(index - 1) }
    private var joinsBelow: Bool { tinted(index) && tinted(index + 1) }

    private var previousText: String {
        guard let previous, previous.done else { return "—" }
        let weight = previous.weight.isEmpty ? "—" : previous.weight.replacingOccurrences(of: ".", with: ",")
        return "\(weight)\u{202F}×\u{202F}\(previous.reps)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: SetGrid.spacing) {
            // El número es un botón: un toque y eliges calentamiento, normal, al fallo o dropset (como Hevy).
            Button { Haptics.selection(); choosingType = true } label: {
                Text(kind == .normal ? "\(index + 1)" : kind.letter)
                    .font(.apHeadline.monospacedDigit())
                    .foregroundStyle(kind == .normal ? (isCurrent ? Palette.gold : Palette.muted) : kind.ink)
                    .frame(width: 30, height: 30)
                    .background(kind == .normal ? Color.clear : kind.color, in: Circle())
                    .frame(width: SetGrid.number, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .tourTarget(tourID("num"))
            .accessibilityLabel("Serie \(index + 1), \(kind.title.lowercased())")
            .accessibilityHint("Cambia el tipo de serie")
            .sheet(isPresented: $choosingType) {
                SetTypeSheet(current: kind, inSuperset: inSuperset, nextExercise: nextExerciseName, onSuperset: {
                    choosingType = false
                    Haptics.selection(); workout.toggleSuperset(exercise.name)
                }) { choice in
                    choosingType = false
                    apply(choice)
                }
                .presentationDetents([.height(inSuperset || nextExerciseName != nil ? 470 : 400)])
                .presentationDragIndicator(.visible)
                .presentationBackground(Palette.card)
            }
            if showPrevious {
            Text(previousText)
                .font(.apCaption.monospacedDigit()).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: SetGrid.previous)
                .accessibilityLabel(previous?.done == true
                    ? "Anterior: \(previous!.weight.replacingOccurrences(of: ".", with: ",")) por \(previous!.reps)"
                    : "Sin serie anterior")
            }
            NumberField(value: set.weight,
                        placeholder: (workout.suggestedWeight(exercise, set: index) ?? "kg").replacingOccurrences(of: ".", with: ","),
                        decimal: true, done: set.done,
                        ghost: isWarmup || (!set.done && previous?.done == true && set.weight == previous?.weight)) { v in
                workout.update(exercise.name, set: index) { $0.weight = v }
            }
                .tourTarget(tourID("kg"))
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
                    .background(set.rpe == nil ? Palette.secondary : Palette.goldTint, in: Capsule())
                    .frame(width: SetGrid.rpe, height: 44)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .accessibilityLabel("RPE de la serie \(index + 1) de \(exercise.name)")
            .accessibilityValue(set.rpe.map { "\($0) de 10" } ?? "sin definir")
            }
            // ✓: marca la serie (bajadas incluidas) y arranca el descanso.
            Button { NumberFieldFocus.shared.active?.done(); workout.toggleDone(exercise, set: index) } label: {
                ZStack {
                    // Check cuadrado de esquinas suaves (como Hevy): lleno y dorado al hacerla, gris si no.
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(set.done ? (isWarmup ? Palette.muted : Palette.brandGold) : Palette.secondary)
                        // Rebote al marcar: el círculo crece desde 0.6 cuando pasa a hecho (muelle).
                        .scaleEffect(set.done ? 1.0 : 0.85)
                        .animation(A11y.reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.5), value: set.done)
                    Image(systemName: "checkmark").font(.inter(size: 16, weight: .bold))
                        .foregroundStyle(set.done ? Palette.onGold : Palette.muted)
                        .scaleEffect(set.done ? 1 : 0.7)
                        .opacity(set.done ? 1 : 0.6)
                        .animation(A11y.reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.55), value: set.done)
                }
                .frame(width: 36, height: 36)
                .frame(width: SetGrid.check, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .tourTarget(tourID("check"))
            .accessibilityLabel("\(set.done ? "Desmarcar" : "Marcar") serie \(index + 1) de \(exercise.name)")
        }
        // Bajadas del dropset: dentro de la misma serie, sin descanso.
        ForEach(Array((set.drops ?? []).enumerated()), id: \.offset) { di, drop in
            HStack(spacing: SetGrid.spacing) {
                Image(systemName: "arrow.down.right").font(.inter(size: 13)).foregroundStyle(Palette.muted).frame(width: SetGrid.number)
                    .accessibilityHidden(true)
                if showPrevious { Color.clear.frame(width: SetGrid.previous, height: 1) }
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
        if kind == .drop {
            Button { Haptics.tap(); workout.addDrop(exercise.name, set: index) } label: {
                Label("Otra bajada", systemImage: "plus").font(.apSubhead.weight(.semibold))
                    .foregroundStyle(Palette.foreground).frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .padding(.leading, SetGrid.number + SetGrid.spacing)
            .accessibilityLabel("Añadir otra bajada a la serie \(index + 1)")
        }
        if isWarmup && isCurrent {
            Text("Calentamiento: se guarda aparte de tus cifras.").font(.apFootnote).foregroundStyle(Palette.muted)
                .padding(.leading, SetGrid.number + SetGrid.spacing)
        }
        }
        .padding(.horizontal, 6).padding(.vertical, raised ? 6 : 8)
        .background {
            if raised && set.done && !isWarmup {
                // Las series hechas seguidas forman un solo bloque de color.
                let top: CGFloat = joinsAbove ? 0 : 14, bottom: CGFloat = joinsBelow ? 0 : 14
                UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
                    .fill(Palette.doneRow)
            }
        }
        // Sin cajas ni barras: la serie flota sobre el fondo; la actual se marca con su número en dorado.
        .animation(A11y.reduceMotion ? nil : .snappy, value: set.done)
        .animation(A11y.reduceMotion ? nil : .snappy, value: kind)
        .accessibilityAction(named: "Eliminar serie") { workout.removeSet(exercise.name, at: index) }
        .contextMenu {
            Button(role: .destructive) { Haptics.warning(); workout.removeSet(exercise.name, at: index) } label: {
                Label("Eliminar serie", systemImage: "trash")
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

    private func apply(_ choice: SetKind?) { workout.apply(choice, to: exercise.name, set: index) }
}

extension SetKind {
    static func of(_ set: SetLog) -> SetKind {
        if set.isWarmup == true { return .warmup }
        // Un dropset es por definición todas sus bajadas al fallo: manda sobre la marca de fallo.
        if !(set.drops ?? []).isEmpty { return .drop }
        return set.failure == true ? .failure : .normal
    }
}

extension ActiveWorkout {
    /// Un toque en la hoja y la serie cambia de tipo. Drop set añade su primera bajada ya calculada (−20 %); nil la quita.
    func apply(_ choice: SetKind?, to exercise: String, set index: Int) {
        guard let choice else { Haptics.warning(); removeSet(exercise, at: index); return }
        update(exercise, set: index) { s in
            s.isWarmup = choice == .warmup ? true : nil
            s.failure = choice == .failure ? true : nil
            if choice != .drop { s.drops = nil }
        }
        if choice == .drop, (draft.logs[exercise]?[safe: index]?.drops ?? []).isEmpty { addDrop(exercise, set: index) }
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
    @State private var id = UUID()
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var scheme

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
            // Sin fondo en reposo: la cifra flota. Al escribir aparece una píldora suave con el filo dorado.
            .background(focused ? Palette.accent.opacity(0.9) : Color.clear, in: Capsule())
            .overlay {
                if focused {
                    Capsule().strokeBorder(Palette.brandGold.opacity(0.4), lineWidth: 1)
                }
            }
            #if os(iOS)
            .keyboardType(decimal ? .decimalPad : .numberPad)
            #endif
            .focused($focused)
            .onChange(of: text) { _, newValue in scheduleCommit(newValue) }
            .onChange(of: focused) { _, isFocused in
                if isFocused {
                    NumberFieldFocus.shared.active = .init(id: id, decimal: decimal, step: step, done: { focused = false })
                } else {
                    commitNow()
                    if NumberFieldFocus.shared.active?.id == id { NumberFieldFocus.shared.active = nil }
                }
            }
            .onChange(of: value) { _, newValue in
                // El modelo cambió desde fuera (p. ej. «Aplicar» progresión): sincroniza sin editar.
                guard !focused, text != newValue else { return }
                commitTask?.cancel()
                commitTask = nil
                text = newValue
            }
            .onDisappear {
                commitNow()
                if NumberFieldFocus.shared.active?.id == id { NumberFieldFocus.shared.active = nil }
            }
    }

    private func step(_ delta: Double) {
        let base = Double((text.isEmpty ? placeholder : text).replacingOccurrences(of: ",", with: ".")) ?? 0
        let v = max(0, base + delta)
        text = decimal
            ? (v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ","))
            : String(Int(v))
        Haptics.selection()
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

/// El campo de series que se está escribiendo: la barra de encima del teclado actúa sobre él.
@MainActor final class NumberFieldFocus: ObservableObject {
    struct Field {
        let id: UUID
        let decimal: Bool
        let step: (Double) -> Void
        let done: () -> Void
    }
    static let shared = NumberFieldFocus()
    @Published var active: Field?
}

/// Ajuste rápido sobre el teclado: ±2,5 kg o ±1 repetición, y «Listo». Una sola barra para todos los campos:
/// con una por campo en la barra del sistema, no salía ninguna.
struct NumberKeyBar: View {
    @ObservedObject private var focus = NumberFieldFocus.shared

    var body: some View {
        if let field = focus.active {
            HStack(spacing: 8) {
                step(field.decimal ? "−2,5" : "−1", field.decimal ? -2.5 : -1, field)
                step(field.decimal ? "+2,5" : "+1", field.decimal ? 2.5 : 1, field)
                Spacer()
                Button("Listo") { field.done() }
                    .font(.apBody.weight(.semibold)).foregroundStyle(Palette.gold)
                    .frame(minWidth: 60, minHeight: 44)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.vertical, 6)
            .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
        }
    }

    private func step(_ title: String, _ delta: Double, _ field: NumberFieldFocus.Field) -> some View {
        Button { field.step(delta) } label: {
            Text(title).font(.apBody.weight(.semibold)).monospacedDigit().foregroundStyle(Palette.foreground)
                .frame(minWidth: 68, minHeight: 44).background(Palette.secondary, in: Capsule())
        }
        .accessibilityLabel(delta > 0 ? "Sumar \(title.dropFirst())" : "Restar \(title.dropFirst())")
    }
}

/// Descanso: el tiempo, dos ajustes y «Saltar»; la línea amarilla se vacía con él (como en la web).
struct RestTimerRow: View {
    let end: Date
    @ObservedObject var workout: ActiveWorkout

    private func adjustButton(_ title: String, delta: Int) -> some View {
        Button { Haptics.tap(); workout.adjustRest(by: delta) } label: {
            Text(title).font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                .padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(workout.isPaused)
        .accessibilityLabel(delta > 0 ? "Añadir 15 segundos al descanso" : "Reducir descanso 15 segundos")
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let left = max(0, Int(end.timeIntervalSince(workout.draft.pausedAt ?? ctx.date).rounded(.up)))
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Descanso").font(.apFootnote).foregroundStyle(Palette.muted)
                        Text(String(format: "%02d:%02d", left / 60, left % 60))
                            .font(.apTitle1.monospacedDigit()).foregroundStyle(Palette.foreground)
                            .contentTransition(.numericText(countsDown: true))
                            .transaction { $0.animation = nil }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(left == 1 ? "Descanso, queda 1 segundo" : "Descanso, quedan \(left) segundos")
                    adjustButton("−15 s", delta: -15)
                    adjustButton("+15 s", delta: 15)
                    Button { Haptics.tap(); workout.skipRest() } label: {
                        Text("Saltar").font(.apHeadline).foregroundStyle(Palette.foreground)
                            .padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(workout.isPaused)
                    .accessibilityLabel("Saltar descanso")
                }
                .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 10)
                // Sin raya: la propia tarjeta se vacía con el descanso.
                .background(alignment: .leading) {
                    GeometryReader { geo in
                        Rectangle().fill(Palette.foreground.opacity(0.10))
                            .frame(width: geo.size.width * min(1, CGFloat(left) / CGFloat(max(1, workout.restTarget))))
                            .animation(A11y.reduceMotion ? nil : .linear(duration: 1), value: left)
                    }
                    .accessibilityHidden(true)
                }
            }
            .onChange(of: left == 0) { _, done in if done { if !workout.isTour { RestAlarm.ring() }; workout.skipRest() } }
            // Si se vuelve después de que acabara el descanso, no dejar «0:00».
            .onAppear { if workout.draft.pausedAt == nil, end <= Date() { workout.skipRest() } }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}
