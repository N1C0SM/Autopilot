import SwiftUI
import Supabase

/// Biblioteca de ejercicios. Mismas listas, reglas y pantallas que la web
/// (`src/shared/lib/exerciseLibrary.ts` y `src/app/components/library/ExerciseLibrarySheet.tsx`).
enum ExerciseLibraryCatalog {
    static let groups = ["Pecho", "Espalda", "Hombros", "Bíceps", "Tríceps", "Antebrazos", "Abdomen",
                         "Cuádriceps", "Isquiotibiales", "Glúteos", "Gemelos", "Cuerpo completo"]
    static let equipment = ["Peso corporal", "Mancuernas", "Barra", "Máquinas", "Poleas", "Kettlebell",
                            "Bandas elásticas", "Anillas", "Barra de dominadas", "Paralelas", "Otros"]
    static let modalities = ["Gimnasio", "Calistenia", "Entrenamiento funcional", "Entrenamiento híbrido", "Movilidad"]
    static let detailSections = ["Cómo se hace", "Músculos", "Errores frecuentes", "Consejos", "Seguridad", "Variantes", "Alternativas"]

    static let legacyGroups: [String: [String]] = [
        "Pecho": ["Pecho"], "Serrato": ["Pecho"],
        "Espalda": ["Espalda"], "Trapecios": ["Espalda"], "Romboides": ["Espalda"], "Lumbares": ["Espalda"],
        "Hombros": ["Hombros"], "Bíceps": ["Bíceps"], "Tríceps": ["Tríceps"], "Antebrazos": ["Antebrazos"],
        "Core": ["Abdomen"], "Abdomen": ["Abdomen"], "Abdominales": ["Abdomen"],
        "Piernas": ["Cuádriceps"], "Cuádriceps": ["Cuádriceps"], "Aductores": ["Cuádriceps"],
        "Isquiotibiales": ["Isquiotibiales"], "Glúteos": ["Glúteos"], "Abductores": ["Glúteos"], "Gemelos": ["Gemelos"],
        "Cuerpo completo": ["Cuerpo completo"], "Cardio": ["Cuerpo completo"],
    ]
    static let legacyModalities: [String: [String]] = [
        "Gimnasio": ["Gimnasio"], "Calistenia": ["Calistenia"], "Mixto": ["Entrenamiento híbrido"],
    ]
    static let levels = [1: "Básico", 2: "Intermedio", 3: "Avanzado"]

    /// «1 ejercicio», «12 ejercicios», «1.234 ejercicios»: punto de miles siempre y el plural
    /// correcto. Igual que `exerciseCount` en la web (`exerciseLibrary.ts`).
    static func count(_ n: Int) -> String { "\(NumberText.grouped(Double(max(0, n)))) \(n == 1 ? "ejercicio" : "ejercicios")" }


    /// Alias que se guardan al renombrar: el nombre anterior queda en `alt_names` y las filas
    /// viejas (Progreso, Récords) siguen resolviendo a la ficha actual. Igual que
    /// `withExerciseAlias` en la web.
    static func withAlias(_ altNames: [String], previous: String, current: String) -> [String] {
        let own = nameKey(current)
        var seen = Set<String>()
        return (altNames + [previous]).filter { label in
            let key = nameKey(label)
            guard !key.isEmpty, key != own, !seen.contains(key) else { return false }
            seen.insert(key)
            return true
        }
    }

    /// Igual que `public.exercise_name_key`: minúsculas, sin acentos ni signos.
    static func nameKey(_ value: String) -> String {
        let folded = value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
        let mapped = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) && $0.isASCII ? Character($0) : " " }
        return String(mapped).split(separator: " ").joined(separator: " ")
    }

    private static func withinOneEdit(_ a: [Character], _ b: [Character]) -> Bool {
        if abs(a.count - b.count) > 1 { return false }
        var i = 0, j = 0, edits = 0
        while i < a.count && j < b.count {
            if a[i] == b[j] { i += 1; j += 1; continue }
            edits += 1
            if edits > 1 { return false }
            if a.count > b.count { i += 1 } else if a.count < b.count { j += 1 } else { i += 1; j += 1 }
        }
        return edits + (a.count - i) + (b.count - j) <= 1
    }

    private static func fuzzyPrefix(_ token: String, _ word: String) -> Bool {
        if word.hasPrefix(token) { return true }
        guard token.count >= 4 else { return false }
        let t = Array(token), w = Array(word)
        return [-1, 0, 1].contains { d in withinOneEdit(t, Array(w.prefix(max(0, t.count + d)))) }
    }

    static func matchScore(_ e: LibraryExercise, _ query: String) -> Int {
        let q = nameKey(query)
        if q.isEmpty { return 1 }
        let tokens = q.split(separator: " ").map(String.init)
        var best = 0
        for label in [e.name] + e.altNames {
            let key = nameKey(label)
            let words = key.split(separator: " ").map(String.init)
            if key.hasPrefix(q) { best = max(best, 4); continue }
            if tokens.allSatisfy({ t in words.contains { $0.hasPrefix(t) } }) { best = max(best, 3); continue }
            if key.contains(q) { best = max(best, 2); continue }
            if tokens.allSatisfy({ t in words.contains { fuzzyPrefix(t, $0) } }) { best = max(best, 1) }
        }
        return best
    }

    static func isFullBody(_ e: LibraryExercise) -> Bool { e.groups.contains("Cuerpo completo") || Set(e.groups).count >= 3 }

    /// ¿No cae en ningún grupo estándar? Entonces solo se encuentra en «Otros» al explorar.
    static func isOtherGroup(_ e: LibraryExercise) -> Bool { !e.groups.contains { groups.contains($0) } }

    /// Filtros combinables: Y entre facetas, O dentro de cada faceta. Con texto, por relevancia.
    static func filter(_ items: [LibraryExercise], _ f: LibraryFilters) -> [LibraryExercise] {
        let groups = f.groups.filter { $0 != "Cuerpo completo" }
        let wantsFullBody = f.groups.contains("Cuerpo completo")
        func facet(_ values: [String], _ selected: [String]) -> Bool { selected.isEmpty || selected.contains { values.contains($0) } }
        return items.compactMap { e -> (LibraryExercise, Int)? in
            let groupOk = f.groups.isEmpty || (!groups.isEmpty && facet(e.groups, groups)) || (wantsFullBody && isFullBody(e))
            guard groupOk, !f.others || isOtherGroup(e), facet(e.equipment, f.equipment), facet(e.modalities, f.modalities) else { return nil }
            let score = matchScore(e, f.query)
            return score > 0 ? (e, score) : nil
        }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.name.compare($1.0.name, locale: Locale(identifier: "es")) == .orderedAscending }
        .map(\.0)
    }

    /// Parecidos: mismo grupo principal, mismo patrón y equipo compartido.
    static func similar(_ target: LibraryExercise, _ items: [LibraryExercise], limit: Int = 6) -> [LibraryExercise] {
        let main = target.groups.first
        let scored: [(LibraryExercise, Int)] = items.filter { $0.id != target.id }.map { e -> (LibraryExercise, Int) in
            let group: Int = (main != nil && e.groups.first == main) ? 3 : (e.groups.contains { target.groups.contains($0) } ? 1 : 0)
            let pattern: Int = (target.pattern != nil && e.pattern == target.pattern) ? 2 : 0
            let equip: Int = e.equipment.contains { target.equipment.contains($0) } ? 1 : 0
            return (e, group + pattern + equip)
        }
        return scored.filter { $0.1 >= 3 }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.name.compare($1.0.name, locale: Locale(identifier: "es")) == .orderedAscending }
        .prefix(limit).map(\.0)
    }
}

struct LibraryExercise: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let altNames: [String]
    let groups: [String]
    let primaryMuscles: [String]
    let secondaryMuscles: [String]
    let equipment: [String]
    let modalities: [String]
    let pattern: String?
    let stimulus: String?
    let load: String?
    let level: Int?
    let image: String?
    let video: String?
    let description: String?
    let instructions: [String]
    let mistakes: [String]
    let tips: [String]
    let safety: [String]
    let source: String
    let license: String?
    let licenseAuthor: String?
    let sourceUrl: String?

    var subtitle: String { [primaryMuscles.first ?? groups.first, equipment.first].compactMap { $0 }.joined(separator: " · ") }
    /// Atribución obligatoria para fichas de terceros (CC BY-SA).
    var attribution: String? {
        // Solo las licencias que exigen citar al autor en la ficha (CC BY / BY-SA); lo demás se ve como de Autopilot.
        guard source != "autopilot", (license ?? "").uppercased().hasPrefix("CC BY") else { return nil }
        return ["Fuente: \(source == "wger" ? "wger.de" : source)", licenseAuthor, license].compactMap { $0 }.joined(separator: " · ")
    }
}

struct LibraryFilters: Equatable {
    var query = ""
    var groups: [String] = []
    var equipment: [String] = []
    var modalities: [String] = []
    /// Los que no caen en ningún grupo estándar (grupo nuevo o ninguno): la tarjeta «Otros».
    var others = false
    var activeCount: Int { groups.count + equipment.count + modalities.count + (others ? 1 : 0) }
}

@MainActor
final class ExerciseLibraryModel: ObservableObject {
    @Published var items: [LibraryExercise]?
    @Published var failed = false
    @Published var favorites: Set<String> = [] { didSet { rememberPersonal() } }
    @Published var recent: [String] = [] { didSet { rememberPersonal() } }
    @Published var personal = false

    /// Lo último descargado, también en disco: sin conexión Ejercicios abre al instante con la
    /// biblioteca de la última vez (nunca el cargador ni un aviso de red si ya hubo una descarga).
    private static var cache: [LibraryExercise]? = Snapshots.load([LibraryExercise].self, "exercise-library")
    /// Cuándo se releyó la biblioteca por última vez: al volver a la app se relee (lo que se cambie
    /// en Admin → Ejercicios aparece sin reinstalar), pero cambiar de pestaña no repite la consulta.
    private var syncedAt: Date?
    static let staleAfter: TimeInterval = 60
    /// Favoritos y recientes de la última cuenta. La pestaña crea el modelo en cada visita: sin
    /// esto «Recientes» llegaba un segundo después y empujaba hacia abajo las tarjetas de grupos.
    private static var personalCache: (user: String, favorites: Set<String>, recent: [String])? = {
        guard let p = Snapshots.load(PersonalSnapshot.self, "exercise-personal") else { return nil }
        return (p.user, Set(p.favorites), p.recent)
    }()
    private struct PersonalSnapshot: Codable { let user: String; let favorites: [String]; let recent: [String] }
    private var cacheUser: String?

    /// Arranca con lo último descargado (lista, favoritos y recientes): el primer fotograma ya es
    /// el definitivo y la red solo lo actualiza.
    init(userId: UUID? = nil) {
        items = Self.cache
        let uid = userId?.uuidString.lowercased()
        if let uid, let mine = Self.personalCache, mine.user == uid {
            favorites = mine.favorites
            recent = mine.recent
            personal = true
        }
        cacheUser = uid
    }

    private func rememberPersonal() {
        guard personal, let cacheUser else { return }
        Self.personalCache = (cacheUser, favorites, recent)
        Snapshots.save(PersonalSnapshot(user: cacheUser, favorites: Array(favorites), recent: recent), "exercise-personal")
    }
    private static let base = "id, name, muscle_group, exercise_type, movement_pattern, stimulus_type, load_level, level, image_url, video_url"
    private static let full = base + ", slug, alt_names, description, instructions, common_mistakes, tips, safety_notes, source, license, license_author, source_url, "
        + "exercise_muscles(role, muscles(name, filter_group, sort)), exercise_equipment(equipment(name, sort)), "
        + "exercise_categories(exercise_categories_catalog(name))"

    private struct Row: Decodable {
        struct Muscle: Decodable { let name: String; let filter_group: String?; let sort: Int? }
        struct MuscleLink: Decodable { let role: String; let muscles: Muscle? }
        struct Named: Decodable { let name: String; let sort: Int? }
        struct EquipmentLink: Decodable { let equipment: Named? }
        struct CategoryLink: Decodable { let exercise_categories_catalog: Named? }
        let id: String; let name: String
        let muscle_group: String?; let exercise_type: String?; let movement_pattern: String?; let level: Int?
        let stimulus_type: String?; let load_level: String?
        let image_url: String?; let video_url: String?
        let alt_names: [String]?; let description: String?; let instructions: [String]?
        let common_mistakes: [String]?; let tips: [String]?; let safety_notes: [String]?
        let source: String?; let license: String?; let license_author: String?; let source_url: String?
        let exercise_muscles: [MuscleLink]?; let exercise_equipment: [EquipmentLink]?; let exercise_categories: [CategoryLink]?

        func toExercise() -> LibraryExercise {
            func uniq(_ v: [String?]) -> [String] { var seen = Set<String>(); return v.compactMap { $0 }.filter { seen.insert($0).inserted } }
            let links = (exercise_muscles ?? []).filter { $0.muscles != nil }.sorted {
                $0.role == $1.role ? ($0.muscles?.sort ?? 0) < ($1.muscles?.sort ?? 0) : $0.role == "primary"
            }
            let primary = links.filter { $0.role == "primary" }
            let linkedGroups = uniq(primary.map { $0.muscles?.filter_group })
            let modalities = uniq((exercise_categories ?? []).map { $0.exercise_categories_catalog?.name })
            return LibraryExercise(
                id: id, name: name, altNames: alt_names ?? [],
                groups: linkedGroups.isEmpty ? ExerciseLibraryCatalog.legacyGroups[muscle_group ?? ""] ?? [] : linkedGroups,
                primaryMuscles: uniq(primary.map { $0.muscles?.name }),
                secondaryMuscles: uniq(links.filter { $0.role != "primary" }.map { $0.muscles?.name }),
                equipment: uniq((exercise_equipment ?? []).sorted { ($0.equipment?.sort ?? 0) < ($1.equipment?.sort ?? 0) }.map { $0.equipment?.name }),
                modalities: modalities.isEmpty ? ExerciseLibraryCatalog.legacyModalities[exercise_type ?? ""] ?? [] : modalities,
                pattern: movement_pattern, stimulus: stimulus_type, load: load_level, level: level, image: image_url, video: video_url,
                description: description, instructions: instructions ?? [], mistakes: common_mistakes ?? [],
                tips: tips ?? [], safety: safety_notes ?? [], source: source ?? "autopilot",
                license: license, licenseAuthor: license_author, sourceUrl: source_url)
        }
    }

    private struct ExerciseRef: Decodable { let exercise_id: String }

    /// Toda la biblioteca publicada, por páginas de 1.000 (el límite de PostgREST), con un orden estable
    /// (nombre y después id) para que ningún ejercicio se repita ni se pierda entre dos páginas.
    private func fetchAll(_ select: String, published: Bool) async throws -> [Row] {
        try await Backend.allRows { from, to -> [Row] in
            if published {
                return try await Backend.client.from("exercises").select(select).eq("status", value: "published")
                    .order("name").order("id").range(from: from, to: to).execute().value
            }
            return try await Backend.client.from("exercises").select(select)
                .order("name").order("id").range(from: from, to: to).execute().value
        }
    }

    func load(userId: UUID?) async {
        // Lista, favoritos y recientes se piden juntos y se publican a la vez: así «Recientes» no
        // aparece después encima de las tarjetas. Lo ya descargado se ve mientras tanto.
        // Biblioteca, favoritos y recientes a la vez (antes, tres viajes uno detrás de otro).
        async let listLoad: [LibraryExercise]? = {
            do {
                let rows: [Row]
                do { rows = try await fetchAll(Self.full, published: true) }
                // Sin la migración de la biblioteca: mismos ejercicios, filtros por su grupo de siempre.
                catch { rows = try await fetchAll(Self.base, published: false) }
                return rows.map { $0.toExercise() }
            } catch { return nil }
        }()
        async let mineLoad: (favorites: Set<String>, recent: [String])? = {
            guard let userId else { return nil }
            let uid = userId.uuidString.lowercased()
            async let fav: [ExerciseRef] = Backend.client.from("exercise_favorites").select("exercise_id")
                .eq("user_id", value: uid).execute().value
            async let rec: [ExerciseRef] = Backend.client.from("exercise_recent").select("exercise_id")
                .eq("user_id", value: uid).order("viewed_at", ascending: false).limit(12).execute().value
            guard let f = try? await fav, let r = try? await rec else { return nil }
            return (Set(f.map(\.exercise_id)), r.map(\.exercise_id))
        }()
        let list = await listLoad
        let mine = await mineLoad
        if let list {
            Self.cache = list
            Snapshots.save(list, "exercise-library")
            items = list
            failed = false
            syncedAt = Date()
        } else {
            failed = items == nil
            syncedAt = nil  // sin red: la próxima pantalla lo reintenta
        }
        guard let userId else { return }
        cacheUser = userId.uuidString.lowercased()
        if let mine {
            personal = true
            favorites = mine.favorites
            recent = mine.recent
        } else if Self.personalCache?.user != cacheUser {
            personal = false
        }
    }

    func retry(userId: UUID?) async { Self.cache = nil; items = nil; failed = false; await load(userId: userId) }

    /// Relee la biblioteca al volver a la app: un ejercicio nuevo, renombrado, con otra foto, clip o
    /// grupo aparece solo, sin reinstalar ni recompilar. Lo ya descargado se ve mientras llega.
    func refreshIfStale(userId: UUID?, force: Bool = false) async {
        if !force, let syncedAt, Date().timeIntervalSince(syncedAt) < Self.staleAfter { return }
        await load(userId: userId)
    }

    func toggleFavorite(_ id: String, userId: UUID?) async {
        guard let userId else { return }
        let uid = userId.uuidString.lowercased()
        let wasOn = favorites.contains(id)
        if wasOn { favorites.remove(id) } else { favorites.insert(id) }
        do {
            if wasOn {
                try await Backend.client.from("exercise_favorites").delete().eq("user_id", value: uid).eq("exercise_id", value: id).execute()
            } else {
                try await Backend.client.from("exercise_favorites").insert(["user_id": uid, "exercise_id": id]).execute()
            }
        } catch {
            if wasOn { favorites.insert(id) } else { favorites.remove(id) }
        }
    }

    func markViewed(_ id: String, userId: UUID?) {
        recent = Array(([id] + recent.filter { $0 != id }).prefix(12))
        guard personal, let userId else { return }
        let row = ["user_id": userId.uuidString.lowercased(), "exercise_id": id, "viewed_at": ISO8601DateFormatter().string(from: Date())]
        Task { _ = try? await Backend.client.from("exercise_recent").upsert(row, onConflict: "user_id,exercise_id").execute() }
    }

    func variants(of id: String) async -> [String] {
        struct R: Decodable { let related_id: String }
        let rows: [R] = (try? await Backend.client.from("exercise_relations").select("related_id")
            .eq("exercise_id", value: id).eq("kind", value: "variant").execute().value) ?? []
        return rows.map(\.related_id)
    }
}

/// Lista con buscador, filtros, recientes, favoritos y grupos musculares.
struct ExerciseLibraryView: View {
    let userId: UUID?
    /// Pestaña «Ejercicios» de la barra: sin «Cerrar» y empujando la ficha en la pila de la app.
    var embedded = false
    @StateObject private var model: ExerciseLibraryModel
    @State private var filters = LibraryFilters()
    @State private var facet: String?
    @State private var path: [LibraryExercise] = []
    /// Ficha abierta en modo pestaña (la pila es la de la app, no la propia).
    @State private var pushed: LibraryExercise?
    @Environment(\.dismiss) private var dismiss
    /// Al volver a la app se relee la biblioteca (Admin → Ejercicios), sin reinstalar.
    @Environment(\.scenePhase) private var scenePhase
    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    /// Columnas de las tarjetas de grupo: 2 en el iPhone y 3 en iPad y Mac, como
    /// `grid-cols-2 sm:grid-cols-3` en la web (antes el Mac ponía 4 en la columna de 680).
    private var groupColumns: [GridItem] {
        #if os(macOS)
        let count = 3
        #else
        let count = sizeClass == .regular ? 3 : 2
        #endif
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
    }

    init(userId: UUID?, embedded: Bool = false) {
        self.userId = userId
        self.embedded = embedded
        _model = StateObject(wrappedValue: ExerciseLibraryModel(userId: userId))
    }

    private var items: [LibraryExercise] { model.items ?? [] }
    private var browsing: Bool { filters.query.trimmingCharacters(in: .whitespaces).isEmpty && filters.activeCount == 0 }
    private let facets: [(key: String, label: String, options: [String])] = [
        ("groups", "Grupo", ExerciseLibraryCatalog.groups),
        ("equipment", "Equipo", ExerciseLibraryCatalog.equipment),
        ("modalities", "Modalidad", ExerciseLibraryCatalog.modalities),
    ]

    var body: some View {
        Group {
            if embedded {
                list.navigationDestination(item: $pushed) { e in
                    LibraryDetailHost(exercise: e, model: model, userId: userId)
                }
            } else {
                sheet
            }
        }
        .task { await model.load(userId: userId) }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await model.refreshIfStale(userId: userId) }
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                #if os(iOS)
                if embedded {
                    Text("Biblioteca de ejercicios").font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader).padding(.bottom, 4)
                }
                #endif
                HStack(spacing: 10) {
                    searchField
                    moreFilters
                }
                FilterChips(options: groupChips, selection: Binding(
                    get: { filters.groups.count == 1 ? (groupChips.firstIndex(of: filters.groups[0]) ?? 0) : 0 },
                    set: { i in filters.groups = i == 0 ? [] : [groupChips[i]] }))
                content.padding(.top, 4)
            }
            .padding(.horizontal, embedded ? 16 : 20).padding(.bottom, 24)
            // Una columna de 680 en iPad y Mac, como Hoy y Nutrición.
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .screenBackground()
        // Tirar hacia abajo relee la biblioteca al momento (lo mismo que al volver a la app).
        .refreshable { await model.refreshIfStale(userId: userId, force: true) }
    }

    private var sheet: some View {
        NavigationStack(path: $path) {
            list
            .navigationTitle("Ejercicios")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }.foregroundStyle(Palette.gold)
                }
            }
            .navigationDestination(for: LibraryExercise.self) { e in
                ExerciseDetailView(exercise: e, model: model, userId: userId) { path.append($0) }
            }
        }
    }

    private var searchField: some View {
        SearchPill(prompt: "Buscar ejercicio", text: $filters.query)
    }

    private func selected(_ key: String) -> [String] {
        switch key { case "groups": filters.groups; case "equipment": filters.equipment; default: filters.modalities }
    }

    private func toggle(_ value: String, facet key: String) {
        func flip(_ list: inout [String]) { if let i = list.firstIndex(of: value) { list.remove(at: i) } else { list.append(value) } }
        switch key { case "groups": flip(&filters.groups); case "equipment": flip(&filters.equipment); default: flip(&filters.modalities) }
    }

    private var facetRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(facets, id: \.key) { f in
                    let count = selected(f.key).count
                    Button {
                        Haptics.selection()
                        withAnimation(.easeOut(duration: 0.2)) { facet = facet == f.key ? nil : f.key }
                    } label: {
                        // Filtro como texto con flecha (rediseño 12-2026): sin cajas, dorado si está activo o abierto.
                        HStack(spacing: 5) {
                            Text(count > 0 ? "\(f.label) · \(count)" : f.label)
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                                .rotationEffect(.degrees(facet == f.key ? 180 : 0))
                        }
                        .font(.apSubhead.weight(.semibold).monospacedDigit())
                        .foregroundStyle(count > 0 || facet == f.key ? Palette.gold : Palette.foreground)
                        .padding(.trailing, 18).frame(height: 44)
                    }
                    .buttonStyle(.plain)
                    // «Grupo · 2» se lee «Grupo: 2 filtros», como `facetLabel` en la web.
                    .accessibilityLabel(count > 0 ? "\(f.label): \(count) \(count == 1 ? "filtro" : "filtros")" : f.label)
                    .accessibilityAddTraits(facet == f.key ? .isSelected : [])
                }
                if filters.activeCount > 0 {
                    Button("Quitar filtros") { clearFilters() }
                        .font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted).buttonStyle(.plain)
                        .padding(.horizontal, 12).frame(height: 44)
                }
            }
        }
    }

    /// «Todos» y los grupos musculares, como las cápsulas de la referencia (Todos · Pierna · Push…).
    private var groupChips: [String] { ["Todos"] + ExerciseLibraryCatalog.groups }

    /// Equipo y modalidad, en un menú junto al buscador (la fila de cápsulas es para el grupo).
    private var moreFilters: some View {
        let count = filters.equipment.count + filters.modalities.count
        return Menu {
            ForEach(facets.filter { $0.key != "groups" }, id: \.key) { f in
                Section(f.label) {
                    ForEach(f.options, id: \.self) { option in
                        Button { toggle(option, facet: f.key) } label: {
                            if selected(f.key).contains(option) { Label(option, systemImage: "checkmark") } else { Text(option) }
                        }
                    }
                }
            }
            if filters.activeCount > 0 { Button("Quitar filtros", role: .destructive) { clearFilters() } }
        } label: {
            Image(systemName: "line.3.horizontal.decrease").font(.system(size: 17, weight: .semibold))
                .foregroundStyle(count > 0 ? Palette.onGold : Palette.foreground)
                .frame(width: 48, height: 48)
                .background(Circle().fill(count > 0 ? Palette.gold : Palette.card))
        }
        .accessibilityLabel(count > 0 ? "Más filtros, \(count) activos" : "Más filtros")
    }

    private func chip(_ value: String, facet key: String) -> some View {
        let on = selected(key).contains(value)
        return Button { Haptics.selection(); toggle(value, facet: key) } label: {
            // Opción como texto con la raya dorada de la selección (rediseño 12-2026), sin cajas.
            Text(value).font(.apSubhead.weight(on ? .semibold : .medium))
                .foregroundStyle(on ? Palette.foreground : Palette.muted)
                .padding(.trailing, 16).frame(height: 44)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(on ? Palette.gold : .clear).frame(height: 2).padding(.trailing, 16).padding(.bottom, 6)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func clearFilters() { filters = LibraryFilters(query: filters.query) }

    @ViewBuilder private var content: some View {
        // Sin conexión o sin nada que leer (lista vacía): el mismo aviso con «Reintentar», nunca un título sin tarjetas.
        if model.failed || model.items?.isEmpty == true {
            RetryStateView(title: "No hemos podido cargar los ejercicios", message: "Revisa tu conexión y vuelve a intentarlo.", hint: "Vuelve a pedir la biblioteca", button: "Reintentar") {
                Task { await model.retry(userId: userId) }
            }
            .padding(.bottom, 24)
        } else if model.items == nil {
            // Solo la primera vez (luego abre desde disco): loader de marca compacto.
            BrandLoader(size: 24).accessibilityLabel("Cargando ejercicios")
                .frame(maxWidth: .infinity).padding(.vertical, 64)
        } else if browsing {
            browse
        } else {
            let results = ExerciseLibraryCatalog.filter(items, filters)
            if results.isEmpty {
                VStack(spacing: 0) {
                    EmptyStateView(symbol: "magnifyingglass", title: "Prueba con otro nombre",
                                   message: "Busca por ejercicio o músculo, o quita algún filtro.")
                    if filters.activeCount > 0 {
                        Button("Quitar filtros") { clearFilters() }.buttonStyle(.pillSecondary).fixedSize()
                    }
                }
                .frame(maxWidth: .infinity).padding(.bottom, 24)
            } else {
                Text(ExerciseLibraryCatalog.count(results.count)).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                    .padding(.horizontal, 4)
                ExerciseRows(items: results, favorites: model.favorites) { open($0) }
            }
        }
    }

    private func open(_ e: LibraryExercise) {
        Haptics.tap()
        model.markViewed(e.id, userId: userId)
        if embedded { pushed = e } else { path.append(e) }
    }

    private var browse: some View {
        let byId = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let recent = model.recent.compactMap { byId[$0] }
        let favorites = items.filter { model.favorites.contains($0.id) }
        let tiles = ExerciseLibraryCatalog.groups.compactMap { g -> (String, Int, String?)? in
            var f = LibraryFilters(); f.groups = [g]
            let members = ExerciseLibraryCatalog.filter(items, f)
            return members.isEmpty ? nil : (g, members.count, members.first { $0.image != nil }?.image)
        }
        // Los que no caen en ningún grupo estándar (grupo nuevo o ninguno): sin esta fila no se verían al explorar.
        let others = items.filter(ExerciseLibraryCatalog.isOtherGroup)
        return VStack(alignment: .leading, spacing: 32) {
            if !recent.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    LibrarySectionTitle("Recientes")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(recent) { e in
                                // Cada reciente en su tarjeta (12-2026), como el resto de la app: la foto arriba
                                // y el nombre debajo, dentro de la misma superficie.
                                // Un ejercicio es siempre un círculo (como en el entreno): la figura y su nombre debajo.
                                Button { open(e) } label: {
                                    VStack(spacing: 8) {
                                        ExerciseThumbView(url: e.image, name: e.name, pattern: e.pattern, stimulus: e.stimulus, load: e.load,
                                                          muscleGroup: e.groups.first, video: e.video, width: 84, height: 84, circular: true)
                                        Text(e.name).font(.apFootnote.weight(.semibold)).lineLimit(2).multilineTextAlignment(.center)
                                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .top)
                                    }
                                    .frame(width: 96)
                                }
                                .buttonStyle(.pressableCard(scale: 0.97))
                                .accessibilityLabel(e.name)
                            }
                        }
                    }
                }
            }
            if !favorites.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    LibrarySectionTitle("Favoritos")
                    ExerciseRows(items: favorites, favorites: []) { open($0) }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                LibrarySectionTitle("Grupos musculares")
                // Lista editorial (rediseño 12-2026): el nombre grande, su recuento y la foto pequeña a la
                // derecha, entre filos; no una cuadrícula de tarjetas.
                VStack(spacing: 0) {
                    ForEach(Array(tiles.enumerated()), id: \.element.0) { i, tile in
                        Button { Haptics.selection(); filters.groups = [tile.0] } label: { groupRow(tile.0, count: tile.1, image: tile.2) }
                            .buttonStyle(.plain)
                    }
                    if !others.isEmpty {
                        Button { Haptics.selection(); filters = LibraryFilters(others: true) } label: {
                            groupRow("Otros", count: others.count, image: others.first { $0.image != nil }?.image)
                        }
                        .buttonStyle(.plain)
                    }
                }
                // Profundidad (12-2026): los grupos en una tarjeta.
                .padding(.horizontal, 16)
                .surface(Radius.card)
            }
        }
    }

    /// Tarjeta de grupo muscular: la foto real de uno de sus ejercicios con su degradado o, si el
    /// grupo aún no tiene ninguna, la silueta con ese músculo en dorado (como `GroupTile` en la web).
    /// La foto se pide al ancho de la tarjeta (640 px, la misma petición que la web).
    private func groupRow(_ name: String, count: Int, image: String?) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.heading(26, relativeTo: .title2)).foregroundStyle(Palette.foreground)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(ExerciseLibraryCatalog.count(count)).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 8)
            if let url = image.flatMap(URL.init(string:)) {
                // La figura de uno de sus ejercicios, en su círculo (como todos los ejercicios de la app).
                Circle().fill(Palette.secondary).frame(width: 56, height: 56)
                    .overlay { CachedAsyncImage(url: url, maxSide: 120) { $0.resizable().scaledToFit() } placeholder: { Color.clear }.padding(7) }
                    .clipShape(Circle())
                    .accessibilityHidden(true)
            }
            DisclosureChevron().foregroundStyle(Palette.muted)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 72)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(ExerciseLibraryCatalog.count(count))")
        .accessibilityAddTraits(.isButton)
    }

    private func groupTile(_ name: String, count: Int, image: String?) -> some View {
        let photo = image.flatMap(URL.init(string:))
        let glyph = ExerciseSilhouette(muscleGroup: name)
            .frame(height: 62)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 48)
        return ZStack(alignment: .bottomLeading) {
            // Mismo gris que `ExerciseThumbView.fallback`: sin foto, la tarjeta no se queda
            // transparente (se nota el fondo de la pantalla detrás, distinto según el grupo).
            Palette.secondary
            if let photo {
                // La foto rellena la tarjeta sin decidir su tamaño (no se sale ni pisa la de al lado).
                Color.clear.overlay {
                    CachedAsyncImage(url: photo, maxSide: 210) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                }
                .clipped()
                .opacity(0.7)
                LinearGradient(colors: [.black.opacity(0.8), .black.opacity(0.2), .clear], startPoint: .bottom, endPoint: .top)
            } else {
                glyph
            }
            LinearGradient(colors: [.black.opacity(0.8), .black.opacity(0.2), .clear], startPoint: .bottom, endPoint: .top)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.apHeadline).foregroundStyle(Color.white).lineLimit(1)
                Text(ExerciseLibraryCatalog.count(count)).font(.apFootnote.monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.75)).lineLimit(1)
            }
            .padding(12)
        }
        .aspectRatio(4 / 3, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .surface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(ExerciseLibraryCatalog.count(count))")
        .accessibilityAddTraits(.isButton)
    }
}

/// Ficha dentro de la pila de la app (pestaña «Ejercicios»): cada variante abre otra encima.
private struct LibraryDetailHost: View {
    let exercise: LibraryExercise
    @ObservedObject var model: ExerciseLibraryModel
    let userId: UUID?
    @State private var next: LibraryExercise?

    var body: some View {
        ExerciseDetailView(exercise: exercise, model: model, userId: userId) { next = $0 }
            .navigationDestination(item: $next) { e in
                LibraryDetailHost(exercise: e, model: model, userId: userId)
            }
    }
}

private struct LibrarySectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        // Cabecera de sección como «Tu plan» o «Comidas de hoy»: Title 3, sin mayúsculas.
        Text(text).sectionKicker().accessibilityAddTraits(.isHeader)
    }
}

private struct ExerciseThumbView: View {
    let url: String?
    var name: String = ""
    var pattern: String? = nil
    var stimulus: String? = nil
    var load: String? = nil
    /// Grupo muscular: sin patrón en la ficha, deduce la huella (nunca un hueco vacío).
    var muscleGroup: String? = nil
    /// Clip de técnica: la miniatura se mueve en bucle sobre la foto (como `ExerciseThumb` en la web).
    var video: String? = nil
    var width: CGFloat = 48
    var height: CGFloat = 48
    /// `false` (por defecto) deja la miniatura quieta: son listas/tarjetas, no el foco de la pantalla.
    var moves: Bool = false
    /// Miniatura redonda (como las figuras circulares de Symmetry): el radio es la mitad del lado.
    var circular: Bool = false
    @ObservedObject private var light = LightMedia.shared
    @Environment(\.colorScheme) private var scheme
    /// La miniatura de su apariencia (modo claro u oscuro) si la tiene; si no, la de la biblioteca.
    private var shown: String? { name.isEmpty ? url : light.pick(name, fallback: url, scheme: scheme, hero: false) }
    var body: some View {
        ExerciseLoopView(url: LoopRules.clip(video, image: shown), paused: !moves) {
            // Igual que `ExerciseThumb` en la web: la foto del ejercicio (192 px, la misma petición en
            // toda la app) y, sin foto, la silueta con su músculo. Mientras carga, el fondo.
            if let url = shown, let u = URL(string: url) {
                CachedAsyncImage(url: u, maxSide: MediaSizing.thumbSide(max(width, height))) { $0.resizable().aspectRatio(contentMode: ExerciseArtwork.isArtwork(shown) ? .fit : .fill) } placeholder: { tile }
                    .id(u)  // al cambiar de modo claro/oscuro cambia la URL: se vuelve a cargar
            } else {
                fallback
            }
        }
        // En círculo, la figura entera y centrada (nunca cortada por el borde).
        .padding(circular && (shown == nil || ExerciseArtwork.isArtwork(shown)) ? min(width, height) * 0.12 : 0)
        .frame(width: width, height: height)
        .background(tile)
        .clipShape(RoundedRectangle(cornerRadius: circular ? min(width, height) / 2 : Radius.chip, style: .continuous))
        .accessibilityHidden(true)
        .task { await light.load() }  // por si la carga al abrir la app llegó antes que la sesión
    }

    /// Con foto de su apariencia, el hueco es del mismo color que su fondo (blanco en claro, negro en
    /// oscuro): la foto se funde y parece sin fondo. Sin ella, el gris de siempre.
    private var tile: Color {
        guard !name.isEmpty, light.hasThemed(name, scheme: scheme) || light.hasPlain(name) else { return Palette.secondary }
        return LightMedia.resolved(scheme) == .light ? .white : .black
    }

    private var fallback: some View {
        ZStack {
            Palette.secondary
            ExerciseSilhouette(muscleGroup: muscleGroup).padding(.vertical, min(width, height) * 0.1)
        }
    }
}

/// Filas en un grupo sin borde (como «Comidas de hoy»): miniatura, nombre, músculo y equipo, y chevron.
private struct ExerciseRows: View {
    let items: [LibraryExercise]
    let favorites: Set<String>
    let onOpen: (LibraryExercise) -> Void
    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, e in
                Button { onOpen(e) } label: {
                    HStack(spacing: 12) {
                        ExerciseThumbView(url: e.image, name: e.name, pattern: e.pattern, stimulus: e.stimulus, load: e.load, muscleGroup: e.groups.first, video: e.video,
                                          width: 52, height: 52, circular: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name).font(.apHeadline).lineLimit(1)
                            Text(e.subtitle).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if favorites.contains(e.id) {
                            Image(systemName: "heart.fill").font(.footnote).foregroundStyle(Palette.gold).accessibilityLabel("Favorito")
                        }
                        DisclosureChevron()
                            .foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true)
                    }
                    .padding(.vertical, 8).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Sin líneas entre filas: el aire separa (como Symmetry).
                .padding(.vertical, index == 0 ? 0 : 2)
            }
        }
        .padding(.horizontal, 16)
        .surface(Radius.card)
    }
}

/// Ficha (`ExerciseDetail` en la web): el héroe (clip en bucle, foto o la silueta con su músculo), el nombre
/// grande con sus datos clave, las secciones en Title 3 con aire entre ellas y, al final, la acción
/// (favoritos) y la autoría.
struct ExerciseDetailView: View {
    let exercise: LibraryExercise
    @ObservedObject var model: ExerciseLibraryModel
    let userId: UUID?
    let onOpen: (LibraryExercise) -> Void
    @State private var variantIds: [String] = []

    private var all: [LibraryExercise] { model.items ?? [] }
    private var variants: [LibraryExercise] { variantIds.compactMap { id in all.first { $0.id == id } } }
    private var alternatives: [LibraryExercise] {
        ExerciseLibraryCatalog.similar(exercise, all).filter { a in !variantIds.contains(a.id) }
    }
    private var chips: [String] {
        [exercise.primaryMuscles.first ?? exercise.groups.first, exercise.equipment.first,
         exercise.level.flatMap { ExerciseLibraryCatalog.levels[$0] }].compactMap { $0 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                // Nombre grande (Title 1 que crece con el tamaño de letra) y sus datos clave.
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.name).font(.heading(36, relativeTo: .title))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !exercise.altNames.isEmpty {
                        Text(exercise.altNames.joined(separator: " · ")).font(.apSubhead).foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
                // Datos clave como antetítulo (rediseño 12-2026): músculo · material · nivel, sin chips.
                if !chips.isEmpty {
                    Text(chips.joined(separator: " · ")).eyebrow()
                }
                sections.padding(.top, 16)
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 32)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .screenBackground()
        .navigationTitle(exercise.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        // El nombre ya va grande en la ficha: la barra no lo repite (el título sigue para «‹ Atrás» y VoiceOver).
        .toolbar { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) } }
        #endif
        .task(id: exercise.id) { variantIds = await model.variants(of: exercise.id) }
    }

    /// Héroe ~1.25 (ratio 5:4): el mismo que la técnica desde Entrenar (`ExerciseHeroMedia`).
    private var hero: some View {
        ExerciseHeroMedia(name: exercise.name, image: exercise.image, video: exercise.video, muscleGroup: exercise.groups.first)
            .id(exercise.id)
    }

    /// Pasos con su número en un círculo dorado tenue; el resto, con un punto dorado (como la web).
    private func list(_ items: [String], numbered: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, t in
                HStack(alignment: .top, spacing: 12) {
                    // Rediseño 12-2026: pasos 1., 2., 3… en Big Shoulders dorado; el resto con un guion dorado.
                    if numbered {
                        Text(String(format: "%d.", i + 1)).font(.figure(size: 20)).monospacedDigit().foregroundStyle(Palette.muted)
                            .frame(width: 28, alignment: .leading)
                            .accessibilityHidden(true)
                    } else {
                        Rectangle().fill(Palette.foreground.opacity(0.3)).frame(width: 10, height: 2).padding(.top, 9).accessibilityHidden(true)
                    }
                    Text(t).font(.apSubhead).padding(.top, numbered ? 2 : 0)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var sections: some View {
        let e = exercise
        VStack(alignment: .leading, spacing: 32) {
            // Siempre hay pasos: los de la biblioteca o, si el ejercicio no trae, los de la guía (como la web).
            section("Cómo se hace") {
                let guide = ExerciseGuide.content(name: e.name, pattern: e.pattern, muscleGroup: e.groups.first)
                list(e.instructions.isEmpty ? guide.steps : e.instructions, numbered: true)
                if e.instructions.isEmpty, let d = e.description {
                    Text(d).font(.apSubhead).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !e.primaryMuscles.isEmpty || !e.groups.isEmpty {
                section("Músculos") {
                    // «Principal» y «Secundarios» como filas de dato (etiqueta pequeña y valor), como la web.
                    VStack(alignment: .leading, spacing: 0) {
                        muscleRow("Principal", (e.primaryMuscles.isEmpty ? e.groups : e.primaryMuscles).joined(separator: ", "))
                        if !e.secondaryMuscles.isEmpty {
                            Rectangle().fill(Palette.separator).frame(height: 0.5)
                            muscleRow("Secundarios", e.secondaryMuscles.joined(separator: ", "))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !e.mistakes.isEmpty { section("Errores frecuentes") { list(e.mistakes) } }
            if !e.tips.isEmpty { section("Consejos") { list(e.tips) } }
            if !e.safety.isEmpty { section("Seguridad") { list(e.safety) } }
            if !variants.isEmpty { section("Variantes") { ExerciseRows(items: variants, favorites: model.favorites, onOpen: open) } }
            if !alternatives.isEmpty { section("Alternativas") { ExerciseRows(items: alternatives, favorites: model.favorites, onOpen: open) } }
            // Acciones al final, después de leer la ficha: guardar en favoritos (solo con cuenta).
            if model.personal {
                let on = model.favorites.contains(e.id)
                Button {
                    Haptics.selection()
                    Task { await model.toggleFavorite(e.id, userId: userId) }
                } label: {
                    Label {
                        Text(on ? "Quitar de favoritos" : "Añadir a favoritos")
                    } icon: {
                        Image(systemName: on ? "heart.fill" : "heart").foregroundStyle(on ? Palette.gold : Palette.foreground)
                    }
                }
                .buttonStyle(.pillSecondary)
            }
            // Autor y licencia solo cuando la licencia lo exige (CC BY / BY-SA).
            if let credit = e.attribution {
                Group {
                    if let s = e.sourceUrl, let url = URL(string: s) {
                        Link(credit, destination: url)
                    } else {
                        Text(credit)
                    }
                }
                .font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 4)
            }
        }
    }

    private func open(_ e: LibraryExercise) {
        Haptics.tap()
        model.markViewed(e.id, userId: userId)
        onOpen(e)
    }

    private func muscleRow(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted)
            Text(value).font(.apHeadline).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            LibrarySectionTitle(title)
            content()
        }
    }
}

/// Héroe ~1.25 (ratio 5:4) de un ejercicio (ficha de la biblioteca, técnica desde Entrenar y Admin), igual que
/// `ExerciseMedia` en la web: el clip en bucle (mudo y sin controles) sobre su foto → la foto → sin
/// foto ni vídeo, la silueta con su músculo en dorado; nunca un cuadro de «próximamente» ni un hueco.
/// Con la foto fija (reducir movimiento, bajo consumo o datos reducidos), «Ver vídeo» / «Parar vídeo».
/// La huella dibujada del patrón se retiró (9964e3ea): ya no hay pestañas para cambiar foto y patrón.
struct ExerciseHeroMedia: View {
    let name: String
    /// La de la biblioteca; en modo claro manda su versión clara si existe (`LightMedia`).
    private let baseImage: String?
    @ObservedObject private var light = LightMedia.shared
    @Environment(\.colorScheme) private var scheme
    private var image: String? { light.pick(name, fallback: baseImage, scheme: scheme, hero: true) }
    let video: String?
    /// Grupo muscular: lo que se enseña, resaltado en la silueta, mientras no haya foto.
    var muscleGroup: String? = nil
    /// «Ver vídeo» con la foto fija: el clip, porque se ha pedido.
    @State private var playVideo = false
    @ObservedObject private var policy = LoopPolicy.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(name: String, image: String?, video: String?, muscleGroup: String? = nil) {
        self.name = name; self.baseImage = image; self.video = video; self.muscleGroup = muscleGroup
    }

    /// La imagen del ejercicio manda; la figura 3D propia solo rellena el hueco de un ejercicio sin
    /// imagen (como `ExerciseMedia` en la web). Versión propia de esta apariencia (fondo negro o blanco):
    /// el hueco se pinta del mismo color.
    private var themed: Bool { light.hasThemed(name, scheme: scheme) || light.hasPlain(name) }
    private var licensed: Bool { GymVisual.isLicensed(image) || themed }
    private var figureImage: String? { (image ?? "").isEmpty ? ExerciseFigure.image(name: name, muscleGroup: muscleGroup) : nil }
    private var shownImage: String? { figureImage ?? image }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)
        let videoURL = figureImage != nil ? ExerciseFigure.video(name: name, muscleGroup: muscleGroup) : LoopRules.clip(video, image: image)
        let moving = videoURL != nil && policy.allows(reduceMotion: reduceMotion)
        ZStack(alignment: .bottomLeading) {
            themed ? (LightMedia.resolved(scheme) == .light ? Color.white : Color.black) : figureImage != nil && !licensed ? Color.black : Palette.card
            ExerciseLoopView(url: videoURL, hero: true, force: playVideo) { still }
            if videoURL != nil, figureImage == nil, !licensed {
                BrandMark(size: 18).opacity(0.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(12)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            if videoURL != nil, !moving {
                // Con la foto fija, el clip solo si se pide (y se para igual).
                Button {
                    Haptics.selection()
                    playVideo.toggle()
                } label: {
                    Label(playVideo ? "Parar vídeo" : "Ver vídeo", systemImage: playVideo ? "pause.fill" : "play.fill")
                        .font(.apFootnote.weight(.semibold))
                        .foregroundStyle(Palette.foreground)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(12)
                .accessibilityLabel(playVideo ? "Parar vídeo de técnica de \(name)" : "Ver vídeo de técnica de \(name)")
            }
        }
        .aspectRatio(1.25, contentMode: .fit)
        .clipShape(shape)
        .surface(Radius.hero)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
    }

    /// Lo que hay debajo del clip (o sin él): la foto a tamaño de portada (la misma petición que el
    /// visor del entreno) o, sin foto, la silueta con su músculo. Mientras la foto llega, la tarjeta.
    @ViewBuilder private var still: some View {
        if let image = shownImage, !image.isEmpty, let url = URL(string: image) {
            CachedAsyncImage(url: url, maxSide: MediaSizing.hero) { img in
                if figureImage != nil || licensed || ExerciseArtwork.isArtwork(shownImage) {
                    img.resizable().scaledToFit().padding(licensed && !themed ? 10 : 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else { img.resizable().scaledToFill() }
            } placeholder: { themed ? Color.clear : Palette.card }  // con foto de su apariencia, sin destello gris al cargar
        } else {
            // Sin foto: el monograma en calma, nunca una silueta (rediseño 12-2026).
            BrandMark(size: 44).opacity(0.35)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
