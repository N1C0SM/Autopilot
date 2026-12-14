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

    var body: some View {
        HStack(spacing: SetGrid.spacing) {
            Text("SERIE").frame(width: SetGrid.number)
            Text("ANTERIOR").frame(width: SetGrid.previous)
            Text("KG").frame(maxWidth: .infinity)
            Text("REPS").frame(maxWidth: .infinity)
            if advanced { Text("RPE").frame(width: SetGrid.rpe) }
            Image(systemName: "checkmark").font(.inter(size: 12, weight: .semibold)).frame(width: SetGrid.check)
        }
        // Cabeceras pequeñas en mayúsculas espaciadas, como las de Symmetry y Hevy.
        .font(.apCaption.weight(.semibold))
        .tracking(0.6)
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

    /// Fondo de la serie: dorado tenue si está hecha, gris de sistema si es la actual, nada si queda por hacer.
    private var rowFill: Color {
        if set.done && !isWarmup { return Palette.gold.opacity(0.14) }
        return isCurrent ? Palette.secondary.opacity(0.6) : .clear
    }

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
                    // El número nunca va en rojo (tokens.md): el fallo se dice con su etiqueta.
                    VStack(spacing: 0) {
                        Text("\(index + 1)")
                            .font(.apHeadline.monospacedDigit())
                            .foregroundStyle(isCurrent ? Palette.gold : Palette.muted)
                        if self.set.failure == true {
                            Text("Fallo")
                                .font(.apCaption.weight(.semibold))
                                .foregroundStyle(Palette.destructive)
                                .lineLimit(1).minimumScaleFactor(0.6)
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
                    // Check redondo (como Symmetry y Hevy): lleno y dorado al hacerla, gris si no.
                    Circle().fill(set.done ? (isWarmup ? Palette.muted : Palette.gold) : Palette.secondary)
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
        .padding(.horizontal, 6).padding(.vertical, 8)
        // Premium: cada serie es una pieza con su propia superficie. La activa, gris de sistema con raya
        // dorada redondeada; la hecha, dorado tenue. En claro y en oscuro (tokens de Palette).
        .background(rowFill, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .overlay(alignment: .leading) {
            if isCurrent && !set.done {
                Capsule().fill(Palette.gold).frame(width: 3).padding(.vertical, 12)
            }
        }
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
            // En claro, la tarjeta es blanca: el campo va en gris de sistema para que se vea (en negro, el
            // `fieldSurface` ya contrasta sobre la tarjeta #1C1C1E).
            .background(done && !focused ? Color.clear : (focused ? Palette.accent : (scheme == .light ? Palette.secondary : Palette.fieldSurface)),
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
