import SwiftUI
import Charts
import Accessibility
import ImageIO
import Supabase

/// Análisis guardado de una foto de scan (`scan_history`), leído al abrir el visor. Nunca vuelve
/// a ejecutar el Scan. Mismos campos que el panel de la web.
struct PhotoScanInfo {
    enum Load { case loading, noScan, failed, loaded(PhotoScanInfo) }

    var physique: Double?
    var potential: Double?
    var bodyFat: Double?
    var headline: String?
    var summary: String?
    var bottleneck: String?
    var improvements: [ScanResult.Improvement]
    /// El resultado completo del scan: con él se rehace la tarjeta para compartir.
    var result: ScanResult? = nil

    var isEmpty: Bool { headline == nil && summary == nil && bottleneck == nil && improvements.isEmpty }

    static func load(scanId: String?) async -> Load {
        guard let scanId else { return .noScan }
        /// Un JSON viejo o raro no tumba la fila: sin resultado legible quedan las cifras de las columnas.
        struct Lossy: Decodable {
            let value: ScanResult?
            init(from decoder: Decoder) throws { value = try? ScanResult(from: decoder) }
        }
        struct Row: Decodable { let physique: Double?; let potential: Double?; let result: Lossy? }
        let rows: [Row]
        do {
            rows = try await Backend.client.from("scan_history")
                .select("physique, potential, result")
                .eq("id", value: scanId)
                .limit(1)
                .execute().value
        } catch {
            return .failed
        }
        guard let row = rows.first else { return .noScan }
        let r = row.result?.value
        func text(_ s: String?) -> String? {
            let t = s?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return t.isEmpty ? nil : t
        }
        return .loaded(PhotoScanInfo(
            physique: row.physique ?? r?.physique,
            potential: row.potential ?? r?.potential,
            bodyFat: r?.body_composition?.body_fat_pct,
            headline: text(r?.headline_diagnosis),
            summary: text(r?.summary),
            bottleneck: text(r?.bottleneck),
            improvements: Array((r?.improvements ?? []).filter { text($0.label) != nil }.prefix(4)),
            result: r))
    }
}

// MARK: - Modelo

/// Estado de la pantalla. Todo lo que se publica ya viene calculado y formateado: la vista no hace trabajo.
@MainActor
final class ProgressModel: ObservableObject {
    /// Uno para toda la app: se prepara al abrirla y Progreso sale ya pintado.
    static let shared = ProgressModel()
    /// El escáner de Hoy abre Progreso por «Cuerpo», con tus escáneres debajo.
    @Published var opensBody = false

    /// Tras pintar Hoy: lo último guardado y la silueta se leen fuera del hilo principal; la red pone los datos al día.
    func preload(userId: UUID) async {
        if Self.cache[userId] == nil {
            let shot = await Task.detached(priority: .userInitiated) {
                _ = BodyMap.zones
                return Snapshots.load(Snapshot.self, Self.cacheKey(userId))
            }.value
            if let shot, Self.cache[userId] == nil {
                HabitProgress.ready[userId.uuidString.lowercased()] = await Task.detached(priority: .userInitiated) { HabitProgress.build(history: shot.history) }.value
                if Self.cache[userId] == nil { Self.store(shot, for: userId) }
            }
        }
        await load(userId: userId)
    }

    struct Weight: Codable { let date: Date; let kg: Double }

    struct Record: Codable {
        let name: String; let weight: Double; let reps: Int; let e1rm: Double
        /// Fecha y cifras ya formateadas al cargar: la lista de récords no formatea al redibujar.
        let dateText: String
        let weightText: String
        let e1rmText: String
        let image: String?
        /// Día del récord («yyyy-MM-dd») para «Nuevos este mes» y «Último récord».
        var day: String = ""
        var shortDateText: String = ""
    }

    struct Photo: Identifiable, Hashable, Codable {
        let id: String; let url: URL?; let takenAt: String
        let date: Date?
        /// Ángulo de la foto (`front`/`back`), deducido de `note` como en la web.
        let angle: String?
        /// Mes y día ya formateados: formatear dentro del `body` cuesta caro al hacer scroll.
        let month: String
        let shortDate: String
        /// «1 de noviembre de 2026»: cabecera del panel de información del visor.
        let longDate: String
        /// Scan que guardó la foto (`scan_history`); `nil` en las fotos subidas a mano.
        let scanId: String?
    }

    /// Fotos agrupadas por mes, en el mismo orden en que llegan del servidor (más recientes primero).
    struct PhotoGroup: Identifiable, Codable {
        let month: String
        var photos: [Photo]
        var id: String { month }
    }

    /// Todo lo que pinta la pantalla, ya calculado. Un único `@Published` → un solo redibujado por fase
    /// (antes cada propiedad publicaba por su cuenta y la vista se rehacía varias veces por carga).
    struct Snapshot: Codable {
        var history: [String: [ExerciseEntry]] = [:]
        /// Nombres del menú «Por ejercicio» ordenados fuera del hilo principal.
        var exerciseNames: [String] = []
        var exerciseImages: [String: String] = [:]
        var records: [Record] = []
        var bestRecord: Record?
        var weights: [Weight] = []

        /// Cifras de constancia (kg, entrenos, racha, semanas): se calcula del historial sin red extra.
        var overview: TrainingOverview = TrainingOverview()

        var photos: [Photo] = []
        var photoGroups: [PhotoGroup] = []
        /// Fotos de un mismo ángulo para el «antes/después» (más recientes primero). Como en la web,
        /// no se compara una foto de frente con una de espalda: eso no dice nada del progreso.
        var comparison: [Photo] = []

        /// Marca de tiempo de cada fase: `nil` = todavía no cargada (se muestra esqueleto).
        var detailsAt: Date?
        var photosAt: Date?
        /// Fallo de red de cada fase. Sin esto, un `try?` convertía «sin conexión» en «0 kg» o en
        /// un esqueleto que no terminaba nunca; ahora se distingue error de vacío donde importa.
        var detailsError: String?
        var recordsError: String?
        var photosError: String?
    }

    @Published private(set) var snapshot = Snapshot()

    // MARK: Accesos de solo lectura que usa la vista

    var history: [String: [ExerciseEntry]] { snapshot.history }
    var exerciseNames: [String] { snapshot.exerciseNames }
    var exerciseImages: [String: String] { snapshot.exerciseImages }
    var records: [Record] { snapshot.records }
    var bestRecord: Record? { snapshot.bestRecord }
    var weights: [Weight] { snapshot.weights }
    var overview: TrainingOverview { snapshot.overview }
    var photos: [Photo] { snapshot.photos }
    var photoGroups: [PhotoGroup] { snapshot.photoGroups }
    var comparison: [Photo] { snapshot.comparison }

    var detailsError: String? { snapshot.detailsError }
    var recordsError: String? { snapshot.recordsError }
    var photosError: String? { snapshot.photosError }

    /// Fases ya disponibles en pantalla (para elegir entre esqueleto y contenido).
    var detailsLoaded: Bool { snapshot.detailsAt != nil }
    var recordsLoaded: Bool { snapshot.detailsAt != nil }
    var photosLoaded: Bool { snapshot.photosAt != nil }

    // MARK: Estado interno

    private var currentUserId: UUID?
    /// Se incrementa al cambiar de cuenta: una carga antigua no puede publicar encima de la nueva.
    private var generation = 0
    private var loadTask: Task<Void, Never>?
    private var photosFetching = false

    /// Caché en memoria compartida entre visitas. `ProgressScreen` se recrea al cambiar de pestaña,
    /// así que la caché vive en el tipo y no en la instancia del modelo.
    private static var cache: [UUID: Snapshot] = [:]
    private static var cacheOrder: [UUID] = []
    private static let cacheLimit = 3
    /// Índice ligero de la biblioteca (id, nombre, alias y foto) compartido entre visitas: la
    /// identidad de un ejercicio no cambia de pantalla a pantalla y se relee como mucho cada minuto.
    private static var identityCache: [ProgressCompute.IdentityRow]?
    private static var identityAt: Date?
    private static let identityTTL: TimeInterval = 60

    // MARK: Carga

    /// Carga inicial o al volver a la pestaña. Con caché pinta al instante; el refresco va aparte.
    func load(userId: UUID?, force: Bool = false) async {
        guard let userId else {
            apply { shot in
                shot.detailsError = "Inicia sesión para ver tu progreso."
                shot.recordsError = "Inicia sesión para ver tu progreso."
                shot.photosError = "Inicia sesión para ver tu progreso."
            }
            return
        }
        prepare(userId: userId)
        let gen = generation

        if force {
            // Pull-to-refresh / «Actualizar»: se espera para que el indicador dure lo que la descarga.
            loadTask?.cancel()
            loadTask = nil
            await refresh(userId: userId, gen: gen)
            return
        }

        // Datos recién traídos: volver a la pestaña no vuelve a pedir red.
        if let at = snapshot.detailsAt, Date().timeIntervalSince(at) < 20 { return }
        // Con datos en pantalla el refresco no bloquea la vista ni muestra esqueletos.
        // Si hay un loadTask vivo pero los datos no llegaron todavía, se cancela y relanza:
        // puede que esa tarea quedara colgada por un isStale que no limpió loadTask.
        if snapshot.detailsAt == nil {
            loadTask?.cancel()
            loadTask = nil
        }
        startBackgroundRefresh(userId: userId, gen: gen)
        // «Físico» se prepara en segundo plano (filas, firmas y primeras miniaturas): cambiar a esa
        // pestaña no dispara ninguna carga.
        // También si las firmas guardadas tienen más de 45 min (caducan): se vuelven a pedir.
        if snapshot.photosAt.map({ Date().timeIntervalSince($0) > 45 * 60 }) ?? true { startPhotoPrefetch(userId: userId) }
    }

    /// Fotos de progreso: filas + una URL firmada por foto. Se precargan en segundo plano al cargar
    /// la pantalla (y de nuevo al abrir «Físico» si la precarga falló), para que el cambio de pestaña
    /// no dispare ninguna carga.
    func loadPhotos(userId: UUID?, force: Bool = false) async {
        guard let userId else {
            apply { $0.photosError = "Inicia sesión para ver tus fotos de progreso." }
            return
        }
        prepare(userId: userId)
        let gen = generation

        // Las URL firmadas caducan a la hora: se renuevan como mucho cada 45 min.
        if !force, let at = snapshot.photosAt, Date().timeIntervalSince(at) < 45 * 60 { return }
        if photosFetching { return }
        photosFetching = true
        defer { photosFetching = false }
        // Al reintentar se vuelve al esqueleto para que el botón responda.
        if snapshot.photosError != nil { apply { $0.photosError = nil } }

        guard let rows = await Self.photoRows(userId: userId) else {
            guard !isStale(gen) else { return }
            // Sin conexión: se avisa en «Físico» en vez de dejar el esqueleto para siempre.
            if snapshot.photosAt == nil { apply { $0.photosError = Self.offlineMessage } }
            return
        }
        // El bucket es privado: se firman las rutas y también las URLs antiguas de ese bucket
        // (antes se guardaban URLs públicas que no abren; la web ya las firmaba).
        let paths = Array(Set(rows.compactMap { ProgressCompute.storagePath($0.photo_url) }))
        let signed = await Self.signedURLs(paths: paths)
        guard !isStale(gen) else { return }
        let built = await Task.detached(priority: .utility) {
            ProgressCompute.photos(rows: rows, signed: signed)
        }.value
        guard !isStale(gen) else { return }

        apply { shot in
            shot.photos = built.photos
            shot.photoGroups = built.groups
            shot.comparison = built.comparison
            shot.photosAt = Date()
            shot.photosError = nil
        }
        persist(userId)
        // Las miniaturas de la primera pantalla de la rejilla ya quedan en memoria.
        prefetchPhotoThumbnails(built.photos, first: [built.comparison.last, built.comparison.first].compactMap { $0 })
    }

    /// Precarga de «Físico» en segundo plano (no bloquea ni dispara cargas al cambiar de pestaña).
    private func startPhotoPrefetch(userId: UUID) {
        guard !photosFetching else { return }
        Task { await loadPhotos(userId: userId) }
    }

    /// Miniaturas de las fotos que caben en la primera pantalla (rejilla de 3 columnas).
    /// Antes y Ahora van primero (la foto más antigua no está entre las primeras de la rejilla, y
    /// antes salía gris unos segundos); todas se piden a la vez, no una detrás de otra.
    private func prefetchPhotoThumbnails(_ photos: [Photo], first: [Photo] = []) {
        var seen = Set<URL>()
        let urls = (first + Array(photos.prefix(9))).compactMap(\.url).filter { seen.insert($0).inserted }
        guard !urls.isEmpty else { return }
        Task {
            await withTaskGroup(of: Void.self) { group in
                for url in urls { group.addTask { _ = await ThumbnailCache.shared.load(url, maxSide: photoThumbSide) } }
            }
        }
    }

    /// Cambio de cuenta: se descarta lo anterior, se cancela lo que estuviera en vuelo y se
    /// restaura la caché del usuario nuevo (si existe).
    private func prepare(userId: UUID) {
        guard currentUserId != userId else { return }
        currentUserId = userId
        generation &+= 1
        loadTask?.cancel()
        loadTask = nil
        photosFetching = false
        // Memoria → disco → vacío. Así Progreso también abre sin conexión con lo último que se
        // descargó (antes solo vivía en memoria y sin red se quedaba en el aviso de error).
        snapshot = Self.cache[userId] ?? Snapshots.load(Snapshot.self, Self.cacheKey(userId)) ?? Snapshot()
    }

    /// Copia de la pantalla para abrir sin red. Se guarda tras cada fase y no bloquea la UI.
    private nonisolated static func cacheKey(_ id: UUID) -> String { "progress|\(id.uuidString.lowercased())" }

    private func persist(_ userId: UUID) {
        let shot = snapshot
        Task.detached(priority: .utility) {
            Snapshots.save(shot, Self.cacheKey(userId))
        }
    }

    private func startBackgroundRefresh(userId: UUID, gen: Int) {
        guard loadTask == nil || loadTask?.isCancelled == true else { return }
        loadTask = Task { [weak self] in
            guard let self else { return }
            await self.refresh(userId: userId, gen: gen)
            self.loadTask = nil   // siempre, aunque isStale cortó la carga
        }
    }

    private func isStale(_ gen: Int) -> Bool { gen != generation || Task.isCancelled }

    // MARK: Fases de carga

    private func refresh(userId: UUID, gen: Int) async {
        // Al reintentar se vuelve al esqueleto: el error deja de mostrarse en cuanto hay petición.
        if snapshot.detailsError != nil || snapshot.recordsError != nil {
            apply { shot in
                shot.detailsError = nil
                shot.recordsError = nil
            }
        }

        // «Por ejercicio», Récords y la identidad de la biblioteca: independientes, en paralelo.
        async let allFetch = Self.allLogs(userId: userId)
        async let recordsFetch = Self.recordRows(userId: userId)
        async let identityFetch = Self.identityRows()
        let (allLogs, recordRows, identityRows) = await (allFetch, recordsFetch, identityFetch)
        guard !isStale(gen) else { return }

        // Si falló la red, «Por ejercicio» y «Récords» se quedaban en esqueleto para siempre.
        guard let allLogs, let recordRows else {
            if snapshot.detailsAt == nil {
                apply { shot in
                    shot.detailsError = Self.offlineMessage
                    shot.recordsError = Self.offlineMessage
                }
            }
            return
        }

        // Índice e historial se preparan fuera del hilo principal: la vista solo recibe lo ya listo.
        let (index, detail, habit) = await Task.detached(priority: .userInitiated) {
            let index = ProgressCompute.identityIndex(identityRows ?? [])
            let detail = ProgressCompute.detail(allLogs: allLogs, recordRows: recordRows, weightRows: [], index: index)
            return (index, detail, HabitProgress.build(history: detail.history))
        }.value
        guard !isStale(gen) else { return }

        // La foto sale de la misma ficha que el nombre: renombrar no le quita la imagen al ejercicio.
        let imageNames = Set(detail.historyNames).union(detail.recordNames)
        var images = ProgressCompute.images(index, names: imageNames)
        // La última foto conocida se conserva: si un ejercicio con historial se borra de la biblioteca o
        // no hay conexión, su miniatura sigue (el archivo ya está en la caché de imágenes del disco).
        images = snapshot.exerciseImages.filter { imageNames.contains($0.key) }.merging(images) { _, new in new }

        let records = await Task.detached(priority: .userInitiated) {
            ProgressCompute.records(rows: recordRows, images: images, index: index, history: detail.history)
        }.value
        guard !isStale(gen) else { return }
        HabitProgress.ready[userId.uuidString.lowercased()] = habit

        apply { shot in
            shot.history = detail.history
            shot.exerciseNames = detail.exerciseNames
            shot.exerciseImages = images
            shot.records = records
            shot.bestRecord = records.max { $0.e1rm < $1.e1rm }
            shot.overview = ProgressCompute.trainingOverview(history: detail.history)
            shot.detailsAt = Date()
            shot.detailsError = nil
            shot.recordsError = nil
        }
        // Persiste la racha para que HomeView y WorkoutSummaryView la lean sin esperar a Progreso.
        if let uid = currentUserId?.uuidString.lowercased() {
            StreakStore.save(snapshot.overview.streakWeeks, userId: uid)
        }
        persist(userId)
        // El primer peso (el del cuestionario) queda apuntado, sin que Progreso lo espere.
        Task.detached(priority: .background) { _ = await Self.weightRows(userId: userId) }

        // Con «Por ejercicio» y Récords ya publicados se prepara «Físico» en segundo plano.
        // También si las firmas guardadas tienen más de 45 min (caducan): se vuelven a pedir.
        if snapshot.photosAt.map({ Date().timeIntervalSince($0) > 45 * 60 }) ?? true { startPhotoPrefetch(userId: userId) }
    }

    // MARK: Publicación y caché

    /// Fotos nuevas (p. ej. después de un scan): se descarta la marca de la caché estática para que
    /// la próxima vista de «Físico» vuelva a pedirlas en vez de esperar 45 minutos.
    static func invalidatePhotoCache(userId: UUID) {
        guard var shot = cache[userId] else { return }
        shot.photosAt = nil
        shot.photosError = nil
        cache[userId] = shot
    }

    /// Un scan nuevo hecho dentro de esta misma pantalla: «Físico» se refresca solo.
    func invalidatePhotos() {
        apply { shot in
            shot.photosAt = nil
            shot.photosError = nil
        }
        if let userId = currentUserId { Task { await loadPhotos(userId: userId, force: true) } }
    }

    /// Aplica un cambio sobre la instantánea actual y la publica una sola vez.
    private func apply(_ change: (inout Snapshot) -> Void) {
        var shot = snapshot
        change(&shot)
        snapshot = shot
        Self.store(shot, for: currentUserId)
    }

    private static func store(_ snapshot: Snapshot, for userId: UUID?) {
        guard let userId else { return }
        cache[userId] = snapshot
        cacheOrder.removeAll { $0 == userId }
        cacheOrder.append(userId)
        while cacheOrder.count > cacheLimit {
            cache.removeValue(forKey: cacheOrder.removeFirst())
        }
    }

    // MARK: Consultas (red y decodificación fuera del hilo principal)

    /// Texto común de error de red. Las consultas devuelven `nil` al fallar (no `[]`): así la pantalla
    /// puede distinguir «sin conexión» de «de verdad no hay datos».
    static let offlineMessage = "Revisa tu conexión y vuelve a intentarlo. Tus datos siguen guardados."

    nonisolated static func allLogs(userId: UUID) async -> [ProgressCompute.AllLog]? {
        let rows: [ProgressCompute.AllLog]? = try? await Backend.client.from("workout_logs")
            .select("exercise_name, sets_completed, logged_at")
            .eq("user_id", value: userId)
            .order("logged_at", ascending: true)
            .limit(2000).execute().value
        return rows
    }

    private nonisolated static func recordRows(userId: UUID) async -> [ProgressCompute.RecordRow]? {
        let rows: [ProgressCompute.RecordRow]? = try? await Backend.client.from("personal_records")
            .select("exercise_name, weight, reps, estimated_1rm, achieved_at")
            .eq("user_id", value: userId)
            .order("estimated_1rm", ascending: false)
            .limit(50).execute().value
        return rows
    }

    private nonisolated static func weightRows(userId: UUID) async -> [ProgressCompute.WeightRow]? {
        let rows: [ProgressCompute.WeightRow]? = try? await Backend.client.from("weight_logs")
            .select("weight, logged_at")
            .eq("user_id", value: userId)
            .order("logged_at", ascending: true)
            .limit(120).execute().value
        // Sin registros pero con el peso del cuestionario (o de Ajustes): se apunta como primer registro,
        // así Progreso no vuelve a pedir un peso que ya diste.
        if let rows, rows.isEmpty {
            struct Onb: Decodable { let weight: Double? }
            let onb: Onb? = try? await Backend.client.from("onboarding").select("weight").eq("user_id", value: userId).single().execute().value
            if let kg = onb?.weight, (20...300).contains(kg), await WeightLog.save(userId: userId, kg: kg) {
                return try? await Backend.client.from("weight_logs").select("weight, logged_at").eq("user_id", value: userId)
                    .order("logged_at", ascending: true).limit(120).execute().value
            }
        }
        return rows
    }

    /// Identidad de la biblioteca: lo último bueno se reutiliza un minuto y, sin red, se queda lo conocido.
    private static func identityRows() async -> [ProgressCompute.IdentityRow]? {
        if let identityCache, let identityAt, Date().timeIntervalSince(identityAt) < identityTTL { return identityCache }
        let rows = await fetchIdentityRows()
        if let rows { identityCache = rows; identityAt = Date() }
        return rows ?? identityCache
    }

    /// Toda la biblioteca en su forma mínima, por páginas (PostgREST corta en 1.000).
    private nonisolated static func fetchIdentityRows() async -> [ProgressCompute.IdentityRow]? {
        try? await Backend.allRows { from, to in
            try await Backend.client.from("exercises")
                .select("id, name, alt_names, image_url")
                .order("name").order("id")
                .range(from: from, to: to).execute().value
        }
    }

    private nonisolated static func photoRows(userId: UUID) async -> [ProgressCompute.PhotoRow]? {
        let rows: [ProgressCompute.PhotoRow]? = try? await Backend.client.from("progress_photos")
            .select("id, photo_url, taken_at, created_at, note, scan_history_id")
            .eq("user_id", value: userId)
            .order("taken_at", ascending: false)
            .order("created_at", ascending: false)
            .execute().value
        return rows
    }

    /// Firma las rutas de las fotos con concurrencia limitada (6 a la vez): en serie eran
    /// una ida y vuelta al servidor por cada foto.
    private nonisolated static func signedURLs(paths: [String]) async -> [String: URL] {
        guard !paths.isEmpty else { return [:] }
        let limit = 6
        var result: [String: URL] = [:]
        result.reserveCapacity(paths.count)
        await withTaskGroup(of: (String, URL?).self) { group in
            var pending = paths.makeIterator()
            for _ in 0..<min(limit, paths.count) {
                guard let path = pending.next() else { break }
                group.addTask { (path, await signedURL(path: path)) }
            }
            while let (path, url) = await group.next() {
                if let url { result[path] = url }
                if let path = pending.next() { group.addTask { (path, await signedURL(path: path)) } }
            }
        }
        return result
    }

    /// La foto con la que se hizo un escáner, firmada.
    nonisolated static func scanPhoto(_ scanId: String, userId: UUID) async -> URL? {
        guard let row = await photoRows(userId: userId)?.last(where: { $0.scan_history_id?.lowercased() == scanId.lowercased() }), let path = ProgressCompute.storagePath(row.photo_url) else { return nil }
        return await signedURL(path: path)
    }
    private nonisolated static func signedURL(path: String) async -> URL? {
        // 6 h: muy por encima de los 45 min tras los que se vuelven a firmar.
        try? await Backend.client.storage.from("progress-photos").createSignedURL(path: path, expiresIn: 6 * 3600)
    }
}

// MARK: - Cálculos puros (fuera del MainActor)

/// Nada de este enum toca estado observable: se ejecuta con `Task.detached` y devuelve
/// estructuras ya listas para pintar (incluidos los textos con fecha formateada).
enum ProgressCompute {
    /// Ruta dentro de `progress-photos` de lo que guarda `photo_url`: la propia ruta, o la URL
    /// (pública o firmada) de ese bucket. Cualquier otra URL externa → nil (se usa tal cual).
    static func storagePath(_ value: String) -> String? {
        guard value.hasPrefix("http") else { return value.isEmpty ? nil : value }
        guard let r = value.range(of: "/progress-photos/") else { return nil }
        let path = String(value[r.upperBound...]).components(separatedBy: "?")[0]
        return path.removingPercentEncoding ?? path
    }

    // Formateadores compartidos: crear `DateFormatter` por elemento (o por semana) era una de las
    // causas de la lentitud. Son inmutables y se reutilizan en todas las cargas.
    static let ymd: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let dayMonthStyle: Date.FormatStyle = .dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_ES"))
    static let recordDateStyle: Date.FormatStyle = .dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es_ES"))
    static let monthYearStyle: Date.FormatStyle = .dateTime.month(.wide).year().locale(Locale(identifier: "es_ES"))
    static let longDateStyle: Date.FormatStyle = .dateTime.day().month(.wide).year().locale(Locale(identifier: "es_ES"))

    // MARK: Filas de Supabase

    /// Las series se decodifican de forma tolerante: una fila con forma rara no invalida todo el lote.
    struct AllLog: Decodable {
        let exercise_name: String
        /// Id de la biblioteca cuando la fila lo guarda: resuelve el nombre actual tras un renombre.
        let exercise_id: String?
        let sets_completed: [SetLog]?
        let logged_at: String
        enum CodingKeys: String, CodingKey { case exercise_name, exercise_id, sets_completed, logged_at }
        init(exercise_name: String, sets_completed: [SetLog], logged_at: String) {
            self.exercise_name = exercise_name; exercise_id = nil; self.sets_completed = sets_completed; self.logged_at = logged_at
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            exercise_name = try c.decode(String.self, forKey: .exercise_name)
            exercise_id = try c.decodeIfPresent(String.self, forKey: .exercise_id)
            logged_at = try c.decode(String.self, forKey: .logged_at)
            sets_completed = try? c.decode([SetLog].self, forKey: .sets_completed)
        }
    }

    struct RecordRow: Decodable {
        let exercise_name: String
        /// Id de la biblioteca cuando la fila lo guarda: resuelve el nombre actual tras un renombre.
        let exercise_id: String?
        let weight: Double?
        let reps: Int?
        let estimated_1rm: Double?
        let achieved_at: String?
    }

    /// Fila ligera de la biblioteca para reconocer un ejercicio por id, nombre o alias.
    struct IdentityRow: Decodable {
        let id: String
        let name: String
        let alt_names: [String]?
        let image_url: String?
    }

    struct WeightRow: Decodable { let weight: Double?; let logged_at: String? }

    struct PhotoRow: Decodable {
        let id: String
        let photo_url: String
        let taken_at: String?
        let created_at: String
        /// «Scan · frente» / «Scan · espalda»: de aquí sale el ángulo de la foto.
        let note: String?
        let scan_history_id: String?
    }

    // MARK: Identidad del ejercicio

    /// La biblioteca es la fuente de verdad y lo que guardan los registros (`workout_logs`,
    /// `personal_records`) es una copia que puede envejecer. Mismas reglas que
    /// `exerciseIdentity.ts` en la web: primero por id y, si no, por nombre normalizado o alias
    /// (`alt_names`, donde un renombre deja el anterior).
    struct ExerciseIdentity: Hashable {
        let id: String
        let name: String
        let altNames: [String]
        let image: String?
    }

    struct ExerciseIndex {
        var byId: [String: ExerciseIdentity] = [:]
        var byKey: [String: ExerciseIdentity] = [:]
        var all: [ExerciseIdentity] = []

        init(entries: [ExerciseIdentity] = []) {
            all = entries
            for entry in entries where !entry.id.isEmpty && !entry.name.isEmpty { byId[entry.id] = entry }
            // Dos pasadas: el nombre propio de una ficha manda sobre el alias de otra.
            for entry in entries {
                let key = ExerciseLibraryCatalog.nameKey(entry.name)
                if !key.isEmpty && byKey[key] == nil { byKey[key] = entry }
            }
            for entry in entries {
                for alt in entry.altNames {
                    let key = ExerciseLibraryCatalog.nameKey(alt)
                    if !key.isEmpty && byKey[key] == nil { byKey[key] = entry }
                }
            }
        }

        /// Ficha actual del ejercicio o nil si no está en la biblioteca (borrado, red…).
        func entry(id: String?, name: String) -> ExerciseIdentity? {
            if let id, !id.isEmpty, let hit = byId[id] { return hit }
            let key = ExerciseLibraryCatalog.nameKey(name)
            return key.isEmpty ? nil : byKey[key]
        }

        /// Nombre actual: el de la biblioteca si se reconoce; si no, el guardado (nunca se pierde).
        func currentName(id: String?, name: String) -> String { entry(id: id, name: name)?.name ?? name }

        /// Clave estable para agrupar: el id de la biblioteca o, sin ficha, el nombre normalizado.
        func groupKey(id: String?, name: String) -> String {
            if let hit = entry(id: id, name: name) { return "id:\(hit.id)" }
            return "name:\(ExerciseLibraryCatalog.nameKey(name))"
        }
    }

    static func identityIndex(_ rows: [IdentityRow]) -> ExerciseIndex {
        ExerciseIndex(entries: rows.map {
            ExerciseIdentity(id: $0.id, name: $0.name, altNames: $0.alt_names ?? [], image: $0.image_url)
        })
    }

    /// Foto de cada ficha reconocida, solo para los nombres que se van a pintar.
    static func images(_ index: ExerciseIndex, names: Set<String>) -> [String: String] {
        var out: [String: String] = [:]
        for entry in index.all where names.contains(entry.name) {
            if let image = entry.image, out[entry.name] == nil { out[entry.name] = image }
        }
        return out
    }

    // MARK: Resultados

    struct Detail {
        var history: [String: [ExerciseEntry]] = [:]
        var exerciseNames: [String] = []
        var historyNames: [String] = []
        var recordNames: [String] = []
        var weights: [ProgressModel.Weight] = []
    }

    struct Photos {
        var photos: [ProgressModel.Photo] = []
        var groups: [ProgressModel.PhotoGroup] = []
        var comparison: [ProgressModel.Photo] = []
    }

    // MARK: Utilidades

    /// Volumen de un registro: solo series hechas, sin calentamiento (como `volume` de la web).
    static func volume(_ sets: [SetLog]?) -> Double {
        var total = 0.0
        for s in sets ?? [] where s.done && s.isWarmup != true {
            let load = Double(s.weight.replacingOccurrences(of: ",", with: ".")) ?? 0
            // Un peso ilegible o no finito no debe envenenar la suma (o romper el `Int(...)` de
            // «kg levantados»): se ignora la serie.
            guard load.isFinite, load > 0, s.reps > 0 else { continue }
            total += Double(s.reps) * load
        }
        return total.isFinite ? total : 0
    }

    /// «6 oct» (sin puntos), el mismo texto de semana y de sesión que antes.
    static func dayLabel(_ date: Date) -> String {
        dayMonthStyle.format(date).replacingOccurrences(of: ".", with: "")
    }

    /// «28 oct», para la cifra «Último récord».
    static func recordShortDate(_ raw: String) -> String {
        guard !raw.isEmpty, let date = ymd.date(from: String(raw.prefix(10))) else { return "" }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_ES")))
    }

    static func recordDate(_ raw: String) -> String {
        guard !raw.isEmpty, let date = ymd.date(from: String(raw.prefix(10))) else { return "" }
        return recordDateStyle.format(date)
    }

    // MARK: Historial, récords y peso

    static func detail(allLogs: [AllLog], recordRows: [RecordRow], weightRows: [WeightRow], index: ExerciseIndex = ExerciseIndex()) -> Detail {
        var result = Detail()

        // Historial por ejercicio como `buildExerciseHistory` de la web: una entrada por día.
        // El nombre se resuelve contra la biblioteca: un renombre no parte el ejercicio en dos.
        var byDay: [String: [String: ExerciseEntry]] = [:]
        for log in allLogs {
            let dayKey = String(log.logged_at.prefix(10))
            guard let date = ymd.date(from: dayKey) else { continue }
            let sets = (log.sets_completed ?? []).filter { $0.done && $0.isWarmup != true && $0.reps > 0 }
            guard !sets.isEmpty else { continue }
            let name = index.currentName(id: log.exercise_id, name: log.exercise_name)
            let weighted = sets.compactMap { set -> (Double, Int)? in
                guard let kg = Double(set.weight.replacingOccurrences(of: ",", with: ".")), kg.isFinite, kg > 0 else { return nil }
                return (kg, set.reps)
            }
            let bestSet = weighted.max { $0.0 * (1 + Double($0.1) / 30) < $1.0 * (1 + Double($1.1) / 30) }
            let e1rm = bestSet.map { (($0.0 * (1 + Double($0.1) / 30)) * 10).rounded() / 10 }
            var entry = byDay[name]?[dayKey]
                ?? ExerciseEntry(date: date, label: dayLabel(date), volumeKg: 0, reps: 0, loadedSets: 0, best1Rm: nil)
            entry.volumeKg += weighted.reduce(0) { $0 + $1.0 * Double($1.1) }
            entry.reps += sets.reduce(0) { $0 + $1.reps }
            entry.loadedSets += weighted.count
            entry.topReps = max(entry.topReps ?? 0, sets.map(\.reps).max() ?? 0)
            entry.topKg = max(entry.topKg ?? 0, weighted.map(\.0).max() ?? 0)
            if let value = e1rm, let bestSet, value > (entry.best1Rm ?? 0) {
                entry.best1Rm = value
                entry.bestKg = bestSet.0
                entry.bestReps = bestSet.1
            }
            byDay[name, default: [:]][dayKey] = entry
        }
        result.history = byDay.mapValues { $0.values.sorted { $0.date < $1.date } }
        result.historyNames = Array(result.history.keys)
        // Orden del menú «Por ejercicio»: más sesiones primero y, a igualdad, por nombre.
        result.exerciseNames = result.history.keys.sorted {
            (result.history[$0]?.count ?? 0, $1) > (result.history[$1]?.count ?? 0, $0)
        }

        // Nombres de récords: el mejor de cada ejercicio (ya con su nombre actual), en el orden del servidor.
        var seen = Set<String>()
        for row in recordRows {
            guard (row.weight ?? 0) > 0 else { continue }
            let name = index.currentName(id: row.exercise_id, name: row.exercise_name)
            if seen.insert(name).inserted { result.recordNames.append(name) }
        }

        // Peso corporal: misma consulta en paralelo, sin alargar la primera fase.
        result.weights = weightRows.compactMap { row in
            guard let kg = row.weight,
                  let date = ymd.date(from: String((row.logged_at ?? "").prefix(10))) else { return nil }
            return ProgressModel.Weight(date: date, kg: kg)
        }
        return result
    }

    /// Los récords salen de tus series guardadas; la tabla solo suma los que sean mejores (historial antiguo).
    /// Así nunca faltan aunque aquella copia no se llegara a escribir.
    static func records(rows: [RecordRow], images: [String: String], index: ExerciseIndex = ExerciseIndex(), history: [String: [ExerciseEntry]] = [:]) -> [ProgressModel.Record] {
        var best = Dictionary(tableRecords(rows: rows, images: images, index: index).map { ($0.name, $0) }, uniquingKeysWith: { a, b in a.e1rm >= b.e1rm ? a : b })
        for (name, list) in history {
            guard let top = list.max(by: { ($0.best1Rm ?? 0) < ($1.best1Rm ?? 0) }), let e1rm = top.best1Rm, let kg = top.bestKg, let reps = top.bestReps,
                  e1rm > (best[name]?.e1rm ?? 0) + 0.05 else { continue }
            let day = ymd.string(from: top.date)
            best[name] = ProgressModel.Record(name: name, weight: kg, reps: reps, e1rm: e1rm, dateText: recordDate(day), weightText: Progression.kgText(kg),
                                              e1rmText: Progression.kgText(e1rm), image: images[name], day: day, shortDateText: recordShortDate(day))
        }
        return best.values.sorted { $0.e1rm != $1.e1rm ? $0.e1rm > $1.e1rm : $0.name < $1.name }
    }

    private static func tableRecords(rows: [RecordRow], images: [String: String], index: ExerciseIndex) -> [ProgressModel.Record] {
        var seen = Set<String>()
        // Una fila por ejercicio con su nombre actual: el récord viejo y el nuevo no se duplican.
        let best = rows.compactMap { row -> (RecordRow, String)? in
            let name = index.currentName(id: row.exercise_id, name: row.exercise_name)
            return seen.insert(name).inserted ? (row, name) : nil
        }
        return best.compactMap { item -> ProgressModel.Record? in
            let (row, name) = item
            guard let weight = row.weight, weight > 0 else { return nil }
            let reps = row.reps ?? 1
            guard reps > 0 else { return nil }
            let e1rm = row.estimated_1rm ?? weight * (1 + Double(reps) / 30)
            return ProgressModel.Record(
                name: name,
                weight: weight,
                reps: reps,
                e1rm: e1rm,
                dateText: recordDate(row.achieved_at ?? ""),
                weightText: Progression.kgText(weight),
                e1rmText: Progression.kgText(e1rm),
                image: images[name],
                day: String((row.achieved_at ?? "").prefix(10)),
                shortDateText: recordShortDate(row.achieved_at ?? ""))
        }
    }

    // MARK: Fase 3 · Fotos

    static func photos(rows: [PhotoRow], signed: [String: URL]) -> Photos {
        var result = Photos()
        result.photos.reserveCapacity(rows.count)
        for row in rows {
            let takenAt = row.taken_at ?? row.created_at
            let date = ymd.date(from: String(takenAt.prefix(10)))
            let url = storagePath(row.photo_url).flatMap { signed[$0] } ?? (row.photo_url.hasPrefix("http") ? URL(string: row.photo_url) : nil)
            result.photos.append(ProgressModel.Photo(
                id: row.id,
                url: url,
                takenAt: takenAt,
                date: date,
                angle: angle(row.note),
                month: date.map { monthYearStyle.format($0).progressCapitalizedFirst } ?? "",
                shortDate: date.map { dayMonthStyle.format($0).replacingOccurrences(of: ".", with: "") } ?? "",
                longDate: date.map { longDateStyle.format($0) } ?? "",
                scanId: row.scan_history_id))
        }
        // Agrupación por mes en el mismo orden de llegada (la vista ya no filtra en cada redibujado).
        var index: [String: Int] = [:]
        for photo in result.photos {
            if let position = index[photo.month] {
                result.groups[position].photos.append(photo)
            } else {
                index[photo.month] = result.groups.count
                result.groups.append(ProgressModel.PhotoGroup(month: photo.month, photos: [photo]))
            }
        }
        // «Antes/Después» con el mismo ángulo (igual que `ProgressPhotos.tsx`): con dos de frente se
        // comparan esas; si no, dos de espalda. Mezclar ángulos no muestra progreso real.
        let fronts = result.photos.filter { $0.angle == "front" }
        let backs = result.photos.filter { $0.angle == "back" }
        result.comparison = fronts.count >= 2 ? fronts : (backs.count >= 2 ? backs : [])
        return result
    }

    /// Ángulo según `note` (mismo criterio que la web: espalda/dorsal/back y frente/pecho/front).
    static func angle(_ note: String?) -> String? {
        let text = (note ?? "").lowercased()
        if text.contains("espalda") || text.contains("dorsal") || text.contains("back") { return "back" }
        if text.contains("frente") || text.contains("pecho") || text.contains("front") { return "front" }
        return nil
    }
}

// MARK: - Overview de entrenamiento (Resumen + Fuerza)

/// Cifras de constancia calculadas a partir del historial ya cargado. Sin red extra.
struct TrainingOverview: Codable {
    /// Kg levantados en las últimas 4 semanas (volumen con peso).
    var last4WeeksVolumeKg: Double = 0
    /// Total de sesiones con al menos una serie registrada.
    var totalSessions: Int = 0
    /// Semanas consecutivas hasta hoy con al menos un entreno.
    var streakWeeks: Int = 0
    /// Kg levantados esta semana ISO (lunes–hoy).
    var thisWeekVolumeKg: Double = 0
    /// Volumen por semana ISO, las últimas 8 (más antigua primero). Cada elemento: (etiqueta, kg, sesiones).
    var weeks: [(weekStart: String, label: String, volumeKg: Double, sessions: Int)] = []
    /// Días con entreno («yyyy-MM-dd»), para el calendario de Progreso.
    var sessionDates: [String] = []

    // `Codable` manual porque las tuplas no son `Codable`.
    enum CodingKeys: String, CodingKey { case last4WeeksVolumeKg, totalSessions, streakWeeks, thisWeekVolumeKg, weeks, sessionDates }
    struct WeekItem: Codable { let weekStart: String; let label: String; let volumeKg: Double; let sessions: Int }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        last4WeeksVolumeKg = try c.decode(Double.self, forKey: .last4WeeksVolumeKg)
        totalSessions      = try c.decode(Int.self,    forKey: .totalSessions)
        streakWeeks        = try c.decode(Int.self,    forKey: .streakWeeks)
        thisWeekVolumeKg   = try c.decode(Double.self, forKey: .thisWeekVolumeKg)
        weeks = (try c.decode([WeekItem].self, forKey: .weeks)).map { ($0.weekStart, $0.label, $0.volumeKg, $0.sessions) }
        sessionDates = (try? c.decodeIfPresent([String].self, forKey: .sessionDates)) ?? []
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(last4WeeksVolumeKg, forKey: .last4WeeksVolumeKg)
        try c.encode(totalSessions,      forKey: .totalSessions)
        try c.encode(streakWeeks,        forKey: .streakWeeks)
        try c.encode(thisWeekVolumeKg,   forKey: .thisWeekVolumeKg)
        try c.encode(weeks.map { WeekItem(weekStart: $0.weekStart, label: $0.label, volumeKg: $0.volumeKg, sessions: $0.sessions) }, forKey: .weeks)
        try c.encode(sessionDates, forKey: .sessionDates)
    }
}

extension ProgressCompute {
    /// Calcula el overview de constancia a partir del historial ya procesado. Puro, sin red.
    static func trainingOverview(history: [String: [ExerciseEntry]]) -> TrainingOverview {
        var result = TrainingOverview()
        guard !history.isEmpty else { return result }

        let cal = Calendar(identifier: .iso8601)
        let now = Date()

        // Todas las sesiones: una entrada por (ejercicio, día). Agrupamos por fecha de sesión.
        // Una sesión = una fecha con al menos un ejercicio registrado.
        var sessionDates = Set<String>()         // «yyyy-MM-dd» únicos
        var volumeByWeek: [String: Double] = [:] // clave: lunes de la semana ISO
        var sessionsByWeek: [String: Int] = [:]  // sesiones únicas por semana

        for entries in history.values {
            for entry in entries {
                let dayKey = ProgressCompute.ymd.string(from: entry.date)
                sessionDates.insert(dayKey)
                // Lunes de esa semana como clave de semana
                let weekStart = Self.isoMonday(of: entry.date, cal: cal)
                volumeByWeek[weekStart, default: 0] += entry.volumeKg
            }
        }

        // Un entreno por día, no uno por ejercicio.
        for day in sessionDates {
            guard let date = ProgressCompute.ymd.date(from: day) else { continue }
            sessionsByWeek[Self.isoMonday(of: date, cal: cal), default: 0] += 1
        }

        result.totalSessions = sessionDates.count
        result.sessionDates = sessionDates.sorted()

        // Últimas 8 semanas ISO (la actual incluida), más antigua primero.
        let thisMonday = Self.isoMonday(of: now, cal: cal)
        var weeks: [(weekStart: String, label: String, volumeKg: Double, sessions: Int)] = []
        for offset in stride(from: -7, through: 0, by: 1) {
            guard let monday = cal.date(byAdding: .weekOfYear, value: offset, to: Self.startOfDay(thisMonday, cal: cal)) else { continue }
            let key = ProgressCompute.ymd.string(from: monday)
            let vol = volumeByWeek[key] ?? 0
            let ses = sessionsByWeek[key] ?? 0
            let label = monday.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_ES")))
                .replacingOccurrences(of: ".", with: "")
            weeks.append((key, label, vol, ses))
        }
        result.weeks = weeks

        // Últimas 4 semanas: las últimas 4 del array.
        result.last4WeeksVolumeKg = weeks.suffix(4).reduce(0) { $0 + $1.volumeKg }

        // Esta semana ISO.
        result.thisWeekVolumeKg = volumeByWeek[thisMonday] ?? 0

        // Racha: la misma regla que Hoy y la web, con el comodín del mes.
        result.streakWeeks = HabitRules.streak(days: sessionDates, now: now).weeks

        return result
    }

    /// Lunes de la semana ISO a la que pertenece `date`, como «yyyy-MM-dd».
    private static func isoMonday(of date: Date, cal: Calendar) -> String {
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        guard let monday = cal.date(from: comps) else { return ProgressCompute.ymd.string(from: date) }
        return ProgressCompute.ymd.string(from: monday)
    }

    private static func startOfDay(_ ymdString: String, cal: Calendar) -> Date {
        (ProgressCompute.ymd.date(from: ymdString) ?? Date())
    }
}

// MARK: - Gráfica «Por ejercicio»

struct ExerciseEntry: Hashable, Codable {
    let date: Date; let label: String; var volumeKg: Double; var reps: Int; var loadedSets: Int; var best1Rm: Double?
    /// Mejor serie del día (por 1RM estimado), como `bestSetLabel` de la web: kg y reps.
    var bestKg: Double? = nil
    var bestReps: Int? = nil
    /// Más repeticiones en una serie: el récord de lo que se hace sin kilos.
    var topReps: Int? = nil
    /// El peso más alto que moviste ese día, aunque no sea tu mejor serie calculada.
    var topKg: Double? = nil
}

/// Registro de peso del día (`weight_logs`, uno por día), el mismo que usa la web en Progreso. También
/// actualiza el peso de tus datos (`onboarding`) para que macros y Progreso digan lo mismo.
enum WeightLog {
    static func save(userId: UUID, kg: Double) async -> Bool {
        struct Row: Encodable { let user_id: UUID; let weight: Double; let logged_at: String }
        struct Onb: Encodable { let user_id: UUID; let weight: Double }
        do {
            try await Backend.client.from("weight_logs")
                .upsert(Row(user_id: userId, weight: kg, logged_at: LocalDate.string()), onConflict: "user_id,logged_at").execute()
            _ = try? await Backend.client.from("onboarding").upsert(Onb(user_id: userId, weight: kg), onConflict: "user_id").execute()
            return true
        } catch { return false }
    }

    /// «70», «70,5» o «70.5» → kg; nil fuera de 20–300.
    static func parse(_ text: String) -> Double? {
        guard let v = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")), (20...300).contains(v) else { return nil }
        return v
    }
}
