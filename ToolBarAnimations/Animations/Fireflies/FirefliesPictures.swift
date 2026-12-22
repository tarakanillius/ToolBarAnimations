import CoreGraphics
import Foundation

@MainActor
enum FirefliesPictures {
    static let ferns = 3, reeds = 2, mushrooms = 3
    private static let foot = CGPoint(x: 64, y: 96)

    /// Ferns, reeds and mushrooms, each rooted at the bottom center.
    static func plants() -> SpriteSheet {
        SpriteSheet(count: ferns + reeds + mushrooms, width: 128, height: 96) { context, index in
            context.setLineCap(.round)
            context.setLineJoin(.round)
            var random = Random(seed: UInt64(index) + 11)
            switch index {
            case ..<ferns: paintFern(context, &random)
            case ..<(ferns + reeds): paintReeds(context, &random)
            default: paintMushrooms(context, index - ferns - reeds, &random)
            }
        }
    }

    private static func paintFern(_ context: CGContext, _ random: inout Random) {
        let green = RGBA(0.36, 0.56, 0.22), count = 9
        // Fronds at the back are darker; the last ones hang to the front.
        for i in 0..<count {
            let order = Double(i) / Double(count - 1), side: Double = i % 2 == 0 ? 1 : -1
            let spread = side * (0.15 + 1.05 * order) + Double(random.float(-0.1...0.1)), length = Double(random.float(62...92)) * (1 - 0.18 * order)
            let color = green.darker(0.42 * (1 - order))
            func point(_ t: Double) -> CGPoint {
                // Each frond arches over and droops at its tip.
                let angle = spread * (0.45 + 0.85 * t), droop = 26 * t * t * t * (0.4 + abs(spread))
                return CGPoint(x: foot.x + sin(angle) * length * t, y: foot.y - cos(angle) * length * t + droop)
            }
            context.stroke(.make { $0.addLines(between: stride(from: 0.0, through: 1, by: 0.08).map(point)) }, color.darker(0.35), width: 1.4)
            for k in 3...17 {
                let t = Double(k) / 18, p = point(t), q = point(t + 0.03)
                let along = atan2(q.y - p.y, q.x - p.x), reach = 15 * sin(.pi * pow(1 - t, 0.62)) * (0.75 + 0.25 * order)
                for leafSide in [-1.0, 1] {
                    let a = along + leafSide * 1.15, tip = CGPoint(x: p.x + cos(a) * reach, y: p.y + sin(a) * reach)
                    let leaf = CGPath.make {
                        $0.move(to: p)
                        $0.addQuadCurve(to: tip, control: CGPoint(x: (p.x + tip.x) / 2 + cos(along) * 2.6, y: (p.y + tip.y) / 2 + sin(along) * 2.6))
                        $0.addQuadCurve(to: p, control: CGPoint(x: (p.x + tip.x) / 2 - cos(along) * 1.4, y: (p.y + tip.y) / 2 - sin(along) * 1.4))
                    }
                    // Upper leaflets catch the sky.
                    context.fill(leaf, [color.darker(0.12), color.lighter(sin(a) < 0 ? 0.24 : 0.02)], from: p, to: tip)
                }
            }
        }
    }

    private static func paintReeds(_ context: CGContext, _ random: inout Random) {
        let green = RGBA(0.40, 0.52, 0.26)
        for _ in 0..<9 {
            let lean = Double(random.float(-34...34)), top = Double(random.float(10...50))
            let blade = CGPath.make {
                $0.move(to: CGPoint(x: foot.x - 1.6 + lean * 0.2, y: foot.y))
                $0.addQuadCurve(to: CGPoint(x: foot.x + lean, y: top), control: CGPoint(x: foot.x + lean * 0.3, y: (foot.y + top) / 2))
                $0.addQuadCurve(to: CGPoint(x: foot.x + 1.6 + lean * 0.2, y: foot.y), control: CGPoint(x: foot.x + lean * 0.3 + 3, y: (foot.y + top) / 2))
            }
            context.fill(blade, [green.darker(0.45), green, green.lighter(0.2)], from: foot, to: CGPoint(x: foot.x, y: top))
        }
        for x in [-15.0, 4, 20] {
            let lean = x * 0.5 + Double(random.float(-3...3)), top = Double(random.float(5...26))
            context.stroke(.make { $0.move(to: CGPoint(x: foot.x + x * 0.4, y: foot.y)); $0.addLine(to: CGPoint(x: foot.x + x * 0.4 + lean, y: top)) }, green.lighter(0.1), width: 1.5)
            let head = CGRect(x: foot.x + x * 0.4 + lean * 0.9 - 2.8, y: top + 7, width: 5.6, height: 19)
            context.fill(CGPath(roundedRect: head, cornerWidth: 2.8, cornerHeight: 2.8, transform: nil), [RGBA(0.24, 0.13, 0.07), RGBA(0.50, 0.31, 0.16), RGBA(0.28, 0.16, 0.08)], from: CGPoint(x: head.minX, y: 0), to: CGPoint(x: head.maxX, y: 0))
        }
    }

    /// Caps are close to white; the shader gives them their glowing color.
    private static func paintMushrooms(_ context: CGContext, _ variant: Int, _ random: inout Random) {
        let groups: [[(x: Double, height: Double, cap: Double)]] = [
            [(40, 44, 13), (88, 38, 12), (64, 74, 21)],
            [(34, 30, 10), (80, 66, 18), (52, 52, 15), (102, 34, 9)],
            [(48, 70, 11), (62, 84, 12), (78, 58, 11), (30, 40, 9), (96, 36, 8)],
        ]
        for (x, height, cap) in groups[variant] {
            let top = CGPoint(x: x, y: foot.y - height + cap * 0.7), base = CGPoint(x: 64 + (x - 64) * 0.7, y: foot.y)
            let stem = CGPath.make {
                $0.move(to: CGPoint(x: base.x - cap * 0.20, y: base.y))
                $0.addQuadCurve(to: CGPoint(x: top.x - cap * 0.11, y: top.y), control: CGPoint(x: base.x - cap * 0.08, y: (base.y + top.y) / 2))
                $0.addLine(to: CGPoint(x: top.x + cap * 0.11, y: top.y))
                $0.addQuadCurve(to: CGPoint(x: base.x + cap * 0.20, y: base.y), control: CGPoint(x: base.x + cap * 0.14, y: (base.y + top.y) / 2))
            }
            context.fill(stem, [RGBA(0.62, 0.64, 0.62), RGBA(0.40, 0.42, 0.40), RGBA(0.22, 0.24, 0.22)], from: top, to: base)
            // The lit underside with its gills, then the dome.
            let gills = CGRect(x: top.x - cap, y: top.y - cap * 0.30, width: cap * 2, height: cap * 0.62)
            context.fill(CGPath(ellipseIn: gills, transform: nil), [RGBA(0.90, 0.92, 0.90), RGBA(0.62, 0.65, 0.62)], around: CGPoint(x: gills.midX, y: gills.midY), radius: cap)
            for i in -4...4 {
                context.stroke(.make { $0.move(to: CGPoint(x: top.x + Double(i) * cap * 0.03, y: top.y)); $0.addLine(to: CGPoint(x: top.x + Double(i) * cap * 0.21, y: gills.maxY - abs(Double(i)) * cap * 0.05)) }, RGBA(0.36, 0.40, 0.38, 0.8), width: 0.8)
            }
            let tall = variant == 2 ? 1.25 : 0.86
            let dome = CGPath.make {
                $0.move(to: CGPoint(x: top.x - cap, y: top.y))
                $0.addCurve(to: CGPoint(x: top.x, y: top.y - cap * tall), control1: CGPoint(x: top.x - cap * 1.02, y: top.y - cap * tall * 0.55), control2: CGPoint(x: top.x - cap * 0.55, y: top.y - cap * tall))
                $0.addCurve(to: CGPoint(x: top.x + cap, y: top.y), control1: CGPoint(x: top.x + cap * 0.55, y: top.y - cap * tall), control2: CGPoint(x: top.x + cap * 1.02, y: top.y - cap * tall * 0.55))
                $0.addQuadCurve(to: CGPoint(x: top.x - cap, y: top.y), control: CGPoint(x: top.x, y: top.y - cap * 0.22))
            }
            context.fill(dome, [.white, RGBA(0.80, 0.83, 0.82), RGBA(0.46, 0.50, 0.50)], around: CGPoint(x: top.x - cap * 0.1, y: top.y - cap * 0.1), radius: cap * 1.15)
            for _ in 0..<5 {
                context.dot(top.x + cap * Double(random.float(-0.6...0.6)), top.y - cap * tall * Double(random.float(0.35...0.75)), cap * Double(random.float(0.05...0.10)), RGBA(1, 1, 1, 0.9))
            }
        }
    }

    // MARK: Owl

    /// 0 the body, 1 the face from the front, 2 the face turned to the right. Eyes are drawn live.
    static func owl() -> SpriteSheet {
        SpriteSheet(count: 3, width: 96, height: 112) { context, part in
            context.setLineCap(.round)
            let brown = RGBA(0.40, 0.31, 0.24), pale = RGBA(0.72, 0.62, 0.50)
            if part == 0 {
                let tail = CGPath.make { $0.addLines(between: [CGPoint(x: 38, y: 84), CGPoint(x: 58, y: 84), CGPoint(x: 55, y: 110), CGPoint(x: 41, y: 110)]); $0.closeSubpath() }
                context.fill(tail, [brown.darker(0.2), brown.darker(0.6)], from: CGPoint(x: 0, y: 84), to: CGPoint(x: 0, y: 110))
                let body = CGPath.make {
                    $0.move(to: CGPoint(x: 48, y: 34))
                    $0.addCurve(to: CGPoint(x: 62, y: 92), control1: CGPoint(x: 80, y: 38), control2: CGPoint(x: 78, y: 78))
                    $0.addQuadCurve(to: CGPoint(x: 34, y: 92), control: CGPoint(x: 48, y: 99))
                    $0.addCurve(to: CGPoint(x: 48, y: 34), control1: CGPoint(x: 18, y: 78), control2: CGPoint(x: 16, y: 38))
                }
                context.fill(body, [pale, brown.lighter(0.1), brown.darker(0.4)], around: CGPoint(x: 52, y: 56), radius: 40)
                // Rows of breast feathers.
                for row in 0..<6 { for i in -2...2 {
                    let x = 48 + Double(i) * 6.5 + (row % 2 == 0 ? 0 : 3.2), y = 54 + Double(row) * 6.4
                    context.stroke(.make { $0.move(to: CGPoint(x: x - 2, y: y)); $0.addQuadCurve(to: CGPoint(x: x + 2, y: y), control: CGPoint(x: x, y: y + 4.5)) }, brown.darker(0.55).faded(0.75), width: 1.3)
                } }
                for side in [-1.0, 1] {
                    let wing = CGPath.make {
                        $0.move(to: CGPoint(x: 48 + side * 19, y: 42))
                        $0.addCurve(to: CGPoint(x: 48 + side * 12, y: 98), control1: CGPoint(x: 48 + side * 35, y: 58), control2: CGPoint(x: 48 + side * 28, y: 86))
                        $0.addCurve(to: CGPoint(x: 48 + side * 19, y: 42), control1: CGPoint(x: 48 + side * 14, y: 80), control2: CGPoint(x: 48 + side * 12, y: 58))
                    }
                    context.fill(wing, [brown.lighter(side > 0 ? 0.2 : 0.05), brown.darker(0.45)], from: CGPoint(x: 0, y: 42), to: CGPoint(x: 0, y: 98))
                }
                for x in [40.0, 44, 52, 56] { context.stroke(.make { $0.move(to: CGPoint(x: x, y: 91)); $0.addLine(to: CGPoint(x: x, y: 97)) }, RGBA(0.72, 0.58, 0.30), width: 2.6) }
                return
            }
            let turn = part == 1 ? 0.0 : 8
            let head = CGPath.make {
                $0.move(to: CGPoint(x: 26, y: 8))
                $0.addQuadCurve(to: CGPoint(x: 70, y: 8), control: CGPoint(x: 48, y: 22))
                $0.addCurve(to: CGPoint(x: 48, y: 52), control1: CGPoint(x: 80, y: 32), control2: CGPoint(x: 70, y: 52))
                $0.addCurve(to: CGPoint(x: 26, y: 8), control1: CGPoint(x: 26, y: 52), control2: CGPoint(x: 16, y: 32))
            }
            context.fill(head, [brown.lighter(0.25), brown, brown.darker(0.35)], around: CGPoint(x: 52, y: 22), radius: 34)
            for side in [-1.0, 1] {
                let narrow = part == 2 && side > 0 ? 0.72 : 1, disc = CGRect(x: 48 + turn + side * 10.5 - 10.5 * narrow, y: 20, width: 21 * narrow, height: 23)
                context.fill(CGPath(ellipseIn: disc, transform: nil), [pale.lighter(0.25), pale, brown], around: CGPoint(x: disc.midX, y: disc.midY), radius: 12)
                for i in 0..<12 {
                    let a = Double(i) / 12 * 2 * .pi
                    context.stroke(.make { $0.move(to: CGPoint(x: disc.midX + cos(a) * 7 * narrow, y: disc.midY + sin(a) * 7.5)); $0.addLine(to: CGPoint(x: disc.midX + cos(a) * 10 * narrow, y: disc.midY + sin(a) * 11)) }, brown.darker(0.3).faded(0.6), width: 0.9)
                }
            }
            context.fill(.make { $0.addLines(between: [CGPoint(x: 45 + turn, y: 31), CGPoint(x: 51 + turn, y: 31), CGPoint(x: 48 + turn * 1.2, y: 41)]); $0.closeSubpath() }, [RGBA(0.80, 0.68, 0.40), RGBA(0.34, 0.26, 0.14)], from: CGPoint(x: 0, y: 31), to: CGPoint(x: 0, y: 41))
        }
    }

    // MARK: Deer

    /// 0 the trunk of the body, 1 neck and head with antlers, hinged at the lower left. Faces right.
    static func deer() -> SpriteSheet {
        SpriteSheet(count: 2, width: 96, height: 96) { context, part in
            context.setLineCap(.round)
            let coat = RGBA(0.46, 0.33, 0.23), light = RGBA(0.80, 0.72, 0.60)
            if part == 0 {
                let body = CGPath.make {
                    $0.move(to: CGPoint(x: 8, y: 40))
                    $0.addCurve(to: CGPoint(x: 38, y: 30), control1: CGPoint(x: 10, y: 28), control2: CGPoint(x: 24, y: 27))
                    $0.addCurve(to: CGPoint(x: 84, y: 28), control1: CGPoint(x: 54, y: 34), control2: CGPoint(x: 70, y: 25))
                    $0.addCurve(to: CGPoint(x: 82, y: 62), control1: CGPoint(x: 95, y: 34), control2: CGPoint(x: 92, y: 54))
                    $0.addCurve(to: CGPoint(x: 34, y: 56), control1: CGPoint(x: 66, y: 66), control2: CGPoint(x: 50, y: 58))
                    $0.addCurve(to: CGPoint(x: 8, y: 40), control1: CGPoint(x: 20, y: 66), control2: CGPoint(x: 4, y: 58))
                }
                context.fill(body, [coat.lighter(0.30), coat, coat.darker(0.45)], from: CGPoint(x: 0, y: 26), to: CGPoint(x: 0, y: 64))
                context.fill(CGPath(ellipseIn: CGRect(x: 4, y: 35, width: 8, height: 15), transform: nil), [light, light.darker(0.3)], from: CGPoint(x: 4, y: 35), to: CGPoint(x: 10, y: 50))
                return
            }
            for (dx, shade) in [(-3.0, 0.45), (0, 0.15)] {
                let bone = RGBA(0.62, 0.52, 0.40).darker(shade)
                context.stroke(.make {
                    $0.move(to: CGPoint(x: 50 + dx, y: 30))
                    $0.addCurve(to: CGPoint(x: 52 + dx, y: 2), control1: CGPoint(x: 34 + dx, y: 22), control2: CGPoint(x: 36 + dx, y: 6))
                    for (from, to) in [((41.0, 18.0), (52.0, 14.0)), ((40, 11), (30, 3)), ((44, 6), (42, 0))] {
                        $0.move(to: CGPoint(x: from.0 + dx, y: from.1))
                        $0.addLine(to: CGPoint(x: to.0 + dx, y: to.1))
                    }
                }, bone, width: 2.2)
            }
            let neck = CGPath.make {
                $0.move(to: CGPoint(x: 6, y: 78))
                $0.addCurve(to: CGPoint(x: 46, y: 30), control1: CGPoint(x: 18, y: 60), control2: CGPoint(x: 32, y: 44))
                $0.addLine(to: CGPoint(x: 58, y: 44))
                $0.addCurve(to: CGPoint(x: 30, y: 92), control1: CGPoint(x: 48, y: 58), control2: CGPoint(x: 42, y: 78))
                $0.closeSubpath()
            }
            context.fill(neck, [coat.lighter(0.25), coat, coat.darker(0.4)], from: CGPoint(x: 22, y: 50), to: CGPoint(x: 46, y: 70))
            context.fill(CGPath(ellipseIn: CGRect(x: 32, y: 28, width: 16, height: 8), transform: nil), [coat.lighter(0.1), coat.darker(0.3)], from: CGPoint(x: 32, y: 28), to: CGPoint(x: 32, y: 36))
            let head = CGPath.make {
                $0.move(to: CGPoint(x: 45, y: 29))
                $0.addCurve(to: CGPoint(x: 79, y: 45), control1: CGPoint(x: 56, y: 24), control2: CGPoint(x: 72, y: 38))
                $0.addCurve(to: CGPoint(x: 72, y: 51), control1: CGPoint(x: 82, y: 50), control2: CGPoint(x: 78, y: 52))
                $0.addCurve(to: CGPoint(x: 45, y: 29), control1: CGPoint(x: 58, y: 50), control2: CGPoint(x: 44, y: 46))
            }
            context.fill(head, [coat.lighter(0.25), coat, coat.darker(0.35)], from: CGPoint(x: 0, y: 27), to: CGPoint(x: 0, y: 52))
            context.dot(59, 36, 1.7, RGBA(0.05, 0.04, 0.03))
            context.dot(77.5, 46.5, 2, RGBA(0.08, 0.06, 0.05))
        }
    }
}
