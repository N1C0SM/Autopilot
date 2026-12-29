import SwiftUI

// Compartido por la app y la extensión de widgets: una sola geometría de la marca en todo lo nativo.

/// La A plegada (igual que `ICON_UP`/`ICON_DOWN` en la web), ajustada a su caja 140…884 × 218…820:
/// el trazo que sube (en luz) y el que baja (en sombra), con las esquinas suaves.
struct BrandShape: Shape {
    enum Part { case up, down }
    let part: Part
    static let ratio: CGFloat = 744 / 602
    private static let rise = [CGPoint(x: 168, y: 806), CGPoint(x: 428, y: 232), CGPoint(x: 596, y: 232), CGPoint(x: 336, y: 806)]
    private static let fall = [CGPoint(x: 856, y: 806), CGPoint(x: 596, y: 232), CGPoint(x: 428, y: 232), CGPoint(x: 688, y: 806)]

    func path(in rect: CGRect) -> Path {
        let k = min(rect.width / 744, rect.height / 602)
        let ox = rect.midX - 512 * k, oy = rect.midY - 519 * k
        var p = Path()
        p.addLines((part == .up ? Self.rise : Self.fall).map { CGPoint(x: ox + $0.x * k, y: oy + $0.y * k) })
        p.closeSubpath()
        return p.union(p.strokedPath(StrokeStyle(lineWidth: 28 * k, lineJoin: .round)))
    }
}
