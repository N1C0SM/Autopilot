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

    private var comparing: Bool { objectivePhoto != nil }
    private var similarity: Int? { result.similarity.flatMap { $0 > 0 ? Int($0.rounded()) : nil } }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ShareStoryBackdrop()
            if comparing { versusPhotos } else if let photo = photo ?? Self.brandPhoto { ShareStoryPhoto(image: photo) }
            ShareStoryLine(text: ScanFormat.shareDate(date), y: ShareStory.eyebrow, size: 32 / ShareStory.scale, weight: .bold, color: Palette.gold, kicker: true)
            ShareStoryLine(text: comparing ? "Yo vs \(objectiveName ?? "mi objetivo")" : ScanFormat.shareTitle,
                           y: ShareStory.title, size: 76 / ShareStory.scale, weight: .heavy, display: true)
            ShareStoryLine(text: ScanFormat.shareSubtitle, y: ShareStory.subtitle, size: 38 / ShareStory.scale, weight: .medium, color: ShareStory.secondary)
            if comparing, let similarity {
                ShareStoryLine(text: "Similitud", y: ShareStory.heroLabel, size: 32 / ShareStory.scale, weight: .semibold, color: ShareStory.secondary)
                ShareStoryFigure(value: "\(similarity)", unit: "%", baseline: ShareStory.hero, size: ShareStory.heroSize)
            } else {
                ShareStoryLine(text: comparing ? "Tu físico" : ScanFormat.shareHero, y: ShareStory.heroLabel, size: 32 / ShareStory.scale, weight: .semibold, color: ShareStory.secondary)
                ShareStoryFigure(value: ScanFormat.score(result.physique), unit: result.physique != nil ? "/10" : "",
                                 baseline: ShareStory.hero, size: ShareStory.heroSize)
            }
            improvements
            ShareStorySignature()
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
    }

    /// «Qué mejorar»: las tres primeras, con el guion dorado de la app.
    private var improvements: some View {
        let items = (result.improvements ?? []).compactMap { $0.label?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.prefix(3)
        return VStack(alignment: .leading, spacing: 12 / ShareStory.scale * 3) {
            if !items.isEmpty {
                Text("QUÉ MEJORAR").font(ShareStory.font(28 / ShareStory.scale, .bold)).tracking(1.6).foregroundStyle(Palette.gold)
            }
            ForEach(Array(items), id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Rectangle().fill(Palette.gold).frame(width: 9, height: 2).offset(y: -4)
                    Text(item).font(ShareStory.font(36 / ShareStory.scale, .medium)).foregroundStyle(ShareStory.body)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
        }
        .frame(width: ShareStory.width - ShareStory.side * 2, alignment: .leading)
        .offset(x: ShareStory.side, y: 1270 / ShareStory.scale)
    }

    /// Tú y tu objetivo, mitad y mitad, fundidos a negro abajo como la foto de la tarjeta sola.
    private var versusPhotos: some View {
        let half = ShareStory.width / 2
        return HStack(spacing: 2) {
            versusHalf(photo ?? Self.brandPhoto, label: "Tú", width: half - 1)
            versusHalf(objectivePhoto, label: objectiveName ?? "Objetivo", width: half - 1, gold: true)
        }
        .frame(width: ShareStory.width, height: ShareStory.visualEnd, alignment: .top)
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: ShareStory.visualEnd - ShareStory.fadeFrom)
        }
        .clipped()
    }

    private func versusHalf(_ image: PlatformImage?, label: String, width: CGFloat, gold: Bool = false) -> some View {
        Color.black.frame(width: width, height: ShareStory.visualEnd)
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
                Text(label.uppercased()).font(ShareStory.font(30 / ShareStory.scale, .heavy)).tracking(1.2)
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
            Circle().stroke(.white.opacity(0.1), lineWidth: ShareStory.ringStroke)
                .frame(width: diameter, height: diameter)
                .position(x: ShareStory.width / 2, y: ShareStory.ringCenter)
            Circle().trim(from: 0, to: fraction)
                .stroke(Palette.gold, style: StrokeStyle(lineWidth: ShareStory.ringStroke, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: diameter, height: diameter)
                .position(x: ShareStory.width / 2, y: ShareStory.ringCenter)
            ShareStoryLine(text: ScanFormat.shareHero, y: ShareStory.ringCenter - 110 / ShareStory.scale,
                           size: 32 / ShareStory.scale, weight: .semibold, color: ShareStory.secondary)
            // La nota y su «/10» siempre en una línea.
            ShareStoryFigure(value: ScanFormat.score(result.physique), unit: result.physique != nil ? "/10" : "",
                             baseline: ShareStory.ringCenter + 62 / ShareStory.scale, size: 170 / ShareStory.scale)
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
    }
}
