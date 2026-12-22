import CoreGraphics
import Foundation

@MainActor
enum CatPictures {
    /// Potted plants for the window sill, standing on the lower edge.
    static func pots() -> SpriteSheet {
        SpriteSheet(count: 4, width: 96, height: 120) { context, kind in
            context.setLineCap(.round)
            context.setLineJoin(.round)
            var random = Random(seed: UInt64(kind) + 31)
            let clay = [RGBA(0.72, 0.38, 0.24), RGBA(0.86, 0.84, 0.78), RGBA(0.32, 0.46, 0.54), RGBA(0.62, 0.34, 0.26)][kind]
            let green = [RGBA(0.30, 0.55, 0.28), RGBA(0.36, 0.60, 0.24), RGBA(0.42, 0.62, 0.38), RGBA(0.28, 0.50, 0.24)][kind]
            func leaf(_ from: CGPoint, _ angle: Double, _ length: Double, _ width: Double, _ color: RGBA) {
                context.saveGState()
                context.translateBy(x: from.x, y: from.y)
                context.rotate(by: angle)
                let path = CGPath.make {
                    $0.move(to: .zero)
                    $0.addCurve(to: CGPoint(x: 0, y: -length), control1: CGPoint(x: width, y: -length * 0.25), control2: CGPoint(x: width * 0.7, y: -length * 0.85))
                    $0.addCurve(to: .zero, control1: CGPoint(x: -width * 0.7, y: -length * 0.85), control2: CGPoint(x: -width, y: -length * 0.25))
                }
                context.fill(path, [color.darker(0.4), color, color.lighter(0.25)], from: CGPoint(x: -width * 0.6, y: 0), to: CGPoint(x: width * 0.6, y: -length))
                context.stroke(.make { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 0, y: -length * 0.85)) }, color.lighter(0.35).faded(0.6), width: 1)
                context.restoreGState()
            }
            let rim = CGPoint(x: 48, y: 78)
            switch kind {
            case 0:
                // A round cactus with a flower.
                let body = CGPath(ellipseIn: CGRect(x: 29, y: 36, width: 38, height: 48), transform: nil)
                context.fill(body, [green.lighter(0.25), green, green.darker(0.5)], around: CGPoint(x: 56, y: 50), radius: 34)
                context.saveGState()
                context.addPath(body)
                context.clip()
                for i in -3...3 {
                    let x = 48 + Double(i) * 6.5
                    context.stroke(.make { $0.move(to: CGPoint(x: 48, y: 34)); $0.addQuadCurve(to: CGPoint(x: 48, y: 86), control: CGPoint(x: 48 + Double(i) * 12, y: 60)) }, green.darker(0.45).faded(0.7), width: 1.3)
                    for k in 0..<6 { context.stroke(.make { $0.move(to: CGPoint(x: x, y: 42 + Double(k) * 7)); $0.addLine(to: CGPoint(x: x + Double(i), y: 38 + Double(k) * 7)) }, RGBA(1, 0.97, 0.85, 0.8), width: 0.9) }
                }
                context.restoreGState()
                for i in 0..<7 { leaf(CGPoint(x: 50, y: 38), Double(i - 3) * 0.42, 14, 4, RGBA(0.98, 0.45, 0.60)) }
            case 1:
                // A trailing plant that spills over the rim.
                for i in 0..<12 {
                    let side = i % 2 == 0 ? 1.0 : -1, reach = Double(random.float(10...36)), drop = Double(random.float(-26...34))
                    let end = CGPoint(x: 48 + side * reach, y: 76 + drop), middle = CGPoint(x: 48 + side * reach * 0.8, y: 50)
                    context.stroke(.make { $0.move(to: rim); $0.addQuadCurve(to: end, control: middle) }, green.darker(0.35), width: 1.4)
                    for k in 1...7 {
                        let t = Double(k) / 7, a = 1 - t
                        let p = CGPoint(x: a * a * rim.x + 2 * a * t * middle.x + t * t * end.x, y: a * a * rim.y + 2 * a * t * middle.y + t * t * end.y)
                        leaf(p, side * (0.4 + 1.9 * t) + (k % 2 == 0 ? 0.7 : -0.7), 9, 4.5, green.darker(Double(random.float(0...0.3))))
                    }
                }
            case 2:
                // Tall swords with pale edges.
                for i in [-4, 4, -3, 3, -2, 2, -1, 1, 0] { leaf(CGPoint(x: 48 + Double(i) * 2.5, y: 84), Double(i) * 0.11, 78 - abs(Double(i)) * 9, 6.5, green.darker(abs(Double(i)) * 0.07)) }
            default:
                // Geraniums.
                for i in 0..<16 { leaf(CGPoint(x: 48 + Double(random.float(-14...14)), y: 80), Double(random.float(-1.4...1.4)), Double(random.float(18...32)), 9, green.darker(Double(i % 4) * 0.1)) }
                for (x, y) in [(32.0, 34.0), (52, 24), (68, 38)] {
                    context.stroke(.make { $0.move(to: CGPoint(x: 48, y: 78)); $0.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: (x + 48) / 2, y: 50)) }, green, width: 1.8)
                    for _ in 0..<16 { context.dot(x + Double(random.float(-8...8)), y + Double(random.float(-6...6)), 3.2, RGBA(0.90, 0.20, 0.28).lighter(Double(random.float(0...0.4))).darker(Double(random.float(0...0.25)))) }
                }
            }
            let pot = CGPath.make { $0.addLines(between: [CGPoint(x: 29, y: 84), CGPoint(x: 67, y: 84), CGPoint(x: 62, y: 118), CGPoint(x: 34, y: 118)]); $0.closeSubpath() }
            let shine = [clay.darker(0.5), clay.darker(0.12), clay.lighter(0.25), clay.darker(0.18)]
            if kind != 1 { context.fill(pot, shine, from: CGPoint(x: 29, y: 0), to: CGPoint(x: 67, y: 0)) } else {
                // Leaves hang in front of this one, so it is painted behind them.
                context.saveGState()
                context.setBlendMode(.destinationOver)
                context.fill(pot, shine, from: CGPoint(x: 29, y: 0), to: CGPoint(x: 67, y: 0))
                context.restoreGState()
            }
            if kind != 1 { context.fill(CGPath(roundedRect: CGRect(x: 26, y: 78, width: 44, height: 10), cornerWidth: 2, cornerHeight: 2, transform: nil), shine, from: CGPoint(x: 26, y: 0), to: CGPoint(x: 70, y: 0)) }
        }
    }
}
