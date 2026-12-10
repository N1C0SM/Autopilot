import Foundation
import Network

/// Entrenos terminados sin conexión (Fase 1, 12-2026): se guardan en el dispositivo y se suben solos en
/// cuanto vuelve la red. En un gimnasio sin cobertura, «Finalizar» nunca falla ni obliga a reintentar.
///
/// - El archivo vive en Application Support (no en `Snapshots`, que caduca y se borra al cerrar sesión).
/// - Cada envío es idempotente (borra y vuelve a escribir las filas de ese día), así que reintentar
///   un entreno que llegó a medias no duplica nada.
struct PendingWorkout: Codable, Equatable {
    let userId: UUID
    let day: String
    let date: String
    let logs: [String: [SetLog]]
    let rpe: Int?
    let queuedAt: Date
}

@MainActor
final class PendingWorkouts: ObservableObject {
    static let shared = PendingWorkouts()

    /// Entrenos aún sin subir (para avisar en la interfaz).
    @Published private(set) var items: [PendingWorkout] = []
    private var flushing = false
    private let monitor = NWPathMonitor()

    private init() {
        items = Self.read()
        // Al volver la red, se sube lo pendiente sin que el usuario haga nada.
        monitor.pathUpdateHandler = { path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in await PendingWorkouts.shared.flush() }
        }
        monitor.start(queue: DispatchQueue(label: "app.autopilotplan.pending-workouts"))
    }

    func count(userId: UUID) -> Int { items.filter { $0.userId == userId }.count }

    /// Guarda un entreno para subirlo después. Si ya había uno del mismo día y fecha, lo sustituye.
    func enqueue(_ workout: PendingWorkout) {
        items.removeAll { $0.userId == workout.userId && $0.day == workout.day && $0.date == workout.date }
        items.append(workout)
        Self.write(items)
    }

    /// Sube todo lo pendiente, en orden. Lo que falle por red se queda para el siguiente intento.
    @discardableResult
    func flush() async -> Int {
        guard !flushing, !items.isEmpty else { return 0 }
        flushing = true
        defer { flushing = false }
        var sent = 0
        for workout in items {
            do {
                try await TrainingRepo.saveLogs(userId: workout.userId, day: workout.day, date: workout.date,
                                                logs: workout.logs, rpe: workout.rpe)
                try await TrainingRepo.complete(userId: workout.userId, day: workout.day, date: workout.date, rpe: workout.rpe)
                items.removeAll { $0 == workout }
                Self.write(items)
                sent += 1
            } catch {
                // Sin red seguimos esperando; con un error del servidor, también: nunca se pierde un entreno.
                break
            }
        }
        if sent > 0 { NotificationCenter.default.post(name: .refreshSection, object: nil) }
        return sent
    }

    /// ¿El fallo es de conexión (y por tanto tiene sentido guardar y subir después)?
    nonisolated static func isConnectivityError(_ error: Error) -> Bool {
        if error is URLError { return true }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain { return true }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? Error { return isConnectivityError(underlying) }
        return false
    }

    // MARK: Disco

    private nonisolated static var fileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("pending", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("workouts.json")
    }

    private nonisolated static func read() -> [PendingWorkout] {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([PendingWorkout].self, from: data)) ?? []
    }

    private nonisolated static func write(_ items: [PendingWorkout]) {
        guard let url = fileURL, let data = try? JSONEncoder().encode(items) else { return }
        // Escritura atómica y síncrona: si la app se cierra justo después, el entreno ya está en disco.
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
