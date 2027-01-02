import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Rejilla y piezas de las historias para compartir (entreno y scan), gemelas de `STORY`
/// (`shareStory.ts`) y de `storyCanvas.ts` en la web: lienzo de 360 × 640 pt (1080 × 1920 a ×3),
/// los mismos márgenes seguros (nada importante en las franjas que tapa Instagram) y la misma
/// firma (el AP y autopilotplan.com). Cada medida es la de la web dividida entre `scale`; las
/// verticales son el centro de cada línea, salvo `hero` (línea base de la cifra).
enum ShareStory {
    static let scale: CGFloat = 3
    static let width: CGFloat = 1080 / scale
    static let height: CGFloat = 1920 / scale
    static let side: CGFloat = 96 / scale

    // Foto arriba, fundida al fondo antes del texto.
    static let visualEnd: CGFloat = 1120 / scale
    static let fadeFrom: CGFloat = 380 / scale

    static let figureTop: CGFloat = 270 / scale
    static let figureHeight: CGFloat = 460 / scale

    // Texto alineado a la izquierda, como las pantallas de la app.
    static let eyebrow: CGFloat = 850 / scale
    static let title: CGFloat = 924 / scale
    static let subtitle: CGFloat = 994 / scale
    static let heroLabel: CGFloat = 1078 / scale
    static let hero: CGFloat = 1258 / scale         // línea base de la cifra
    static let heroSize: CGFloat = 190 / scale
    static let highlight: CGFloat = 1312 / scale
    static let divider: CGFloat = 1370 / scale
    static let stats: CGFloat = 1432 / scale
    static let statLabel: CGFloat = 1490 / scale
    static let mark: CGFloat = 1604 / scale
    static let url: CGFloat = 1604 / scale

    /// La web, al pie de todo lo que sale de Autopilot (sin la palabra «Autopilot»).
    static let urlText = "autopilotplan.com"

    /// La letra del sistema a tamaño fijo: la imagen no crece con el tamaño de letra del sistema.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }

    /// Cifras en Big Shoulders 800 a tamaño fijo, con dígitos tabulares.
    static func figure(_ size: CGFloat) -> Font {
        .system(size: (size * 0.8).rounded(), weight: .bold).monospacedDigit()
    }

    /// Las dos o tres cifras de apoyo del entreno (`workoutStoryStats` en la web): Series (si la
    /// protagonista es el volumen), Ejercicios y Minutos (u Horas) o, sin duración, Músculos.
    static func workoutStats(volumeKg: Double, sets: Int, exercises: Int, muscles: Int, durationSeconds: TimeInterval?) -> [(value: String, label: String)] {
        var stats: [(value: String, label: String)] = []
        if volumeKg > 0 { stats.append((NumberText.grouped(Double(sets)), sets == 1 ? "Serie" : "Series")) }
        stats.append((NumberText.grouped(Double(exercises)), exercises == 1 ? "Ejercicio" : "Ejercicios"))
        if let seconds = durationSeconds, seconds > 0 {
            let minutes = max(1, Int((seconds / 60).rounded()))
            if minutes < 60 {
                stats.append(("\(minutes)", minutes == 1 ? "Minuto" : "Minutos"))
            } else {
                stats.append(("\(minutes / 60):\(String(format: "%02d", minutes % 60))", "Horas"))
            }
        } else if muscles > 0 {
            stats.append((NumberText.grouped(Double(muscles)), muscles == 1 ? "Músculo" : "Músculos"))
        }
        return Array(stats.prefix(3))
    }
}

/// Tinta de las historias: una paleta por apariencia, como la isla del entreno. La oscura es la de
/// siempre (negro con halo dorado y texto claro); la clara invierte fondo y texto sobre el gris claro
/// de la app y usa el dorado de texto legible (#956A0F). El dorado de marca se mantiene en el AP.
struct ShareStoryInk {
    let background: Color
    let primary: Color
    let secondary: Color
    let gold: Color
    let separator: Color
    let glow: Color

    static let dark = ShareStoryInk(
        background: Color(red: 0.075, green: 0.071, blue: 0.059),
        primary: .white,
        secondary: Color(red: 0.645, green: 0.626, blue: 0.575),
        gold: Color(red: 0.654, green: 0.710, blue: 0.450),
        separator: .white.opacity(0.12),
        glow: Palette.goldTint)

    /// Fondo claro de la app (blanco roto), tinta y el oliva de la marca.
    static let light = ShareStoryInk(
        background: Color(red: 0.965, green: 0.949, blue: 0.918),
        primary: Color(red: 0.090, green: 0.083, blue: 0.070),
        secondary: Color(red: 0.378, green: 0.361, blue: 0.322),
        gold: Color(red: 0.444, green: 0.517, blue: 0.243),
        separator: .black.opacity(0.1),
        glow: Palette.goldTint)

    static func of(_ scheme: ColorScheme) -> ShareStoryInk { scheme == .dark ? .dark : .light }
}

/// Fondo de las historias: el color de la tinta (negro de la marca o su gris claro) con un halo
/// dorado muy tenue arriba (≈12 %).
struct ShareStoryBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = ShareStoryInk.of(scheme)
        ZStack {
            ink.background
            RadialGradient(colors: [ink.glow, .clear],
                           center: UnitPoint(x: 0.5, y: 470 / 1920), startRadius: 0, endRadius: 640 / ShareStory.scale)
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
    }
}

/// Foto real a sangre arriba, fundida al fondo antes del texto (`drawPhoto` en la web).
struct ShareStoryPhoto: View {
    let image: PlatformImage
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Color.clear
            .frame(width: ShareStory.width, height: ShareStory.visualEnd)
            .overlay { platformImage.resizable().scaledToFill().saturation(0.85).contrast(1.04) }
            .clipped()
            .overlay(alignment: .bottom) { ShareStoryFade() }
            .frame(width: ShareStory.width, height: ShareStory.height, alignment: .top)
    }

    private var platformImage: Image {
        #if os(iOS)
        Image(uiImage: image)
        #else
        Image(nsImage: image)
        #endif
    }
}

/// El fundido de la foto al fondo de la historia.
struct ShareStoryFade: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = ShareStoryInk.of(scheme)
        LinearGradient(stops: [
            .init(color: ink.background.opacity(0), location: 0),
            .init(color: ink.background.opacity(0.62), location: 0.55),
            .init(color: ink.background, location: 1),
        ], startPoint: .top, endPoint: .bottom)
        .frame(width: ShareStory.width, height: ShareStory.visualEnd - ShareStory.fadeFrom)
    }
}

/// Línea de texto a la izquierda, centrada en `y`, que se encoge hasta caber (`storyText` en la web).
struct ShareStoryLine: View {
    let text: String
    let y: CGFloat
    let size: CGFloat
    var weight: Font.Weight = .medium
    var color: Color? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(text)
            .font(ShareStory.font(size, weight))
            .foregroundStyle(color ?? ShareStoryInk.of(scheme).secondary)
            .lineLimit(1).minimumScaleFactor(0.62).truncationMode(.tail)
            .frame(width: ShareStory.width - ShareStory.side * 2, alignment: .leading)
            .position(x: ShareStory.width / 2, y: y)
    }
}

/// Todo el texto de una historia (entreno, escáner y semana), siempre igual: contexto, título, su línea,
/// una cifra protagonista, lo que mejora en dorado y dos o tres cifras de apoyo (`drawStoryText` en la web).
struct ShareStoryText: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let label: String
    let value: String
    let unit: String
    var highlight: String? = nil
    let stats: [(value: String, label: String)]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = ShareStoryInk.of(scheme)
        let u = ShareStory.scale
        ZStack(alignment: .topLeading) {
            ShareStoryLine(text: eyebrow, y: ShareStory.eyebrow, size: 34 / u)
            ShareStoryLine(text: title, y: ShareStory.title, size: 76 / u, weight: .bold, color: ink.primary)
            ShareStoryLine(text: subtitle, y: ShareStory.subtitle, size: 38 / u)
            ShareStoryLine(text: label, y: ShareStory.heroLabel, size: 34 / u)
            ShareStoryFigure(value: value, unit: unit, baseline: ShareStory.hero, size: ShareStory.heroSize)
            if let highlight {
                ShareStoryLine(text: highlight, y: ShareStory.highlight, size: 38 / u, weight: .semibold, color: ink.gold)
            }
            Rectangle().fill(ink.separator)
                .frame(width: ShareStory.width - ShareStory.side * 2, height: 2 / u)
                .position(x: ShareStory.width / 2, y: ShareStory.divider)
            ShareStoryStats(stats: stats)
            ShareStorySignature()
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
    }
}

/// Cifra protagonista con su unidad al lado y la línea base en `baseline` (`drawHeroFigure` en la web).
struct ShareStoryFigure: View {
    let value: String
    let unit: String
    let baseline: CGFloat
    let size: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = ShareStoryInk.of(scheme)
        HStack(alignment: .firstTextBaseline, spacing: unit.isEmpty ? 0 : size * 0.08) {
            Text(value).font(ShareStory.figure(size)).foregroundStyle(ink.primary)
            if !unit.isEmpty {
                Text(unit).font(ShareStory.font(size * 0.27, .semibold)).foregroundStyle(ink.secondary)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.4)
        .frame(width: ShareStory.width - ShareStory.side * 2, alignment: .leading)
        .alignmentGuide(.top) { d in d[.firstTextBaseline] }
        .offset(y: baseline)
        .frame(width: ShareStory.width, height: ShareStory.height, alignment: .top)
    }
}

/// Dos o tres cifras de apoyo en tres columnas fijas, sin cajas ni líneas (`drawStats` en la web).
struct ShareStoryStats: View {
    let stats: [(value: String, label: String)]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = ShareStoryInk.of(scheme)
        let column = (ShareStory.width - ShareStory.side * 2) / 3
        ZStack {
            ForEach(Array(stats.prefix(3).enumerated()), id: \.offset) { i, stat in
                let cx = ShareStory.side + column * CGFloat(i) + column / 2
                Text(stat.value).font(ShareStory.figure(76 / ShareStory.scale)).foregroundStyle(ink.primary)
                    .lineLimit(1).minimumScaleFactor(0.55)
                    .frame(width: column, alignment: .leading)
                    .position(x: cx, y: ShareStory.stats)
                Text(stat.label).font(ShareStory.font(32 / ShareStory.scale, .medium)).foregroundStyle(ink.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(width: column, alignment: .leading)
                    .position(x: cx, y: ShareStory.statLabel)
            }
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
    }
}

/// Sticker sin fondo para pegar sobre tu foto: la misma composición que la historia, en pequeño.
struct ShareSticker: View {
    let title: String
    let date: String
    let value: String
    let unit: String
    var highlight: String? = nil
    let stats: [(value: String, label: String)]

    var body: some View {
        let soft = Color.white.opacity(0.8)
        VStack(alignment: .leading, spacing: 0) {
            Text(date).font(.system(size: 14, weight: .medium)).foregroundStyle(soft)
            Text(title).font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.6).padding(.top, 2)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value).font(ShareStory.figure(92)).foregroundStyle(.white)
                Text(unit).font(.system(size: 22, weight: .semibold)).foregroundStyle(soft)
            }
            .lineLimit(1).minimumScaleFactor(0.5).padding(.top, 6)
            if let highlight {
                Text(highlight).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.brandGold)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(stats.prefix(3).enumerated()), id: \.offset) { _, stat in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(stat.value).font(ShareStory.figure(30)).foregroundStyle(.white)
                        Text(stat.label).font(.system(size: 13, weight: .medium)).foregroundStyle(soft)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: 96, alignment: .leading)
                }
            }
            .padding(.top, 14)
            HStack(spacing: 7) {
                AppIconMark(size: 20)
                Text(ShareStory.urlText).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
            }
            .padding(.top, 20)
        }
        .shadow(color: .black.opacity(0.45), radius: 8, y: 2)
        .padding(28)
        .frame(width: 344, alignment: .leading)
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
    }
}

/// Firma común a todo lo que sale de Autopilot: el icono con el nombre a la izquierda y la web a la derecha.
struct ShareStorySignature: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = ShareStoryInk.of(scheme)
        HStack(spacing: 20 / ShareStory.scale) {
            AppIconMark(size: 64 / ShareStory.scale)
            Text("Autopilot").font(ShareStory.font(40 / ShareStory.scale, .semibold)).foregroundStyle(ink.primary)
            Spacer(minLength: 0)
            Text(ShareStory.urlText).font(ShareStory.font(32 / ShareStory.scale, .medium)).foregroundStyle(ink.secondary)
        }
        .frame(width: ShareStory.width - ShareStory.side * 2)
        .position(x: ShareStory.width / 2, y: ShareStory.mark)
        .frame(width: ShareStory.width, height: ShareStory.height)
    }
}

/// Dibuja una vista para compartir en un PNG temporal (opaco o con fondo transparente para stickers).
enum ShareRender {
    @MainActor
    static func png<V: View>(_ view: V, name: String, transparent: Bool = false, scheme: ColorScheme = .dark) -> URL? {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme))
        renderer.scale = 3
        renderer.isOpaque = !transparent
        #if os(iOS)
        guard let data = renderer.uiImage?.pngData() else { return nil }
        #else
        guard let tiff = renderer.nsImage?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let data = rep.representation(using: .png, properties: [:]) else { return nil }
        #endif
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).png")
        do { try data.write(to: url); return url } catch { return nil }
    }

    /// Todas las tarjetas, una a una para no parar la pantalla.
    @MainActor
    static func cards(_ cards: [WorkoutCard], light: Bool) async -> [PlatformImage] {
        var made: [PlatformImage] = []
        for var card in cards {
            card.light = light
            if let image = png(card, name: "autopilot-chat-\(made.count)", scheme: light ? .light : .dark).flatMap(PlatformImage.saved) { made.append(image) }
            await Task.yield()
        }
        return made
    }
}
