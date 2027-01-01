import SwiftUI
import PhotosUI
import Supabase
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

/// Ejercicios, calcado de `ExerciseLibrary.tsx`: «Nuevo ejercicio», buscador, filtros por músculo y tipo,
/// chips de medios, lista con miniatura y ficha de edición (clasificación, parámetros, imagen y vídeo con IA).
struct AdminExercisesView: View {
    struct Exercise: Codable, Identifiable, Hashable {
        var id: String; var name: String; var muscle_group: String?; var image_url: String?; var video_url: String?
        var exercise_type: String?; var movement_pattern: String?; var level: Int?; var priority: Int?; var stimulus_type: String?
        var load_level: String?; var fatigue_level: String?; var recommended_order: Int?; var alternative_id: String?
        var skill_tag: String?; var progression_order: Int?; var is_stable: Bool?; var is_progressable: Bool?; var high_tension: Bool?
        var tracking_mode: String?
        /// draft/pending solo se ven en el admin; published/archived, en la app del usuario.
        var status: String?
        /// Nuevo ejercicio con los mismos valores de partida que la web (`ExerciseFormDialog`): nivel
        /// básico, prioridad de desarrollo, orden medio y los tres criterios activados (en la base de
        /// datos no pueden ir vacíos).
        static func blank() -> Exercise {
            var e = Exercise(id: "", name: "")
            e.level = 1; e.priority = 2; e.recommended_order = 2
            e.is_stable = true; e.is_progressable = true; e.high_tension = true
            return e
        }
        init(id: String, name: String) { self.id = id; self.name = name }
    }

    static let muscles = ["Pecho", "Espalda", "Hombros", "Bíceps", "Tríceps", "Piernas", "Glúteos", "Core", "Abdominales", "Cardio", "Cuerpo completo", "Isquiotibiales", "Gemelos", "Antebrazos", "Trapecios", "Romboides", "Lumbares", "Serrato", "Aductores", "Abductores", "Cuello"]
    static let types = ["Calistenia", "Gimnasio", "Mixto"]
    static let stimuli = ["Fuerza", "Hipertrofia", "Resistencia", "Isométrico"]
    static let levels3 = ["Alta", "Media", "Baja"]

    @State private var exercises: [Exercise] = []
    @State private var fetched = false
    @State private var failed = false
    @State private var search = ""
    @State private var muscle = ""
    @State private var type = ""
    @State private var media = "all"
    /// Estado del ejercicio: "published" es lo que ve el usuario; "" = todos.
    @State private var status = ""
    @State private var editing: Exercise?
    @State private var preview: Exercise?
    @State private var visible = 60
    @State private var batchConfirm = false
    @State private var batch: (current: Int, total: Int, name: String)?
    @State private var batchTask: Task<Void, Never>?
    /// Catálogo editable de grupos (`muscle_groups`); `muscles` es el respaldo sin conexión.
    @State private var muscleGroups: [String] = AdminExercisesView.muscles
    @State private var groupsOpen = false
    /// El medio administrado de cada ejercicio (`exercise_media`): la miniatura enseña lo mismo que
    /// la ficha, no solo `image_url`.
    @ObservedObject private var light = LightMedia.shared
    @Environment(\.colorScheme) private var scheme

    private var base: [Exercise] {
        exercises.filter { e in
            (search.isEmpty || e.name.localizedCaseInsensitiveContains(search)) && (muscle.isEmpty || e.muscle_group == muscle) && (type.isEmpty || e.exercise_type == type)
        }
    }
    private var filtered: [Exercise] {
        switch media {
        case "noImage": byStatus.filter { (thumbURL($0) ?? "").isEmpty }
        case "noVideo": byStatus.filter { !hasMotion($0) }
        case "complete": byStatus.filter { !(thumbURL($0) ?? "").isEmpty && hasMotion($0) }
        default: byStatus
        }
    }

    /// La miniatura que se enseña: el medio de la apariencia y, si no hay, `image_url`.
    private func thumbURL(_ e: Exercise) -> String? { light.pick(e.name, fallback: e.image_url, scheme: scheme, hero: false) ?? e.image_url }
    /// Lo que se mueve: el GIF/APNG de la ficha (o de la lista) o un vídeo que ya sea animación.
    private func hasMotion(_ e: Exercise) -> Bool {
        TransparentMedia.isMotion(light.pick(e.name, fallback: e.image_url, scheme: scheme, hero: true)) || TransparentMedia.isMotion(e.video_url)
    }

    /// Con el estado elegido ("" = todos): de aquí salen la lista y las cuentas de medios.
    private var byStatus: [Exercise] {
        status.isEmpty ? base : base.filter { ($0.status ?? "published") == status }
    }

    /// Estado del ejercicio con su cuenta, como el selector de la web: lo que no está publicado no se ve en la app.
    private var statusOptions: [(String, String, Int)] {
        [("", "Todos"), ("published", "Publicados"), ("draft", "Borradores"), ("pending", "Pendientes"), ("archived", "Archivados")].map { pair in
            (pair.0, pair.1, pair.0.isEmpty ? base.count : base.filter { ($0.status ?? "published") == pair.0 }.count)
        }
    }

    private var mediaOptions: [(String, String, Int)] {
        let b = byStatus
        let noImage = b.filter { (thumbURL($0) ?? "").isEmpty }.count
        let noVideo = b.filter { !hasMotion($0) }.count
        let complete = b.filter { !(thumbURL($0) ?? "").isEmpty && hasMotion($0) }.count
        return [("all", "Todos", b.count), ("noImage", "Sin imagen", noImage), ("noVideo", "Sin vídeo", noVideo), ("complete", "Completos", complete)]
    }

    /// Miniatura de la lista: el medio de la apariencia actual (`exercise_media`) y, si no hay,
    /// `image_url`. En una miniatura manda la imagen de lista, no la animación de la ficha (que solo
    /// se usa si el ejercicio no tiene imagen). Antes solo miraba `image_url`, así que un ejercicio
    /// con su medio administrado pero sin foto fija salía con la silueta del músculo.
    private func thumb(for ex: Exercise) -> some View {
        let shown = light.pick(ex.name, fallback: ex.image_url, scheme: scheme, hero: false) ?? ex.image_url
        return ExerciseThumb(url: shown, size: 52, name: ex.name, muscleGroup: ex.muscle_group,
                             video: ex.video_url, fresh: true)
    }

    var body: some View {
        ScrollView {
            if !fetched {
                AdminLoadingView(message: "Cargando los ejercicios")
            } else if failed {
                AdminErrorCard(message: "No se pudo cargar la biblioteca de ejercicios. Comprueba la conexión y vuelve a intentarlo.") {
                    fetched = false
                    Task { await load() }
                }
                .padding(20)
            } else {
                VStack(alignment: .leading, spacing: 24) {
                    AdminPaneHeader("Biblioteca de ejercicios: clasificación, alternativa e imagen y vídeo de técnica con IA. Lo que genera la IA se guarda a medida que termina.") {
                        VStack(alignment: .leading, spacing: 10) {
                            Button("Nuevo ejercicio") { editing = .blank() }
                                .buttonStyle(.pill).frame(maxWidth: 260)
                            Button { groupsOpen = true } label: { Label("Grupos musculares", systemImage: "figure.strengthtraining.traditional") }
                                .buttonStyle(.pillSecondary).frame(maxWidth: 300)
                            Button { batchConfirm = true } label: { Label("Generar medios pendientes", systemImage: "sparkles") }
                                .buttonStyle(.pillSecondary).frame(maxWidth: 300)
                                .disabled(batch != nil || pending.isEmpty)
                            // Sin IA ni servidor: lo hace este dispositivo (como «Quitar fondos» en la web).
                            if !opaque.isEmpty {
                                Button { startCutOut() } label: { Label("Quitar fondos (\(opaque.count))", systemImage: "scissors") }
                                    .buttonStyle(.pillSecondary).frame(maxWidth: 300).disabled(batch != nil)
                            }
                            if !transparentOnes.isEmpty {
                                Button { startRedo() } label: { Label("Repasar fondos (\(transparentOnes.count))", systemImage: "wand.and.stars") }
                                    .buttonStyle(.pillSecondary).frame(maxWidth: 300).disabled(batch != nil)
                            }
                            if !unanimated.isEmpty {
                                Button { startAnimate() } label: { Label("Animar sin fondo (\(unanimated.count))", systemImage: "figure.run") }
                                    .buttonStyle(.pillSecondary).frame(maxWidth: 300).disabled(batch != nil)
                            }
                        }
                    }

                    if let b = batch {
                        Card(padding: 16) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Generando \(NumberText.grouped(Double(b.current))) de \(NumberText.grouped(Double(b.total)))")
                                        .font(.apSubhead.weight(.semibold).monospacedDigit())
                                    Text(b.name).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                AdminTextButton(title: "Cancelar") { batchTask?.cancel(); batch = nil }
                            }
                            ProgressView(value: Double(b.current - 1), total: Double(max(b.total, 1)))
                                .tint(Palette.gold)
                                .accessibilityLabel("Generando medios")
                                .accessibilityValue("\(b.current) de \(b.total)")
                        }
                    }

                    AdminCatalogImportCard { Task { await load() } }

                    // Vídeos de los ejercicios que usan los planes: cuenta, coste, confirmación y uno a uno.
                    AdminPlanVideosCard { Task { await load() } }

                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "Biblioteca", hint: AdminExercisesView.countLabel(filtered.count))
                        SearchPill(prompt: "Buscar ejercicio", text: $search)

                        // Dos filtros en una fila; con letra grande, uno debajo de otro (nada se corta).
                        if typeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 8) { filters }
                        } else {
                            HStack(alignment: .top, spacing: 12) { filters }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(statusOptions, id: \.0) { k, l, n in
                                    AdminChip(title: "\(l) · \(NumberText.grouped(Double(n)))", selected: status == k) {
                                        status = k; Haptics.selection()
                                    }
                                    .accessibilityLabel("\(l), \(n)")
                                }
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(mediaOptions, id: \.0) { k, l, n in
                                    AdminChip(title: "\(l) · \(NumberText.grouped(Double(n)))", selected: media == k) {
                                        media = k; Haptics.selection()
                                    }
                                    .accessibilityLabel("\(l), \(n)")
                                }
                            }
                        }
                    }

                    if filtered.isEmpty {
                        EmptyStateView(symbol: exercises.isEmpty ? "dumbbell" : "magnifyingglass",
                                       title: exercises.isEmpty ? "Aún no hay ejercicios" : "Sin resultados",
                                       message: exercises.isEmpty ? "Añade el primero con «Nuevo ejercicio»." : "Prueba con otra búsqueda o cambia los filtros.")
                            .surface()
                    } else {
                        AdminRows {
                            ForEach(Array(filtered.prefix(visible).enumerated()), id: \.element.id) { i, ex in
                                Button { editing = ex } label: {
                                    AdminListRow(ex.name, detail: AdminExercisesView.meta(ex)) {
                                        thumb(for: ex)
                                    } trailing: {
                                        HStack(spacing: 2) {
                                            if !(ex.video_url ?? "").isEmpty || !(ex.image_url ?? "").isEmpty {
                                                AdminIconButton(symbol: "play.fill", label: "Ver el vídeo de \(ex.name)") {
                                                    preview = ex
                                                }
                                            }
                                            Image(systemName: "chevron.right").font(.inter(.footnote).weight(.semibold))
                                                .foregroundStyle(Palette.muted).accessibilityHidden(true)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("Abre la ficha del ejercicio")
                                .onAppear { if i == visible - 1 { visible += 60 } }
                                .adminRowDivider(first: i == 0, leading: 80)
                            }
                        }
                    }
                }
                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .screenBackground()
        .task {
            await light.load()
            await load()
        }
        .refreshable { await load() }
        .confirmationDialog("Generar medios pendientes", isPresented: $batchConfirm, titleVisibility: .visible) {
            Button("Generar") { startBatch() }
            Button("Ahora no", role: .cancel) {}
        } message: {
            Text("Se generará imagen y/o vídeo de técnica con IA para \(AdminExercisesView.countLabel(pending.count)) de los filtros actuales. Puede tardar bastante y consume créditos de IA. Se guarda a medida que se completa: si lo cancelas, podrás reanudarlo sin repetir los que ya estén listos.")
        }
        .sheet(item: $editing) { ex in
            ExerciseEditor(exercise: ex, all: exercises, muscles: muscleGroups) { changed in editing = nil; if changed { Task { await load() } } }
        }
        .sheet(item: $preview) { ex in
            AdminExercisePreview(exercise: ex) { preview = nil }
        }
        .sheet(isPresented: $groupsOpen) {
            MuscleGroupsSheet { names in muscleGroups = names }
        }
    }

    /// Subtítulo de la fila: grupo muscular y tipo y, si no está publicado, su estado (no sale en la app).
    static func meta(_ ex: Exercise) -> String {
        let categories = [ex.muscle_group, ex.exercise_type].compactMap { $0?.isEmpty == false ? $0 : nil }
        let base = categories.isEmpty ? "Sin clasificar" : categories.joined(separator: " · ")
        guard let status = ex.status, status != "published" else { return base }
        return "\(base) · \(statusLabel(status))"
    }

    static func statusLabel(_ status: String) -> String {
        ["draft": "Borrador", "pending": "Pendiente", "archived": "Archivado"][status] ?? status
    }

    /// «1 ejercicio», «1.240 ejercicios» (con punto de miles).
    static func countLabel(_ n: Int) -> String { "\(NumberText.grouped(Double(n))) \(n == 1 ? "ejercicio" : "ejercicios")" }

    @Environment(\.dynamicTypeSize) private var typeSize

    @ViewBuilder private var filters: some View {
        filterMenu("Músculo", $muscle, muscleGroups.filter { m in exercises.contains { $0.muscle_group == m } })
        filterMenu("Tipo", $type, Self.types)
    }

    /// Ejercicios de los filtros actuales a los que les falta imagen o vídeo.
    private var pending: [Exercise] { base.filter { ($0.image_url ?? "").isEmpty || ($0.video_url ?? "").isEmpty } }

    /// Fotos que aún tienen fondo (todo lo que no es PNG/APNG).
    private var opaque: [Exercise] { exercises.filter { !($0.image_url ?? "").isEmpty && !TransparentMedia.isTransparent($0.image_url) } }
    /// Con clip propio y sin animación sin fondo todavía.
    private var unanimated: [Exercise] { exercises.filter { TransparentMedia.hasClip($0.video_url) && !TransparentMedia.isAnimation($0.image_url) } }

    /// Ya sin fondo (PNG o APNG): «Repasar fondos» las vuelve a limpiar con la pasada nueva.
    private var transparentOnes: [Exercise] { exercises.filter { TransparentMedia.isTransparent($0.image_url) && !TransparentMedia.isOwnFigure($0.image_url) } }

    private func startRedo() {
        let queue = transparentOnes
        batchTask = Task {
            for (i, ex) in queue.enumerated() {
                if Task.isCancelled { break }
                batch = (i + 1, queue.count, "Repasando el fondo · \(ex.name)")
                if TransparentMedia.isAnimation(ex.image_url), TransparentMedia.hasClip(ex.video_url) {
                    _ = try? await TransparentMedia.animate(id: ex.id, video: ex.video_url ?? "", oldImage: ex.image_url)
                } else if !TransparentMedia.isAnimation(ex.image_url) {
                    _ = try? await TransparentMedia.removeBackground(id: ex.id, image: ex.image_url ?? "")
                }
            }
            batch = nil
            await load()
        }
    }

    private func startCutOut() {
        let queue = opaque
        batchTask = Task {
            for (i, ex) in queue.enumerated() {
                if Task.isCancelled { break }
                batch = (i + 1, queue.count, "Quitando el fondo · \(ex.name)")
                _ = try? await TransparentMedia.removeBackground(id: ex.id, image: ex.image_url ?? "")
            }
            batch = nil
            await load()
        }
    }

    private func startAnimate() {
        let queue = unanimated
        batchTask = Task {
            for (i, ex) in queue.enumerated() {
                if Task.isCancelled { break }
                batch = (i + 1, queue.count, "Animando sin fondo · \(ex.name)")
                _ = try? await TransparentMedia.animate(id: ex.id, video: ex.video_url ?? "", oldImage: ex.image_url)
            }
            batch = nil
            await load()
        }
    }

    private func startBatch() {
        let queue = pending
        batchTask = Task {
            struct R: Decodable { let image_url: String?; let video_url: String?; let error: String? }
            for (i, ex) in queue.enumerated() {
                if Task.isCancelled { break }
                batch = (i + 1, queue.count, ex.name)
                if (ex.image_url ?? "").isEmpty {
                    let _: R? = try? await Backend.client.functions.invoke("exercise-video", options: FunctionInvokeOptions(body: ["exercise_id": ex.id, "action": "image"]))
                }
                if (ex.video_url ?? "").isEmpty, !Task.isCancelled {
                    let _: R? = try? await Backend.client.functions.invoke("exercise-video", options: FunctionInvokeOptions(body: ["exercise_id": ex.id, "action": "create"]))
                    for _ in 0..<60 {
                        if Task.isCancelled { break }
                        try? await Task.sleep(for: .seconds(10))
                        let c: R? = try? await Backend.client.functions.invoke("exercise-video", options: FunctionInvokeOptions(body: ["exercise_id": ex.id, "action": "check"]))
                        if c?.video_url != nil || c?.error != nil { break }
                    }
                }
            }
            batch = nil
            await load()
        }
    }

    /// Filtro en píldora («Músculo: Todos»), como los de la biblioteca de la app.
    private func filterMenu(_ label: String, _ value: Binding<String>, _ options: [String]) -> some View {
        AdminMenuField(label: label, selection: value,
                       options: [AdminOption(value: "", label: "Todos")] + options.map { AdminOption(value: $0, label: $0) })
    }

    private func load() async {
        do {
            // Toda la biblioteca, no solo las primeras 1.000 filas que devuelve cada petición (como la web).
            exercises = try await Backend.allRows { from, to -> [Exercise] in
                try await Backend.client.from("exercises")
                    .select("id, name, muscle_group, image_url, video_url, exercise_type, movement_pattern, level, priority, stimulus_type, load_level, fatigue_level, recommended_order, alternative_id, skill_tag, progression_order, is_stable, is_progressable, high_tension, tracking_mode, status")
                    .order("muscle_group").order("recommended_order").order("name").order("id")
                    .range(from: from, to: to).execute().value
            }
            failed = false
        } catch {
            failed = true
        }
        await loadMuscleGroups()
        fetched = true
    }

    /// Grupos musculares del catálogo editable; sin migración o sin red se queda la lista de siempre.
    private func loadMuscleGroups() async {
        struct Row: Decodable { let name: String }
        if let rows: [Row] = try? await Backend.client.from("muscle_groups")
            .select("name").order("sort").execute().value, !rows.isEmpty {
            muscleGroups = rows.map(\.name)
        }
    }
}

/// Admin → Ejercicios: catálogo editable de grupos musculares (`muscle_groups`), como la web.
/// Añadir, renombrar, reordenar y eliminar. Renombrar o eliminar actualiza los ejercicios que lo
/// usaban (quedan sin grupo al eliminar), así la biblioteca no se queda con grupos huérfanos.
private struct MuscleGroupsSheet: View {
    @Environment(\.dismiss) private var dismiss
    var onChanged: ([String]) -> Void

    struct Group: Identifiable, Equatable {
        let id: String
        var name: String
        var sort: Int
    }

    @State private var groups: [Group] = []
    @State private var name = ""
    @State private var busy = false
    @State private var error: String?
    @State private var renaming: Group?
    @State private var newName = ""
    @State private var deleting: Group?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        TextField("Nuevo grupo (p. ej. Abdominales)", text: $name)
                            .font(.apBody).textFieldStyle(.plain)
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                            .accessibilityLabel("Nombre del nuevo grupo muscular")
                        Button("Añadir") { Task { await add() } }
                            .buttonStyle(.pill)
                            .disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    if let error {
                        Text(error).font(.apFootnote).foregroundStyle(Palette.destructive)
                    }

                    if groups.isEmpty {
                        Text("Aún no hay grupos. Añade el primero arriba.")
                            .font(.apFootnote).foregroundStyle(Palette.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                    } else {
                        AdminRows {
                            ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                                AdminListRow(group.name) {
                                    EmptyView()
                                } trailing: {
                                    HStack(spacing: 0) {
                                        AdminIconButton(symbol: "chevron.up", label: "Subir \(group.name)") {
                                            Task { await move(group, by: -1) }
                                        }
                                        .disabled(busy || index == 0)
                                        AdminIconButton(symbol: "chevron.down", label: "Bajar \(group.name)") {
                                            Task { await move(group, by: 1) }
                                        }
                                        .disabled(busy || index == groups.count - 1)
                                        AdminIconButton(symbol: "pencil", label: "Renombrar \(group.name)") {
                                            newName = group.name
                                            renaming = group
                                        }
                                        .disabled(busy)
                                        AdminIconButton(symbol: "trash", label: "Eliminar \(group.name)", tint: Palette.destructive) {
                                            deleting = group
                                        }
                                        .disabled(busy)
                                    }
                                }
                                .adminRowDivider(first: index == 0, leading: 16)
                            }
                        }
                    }
                }
                .padding(20)
            }
            .screenBackground()
            .navigationTitle("Grupos musculares")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hecho") { dismiss() }
                }
            }
            .task { await load() }
            .onDisappear { if !groups.isEmpty { onChanged(groups.map(\.name)) } }
            .alert("Renombrar grupo", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Nombre", text: $newName)
                Button("Cancelar", role: .cancel) { renaming = nil }
                Button("Guardar") { Task { await rename() } }
            }
            .alert("¿Eliminar «\(deleting?.name ?? "")»?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
                Button("Cancelar", role: .cancel) { deleting = nil }
                Button("Eliminar", role: .destructive) { Task { await remove() } }
            } message: {
                Text("Dejará de aparecer en el formulario y el filtro. Sus ejercicios quedan sin grupo; no se borra ningún ejercicio.")
            }
        }
    }

    private struct Row: Decodable { let id: String; let name: String; let sort: Int }
    private struct NewGroup: Encodable { let slug: String; let name: String; let sort: Int }
    private struct Patch: Encodable { let name: String; let slug: String }
    private struct SortPatch: Encodable { let sort: Int }

    private func load() async {
        do {
            let rows: [Row] = try await Backend.client.from("muscle_groups")
                .select("id, name, sort").order("sort").execute().value
            groups = rows.map { Group(id: $0.id, name: $0.name, sort: $0.sort) }
            error = nil
        } catch {
            self.error = "No se pudieron cargar los grupos. Comprueba la conexión y que la migración esté aplicada."
        }
    }

    private func add() async {
        let clean = name.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        busy = true
        defer { busy = false }
        do {
            let sort = (groups.map(\.sort).max() ?? 0) + 10
            try await Backend.client.from("muscle_groups")
                .insert(NewGroup(slug: Self.slug(clean), name: clean, sort: sort)).execute()
            name = ""
            await load()
            onChanged(groups.map(\.name))
        } catch {
            self.error = "No se pudo añadir. ¿Ya existe un grupo con ese nombre?"
        }
    }

    private func rename() async {
        guard let group = renaming else { return }
        let clean = newName.trimmingCharacters(in: .whitespaces)
        renaming = nil
        guard !clean.isEmpty, clean != group.name else { return }
        busy = true
        defer { busy = false }
        do {
            try await Backend.client.from("muscle_groups")
                .update(Patch(name: clean, slug: Self.slug(clean))).eq("id", value: group.id).execute()
            // Los ejercicios que ya lo usaban pasan al nombre nuevo.
            try await Backend.client.from("exercises")
                .update(["muscle_group": clean]).eq("muscle_group", value: group.name).execute()
            await load()
            onChanged(groups.map(\.name))
        } catch {
            self.error = "No se pudo renombrar. ¿Ya existe un grupo con ese nombre?"
        }
    }

    private func remove() async {
        guard let group = deleting else { return }
        deleting = nil
        busy = true
        defer { busy = false }
        do {
            try await Backend.client.from("muscle_groups").delete().eq("id", value: group.id).execute()
            try await Backend.client.from("exercises")
                .update(["muscle_group": AnyJSON.null]).eq("muscle_group", value: group.name).execute()
            await load()
            onChanged(groups.map(\.name))
        } catch {
            self.error = "No se pudo eliminar el grupo."
        }
    }

    private func move(_ group: Group, by delta: Int) async {
        guard let index = groups.firstIndex(where: { $0.id == group.id }) else { return }
        let target = index + delta
        guard groups.indices.contains(target) else { return }
        groups.swapAt(index, target)
        busy = true
        defer { busy = false }
        do {
            for (position, item) in groups.enumerated() {
                try await Backend.client.from("muscle_groups")
                    .update(SortPatch(sort: (position + 1) * 10)).eq("id", value: item.id).execute()
            }
            await load()
            onChanged(groups.map(\.name))
        } catch {
            self.error = "No se pudo guardar el orden."
            await load()
        }
    }

    /// «Bíceps» → «biceps», «Cuerpo completo» → «cuerpo-completo».
    private static func slug(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
        let slug = folded
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return slug.isEmpty ? "grupo" : slug
    }
}

/// Vista previa de Admin (`ExercisePreviewSheet` en la web): el ejercicio en movimiento sobre su foto
/// a todo el ancho, su nombre y, si aún no tiene clip, qué falta y cómo crearlo. Cabe en el iPhone
/// (sin anchos mínimos) y en el Mac es una hoja de 480.
private struct AdminExercisePreview: View {
    let exercise: AdminExercisesView.Exercise
    let onClose: () -> Void

    var body: some View {
        let ex = exercise
        // Grupo y tipo, como `detail` en la web; sin ninguno de los dos, solo el nombre.
        let detail = [ex.muscle_group, ex.exercise_type].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ExerciseHeroMedia(name: ex.name, image: ex.image_url, video: ex.video_url, muscleGroup: ex.muscle_group)
                VStack(alignment: .leading, spacing: 4) {
                    Text(ex.name).font(.apTitle2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if !detail.isEmpty { Text(detail).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
                }
                if (ex.video_url ?? "").isEmpty, !(ex.image_url ?? "").isEmpty {
                    // Con foto y sin clip: qué falta y cómo crearlo.
                    HStack(alignment: .top, spacing: 14) {
                        IconTile(symbol: "video", size: 40)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Vídeo de técnica por crear").font(.apHeadline)
                            Text("Créalo desde su ficha o con «Generar vídeos de los ejercicios de los planes».")
                                .font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .surface()
                    .accessibilityElement(children: .combine)
                }
                Button("Cerrar") { onClose() }.buttonStyle(.pillSecondary).padding(.top, 4)
            }
            .padding(.horizontal, 20).padding(.vertical, 24)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .screenBackground()
        #if os(iOS)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.background)
        .presentationCornerRadius(Radius.hero)
        #else
        .frame(minWidth: 480, minHeight: 420)
        #endif
    }
}

/// Ficha de ejercicio (ExerciseFormDialog en la web), con el lenguaje de la app: el ejercicio en
/// movimiento a todo el ancho (16:9), secciones con título en Title 3, filas agrupadas sin borde,
/// campos en píldora a todo el ancho y las acciones como filas que crecen con la letra. En el iPhone
/// cabe a 393 pt y con letra de accesibilidad; en el Mac es una hoja de 560 × 720.
struct ExerciseEditor: View {
    @State var exercise: AdminExercisesView.Exercise
    let all: [AdminExercisesView.Exercise]
    var muscles: [String] = AdminExercisesView.muscles
    var onDone: (Bool) -> Void
    @State private var photo: PhotosPickerItem?
    @State private var busy: String?
    @State private var error: String?
    @State private var confirmDelete = false
    /// Nombre con el que se abrió la ficha: al renombrar queda como alias en `alt_names`.
    @State private var renamedFrom: String?

    private var isNew: Bool { exercise.id.isEmpty }
    private var isPublished: Bool { exercise.status == "published" }
    private var hasImage: Bool { !(exercise.image_url ?? "").isEmpty }
    private var hasVideo: Bool { !(exercise.video_url ?? "").isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    // El ejercicio arriba del todo, como el formulario de la web: en movimiento si ya tiene
                    // clip, su foto o, sin foto, la silueta con su músculo (que cambia al elegir el grupo).
                    ExerciseHeroMedia(name: exercise.name.isEmpty ? "Nuevo ejercicio" : exercise.name,
                                      image: exercise.image_url, video: exercise.video_url, muscleGroup: exercise.muscle_group)

                    section("Información básica") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Nombre").font(.apFootnote).foregroundStyle(Palette.muted)
                            // Campo y «Clasificar» en una fila; con letra de accesibilidad, uno debajo de otro.
                            if typeSize.isAccessibilitySize {
                                VStack(alignment: .leading, spacing: 8) { nameField; classifyButton }
                            } else {
                                HStack(spacing: 8) { nameField; classifyButton }
                            }
                            hint("Escribe el nombre y pulsa Clasificar para rellenar los campos con IA.")
                        }
                        group {
                            picker("Grupo muscular", \.muscle_group, muscles)
                            divider
                            picker("Tipo", \.exercise_type, AdminExercisesView.types)
                        }
                    }

                    section("Clasificación") {
                        group {
                            picker("Estímulo", \.stimulus_type, AdminExercisesView.stimuli)
                            divider
                            intPicker("Nivel", \.level, [(1, "Básico"), (2, "Intermedio"), (3, "Avanzado")])
                            divider
                            intPicker("Prioridad", \.priority, [(1, "Base"), (2, "Desarrollo"), (3, "Accesorio")])
                        }
                    }

                    section("Parámetros de generación") {
                        group {
                            picker("Carga", \.load_level, AdminExercisesView.levels3)
                            divider
                            picker("Fatiga", \.fatigue_level, AdminExercisesView.levels3)
                            divider
                            intPicker("Orden", \.recommended_order, [(1, "Inicio"), (2, "Medio"), (3, "Final")])
                        }
                    }

                    section("Criterios obligatorios") {
                        group {
                            toggle("Estable", "Permite ejecución sin que el equilibrio limite la carga", \.is_stable)
                            divider
                            toggle("Progresable", "Se puede aumentar carga/reps sesión a sesión", \.is_progressable)
                            divider
                            toggle("Alta tensión", "Genera mucha tensión en el músculo objetivo", \.high_tension)
                        }
                        hint("Si alguno está desactivado, el ejercicio no se incluirá en los planes generados.")
                    }

                    section("Imagen del ejercicio") {
                        group {
                            PhotosPicker(selection: $photo, matching: .images) {
                                AdminActionLabel(title: hasImage ? "Cambiar imagen" : "Subir imagen", symbol: "photo")
                            }
                            .buttonStyle(.plain)
                            .disabled(busy != nil)
                            if !isNew {
                                divider
                                AdminActionRow(title: hasImage ? "Otra foto con IA" : "Generar foto con IA", symbol: "sparkles") {
                                    Task { await media("image") }
                                }
                                .disabled(busy != nil)
                            }
                            if hasImage {
                                divider
                                AdminActionRow(title: "Quitar imagen", symbol: "trash", tint: Palette.destructive) { exercise.image_url = nil }
                            }
                        }
                        hint("Se mostrará al usuario en su plan. Las fotos generadas con IA usan siempre el mismo estilo que los vídeos.")
                    }

                    section("Vídeo del ejercicio") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("URL del vídeo").font(.apFootnote).foregroundStyle(Palette.muted)
                            urlField
                        }
                        if isNew {
                            hint("Guarda el ejercicio y después podrás generar su vídeo con IA.")
                        } else {
                            group {
                                AdminActionRow(title: hasVideo ? "Generar otro vídeo con IA" : "Generar vídeo con IA", symbol: "video") {
                                    Task { await media("create") }
                                }
                                .disabled(busy != nil)
                            }
                        }
                        hint("Pega cualquier URL de YouTube (incluye Shorts), Vimeo o un .mp4 directo, o genera el vídeo con IA. Se mostrará al usuario en su entrenamiento y se ve arriba, en la cabecera del ejercicio.")
                    }

                    section("Alternativa") {
                        group {
                            AdminPickerRow(label: "Ejercicio alternativo",
                                           selection: Binding(get: { exercise.alternative_id ?? "" }, set: { exercise.alternative_id = $0.isEmpty ? nil : $0 }),
                                           options: [AdminOption(value: "", label: "Ninguna")]
                                               + all.filter { $0.id != exercise.id }.map { AdminOption(value: $0.id, label: $0.name) })
                        }
                    }

                    if !isNew {
                        section("Estado") {
                            group {
                                AdminActionRow(title: isPublished ? "Volver a borrador" : "Publicar", symbol: isPublished ? "eye.slash" : "eye") {
                                    Task { await changeStatus(isPublished ? "draft" : "published") }
                                }
                                .disabled(busy != nil)
                            }
                            hint("Publicado: sale en la app del usuario. Borrador: solo aquí, en el admin.")
                        }

                        group {
                            AdminActionRow(title: "Eliminar ejercicio", symbol: "trash", tint: Palette.destructive) { confirmDelete = true }
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            // Lo que está en marcha (y lo que falla) abajo, a la vista desde cualquier sección.
            .safeAreaInset(edge: .bottom) { statusBar }
            .navigationTitle(isNew ? "Nuevo ejercicio" : "Editar ejercicio")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { onDone(false) }.tint(Palette.foreground) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { Task { await save() } }
                        .fontWeight(.semibold)
                        .disabled(exercise.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        #if os(iOS)
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.background)
        #else
        .frame(minWidth: 560, minHeight: 720)
        #endif
        .tint(Palette.gold)
        .onAppear { if renamedFrom == nil { renamedFrom = exercise.name } }
        .onChange(of: photo) { _, p in Task { await upload(p) } }
        .onChange(of: error) { _, e in if let e { A11y.announce(e) } }
        .confirmationDialog("Eliminar ejercicio", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) { Task { _ = try? await Backend.client.from("exercises").delete().eq("id", value: exercise.id).execute(); onDone(true) } }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Se eliminará \(exercise.name) de la biblioteca, junto con su imagen y su vídeo guardados. Esta acción no se puede deshacer.") }
    }

    /// Campo de la URL del vídeo: a todo el ancho, sin mayúsculas ni autocorrección y con teclado de URL.
    @ViewBuilder private var urlField: some View {
        let field = TextField("YouTube, Vimeo o MP4 directo (https://…)",
                              text: Binding(get: { exercise.video_url ?? "" }, set: { exercise.video_url = $0.isEmpty ? nil : $0 }))
            .autocorrectionDisabled()
            .accessibilityLabel("URL del vídeo")
            .adminField(minHeight: 48)
        #if os(iOS)
        field.keyboardType(.URL).textInputAutocapitalization(.never)
        #else
        field
        #endif
    }

    /// Barra inferior con lo que está en marcha (el AP latiendo) o el aviso si algo falla.
    @ViewBuilder private var statusBar: some View {
        if busy != nil || error != nil {
            HStack(spacing: 12) {
                if let busy {
                    BrandLoader()
                    Text(busy).font(.apSubhead).foregroundStyle(Palette.foreground)
                } else if let error {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Palette.destructive).accessibilityHidden(true)
                    Text(error).font(.apSubhead).foregroundStyle(Palette.foreground)
                    Spacer(minLength: 4)
                    AdminIconButton(symbol: "xmark", label: "Cerrar aviso") { self.error = nil }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18).padding(.vertical, 10)
            .frame(maxWidth: 640, minHeight: 52, alignment: .leading)
            .surface()
            .padding(.horizontal, 20).padding(.bottom, 8)
            .accessibilityElement(children: .combine)
        }
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private var canClassify: Bool { !exercise.name.trimmingCharacters(in: .whitespaces).isEmpty && busy == nil }

    private var nameField: some View {
        TextField("Press banca", text: $exercise.name)
            .accessibilityLabel("Nombre")
            .adminField(minHeight: 48)
    }

    /// «Clasificar» en píldora dorada suave, como el botón secundario de la web. Mientras clasifica,
    /// el AP late en la barra de abajo (un solo AP por vista).
    private var classifyButton: some View {
        Button { Haptics.tap(); Task { await classify() } } label: {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").font(.inter(.footnote).weight(.semibold)).accessibilityHidden(true)
                Text("Clasificar").font(.apSubhead.weight(.semibold))
            }
            .foregroundStyle(Palette.gold)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(Palette.goldTint, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
            .contentShape(Rectangle())
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.plain)
        .disabled(!canClassify)
        .opacity(canClassify ? 1 : 0.4)
        .accessibilityLabel("Clasificar con IA")
        .accessibilityHint("Rellena el músculo, el tipo y los parámetros")
    }

    /// Nota gris bajo un bloque (como `Hint` y el pie de `ListGroup` en la web).
    private func hint(_ text: String) -> some View {
        Text(text).font(.apFootnote).foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var divider: some View {
        Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 16)
    }

    /// Filas pegadas en un grupo sin borde, con la profundidad de las tarjetas.
    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface()
    }

    /// Sección con su título en Title 3 (solo la primera letra en mayúscula), como el resto de la app.
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: title)
            content()
        }
    }

    /// Criterio con su explicación debajo e interruptor a la derecha (la fila crece con la letra).
    private func toggle(_ label: String, _ detail: String, _ key: WritableKeyPath<AdminExercisesView.Exercise, Bool?>) -> some View {
        // Sin valor cuenta como activado, como en la web y en la base de datos (por defecto, sí).
        Toggle(isOn: Binding(get: { exercise[keyPath: key] ?? true }, set: { exercise[keyPath: key] = $0; Haptics.selection() })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.apBody).foregroundStyle(Palette.foreground)
                Text(detail).font(.apFootnote).foregroundStyle(Palette.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(TrailingSwitchStyle())
        .tint(Palette.gold)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(minHeight: 56)
    }

    private func picker(_ label: String, _ key: WritableKeyPath<AdminExercisesView.Exercise, String?>, _ options: [String]) -> some View {
        // Si el valor actual ya no está en el catálogo (grupo eliminado o renombrado), se conserva arriba.
        let current = exercise[keyPath: key] ?? ""
        let all = current.isEmpty || options.contains(current) ? options : [current] + options
        return AdminPickerRow(label: label,
                       selection: Binding(get: { exercise[keyPath: key] ?? "" }, set: { exercise[keyPath: key] = $0.isEmpty ? nil : $0 }),
                       options: [AdminOption(value: "", label: "—")] + all.map { AdminOption(value: $0, label: $0) })
    }

    private func intPicker(_ label: String, _ key: WritableKeyPath<AdminExercisesView.Exercise, Int?>, _ options: [(Int, String)]) -> some View {
        AdminPickerRow(label: label,
                       selection: Binding(get: { exercise[keyPath: key] ?? 0 }, set: { exercise[keyPath: key] = $0 == 0 ? nil : $0 }),
                       options: [AdminOption(value: 0, label: "—")] + options.map { AdminOption(value: $0.0, label: $0.1) })
    }

    /// Publicar o volver a borrador: guarda el estado y cierra la ficha para que la lista se relea.
    private func changeStatus(_ next: String) async {
        busy = "Cambiando el estado…"; defer { busy = nil }
        struct P: Encodable { let status: String; let reviewed_at: String? }
        do {
            try await Backend.client.from("exercises")
                .update(P(status: next, reviewed_at: next == "published" ? ISO8601DateFormatter().string(from: Date()) : nil))
                .eq("id", value: exercise.id).execute()
            exercise.status = next
            Haptics.success()
            onDone(true)
        } catch { self.error = "No se pudo cambiar el estado. Vuelve a intentarlo." }
    }

    private func save() async {
        busy = "Guardando…"; defer { busy = nil }
        var payload = exercise
        payload.name = exercise.name.trimmingCharacters(in: .whitespaces)
        struct Insert: Encodable {
            let e: AdminExercisesView.Exercise
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: AdminExercisesView.Exercise.CodingKeys.self)
                try c.encode(e.name, forKey: .name)
                try c.encode(e.muscle_group, forKey: .muscle_group); try c.encode(e.image_url, forKey: .image_url); try c.encode(e.video_url, forKey: .video_url)
                try c.encode(e.exercise_type, forKey: .exercise_type); try c.encode(e.movement_pattern, forKey: .movement_pattern)
                try c.encode(e.level, forKey: .level); try c.encode(e.priority, forKey: .priority); try c.encode(e.stimulus_type, forKey: .stimulus_type)
                try c.encode(e.load_level, forKey: .load_level); try c.encode(e.fatigue_level, forKey: .fatigue_level)
                try c.encode(e.recommended_order, forKey: .recommended_order); try c.encode(e.alternative_id, forKey: .alternative_id)
                try c.encode(e.is_stable, forKey: .is_stable); try c.encode(e.is_progressable, forKey: .is_progressable); try c.encode(e.high_tension, forKey: .high_tension)
            }
        }
        do {
            if payload.id.isEmpty { try await Backend.client.from("exercises").insert(Insert(e: payload)).execute() }
            else { try await Backend.client.from("exercises").update(Insert(e: payload)).eq("id", value: payload.id).execute() }
            // Renombrar deja el nombre anterior como alias: Progreso y Récords guardan nombres en
            // sus filas y así siguen encontrando esta ficha (y su foto) sin migrar datos.
            if !payload.id.isEmpty, let previous = renamedFrom, previous != payload.name {
                struct Alias: Decodable { let alt_names: [String]? }
                let rows: [Alias] = (try? await Backend.client.from("exercises").select("alt_names").eq("id", value: payload.id).limit(1).execute().value) ?? []
                if let row = rows.first {
                    let aliases = ExerciseLibraryCatalog.withAlias(row.alt_names ?? [], previous: previous, current: payload.name)
                    _ = try? await Backend.client.from("exercises").update(["alt_names": aliases]).eq("id", value: payload.id).execute()
                }
            }
            Haptics.success(); onDone(true)
        } catch { self.error = "No se pudo guardar el ejercicio. Vuelve a intentarlo." }
    }

    private func upload(_ p: PhotosPickerItem?) async {
        guard let p, let data = try? await p.loadTransferable(type: Data.self), let img = PlatformImage(data: data), let jpg = img.jpegData() else { return }
        busy = "Subiendo imagen…"; defer { busy = nil }
        let path = "exercises/\(exercise.id.isEmpty ? UUID().uuidString : exercise.id)-\(Int(Date().timeIntervalSince1970)).jpg"
        do {
            try await Backend.client.storage.from("site-assets").upload(path, data: jpg, options: FileOptions(contentType: "image/jpeg", upsert: true))
            exercise.image_url = try Backend.client.storage.from("site-assets").getPublicURL(path: path).absoluteString
        } catch { self.error = "No se pudo subir la imagen. Vuelve a intentarlo." }
    }

    /// Imagen o vídeo con IA mediante `exercise-video` (crear y comprobar, como la web).
    private func media(_ action: String) async {
        struct R: Decodable { let image_url: String?; let video_url: String?; let status: String?; let error: String? }
        do {
            if action == "image" {
                busy = "Generando imagen…"
                let r: R = try await Backend.client.functions.invoke("exercise-video", options: FunctionInvokeOptions(body: ["exercise_id": exercise.id, "action": "image"]))
                if let u = r.image_url { exercise.image_url = u } else if let e = r.error { error = e }
            } else {
                busy = "Generando vídeo… puede tardar unos minutos"
                let _: R = try await Backend.client.functions.invoke("exercise-video", options: FunctionInvokeOptions(body: ["exercise_id": exercise.id, "action": "create"]))
                for _ in 0..<60 {
                    try await Task.sleep(for: .seconds(10))
                    let c: R = try await Backend.client.functions.invoke("exercise-video", options: FunctionInvokeOptions(body: ["exercise_id": exercise.id, "action": "check"]))
                    if let u = c.video_url { exercise.video_url = u; break }
                    if let e = c.error { error = e; break }
                }
            }
        } catch { self.error = "No se pudo generar con IA. Vuelve a intentarlo en unos minutos." }
        busy = nil
    }

    private func classify() async {
        busy = "Clasificando con IA…"; defer { busy = nil }
        struct C: Decodable { let muscle_group: String?; let exercise_type: String?; let movement_pattern: String?; let stimulus_type: String?; let level: Int?; let priority: Int?; let load_level: String?; let fatigue_level: String?; let is_stable: Bool?; let is_progressable: Bool?; let high_tension: Bool? }
        if let c: C = try? await Backend.client.functions.invoke("ai-classify-exercise", options: FunctionInvokeOptions(body: ["name": exercise.name])) {
            exercise.muscle_group = c.muscle_group ?? exercise.muscle_group; exercise.exercise_type = c.exercise_type ?? exercise.exercise_type
            exercise.movement_pattern = c.movement_pattern ?? exercise.movement_pattern; exercise.stimulus_type = c.stimulus_type ?? exercise.stimulus_type
            exercise.level = c.level ?? exercise.level; exercise.priority = c.priority ?? exercise.priority
            exercise.load_level = c.load_level ?? exercise.load_level; exercise.fatigue_level = c.fatigue_level ?? exercise.fatigue_level
            exercise.is_stable = c.is_stable ?? exercise.is_stable; exercise.is_progressable = c.is_progressable ?? exercise.is_progressable
            exercise.high_tension = c.high_tension ?? exercise.high_tension
        } else { error = "No se pudo clasificar. Vuelve a intentarlo o rellena los campos a mano." }
    }
}

extension AdminExercisesView.Exercise {
    enum CodingKeys: String, CodingKey {
        case id, name, muscle_group, image_url, video_url, exercise_type, movement_pattern, level, priority, stimulus_type, load_level,
             fatigue_level, recommended_order, alternative_id, skill_tag, progression_order, is_stable, is_progressable, high_tension, tracking_mode, status
    }
}


/// Imágenes de ejercicio sin fondo, hechas en el propio dispositivo (sin IA ni servidor), igual que
/// «Quitar fondos» y «Animar sin fondo» del admin web (`removeBackground.ts`):
/// - foto: se quita el fondo liso conectado con el borde → PNG con alfa;
/// - clip de técnica: se toman fotogramas, se les quita el fondo → APNG grande y `-thumb.apng` para listas.
enum TransparentMedia {
    /// Quita el fondo liso conectado con los bordes (mediana del borde ± `tol`) y suaviza el contorno.
    /// Trabaja sobre RGBA premultiplicado (el de `CGContext`). Devuelve los píxeles borrados.
    @discardableResult
    static func clearFlatBackground(_ px: UnsafeMutablePointer<UInt8>, w: Int, h: Int, tol: Int = 30) -> Int {
        let n = w * h
        var border: [[Int]] = []
        func rgb(_ i: Int) -> [Int] { [Int(px[i * 4]), Int(px[i * 4 + 1]), Int(px[i * 4 + 2])] }
        for x in stride(from: 0, to: w, by: 4) { border.append(rgb(x)); border.append(rgb((h - 1) * w + x)) }
        for y in stride(from: 0, to: h, by: 4) { border.append(rgb(y * w)); border.append(rgb(y * w + w - 1)) }
        guard !border.isEmpty else { return 0 }
        let med = (0..<3).map { c in border.map { $0[c] }.sorted()[border.count / 2] }
        func dist(_ i: Int) -> Int {
            let p = i * 4
            return max(abs(Int(px[p]) - med[0]), abs(Int(px[p + 1]) - med[1]), abs(Int(px[p + 2]) - med[2]))
        }
        var seen = [Bool](repeating: false, count: n)
        var stack: [Int] = []
        func push(_ i: Int) { if !seen[i] && (px[i * 4 + 3] == 0 || dist(i) <= tol) { seen[i] = true; stack.append(i) } }
        for x in 0..<w { push(x); push((h - 1) * w + x) }
        for y in 0..<h { push(y * w); push(y * w + w - 1) }
        var cleared = 0
        // Segunda pasada (modo claro): los restos casi negros pegados al fondo (viñeta, sombra en
        // el suelo) también se van; sin ella se veía un halo oscuro sobre blanco.
        func remnant(_ i: Int) -> Bool {
            let p = i * 4
            let hi = max(Int(px[p]), Int(px[p + 1]), Int(px[p + 2])), lo = min(Int(px[p]), Int(px[p + 1]), Int(px[p + 2]))
            return hi <= 40 && hi - lo <= 14
        }
        func pushLoose(_ i: Int) { if !seen[i] && (px[i * 4 + 3] == 0 || dist(i) <= tol || remnant(i)) { seen[i] = true; stack.append(i) } }
        while let i = stack.popLast() {
            px[i * 4] = 0; px[i * 4 + 1] = 0; px[i * 4 + 2] = 0; px[i * 4 + 3] = 0
            cleared += 1
            let x = i % w, y = i / w
            if x > 0 { pushLoose(i - 1) }
            if x < w - 1 { pushLoose(i + 1) }
            if y > 0 { pushLoose(i - w) }
            if y < h - 1 { pushLoose(i + w) }
        }
        for i in 0..<n where !seen[i] {
            let x = i % w, y = i / w
            let edge = (x > 0 && seen[i - 1]) || (x < w - 1 && seen[i + 1]) || (y > 0 && seen[i - w]) || (y < h - 1 && seen[i + w])
            guard edge else { continue }
            let a = max(0.35, min(1, Double(dist(i) - tol) / Double(tol * 2)))
            for c in 0..<4 { px[i * 4 + c] = UInt8(Double(px[i * 4 + c]) * a) }
        }
        return cleared
    }

    /// Dibuja `image` a `w`×`h` en RGBA, le quita el fondo y devuelve el resultado.
    static func cutOut(_ image: CGImage, w: Int, h: Int) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        clearFlatBackground(data.assumingMemoryBound(to: UInt8.self), w: w, h: h)
        return ctx.makeImage()
    }

    /// Foto → PNG sin fondo (lado mayor ≤ 1280 px).
    static func transparentPNG(_ data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        let scale = min(1, 1280 / Double(max(img.width, img.height)))
        let w = Int(Double(img.width) * scale), h = Int(Double(img.height) * scale)
        guard let out = cutOut(img, w: w, h: h) else { return nil }
        let result = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, out, nil)
        return CGImageDestinationFinalize(dest) ? result as Data : nil
    }

    /// Clip → APNG sin fondo (en bucle), `fps` fotogramas por segundo y `width` px de ancho.
    static func transparentAPNG(video url: URL, fps: Double, width: Int) async -> Data? {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration).seconds, duration > 0 else { return nil }
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        gen.maximumSize = CGSize(width: width, height: width * 2)
        let count = max(2, Int(duration * fps))
        let result = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, count, nil) else { return nil }
        CGImageDestinationSetProperties(dest, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 0]] as CFDictionary)
        let frameProps = [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: 1 / fps]] as CFDictionary
        var added = 0
        for i in 0..<count {
            if Task.isCancelled { return nil }
            let t = CMTime(seconds: min(duration - 0.001, Double(i) / fps), preferredTimescale: 600)
            guard let frame = try? await gen.image(at: t).image else { continue }
            let w = min(width, frame.width), h = Int(Double(frame.height) * Double(w) / Double(frame.width))
            guard let out = cutOut(frame, w: w, h: h) else { continue }
            CGImageDestinationAddImage(dest, out, frameProps)
            added += 1
        }
        guard added > 1, CGImageDestinationFinalize(dest) else { return nil }
        return result as Data
    }

    /// Nuestras figuras (`/figuras/`) ya vienen sin fondo: no se vuelven a recortar.
    static func isOwnFigure(_ url: String?) -> Bool { (url ?? "").contains("/figuras/") }
    static func isTransparent(_ url: String?) -> Bool { isOwnFigure(url) || (url ?? "").range(of: #"\.(png|apng)(\?|$)"#, options: [.regularExpression, .caseInsensitive]) != nil }
    static func isAnimation(_ url: String?) -> Bool { (url ?? "").range(of: #"\.apng(\?|$)"#, options: [.regularExpression, .caseInsensitive]) != nil }
    /// GIF o APNG: lo que se mueve en la app (lo que el admin llama «vídeo»).
    static func isMotion(_ url: String?) -> Bool { (url ?? "").range(of: #"\.(gif|apng)(\?|$)"#, options: [.regularExpression, .caseInsensitive]) != nil }
    static func hasClip(_ url: String?) -> Bool { (url ?? "").range(of: #"\.(mp4|mov|m4v)(\?|$)"#, options: [.regularExpression, .caseInsensitive]) != nil }

    /// Ruta dentro de `site-assets` a partir de la URL pública (para borrar la anterior).
    static func assetPath(_ url: String?) -> String? {
        guard let url, let r = url.range(of: "/site-assets/") else { return nil }
        let path = String(url[r.upperBound...]).components(separatedBy: "?")[0]
        return path.hasPrefix("exercise-images/") ? path : nil
    }

    private static func upload(_ data: Data, path: String, type: String) async throws -> String {
        let bucket = Backend.client.storage.from("site-assets")
        try await bucket.upload(path, data: data, options: FileOptions(cacheControl: "31536000", contentType: type, upsert: true))
        return try bucket.getPublicURL(path: path).absoluteString
    }

    private static func setImage(_ id: String, _ url: String) async throws {
        struct Row: Encodable { let image_url: String }
        try await Backend.client.from("exercises").update(Row(image_url: url)).eq("id", value: id).execute()
    }

    /// Quita el fondo de la foto del ejercicio. Devuelve la URL nueva.
    static func removeBackground(id: String, image: String) async throws -> String {
        guard let src = URL(string: image) else { throw URLError(.badURL) }
        let (data, _) = try await URLSession.shared.data(from: src)
        guard let png = await Task.detached(priority: .userInitiated, operation: { transparentPNG(data) }).value else { throw URLError(.cannotDecodeContentData) }
        let url = try await upload(png, path: "exercise-images/\(id)-\(Int(Date().timeIntervalSince1970 * 1000)).png", type: "image/png")
        try await setImage(id, url)
        if let old = assetPath(image) { _ = try? await Backend.client.storage.from("site-assets").remove(paths: [old]) }
        return url
    }

    /// Convierte el clip en animación sin fondo (grande y `-thumb`). Devuelve la URL nueva.
    static func animate(id: String, video: String, oldImage: String?) async throws -> String {
        guard let src = URL(string: video) else { throw URLError(.badURL) }
        guard let big = await transparentAPNG(video: src, fps: 12, width: 480),
              let small = await transparentAPNG(video: src, fps: 8, width: 160) else { throw URLError(.cannotDecodeContentData) }
        let path = "exercise-images/\(id)-\(Int(Date().timeIntervalSince1970 * 1000)).apng"
        let url = try await upload(big, path: path, type: "image/apng")
        _ = try await upload(small, path: path.replacingOccurrences(of: ".apng", with: "-thumb.apng"), type: "image/apng")
        try await setImage(id, url)
        if let old = assetPath(oldImage) {
            let paths = old.hasSuffix(".apng") ? [old, old.replacingOccurrences(of: ".apng", with: "-thumb.apng")] : [old]
            _ = try? await Backend.client.storage.from("site-assets").remove(paths: paths)
        }
        return url
    }
}

// MARK: - Rutinas de la comunidad (`AdminRoutines.tsx` en la web)

/// Admin → Rutinas: crear, editar (nombre, foto propia o con IA, descripción y ejercicios), publicar en Comunidad o dejar
/// en borrador. Una rutina con algún ejercicio sin animación se queda en borrador hasta que la tenga.
struct RoutineReview: Identifiable {
    let template: RoutineTemplate
    let accept: Bool
    var id: UUID { template.id }
}

/// Aceptar o rechazar una rutina enviada a la Comunidad, con lo que se le dice a quien la envió.
struct RoutineReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let review: RoutineReview
    let onSend: (String) async -> Bool
    @State private var note = ""
    @State private var sending = false
    @State private var failed = false

    private var clean: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(review.accept ? "Aceptar" : "Rechazar") «\(review.template.name)»").font(.apTitle1).accessibilityAddTraits(.isHeader)
                        Text(review.accept ? "Sale en Comunidad y le llega un aviso. Si quieres, dile algo." : "Le llega un aviso con lo que escribas, para que pueda arreglarla.")
                            .font(.apSubhead).foregroundStyle(Palette.muted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !review.accept {
                        VStack(spacing: 8) {
                            ForEach(PublishRules.reasons, id: \.self) { reason in
                                Button { Haptics.selection(); if !note.contains(reason) { note = clean.isEmpty ? reason : "\(clean) \(reason)" } } label: {
                                    Text(reason).font(.apSubhead).foregroundStyle(Palette.foreground).multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 14)
                                        .background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    TextField("", text: $note, prompt: Text(review.accept ? "Qué te ha gustado (opcional)" : "Por qué no se publica").foregroundStyle(Palette.muted), axis: .vertical)
                        .font(.apBody).lineLimit(3...6).textFieldStyle(.plain).padding(14).surface(Radius.chip).accessibilityLabel("Qué le dices")
                    if failed { Text("No se pudo enviar. Inténtalo de nuevo.").font(.apFootnote).foregroundStyle(Palette.destructive) }
                    Button(sending ? "Enviando…" : review.accept ? "Aceptar y publicar" : "Rechazar y avisar") {
                        sending = true; failed = false
                        Task {
                            let ok = await onSend(clean)
                            sending = false
                            if ok { Haptics.success(); dismiss() } else { failed = true; Haptics.error() }
                        }
                    }
                    .buttonStyle(.pill).disabled(sending || (!review.accept && clean.isEmpty))
                }
                .padding(16).frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity)
            }
            .screenBackground()
            .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } } }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 460)
        #endif
    }
}

struct AdminRoutinesView: View {
    @State private var items: [RoutineTemplate] = []
    @State private var fetched = false
    @State private var failed = false
    @State private var editing: RoutineTemplate?
    @State private var about = ""
    @State private var notice: String?
    /// La que se acepta o se rechaza.
    @State private var review: RoutineReview?
    /// Las reglas de Admin → Reglas: mandan en todas, de Autopilot o de cualquiera.
    @State private var limits = RoutineLimits()
    @ObservedObject private var media = LightMedia.shared

    /// Todo lo que impide que salga en Comunidad: las reglas y las animaciones que faltan.
    private func blockers(_ template: RoutineTemplate) -> [String] {
        let missing = template.withoutAnimation
        return PublishRules.problems(name: template.name, days: template.days, limits: limits) + (missing.isEmpty ? [] : ["Sin animación: \(missing.joined(separator: ", "))."])
    }

    var body: some View {
        ScrollView {
            if !fetched {
                AdminLoadingView(message: "Cargando las rutinas")
            } else if failed {
                AdminErrorCard(message: "No se pudieron cargar las rutinas. Comprueba la conexión y vuelve a intentarlo.") {
                    fetched = false
                    Task { await load() }
                }
                .padding(20)
            } else {
                VStack(alignment: .leading, spacing: 24) {
                    AdminPaneHeader("Las rutinas de Comunidad. En borrador solo las ves tú; para publicar una, tuya o de cualquiera, tiene que cumplir tus reglas.\n\n\(limits.line) Un nombre que encaje con sus ejercicios y todos con animación.") {
                        Button("Nueva rutina") { open(RoutineTemplate(id: UUID(), name: "", description: nil, days: [], is_public: false)) }
                            .buttonStyle(.pill).frame(maxWidth: 260)
                    }
                    if let notice {
                        Text(notice).font(.apSubhead).fixedSize(horizontal: false, vertical: true)
                            .padding(16).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
                    }
                    if items.contains(where: { $0.in_review == true }) {
                        group("Por revisar", items.filter { $0.in_review == true }, empty: "")
                    }
                    group("Publicadas", items.filter { $0.is_public != false }, empty: "Ninguna publicada todavía.")
                    group("Borradores", items.filter { $0.is_public == false && $0.in_review != true }, empty: "Sin borradores.")
                }
                .padding(20).frame(maxWidth: 680, alignment: .leading).frame(maxWidth: .infinity)
            }
        }
        .screenBackground()
        .task { await media.load(); await load() }
        .refreshable { await load() }
        .sheet(item: $review) { item in
            RoutineReviewSheet(review: item) { note in
                guard await TrainingRepo.reviewTemplate(item.template.id, accept: item.accept, note: note) else { return false }
                notice = item.accept ? "«\(item.template.name)» ya está en Comunidad." : "«\(item.template.name)» rechazada. Le hemos dicho por qué."
                await load()
                return true
            }
            .presentationDetents([.medium, .large]).presentationBackground(Palette.background)
        }
        .sheet(item: $editing) { template in
            RoutineEditorView(routines: template.editorDays, about: $about) { name, days, _ in await save(template, name, days) }
                .presentationBackground(Palette.background)
        }
    }

    private func group(_ title: String, _ list: [RoutineTemplate], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: title, hint: "\(list.count)")
            VStack(spacing: 0) {
                if list.isEmpty { Text(empty).font(.apSubhead).foregroundStyle(Palette.muted).padding(16).frame(maxWidth: .infinity, alignment: .leading) }
                ForEach(Array(list.enumerated()), id: \.element.id) { index, template in
                    if index > 0 { Divider().overlay(Palette.secondary).padding(.leading, 82) }
                    row(template)
                }
            }
            .surface(Radius.card)
        }
    }

    private func row(_ template: RoutineTemplate) -> some View {
        let wrong = blockers(template)
        let count = template.days.reduce(0) { $0 + ($1.exercises?.count ?? 0) }
        return HStack(spacing: 14) {
            Button { Haptics.tap(); open(template) } label: {
                HStack(spacing: 14) {
                    if template.cover_url?.nilIfEmpty != nil { TemplateCover(url: template.cover_url).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous)) } else { HueTile(exercises: template.exerciseNames) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(template.name).font(.apHeadline).foregroundStyle(Palette.foreground).lineLimit(2)
                        Text("\(DayPlan.countLabel(template.days.count, "sesión", "sesiones")) · \(DayPlan.countLabel(count, "ejercicio", "ejercicios"))")
                            .font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                        if template.author_name != nil { Text(template.authorLine).font(.apFootnote).foregroundStyle(Palette.muted) }
                        if !wrong.isEmpty, template.is_public != false {
                            Text("No sale en Comunidad hasta arreglarla.").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.destructive)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        ForEach(wrong, id: \.self) { doubt in
                            Text(doubt).font(.apFootnote).foregroundStyle(Palette.destructive).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button("Editar", systemImage: "pencil") { open(template) }
                if template.in_review == true {
                    Button("Aceptar", systemImage: "checkmark") { review = RoutineReview(template: template, accept: true) }.disabled(!wrong.isEmpty)
                    Button("Rechazar", systemImage: "xmark") { review = RoutineReview(template: template, accept: false) }
                } else if template.is_public == false {
                    Button("Publicar en Comunidad", systemImage: "person.2") { Task { await publish(template, true) } }.disabled(!wrong.isEmpty)
                } else {
                    Button("Pasar a borrador", systemImage: "eye.slash") { Task { await publish(template, false) } }
                }
                Button("Eliminar", systemImage: "trash", role: .destructive) {
                    IrreversibleConfirmCenter.shared.confirm(title: "¿Eliminar «\(template.name)»?", message: "Desaparece de Comunidad. Quien ya la aplicó a su plan la conserva.",
                                                             confirmTitle: "Eliminar") { Task { await remove(template) } }
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.foreground)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Opciones de \(template.name)")
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 12)
    }

    private func open(_ template: RoutineTemplate) { about = template.description ?? ""; notice = nil; editing = template }

    private func load() async {
        async let rules = RoutineLimits.load()
        let list = await TrainingRepo.allTemplates()
        limits = await rules
        failed = list == nil
        items = list ?? items
        fetched = true
    }

    private func save(_ original: RoutineTemplate, _ name: String, _ days: [RoutineDay]) async -> Bool {
        var next = original
        next.name = name
        next.description = about.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        next.cover_url = days.first?.cover
        next.days = days.map { day in
            var plan = DayPlan(day: day.day, type: "gimnasio", routine_name: name,
                               muscle_focus: day.exercises.compactMap(\.muscle_group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", "),
                               custom: true, exercises: day.exercises)
            plan.day_title = day.title.nilIfEmpty
            return plan
        }
        let wrong = blockers(next)
        if !wrong.isEmpty { next.is_public = false }
        guard await TrainingRepo.saveTemplate(next) else { return false }
        notice = wrong.isEmpty ? nil : "«\(name)» se queda en borrador. \(wrong.joined(separator: " "))"
        await load()
        return true
    }

    private func publish(_ template: RoutineTemplate, _ on: Bool) async {
        var next = template
        next.is_public = on
        if await TrainingRepo.saveTemplate(next) {
            Haptics.success()
            notice = on ? "«\(template.name)» ya está en Comunidad." : "«\(template.name)» ha pasado a borrador."
        } else { Haptics.error(); notice = "No se pudo guardar. Inténtalo de nuevo." }
        await load()
    }

    private func remove(_ template: RoutineTemplate) async {
        if await TrainingRepo.deleteTemplate(template.id) { Haptics.success(); notice = nil } else { Haptics.error(); notice = "No se pudo eliminar. Inténtalo de nuevo." }
        await load()
    }
}

private extension RoutineTemplate {
    /// Sus sesiones como las espera el editor de rutinas: con el nombre y la portada de la rutina.
    var editorDays: [DayPlan] {
        days.map { day in
            var plan = day
            plan.routine_name = name; plan.routine_id = id.uuidString; plan.cover_url = cover_url
            return plan
        }
    }
}
