import CoreGraphics
import Foundation

/// Paints whole plants, from the foot at the bottom center to the bloom. The meadow bends the
/// finished pictures, so stem, leaves and bloom sway as one.
@MainActor
struct GardenPlants {
    enum Species: Int, CaseIterable {
        case poppy, daisy, lavender, tulip, cornflower, dandelion, grass, wheat
    }

    static let variants = 3
    static let width = 96, height = 160

    var poppy: RGBA, tulip: RGBA, tulipAccent: RGBA, lavender: RGBA, cornflower: RGBA
    var stem: RGBA, straw: RGBA

    private typealias Point = CGPoint
    private let foot = CGPoint(x: 48, y: 160)

    func sheet() -> SpriteSheet {
        SpriteSheet(count: Species.allCases.count * Self.variants, width: Self.width, height: Self.height) { context, index in
            context.setLineCap(.round)
            context.setLineJoin(.round)
            var random = Random(seed: UInt64(index) + 5)
            let variant = index % Self.variants
            switch Species(rawValue: index / Self.variants)! {
            case .poppy: paintPoppy(context, variant, &random)
            case .daisy: paintDaisy(context, variant, &random)
            case .lavender: paintLavender(context, variant, &random)
            case .tulip: paintTulip(context, variant)
            case .cornflower: paintCornflower(context, variant, &random)
            case .dandelion: paintDandelion(context, variant, &random)
            case .grass: paintPlume(context, variant, &random)
            case .wheat: paintWheat(context, variant, &random)
            }
        }
    }

    // MARK: Stems and leaves

    /// A round stem: a dark edge with light along its right side.
    private func paintStem(_ context: CGContext, to end: CGPoint, bow: CGFloat = 0, width: CGFloat = 3.6, _ color: RGBA? = nil) {
        let color = color ?? stem
        func curve(_ dx: CGFloat) -> CGPath {
            .make {
                $0.move(to: CGPoint(x: foot.x + dx, y: foot.y))
                $0.addQuadCurve(to: CGPoint(x: end.x + dx, y: end.y), control: CGPoint(x: (foot.x + end.x) / 2 + bow + dx, y: (foot.y + end.y) / 2))
            }
        }
        context.stroke(curve(0), color.darker(0.38), width: width)
        context.stroke(curve(width * 0.12), color, width: width * 0.62)
        context.stroke(curve(width * 0.24), color.lighter(0.28), width: width * 0.22)
    }

    /// A pointed leaf with a light midrib. `angle` is measured from straight up, clockwise.
    private func paintLeaf(_ context: CGContext, at base: CGPoint, angle: CGFloat, length: CGFloat, width: CGFloat, droop: CGFloat = 0.3, _ color: RGBA? = nil) {
        let color = color ?? stem
        func point(_ t: CGFloat, _ side: CGFloat) -> CGPoint {
            let bend = angle + droop * t * (angle < 0 ? -1 : 1), along = length * t
            let half = width / 2 * sin(.pi * pow(t, 0.75)) * side
            return CGPoint(x: base.x + sin(bend) * along + cos(bend) * half, y: base.y - cos(bend) * along + sin(bend) * half)
        }
        let steps = stride(from: CGFloat(0), through: 1, by: 0.1)
        let path = CGPath.make {
            $0.addLines(between: steps.map { point($0, -1) } + steps.reversed().map { point($0, 1) })
            $0.closeSubpath()
        }
        context.fill(path, [color.darker(0.42), color, color.lighter(0.22)], from: base, to: point(1, 0))
        context.stroke(.make { $0.addLines(between: steps.map { point($0, 0) }) }, color.lighter(0.38).faded(0.7), width: 0.9)
    }

    // MARK: Poppy

    /// A broad crinkled petal that opens like a fan.
    private func poppyPetal(_ center: CGPoint, _ angle: CGFloat, spread: CGFloat, radius: CGFloat, squash: CGFloat, _ random: inout Random) -> CGPath {
        let steps = 14, wave = CGFloat(random.float(0...6))
        let rim = (0...steps).map { i -> CGPoint in
            let t = CGFloat(i) / CGFloat(steps) * 2 - 1, a = angle + t * spread
            let r = radius * (1 - 0.30 * pow(abs(t), 2.6)) * (1 + 0.035 * sin(t * 9 + wave) + 0.02 * sin(t * 21 + wave))
            return CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r * squash)
        }
        return .make {
            $0.move(to: center)
            $0.addLines(between: [center] + rim)
            $0.closeSubpath()
        }
    }

    private func paintPoppyBloom(_ context: CGContext, _ center: CGPoint, _ radius: CGFloat, squash: CGFloat, _ random: inout Random) {
        let petals: [(CGFloat, CGFloat, Double)] = [(-1.75, 1.05, 0.16), (0.1, 1.0, 0.06), (3.0, 1.0, 0.1), (1.45, 1.1, 0)]
        for (angle, spread, shade) in petals {
            let path = poppyPetal(center, angle, spread: spread, radius: radius, squash: squash, &random), color = poppy.darker(shade)
            context.fill(path, [color.darker(0.62), color.darker(0.22), color, color.lighter(0.16)], around: center, radius: radius)
            // Fine creases run to the rim.
            for _ in 0..<7 {
                let a = angle + CGFloat(random.float(-0.8...0.8)) * spread, r = radius * CGFloat(random.float(0.7...0.93))
                context.stroke(.make {
                    $0.move(to: CGPoint(x: center.x + cos(a) * radius * 0.4, y: center.y + sin(a) * radius * 0.4 * squash))
                    $0.addLine(to: CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r * squash))
                }, color.darker(0.45).faded(0.4), width: 0.8)
            }
            context.stroke(path, color.darker(0.5).faded(0.55), width: 0.8)
        }
        for i in 0..<20 {
            let a = CGFloat(i) * 0.314, r = radius * CGFloat(random.float(0.24...0.36))
            context.dot(center.x + cos(a) * r, center.y + sin(a) * r * squash, 1.3, RGBA(0.13, 0.08, 0.16))
        }
        context.dot(center.x, center.y, radius * 0.17, RGBA(0.42, 0.50, 0.26))
        context.dot(center.x + 0.8, center.y - 1, radius * 0.08, RGBA(0.72, 0.78, 0.48))
    }

    /// A bloom seen from the side: a cup of silk.
    private func paintPoppyCup(_ context: CGContext, _ base: CGPoint, _ radius: CGFloat, _ random: inout Random) {
        for (angle, spread, shade, size) in [(-1.57, 1.0, 0.36, 1.0), (-2.3, 0.75, 0.1, 0.98), (-0.85, 0.75, 0, 0.98), (-1.6, 0.72, 0.04, 0.80)] as [(CGFloat, CGFloat, Double, CGFloat)] {
            let path = poppyPetal(base, angle, spread: spread, radius: radius * size, squash: 1, &random), color = poppy.darker(shade)
            context.fill(path, [color.darker(0.55), color, color.lighter(0.2)], around: base, radius: radius * size)
            context.stroke(path, color.darker(0.5).faded(0.6), width: 0.8)
        }
        context.dot(base.x, base.y, 2.6, stem.darker(0.2))
    }

    private func paintPoppy(_ context: CGContext, _ variant: Int, _ random: inout Random) {
        // Feathery leaves near the foot.
        for (y, side, length) in [(140, -1, 30), (128, 1, 32), (112, -1, 22)] as [(CGFloat, CGFloat, CGFloat)] {
            for k in 0..<4 {
                paintLeaf(context, at: CGPoint(x: 48 + side * CGFloat(k) * 4, y: y - CGFloat(k) * 4), angle: side * (0.5 + CGFloat(k % 2) * 0.8), length: length * (1 - CGFloat(k) * 0.16), width: 4.4)
            }
        }
        switch variant {
        case 0:
            paintStem(context, to: CGPoint(x: 48, y: 34), bow: 5, width: 3)
            paintPoppyBloom(context, CGPoint(x: 48, y: 29), 27, squash: 0.84, &random)
        case 1:
            paintStem(context, to: CGPoint(x: 48, y: 46), bow: -5, width: 3)
            paintPoppyCup(context, CGPoint(x: 48, y: 47), 36, &random)
        default:
            // A nodding bud beside a smaller bloom.
            context.stroke(.make {
                $0.move(to: CGPoint(x: 49, y: 130))
                $0.addCurve(to: CGPoint(x: 80, y: 62), control1: CGPoint(x: 62, y: 90), control2: CGPoint(x: 72, y: 34))
            }, stem, width: 2.4)
            let bud = CGPath(ellipseIn: CGRect(x: 75, y: 60, width: 11, height: 18), transform: nil)
            context.fill(bud, [stem.darker(0.35), stem.lighter(0.25)], from: CGPoint(x: 75, y: 0), to: CGPoint(x: 86, y: 0))
            context.stroke(.make { $0.move(to: CGPoint(x: 81, y: 64)); $0.addLine(to: CGPoint(x: 82, y: 76)) }, poppy, width: 1.8)
            paintStem(context, to: CGPoint(x: 38, y: 40), bow: -4, width: 3)
            paintPoppyBloom(context, CGPoint(x: 38, y: 34), 24, squash: 0.62, &random)
        }
    }

    // MARK: Daisy

    private func paintDaisyBloom(_ context: CGContext, _ center: CGPoint, _ radius: CGFloat, squash: CGFloat, _ random: inout Random) {
        let white = RGBA(0.97, 0.97, 0.95), shade = RGBA(0.62, 0.68, 0.80)
        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: 1, y: squash)
        let count = 19
        for i in (0..<count).map({ $0 * 7 % count }) {
            context.saveGState()
            context.rotate(by: CGFloat(i) / CGFloat(count) * 2 * .pi + CGFloat(random.float(-0.05...0.05)))
            let length = radius * CGFloat(random.float(0.9...1.02)), half = radius * 0.135
            let petal = CGPath.make {
                $0.move(to: CGPoint(x: radius * 0.18, y: 0))
                $0.addCurve(to: CGPoint(x: length, y: -half * 0.4), control1: CGPoint(x: radius * 0.4, y: -half * 1.3), control2: CGPoint(x: length * 0.92, y: -half * 1.7))
                $0.addLine(to: CGPoint(x: length * 0.97, y: 0))
                $0.addLine(to: CGPoint(x: length, y: half * 0.4))
                $0.addCurve(to: CGPoint(x: radius * 0.18, y: 0), control1: CGPoint(x: length * 0.92, y: half * 1.7), control2: CGPoint(x: radius * 0.4, y: half * 1.3))
            }
            context.fill(petal, [shade.darker(0.15), white.mixed(with: shade, 0.18), white], from: CGPoint(x: radius * 0.2, y: 0), to: CGPoint(x: length, y: 0))
            context.stroke(petal, shade.darker(0.25).faded(0.55), width: 0.7)
            context.restoreGState()
        }
        context.restoreGState()
        let dome = CGRect(x: center.x - radius * 0.32, y: center.y - radius * 0.32 * (squash * 0.7 + 0.35), width: radius * 0.64, height: radius * 0.64 * (squash * 0.6 + 0.4))
        context.fill(CGPath(ellipseIn: dome, transform: nil), [RGBA(1, 0.90, 0.35), RGBA(0.98, 0.72, 0.10), RGBA(0.70, 0.40, 0.04)],
                     around: CGPoint(x: dome.midX + dome.width * 0.15, y: dome.midY - dome.height * 0.2), radius: dome.width * 0.62)
        for _ in 0..<12 {
            let a = CGFloat(random.float(0...6.28)), r = CGFloat(random.float(0.1...0.4))
            context.dot(dome.midX + cos(a) * r * dome.width, dome.midY + sin(a) * r * dome.height, 0.8, RGBA(0.72, 0.42, 0.05, 0.7))
        }
    }

    private func paintDaisy(_ context: CGContext, _ variant: Int, _ random: inout Random) {
        for (y, angle, length) in [(148, -0.9, 30), (146, 0.95, 32), (124, -0.55, 18), (108, 0.6, 15)] as [(CGFloat, CGFloat, CGFloat)] {
            paintLeaf(context, at: CGPoint(x: 48, y: y), angle: angle, length: length, width: 8, droop: 0.5)
        }
        switch variant {
        case 0:
            paintStem(context, to: CGPoint(x: 48, y: 34), bow: 4, width: 3)
            paintDaisyBloom(context, CGPoint(x: 48, y: 28), 24, squash: 0.8, &random)
        case 1:
            paintStem(context, to: CGPoint(x: 48, y: 36), bow: -6, width: 3)
            paintDaisyBloom(context, CGPoint(x: 48, y: 32), 25, squash: 0.5, &random)
        default:
            paintStem(context, to: CGPoint(x: 70, y: 66), bow: -4, width: 2.6)
            paintStem(context, to: CGPoint(x: 34, y: 32), bow: 3, width: 2.8)
            paintDaisyBloom(context, CGPoint(x: 72, y: 62), 17, squash: 0.62, &random)
            paintDaisyBloom(context, CGPoint(x: 32, y: 28), 20, squash: 0.78, &random)
        }
    }

    // MARK: Lavender

    private func paintLavender(_ context: CGContext, _ variant: Int, _ random: inout Random) {
        let green = stem.mixed(with: RGBA(0.55, 0.63, 0.55), 0.45)
        for _ in 0..<9 {
            let angle = CGFloat(random.float(-0.75...0.75))
            paintLeaf(context, at: CGPoint(x: 48, y: 158), angle: angle, length: CGFloat(random.float(34...62)), width: 4.4, droop: 0.15, green)
        }
        let spikes: [[(CGFloat, CGFloat)]] = [[(20, 34), (76, 28), (48, 8)], [(28, 14), (68, 26)], [(14, 44), (40, 12), (66, 20), (84, 50)]]
        for (x, y) in spikes[variant] {
            let tip = CGPoint(x: x, y: y)
            paintStem(context, to: CGPoint(x: x, y: y + 10), bow: (x - 48) * 0.25, width: 2.2, green)
            for whorl in (0..<9).reversed() {
                // The lowest whorl sits apart, as on the real plant.
                let t = CGFloat(whorl) / 8, wy = tip.y + t * 48 + (whorl == 8 ? 7 : 0), lean = (48 - x) * 0.004 * (wy - tip.y)
                let half = 3.0 + 5.4 * sin(.pi * min(1, t * 0.8 + 0.12))
                for k in 0..<5 {
                    let side = CGFloat(k) / 2 - 1, color = lavender.darker(Double(random.float(0...0.3)) + (side < 0 ? 0.16 : 0)).lighter(side > 0 ? 0.14 : 0)
                    context.saveGState()
                    context.translateBy(x: tip.x + lean + side * half, y: wy - abs(side) * 1.5)
                    context.rotate(by: side * 0.8)
                    let bud = CGPath(ellipseIn: CGRect(x: -2.3, y: -4, width: 4.6, height: 7.6), transform: nil)
                    context.fill(bud, [color.lighter(0.25), color, color.darker(0.42)], from: CGPoint(x: 0, y: -4), to: CGPoint(x: 0, y: 4))
                    context.restoreGState()
                }
                if random.chance(0.75) {
                    context.dot(tip.x + lean + CGFloat(random.float(-1...1)) * half, wy - 2, 1.5, lavender.lighter(0.5))
                }
            }
        }
    }

    // MARK: Tulip

    private func paintTulip(_ context: CGContext, _ variant: Int) {
        let color = [tulip, tulipAccent, tulip.mixed(with: tulipAccent, 0.5).lighter(0.2)][variant]
        let blue = stem.mixed(with: RGBA(0.38, 0.62, 0.52), 0.35)
        paintLeaf(context, at: CGPoint(x: 46, y: 160), angle: -0.30, length: 92, width: 17, droop: 0.32, blue.darker(0.1))
        paintStem(context, to: CGPoint(x: 48, y: 60), bow: variant == 1 ? 3 : -3, width: 4.4)
        paintLeaf(context, at: CGPoint(x: 51, y: 160), angle: 0.22, length: 78, width: 18, droop: 0.42, blue)

        let open: CGFloat = [0, 4, -2][variant], base = CGPoint(x: 48, y: 64)
        /// A petal between the base and a tip, bulging to both sides.
        func petal(_ tip: CGPoint, left: CGFloat, right: CGFloat) -> CGPath {
            .make {
                $0.move(to: base)
                $0.addCurve(to: tip, control1: CGPoint(x: left, y: 66), control2: CGPoint(x: left - 1 + (tip.x - 48) * 0.35, y: 30))
                $0.addCurve(to: base, control1: CGPoint(x: right + 1 + (tip.x - 48) * 0.35, y: 30), control2: CGPoint(x: right, y: 66))
            }
        }
        let bottom = CGPoint(x: 48, y: 64), top = CGPoint(x: 54, y: 14)
        let layers: [(CGPath, Double)] = [
            (petal(CGPoint(x: 40 - open, y: 16), left: 26, right: 56), 0.34),
            (petal(CGPoint(x: 57 + open, y: 15), left: 40, right: 70), 0.28),
            (petal(CGPoint(x: 27 - open, y: 20), left: 17, right: 50), 0.12),
            (petal(CGPoint(x: 69 + open, y: 20), left: 46, right: 79), 0),
            (petal(CGPoint(x: 48, y: 18), left: 24, right: 72), 0.04),
        ]
        for (path, shade) in layers {
            let c = color.darker(shade)
            context.fill(path, [c.darker(0.36).mixed(with: RGBA(0.95, 0.85, 0.35), 0.18), c.darker(0.1), c, c.lighter(0.24)], from: bottom, to: top)
            context.stroke(path, c.darker(0.42).faded(0.7), width: 0.9)
        }
        // Light through the silk, and a streak on the front petal.
        context.stroke(.make {
            $0.move(to: CGPoint(x: 50, y: 58))
            $0.addQuadCurve(to: CGPoint(x: 49, y: 24), control: CGPoint(x: 51, y: 40))
        }, color.lighter(0.35).faded(0.5), width: 2)
        context.stroke(.make {
            $0.move(to: CGPoint(x: 62, y: 54))
            $0.addQuadCurve(to: CGPoint(x: 66, y: 26), control: CGPoint(x: 69, y: 40))
        }, color.lighter(0.5).faded(0.55), width: 1.8)
    }

    // MARK: Cornflower

    private func paintCornflowerBloom(_ context: CGContext, _ center: CGPoint, _ size: CGFloat, _ random: inout Random) {
        // The scaly cup below the bloom.
        let cup = CGPath(ellipseIn: CGRect(x: center.x - 6 * size, y: center.y + 1 * size, width: 12 * size, height: 17 * size), transform: nil)
        context.fill(cup, [stem.darker(0.45), stem, stem.lighter(0.2)], from: CGPoint(x: center.x - 6 * size, y: 0), to: CGPoint(x: center.x + 6 * size, y: 0))
        for i in 0..<9 {
            context.dot(center.x + CGFloat(i % 3 - 1) * 3.4 * size, center.y + CGFloat(6 + i / 3 * 4) * size, 0.9 * size, stem.darker(0.6))
        }
        for i in 0..<12 {
            // Trumpets around the rim, drawn from the back to the front.
            let order = CGFloat(i) / 11, side: CGFloat = i % 2 == 0 ? 1 : -1
            let angle = -.pi / 2 + side * order * 2.5, reach = (24 - 4 * order) * size * CGFloat(random.float(0.9...1.05))
            let color = cornflower.darker(0.28 * Double(1 - order)).lighter(0.05 * Double(i % 3))
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.rotate(by: angle)
            let floret = CGPath.make {
                $0.move(to: .zero)
                $0.addQuadCurve(to: CGPoint(x: reach * 0.78, y: -5.4 * size), control: CGPoint(x: reach * 0.5, y: -1.4 * size))
                for (x, y) in [(1.0, -4.6), (0.82, -2.6), (1.08, -1.2), (0.84, 0.6), (1.06, 2.2), (0.80, 3.4), (0.94, 5.4)] as [(CGFloat, CGFloat)] {
                    $0.addLine(to: CGPoint(x: reach * x, y: y * size))
                }
                $0.addQuadCurve(to: .zero, control: CGPoint(x: reach * 0.5, y: 1.4 * size))
            }
            context.fill(floret, [color.darker(0.4), color, color.lighter(0.25)], from: .zero, to: CGPoint(x: reach, y: 0))
            context.stroke(floret, color.darker(0.45).faded(0.5), width: 0.7)
            context.restoreGState()
        }
        let heart = cornflower.mixed(with: RGBA(0.52, 0.10, 0.62), 0.65)
        for _ in 0..<15 {
            let a = CGFloat(random.float(-2.9 ... -0.2)), r = CGFloat(random.float(5...10)) * size
            let end = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
            context.stroke(.make { $0.move(to: center); $0.addLine(to: end) }, heart.darker(Double(random.float(0...0.4))), width: 1.4)
            context.dot(end.x, end.y, 1.1, heart.lighter(0.45))
        }
    }

    private func paintCornflower(_ context: CGContext, _ variant: Int, _ random: inout Random) {
        let grey = stem.mixed(with: RGBA(0.6, 0.68, 0.62), 0.35)
        for (y, angle, length) in [(150, -0.35, 58), (142, 0.4, 54), (112, -0.45, 32), (92, 0.4, 26)] as [(CGFloat, CGFloat, CGFloat)] {
            paintLeaf(context, at: CGPoint(x: 48, y: y), angle: angle, length: length, width: 4.6, droop: 0.35, grey)
        }
        switch variant {
        case 0:
            paintStem(context, to: CGPoint(x: 48, y: 46), bow: 4, width: 2.8, grey)
            paintCornflowerBloom(context, CGPoint(x: 48, y: 32), 1.08, &random)
        case 1:
            paintStem(context, to: CGPoint(x: 74, y: 78), bow: -2, width: 2.2, grey)
            paintStem(context, to: CGPoint(x: 36, y: 46), bow: -4, width: 2.8, grey)
            paintCornflowerBloom(context, CGPoint(x: 74, y: 66), 0.62, &random)
            paintCornflowerBloom(context, CGPoint(x: 36, y: 34), 0.98, &random)
        default:
            paintStem(context, to: CGPoint(x: 52, y: 44), bow: -6, width: 2.8, grey)
            paintCornflowerBloom(context, CGPoint(x: 52, y: 30), 0.9, &random)
        }
    }

    // MARK: Dandelion

    private func paintDandelion(_ context: CGContext, _ variant: Int, _ random: inout Random) {
        for (angle, length) in [(-1.05, 40), (1.0, 42), (-0.6, 46), (0.55, 40)] as [(CGFloat, CGFloat)] {
            paintLeaf(context, at: CGPoint(x: 48, y: 158), angle: angle, length: length, width: 9, droop: 0.4)
        }
        let center = CGPoint(x: 48, y: variant == 0 ? 36 : 31)
        paintStem(context, to: CGPoint(x: 48, y: center.y + 4), bow: variant == 2 ? 6 : -4, width: 3.2, stem.mixed(with: RGBA(0.75, 0.62, 0.45), 0.3))
        if variant == 0 {
            context.fill(.make { $0.addLines(between: [CGPoint(x: 41, y: 38), CGPoint(x: 55, y: 38), CGPoint(x: 51, y: 50), CGPoint(x: 45, y: 50)]); $0.closeSubpath() },
                         [stem.lighter(0.1), stem.darker(0.3)], from: CGPoint(x: 55, y: 0), to: CGPoint(x: 41, y: 0))
            for ring in 0..<4 {
                let radius = 22 - CGFloat(ring) * 5
                for i in 0..<26 {
                    let a = (CGFloat(i) + CGFloat(random.float(0...0.8))) / 26 * 2 * .pi, r = radius * CGFloat(random.float(0.86...1.05))
                    let color = RGBA(1, 0.80, 0.08).darker(0.30 - Double(ring) * 0.09 + (sin(a) > 0.3 ? 0.14 : 0)).lighter(ring > 1 ? 0.18 : 0)
                    context.stroke(.make {
                        $0.move(to: CGPoint(x: center.x, y: center.y - 2))
                        $0.addLine(to: CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r * 0.72))
                    }, color, width: 2.3)
                }
            }
            return
        }
        // The seed head: a sphere of small parachutes, partly blown away in the last picture.
        let silk = RGBA(0.93, 0.95, 0.98)
        context.fill(CGPath(ellipseIn: CGRect(x: center.x - 25, y: center.y - 25, width: 50, height: 50), transform: nil),
                     [silk.faded(0.05), silk.faded(0.20), silk.faded(0.0)], around: center, radius: 25)
        for _ in 0..<66 {
            let a = CGFloat(random.float(0...6.28)), r = 23 * CGFloat(random.float(0.25...1)).squareRoot()
            if variant == 2, a > 4.2 || a < 0.5 { continue }
            let end = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r), bright = 0.45 + 0.5 * Double(r / 23)
            context.stroke(.make { $0.move(to: center); $0.addLine(to: end) }, silk.darker(0.25).faded(0.35), width: 0.7)
            for k in -2...2 {
                let b = a + CGFloat(k) * 0.55
                context.stroke(.make { $0.move(to: end); $0.addLine(to: CGPoint(x: end.x + cos(b) * 4.6, y: end.y + sin(b) * 4.6)) }, silk.faded(bright), width: 0.8)
            }
        }
        context.dot(center.x, center.y, 3.6, RGBA(0.42, 0.33, 0.22))
        context.dot(center.x + 0.8, center.y - 0.9, 1.6, RGBA(0.66, 0.55, 0.38))
    }

    // MARK: Tall grasses

    private func paintTuft(_ context: CGContext, _ random: inout Random) {
        for _ in 0..<4 {
            paintLeaf(context, at: CGPoint(x: 48, y: 158), angle: CGFloat(random.float(-0.5...0.5)), length: CGFloat(random.float(50...90)), width: 4.6, droop: 0.6, straw.mixed(with: stem, 0.35))
        }
    }

    /// Ears of wheat: paired grains, each with a long bristle.
    private func paintWheat(_ context: CGContext, _ variant: Int, _ random: inout Random) {
        paintTuft(context, &random)
        let ears: [[(x: CGFloat, y: CGFloat, size: CGFloat)]] = [[(48, 22, 1)], [(36, 24, 0.95), (66, 48, 0.8)], [(56, 30, 0.9)]]
        for ear in ears[variant] {
            let nod = (ear.x - 48) * 0.012 + 0.12
            paintStem(context, to: CGPoint(x: ear.x, y: ear.y + 40), bow: 4, width: 2.2, straw.darker(0.12))
            context.saveGState()
            context.translateBy(x: ear.x, y: ear.y + 46)
            context.rotate(by: nod)
            context.scaleBy(x: ear.size, y: ear.size)
            for i in (0..<9).reversed() {
                for side in [-1.0, 1.0] as [CGFloat] {
                    let y = CGFloat(i) * 5 - 44 + (side > 0 ? 2.4 : 0), taper = 0.72 + 0.05 * CGFloat(min(i, 5))
                    context.stroke(.make { $0.move(to: CGPoint(x: side * 2, y: y)); $0.addLine(to: CGPoint(x: side * (5 + CGFloat(i) * 0.9), y: y - 24)) }, straw.lighter(0.25).faded(0.5), width: 0.7)
                    context.saveGState()
                    context.translateBy(x: side * 2.7, y: y)
                    context.rotate(by: side * 0.36)
                    let grain = CGRect(x: -2.6 * taper, y: -5.6 * taper, width: 5.2 * taper, height: 10.6 * taper)
                    context.fill(CGPath(ellipseIn: grain, transform: nil), [straw.darker(side < 0 ? 0.5 : 0.36), straw, straw.lighter(0.38)], from: CGPoint(x: -2.6, y: 4), to: CGPoint(x: 2.6, y: -5))
                    context.restoreGState()
                }
            }
            context.restoreGState()
        }
    }

    /// Feather and pampas grass: a plume of silky hairs that lean to one side.
    private func paintPlume(_ context: CGContext, _ variant: Int, _ random: inout Random) {
        paintTuft(context, &random)
        let length: CGFloat = [70, 84, 96][variant], full: CGFloat = [11, 18, 25][variant]
        paintStem(context, to: CGPoint(x: 48, y: 20), bow: -3, width: 2.2, straw.darker(0.15))
        for i in 0..<[130, 170, 210][variant] {
            let t = CGFloat(random.float()), y = 14 + t * length, spread = full * sin(.pi * (0.06 + 0.86 * t)) * CGFloat(random.float(-0.7...1))
            let color = straw.lighter(Double(random.float(0.1...0.62))).darker(spread < 0 ? 0.3 : 0).faded(0.6)
            context.stroke(.make {
                $0.move(to: CGPoint(x: 48, y: y + 9))
                $0.addQuadCurve(to: CGPoint(x: 48 + spread, y: y - 2 + CGFloat(i % 5) * 2), control: CGPoint(x: 48 + spread * 0.4, y: y - 9))
            }, color, width: 1.1)
        }
    }
}
