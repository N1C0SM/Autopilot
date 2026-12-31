import SwiftUI

// Compartido por la app y la extensión de widgets: una sola geometría de la marca en todo lo nativo.

/// AP plegado (igual que `ICON_UP`/`ICON_DOWN`/`ICON_BOWL` en la web), en su caja 98…926 × 218…820: la A (en luz),
/// el palo que comparten las dos letras (en sombra) y la P que sale de él (en luz). Se pinta P, palo y A.
struct BrandShape: Shape {
    enum Part { case up, down, bowl }
    let part: Part
    static let ratio: CGFloat = 828 / 602
    private static let rise = [CGPoint(x: 112, y: 806), CGPoint(x: 372, y: 232), CGPoint(x: 540, y: 232), CGPoint(x: 280, y: 806)]
    private static let fall = [CGPoint(x: 446, y: 232), CGPoint(x: 590, y: 232), CGPoint(x: 590, y: 806), CGPoint(x: 446, y: 806)]

    func path(in rect: CGRect) -> Path {
        let k = min(rect.width / 828, rect.height / 602)
        let ox = rect.midX - 512 * k, oy = rect.midY - 519 * k
        var p = Path()
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * k, y: oy + y * k) }
        if part == .bowl {
            p.move(to: at(590, 232)); p.addLine(to: at(716, 232))
            p.addCurve(to: at(912, 424), control1: at(826, 232), control2: at(912, 312))
            p.addCurve(to: at(716, 616), control1: at(912, 536), control2: at(826, 616))
            p.addLine(to: at(590, 616)); p.addLine(to: at(590, 488)); p.addLine(to: at(708, 488))
            p.addCurve(to: at(776, 424), control1: at(748, 488), control2: at(776, 462))
            p.addCurve(to: at(708, 360), control1: at(776, 386), control2: at(748, 360))
            p.addLine(to: at(590, 360))
        } else {
            p.addLines((part == .up ? Self.rise : Self.fall).map { at($0.x, $0.y) })
        }
        p.closeSubpath()
        return p.union(p.strokedPath(StrokeStyle(lineWidth: 28 * k, lineJoin: .round)))
    }
}
