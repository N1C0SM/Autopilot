import SwiftUI
import PhotosUI
import Supabase

/// «Nueva rutina» y «Editar rutina» (`RoutineEditor.tsx` en la web): nombre, ejercicios con el
/// selector compartido y cada fila con el mismo editor que «Editar mi rutina» (series, reps
/// «Fijo | Rango», descanso rápido u «Otro»). Una sola acción dorada: «Guardar rutina».
struct RoutineEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.tourDemo) private var demo
    let routines: [DayPlan]
    var limitReached = false
    var existingRoutines: [DayPlan] = []
    /// Rutina de la comunidad (Admin → Rutinas): además lleva descripción.
    var about: Binding<String>? = nil
    var onSave: (String, [RoutineDay], String?) async -> Bool
    @State private var aboutChanged = false

    private struct EditableDay: Identifiable, Equatable {
        let id = UUID()
        var weekday: String
        var title: String
        var exercises: [GymExercise]
    }

    @State private var name: String
    @State private var days: [EditableDay]
    @State private var pickingFor: UUID? = nil
    @State private var saving = false
    @State private var failed = false
    @State private var confirmDiscard = false
    @State private var routineId: String?
    @EnvironmentObject private var session: SessionModel
    @State private var cover: String?
    @State private var photoItem: PhotosPickerItem?
    @State private var coverBusy = false
    @State private var coverError: String?

    init(routines: [DayPlan] = [], limitReached: Bool = false, existingRoutines: [DayPlan] = [], about: Binding<String>? = nil,
         onSave: @escaping (String, [RoutineDay], String?) async -> Bool) {
        self.routines = routines
        self.limitReached = limitReached
        self.existingRoutines = existingRoutines
        self.about = about
        self.onSave = onSave
        let first = routines.first
        _name = State(initialValue: first?.routine_name ?? "")
        if !routines.isEmpty {
            _days = State(initialValue: routines.map { EditableDay(weekday: $0.day, title: $0.day_title ?? "", exercises: $0.exercises ?? []) })
            _routineId = State(initialValue: first?.routine_id)
        } else {
            _days = State(initialValue: [])
            // Id desde el principio: la portada subida se guarda con el de la rutina nueva.
            _routineId = State(initialValue: UUID().uuidString)
        }
        _cover = State(initialValue: first?.cover_url)
    }

    private var editing: Bool { !routines.isEmpty }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var dirty: Bool {
        if aboutChanged { return true }
        if editing { return cover != routines.first?.cover_url || trimmedName != (routines.first?.routine_name ?? "").trimmingCharacters(in: .whitespacesAndNewlines) || days != routines.map { EditableDay(weekday: $0.day, title: $0.day_title ?? "", exercises: $0.exercises ?? []) } }
        return !trimmedName.isEmpty || !days.isEmpty
    }
    private var ready: Bool { !trimmedName.isEmpty && !days.isEmpty && days.allSatisfy { !$0.exercises.isEmpty } && !blocked }
    private var blocked: Bool { !editing && limitReached && days.count >= 7 }
    private var totalSets: Int { days.reduce(0) { $0 + $1.exercises.reduce(0) { $0 + $1.series } } }

    var body: some View {
        NavigationStack {
            ScrollView {
                // Rediseño 12-2026: el lenguaje de la app (antetítulo, titular condensado, hairlines y
                // acciones en dorado). Sin cápsulas ni tarjetas dentro de tarjetas.
                VStack(alignment: .leading, spacing: 28) {
                    coverEditor
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nombre").font(.apFootnote).foregroundStyle(Palette.muted)
                        TextField("", text: $name, prompt: Text("Ej. Hipertrofia (4 días)").foregroundStyle(Palette.muted.opacity(0.6)))
                            .font(.apBody)
                            #if os(iOS)
                            .textInputAutocapitalization(.words)
                            #endif
                            .submitLabel(.done)
                            .tourTarget(demo ? "routineName" : nil)
                            .accessibilityLabel("Nombre de la rutina")
                            .padding(.horizontal, 14).frame(minHeight: 48)
                            .surface(Radius.chip)
                        Text("Añade las sesiones de tu semana y los ejercicios de cada una.")
                            .font(.apFootnote).foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                    }
                    if let about {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Descripción (opcional)").font(.apFootnote).foregroundStyle(Palette.muted)
                            TextField("", text: about, prompt: Text("Para quién es y qué se trabaja").foregroundStyle(Palette.muted.opacity(0.6)), axis: .vertical)
                                .font(.apBody).lineLimit(2...5)
                                .padding(.horizontal, 14).padding(.vertical, 12).surface(Radius.chip)
                                .onChange(of: about.wrappedValue) { aboutChanged = true }
                        }
                    }
                    // Resumen de la rutina en filas de dato (ref. 02 · 4): se calcula de sus sesiones.
                    VStack(spacing: 0) {
                        summaryRow("calendar", "Días por semana", "\(days.count) \(days.count == 1 ? "día" : "días")")
                        Divider().overlay(Palette.background.opacity(0.6)).padding(.leading, 50)
                        summaryRow("square.stack.3d.up", "Series totales", "\(totalSets)")
                        Divider().overlay(Palette.background.opacity(0.6)).padding(.leading, 50)
                        summaryRow("lock", "Visibilidad", "Privada")
                    }
                    .surface(Radius.card)
                    if !editing && limitReached { RoutineLimitNote() }

                    ForEach(Array($days.enumerated()), id: \.element.id) { index, $day in
                        sessionEditor(index: index, day: $day)
                    }

                    // Fila de lista de iOS: solo el texto dorado con su «+», sin marcos ni guiones.
                    Button { Haptics.tap(); days.append(EditableDay(weekday: nextWeekday, title: "", exercises: [])) } label: {
                        Label(days.isEmpty ? "Añadir la primera sesión" : "Añadir sesión", systemImage: "plus")
                            .font(.headline).foregroundStyle(Palette.gold)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .tourTarget(demo ? "addSession" : nil)
                    .disabled(days.count >= 7)
                }
                .padding(16)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
                .tourScroll()
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .onTourTap(demo) { tap in
                if tap == "routineName" {
                    Task { for letter in "Mi rutina" { name.append(letter); try? await Task.sleep(for: .milliseconds(70)) } }
                } else if tap == "addSession" {
                    withAnimation(.snappy) { days.append(EditableDay(weekday: "Lunes", title: "Pecho y espalda", exercises: [])) }
                } else if tap == "addExercise" || tap == "addMore", !days.isEmpty {
                    withAnimation(.snappy) { days[0].exercises.append(TourDemo.exercises[tap == "addMore" ? 1 : 0]) }
                } else if tap == "moreSets", !days.isEmpty, !days[0].exercises.isEmpty {
                    withAnimation(.snappy) { days[0].exercises[0].series += 1 }
                }
            }
            .safeAreaInset(edge: .bottom) { footer }
            .navigationTitle(editing ? "Editar rutina" : "Nueva rutina")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { if dirty { confirmDiscard = true } else { dismiss() } }.tint(Palette.foreground)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Guardando…" : "Guardar") { Task { await save() } }
                        .disabled(!ready || saving)
                }
            }
            .confirmationDialog("Tienes cambios sin guardar en esta rutina.", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Descartar cambios", role: .destructive) { dismiss() }
                Button("Seguir editando", role: .cancel) {}
            }
            .sheet(isPresented: Binding(get: { pickingFor != nil }, set: { if !$0 { pickingFor = nil } })) {
                if let dayId = pickingFor, let day = days.first(where: { $0.id == dayId }) {
                    ExercisePickerView(existing: Set(day.exercises.map(\.name))) { picked in
                        if let idx = days.firstIndex(where: { $0.id == dayId }) {
                            days[idx].exercises += picked
                        }
                    }
                    .presentationBackground(Palette.background)
                }
            }
        }
        // Alerta del sistema para papelera de sesión/ejercicio.
        .irreversiblePopup()
        .interactiveDismissDisabled(dirty)
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 680)
        #endif
    }

    // MARK: Portada (foto propia o generada con IA)

    private var exerciseIds: [String] {
        days.flatMap(\.exercises).map(\.exercise_id).filter { !$0.isEmpty }
    }

    /// Portada grande de la rutina, como la de su pantalla de detalle: la foto elegida o generada y, sin
    /// ella, la foto de discos de la app. Abajo, «Elegir foto» y «Generar con IA».
    private var canGenerate: Bool { !trimmedName.isEmpty || !exerciseIds.isEmpty }

    private var coverEditor: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)
        return ZStack(alignment: .bottomLeading) {
            Group {
                if let cover, let url = URL(string: cover), url.scheme == "https" {
                    CachedAsyncImage(url: url, maxSide: 900) { $0.resizable().scaledToFill() } placeholder: {
                        Image(CoverPhoto.name(for: routineId)).resizable().scaledToFill()
                    }
                } else {
                    RoutineTypeCoverImage(name: trimmedName, fallbackKey: routineId)
                }
            }
            .frame(maxWidth: .infinity).frame(height: 190).clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 10) {
                Text(cover == nil ? "Portada de la rutina" : "Tu portada")
                    .font(.apHeadline).foregroundStyle(.white)
                HStack(spacing: 8) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Elegir foto", systemImage: "photo").coverChip()
                    }
                    .buttonStyle(.plain)
                    Button { Task { await generateCover() } } label: {
                        // Sin ejercicios todavía no se puede: va en oscuro (no un dorado apagado ilegible).
                        Label("Generar con IA", systemImage: "sparkles").coverChip(gold: canGenerate)
                            .opacity(canGenerate ? 1 : 0.6)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canGenerate || coverBusy)
                    if cover != nil {
                        Button { Haptics.selection(); cover = nil } label: {
                            Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                                .frame(width: 36, height: 36).background(.black.opacity(0.45), in: Circle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Quitar portada")
                    }
                }
            }
            .padding(14)
            if coverBusy {
                ZStack { Color.black.opacity(0.55); BrandLoader() }
            }
        }
        .frame(height: 190)
        .clipShape(shape)
        .overlay(alignment: .topLeading) {
            if let coverError {
                Text(coverError).font(.apFootnote.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Palette.destructive.opacity(0.85), in: Capsule())
                    .padding(12)
            } else if !canGenerate {
                Text("Pon un nombre para generarla con IA").font(.apFootnote).foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.black.opacity(0.4), in: Capsule())
                    .padding(12)
            }
        }
        .onChange(of: photoItem) { _, item in Task { await uploadPicked(item) } }
    }

    private func uploadPicked(_ item: PhotosPickerItem?) async {
        guard let item, let userId = session.userId else { return }
        coverBusy = true; coverError = nil
        defer { coverBusy = false; photoItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = PlatformImage(data: data) else { coverError = "No se pudo leer la foto"; return }
        #if os(iOS)
        let jpeg = image.jpegData(compressionQuality: 0.8)
        #else
        let jpeg: Data? = image.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0) }?.representation(using: .jpeg, properties: [.compressionFactor: 0.8])
        #endif
        guard let jpeg, let url = await RoutineCoverUpload.upload(userId: userId, routineId: routineId ?? UUID().uuidString, jpeg: jpeg) else {
            Haptics.error(); coverError = "No se pudo subir la foto"; return
        }
        cover = url
        Haptics.success()
    }

    /// Portada propia generada con IA a partir del nombre de la rutina (o, sin nombre, de sus ejercicios).
    private func generateCover() async {
        let ids = exerciseIds
        guard !trimmedName.isEmpty || !ids.isEmpty else { return }
        coverBusy = true; coverError = nil
        defer { coverBusy = false }
        struct Resp: Decodable { let url: String? }
        struct CustomCoverBody: Encodable { let routine: String; let custom: Bool }
        do {
            let resp: Resp = trimmedName.isEmpty
                ? try await Backend.client.functions.invoke("session-cover", options: FunctionInvokeOptions(body: ["exercise_ids": ids]))
                : try await Backend.client.functions.invoke("session-cover", options: FunctionInvokeOptions(body: CustomCoverBody(routine: trimmedName, custom: true)))
            if let url = resp.url { cover = url; Haptics.success() } else { coverError = "No se pudo generar la portada" }
        } catch {
            Haptics.error(); coverError = "No se pudo generar la portada"
        }
    }

    private func summaryRow(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(Palette.foreground).frame(width: 22)
            Text(title).font(.apBody)
            Spacer()
            Text(value).font(.apBody.monospacedDigit()).foregroundStyle(Palette.muted)
        }
        .padding(.horizontal, 14).frame(minHeight: 50)
        .accessibilityElement(children: .combine)
    }

    /// El primer día de la semana que no usa otra sesión (si están todos, lunes).
    private var nextWeekday: String { DayNames.all.first { d in !days.contains { $0.weekday == d } } ?? "Lunes" }

    private static func letter(_ day: String) -> String {
        ["Lunes": "L", "Martes": "M", "Miércoles": "X", "Jueves": "J", "Viernes": "V", "Sábado": "S", "Domingo": "D"][day] ?? String(day.prefix(1))
    }

    /// Una sesión: «SESIÓN 1», el día como semana de letras (como Hoy), el título y sus ejercicios
    /// en filas con hairline. «Añadir ejercicio» en dorado al final.
    private func sessionEditor(index: Int, day: Binding<EditableDay>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Sesión \(index + 1)").font(.apTitle3)
                Spacer()
                Button {
                    Haptics.selection()
                    let sessionID = day.wrappedValue.id
                    IrreversibleConfirmCenter.shared.confirm(
                        title: "¿Quitar esta sesión?", message: "Perderás todos sus ejercicios.",
                        confirmTitle: "Quitar sesión"
                    ) { Haptics.warning(); days.removeAll { $0.id == sessionID } }
                } label: {
                    Image(systemName: "trash").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
                        .frame(width: 44, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Quitar sesión \(index + 1)")
            }
        // El día como la semana de Hoy: el elegido, en blanco sobre negro como toda opción.
        HStack(spacing: 4) {
            ForEach(DayNames.all, id: \.self) { d in
                let on = day.wrappedValue.weekday == d
                let taken = !on && days.contains { $0.weekday == d }
                Button { Haptics.selection(); day.wrappedValue.weekday = d } label: {
                    Text(Self.letter(d)).font(.figure(size: 20))
                        .foregroundStyle(on ? Palette.background : (taken ? Palette.muted.opacity(0.4) : Palette.foreground))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if on { Capsule().fill(Palette.foreground) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(d)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        // «Editar sesión» (ref. 02 · 5): el nombre en su campo con la etiqueta encima.
        VStack(alignment: .leading, spacing: 6) {
            Text("Nombre").font(.apFootnote).foregroundStyle(Palette.muted)
            TextField("", text: day.title, prompt: Text("Ej. Pierna").foregroundStyle(Palette.muted.opacity(0.7)))
                .font(.apBody).textFieldStyle(.plain)
                .padding(.horizontal, 14).frame(minHeight: 46)
                .background(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(Palette.secondary))
                .accessibilityLabel("Nombre de la sesión \(index + 1)")
        }
        // «Ejercicios (6)» con su «+» dorado, y la lista con «−» rojo para quitar y cada fila desplegable.
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Ejercicios (\(day.wrappedValue.exercises.count))").font(.apHeadline)
                Spacer()
                Button { Haptics.selection(); pickingFor = day.wrappedValue.id } label: {
                    Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.gold)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .tourTarget(demo && index == 0 ? "addMore" : nil)
                .accessibilityLabel("Añadir ejercicio a la sesión \(index + 1)")
            }
            if day.wrappedValue.exercises.isEmpty {
                Button { Haptics.selection(); pickingFor = day.wrappedValue.id } label: {
                    Label("Añadir ejercicio", systemImage: "plus")
                        .font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.gold)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(Palette.secondary))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .tourTarget(demo && index == 0 ? "addExercise" : nil)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(day.wrappedValue.exercises.enumerated()), id: \.offset) { idx, ex in
                        if idx > 0 { Divider().overlay(Palette.background.opacity(0.6)).padding(.leading, 96) }
                        RoutineExerciseRow(
                            exercise: ex,
                            index: idx,
                            total: day.wrappedValue.exercises.count,
                            onChange: { day.wrappedValue.exercises[idx] = $0 },
                            onRemove: { day.wrappedValue.exercises.remove(at: idx) }
                        )
                    }
                }
                .background(RoundedRectangle(cornerRadius: Radius.media, style: .continuous).fill(Palette.secondary))
                .clipShape(RoundedRectangle(cornerRadius: Radius.media, style: .continuous))
            }
        }
        }
        // Cada sesión en su tarjeta, como el resto de la app.
        .padding(16)
        .surface(Radius.card)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if failed {
                Text("No se pudo guardar la rutina. Inténtalo de nuevo.").font(.apFootnote).foregroundStyle(Palette.destructive)
                    .multilineTextAlignment(.center)
            }
            if totalSets > 0 {
                Text("\(days.count) \(days.count == 1 ? "sesión" : "sesiones") · \(totalSets) series")
                    .font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
            }
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) {
            Palette.background.opacity(0.92).ignoresSafeArea(edges: .bottom)
        }
    }

    private func save() async {
        guard ready, !saving else { return }
        saving = true
        failed = false
        let routineDays = days.map { RoutineDay(day: $0.weekday, title: $0.title, exercises: $0.exercises, cover: cover) }
        let ok = await onSave(trimmedName, routineDays, routineId)
        saving = false
        if ok { Haptics.success(); dismiss() } else { failed = true; Haptics.error(); A11y.announce("No se pudo guardar la rutina") }
    }
}

struct RoutineLimitNote: View {
    var body: some View {
        Text("\(CustomRoutines.limitMessage).")
            .font(.apSubhead).foregroundStyle(Palette.foreground)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// «Mis rutinas» en Entrenar (`MyRoutines.tsx`): «Nueva rutina» como píldora tranquila junto al título
/// y cada rutina en una tarjeta compacta (nombre, cuántos ejercicios y qué músculos, tres miniaturas con
/// «+N» y una sola acción, «Empezar»); en «···», «Editar», «Duplicar» y «Borrar» (con hoja de
/// confirmación). Debajo, si tus rutinas no llegan a tus días de entreno, «Completar con el autopiloto».
struct MyRoutinesSection: View {
    /// «Completar con el autopiloto» (`AutopilotOffer` en la web): lo ofrece Entrenar cuando
    /// `CustomRoutines.canCompleteWithAutopilot` (plan todo tuyo y menos sesiones que tus días).
    struct Autopilot {
        /// Sesiones tuyas y tus días de entreno: «Tus rutinas cubren 2 de tus 4 días de entreno».
        let own: Int
        let frequency: Int
        /// generate-plan alrededor de tus rutinas y el plan se vuelve a leer: cuántas respetó, o nil si falló.
        let onComplete: () async -> Int?
    }

    private enum Fill: Equatable { case idle, running(own: Int, frequency: Int), done(kept: Int), failed }

    let routines: [DayPlan]
    let limitReached: Bool
    var userId: String? = nil
    var resumableDay: String? = nil
    var doneToday: Set<String> = []
    /// Fila secundaria bajo tus rutinas; nil si no se ofrece.
    var autopilot: Autopilot? = nil
    var onNew: () -> Void
    var onStart: (String) -> Void
    var onEdit: (String) -> Void
    var onDuplicate: (String) async -> Bool
    var onDelete: (String) async -> Bool
    var onApply: ((String) -> Void)? = nil

    @State private var deleting: DayPlan?
    @State private var busy = false
    @State private var appliedKey: String? = nil
    @State private var confirmApply: PendingApply?
    private struct PendingApply { let rid: String; let name: String; let apply: (String) -> Void }
    /// El plan nuevo ya no pide la fila: el aviso de cómo fue (y la carga) se queda en su sitio.
    @State private var fill: Fill = .idle
    /// Miniaturas que se enseñan por rutina (en la fila de «Empezar»); el resto, «+N».
    private let thumbs = 3

    /// Rutinas agrupadas por nombre: una rutina (push/pull/pierna…) se divide en varios días,
    /// y aquí se pintan juntas en una sola tarjeta en vez de N tarjetas iguales.
    private var grouped: [(name: String, days: [DayPlan])] {
        var order: [String] = []
        var dict: [String: [DayPlan]] = [:]
        for r in routines {
            let n = CustomRoutines.routineKey(r)
            if dict[n] == nil { order.append(n) }
            dict[n, default: []].append(r)
        }
        return order.map { key in
            let days = (dict[key] ?? []).sorted { (DayNames.all.firstIndex(of: $0.day) ?? 7) < (DayNames.all.firstIndex(of: $1.day) ?? 7) }
            let display = days.first.map { CustomRoutines.name($0) } ?? CustomRoutines.defaultName
            return (name: display, days: days)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if limitReached {
                Text("\(CustomRoutines.limitMessage).").font(.apFootnote).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
            }
            if routines.isEmpty {
                // «Crear rutina» ya va al pie de Entreno (ref. 02): aquí no se repite.
                EmptyView()
            } else {
                HStack(alignment: .center, spacing: 12) {
                    Text("Rutinas propias").font(.apTitle3)
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { Haptics.tap(); onNew() } label: {
                        Text("Nueva").font(.apSubhead.weight(.semibold))
                        .foregroundStyle(Palette.gold)
                        .lineLimit(1)
                        .frame(height: 36)
                        // Se ve compacta (36) pero su zona táctil mide 44, como `.btn-sm` en la web.
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressableCard(scale: 0.97))
                    .fixedSize()
                    .accessibilityHint(limitReached ? CustomRoutines.limitMessage : "Crea una rutina con tus ejercicios")
                }
                .frame(minHeight: 44)
                VStack(spacing: 0) {
                    ForEach(Array(grouped.enumerated()), id: \.element.name) { index, group in
                        if index > 0 { Divider().overlay(Palette.secondary).padding(.leading, 84) }
                        card(name: group.name, days: group.days)
                    }
                }
                .surface(Radius.card)
            }
        }
        .onAppear {
            if let uid = userId {
                appliedKey = CustomRoutines.applied(userId: uid)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .routineApplied)) { note in
            if let rid = note.object as? String { appliedKey = rid }
            else if let uid = userId { appliedKey = CustomRoutines.applied(userId: uid) }
        }
        // «Aplicar al plan» cambia tu semana: se confirma antes, diciendo qué pasa.
        .confirmationDialog(
            confirmApply.map { "¿Aplicar «\($0.name)»?" } ?? "",
            isPresented: Binding(get: { confirmApply != nil }, set: { if !$0 { confirmApply = nil } }),
            titleVisibility: .visible
        ) {
            Button("Aplicar rutina") {
                if let p = confirmApply { Haptics.success(); appliedKey = p.rid; p.apply(p.rid) }
                confirmApply = nil
            }
            Button("Cancelar", role: .cancel) { confirmApply = nil }
        } message: {
            Text("Tu semana pasa a ser esta rutina: sus sesiones aparecen en Hoy desde ahora. Tu historial y tus récords no cambian.")
        }
        .sheet(item: $deleting) { routine in
            // Borrar: hoja de confirmación, como «¿Descartar entrenamiento?».
            ChoiceSheet(title: "¿Borrar «\(CustomRoutines.name(routine))»?",
                        message: "Se quita de tu plan. Tu historial y tus récords se quedan como están.",
                        primary: busy ? "Borrando…" : "Borrar rutina", destructive: true, cancel: "Cancelar") {
                guard !busy else { return }
                Task {
                    if await performDeleteRoutine(routine) { deleting = nil }
                }
            } onCancel: { deleting = nil }
        }
    }

    private var showFill: Bool {
        switch fill {
        case .running, .done: return true
        case .idle, .failed: return autopilot != nil
        }
    }

    /// Tarjeta compacta bajo tus rutinas (secundaria: la acción dorada de la pantalla es «Empezar sesión»):
    /// cuánto cubren tus rutinas y «Completar con el autopiloto»; mientras trabaja, el AP latiendo; al
    /// terminar, «Hemos respetado tus N rutinas»; si falla, el aviso de error con «Reintentar». Igual que
    /// `AutopilotFillCard` en la web.
    private var autopilotCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch fill {
            case .done(let kept):
                HStack(alignment: .top, spacing: 12) {
                    IconTile(symbol: "checkmark", size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(PlanShield.keptTitle(kept)).font(.apHeadline)
                        Text(PlanShield.description).font(.apFootnote).foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            case .failed:
                HStack(alignment: .top, spacing: 12) {
                    IconTile(symbol: "exclamationmark.triangle", size: 40, tint: Palette.destructive)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(CustomRoutines.fillErrorTitle).font(.apHeadline)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(CustomRoutines.fillErrorDetail).font(.apFootnote).foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
                Button(CustomRoutines.fillRetry) { Task { await completeWithAutopilot() } }
                    .buttonStyle(PillButtonStyle(kind: .secondary, height: 44))
                    .padding(.top, 12)
            case .idle, .running:
                let running = fill != .idle
                let own: Int = { if case .running(let own, _) = fill { return own }; return autopilot?.own ?? 0 }()
                let frequency: Int = { if case .running(_, let frequency) = fill { return frequency }; return autopilot?.frequency ?? 0 }()
                Text(CustomRoutines.fillSummary(own: own, frequency: frequency))
                    .font(.apHeadline.monospacedDigit()).fixedSize(horizontal: false, vertical: true)
                Text(CustomRoutines.fillDetail).font(.apFootnote).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
                // Sin `.disabled` mientras trabaja: el AP se ve entero, no apagado; un segundo toque no hace nada.
                Button { Task { await completeWithAutopilot() } } label: {
                    // Con letra grande, el texto baja de línea centrado y con aire (`py-2.5` en la web).
                    Group {
                        if running {
                            HStack(spacing: 10) {
                                BrandLoader(size: 18).accessibilityHidden(true)
                                Text(CustomRoutines.fillRunning)
                            }
                        } else {
                            Text(CustomRoutines.fillAction)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 10)
                }
                .buttonStyle(PillButtonStyle(kind: .secondary, height: 44))
                .allowsHitTesting(!running)
                .padding(.top, 12)
                .accessibilityLabel(running ? CustomRoutines.fillRunning : CustomRoutines.fillAction)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface()
    }

    private func completeWithAutopilot() async {
        guard let autopilot else { return }
        if case .running = fill { return }
        Haptics.tap()
        fill = .running(own: autopilot.own, frequency: autopilot.frequency)
        A11y.announce(CustomRoutines.fillRunning)
        guard let kept = await autopilot.onComplete() else {
            fill = .failed
            Haptics.error()
            A11y.announce(CustomRoutines.fillErrorTitle)
            return
        }
        let shown = kept > 0 ? kept : autopilot.own
        fill = .done(kept: shown)
        Haptics.success()
        A11y.announce("\(PlanShield.keptTitle(shown)). \(PlanShield.description)")
    }

    /// Borra la rutina entera (todos sus días). Se llama tras la confirmación de la papelera.
    private func performDeleteRoutine(_ routine: DayPlan) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        let rid = routine.routine_id ?? CustomRoutines.routineKey(routine)
        let daysToDelete = routines.filter { ($0.routine_id ?? CustomRoutines.routineKey($0)) == rid }.map(\.day)
        var allOk = true
        for d in daysToDelete {
            let ok = await onDelete(d)
            if !ok { allOk = false; break }
        }
        return allOk
    }

    private func card(name: String, days: [DayPlan]) -> some View {
        let first = days.first
        let isApplied = first.map { appliedKey == CustomRoutines.routineKey($0) } ?? false
        return HStack(spacing: 14) {
            Button { if let first { Haptics.selection(); onEdit(first.day) } } label: {
                HStack(spacing: 14) {
                    Image(RoutineTypeCovers.bundled(for: name) ?? CoverPhoto.name(for: name)).resizable().scaledToFill()
                        .frame(width: 52, height: 52).clipShape(Circle()).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(2).multilineTextAlignment(.leading)
                        Text(DayPlan.countLabel(days.count, "sesión", "sesiones") + (isApplied ? " · En tu plan" : ""))
                            .font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edita la rutina")
            // Lo demás, en el menú del sistema: nada de papeleras a la vista.
            Menu {
                if !isApplied, let apply = onApply, let rid = first.flatMap({ $0.routine_id ?? CustomRoutines.routineKey($0) }) {
                    Button("Aplicar a mi semana", systemImage: "calendar") { confirmApply = PendingApply(rid: rid, name: name, apply: apply) }
                }
                if let first { Button("Editar", systemImage: "pencil") { onEdit(first.day) } }
                Divider()
                Button("Borrar", systemImage: "trash", role: .destructive) {
                    IrreversibleConfirmCenter.shared.confirm(
                        title: "¿Borrar esta rutina?", message: "Perderás también todas sus sesiones.",
                        confirmTitle: "Borrar"
                    ) {
                        Haptics.warning()
                        if let first { Task { _ = await performDeleteRoutine(first) } }
                    }
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.muted)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            #if os(macOS)
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            #endif
            .accessibilityLabel("Más acciones de \(name)")
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
    }
}

/// «Mis rutinas» en Hoy (`RoutinesPreview` en la web): hasta tres filas (miniatura, nombre y
/// resumen) que llevan a Entrenar, con «Ver todas» en la cabecera.
struct RoutinesPreview: View {
    let routines: [DayPlan]
    var onOpen: () -> Void

    var body: some View {
        if !routines.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Rutinas propias").font(.apTitle3).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Ver todas") { Haptics.tap(); onOpen() }
                        .font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.gold)
                        .buttonStyle(.plain).frame(minHeight: 44).padding(.vertical, -12)
                }
                VStack(spacing: 0) {
                    ForEach(Array(routines.prefix(3).enumerated()), id: \.element.day) { index, routine in
                        let first = routine.exercises?.first
                        Button { Haptics.tap(); onOpen() } label: {
                            HStack(spacing: 14) {
                                ExerciseThumb(url: first?.image_url, size: 48, name: first?.name ?? CustomRoutines.name(routine),
                                              muscleGroup: first?.muscle_group, video: first?.video_url)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(CustomRoutines.name(routine)).font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(1)
                                    Text(CustomRoutines.meta(routine)).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                DisclosureChevron()
                                    .foregroundStyle(Palette.muted).accessibilityHidden(true)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                            .contentShape(Rectangle())
                            .overlay(alignment: .top) {
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(CustomRoutines.name(routine)): \(CustomRoutines.meta(routine))")
                        .accessibilityHint("Abre Mis rutinas en Entrenar")
                    }
                }
                .surface()
            }
        }
    }
}

/// «Guardar como rutina» al terminar un entreno vacío (`SaveRoutineSheet.tsx`): el botón y, al
/// tocarlo, una hoja que pide el nombre y guarda los ejercicios y las series hechas.
struct SaveRoutineButton: View {
    let exercises: [GymExercise]
    let suggestedName: String
    let limitReached: Bool
    var onSave: (String, [GymExercise]) async -> TrainingRepo.RoutineCommit
    @State private var open = false
    @State private var saved = false

    var body: some View {
        // Discreto, en la esquina: al terminar manda la tarjeta.
        Button { Haptics.tap(); open = true } label: {
            Image(systemName: saved ? "bookmark.fill" : "bookmark").font(.system(size: 19, weight: .medium))
                .foregroundStyle(saved ? Palette.gold : Palette.foreground)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(saved)
        .accessibilityLabel(saved ? "Guardada en Mis rutinas" : "Guardar como rutina")
        .sheet(isPresented: $open) {
            SaveRoutineSheet(exercises: exercises, suggestedName: suggestedName, limitReached: limitReached, onSave: onSave) {
                saved = true
            }
        }
    }
}

struct SaveRoutineSheet: View {
    @Environment(\.dismiss) private var dismiss
    let exercises: [GymExercise]
    let suggestedName: String
    let limitReached: Bool
    var onSave: (String, [GymExercise]) async -> TrainingRepo.RoutineCommit
    var onSaved: () -> Void
    @State private var name = ""
    @State private var saving = false
    @State private var failed = false
    @State private var full = false

    private var sets: Int { exercises.reduce(0) { $0 + $1.series } }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Guardar como rutina").font(.apTitle3).accessibilityAddTraits(.isHeader)
                Text("\(ExerciseLibraryCatalog.count(exercises.count)) · \(sets) \(sets == 1 ? "serie" : "series"), tal como las has hecho.")
                    .font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if limitReached || full { RoutineLimitNote() }
            VStack(alignment: .leading, spacing: 8) {
                Text("Nombre").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
                    .padding(.leading, 4).accessibilityHidden(true)
                TextField("Ej.: Pierna pesada", text: $name)
                    .font(.apBody).textFieldStyle(.plain)
                    .padding(.horizontal, 20).frame(minHeight: 50)
                    .background(Palette.secondary, in: Capsule())
                    .accessibilityLabel("Nombre")
                if failed {
                    Text("No se pudo guardar la rutina. Inténtalo de nuevo.").font(.apFootnote).foregroundStyle(Palette.destructive)
                }
            }
            Spacer(minLength: 0)
            Button(saving ? "Guardando…" : "Guardar rutina") { Task { await save() } }
                .buttonStyle(.pill)
                .disabled(saving || trimmed.isEmpty || limitReached || full)
            Button("Cancelar") { Haptics.selection(); dismiss() }
                .font(.apHeadline).foregroundStyle(Palette.foreground)
                .frame(maxWidth: .infinity, minHeight: 50).buttonStyle(.plain)
        }
        .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 12)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.card)
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 380)
        #endif
        .onAppear { if name.isEmpty { name = suggestedName } }
    }

    private func save() async {
        guard !saving, !trimmed.isEmpty else { return }
        saving = true
        failed = false
        let result = await onSave(trimmed, exercises)
        saving = false
        switch result {
        case .ok:
            Haptics.success()
            onSaved()
            dismiss()
        case .limit:
            full = true
            A11y.announce(CustomRoutines.limitMessage)
        case .missing, .failed:
            failed = true
            Haptics.error()
        }
    }
}

/// Fila minimalista de ejercicio para crear o editar una rutina.
/// Incluye series, repeticiones, peso, descanso, tipo de serie (con dropset y sus bajadas)
/// y superserie con el siguiente. Diseño sin bordes, solo lo esencial.
struct RoutineExerciseRow: View {
    var exercise: GymExercise
    let index: Int
    let total: Int
    var onChange: (GymExercise) -> Void
    var onRemove: () -> Void

    @State private var open = false
    @Environment(\.tourDemo) private var demo
    /// «Otro» descanso a mano.
    @State private var customRest = false

    private var reps: PlanEditorValues.Reps { PlanEditorValues.parseReps(exercise.reps) }
    private var unit: String { reps.unit }
    private var rest: Int? { PlanEditorValues.restSeconds(exercise.rest) }
    private var otherRest: Bool { customRest || !PlanEditorValues.restIsQuick(exercise.rest, quick: PlanExerciseRow.rests) }

    @ViewBuilder private var setsAndReps: some View {
        StepperChip(title: "Series", value: exercise.series, range: 1...10) { n in
            var e = exercise
            e.series = n
            if e.set_kinds != nil { e.set_kinds = Array(e.set_kinds!.prefix(n)) }
            if e.set_drops != nil { e.set_drops = Array(e.set_drops!.prefix(n)) }
            onChange(e)
        }
        .tourTarget(demo && index == 0 ? "moreSets" : nil)
        StepperChip(title: unit == "s" ? "Tiempo" : "Reps", value: reps.base, range: 1...100, text: reps.storedText) { n in
            var e = exercise
            e.reps = PlanEditorValues.formatReps(.fixed(n, unit: unit))
            onChange(e)
        }
    }

    @ViewBuilder private var weightChip: some View {
        if unit != "s" {
            StepperChip(title: "Peso", value: Int(Double(exercise.weight.replacingOccurrences(of: ",", with: ".")) ?? 0), range: 0...500, text: exercise.weight.isEmpty ? nil : exercise.weight) { n in
                var e = exercise
                e.weight = "\(n)"
                onChange(e)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                // «−» rojo para quitar (ref. 02 · 5), como las listas editables de iOS.
                Button {
                    Haptics.selection()
                    IrreversibleConfirmCenter.shared.confirm(
                        title: "¿Quitar este ejercicio?", message: "Perderás sus series, repeticiones y descansos.",
                        confirmTitle: "Quitar"
                    ) { Haptics.warning(); onRemove() }
                } label: {
                    Image(systemName: "minus.circle.fill").font(.system(size: 22))
                        .symbolRenderingMode(.palette).foregroundStyle(.white, Palette.destructive)
                        .frame(width: 32, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Quitar \(exercise.name)")
                Button { Haptics.selection(); open.toggle() } label: {
                    HStack(spacing: 12) {
                        ExerciseThumb(url: exercise.image_url, size: 44, name: exercise.name, muscleGroup: exercise.muscle_group, video: exercise.video_url)
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(exercise.name).font(.apSubhead.weight(.semibold)).lineLimit(2).foregroundStyle(Palette.foreground)
                            Text(PlanEditorValues.summary(exercise)).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.muted).rotationEffect(.degrees(open ? 90 : 0))
                            .animation(.snappy, value: open)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .tourTarget(demo && index == 0 ? "openExercise" : nil)
                .onTourTap(demo && index == 0) { if $0 == "openExercise" { withAnimation(.snappy) { open = true } } }
            }
            .padding(.leading, 8).padding(.trailing, 14).padding(.vertical, 8)

            if open {
                VStack(alignment: .leading, spacing: 11) {
                    // Series × reps × peso en una línea compacta.
                    // En el iPhone no caben tres a lo ancho: el peso baja de línea en vez de salirse de la tarjeta.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { setsAndReps; weightChip; Spacer(minLength: 0) }
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) { setsAndReps; Spacer(minLength: 0) }
                            weightChip
                        }
                    }

                    // Tipo de serie: chips planos.
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Tipo de serie").font(.apFootnote).foregroundStyle(Palette.muted)
                        ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(0..<max(1, exercise.series)), id: \.self) { i in
                                let kind = PlanEditorValues.setKind(exercise, at: i)
                                Button { Haptics.selection(); onChange(PlanEditorValues.cyclingSetKind(exercise, at: i)) } label: {
                                    Text(kind == .normal ? "\(i + 1)" : kind.letter)
                                        .font(.apFootnote.weight(.semibold)).monospacedDigit()
                                        .frame(minWidth: 44, minHeight: 44)
                                        .foregroundStyle(kind == .normal ? Palette.muted : kind.color)
                                        .background(kind == .normal ? Color.clear : kind.color.opacity(0.12), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        }
                    }

                    // Bajadas del dropset.
                    let dropIndices = Array(0..<max(1, exercise.series))
                        .filter { PlanEditorValues.setKind(exercise, at: $0) == .drop
                                  && !(PlanEditorValues.setDrops(exercise, at: $0)?.isEmpty ?? true) }
                    ForEach(dropIndices, id: \.self) { i in
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Bajadas de la serie \(i + 1)").font(.apFootnote).foregroundStyle(Palette.muted)
                            let drops = PlanEditorValues.setDrops(exercise, at: i) ?? []
                            ForEach(Array(drops.enumerated()), id: \.offset) { di, drop in
                                HStack(spacing: 8) {
                                    TextField("kg", text: Binding(
                                        get: { drop.weight.replacingOccurrences(of: ".", with: ",") },
                                        set: { v in
                                            onChange(PlanEditorValues.updateSetDrop(exercise, at: i, dropIndex: di, weight: PlanEditorValues.typedWeight(v)))
                                        }))
                                    .font(.figure(size: 18)).monospacedDigit().textFieldStyle(.plain)
                                    #if os(iOS)
                                    .keyboardType(.decimalPad)
                                    #endif
                                    .frame(maxWidth: 70)
                                    Text("kg").font(.apFootnote).foregroundStyle(Palette.muted)
                                    StepperChip(title: "Reps", value: drop.reps, range: 1...100) { n in
                                        onChange(PlanEditorValues.updateSetDrop(exercise, at: i, dropIndex: di, reps: n))
                                    }
                                    Button { Haptics.selection(); onChange(PlanEditorValues.removeSetDrop(exercise, at: i, dropIndex: di)) } label: {
                                        Image(systemName: "minus.circle.fill").foregroundStyle(Palette.destructive)
                                            .frame(width: 44, height: 38).contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain).accessibilityLabel("Quitar bajada \(di + 1)")
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 10).frame(height: 38)
                                .background(Palette.secondary.opacity(0.4), in: Capsule())
                            }
                            Button { Haptics.selection(); onChange(PlanEditorValues.addSetDrop(exercise, at: i)) } label: {
                                Label("Añadir bajada", systemImage: "plus")
                                    .font(.apFootnote.weight(.semibold)).foregroundStyle(RoutineSetKindColor.drop)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Descanso.
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Descanso").font(.apFootnote).foregroundStyle(Palette.muted)
                        HStack(spacing: 6) {
                            ForEach(PlanExerciseRow.rests, id: \.self) { s in
                                Button { Haptics.selection(); customRest = false
                                    if rest != s { var e = exercise; e.rest = PlanEditorValues.restValue(s); onChange(e) } }
                                label: {
                                    Text(PlanEditorValues.formatRest(s))
                                        .font(.apFootnote.weight(otherRest ? .medium : .semibold)).monospacedDigit()
                                        .frame(maxWidth: .infinity, minHeight: 34)
                                        .choiceFill(rest == s, idle: .clear)
                                }
                                .buttonStyle(.plain)
                            }
                            Button { Haptics.selection(); customRest = true } label: {
                                Text("Otro").font(.apFootnote.weight(.medium)).monospacedDigit()
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .choiceFill(otherRest, idle: .clear)
                            }
                            .buttonStyle(.plain)
                        }
                        if otherRest {
                            StepperChip(title: "Descanso (s)", value: PlanEditorValues.restBase(exercise.rest), range: 10...600, step: 15) { n in
                                customRest = true
                                var e = exercise; e.rest = PlanEditorValues.restValue(n); onChange(e)
                            }
                        }
                    }

                    // Superserie con el siguiente.
                    if index < total - 1 {
                        Button { Haptics.selection()
                            var e = exercise
                            e.superset = e.superset == true ? nil : true
                            onChange(e) }
                        label: {
                            HStack(spacing: 6) {
                                Image(systemName: exercise.superset == true ? "link" : "link.circle")
                                    .font(.system(size: 13, weight: .semibold))
                                Text(exercise.superset == true ? "Quitar superserie" : "Superserie con el siguiente")
                            }
                            .font(.apFootnote.weight(.semibold))
                            .foregroundStyle(exercise.superset == true ? Palette.gold : Palette.foreground)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 2)
                    }

                    // Quitar ejercicio con popup centrado tipo Symmetry.
                    Button {
                        Haptics.selection()
                        IrreversibleConfirmCenter.shared.confirm(
                            title: "¿Quitar este ejercicio?", message: "Perderás sus series, repeticiones y descansos.",
                            confirmTitle: "Quitar"
                        ) { Haptics.warning(); onRemove() }
                    } label: {
                        Text("Quitar ejercicio").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.destructive)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 14)
                .background(Palette.fieldSurface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .animation(.snappy, value: open)
            }
        }
        .background(Palette.fieldSurface.opacity(open ? 0.06 : 0), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
}

/// Chip de stepper minimal: título, cifra con − / +.
private struct StepperChip: View {
    let title: String
    let value: Int
    let range: ClosedRange<Int>
    var text: String? = nil
    var step: Int = 1
    var onChange: (Int) -> Void

    @State private var draft: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.apFootnote).foregroundStyle(Palette.muted.opacity(0.8))
            HStack(spacing: 4) {
                Button { draft = nil; onChange(max(range.lowerBound, value - step)) } label: {
                    Image(systemName: "minus").font(.system(size: 11, weight: .bold))
                        .frame(width: 44, height: 44).contentShape(Rectangle()).foregroundStyle(Palette.muted)
                }
                .buttonStyle(.plain).disabled(value <= range.lowerBound)
                .accessibilityLabel("\(title): bajar")
                .opacity(value <= range.lowerBound ? 0.4 : 1)

                TextField("", text: Binding(
                    get: { draft ?? (text ?? "\(value)") },
                    set: { v in draft = v; if let n = Int(v.filter { $0.isNumber }), range.contains(n) { onChange(n) } }))
                .font(.apFootnote.monospacedDigit()).multilineTextAlignment(.center)
                .frame(width: 42, height: 30)
                .textFieldStyle(.plain)
                .accessibilityLabel(title)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .background(Palette.secondary.opacity(0.3), in: Capsule())

                Button { draft = nil; onChange(min(range.upperBound, value + step)) } label: {
                    Image(systemName: "plus").font(.system(size: 11, weight: .bold))
                        .frame(width: 44, height: 44).contentShape(Rectangle()).foregroundStyle(Palette.muted)
                }
                .buttonStyle(.plain).disabled(value >= range.upperBound)
                .accessibilityLabel("\(title): subir")
                .opacity(value >= range.upperBound ? 0.4 : 1)
            }
        }
    }
}

/// Color del tipo de serie dropset (evita colisión con `SetKind` de WorkoutSetRows).
private enum RoutineSetKindColor {
    static let drop = Palette.drop
}

private extension View {
    /// Botón de la portada: cápsula oscura translúcida (o dorada para la IA) sobre la foto.
    func coverChip(gold: Bool = false) -> some View {
        self.font(.apSubhead.weight(.semibold))
            .foregroundStyle(gold ? Palette.onGold : .white)
            .padding(.horizontal, 14).frame(height: 36)
            .background(gold ? AnyShapeStyle(Palette.gold) : AnyShapeStyle(.black.opacity(0.45)), in: Capsule())
    }
}
