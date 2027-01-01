import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers
import Supabase
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Caché en memoria de los datos de onboarding que usa el scan (altura, peso, edad y objetivo).
final class ScanCache: @unchecked Sendable {
    static let shared = ScanCache()
    private let lock = NSLock()
    private var entries: [UUID: (bio: ScanView.Biometrics, goal: String, at: Date)] = [:]
    private let ttl: TimeInterval = 10 * 60

    func biometrics(userId: UUID) -> (bio: ScanView.Biometrics, goal: String)? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[userId], Date().timeIntervalSince(entry.at) < ttl else { return nil }
        return (entry.bio, entry.goal)
    }

    func store(bio: ScanView.Biometrics, goal: String, userId: UUID) {
        lock.lock(); defer { lock.unlock() }
        entries[userId] = (bio, goal, Date())
        // Tope por si en el futuro se acumulan muchas cuentas en el dispositivo.
        if entries.count > 8 { entries.removeAll() }
    }
}

/// Espera del scan, igual que la web (`src/shared/lib/scanLoading.ts`): los mismos pasos, cada uno
/// marcado cuando de verdad termina (sin porcentajes inventados), los mismos mensajes y la misma pausa.
enum ScanLoading {
    static let messages = [
        "Analizando postura…",
        "Buscando qué mejorar…",
        "Calculando margen de mejora…",
        "Evaluando proporciones y simetría…",
        "Evaluando tu punto de partida…",
        "Generando tu diagnóstico personalizado…",
    ]
    /// Cada cuánto cambia el mensaje del paso activo.
    static let messageInterval: Duration = .milliseconds(1600)
    /// Con todo hecho, cuánto se ve el último check antes del resultado (`SCAN_REVEAL_MS`).
    static let revealDelay: Duration = .milliseconds(600)
    static let waitNote = "Suele tardar menos de un minuto."

    enum Stage: Equatable { case analyzing, saving, done }
    enum StepState { case done, active, pending }

    static let photosStep = "Fotos preparadas"
    static let analysisStep = "Análisis con IA"
    static let savingStep = "Guardado en tu historial"
    static let resultStep = "Tu resultado"

    /// Pasos con su estado (`scanSteps` en la web). `saves`: con cuenta se guarda antes del resultado.
    static func steps(_ stage: Stage, saves: Bool) -> [(label: String, state: StepState)] {
        let at = stage == .analyzing ? 0 : stage == .saving ? 1 : 2
        var list: [(label: String, state: StepState)] = [
            (photosStep, .done),
            (analysisStep, at == 0 ? .active : .done),
        ]
        if saves { list.append((savingStep, at == 0 ? .pending : at == 1 ? .active : .done)) }
        list.append((resultStep, at == 2 ? .done : .pending))
        return list
    }
}

/// La espera del análisis (como `ScanAnalyzing.tsx` en la web): la foto que se analiza con una línea
/// dorada que la recorre, «Analizando tu físico» y los pasos reales; el activo lleva el AP latiendo.
struct ScanAnalyzingView: View {
    let photo: PlatformImage?
    let stage: ScanLoading.Stage
    var saves = false
    /// Comparando: la espera enseña las dos fotos y lo dice («Comparando con David Laid»).
    var objectiveImage: PlatformImage? = nil
    var objectiveURL: URL? = nil
    var objectiveName: String? = nil
    private var comparing: Bool { objectiveImage != nil || objectiveURL != nil }
    private static let compareMessages = [
        "Leyendo tu físico…", "Leyendo el físico objetivo…", "Comparando proporciones…",
        "Comparando cada grupo muscular…", "Calculando lo que os separa…", "Preparando tu plan para llegar…",
    ]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var message = 0
    @State private var sweep = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Rediseño 12-2026, la portada de Hoy: tu foto a sangre, la línea de escaneo dorada y el titular
            // sobre el fundido a negro.
            ZStack(alignment: .bottomLeading) {
                Palette.card
                if comparing {
                    HStack(spacing: 2) {
                        Color.clear.overlay { if let photo { Image(platformImage: photo).resizable().scaledToFill() } }.clipped()
                        Color.clear.overlay {
                            if let objectiveImage { Image(platformImage: objectiveImage).resizable().scaledToFill() }
                            else if let objectiveURL { CachedAsyncImage(url: objectiveURL, maxSide: 600) { $0.resizable().scaledToFill() } placeholder: { Color.clear } }
                        }.clipped()
                    }
                    .accessibilityHidden(true)
                } else if let photo {
                    Color.clear.overlay { Image(platformImage: photo).resizable().scaledToFill() }
                        .accessibilityHidden(true)
                }
                if !reduceMotion && stage != .done { scanLine.frame(maxHeight: .infinity, alignment: .top) }
                LinearGradient(stops: [.init(color: .clear, location: 0.35), .init(color: Palette.background.opacity(0.85), location: 0.75),
                                       .init(color: Palette.background, location: 1)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Escáner").font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
                    Text(comparing ? "Comparando con \(objectiveName ?? "tu objetivo")" : "Analizando tu físico")
                        .font(.heading(32, relativeTo: .title)).lineLimit(2).minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(ScanLoading.waitNote).font(.apSubhead).foregroundStyle(Palette.muted)
                }
                .padding(18)
            }
            .frame(maxWidth: .infinity).frame(height: 340)
            .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))

            // Pasos 01–04 como «Cómo tomar las fotos»: la cifra en dorado si está hecho o en curso, sin casillas.
            VStack(spacing: 0) {
                ForEach(Array(ScanLoading.steps(stage, saves: saves).enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .center, spacing: 14) {
                        Text(String(format: "%02d", index + 1)).font(.figure(size: 22)).monospacedDigit()
                            .foregroundStyle(step.state == .pending ? Palette.muted.opacity(0.5) : Palette.gold)
                            .frame(width: 30, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(comparing && index == 1 ? "Comparativa con IA" : step.label).font(.apSubhead.weight(step.state == .active ? .semibold : .regular))
                                .foregroundStyle(step.state == .pending ? Palette.muted : Palette.foreground)
                            if step.state == .active && index == 1 {
                                Text((comparing ? Self.compareMessages : ScanLoading.messages)[message % ScanLoading.messages.count]).font(.apFootnote).foregroundStyle(Palette.muted)
                                    .id(message)
                                    .transition(.opacity)
                            }
                        }
                        Spacer(minLength: 0)
                        // En curso: la ruedecita de iOS en dorado; hecho: el check. (El AP latiendo no decía nada.)
                        if step.state == .active {
                            ProgressView().tint(Palette.brandGold).controlSize(.small)
                        } else if step.state == .done {
                            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.gold)
                        }
                    }
                    .padding(.vertical, 12)
                    .frame(minHeight: 50)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(step.state == .done ? "hecho" : step.state == .active ? "en curso" : "pendiente")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // VoiceOver oye el paso cuando cambia, no cada mensaje que rota (como el `role="status"` de la web).
        .onChange(of: stage) { _, new in
            let active = ScanLoading.steps(new, saves: saves).first { $0.state == .active }
            A11y.announce(active.map { "\($0.label): en curso" } ?? "Análisis terminado")
        }
        .task(id: stage) {
            guard stage == .analyzing else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: ScanLoading.messageInterval)
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .snappy) {
                    message = (message + 1) % ScanLoading.messages.count
                }
            }
        }
    }

    /// La línea que recorre la foto mientras la IA trabaja (sin ella con «Reducir movimiento»).
    private var scanLine: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [Palette.brandGold.opacity(0), Palette.brandGold.opacity(0.14)], startPoint: .top, endPoint: .bottom)
            Rectangle().fill(Palette.brandGold).frame(height: 2)
        }
        .frame(height: 64)
        .offset(y: sweep ? 256 : -62)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { sweep = true }
        }
    }

    @ViewBuilder private func indicator(_ state: ScanLoading.StepState) -> some View {
        switch state {
        case .done:
            Image(systemName: "checkmark").resizable().scaledToFit().frame(width: 13, height: 13).foregroundStyle(Palette.onGold)
                .frame(width: 24, height: 24).background(Palette.brandGold, in: Circle())
        case .active:
            BrandLoader(size: 24, color: Palette.gold)
        case .pending:
            Circle().strokeBorder(Palette.muted.opacity(0.4), lineWidth: 1.5).frame(width: 24, height: 24)
        }
    }
}

/// Resultado del análisis (mismo JSON que devuelve `analyze-physique`).
struct ScanResult: Codable {
    var physique: Double?
    var potential: Double?
    var attractiveness: Double?
    var style: Double?
    var similarity: Double?
    var months_with_plan: Double?
    var estimated_months: Double?
    var summary: String?
    var improvements: [Improvement]?
    /// Campos que devuelve `analyze-physique` y que usa la web: se decodifican también para no
    /// perderlos al guardar el resultado en `scan_history`.
    var headline_diagnosis: String?
    var bottleneck: String?
    var months_without_plan: Double?
    /// Scan básico (Free): el servidor quita el detalle de Plus y dice qué se desbloquea.
    var basic: Bool?
    var locked_sections: [String]?
    /// Detalle de Plus («Lectura estimada por IA»), igual que en la web.
    var body_composition: BodyComposition?
    var muscle_breakdown: [MuscleScore]?
    var posture: Posture?
    var proportions: Proportions?
    var genetic_markers: [String]?
    var `protocol`: ScanProtocol?
    /// Lo que el scan propone para el plan («Aplicar a mi plan»).
    var inferred_goal: String?
    /// Lectura sin fotos (ningún proveedor de IA respondió) y el motivo de cada uno.
    var estimated: Bool?
    var fallback_reason: String?
    /// El físico objetivo medido con los mismos criterios (Plus), para la comparativa fila a fila.
    var objective_metrics: ObjectiveMetrics?
    struct ObjectiveMetrics: Codable {
        var physique: Double?; var body_fat_pct: Double?; var shoulder_to_waist_ratio: Double?
        var v_taper_score: Double?; var symmetry_score: Double?; var muscle_breakdown: [MuscleScore]?
        /// Lo que se ve en el físico objetivo (1-2 frases).
        var summary: String?
    }
    /// Lo que se ve en tu físico (1-2 frases), bajo tu foto en la comparativa.
    var user_read: String?
    var inferred_intensity: Double?

    struct BodyComposition: Codable {
        var body_fat_pct: Double?; var lean_mass_kg: Double?; var weight_kg: Double?
        var somatotype: String?; var frame_size: String?; var fat_distribution: String?
    }
    struct MuscleScore: Codable, Hashable { var group: String; var score: Double; var verdict: String? }
    struct Posture: Codable { var issues: [String]?; var severity: String?; var note: String? }
    struct Proportions: Codable {
        var shoulder_to_waist_ratio: Double?; var v_taper_score: Double?; var symmetry_score: Double?
        var upper_lower_balance: String?; var weakest_link: String?
    }
    struct ScanProtocol: Codable {
        var training_days_per_week: Double?; var weekly_sets_priority: Double?; var calorie_adjustment_kcal: Double?
        var protein_g_per_kg: Double?; var cardio_minutes_per_week: Double?; var key_lifts: [String]?; var avoid: [String]?
    }

    /// Item de «Mejoras»: el JSON trae `label` y `priority`. Antes se decodificaban
    /// `title`/`description`, que no existen, y las tarjetas salían vacías.
    struct Improvement: Codable, Hashable { var label: String?; var priority: String? }
}

/// Formato del resultado y de su imagen para compartir: las mismas reglas que
/// `src/shared/lib/scanResultFormat.ts` en la web.
enum ScanFormat {
    /// «Tu objetivo»: el nombre del objetivo guardado en `onboarding.goal` (`SCAN_GOAL_LABELS` en la web).
    static let goalLabels = [
        "lose_weight": "Perder peso",
        "gain_muscle": "Ganar músculo",
        "improve_endurance": "Mejorar resistencia",
        "recomp": "Recomposición",
        "general_health": "Fuerza y salud",
    ]
    /// Nota de 0 a 10 con coma decimal («7,4»); sin dato, «—» (un 0 parecería una nota real).
    static func score(_ value: Double?) -> String { value.map { NumberText.decimal($0) } ?? "—" }
    static func sentence(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
    /// Notas con « · » que no se parten mal (`keepTogether` en la web): cada trozo corto va entero,
    /// una cifra nunca se separa de sus palabras y el «·» no empieza línea.
    static func keepTogether(_ s: String) -> String {
        s.components(separatedBy: " · ")
            .map { part in
                part.count <= 24
                    ? part.replacingOccurrences(of: " ", with: "\u{00A0}")
                    : part.replacingOccurrences(of: #" (\d[\d.,]*) "#, with: "\u{00A0}$1\u{00A0}", options: .regularExpression)
            }
            .joined(separator: "\u{00A0}· ")
    }
    /// «1 mes» / «6 meses».
    static func months(_ n: Int) -> String { "\(NumberText.grouped(Double(n))) \(n == 1 ? "mes" : "meses")" }
    /// «+300 kcal», «−250 kcal».
    static func signedKcal(_ n: Double) -> String { "\(n > 0 ? "+" : "")\(NumberText.grouped(n)) kcal" }
    static func isHighPriority(_ p: String?) -> Bool { p?.lowercased().contains("alta") == true }
    static func fraction(_ value: Double, max: Double = 10) -> Double { Swift.max(0, Swift.min(1, value / max)) }

    /// Meses hasta el físico objetivo: solo existen si se eligió un objetivo.
    static func objectiveMonths(_ r: ScanResult) -> (withPlan: Int, withoutPlan: Int?)? {
        guard let m = r.months_with_plan ?? r.estimated_months else { return nil }
        let withPlan = Swift.max(1, Int(m.rounded()))
        let without = r.months_without_plan.map { Swift.max(withPlan + 1, Int($0.rounded())) }
        return (withPlan, without)
    }

    /// Mejoras sin repetir «Lo que más te frena».
    static func improvements(_ r: ScanResult) -> [(label: String, priority: String?)] {
        let top = r.bottleneck?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return (r.improvements ?? []).compactMap { item in
            let label = (item.label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let priority = item.priority?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty, label.lowercased() != top else { return nil }
            return (label, (priority?.isEmpty ?? true) ? nil : priority)
        }
    }

    static let shareTitle = "Mi análisis físico"
    static let shareSubtitle = "Estimación visual con IA"
    static let shareHero = "Físico"
    static let shareFocus = "Foco"

    /// Tres cifras al pie: Potencial primero; con composición, la grasa estimada.
    static func shareStats(_ r: ScanResult) -> [(String, String)] {
        let fat = r.body_composition?.body_fat_pct
        let stats: [(String, Double?)] = fat != nil
            ? [("Potencial", r.potential), ("Grasa est.", fat), ("Atractivo", r.attractiveness)]
            : [("Potencial", r.potential), ("Atractivo", r.attractiveness), ("Estilo", r.style)]
        return stats.compactMap { label, value in
            guard let value else { return nil }
            return (label, label == "Grasa est." ? "\(NumberText.decimal(value)) %" : NumberText.decimal(value))
        }
    }

    static func shareHeadline(_ r: ScanResult) -> String? {
        [r.headline_diagnosis, r.summary]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    /// Lo primero que trabajar: la mejora de prioridad alta o, si no, la primera («Espalda alta», con mayúscula).
    static func shareFocus(_ r: ScanResult) -> String? {
        let list = improvements(r)
        if let label = (list.first { isHighPriority($0.priority) } ?? list.first)?.label { return sentence(label) }
        let b = r.bottleneck?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return b.isEmpty ? nil : sentence(b)
    }

    /// «19 nov 2026».
    static func shareDate(_ d: Date = Date()) -> String {
        d.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es_ES")))
            .replacingOccurrences(of: ".", with: "")
    }
}


extension Image {
    init(platformImage: PlatformImage) {
        #if os(iOS)
        self.init(uiImage: platformImage)
        #else
        self.init(nsImage: platformImage)
        #endif
    }
}

extension PlatformImage {
    /// Miniatura ya redimensionada con ImageIO. Es segura fuera del hilo principal, a diferencia
    /// de decodificar la imagen completa y dibujarla.
    static func downscaled(from data: Data, maxSide: CGFloat) -> PlatformImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        #if os(iOS)
        return UIImage(cgImage: cgImage)
        #else
        return NSImage(cgImage: cgImage, size: .zero)
        #endif
    }

    /// JPEG reducido (lado largo 1600 px), como la web antes de enviarlo.
    func jpegData(maxSide: CGFloat = 1600) -> Data? {
        #if os(iOS)
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        // El renderer heredaba la escala de pantalla (×3): el JPEG salía a 4800 px en vez de 1600
        // y pesaba el triple. Aquí 1 px = 1 pt.
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
        return resized.jpegData(compressionQuality: 0.85)
        #else
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85])
        #endif
    }

    func jpegDataURL() -> String? {
        jpegData().map { "data:image/jpeg;base64," + $0.base64EncodedString() }
    }
}

extension Data {
    /// `data:image/jpeg;base64,…` para `analyze-physique` (mismo formato que la web).
    var dataURL: String { "data:image/jpeg;base64," + base64EncodedString() }
}

// MARK: - Miniaturas remotas

/// Caché de miniaturas por (URL, tamaño), en memoria y con decodificado fuera del MainActor.
///
/// `CachedAsyncImage` (Components.swift) decodifica siempre a `maxSide 900` (≈2700 px): para una
/// rejilla de fotos, una lista de récords o las tarjetas de la sesión son decenas de MB y tirones.
/// Aquí se decodifica al tamaño real de uso en una caché aparte, sin tocar Components.swift.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let memory = NSCache<NSString, PlatformImage>()

    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.urlCache = URLCache.shared
        c.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: c)
    }()

    func cached(_ url: URL, maxSide: CGFloat) -> PlatformImage? {
        memory.object(forKey: key(url, maxSide))
    }

    func load(_ url: URL, maxSide: CGFloat) async -> PlatformImage? {
        let key = key(url, maxSide)
        if let hit = memory.object(forKey: key) { return hit }
        // Versión reducida de Supabase (WebP); si el render fallara, la original.
        var loaded = try? await session.data(for: ImageCache.fastURL(url, maxSide: maxSide) ?? URLRequest(url: url))
        if (loaded?.1 as? HTTPURLResponse)?.statusCode ?? 0 >= 400 { loaded = try? await session.data(from: url) }
        guard let (data, _) = loaded else { return nil }
        let image = await Task.detached(priority: .utility) { () -> PlatformImage? in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxSide * 3,
                kCGImageSourceCreateThumbnailWithTransform: true,
            ]
            guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            #if os(iOS)
            return UIImage(cgImage: cgImage)
            #else
            return NSImage(cgImage: cgImage, size: .zero)
            #endif
        }.value
        if let image { memory.setObject(image, forKey: key) }
        return image
    }

    private func key(_ url: URL, _ maxSide: CGFloat) -> NSString {
        "\(url.absoluteString)|\(Int(maxSide))" as NSString
    }
}

/// Imagen remota decodificada a tamaño de uso (relleno, como las miniaturas de la app).
struct RemoteThumb<Placeholder: View>: View {
    let url: URL?
    let maxSide: CGFloat
    let placeholder: Placeholder
    @State private var image: PlatformImage?

    init(url: URL?, maxSide: CGFloat = 200, @ViewBuilder placeholder: () -> Placeholder) {
        self.url = url
        self.maxSide = maxSide
        self.placeholder = placeholder()
        // Si ya está en caché se pinta en el primer fotograma (sin parpadeo).
        _image = State(initialValue: url.flatMap { u in
            MainActor.assumeIsolated { ThumbnailCache.shared.cached(u, maxSide: maxSide) }
        })
    }

    var body: some View {
        Group {
            if let image {
                Image(platformImage: image).resizable().scaledToFill().artTone(url)
            } else {
                placeholder
            }
        }
        .task(id: url) {
            guard image == nil, let url else { return }
            image = await ThumbnailCache.shared.load(url, maxSide: maxSide)
        }
    }
}


// MARK: - Aplicar a mi plan (Plus)

/// «Aplicar a mi plan»: un solo botón que pasa el scan a tu rutina y a tu nutrición, como
/// `applyScanPlan` en la web. Objetivo y grupos prioritarios a `onboarding`, y generate-plan con el
/// protocolo (proteína, ajuste de calorías y ejercicios clave) rehace la rutina y los macros. Tu
/// rutina propia no se pierde: se guarda en «Mis rutinas» antes de cambiar la semana.
struct ScanApplyCard: View {
    let result: ScanResult
    /// Con un físico objetivo, el plan se presenta como el camino hacia él.
    var objectiveName: String? = nil
    @EnvironmentObject private var session: SessionModel
    @State private var state: Phase = .idle
    enum Phase: Equatable { case idle, running, done(String), failed(String) }

    private static let goals: Set<String> = ["lose_weight", "gain_muscle", "recomp", "improve_endurance", "general_health"]

    @State private var targets: ScanMacros.Targets?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(objectiveName.map { "Tu plan para llegar a \($0)" } ?? "Tu plan recomendado")
                    .font(.apHeadline).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text("Según lo que ha visto el escáner.").font(.apFootnote).foregroundStyle(Palette.muted)
            }
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "dumbbell.fill").font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40).background(Palette.secondary, in: Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rutina").font(.apHeadline)
                    ForEach(routineLines, id: \.self) { line in
                        Text(line).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            Rectangle().fill(Palette.separator).frame(height: 0.5)
            nutrition
            status
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
        .task(id: session.userId) { await loadTargets() }
    }

    /// Calorías y gramos exactos que quedarán (`scanMacroTargets` en la web); sin peso, el ajuste que propone.
    @ViewBuilder private var nutrition: some View {
        if let targets {
            VStack(alignment: .leading, spacing: 12) {
                ProgressFigure(value: NumberText.grouped(Double(targets.kcal)), unit: "kcal al día")
                HStack(alignment: .top, spacing: 12) {
                    macro("Proteína", targets.protein); macro("Hidratos", targets.carbs); macro("Grasas", targets.fats)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("Nutrición").font(.apHeadline)
                ForEach(nutritionLines, id: \.self) { Text($0).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    private func macro(_ label: String, _ grams: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(grams) g").font(.apTitle3).monospacedDigit()
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var status: some View {
        if case .done(let msg) = state {
            Label(msg, systemImage: "checkmark").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.gold)
            HStack(spacing: 10) {
                Button("Ver mi rutina") { go(.train) }
                Button("Ver nutrición") { go(.nutrition) }
            }
            .buttonStyle(.pillSecondary)
        } else {
            if case .failed(let msg) = state {
                Text(msg).font(.apFootnote).foregroundStyle(Palette.destructive).fixedSize(horizontal: false, vertical: true)
            }
            Button { Haptics.tap(); Task { await apply() } } label: {
                if state == .running { BrandLoader(color: Palette.onPrimary) } else { Text("Aplicar todo") }
            }
            .buttonStyle(.pill)
            .disabled(state == .running)
            .accessibilityLabel(state == .running ? "Aplicando…" : "Aplicar todo")
            Text("Cambia tu rutina, tus macros y tus comidas. Si tienes rutina propia, se guarda en Mis rutinas.")
                .font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func go(_ section: AppSection) {
        Haptics.tap()
        NotificationCenter.default.post(name: .goToSection, object: section)
    }

    private var routineLines: [String] {
        var out: [String] = []
        let pri = Self.priorities(result.muscle_breakdown ?? [])
        if !pri.isEmpty { out.append("Más volumen para \(pri.map { $0.lowercased() }.joined(separator: " y ")).") }
        if let lifts = result.protocol?.key_lifts, !lifts.isEmpty { out.append("Clave: \(lifts.prefix(3).joined(separator: ", ")).") }
        return out.isEmpty ? ["Se recalcula con tu objetivo y tu semana."] : out
    }

    private var nutritionLines: [String] {
        var out: [String] = []
        if let p = result.protocol?.protein_g_per_kg { out.append("Proteína: \(NumberText.decimal(p)) g por kg al día.") }
        if let k = result.protocol?.calorie_adjustment_kcal, k != 0 { out.append("Calorías: \(k > 0 ? "+" : "−")\(Int(abs(k))) kcal al día.") }
        return out.isEmpty ? ["Macros y comidas calculados para tu objetivo."] : out
    }

    /// El objetivo con el que se generará el plan: el del scan, salvo que entrenes por una habilidad.
    private func goal(from current: String?) -> String {
        if let g = result.inferred_goal, Self.goals.contains(g), current != "skill_based" { return g }
        return current ?? "general_health"
    }

    private func loadTargets() async {
        struct Row: Decodable { let weight: Double?; let goal: String?; let nutrition_preferences: String?; let allergies: String? }
        guard let id = session.userId,
              let row: Row = try? await Backend.client.from("onboarding").select("weight, goal, nutrition_preferences, allergies")
                .eq("user_id", value: id).single().execute().value,
              let weight = row.weight else { return }
        targets = ScanMacros.targets(weight: weight, goal: goal(from: row.goal),
                                     diet: ScanMacros.diet(row.nutrition_preferences, row.allergies),
                                     proteinPerKg: result.protocol?.protein_g_per_kg,
                                     calorieAdjustment: result.protocol?.calorie_adjustment_kcal)
    }

    // MARK: Reglas (las de `_shared/scan-focus.ts`)

    private static let groupRules: [(String, [String])] = [
        ("deltoides? posterior", ["Espalda"]), ("deltoid|hombro", ["Hombros"]), ("pecho|pectoral", ["Pecho"]),
        ("espalda|dorsal", ["Espalda"]), ("b[ií]ceps", ["Bíceps"]), ("tr[ií]ceps", ["Tríceps"]),
        ("(^|[\\s/(])brazos?\\b", ["Bíceps", "Tríceps"]), ("core|abdom", ["Core"]), ("cu[aá]driceps|pierna", ["Piernas"]),
        ("gl[uú]te|isquio|cadena posterior", ["Glúteos"]), ("gemelo", ["Gemelos"]),
    ]
    private static let steerable: Set<String> = ["Pecho", "Hombros", "Tríceps", "Espalda", "Bíceps", "Piernas", "Glúteos", "Core"]

    static func libraryMuscles(_ label: String) -> [String] {
        for (re, m) in groupRules where label.range(of: re, options: [.regularExpression, .caseInsensitive]) != nil { return m }
        return []
    }

    static func priorities(_ breakdown: [ScanResult.MuscleScore]) -> [String] {
        var out: [String] = []
        for m in breakdown.filter({ $0.score < 7 }).sorted(by: { $0.score < $1.score }) {
            for muscle in libraryMuscles(m.group) where steerable.contains(muscle) && !out.contains(muscle) { out.append(muscle) }
            if out.count >= 2 { break }
        }
        return Array(out.prefix(2))
    }

    static func withoutPriority(_ text: String?) -> String {
        (text ?? "").replacingOccurrences(of: "(?:^|\\s*·\\s*)Prioridad: [a-záéíóúñ]+(?:, [a-záéíóúñ]+)*\\s*$", with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespaces)
    }

    static func withPriority(_ text: String?, _ muscles: [String]) -> String {
        let base = withoutPriority(text)
        let pri = muscles.isEmpty ? "" : "Prioridad: " + muscles.map { $0.lowercased() }.joined(separator: ", ")
        return [base, pri].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: Aplicar

    private func apply() async {
        guard let userId = session.userId else { return }
        state = .running
        struct Onb: Decodable { let goal: String?; let specific_goal: String? }
        struct OnbUpdate: Encodable { var goal: String?; var specific_goal: String?; var intensity_level: Int? }
        struct Plan: Decodable { let workouts_json: [DayPlan]? }
        struct PlanWrite: Encodable { let workouts_json: [DayPlan]; let updated_at: String }
        let client = Backend.client
        guard let onb: Onb = try? await client.from("onboarding").select("goal, specific_goal").eq("user_id", value: userId).single().execute().value else {
            state = .failed("Completa tu perfil en Ajustes para poder aplicar el scan."); Haptics.error(); return
        }
        // 1) Objetivo, prioridades e intensidad.
        var upd = OnbUpdate()
        if let g = result.inferred_goal, Self.goals.contains(g), onb.goal != "skill_based", g != onb.goal { upd.goal = g }
        let pri = Self.priorities(result.muscle_breakdown ?? [])
        let spec = Self.withPriority(onb.specific_goal, pri)
        if spec != (onb.specific_goal ?? "") { upd.specific_goal = spec }
        if let i = result.inferred_intensity { upd.intensity_level = Int(min(10, max(1, i.rounded()))) }
        _ = try? await client.from("onboarding").update(upd).eq("user_id", value: userId).execute()

        // 2) La rutina propia se guarda en «Mis rutinas» y deja sitio a la del scan.
        let before: [DayPlan] = ((try? await client.from("training_plan").select("workouts_json").eq("user_id", value: userId).single().execute().value) as Plan?)?.workouts_json ?? []
        let custom = before.filter { $0.custom == true }
        if !custom.isEmpty {
            let uid = userId.uuidString
            let rid = UUID().uuidString
            let saved = custom.map { d -> DayPlan in var c = d; c.routine_id = rid; c.routine_name = "Mi rutina antes del escáner"; return c }
            CustomRoutines.saveRoutines(userId: uid, CustomRoutines.mine(userId: uid) + saved)
            _ = try? await client.from("training_plan")
                .update(PlanWrite(workouts_json: before.filter { $0.custom != true }, updated_at: ISO8601DateFormatter().string(from: Date())))
                .eq("user_id", value: userId).execute()
        }

        // 3) generate-plan con el protocolo: rutina y macros nuevos.
        var proto: [String: AnyJSON] = [:]
        if let p = result.protocol?.protein_g_per_kg { proto["protein_g_per_kg"] = .double(p) }
        if let k = result.protocol?.calorie_adjustment_kcal { proto["calorie_adjustment_kcal"] = .double(k) }
        if let l = result.protocol?.key_lifts, !l.isEmpty { proto["key_lifts"] = .array(l.map { .string($0) }) }
        var body: [String: AnyJSON] = ["user_id": .string(userId.uuidString.lowercased()), "force": .bool(true)]
        if !proto.isEmpty { body["scan_protocol"] = .object(proto) }
        do {
            try await client.functions.invoke("generate-plan", options: FunctionInvokeOptions(body: body))
        } catch {
            // Sin plan nuevo: la semana vuelve a como estaba.
            if !custom.isEmpty {
                _ = try? await client.from("training_plan")
                    .update(PlanWrite(workouts_json: before, updated_at: ISO8601DateFormatter().string(from: Date())))
                    .eq("user_id", value: userId).execute()
            }
            // El motivo real del servidor, para que nunca sea un fallo mudo.
            var why = ""
            if case let FunctionsError.httpError(_, data) = error,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let msg = obj["error"] as? String, !msg.isEmpty { why = " (\(msg))" }
            state = .failed("No se pudo aplicar\(why). Tu plan no ha cambiado; inténtalo de nuevo.")
            Haptics.error(); return
        }
        // 4) Todo al día al instante.
        if let fresh: Plan = try? await client.from("training_plan").select("workouts_json").eq("user_id", value: userId).single().execute().value,
           let days = fresh.workouts_json {
            TrainingRepo.storePlanLocally(userId: userId, await TrainingRepo.withImages(days))
        }
        NotificationCenter.default.post(name: .refreshSection, object: nil)
        Haptics.success()
        await NutritionAccess.shared.refresh(userId)
        state = .done(custom.isEmpty ? "Rutina y nutrición actualizadas" : "Aplicado. Tu rutina anterior está en Mis rutinas")
    }
}


// MARK: - Macros del plan recomendado

/// La fórmula de `supabase/functions/_shared/nutrition.ts` (`calcNutritionMacros`), para enseñar antes de aplicar
/// los mismos números que guardará el servidor. Cambia las dos a la vez.
enum ScanMacros {
    struct Targets: Equatable { let kcal: Int; let protein: Int; let carbs: Int; let fats: Int }
    enum Diet { case standard, keto, paleo, vegan, mediterranean }

    private static let base: [String: (Double, Double, Double)] = [
        "gain_muscle": (2.2, 4.0, 1.0), "lose_weight": (2.4, 2.0, 0.8), "recomp": (2.2, 3.0, 0.9),
        "improve_endurance": (1.8, 4.5, 0.9), "skill_based": (2.0, 3.5, 1.0),
    ]
    private static let maintenance = (1.8, 3.5, 1.0)

    static func diet(_ preferences: String?, _ allergies: String?) -> Diet {
        read(preferences) ?? read(FoodPrefs.readAllergies(allergies ?? "", preferences ?? "").joined(separator: ", ")) ?? .standard
    }
    /// `nil` solo si el texto no dice nada: vegetariana, sin gluten y sin lactosa cuentan como estándar.
    private static func read(_ value: String?) -> Diet? {
        guard let t = value?.lowercased() else { return nil }
        if t.contains("keto") || t.contains("cetog") { return .keto }
        if t.contains("paleo") { return .paleo }
        if t.contains("vegan"), !t.contains("vegetar") { return .vegan }
        if t.contains("vegetar") || t.contains("ovolac") { return .standard }
        if t.contains("mediterr") { return .mediterranean }
        if t.contains("sin gluten") || t.contains("celiac") || t.contains("sin lactosa") || t.contains("intoleran") { return .standard }
        return nil
    }

    static func targets(weight w: Double, goal: String, diet: Diet, proteinPerKg: Double?, calorieAdjustment: Double?) -> Targets? {
        guard w > 30, w <= 300 else { return nil }
        var (p, c, f) = base[goal] ?? maintenance
        switch diet {
        case .keto: c = 0.5; f = max(f * 2.2, 1.8); p = max(p, 2)
        case .paleo: c *= 0.7; f *= 1.3
        case .vegan: p *= 1.1; c *= 1.1
        case .mediterranean: f *= 1.15
        case .standard: break
        }
        if let proteinPerKg { p = min(3, max(1, proteinPerKg)) }
        let protein = (w * p).rounded()
        var carbs = (w * c).rounded(), fats = (w * f).rounded()
        // Frente al mantenimiento, nunca por debajo de 1.200 kcal; solo mueve hidratos y grasas.
        if let k = calorieAdjustment, k != 0 {
            let flexible = carbs * 4 + fats * 9
            if flexible > 0 {
                let upkeep = w * (maintenance.0 * 4 + maintenance.1 * 4 + maintenance.2 * 9)
                let target = max(1200, upkeep + min(1000, max(-1000, k)))
                let scale = min(1.45, max(0.55, (target - protein * 4) / flexible))
                carbs = (carbs * scale).rounded(); fats = (fats * scale).rounded()
            }
        }
        let P = Int(min(protein, 350)), C = Int(min(carbs, 700)), F = Int(min(fats, 180))
        return Targets(kcal: P * 4 + C * 4 + F * 9, protein: P, carbs: C, fats: F)
    }
}

// MARK: - Estimación sin IA

/// Plan C del Scan cuando el servidor no responde: la misma estimación que `estimateFromBiometrics`
/// en analyze-physique (IMC y Deurenberg), marcada como orientativa.
enum ScanFallback {
    /// La falta de conexión y el escáner gratis ya gastado (403): cualquier otro fallo da la estimación.
    static func isHardStop(_ error: Error) -> Bool {
        if case let FunctionsError.httpError(code, _) = error { return code == 403 }
        return error is URLError
    }

    static func estimate(_ b: ScanView.Biometrics) -> Data {
        let h = b.height ?? 0, w = b.weight ?? 0, age = Double(b.age ?? 30)
        let female = b.gender == "female"
        let bmi: Double? = h > 0 && w > 0 ? w / ((h / 100) * (h / 100)) : nil
        let lo: Double = female ? 14 : 6, hi: Double = female ? 40 : 32, male: Double = female ? 0 : 1
        var fat: Double? = nil
        if let bmi { let raw: Double = 1.2 * bmi + 0.23 * age - 10.8 * male - 5.4; fat = max(lo, min(hi, raw)) }
        let ideal: Double = female ? 22 : 14
        var physique: Double = 5
        if let fat { let score: Double = 8 - abs(fat - ideal) / 3; physique = max(3, min(8, (score * 10).rounded() / 10)) }
        let lose: Bool = fat.map { $0 > ideal + 4 } ?? false
        let loseList: [[String: String]] = [["label": "Déficit moderado de 300-500 kcal", "priority": "Alta"],
                                            ["label": "Fuerza 3-4 días por semana", "priority": "Alta"],
                                            ["label": "Proteína alta en cada comida", "priority": "Media"]]
        let gainList: [[String: String]] = [["label": "Superávit ligero de 200-300 kcal", "priority": "Alta"],
                                            ["label": "Sube cargas cada semana", "priority": "Alta"],
                                            ["label": "Duerme 7-9 horas", "priority": "Media"]]
        let potential: Double = min(10, ((physique + 2) * 10).rounded() / 10)
        var obj: [String: Any] = [:]
        obj["physique"] = physique
        obj["potential"] = potential
        obj["attractiveness"] = physique
        obj["style"] = physique
        obj["similarity"] = 0
        obj["estimated"] = true
        obj["confidence"] = 20
        obj["headline_diagnosis"] = "Estimación por tus datos: el análisis por foto no está disponible ahora mismo."
        obj["bottleneck"] = lose ? "Bajar grasa corporal para que se vea el músculo" : "Ganar masa muscular con progresión de cargas"
        obj["summary"] = "No hemos podido leer tus fotos en este momento, así que te damos una estimación orientativa con tu altura, peso y edad. Repite el escáner más tarde para la lectura completa por foto."
        obj["improvements"] = lose ? loseList : gainList
        return (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{}".utf8)
    }
}

/// Free: un escáner cada cuatro semanas; lo decide el servidor (`scan-limit.ts`; `useFreeScan` en la web, mismos textos).
@MainActor final class FreeScan: ObservableObject {
    static let shared = FreeScan()
    static let detail = "Gratis tienes uno cada 4 semanas, lo que tarda en notarse un cambio. Con Plus, cuando quieras."
    static let spent = "Ya has hecho tu escáner gratis de estas 4 semanas. Con Plus puedes repetirlo cuando quieras."
    /// Cuándo toca el siguiente; `nil`, ya se puede.
    @Published private(set) var next: Date?
    private var userId: String?

    private static func key(_ id: String) -> String { "free-scan-next|\(id)" }
    static func title(_ next: Date) -> String {
        "Tu próximo escáner, el \(next.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_ES"))))"
    }
    private func show(_ date: Date?) {
        let value = date.flatMap { $0 > Date() ? $0 : nil }
        if value != next { next = value }
    }

    /// Lo último que dijo el servidor sale al instante; luego se vuelve a preguntar.
    func refresh(_ id: String?) async {
        if id != userId { userId = id; show(id.flatMap { UserDefaults.standard.object(forKey: Self.key($0)) as? Date }) }
        guard let id else { return }
        struct Body: Encodable { let check = true }
        struct Reply: Decodable { let next_at: String? }
        guard let reply: Reply = try? await Backend.client.functions.invoke("analyze-physique", options: FunctionInvokeOptions(body: Body())), id == userId else { return }
        let date = reply.next_at.flatMap { ISODate.parse($0) }
        UserDefaults.standard.set(date, forKey: Self.key(id))
        show(date)
    }
}
