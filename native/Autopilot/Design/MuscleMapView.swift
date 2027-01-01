import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// MARK: - Muscle mapping (mirrors muscleMapping.ts)

private let ALIASES: [String: String] = [
    "pecho": "Pecho", "pectoral": "Pecho", "pectorales": "Pecho",
    "espalda": "Espalda", "dorsal": "Espalda", "dorsales": "Espalda",
    "hombro": "Hombros", "hombros": "Hombros", "deltoides": "Hombros",
    "biceps": "Bíceps", "bíceps": "Bíceps",
    "tricep": "Tríceps", "triceps": "Tríceps", "tríceps": "Tríceps",
    "piernas": "Piernas", "cuadriceps": "Piernas", "cuádriceps": "Piernas",
    "gluteo": "Glúteos", "gluteos": "Glúteos", "glúteos": "Glúteos",
    "core": "Core", "abdomen": "Core", "abdominales": "Core",
    "isquiotibiales": "Isquiotibiales", "isquios": "Isquiotibiales",
    "gemelos": "Gemelos", "pantorrillas": "Gemelos",
    "antebrazos": "Antebrazos",
    "trapecio": "Trapecios", "trapecios": "Trapecios",
    "romboides": "Romboides",
    "lumbares": "Lumbares",
    "serrato": "Serrato",
    "aductores": "Aductores",
    "abductores": "Abductores",
]

private func normalizeMuscle(_ raw: String) -> [String] {
    let key = raw.lowercased()
        .folding(options: .diacriticInsensitive, locale: .current)
        .trimmingCharacters(in: .whitespaces)
    if key == "cuerpo completo" || key == "full body" {
        return ["Pecho", "Espalda", "Hombros", "Piernas", "Glúteos", "Core"]
    }
    if let direct = ALIASES[key] { return [direct] }
    // compound: "Pecho y tríceps" → split
    let parts = key.components(separatedBy: CharacterSet(charactersIn: " ,·/+y-"))
    return Array(Set(parts.compactMap { ALIASES[$0] }))
}

private struct MuscleRule {
    let pattern: NSRegularExpression
    let primary: [String]
    let synergists: [String]
}

private let RULES: [MuscleRule] = {
    func r(_ pat: String, p: [String], s: [String]) -> MuscleRule {
        MuscleRule(
            pattern: try! NSRegularExpression(pattern: pat, options: .caseInsensitive),
            primary: p, synergists: s
        )
    }
    return [
        r("serratus|serrato", p: ["Serrato"], s: []),
        r("abductor", p: ["Abductores"], s: ["Glúteos"]),
        r("aductor", p: ["Aductores"], s: []),
        r("pull.?over", p: ["Espalda"], s: ["Pecho", "Tríceps"]),
        r("hiperextension|lumbar|superman", p: ["Lumbares"], s: ["Glúteos", "Isquiotibiales"]),
        r("press.*(banca|inclinad|declinad|pecho|horizontal|plano)|bench|flexion(?!.*piern)|push.?up|fondos.*pecho|aperturas|peck.?deck|contractora|cruce",
          p: ["Pecho"], s: ["Tríceps", "Hombros"]),
        r("fondos|dips", p: ["Tríceps"], s: ["Pecho", "Hombros"]),
        r("press.*(militar|hombro|arnold)|overhead|pike|handstand|pino",
          p: ["Hombros"], s: ["Tríceps", "Trapecios"]),
        r("elevacion.*lateral|pajaro|face.?pull", p: ["Hombros"], s: ["Trapecios"]),
        r("dominada|pull.?up|chin|jalon|lat.?pull", p: ["Espalda"], s: ["Bíceps", "Antebrazos", "Romboides"]),
        r("remo|row", p: ["Espalda"], s: ["Romboides", "Bíceps", "Trapecios"]),
        r("peso muerto rumano|rumano|rdl|buenos dias|good morning|curl femoral|leg curl|nordic",
          p: ["Isquiotibiales"], s: ["Glúteos", "Lumbares"]),
        r("peso muerto|deadlift", p: ["Isquiotibiales"], s: ["Glúteos", "Lumbares", "Espalda", "Trapecios", "Antebrazos"]),
        r("hip.?thrust|puente.*glut|patada.*glut", p: ["Glúteos"], s: ["Isquiotibiales"]),
        r("sentadilla|squat|prensa|zancada|lunge|bulgara|step.?up|pistol",
          p: ["Piernas"], s: ["Glúteos", "Aductores", "Core"]),
        r("extension.*(cuadriceps|pierna)|leg extension", p: ["Piernas"], s: []),
        r("gemelo|calf|pantorrilla", p: ["Gemelos"], s: []),
        r("curl", p: ["Bíceps"], s: ["Antebrazos"]),
        r("extension.*tricep|press frances|skull|patada.*tricep|pushdown", p: ["Tríceps"], s: []),
        r("encogimiento|shrug", p: ["Trapecios"], s: []),
        r("plancha|plank|crunch|rueda|ab.?wheel|elevacion.*pierna|hollow|l.?sit|dragon",
          p: ["Core"], s: []),
    ]
}()

func musclesForExercise(name: String, muscleGroup: String?) -> (primary: [String], synergists: [String]) {
    // Sin tildes, como la web: «Elevación», «Pájaros» o «Extensión» no encontraban su músculo.
    let n = name.lowercased().folding(options: .diacriticInsensitive, locale: nil)
    let fromGroup = normalizeMuscle(muscleGroup ?? "")
    var primary = fromGroup
    var synergists: [String] = []
    for rule in RULES {
        let range = NSRange(n.startIndex..., in: n)
        if rule.pattern.firstMatch(in: n, range: range) != nil {
            if primary.isEmpty { primary = rule.primary }
            synergists = rule.synergists.filter { !primary.contains($0) }
            break
        }
    }
    return (primary: primary, synergists: synergists)
}

// MARK: - Muscle IDs

private let BACK_MUSCLES: Set<String> = [
    "Espalda", "Trapecios", "Romboides", "Lumbares",
    "Isquiotibiales", "Glúteos", "Gemelos",
]

private func isBackMuscle(_ m: String) -> Bool { BACK_MUSCLES.contains(m) }

private func resolveView(primary: [String], synergists: [String]) -> Bool {
    // returns true if back view
    for m in primary + synergists {
        if isBackMuscle(m) { return true }
    }
    return false
}

// MARK: - Dibujo del cuerpo

/// El mismo cuerpo que `MuscleMapFigure` en la web (`bodyMapData.ts`, copiado en `body-map`): cada zona, sus curvas, en un lienzo de 104 × 204.
enum BodyMap {
    struct Region: Decodable { let m: String; let p: [String] }
    private struct File: Decodable { let front: [Region]; let back: [Region] }
    static let zones: (front: [(name: String, path: Path)], back: [(name: String, path: Path)]) = {
        guard let data = NSDataAsset(name: "body-map")?.data, let file = try? JSONDecoder().decode(File.self, from: data) else { return ([], []) }
        func paths(_ regions: [Region]) -> [(name: String, path: Path)] {
            regions.map { region in (region.m, region.p.reduce(into: Path()) { $0.addPath(path($1)) }) }
        }
        return (paths(file.front), paths(file.back))
    }()

    /// Músculo de la app → zonas (`MUSCLE_REGIONS` en la web).
    static let regions: [String: [String]] = [
        "Pecho": ["chest"], "Hombros": ["front_deltoids", "back_deltoids"], "Bíceps": ["biceps"], "Tríceps": ["triceps"],
        "Antebrazos": ["forearm"], "Core": ["abs", "obliques"], "Serrato": ["obliques"], "Espalda": ["upper_back"], "Romboides": ["upper_back"],
        "Trapecios": ["trapezius"], "Lumbares": ["lower_back"], "Glúteos": ["gluteal"], "Isquiotibiales": ["hamstring"],
        "Piernas": ["quadriceps", "hamstring"], "Gemelos": ["calves"], "Aductores": ["adductor"], "Abductores": ["gluteal"],
    ]

    /// «M x y C … Z» en absolutas → `Path`.
    private static func path(_ d: String) -> Path {
        let tokens = d.split(separator: " ")
        var path = Path(), i = 0
        func point(_ k: Int) -> CGPoint { CGPoint(x: Double(tokens[k]) ?? 0, y: Double(tokens[k + 1]) ?? 0) }
        while i < tokens.count {
            switch tokens[i] {
            case "M" where i + 2 < tokens.count: path.move(to: point(i + 1)); i += 3
            case "L" where i + 2 < tokens.count: path.addLine(to: point(i + 1)); i += 3
            case "C" where i + 6 < tokens.count: path.addCurve(to: point(i + 5), control1: point(i + 1), control2: point(i + 3)); i += 7
            case "Z": path.closeSubpath(); i += 1
            default: return path
            }
        }
        return path
    }
}

/// Una cara del cuerpo: lo trabajado en `accent` (a medias, los que ayudan) y el resto en un tono de `ink`.
struct BodyShape: View {
    let back: Bool
    let primary: [String]
    var synergists: [String] = []
    var accent: Color = Palette.brandGold
    var ink: Color = Palette.foreground
    /// Opacidad de lo no trabajado.
    var rest = 0.15

    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width / 104, size.height / 204)
            ctx.translateBy(x: (size.width - 100 * k) / 2, y: (size.height - 200 * k) / 2)
            ctx.scaleBy(x: k, y: k)
            let strong = Set(primary.flatMap { BodyMap.regions[$0] ?? [] }), soft = Set(synergists.flatMap { BodyMap.regions[$0] ?? [] })
            for zone in back ? BodyMap.zones.back : BodyMap.zones.front {
                let color = strong.contains(zone.name) ? accent : soft.contains(zone.name) ? accent.opacity(0.5) : ink.opacity(rest)
                ctx.fill(zone.path, with: .color(color))
            }
        }
    }
}

// MARK: - Public view

/// Mapa muscular anatómico con vista frontal / trasera.
/// Flip automático según los músculos primarios del ejercicio.
struct MuscleMapView: View {
    let primary: [String]
    var synergists: [String] = []
    /// Tamaño del contenedor (ancho; alto ≈ 1.55×).
    var size: CGFloat = 100

    @State private var showBack: Bool = false
    @State private var flipping: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var targetBack: Bool { resolveView(primary: primary, synergists: synergists) }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if showBack {
                    BodyShape(back: true, primary: primary, synergists: synergists)
                } else {
                    BodyShape(back: false, primary: primary, synergists: synergists)
                }
            }
            .frame(width: size, height: size * 1.55)
            .scaleEffect(x: flipping ? 0.05 : 1, anchor: .center)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: flipping)

            // View indicator dots
            HStack(spacing: 6) {
                Circle().fill(!showBack ? Palette.brandGold : Palette.muted.opacity(0.3)).frame(width: 5, height: 5)
                Circle().fill( showBack ? Palette.brandGold : Palette.muted.opacity(0.3)).frame(width: 5, height: 5)
            }
            .animation(.easeInOut(duration: 0.3), value: showBack)
        }
        .accessibilityLabel("Mapa muscular – \(primary.joined(separator: ", "))")
        .onAppear { showBack = targetBack }
        .onChange(of: targetBack) { _, newVal in
            guard newVal != showBack else { return }
            if reduceMotion {
                showBack = newVal
            } else {
                flipping = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                    showBack = newVal
                    flipping = false
                }
            }
        }
    }
}

/// Una cara del cuerpo (delante o detrás) sin giro ni puntos: para el resumen del entreno, que
/// enseña las dos a la vez como `MuscleMapFigure` en la web. `primary` en dorado pleno (3+ series)
/// y `synergists` en dorado suave.
struct MuscleBodyFigure: View {
    let back: Bool
    let primary: [String]
    var synergists: [String] = []
    var accent: Color = Palette.brandGold
    var ink: Color = Palette.foreground

    var body: some View {
        BodyShape(back: back, primary: primary, synergists: synergists, accent: accent, ink: ink)
        .aspectRatio(104.0 / 204, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Sin foto: el ejercicio por su músculo, en dorado sobre la silueta (la cara del cuerpo donde
/// está). Lo usan la miniatura, el héroe y el visor del entreno cuando el ejercicio aún no tiene
/// foto: nunca un hueco gris. Sin grupo muscular, la silueta sola. Como `MuscleMap` con
/// `dots={false}` en la web (`ExerciseThumb`, `ExerciseMedia`, el visor de `WorkoutTracker`).
struct ExerciseSilhouette: View {
    let muscleGroup: String?

    var body: some View {
        let group = muscleGroup?.trimmingCharacters(in: .whitespaces) ?? ""
        let primary = group.isEmpty ? [] : [group]
        MuscleBodyFigure(back: resolveView(primary: primary, synergists: []), primary: primary)
    }
}

// MARK: - Preview

#Preview {
    HStack(spacing: 32) {
        VStack {
            MuscleMapView(primary: ["Pecho"], synergists: ["Tríceps", "Hombros"])
            Text("Pecho").font(.apSubhead).foregroundStyle(Palette.muted)
        }
        VStack {
            MuscleMapView(primary: ["Espalda"], synergists: ["Bíceps"])
            Text("Espalda").font(.apSubhead).foregroundStyle(Palette.muted)
        }
        VStack {
            MuscleMapView(primary: ["Piernas"], synergists: ["Glúteos"])
            Text("Piernas").font(.apSubhead).foregroundStyle(Palette.muted)
        }
    }
    .padding(32)
    .background(Palette.background)
}
