import SwiftUI
import Supabase

/// «Editar mi semana» de la web (`PlanEditor.tsx`): días de la semana, nombre de la sesión,
/// ejercicios con series/reps/peso/descanso y «Añadir ejercicios». Al guardar, solo los días que
/// cambiaron quedan marcados `custom: true`: el piloto automático nunca pisa lo que hizo el usuario.
struct PlanEditorView: View {
    @EnvironmentObject private var session: SessionModel
    @Environment(\.dismiss) private var dismiss
    let original: [DayPlan]
    var onSaved: ([DayPlan]) -> Void

    @State private var draft: [DayPlan] = []
    @State private var day = DayNames.today
    @State private var picking = false
    @State private var saving = false
    @State private var error: String?
    @State private var confirmDiscard = false

    private var plan: DayPlan? { draft.first { $0.day == day } }
    private var exercises: [GymExercise] { plan?.isGym == true ? plan?.exercises ?? [] : [] }
    private var dirty: Bool { Self.normalized(draft) != Self.normalized(original) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    dayChips
                    if plan?.type == "actividad" {
                        VStack(alignment: .leading, spacing: 12) {
                            // «Lunes: Pádel · 60 min» (sin deporte, «Actividad»), como en la web.
                            Text(["\(day): \(plan?.sport.flatMap { $0.isEmpty ? nil : $0 } ?? "Actividad")", plan?.duration].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.apSubhead).foregroundStyle(Palette.muted)
                            Button("Convertir en día de fuerza") { setDay { _ in DayPlan(day: day, type: "gimnasio", routine_name: "", exercises: []) } }
                                .buttonStyle(.pillSecondary)
                        }
                        .padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        TextField("Nombre del \(day.lowercased()) (p. ej. Torso A)", text: Binding(
                            get: { plan?.routine_name ?? "" },
                            set: { name in setDay { var p = $0; p.routine_name = name; return p } }))
                            .font(.figure(size: 28, relativeTo: .title2)).frame(height: 48)
                            .accessibilityLabel("Nombre de la sesión")
                        if exercises.isEmpty {
                            // Día sin ejercicios: una tarjeta grande que invita a añadirlos (como la web).
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Día de descanso").font(.apTitle3)
                                Text("Añade ejercicios para entrenar el \(day.lowercased())").font(.apSubhead).foregroundStyle(Palette.muted)
                                Button { Haptics.tap(); picking = true } label: { Label("Añadir ejercicios", systemImage: "plus") }
                                    .buttonStyle(.pillSecondary).padding(.top, 12)
                            }
                            .padding(20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .surface(Radius.card)
                        } else {
                            SessionExercises(exercises: exercises, onChange: { change in editExercises(change) }, onAdd: { picking = true })
                                .id(day)
                        }
                    }
                    if let error { Text(error).font(.apFootnote).foregroundStyle(Palette.destructive) }
                }
                .padding(.horizontal, 20).padding(.vertical, 8)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .navigationTitle("Editar mi semana")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { if dirty { confirmDiscard = true } else { dismiss() } }.tint(Palette.foreground)
                        .confirmationDialog("Tienes cambios sin guardar en tu rutina.", isPresented: $confirmDiscard, titleVisibility: .visible) {
                            Button("Descartar cambios", role: .destructive) { dismiss() }
                            Button("Seguir editando", role: .cancel) {}
                        }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Guardando…" : "Guardar") { Task { await save() } }.disabled(saving || !dirty)
                }
            }
            .sheet(isPresented: $picking) {
                ExercisePickerView(existing: Set(exercises.map(\.name))) { picked in editExercises { $0 += picked } }
            }
        }
        // Alerta del sistema para quitar ejercicios.
        .irreversiblePopup()
        .interactiveDismissDisabled(dirty)
        .onAppear { if draft.isEmpty { draft = original } }
    }

    private var dayChips: some View {
        HStack(spacing: 0) {
            ForEach(DayNames.all, id: \.self) { d in
                let p = draft.first { $0.day == d }
                let has = p != nil && (p?.type == "actividad" || !(p?.exercises ?? []).isEmpty)
                Button { Haptics.selection(); day = d } label: {
                    // Letra y punto si hay sesión; el elegido, en blanco sobre negro como toda opción.
                    VStack(spacing: 6) {
                        Text(d.hasPrefix("Mi") ? "X" : String(d.prefix(1))).font(.apFootnote.weight(.semibold)).tracking(1)
                        Circle().fill(has ? Palette.brandGold : .clear).frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(day == d ? Palette.foreground : Palette.muted)
                    .background { if day == d { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.accent) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(has ? "\(d): \(Self.daySummary(p))" : "\(d), sin sesión")
                .accessibilityAddTraits(day == d ? .isSelected : [])
            }
        }
    }

    private func setDay(_ fn: (DayPlan) -> DayPlan) {
        let base = DayPlan(day: day, type: "gimnasio", routine_name: "", exercises: [])
        if let i = draft.firstIndex(where: { $0.day == day }) { draft[i] = fn(draft[i]) } else { draft.append(fn(base)) }
    }

    private func editExercises(_ fn: (inout [GymExercise]) -> Void) {
        setDay { p in
            var p = p
            var list = p.isGym ? p.exercises ?? [] : []
            fn(&list)
            p.type = "gimnasio"; p.exercises = list
            return p
        }
    }

    /// «4 ejercicios · 12 series», la actividad o «Descanso» (`daySummary` en la web).
    static func daySummary(_ p: DayPlan?) -> String {
        guard let p else { return "Descanso" }
        if p.type == "actividad" { return p.sport ?? "Actividad" }
        let list = p.exercises ?? []
        guard !list.isEmpty else { return "Descanso" }
        let sets = list.reduce(0) { $0 + $1.series }
        return "\(ExerciseLibraryCatalog.count(list.count)) · \(sets) \(sets == 1 ? "serie" : "series")"
    }

    /// Igual que `normalizePlan` de la web (el marcado lo hace `CustomRoutines.markEdited`).
    static func normalized(_ plans: [DayPlan]) -> [DayPlan] {
        plans.filter { $0.type == "actividad" || !($0.exercises ?? []).isEmpty }
            .sorted { (DayNames.all.firstIndex(of: $0.day) ?? 0) < (DayNames.all.firstIndex(of: $1.day) ?? 0) }
    }

    private func save() async {
        guard let userId = session.userId else { return }
        saving = true; defer { saving = false }
        // Solo los días que cambiaste pasan a ser tuyos (`markEditedDays` en la web): las sesiones del
        // piloto automático que no tocas siguen siendo suyas y se pueden seguir adaptando.
        let clean = CustomRoutines.markEdited(original: Self.normalized(original), next: Self.normalized(draft))
        struct Row: Encodable { let user_id: UUID; let workouts_json: [DayPlan]; let updated_at: String }
        do {
            try await Backend.client.from("training_plan")
                .upsert(Row(user_id: userId, workouts_json: clean, updated_at: ISO8601DateFormatter().string(from: Date())), onConflict: "user_id")
                .execute()
            // Inicio y Entrenar leen la caché: se pone al día para que no vuelva la rutina vieja.
            TrainingRepo.storePlanLocally(userId: userId, clean)
            Haptics.success()
            onSaved(clean)
            dismiss()
        } catch {
            Haptics.error()
            self.error = "No se pudo guardar tu rutina. Inténtalo de nuevo."
        }
    }
}

/// Los ejercicios de una sesión que se crea o se edita, como en el entreno activo: las miniaturas arriba
/// con «+» al final y, debajo, el ejercicio elegido con sus series y su descanso (`SessionExercises.tsx`).
struct SessionExercises: View {
    let exercises: [GymExercise]
    var onChange: ((inout [GymExercise]) -> Void) -> Void
    var onAdd: () -> Void
    /// En el recorrido lo toca la tortuga: se queda en el primer ejercicio.
    var tour = false
    @State private var selected = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var current: Int { min(selected, max(0, exercises.count - 1)) }

    var body: some View {
        if exercises.isEmpty {
            Button { Haptics.selection(); onAdd() } label: { Label("Añadir ejercicios", systemImage: "plus") }
                .buttonStyle(.pillSecondary)
                .tourTarget(tour ? "addExercise" : nil)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                strip
                ForEach(PlanEditorValues.keyed(exercises)) { row in
                    if row.index == current { editor(row) }
                }
            }
            // Al añadir, se abre el primero de los nuevos: es el que toca rellenar.
            .onChange(of: exercises.count) { old, new in if new > old, old > 0, !tour { selected = old } }
        }
    }

    private func editor(_ row: PlanEditorValues.KeyedExercise) -> some View {
        let index = row.index, ex = row.exercise
        return PlanExerciseRow(exercise: ex, index: index, total: exercises.count,
                               // Un campo puede avisar tarde: solo escribe si en ese sitio sigue su ejercicio.
                               onChange: { new in onChange { if $0.indices.contains(index), $0[index].name == new.name { $0[index] = new } } },
                               onMove: { dir in
                                   let j = index + dir
                                   guard exercises.indices.contains(j) else { return }
                                   onChange { if $0.indices.contains(j) { $0.swapAt(index, j) } }
                                   selected = j
                               },
                               onRemove: {
                                   onChange { if $0.indices.contains(index) { $0.remove(at: index) } }
                                   selected = max(0, index - 1)
                               },
                               tour: tour && index == 0,
                               next: exercises.indices.contains(index + 1) ? exercises[index + 1].name : nil)
    }

    private var strip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(PlanEditorValues.keyed(exercises)) { row in
                        Button { guard row.index != current else { return }; Haptics.selection(); selected = row.index } label: {
                            ExerciseTile(exercise: row.exercise)
                                .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.foreground, lineWidth: 2.5).opacity(row.index == current ? 1 : 0) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(row.index + 1). \(row.exercise.name)")
                        .accessibilityAddTraits(row.index == current ? .isSelected : [])
                    }
                    Button { Haptics.selection(); onAdd() } label: {
                        Image(systemName: "plus").font(.system(size: 20, weight: .regular)).foregroundStyle(Palette.foreground)
                            .frame(width: 64, height: 64).background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .tourTarget(tour ? "addMore" : nil)
                    .accessibilityLabel("Añadir ejercicios")
                }
                .padding(.horizontal, 20).padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -20)
            .onChange(of: current) { _, i in
                let keys = PlanEditorValues.keyed(exercises)
                guard keys.indices.contains(i) else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { proxy.scrollTo(keys[i].id, anchor: .center) }
            }
        }
    }
}

/// La figura del ejercicio en miniatura, como en la tira del entreno.
private struct ExerciseTile: View {
    let exercise: GymExercise
    @ObservedObject private var light = LightMedia.shared

    var body: some View {
        if light.replacement(exercise.name) != nil || BundledFigure.slug(exercise.name) != nil {
            HueTile(exercises: [exercise.name], size: 64)
        } else {
            ExerciseThumb(url: exercise.image_url, size: 52, name: exercise.name, muscleGroup: exercise.muscle_group, video: exercise.video_url)
                .padding(6).background(Palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

/// La figura en grande, quieta, con la misma medida que en el entreno.
private struct ExerciseStage: View {
    let exercise: GymExercise
    @ObservedObject private var light = LightMedia.shared

    var body: some View {
        let drawn = light.replacement(exercise.name) != nil || BundledFigure.slug(exercise.name) != nil
        Group {
            if drawn { SessionFigure(exercises: [exercise.name]).padding(12) }
            else { ExerciseThumb(url: exercise.image_url, size: 144, name: exercise.name, muscleGroup: exercise.muscle_group, video: exercise.video_url) }
        }
        .frame(maxWidth: .infinity).frame(height: 168)
        .background(drawn ? Beige.fill : Palette.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Un ejercicio de la rutina, igual que en el entreno (`ExerciseRowEditor.tsx`): su nombre, el descanso y la
/// tabla de series con kg y reps, y «Añadir serie». Lo de vez en cuando (tipo de serie, orden, superserie,
/// quitar) va en su menú. La usan «Editar mi semana», «Nueva rutina» y «Editar sesión».
struct PlanExerciseRow: View {
    let exercise: GymExercise
    let index: Int
    let total: Int
    var onChange: (GymExercise) -> Void
    var onMove: (Int) -> Void
    var onRemove: () -> Void
    /// La fila que toca la tortuga en el recorrido.
    var tour = false
    /// El siguiente ejercicio, para la superserie.
    var next: String? = nil
    /// La serie cuyo tipo se elige en la hoja «Tipo de serie».
    @State private var typeOf: Int?

    /// Lo último que se sabe del ejercicio: los campos avisan 350 ms después de escribir y no pueden pisar otro cambio.
    private final class Latest { var value: GymExercise?; var seen: GymExercise? }
    @State private var latest = Latest()

    /// Descansos a elegir, en segundos, los mismos que `RESTS` en la web.
    static let rests = [30, 45, 60, 90, 120, 150, 180, 240, 300]

    private func edit(_ change: (GymExercise) -> GymExercise) {
        let base = latest.seen == exercise ? latest.value ?? exercise : exercise
        let next = change(base)
        guard next != base else { return }
        latest.seen = exercise; latest.value = next
        onChange(next)
    }

    private var seconds: Bool { PlanEditorValues.parseReps(exercise.reps).unit == "s" }
    private var series: Int { max(1, exercise.series) }

    /// Descanso como el reloj del entreno, «01:30»; un texto que no se entiende se enseña tal cual.
    private var restText: String {
        let known = PlanEditorValues.restSeconds(exercise.rest) != nil || exercise.rest.trimmingCharacters(in: .whitespaces).isEmpty
        let s = PlanEditorValues.restBase(exercise.rest)
        return known ? String(format: "%02d:%02d", s / 60, s % 60) : PlanEditorValues.restLabel(exercise.rest)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ExerciseStage(exercise: exercise)
            header.padding(.top, 14)
            HStack(spacing: SetGrid.spacing) {
                Text("Serie").frame(width: SetGrid.number)
                Text("kg").frame(maxWidth: .infinity)
                Text(seconds ? "Seg." : "Reps").frame(maxWidth: .infinity)
                Color.clear.frame(width: SetGrid.check, height: 1)
            }
            .font(.apFootnote).foregroundStyle(Palette.muted)
            .padding(.horizontal, 6).padding(.top, 8).padding(.bottom, 6)
            .accessibilityHidden(true)
            // Las series, en el mismo bloque oliva que las hechas del entreno.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<series, id: \.self) { i in setRow(i) }
            }
            .padding(.horizontal, 6).padding(.vertical, 4)
            .background(Palette.doneRow, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            if series < 10 {
                Button { Haptics.tap(); edit(PlanEditorValues.addSet) } label: { Label("Añadir serie", systemImage: "plus") }
                    .buttonStyle(.pillSecondary)
                    .tourTarget(tour ? "moreSets" : nil)
                    .padding(.top, 8)
            }
            restCard.padding(.top, 12)
            if exercise.superset == true, index < total - 1 {
                Label("Superserie con el siguiente", systemImage: "link").font(.apFootnote).foregroundStyle(Palette.muted).padding(.top, 12)
            }
        }
        .animation(A11y.reduceMotion ? nil : .snappy, value: series)
        .sheet(isPresented: Binding(get: { typeOf != nil }, set: { if !$0 { typeOf = nil } })) {
            let i = typeOf ?? 0, linked = exercise.superset == true && index < total - 1
            // La misma hoja que en el entreno.
            SetTypeSheet(current: PlanEditorValues.setKind(exercise, at: i).kind, inSuperset: linked, nextExercise: next, onSuperset: {
                typeOf = nil
                Haptics.selection(); edit { var e = $0; e.superset = e.superset == true ? nil : true; return e }
            }, canRemove: series > 1) { choice in
                typeOf = nil
                if let choice { edit { PlanEditorValues.withSetKind($0, at: i, RoutineSetKind(choice)) } }
                else { edit { PlanEditorValues.removeSet($0, at: i) } }
            }
            .presentationDetents([.height(next != nil ? 470 : 400)])
            .presentationDragIndicator(.visible)
            .presentationBackground(Palette.card)
        }
    }

    /// El descanso, con la misma tarjeta que en el entreno: más llena cuanto más largo.
    private var restCard: some View {
        HStack(spacing: 4) {
            Menu {
                ForEach(Self.rests, id: \.self) { s in
                    Button {
                        Haptics.selection()
                        if PlanEditorValues.restSeconds(exercise.rest) != s { edit { var e = $0; e.rest = PlanEditorValues.restValue(s); return e } }
                    } label: {
                        if PlanEditorValues.restSeconds(exercise.rest) == s { Label(PlanEditorValues.formatRest(s), systemImage: "checkmark") } else { Text(PlanEditorValues.formatRest(s)) }
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Text("Descanso").font(.apFootnote)
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Palette.muted)
                    Text(restText).font(.apTitle1.monospacedDigit()).foregroundStyle(Palette.foreground).lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain)
            .accessibilityLabel("Descanso de \(exercise.name): \(PlanEditorValues.restLabel(exercise.rest))")
            adjustRest("−15 s", by: -15)
            adjustRest("+15 s", by: 15)
        }
        .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 10)
        .background(alignment: .leading) {
            GeometryReader { geo in
                Rectangle().fill(Palette.doneRow)
                    .frame(width: geo.size.width * min(1, CGFloat(PlanEditorValues.restBase(exercise.rest)) / 300))
            }
            .accessibilityHidden(true)
        }
        .background(Palette.card)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .animation(A11y.reduceMotion ? nil : .snappy, value: exercise.rest)
    }

    private func adjustRest(_ title: String, by delta: Int) -> some View {
        Button {
            Haptics.tap()
            edit { var e = $0
                e.rest = PlanEditorValues.restValue(min(PlanEditorValues.restMax, max(PlanEditorValues.restMin, PlanEditorValues.restBase(e.rest) + delta)))
                return e }
        } label: {
            Text(title).font(.apHeadline.monospacedDigit()).foregroundStyle(Palette.foreground)
                .padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(delta > 0 ? "Añadir" : "Quitar") 15 segundos al descanso de \(exercise.name)")
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text(exercise.name).font(.apTitle2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                if index > 0 { Button("Subir", systemImage: "arrow.up") { Haptics.tap(); onMove(-1) } }
                if index < total - 1 {
                    Button("Bajar", systemImage: "arrow.down") { Haptics.tap(); onMove(1) }
                    Button(exercise.superset == true ? "Quitar la superserie" : "Superserie con el siguiente", systemImage: "link") {
                        Haptics.selection(); edit { var e = $0; e.superset = e.superset == true ? nil : true; return e }
                    }
                }
                Divider()
                Button("Quitar ejercicio", systemImage: "trash", role: .destructive) { Haptics.warning(); onRemove() }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.muted)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain)
            .padding(.trailing, -10)
            .accessibilityLabel("Más opciones de \(exercise.name)")
        }
    }

    @ViewBuilder private func setRow(_ i: Int) -> some View {
        let target = exercise.target(i)
        let kind = PlanEditorValues.setKind(exercise, at: i).kind
        let weight = target.weight == "0" ? "" : target.weight.replacingOccurrences(of: ".", with: ",")
        let reps = target.reps.replacingOccurrences(of: "s", with: "").trimmingCharacters(in: .whitespaces)
        let suffix = seconds ? "s" : ""
        HStack(spacing: SetGrid.spacing) {
            // El número, como en el entreno: un toque y eliges el tipo de serie.
            Button { Haptics.selection(); typeOf = i } label: {
                Text(kind == .normal ? "\(i + 1)" : kind.letter).font(.apHeadline.monospacedDigit())
                    .foregroundStyle(kind == .normal ? Palette.brandGold : kind.ink)
                    .frame(width: 30, height: 30)
                    .background(kind == .normal ? Color.clear : kind.color, in: Circle())
                    .frame(width: SetGrid.number, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Serie \(i + 1): \(kind.title). Cambia el tipo")
            NumberField(value: weight, placeholder: "kg", decimal: true) { v in
                guard v != weight else { return }
                edit { PlanEditorValues.withTarget($0, at: i, weight: PlanEditorValues.typedWeight(v)) }
            }
            .accessibilityLabel("Peso de la serie \(i + 1) de \(exercise.name)")
            NumberField(value: reps, placeholder: "10", decimal: false) { v in
                guard v != reps, v.contains(where: \.isNumber) else { return }
                edit { PlanEditorValues.withTarget($0, at: i, reps: v + suffix) }
            }
            .accessibilityLabel("\(seconds ? "Segundos" : "Repeticiones") de la serie \(i + 1) de \(exercise.name)")
            if series > 1 {
                removeButton("Quitar la serie \(i + 1) de \(exercise.name)") { edit { PlanEditorValues.removeSet($0, at: i) } }
            } else {
                Color.clear.frame(width: SetGrid.check, height: 1)
            }
        }
        .padding(.vertical, 6)
        if kind == .drop { dropRows(i) }
    }

    @ViewBuilder private func dropRows(_ i: Int) -> some View {
        let drops = PlanEditorValues.setDrops(exercise, at: i) ?? []
        ForEach(Array(drops.enumerated()), id: \.offset) { di, drop in
            let weight = drop.weight.replacingOccurrences(of: ".", with: ",")
            HStack(spacing: SetGrid.spacing) {
                Image(systemName: "arrow.down.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
                    .frame(width: SetGrid.number).accessibilityHidden(true)
                NumberField(value: weight, placeholder: "kg", decimal: true) { v in
                    guard v != weight else { return }
                    edit { PlanEditorValues.updateSetDrop($0, at: i, dropIndex: di, weight: PlanEditorValues.typedWeight(v)) }
                }
                .accessibilityLabel("Peso de la bajada \(di + 1) de la serie \(i + 1)")
                NumberField(value: String(drop.reps), placeholder: "10", decimal: false) { v in
                    guard let n = Int(v), n != drop.reps else { return }
                    edit { PlanEditorValues.updateSetDrop($0, at: i, dropIndex: di, reps: n) }
                }
                .accessibilityLabel("Repeticiones de la bajada \(di + 1) de la serie \(i + 1)")
                removeButton("Quitar la bajada \(di + 1) de la serie \(i + 1)") { edit { PlanEditorValues.removeSetDrop($0, at: i, dropIndex: di) } }
            }
        }
        Button { Haptics.tap(); edit { PlanEditorValues.addSetDrop($0, at: i) } } label: {
            Label("Otra bajada", systemImage: "plus").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, SetGrid.number + SetGrid.spacing)
    }

    private func removeButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: {
            Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.muted)
                .frame(width: SetGrid.check, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Valores del editor de rutina, como `planEditorValues.ts` en la web (mismas reglas y mismos
/// patrones). Lo guardado se respeta tal cual: unas reps «8-12», «20-60s» o un descanso «75 s» /
/// «2 min» no se convierten al abrir ni al guardar; solo cambian cuando el usuario pulsa − / +,
/// escribe en el campo, cambia entre «Fijo» y «Rango» o elige otro descanso. Al cambiar algo se
/// escribe en el formato del generador: reps «10», «8-12», «30s», «20-60s» y descansos «90s».
/// Tipo de cada serie de la rutina, como en el entreno (`SetKind`): normal si no hay plan.
enum RoutineSetKind: String {
    case warmup, normal, failure, drop
    /// El mismo tipo del entreno: su letra, su nombre y su color.
    var kind: SetKind { switch self { case .warmup: .warmup; case .normal: .normal; case .failure: .failure; case .drop: .drop } }
    init(_ kind: SetKind) { self = switch kind { case .warmup: .warmup; case .normal: .normal; case .failure: .failure; case .drop: .drop } }
}

enum PlanEditorValues {
    // MARK: Series de la rutina

    /// Tipo planeado de la serie `index` (normal si la rutina no dice nada).
    static func setKind(_ ex: GymExercise, at index: Int) -> RoutineSetKind {
        guard let kinds = ex.set_kinds, index < kinds.count else { return .normal }
        return RoutineSetKind(rawValue: kinds[index]) ?? .normal
    }

    /// Bajadas de la serie `index` (nil si la serie no es dropset o no llega hasta ahí).
    static func setDrops(_ ex: GymExercise, at index: Int) -> [SetLog.Drop]? {
        guard let set_drops = ex.set_drops, index < set_drops.count else { return nil }
        return set_drops[index]
    }

    /// Cambia el tipo de una serie; la lista se ajusta a las series del ejercicio (sin huecos).
    /// Al pasar a dropset añade una bajada vacía si la serie no tiene; al salir de dropset las quita.
    static func withSetKind(_ ex: GymExercise, at index: Int, _ kind: RoutineSetKind) -> GymExercise {
        var e = ex
        let series = max(1, e.series)
        var kinds = (0..<series).map { setKind(e, at: $0) }
        let previous = kinds[index]
        kinds[index] = kind

        var set_drops = e.set_drops ?? Array<[SetLog.Drop]?>(repeating: nil, count: series)
        while set_drops.count < series { set_drops.append(nil) }
        set_drops = Array(set_drops.prefix(series))

        if kinds[index] == .drop, previous != .drop, set_drops[index] == nil {
            set_drops[index] = [SetLog.Drop(reps: e.repsTarget, weight: "")]
        } else if kinds[index] != .drop, previous == .drop {
            set_drops[index] = nil
        }

        e.set_kinds = kinds.allSatisfy { $0 == .normal } ? nil : kinds.map(\.rawValue)
        e.set_drops = set_drops.allSatisfy { $0 == nil } ? nil : set_drops
        return e
    }

    /// La tabla de series, como la del entreno (`withSetTarget`, `addRoutineSet` y `removeRoutineSet` en la web).
    private static func targets(_ ex: GymExercise) -> [GymExercise.SetTarget] { (0..<max(1, ex.series)).map(ex.target) }

    /// Guarda las series: si todas son iguales, basta con los datos del ejercicio.
    private static func saving(_ ex: GymExercise, _ list: [GymExercise.SetTarget]) -> GymExercise {
        guard let first = list.first else { return ex }
        var e = ex
        e.series = list.count; e.weight = first.weight; e.reps = first.reps
        e.set_targets = list.allSatisfy { $0 == first } ? nil : list
        return e
    }

    /// Cambia una serie y, con ella, las siguientes que llevaban lo mismo: se escribe una vez.
    static func withTarget(_ ex: GymExercise, at index: Int, weight: String? = nil, reps: String? = nil) -> GymExercise {
        var list = targets(ex)
        guard list.indices.contains(index) else { return ex }
        let before = list[index]
        for i in index..<list.count {
            if i > index, (weight != nil && list[i].weight != before.weight) || (reps != nil && list[i].reps != before.reps) { break }
            if let weight { list[i].weight = weight }
            if let reps { list[i].reps = reps }
        }
        return saving(ex, list)
    }

    /// «Añadir serie»: una más, igual que la última.
    static func addSet(_ ex: GymExercise) -> GymExercise {
        let list = targets(ex)
        guard list.count < 10, let last = list.last else { return ex }
        return saving(ex, list + [last])
    }

    /// Quita la serie `index` con su tipo y sus bajadas (siempre queda una).
    static func removeSet(_ ex: GymExercise, at index: Int) -> GymExercise {
        var list = targets(ex)
        guard list.count > 1, list.indices.contains(index) else { return ex }
        list.remove(at: index)
        var e = saving(ex, list)
        if var kinds = e.set_kinds, kinds.indices.contains(index) { kinds.remove(at: index); e.set_kinds = kinds }
        if var drops = e.set_drops, drops.indices.contains(index) { drops.remove(at: index); e.set_drops = drops }
        return e
    }

    /// Añade una bajada vacía a la serie `index` (peso vacío, reps iguales al objetivo de la serie principal).
    static func addSetDrop(_ ex: GymExercise, at index: Int) -> GymExercise {
        var e = ex
        let series = max(1, e.series)
        var set_drops = e.set_drops ?? Array<[SetLog.Drop]?>(repeating: nil, count: series)
        while set_drops.count < series { set_drops.append(nil) }
        set_drops[index] = (set_drops[index] ?? []) + [SetLog.Drop(reps: e.repsTarget, weight: "")]
        e.set_drops = set_drops.allSatisfy { $0 == nil } ? nil : set_drops
        return e
    }

    /// Quita la bajada `dropIndex` de la serie `index`.
    static func removeSetDrop(_ ex: GymExercise, at index: Int, dropIndex: Int) -> GymExercise {
        var e = ex
        guard var drops = e.set_drops?[index], dropIndex >= 0, dropIndex < drops.count else { return e }
        drops.remove(at: dropIndex)
        var set_drops = e.set_drops ?? Array<[SetLog.Drop]?>(repeating: nil, count: max(1, e.series))
        while set_drops.count < max(1, e.series) { set_drops.append(nil) }
        set_drops[index] = drops.isEmpty ? nil : drops
        e.set_drops = set_drops.allSatisfy { $0 == nil } ? nil : set_drops
        return e
    }

    /// Actualiza una bajada de la serie `index`.
    static func updateSetDrop(
        _ ex: GymExercise, at index: Int, dropIndex: Int,
        reps: Int? = nil, weight: String? = nil
    ) -> GymExercise {
        var e = ex
        guard var drops = e.set_drops?[index], dropIndex >= 0, dropIndex < drops.count else { return e }
        if let reps { drops[dropIndex].reps = reps }
        if let weight { drops[dropIndex].weight = weight }
        var set_drops = e.set_drops ?? Array<[SetLog.Drop]?>(repeating: nil, count: max(1, e.series))
        while set_drops.count < max(1, e.series) { set_drops.append(nil) }
        set_drops[index] = drops
        e.set_drops = set_drops.allSatisfy { $0 == nil } ? nil : set_drops
        return e
    }

    // MARK: Repeticiones

    /// Reps leídas: un número, un rango o un texto que no se entiende («AMRAP»), que se enseña tal cual.
    /// La unidad es «» (repeticiones) o «s» (segundos, isométricos).
    enum Reps: Equatable {
        case fixed(Int, unit: String)
        case range(Int, Int, unit: String)
        case text(String, base: Int)

        var unit: String {
            switch self {
            case let .fixed(_, unit), let .range(_, _, unit): return unit
            case .text: return ""
            }
        }
        var isRange: Bool { if case .range = self { return true } else { return false } }
        /// Número del que parten − y + (en un rango, el mínimo).
        var base: Int {
            switch self {
            case let .fixed(n, _): return n
            case let .range(low, _, _): return low
            case let .text(_, n): return n
            }
        }
        /// Lo guardado que no es un número ni un rango («AMRAP»): se enseña tal cual.
        var storedText: String? { if case let .text(text, _) = self { return text } else { return nil } }
    }

    /// «10», «8-12», «8 – 12», «30s», «20-60 s». Mismo patrón que `REPS_PATTERN` en la web.
    static let repsPattern = #"^(\d{1,3})(?:\s*-\s*(\d{1,3}))?(\s*s)?$"#
    private static let repsRegex = try! NSRegularExpression(pattern: repsPattern, options: [.caseInsensitive])

    /// Márgenes de − / +: reps de 1 en 1 (1–100) y segundos de 5 en 5 (5–600). `spread` abre un rango desde un número.
    static func repsLimits(_ unit: String) -> (min: Int, max: Int, step: Int, spread: Int) {
        unit == "s" ? (min: 5, max: 600, step: 5, spread: 10) : (min: 1, max: 100, step: 1, spread: 2)
    }

    private static func clamp(_ n: Int, _ low: Int, _ high: Int) -> Int { max(low, min(high, n)) }

    private static func firstNumber(_ text: String) -> Int? {
        text.split(whereSeparator: { !($0.isASCII && $0.isNumber) }).compactMap { Int($0) }.first
    }

    /// Grupos de la primera coincidencia (nil si no casa; cada grupo vacío, nil).
    private static func groups(_ regex: NSRegularExpression, _ text: String) -> [String?]? {
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
    }

    private static func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Reps tal como están guardadas («10», «8-12», «30 s»); sin dato, «10».
    static func repsText(_ reps: String) -> String {
        let text = trimmed(reps)
        return text.isEmpty ? "10" : text
    }

    static func parseReps(_ reps: String) -> Reps {
        let text = repsText(reps)
        let clean = text.replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: "—", with: "-")
        guard let g = groups(repsRegex, clean), let first = g[1], let a = Int(first) else {
            return .text(text, base: firstNumber(text) ?? 10)
        }
        let unit = g[3] != nil ? "s" : ""
        guard let second = g[2] else { return .fixed(a, unit: unit) }
        guard let b = Int(second) else { return .text(text, base: a) }
        if b == a { return .fixed(a, unit: unit) }
        return .range(min(a, b), max(a, b), unit: unit)
    }

    /// Lo que se guarda: «10», «8-12», «30s», «20-60s» (un texto sin tocar, tal cual).
    static func formatReps(_ value: Reps) -> String {
        switch value {
        case let .fixed(n, unit): return "\(n)\(unit)"
        case let .range(low, high, unit): return "\(low)-\(high)\(unit)"
        case let .text(text, _): return text
        }
    }

    /// «Rango» desde un número: se abre a su alrededor («10» → «8-12», «30s» → «20-40s»).
    static func toRange(_ value: Reps) -> Reps {
        if value.isRange { return value }
        let unit = value.unit
        let l = repsLimits(unit)
        let low = clamp(value.base - l.spread, l.min, l.max - l.step)
        let high = clamp(value.base + l.spread, low + l.step, l.max)
        return .range(low, high, unit: unit)
    }

    /// «Fijo» desde un rango: su número central («8-12» → «10», «20-60s» → «40s»).
    static func toFixed(_ value: Reps) -> Reps {
        switch value {
        case .fixed: return value
        case let .text(_, n): return .fixed(clamp(n, 1, 100), unit: "")
        case let .range(low, high, unit): return .fixed((low + high + 1) / 2, unit: unit)
        }
    }

    /// Reps en el resumen de la fila: «10 reps», «1 rep», «8-12 reps», «30 s», «20-60 s» o el texto guardado.
    static func repsLabel(_ reps: String) -> String {
        let value = parseReps(reps)
        switch value {
        case let .text(text, _): return text.contains(where: \.isLetter) ? text : "\(text) reps"
        case let .fixed(n, unit): return unit == "s" ? "\(n) s" : "\(n) \(n == 1 ? "rep" : "reps")"
        case let .range(low, high, unit): return unit == "s" ? "\(low)-\(high) s" : "\(low)-\(high) reps"
        }
    }

    /// Lo mismo para VoiceOver: «de 8 a 12 repeticiones», «30 segundos».
    static func repsSpoken(_ reps: String) -> String {
        let value = parseReps(reps)
        let noun = value.unit == "s" ? ("segundo", "segundos") : ("repetición", "repeticiones")
        switch value {
        case let .text(text, _): return text
        case let .range(low, high, _): return "de \(low) a \(high) \(noun.1)"
        case let .fixed(n, _): return "\(n) \(n == 1 ? noun.0 : noun.1)"
        }
    }

    // MARK: Descanso

    /// «Otro» descanso: de 10 s a 10 min, de 15 en 15 con − / + (`REST_LIMITS` en la web).
    static let restMin = 10
    static let restMax = 600
    static let restStep = 15

    /// «1:30». Mismo patrón que `REST_CLOCK` en la web.
    static let restClock = #"^(\d{1,2}):([0-5]\d)$"#
    /// «2 min», «2,5 min», «1 min 30 s». Mismo patrón que `REST_MINUTES` en la web.
    static let restMinutes = #"^(\d{1,2}(?:[.,]\d)?)\s*min(?:utos?|s)?\.?(?:\s*(\d{1,2})\s*s)?$"#
    /// «90», «90s», «90 s», «90 seg». Mismo patrón que `REST_PLAIN` en la web.
    static let restPlain = #"^(\d{1,3})\s*(?:s|seg|segundos?)?\.?$"#
    private static let clockRegex = try! NSRegularExpression(pattern: restClock)
    private static let minutesRegex = try! NSRegularExpression(pattern: restMinutes, options: [.caseInsensitive])
    private static let plainRegex = try! NSRegularExpression(pattern: restPlain, options: [.caseInsensitive])

    /// Segundos de un descanso escrito de cualquier forma («90s», «75 s», «2 min», «1:30»); nil si no se entiende.
    static func restSeconds(_ rest: String) -> Int? {
        let text = trimmed(rest)
        if let g = groups(clockRegex, text), let m = Int(g[1] ?? ""), let s = Int(g[2] ?? "") { return m * 60 + s }
        if let g = groups(minutesRegex, text), let minutes = Double((g[1] ?? "").replacingOccurrences(of: ",", with: ".")) {
            return Int((minutes * 60).rounded()) + (Int(g[2] ?? "") ?? 0)
        }
        if let g = groups(plainRegex, text), let s = Int(g[1] ?? "") { return s }
        return nil
    }

    /// Lo que se guarda al elegir un descanso: el formato del generador («90s», «180s»).
    static func restValue(_ seconds: Int) -> String { "\(seconds)s" }

    /// Descanso en pantalla: «45 s», «90 s», «2 min», «2,5 min», «3 min».
    static func formatRest(_ seconds: Int) -> String {
        seconds < 120 || seconds % 30 != 0 ? "\(seconds) s" : "\(seconds / 60)\(seconds % 60 != 0 ? ",5" : "") min"
    }

    /// Lo mismo para VoiceOver: «90 segundos», «2 minutos», «2,5 minutos».
    static func formatRestSpoken(_ seconds: Int) -> String {
        seconds < 120 || seconds % 30 != 0
            ? "\(seconds) \(seconds == 1 ? "segundo" : "segundos")"
            : "\(seconds / 60)\(seconds % 60 != 0 ? ",5" : "") minutos"
    }

    /// Segundos que se enseñan: los guardados, o 90 si no hay descanso (lo mismo que dice el resumen).
    private static func shownRest(_ rest: String) -> Int? { trimmed(rest).isEmpty ? 90 : restSeconds(rest) }

    /// Descanso en el resumen de la fila («180s» → «3 min»); lo que no se entiende, tal cual.
    static func restLabel(_ rest: String) -> String { shownRest(rest).map(formatRest) ?? trimmed(rest) }

    static func restSpoken(_ rest: String) -> String { shownRest(rest).map(formatRestSpoken) ?? trimmed(rest) }

    /// ¿El descanso es uno de los rápidos? Si no («75 s», «45s»), se ve elegido «Otro», sin cambiarlo.
    static func restIsQuick(_ rest: String, quick: [Int]) -> Bool {
        guard let s = shownRest(rest) else { return false }
        return quick.contains(s)
    }

    /// Número del que parte el contador de «Otro»: los segundos guardados, su primera cifra o 90.
    static func restBase(_ rest: String) -> Int { shownRest(rest) ?? firstNumber(rest) ?? 90 }

    // MARK: Peso

    /// Peso escrito («62,5»): solo cifras y una coma decimal, guardado con punto («62.5»). Una segunda
    /// coma no cuenta («62,5,» sigue siendo «62.5»). Es `typedWeight` en la web.
    static func typedWeight(_ text: String) -> String {
        let clean = text.filter { ($0.isASCII && $0.isNumber) || $0 == "," || $0 == "." }
            .replacingOccurrences(of: ",", with: ".")
        let parts = clean.split(separator: ".", omittingEmptySubsequences: false)
        guard let whole = parts.first else { return "" }
        return parts.count > 1 ? "\(whole).\(parts.dropFirst().joined())" : String(whole)
    }

    // MARK: Fila

    static func seriesLabel(_ n: Int) -> String { "\(n) \(n == 1 ? "serie" : "series")" }

    /// «3 series · 8-12 reps · 90 s» (y «1 serie», «20-60 s», «3 min»). Igual que `exerciseSummary` en la web.
    static func summary(_ e: GymExercise) -> String {
        [seriesLabel(e.series), repsLabel(e.reps), restLabel(e.rest)].joined(separator: " · ")
    }

    /// «Remo con barra: 4 series, de 8 a 12 repeticiones, descanso de 75 segundos» (`exerciseSpoken`).
    static func spoken(_ e: GymExercise) -> String {
        "\(e.name): \(seriesLabel(e.series)), \(repsSpoken(e.reps)), descanso de \(restSpoken(e.rest))"
    }

    /// Fila con su clave estable (no su posición): al subirla o bajarla sigue abierta (`rowKeys` en la web).
    struct KeyedExercise: Identifiable {
        let id: String
        let index: Int
        let exercise: GymExercise
    }

    static func keyed(_ list: [GymExercise]) -> [KeyedExercise] {
        var seen: [String: Int] = [:]
        return list.enumerated().map { index, ex in
            let base = "\(ex.exercise_id)|\(ex.name)"
            let n = seen[base, default: 0]
            seen[base] = n + 1
            return KeyedExercise(id: "\(base)#\(n)", index: index, exercise: ex)
        }
    }
}

/// Fila del buscador de ejercicios (misma forma en disco y en memoria). La modalidad y los datos de
/// la huella son opcionales: las copias guardadas antes no los traen y se siguen leyendo.
struct ExercisePickerRow: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let muscle_group: String?
    let image_url: String?
    var exercise_type: String? = nil
    var movement_pattern: String? = nil
    var stimulus_type: String? = nil
    var load_level: String? = nil
    /// Clip de técnica: la fila se mueve en bucle sobre su foto (como `ExercisePicker.tsx`).
    var video_url: String? = nil

    /// Columnas que pide el buscador (como `ExercisePicker.tsx`).
    static let columns = "id,name,muscle_group,image_url,exercise_type,movement_pattern,stimulus_type,load_level,video_url"
}

/// Catálogo del buscador: memoria → disco → red, compartido por toda la app. Se calienta al
/// abrir la app para que «Añadir ejercicio» aparezca lleno al instante, sin rueda.
enum ExerciseCatalogStore {
    private static let key = "exercise-picker-catalog"
    private static let lock = NSLock()
    private static var memory: [ExercisePickerRow]?
    private static var warmed = false
    private static var warming = false

    static var cached: [ExercisePickerRow] {
        lock.lock(); defer { lock.unlock() }
        if let memory { return memory }
        let rows = Snapshots.load([ExercisePickerRow].self, key) ?? []
        memory = rows
        return rows
    }

    static func store(_ rows: [ExercisePickerRow]) {
        lock.withLock { memory = rows }
        Snapshots.save(rows, key)
    }

    /// Descarga el catálogo una vez por arranque. Sin red se queda la copia del disco.
    static func warm() async {
        let skip = lock.withLock { () -> Bool in
            let s = warmed || warming
            if !s { warming = true }
            return s
        }
        guard !skip else { return }
        defer { lock.withLock { warming = false } }
        if let rows = try? await fetchAll(), !rows.isEmpty {
            store(rows)
            lock.withLock { warmed = true }
        }
    }

    /// Toda la biblioteca por páginas de 1.000 (como `fetchAllRows` en `ExercisePicker.tsx`), con un orden
    /// estable: nombre y después id. `filter` añade la búsqueda, el grupo o la modalidad del buscador.
    static func fetchAll(_ filter: (PostgrestFilterBuilder) -> PostgrestFilterBuilder = { $0 }) async throws -> [ExercisePickerRow] {
        try await Backend.allRows { from, to -> [ExercisePickerRow] in
            // Solo lo publicado: una cuenta de administrador también lee los borradores.
            try await filter(Backend.client.from("exercises").select(ExercisePickerRow.columns).eq("status", value: "published"))
                .order("name").order("id").range(from: from, to: to).execute().value
        }
    }
}

/// Buscador de la biblioteca de ejercicios (`ExercisePicker.tsx`): mismos textos, filtros y filas
/// que la web. Se tocan todos los que se quieran (su orden va en el círculo dorado) y se añaden de
/// una vez con el botón de abajo. Los que ya están en la sesión se ven, atenuados, sin repetirse.
struct ExercisePickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.tourDemo) private var demo
    let existing: Set<String>
    var onPick: ([GymExercise]) -> Void

    /// Modalidad y grupo, en el mismo orden que `TYPES` y `GROUPS` en la web.
    static let types = ["Todo", "Gimnasio", "Calistenia"]
    static let groups = ["Todos", "Pecho", "Espalda", "Hombros", "Piernas", "Glúteos", "Isquiotibiales", "Bíceps", "Tríceps", "Core", "Gemelos"]

    private typealias Row = ExercisePickerRow
    /// Arranca ya con la copia del teléfono: la lista aparece al instante y la red solo la afina.
    @State private var rows: [Row] = ExerciseCatalogStore.cached
    @State private var query = ""
    /// Ids elegidos, en el orden en que se tocaron, y sus filas (siguen aunque un filtro las oculte).
    @State private var selected: [String] = []
    @State private var picked: [String: Row] = [:]
    @State private var group = "Todos"
    @State private var type = "Todo"
    @State private var loading = true
    @State private var failed = false
    /// Última lista completa descargada. Vive en el teléfono para que el buscador siga
    /// funcionando en el gimnasio sin cobertura (y al abrir en frío sin red).
    @State private var catalog: [Row] = ExerciseCatalogStore.cached
    @State private var offline = false

    /// La lista se pinta al momento con la copia del teléfono y el servidor la afina: la biblioteca
    /// entera (por páginas de 1.000, nunca solo las primeras) o lo que encaja con la búsqueda y los filtros.
    private var searchKey: String { "\(query)|#\(group)|\(type)" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Toca todos los que quieras.").font(.apSubhead).foregroundStyle(Palette.muted)
                    SearchPill(prompt: "Buscar por nombre o músculo", text: $query)
                    chips
                    if offline {
                        Label("Sin conexión: mostrando la última lista descargada.", systemImage: "wifi.slash")
                            .font(.apFootnote).foregroundStyle(Palette.muted)
                    }
                    content.padding(.top, 4)
                }
                .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 24)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
                .tourScroll()
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .safeAreaInset(edge: .bottom) { footer }
            .onTourTap(demo) { tap in
                if let i = ["pick0", "pick1"].firstIndex(of: tap), rows.indices.contains(i) { withAnimation(.snappy) { toggle(rows[i]) } }
            }
            .navigationTitle("Añadir ejercicios")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() }.tint(Palette.foreground) }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 640)
        #endif
        // Se pinta al momento con la copia del teléfono (sin rueda al abrir ni al escribir) y,
        // en paralelo, se pide al servidor: su respuesta solo afina la lista cuando llega.
        .task(id: searchKey) {
            let text = query.trimmingCharacters(in: .whitespaces)
            if !catalog.isEmpty {
                let local = localMatches(text)
                if local != rows { rows = local }
            } else {
                await ExerciseCatalogStore.warm()
                if catalog.isEmpty { catalog = ExerciseCatalogStore.cached }
                if !catalog.isEmpty {
                    let local = localMatches(text)
                    if local != rows { rows = local }
                }
            }
            // Espera corta al escribir (y cancela la búsqueda anterior): una sola petición por pausa.
            if !text.isEmpty || group != "Todos" || type != "Todo" { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await load()
        }
    }

    /// Modalidad y grupo en dos filas (como la web): en una sola, «Todo» y «Todos» iban pegados
    /// y el grupo quedaba cortado al borde.
    private var chips: some View {
        // Como la Biblioteca (ref. 04): la modalidad en el control segmentado y el grupo en cápsulas doradas.
        VStack(alignment: .leading, spacing: 10) {
            SegmentedPill(options: Self.types, selection: Binding(
                get: { Self.types.firstIndex(of: type) ?? 0 }, set: { type = Self.types[$0] }))
            FilterChips(options: Self.groups, selection: Binding(
                get: { Self.groups.firstIndex(of: group) ?? 0 }, set: { group = Self.groups[$0] }))
        }
    }

    @ViewBuilder private var content: some View {
        if failed {
            RetryStateView(title: "No hemos podido cargar los ejercicios", message: "Revisa tu conexión y vuelve a intentarlo.", hint: "Vuelve a pedir los ejercicios", button: "Reintentar") {
                Task { await load() }
            }
        } else if loading && rows.isEmpty {
            // La firma de marca (el AP latiendo), nunca la rueda del sistema.
            VStack(spacing: 12) {
                BrandLoader(size: 28)
                Text("Cargando ejercicios…").font(.apFootnote).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 48)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cargando ejercicios")
        } else if rows.isEmpty {
            EmptyStateView(symbol: "magnifyingglass", title: "Prueba con otro nombre",
                           message: "Busca por ejercicio o músculo, o quita algún filtro.")
        } else {
            // Filas en un grupo sin borde, como la biblioteca.
            LazyVStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    pickerRow(row, separator: index < rows.count - 1).tourTarget(demo && index < 2 ? "pick\(index)" : nil)
                }
            }
        }
    }

    /// Miniatura, nombre, «grupo · modalidad» (y «Ya en la sesión») y el círculo con su orden.
    private func pickerRow(_ row: Row, separator: Bool) -> some View {
        let order = selected.firstIndex(of: row.id)
        let inSession = existing.contains(row.name)
        let info = [row.muscle_group, row.exercise_type, inSession ? "Ya en la sesión" : nil]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return Button { toggle(row) } label: {
            HStack(spacing: 12) {
                ExerciseThumb(url: row.image_url, size: 52, name: row.name, muscleGroup: row.muscle_group,
                              pattern: row.movement_pattern, stimulus: row.stimulus_type, load: row.load_level, video: row.video_url)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name).font(.apBody.weight(.semibold)).rowLine()
                    if !info.isEmpty { Text(info).font(.apFootnote).foregroundStyle(Palette.muted).rowLine() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                selectionMark(order)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(inSession)
        .opacity(inSession ? 0.5 : 1)
        .overlay(alignment: .bottom) {
            // El separador nace donde empieza el texto (12 + 48 + 12).
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(info.isEmpty ? row.name : "\(row.name), \(info)")
        .accessibilityValue(order.map { "Elegido, \($0 + 1)º" } ?? "")
        .accessibilityAddTraits(order != nil ? [.isButton, .isSelected] : .isButton)
    }

    /// Círculo de selección: dorado con el orden en que se tocó, o un aro gris.
    private func selectionMark(_ order: Int?) -> some View {
        ZStack {
            if let order {
                Circle().fill(Palette.brandGold)
                Text("\(order + 1)").font(.figure(size: 16)).monospacedDigit().foregroundStyle(Palette.onGold)
            } else {
                Circle().strokeBorder(Palette.muted.opacity(0.4), lineWidth: 1.5)
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityHidden(true)
    }

    /// La única acción dorada: «Añadir 3 ejercicios» (o «Elige ejercicios» mientras no hay ninguno).
    private var footer: some View {
        Button(selected.isEmpty ? "Elige ejercicios" : "Añadir \(ExerciseLibraryCatalog.count(selected.count))") { add() }
            .buttonStyle(.pill)
            .disabled(selected.isEmpty)
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                Palette.background.opacity(0.92).ignoresSafeArea(edges: .bottom)
            }
    }

    /// Petición al servidor con los filtros actuales (nombre/músculo, grupo y modalidad), por páginas de
    /// 1.000 hasta la última: con el catálogo importado ningún ejercicio se queda fuera.
    private func fetch(text: String) async throws -> [Row] {
        let group = group, type = type
        return try await ExerciseCatalogStore.fetchAll { base in
            var request = base
            if !text.isEmpty {
                // Búsqueda sin acentos ni mayúsculas: «biceps» encuentra «Bíceps».
                let clean = text.replacingOccurrences(of: "%", with: "").replacingOccurrences(of: ",", with: " ")
                request = request.or("name.ilike.%\(clean)%,muscle_group.ilike.%\(clean)%")
            }
            if group != "Todos" { request = request.eq("muscle_group", value: group) }
            // «Calistenia» incluye lo mixto, como en la web.
            if type == "Calistenia" { request = request.in("exercise_type", values: ["Calistenia", "Mixto"]) }
            else if type != "Todo" { request = request.eq("exercise_type", value: type) }
            return request
        }
    }

    private func load() async {
        loading = true
        failed = false
        defer { loading = false }
        let text = query.trimmingCharacters(in: .whitespaces)
        do {
            var result: [Row]
            do {
                result = try await fetch(text: text)
            } catch {
                guard !Task.isCancelled else { return }
                // Un reintento corto: al abrir en frío el primer intento puede adelantarse al
                // refresco de la sesión o a que el móvil recupere cobertura.
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                result = try await fetch(text: text)
            }
            guard !Task.isCancelled else { return }
            rows = result
            offline = false
            if text.isEmpty, group == "Todos", type == "Todo" {
                // El catálogo completo queda en el teléfono: sin red se busca en esta copia.
                catalog = result
                ExerciseCatalogStore.store(result)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if !catalog.isEmpty {
                // Sin conexión: se filtra la copia local por nombre, músculo, grupo y modalidad.
                rows = localMatches(text)
                offline = true
            } else if rows.isEmpty {
                failed = true
            }
        }
    }

    /// Búsqueda en la copia del teléfono, sin acentos ni mayúsculas (igual que `ilike`).
    private func localMatches(_ text: String) -> [Row] {
        func key(_ value: String) -> String {
            value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        }
        let needle = key(text)
        return catalog.filter { row in
            if group != "Todos", row.muscle_group != group { return false }
            if type != "Todo", !(row.exercise_type == type || (type == "Calistenia" && row.exercise_type == "Mixto")) { return false }
            guard !needle.isEmpty else { return true }
            return key(row.name).contains(needle) || key(row.muscle_group ?? "").contains(needle)
        }
    }

    private func chip(_ label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button { Haptics.selection(); action() } label: {
            Text(label).font(.apSubhead.weight(active ? .semibold : .medium))
                .foregroundStyle(active ? Palette.background : Palette.foreground)
                .padding(.horizontal, 14).frame(height: 36)
                .background(Capsule().fill(active ? Palette.foreground : Palette.secondary))
                .padding(.trailing, 8).frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func toggle(_ row: Row) {
        Haptics.selection()
        if let i = selected.firstIndex(of: row.id) {
            selected.remove(at: i)
            picked[row.id] = nil
        } else {
            selected.append(row.id)
            picked[row.id] = row
        }
    }

    /// Nuevos ejercicios con los valores por defecto de la web: 3 × 10, 90 s de descanso.
    private func add() {
        let list = selected.compactMap { picked[$0] }.map { r in
            GymExercise(exercise_id: r.id, name: r.name, series: 3, reps: "10", weight: "", rest: "90 s",
                        image_url: r.image_url, muscle_group: r.muscle_group)
        }
        guard !list.isEmpty else { return }
        Haptics.tap()
        onPick(list)
        dismiss()
    }
}
