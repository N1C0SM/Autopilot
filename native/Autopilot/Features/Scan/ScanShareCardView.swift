import SwiftUI

/// Imagen del scan para compartir (360 × 640 a ×3 = 1080 × 1920), espejo de `drawScanStory` en la web y con
/// la misma composición que la del entreno (`ShareStoryText`): tu foto arriba, la nota en grande, lo primero
/// que vas a trabajar en dorado y tres cifras. La lista de mejoras se queda en la app: no es para publicarla.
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
    private var showsSimilarity: Bool { comparing && similarity != nil }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ShareStoryBackdrop()
            if comparing { versusPhotos } else if let photo = photo ?? Self.brandPhoto { ShareStoryPhoto(image: photo) }
            ShareStoryText(
                eyebrow: ScanFormat.shareDate(date),
                title: comparing ? "Yo vs \(objectiveName ?? "mi objetivo")" : ScanFormat.shareTitle,
                subtitle: ScanFormat.shareSubtitle,
                label: showsSimilarity ? "Similitud" : ScanFormat.shareHero,
                value: showsSimilarity ? "\(similarity ?? 0)" : ScanFormat.score(result.physique),
                unit: showsSimilarity ? "%" : result.physique != nil ? "/10" : "",
                highlight: ScanFormat.shareFocus(result).map { "\(ScanFormat.shareFocus): \($0)" },
                stats: ScanFormat.shareStats(result).map { (value: $0.1, label: $0.0) })
        }
        .frame(width: ShareStory.width, height: ShareStory.height)
        .environment(\.dynamicTypeSize, .large)
    }

    /// Tú y tu objetivo, mitad y mitad, fundidos a negro abajo como la foto de la tarjeta sola.
    private var versusPhotos: some View {
        let half = ShareStory.width / 2
        return HStack(spacing: 2) {
            versusHalf(photo ?? Self.brandPhoto, label: "Tú", width: half - 1)
            versusHalf(objectivePhoto, label: objectiveName ?? "Objetivo", width: half - 1, gold: true)
        }
        .frame(width: ShareStory.width, height: ShareStory.visualEnd, alignment: .top)
        .overlay(alignment: .bottom) { ShareStoryFade() }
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
                // Por debajo de la franja que tapa Instagram.
                Text(label).font(ShareStory.font(34 / ShareStory.scale, .semibold))
                    .foregroundStyle(gold ? Palette.gold : .white)
                    .shadow(color: .black.opacity(0.6), radius: 4)
                    .lineLimit(1).padding(.horizontal, 12).padding(.top, 264 / ShareStory.scale)
            }
    }

    private static let brandPhoto: PlatformImage? = BrandPhotos.fallbackURL.flatMap { PlatformImage(contentsOfFile: $0.path) }
}
