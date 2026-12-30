import SwiftUI
import PhotosUI
import Supabase

/// «Nueva rutina» y «Editar rutina» (`RoutineEditor.tsx` en la web): la portada (tu foto o las
/// figuras), el nombre y una fila por sesión, como las rutinas de Comunidad; dentro de cada una, sus
/// ejercicios como en el entreno activo (`SessionExercises`).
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
        /// Cuenta lo que lleva, no su identidad: abrir y cerrar sin tocar nada no es un cambio.
        static func == (a: Self, b: Self) -> Bool { a.weekday == b.weekday && a.title == b.title && a.exercises == b.exercises }
    }

    @State private var name: String
    @State private var days: [EditableDay]
    @State private var pickingFor: UUID? = nil
    @State private var saving = false
    @State private var failed = false
    @State private var confirmDiscard = false
    /// La sesión abierta (se entra desde su fila).
    @State private var openSession: UUID?
    @State private var choosingPhoto = false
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
        return !trimmedName.isEmpty || days.contains { !$0.exercises.isEmpty }
    }
    private var ready: Bool { !trimmedName.isEmpty && !days.isEmpty && days.allSatisfy { !$0.exercises.isEmpty } && !blocked }
    private var blocked: Bool { !editing && limitReached && days.count >= 7 }
    private var totals: String {
        let count = days.reduce(0) { $0 + $1.exercises.count }
        return ["\(days.count) \(days.count == 1 ? "sesión" : "sesiones")", ExerciseLibraryCatalog.count(count), "\(totalSets) \(totalSets == 1 ? "serie" : "series")"].joined(separator: " · ")
    }
    private var totalSets: Int { days.reduce(0) { $0 + $1.exercises.reduce(0) { $0 + $1.series } } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if about != nil { coverEditor } else { coverBox }
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("", text: $name, prompt: Text("Nombre de la rutina").foregroundStyle(Palette.muted.opacity(0.7)))
                            .font(.apTitle1).textFieldStyle(.plain)
                            #if os(iOS)
                            .textInputAutocapitalization(.sentences)
                            #endif
                            .submitLabel(.done)
                            .tourTarget(demo ? "routineName" : nil)
                            .accessibilityLabel("Nombre de la rutina")
                            .frame(minHeight: 44)
                        if totalSets > 0 {
                            Text(totals)
                                .font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                        }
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
                    if !editing && limitReached { RoutineLimitNote() }

                    // Como una rutina de la comunidad: una fila por sesión; al tocarla se entra a sus ejercicios.
                    VStack(spacing: 0) {
                        ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                            SessionLine(name: title(index), line: line(day), exercises: day.exercises.map(\.name)) { openSession = day.id }
                                .overlay(alignment: .top) { if index > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                        }
                        if days.count < 7 {
                            Button { Haptics.tap(); addSession() } label: {
                                Label(days.isEmpty ? "Añadir la primera sesión" : "Añadir otra sesión", systemImage: "plus")
                                    .font(.apHeadline).foregroundStyle(Palette.foreground)
                                    .frame(maxWidth: .infinity, minHeight: 56).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .tourTarget(demo ? "addSession" : nil)
                            .overlay(alignment: .top) { if !days.isEmpty { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                        }
                    }
                    .surface(Radius.card)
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
                    let day = EditableDay(weekday: "Lunes", title: "Pecho y espalda", exercises: [])
                    days.append(day); openSession = day.id
                } else if tap == "addExercise" || tap == "addMore", !days.isEmpty {
                    withAnimation(.snappy) { days[0].exercises.append(TourDemo.exercises[tap == "addMore" ? 1 : 0]) }
                } else if tap == "moreSets", !days.isEmpty, !days[0].exercises.isEmpty {
                    withAnimation(.snappy) { days[0].exercises[0] = PlanEditorValues.addSet(days[0].exercises[0]) }
                }
            }
            .safeAreaInset(edge: .bottom) { footer }
            .navigationDestination(item: $openSession) { id in
                if let index = days.firstIndex(where: { $0.id == id }) { sessionScreen(index: index) }
            }
            .photosPicker(isPresented: $choosingPhoto, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in if about == nil { Task { await uploadPicked(item) } } }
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
        // Una rutina nueva ya trae su primera sesión: lo primero es elegir ejercicios (el recorrido la añade él).
        .onAppear { if !editing, !demo, days.isEmpty { days = [EditableDay(weekday: nextWeekday, title: "", exercises: [])] } }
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

    private func title(_ index: Int) -> String {
        let name = days[index].title.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Sesión \(index + 1)" : name
    }

    /// «4 ejercicios · 12 series», o lo que falta por hacer.
    private func line(_ day: EditableDay) -> String {
        guard !day.exercises.isEmpty else { return "Añade sus ejercicios" }
        let sets = day.exercises.reduce(0) { $0 + $1.series }
        return "\(ExerciseLibraryCatalog.count(day.exercises.count)) · \(sets) \(sets == 1 ? "serie" : "series")"
    }

    /// Una sesión nueva se abre sola: lo siguiente es ponerle nombre y ejercicios.
    private func addSession() {
        let day = EditableDay(weekday: nextWeekday, title: "", exercises: [])
        days.append(day); openSession = day.id
    }

    /// La portada: tu foto o, sin ella, las figuras de sus sesiones, como en Comunidad.
    private var coverBox: some View {
        Color.clear
            .overlay {
                if let cover { RoutineCardCover(url: cover, key: trimmedName) }
                else { RoutineCover(days: days.map { DayPlan(day: $0.weekday, type: "gimnasio", routine_name: "", exercises: $0.exercises) }) }
            }
            .overlay { if coverBusy { ZStack { Color.black.opacity(0.55); BrandLoader() } } }
            .frame(maxWidth: .infinity).frame(height: 160)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                Group {
                    if cover == nil {
                        Button { Haptics.selection(); choosingPhoto = true } label: { coverPill("Poner foto") }
                    } else {
                        Menu {
                            Button("Elegir otra foto", systemImage: "photo") { choosingPhoto = true }
                            Button("Quitar la foto", systemImage: "trash", role: .destructive) { Haptics.selection(); cover = nil }
                        } label: { coverPill("Cambiar foto") }
                        .menuStyle(.button)
                    }
                }
                .buttonStyle(.plain).disabled(coverBusy)
            }
            .overlay(alignment: .topLeading) {
                if let coverError {
                    Text(coverError).font(.apFootnote.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Palette.destructive, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).padding(10)
                }
            }
    }

    private func coverPill(_ text: String) -> some View {
        Label(text, systemImage: "photo").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
            .padding(.horizontal, 14).frame(height: 36)
            .background(Palette.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(10).contentShape(Rectangle())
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

    /// El primer día de la semana que no usa otra sesión (si están todos, lunes).
    private var nextWeekday: String { DayNames.all.first { d in !days.contains { $0.weekday == d } } ?? "Lunes" }

    private static func letter(_ day: String) -> String {
        ["Lunes": "L", "Martes": "M", "Miércoles": "X", "Jueves": "J", "Viernes": "V", "Sábado": "S", "Domingo": "D"][day] ?? String(day.prefix(1))
    }

    /// Una sesión por dentro: su nombre, sus ejercicios como en el entreno activo y, al final, su día.
    private func sessionScreen(index: Int) -> some View {
        let id = days[index].id
        // Por identidad, no por posición: al quitarla, nada apunta a otra sesión.
        let day = Binding<EditableDay>(get: { days.first { $0.id == id } ?? EditableDay(weekday: "Lunes", title: "", exercises: []) },
                                       set: { new in if let i = days.firstIndex(where: { $0.id == id }) { days[i] = new } })
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                TextField("", text: day.title, prompt: Text("Push, Pull, Pierna…").foregroundStyle(Palette.muted.opacity(0.7)))
                    .font(.apTitle1).textFieldStyle(.plain).submitLabel(.done).frame(minHeight: 44)
                    .accessibilityLabel("Nombre de la sesión \(index + 1)")
                SessionExercises(exercises: day.wrappedValue.exercises,
                                 onChange: { change in change(&day.wrappedValue.exercises) },
                                 onAdd: { pickingFor = id },
                                 tour: demo && index == 0)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Día").font(.apHeadline)
                    HStack(spacing: 4) {
                        ForEach(DayNames.all, id: \.self) { d in
                            let on = day.wrappedValue.weekday == d
                            let taken = !on && days.contains { $0.weekday == d }
                            Button { Haptics.selection(); day.wrappedValue.weekday = d } label: {
                                Text(Self.letter(d)).font(.apSubhead.weight(.semibold))
                                    .foregroundStyle(on ? Palette.foreground : Palette.muted.opacity(taken ? 0.35 : 1))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background { if on { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.accent) } }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(taken)
                            .accessibilityLabel(d)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                if days.count > 1 {
                    Button {
                        Haptics.selection()
                        IrreversibleConfirmCenter.shared.confirm(
                            title: "¿Quitar esta sesión?", message: "Perderás todos sus ejercicios.",
                            confirmTitle: "Quitar sesión"
                        ) { Haptics.warning(); openSession = nil; days.removeAll { $0.id == id } }
                    } label: {
                        Text("Quitar sesión").font(.apHeadline).foregroundStyle(Palette.destructive)
                            .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .tourScroll()
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .safeAreaInset(edge: .bottom) { NumberKeyBar() }
        .navigationTitle("Sesión \(index + 1)")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder private var footer: some View {
        if failed {
            Text("No se pudo guardar la rutina. Inténtalo de nuevo.").font(.apFootnote).foregroundStyle(Palette.destructive)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(Palette.background)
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
    private var grouped: [(key: String, name: String, days: [DayPlan])] {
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
            return (key: key, name: display, days: days)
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
                ForEach(grouped, id: \.key) { card(key: $0.key, name: $0.name, days: $0.days) }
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
        return await onDelete(CustomRoutines.routineKey(routine))
    }

    /// Una rutina propia, con la misma tarjeta que las de Comunidad: su portada, su nombre y sus sesiones.
    private func card(key: String, name: String, days: [DayPlan]) -> some View {
        let isApplied = appliedKey == key
        let titles = days.compactMap { $0.day_title?.nilIfEmpty }.prefix(4).joined(separator: ", ")
        return VStack(alignment: .leading, spacing: 0) {
            Button { Haptics.selection(); onEdit(key) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Group {
                        if let cover = days.first?.cover_url?.nilIfEmpty { RoutineCardCover(url: cover, key: name) } else { RoutineCover(days: days) }
                    }
                    .frame(maxWidth: .infinity).frame(height: 128).clipped()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.apTitle2).foregroundStyle(Palette.foreground).lineLimit(2)
                        Text([DayPlan.countLabel(days.count, "sesión", "sesiones"), titles].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.apSubhead).foregroundStyle(Palette.muted).lineLimit(2)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(.leading, 16).padding(.trailing, 56).padding(.top, 10).padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressableCard(scale: 0.985))
            .accessibilityHint("Edita la rutina")
            .overlay(alignment: .bottomTrailing) {
                // Lo demás, en el menú del sistema: nada de papeleras a la vista.
                Menu {
                    Button("Editar", systemImage: "pencil") { onEdit(key) }
                    Button("Duplicar", systemImage: "plus.square.on.square") { Task { _ = await onDuplicate(key) } }
                    Divider()
                    Button("Borrar", systemImage: "trash", role: .destructive) {
                        IrreversibleConfirmCenter.shared.confirm(
                            title: "¿Borrar esta rutina?", message: "Perderás también todas sus sesiones.",
                            confirmTitle: "Borrar"
                        ) {
                            Haptics.warning()
                            if let first = days.first { Task { _ = await performDeleteRoutine(first) } }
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
                .padding(.trailing, 6).padding(.bottom, 6)
            }
            if isApplied {
                Label("En tu semana", systemImage: "checkmark").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.brandGold)
                    .padding(.horizontal, 16).padding(.bottom, 16)
            } else if let apply = onApply {
                Button("Aplicar a mi semana") { Haptics.selection(); confirmApply = PendingApply(rid: key, name: name, apply: apply) }
                    .buttonStyle(PillButtonStyle(kind: .secondary, height: 44))
                    .padding(.horizontal, 16).padding(.bottom, 16)
            }
        }
        .surface(Radius.card)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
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
                                    Text(CustomRoutines.name(routine)).font(.apHeadline).foregroundStyle(Palette.foreground).rowLine()
                                    Text(CustomRoutines.meta(routine)).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted).rowLine()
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

private extension View {
    /// Botón de la portada: cápsula oscura translúcida (o dorada para la IA) sobre la foto.
    func coverChip(gold: Bool = false) -> some View {
        self.font(.apSubhead.weight(.semibold))
            .foregroundStyle(gold ? Palette.onGold : .white)
            .padding(.horizontal, 14).frame(height: 36)
            .background(gold ? AnyShapeStyle(Palette.brandGold) : AnyShapeStyle(.black.opacity(0.45)), in: Capsule())
    }
}
