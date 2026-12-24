import SwiftUI

/// Imagen del scan para compartir (historia 9:16, 360 × 640 a ×3 = 1080 × 1920), espejo de
/// `drawScanStory` en la web (ScanShareCard.tsx) con la rejilla y la firma de `ShareStory` (las del
/// entreno): arriba la nota de físico en Big Shoulders dentro de su anillo dorado; debajo la fecha,
/// «Mi análisis físico», el foco en dorado, la frase del diagnóstico, tres cifras y el AP con
/// autopilotplan.com al pie. Nunca lleva tus fotos.
struct ScanShareCardView: View {
    let result: ScanResult
    var date = Date()
    /// Tu foto del scan (la pediste en la tarjeta). Sin ella, la foto de marca.
    var photo: PlatformImage? = nil
    /// Con objetivo: su foto y su nombre, y la tarjeta pasa a «Tú vs …».
    var objectivePhoto: PlatformImage? = nil
    var objectiveName: String? = nil

    // Rejilla propia del scan, la de `STORY` en la web: la del entreno bajó su texto (foto a sangre) y, con
    // sus medidas, el título y la cifra del scan (línea base en 1120) se pisaban.
    /// «Tú vs …»: las dos fotos acaban en 980 y se funden desde 400, así el texto de debajo siempre se lee.
    private static let visualEnd: CGFloat = 980 / ShareStory.scale
    private static let fadeFrom: CGFloat = 400 / ShareStory.scale
    private static let dateY: CGFloat = 750 / ShareStory.scale
    private static let titleY: CGFloat = 818 / ShareStory.scale
    private static let subtitleY: CGFloat = 880 / ShareStory.scale
    private static let heroLabelY: CGFloat = 972 / ShareStory.scale
    private static let heroSize: CGFloat = 200 / ShareStory.scale

    private var comparing: Bool { objectivePhoto != nil }
    private var similarity: Int? { result.similarity.flatMap { $0 > 0 ? Int($0.rounded()) : nil } }
    @Environment(\.colorScheme) private var scheme
    private var ink: ShareStoryInk { .of(scheme) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ShareStoryBackdrop()
            if comparing { versusPhotos } else if let photo = photo ?? Self.brandPhoto { ShareStoryPhoto(image: photo) }
            ShareStoryLine(text: ScanFormat.shareDate(date), y: Self.dateY, size: 32 / ShareStory.scale, weight: .bold, color: ink.gold, kicker: true)
            ShareStoryLine(text: comparing ? "Yo vs \(objectiveName ?? "mi objetivo")" : ScanFormat.shareTitle,
                           y: Self.titleY, size: 76 / ShareStory.scale, weight: .heavy, display: true)
            ShareStoryLine(text: ScanFormat.shareSubtitle, y: Self.subtitleY, size: 38 / ShareStory.scale, weight: .medium, color: ink.secondary)
            if comparing, let similarity {
                ShareStoryLine(text: "Similitud", y: Self.heroLabelY, size: 32 / ShareStory.scale, weight: .semibold, color: ink.secondary)
                ShareStoryFigure(value: "\(similarity)", unit: "%", baseline: 1120 / ShareStory.scale, size: Self.heroSize)
            } else {
                ShareStoryLine(text: comparing ? "Tu físico" : ScanFormat.shareHero, y: Self.heroLabelY, size: 32 / ShareStory.scale, weight: .semibold, color: ink.secondary)
                ShareStoryFigure(value: ScanFormat.score(result.physique), unit: result.physique != nil ? "/10" : "",
                                 baseline: 1120 / ShareStory.scale, size: Self.heroSize)
            }
            improvements
            // Más aire entre «Qué mejorar» y la firma.
            ShareStorySignature(mark: 1690 / ShareStory.scale, url: 1755 / ShareStory.scale)
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
        .environment(\.dynamicTypeSize, .large)
    }

    /// «Qué mejorar» como en el resultado de la app: una tarjeta con «Lo que más te frena» (raya dorada)
    /// y las mejoras numeradas con su prioridad. Antes eran dos líneas sueltas con un guion.
    private var improvements: some View {
        let u = ShareStory.scale
        let bottleneck = result.bottleneck?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let items = Array(ScanFormat.improvements(result).prefix(bottleneck.isEmpty ? 3 : 2))
        return VStack(alignment: .leading, spacing: 0) {
            if !bottleneck.isEmpty || !items.isEmpty {
                Text("Qué mejorar").font(ShareStory.font(30 / u, .bold)).foregroundStyle(ink.gold)
                    .padding(.bottom, 18 / u)
            }
            if !bottleneck.isEmpty {
                HStack(alignment: .top, spacing: 22 / u) {
                    Capsule().fill(ink.gold).frame(width: 6 / u)
                    Text(ScanFormat.sentence(bottleneck)).font(ShareStory.font(36 / u, .semibold)).foregroundStyle(ink.primary)
                        .lineLimit(2).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, items.isEmpty ? 0 : 20 / u)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(spacing: 20 / u) {
                    Text("\(index + 1)").font(ShareStory.font(28 / u, .bold)).foregroundStyle(ink.gold)
                        .frame(width: 52 / u, height: 52 / u).background(ink.gold.opacity(0.16), in: Circle())
                    Text(ScanFormat.sentence(item.label)).font(ShareStory.font(36 / u, .semibold)).foregroundStyle(ink.primary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 8 / u)
                    if let p = item.priority {
                        let high = ScanFormat.isHighPriority(p)
                        Text(p.capitalized).font(ShareStory.font(26 / u, .semibold))
                            .foregroundStyle(high ? ink.gold : ink.secondary)
                            .padding(.horizontal, 16 / u).frame(height: 44 / u)
                            .background((high ? ink.gold.opacity(0.16) : ink.separator), in: Capsule())
                    }
                }
                .frame(height: 76 / u)
                .overlay(alignment: .top) { if index > 0 { Rectangle().fill(ink.separator).frame(height: 1) } }
            }
        }
        .padding(.horizontal, 36 / u).padding(.vertical, 30 / u)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 40 / u, style: .continuous))
        .frame(width: ShareStory.width - ShareStory.side * 2 + 24 / u, alignment: .leading)
        .opacity(bottleneck.isEmpty && ScanFormat.improvements(result).isEmpty ? 0 : 1)
        .position(x: ShareStory.width / 2, y: 1390 / u)
    }

    /// Tú y tu objetivo, mitad y mitad, fundidos a negro abajo como la foto de la tarjeta sola.
    private var versusPhotos: some View {
        let half = ShareStory.width / 2
        return HStack(spacing: 2) {
            versusHalf(photo ?? Self.brandPhoto, label: "Tú", width: half - 1)
            versusHalf(objectivePhoto, label: objectiveName ?? "Objetivo", width: half - 1, gold: true)
        }
        .frame(width: ShareStory.width, height: Self.visualEnd, alignment: .top)
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [ink.background.opacity(0), ink.background], startPoint: .top, endPoint: .bottom)
                .frame(height: Self.visualEnd - Self.fadeFrom)
        }
        .clipped()
    }

    private func versusHalf(_ image: PlatformImage?, label: String, width: CGFloat, gold: Bool = false) -> some View {
        Color.black.frame(width: width, height: Self.visualEnd)
            .overlay {
                if let image {
                    #if os(iOS)
                    Image(uiImage: image).resizable().scaledToFill()
                    #else
                    Image(nsImage: image).resizable().scaledToFill()
                    #endif
                }
            }
            .clipped()
            .overlay(alignment: .topLeading) {
                Text(label).font(ShareStory.font(30 / ShareStory.scale, .heavy))
                    .foregroundStyle(gold ? Palette.gold : .white)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(12)
            }
    }

    private static let brandPhoto: PlatformImage? = BrandPhotos.fallbackURL.flatMap { PlatformImage(contentsOfFile: $0.path) }

    /// La nota de físico sobre 10 en su anillo: dorado hasta la nota, pista blanca tenue el resto.
    private var scoreRing: some View {
        let diameter = ShareStory.ringSize - ShareStory.ringStroke
        let fraction = result.physique.map { max(0, min(1, $0 / 10)) } ?? 0
        return ZStack {
            Circle().stroke(ink.separator, lineWidth: ShareStory.ringStroke)
                .frame(width: diameter, height: diameter)
                .position(x: ShareStory.width / 2, y: ShareStory.ringCenter)
            Circle().trim(from: 0, to: fraction)
                .stroke(Palette.gold, style: StrokeStyle(lineWidth: ShareStory.ringStroke, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: diameter, height: diameter)
                .position(x: ShareStory.width / 2, y: ShareStory.ringCenter)
            ShareStoryLine(text: ScanFormat.shareHero, y: ShareStory.ringCenter - 110 / ShareStory.scale,
                           size: 32 / ShareStory.scale, weight: .semibold, color: ink.secondary)
            // La nota y su «/10» siempre en una línea.
            ShareStoryFigure(value: ScanFormat.score(result.physique), unit: result.physique != nil ? "/10" : "",
                             baseline: ShareStory.ringCenter + 62 / ShareStory.scale, size: 170 / ShareStory.scale)
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
    }
}
