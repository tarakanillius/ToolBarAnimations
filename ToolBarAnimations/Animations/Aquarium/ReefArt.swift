import CoreGraphics
import Foundation

/// Corals, water lilies, and the large visitors: a turtle in parts and a gliding ray.
@MainActor
struct ReefArt {
    static let scale = 2.0, coralKinds = 12, rayFrames = 12

    /// Only what the chosen place needs is painted.
    var corals: SpriteSheet?, lilies: SpriteSheet?, turtle: SpriteSheet?, ray: SpriteSheet?

    init(corals: Bool, lilies: Bool, visitors: Bool) {
        if corals { self.corals = Self.sheet(Self.coralKinds, 64, 56) { Coral.paint($0, $1) } }
        if lilies { self.lilies = Self.sheet(4, 72, 72) { Lily.paint($0, $1) } }
        if visitors {
            turtle = Self.sheet(3, 64, 44) { Turtle.paint($0, $1) }
            ray = Self.sheet(Self.rayFrames, 96, 60) { Ray.paint($0, Double($1) / Double(Self.rayFrames)) }
        }
    }

    private static func sheet(_ count: Int, _ width: Int, _ height: Int, _ draw: (CGContext, Int) -> Void) -> SpriteSheet {
        SpriteSheet(count: count, width: Int(Double(width) * scale), height: Int(Double(height) * scale)) { context, i in
            context.scaleBy(x: scale, y: scale)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            draw(context, i)
        }
    }
}

private extension CGContext {
    func disc(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: RGBA) {
        setFillColor(color.cgColor)
        fillEllipse(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
    }

    func line(_ from: CGPoint, _ to: CGPoint, _ width: Double, _ color: RGBA) {
        setStrokeColor(color.cgColor)
        setLineWidth(width)
        move(to: from)
        addLine(to: to)
        strokePath()
    }

    func shaded(_ path: CGPath, _ colors: [RGBA], from: CGPoint, to: CGPoint, then draw: () -> Void = {}) {
        saveGState()
        addPath(path)
        clip()
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors.map(\.cgColor) as CFArray, locations: nil)!
        drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        draw()
        restoreGState()
    }
}

private func shape(_ build: (CGMutablePath) -> Void) -> CGPath {
    let path = CGMutablePath()
    build(path)
    return path
}

private enum Coral {
    /// Six shapes in two colors each. All stand on the lower edge, at (32, 55).
    static func paint(_ context: CGContext, _ index: Int) {
        let hues: [(RGBA, RGBA)] = [
            (RGBA(0.98, 0.35, 0.42), RGBA(1, 0.78, 0.66)), (RGBA(0.55, 0.25, 0.85), RGBA(0.95, 0.65, 1)),
            (RGBA(0.95, 0.5, 0.12), RGBA(1, 0.86, 0.45)), (RGBA(0.85, 0.15, 0.5), RGBA(1, 0.6, 0.8)),
            (RGBA(0.45, 0.62, 0.2), RGBA(0.85, 0.95, 0.5)), (RGBA(0.85, 0.45, 0.35), RGBA(1, 0.78, 0.6)),
            (RGBA(0.35, 0.35, 0.9), RGBA(0.65, 0.85, 1)), (RGBA(0.9, 0.7, 0.15), RGBA(1, 0.95, 0.6)),
            (RGBA(0.15, 0.6, 0.6), RGBA(0.6, 1, 0.9)), (RGBA(0.7, 0.3, 0.6), RGBA(1, 0.75, 0.9)),
            (RGBA(0.2, 0.65, 0.45), RGBA(0.7, 1, 0.75)), (RGBA(0.95, 0.42, 0.25), RGBA(1, 0.8, 0.6)),
        ]
        let (dark, light) = hues[index]
        var random = Random(seed: UInt64(index + 60))
        switch index / 2 {
        case 0:
            for i in -2...2 {
                branch(context, CGPoint(x: 32 + Double(i) * 2.4, y: 55), angle: -.pi / 2 + Double(i) * 0.34, length: 14, width: 4.6, depth: 0, dark, light, &random)
            }
        case 1: fan(context, dark, light, &random)
        case 2: brain(context, dark, light, &random)
        case 3: tubes(context, dark, light, &random)
        case 4: plates(context, dark, light, &random)
        default: bubbles(context, dark, light, &random)
        }
    }

    private static func branch(_ context: CGContext, _ from: CGPoint, angle: Double, length: Double, width: Double, depth: Int, _ dark: RGBA, _ light: RGBA, _ random: inout Random) {
        guard depth < 4 else { return }
        let to = CGPoint(x: from.x + cos(angle) * length, y: from.y + sin(angle) * length)
        let t = Double(depth) / 3.2
        context.line(from, to, width, dark.mixed(with: .black, 0.35 - 0.2 * t))
        context.line(CGPoint(x: from.x - width * 0.14, y: from.y), CGPoint(x: to.x - width * 0.14, y: to.y), width * 0.62, dark.mixed(with: light, t))
        context.line(CGPoint(x: from.x - width * 0.26, y: from.y), CGPoint(x: to.x - width * 0.26, y: to.y), width * 0.2, light.mixed(with: .white, 0.3))
        for side in [-1.0, 1] {
            branch(context, to, angle: angle + side * Double(random.float(0.24...0.62)), length: length * Double(random.float(0.6...0.82)), width: width * 0.68, depth: depth + 1, dark, light, &random)
        }
    }

    private static func fan(_ context: CGContext, _ dark: RGBA, _ light: RGBA, _ random: inout Random) {
        context.line(CGPoint(x: 32, y: 55), CGPoint(x: 32, y: 44), 3, dark.mixed(with: .black, 0.3))
        // Fine veins that fork until they reach a round outline.
        var tips = (0..<9).map { (CGPoint(x: 32, y: 46), -.pi / 2 + (Double($0) - 4) * 0.29) }
        for step in 0..<9 {
            var next: [(CGPoint, Double)] = []
            for (from, angle) in tips {
                let to = CGPoint(x: from.x + cos(angle) * 4.7, y: from.y + sin(angle) * 4.7)
                let reach = hypot((to.x - 32) / 27, (to.y - 29) / 25)
                guard reach < 1 else { continue }
                context.line(from, to, 1.6 - Double(step) * 0.11, dark.mixed(with: light, Double(step) / 8))
                if random.chance(0.42) { next.append((to, angle + Double(random.float(0.25...0.5)))) }
                next.append((to, angle + Double(random.float(-0.24...0.2))))
            }
            tips = Array(next.prefix(70))
        }
    }

    private static func brain(_ context: CGContext, _ dark: RGBA, _ light: RGBA, _ random: inout Random) {
        let dome = shape { path in
            path.move(to: CGPoint(x: 6, y: 56))
            path.addCurve(to: CGPoint(x: 58, y: 56), control1: CGPoint(x: 6, y: 20), control2: CGPoint(x: 58, y: 20))
        }
        context.shaded(dome, [light, dark, dark.mixed(with: .black, 0.6)], from: CGPoint(x: 26, y: 28), to: CGPoint(x: 38, y: 58)) {
            for i in 0..<11 {
                // Winding grooves follow the dome.
                let across = Double(i) / 10 * 2 - 1
                let groove = shape { path in
                    for step in 0...22 {
                        let t = Double(step) / 22, wobble = 1.3 * sin(t * 20 + Double(i) * 2.1)
                        let p = CGPoint(x: 32 + across * 27 * sin(t * .pi * 0.5 + 0.15) + wobble, y: 28 + t * 30)
                        if step == 0 { path.move(to: p) } else { path.addLine(to: p) }
                    }
                }
                context.addPath(groove)
                context.setStrokeColor(dark.mixed(with: .black, 0.55).cgColor)
                context.setLineWidth(1)
                context.strokePath()
                context.translateBy(x: -0.9, y: 0)
                context.addPath(groove)
                context.setStrokeColor(light.mixed(with: .white, 0.2).cgColor.copy(alpha: 0.55)!)
                context.setLineWidth(0.6)
                context.strokePath()
                context.translateBy(x: 0.9, y: 0)
            }
        }
    }

    private static func tubes(_ context: CGContext, _ dark: RGBA, _ light: RGBA, _ random: inout Random) {
        for (x, top, width) in [(22.0, 26.0, 8.0), (43, 22, 8.5), (32, 10, 10), (14, 38, 6.5), (51, 37, 7)] {
            let lean = (x - 32) * 0.22
            let tube = shape { path in
                path.addLines(between: [CGPoint(x: x - width * 0.38, y: 56), CGPoint(x: x + lean - width / 2, y: top), CGPoint(x: x + lean + width / 2, y: top), CGPoint(x: x + width * 0.38, y: 56)])
                path.closeSubpath()
            }
            context.shaded(tube, [dark, light, dark, dark.mixed(with: .black, 0.6)], from: CGPoint(x: x + lean - width / 2, y: 0), to: CGPoint(x: x + lean + width / 2, y: 0)) {
                for _ in 0..<14 { context.disc(x + Double(random.float(-6...6)), Double(random.float(Float(top)...56)), 1, 1.6, dark.mixed(with: .black, 0.4)) }
            }
            context.disc(x + lean, top, width * 1.06, width * 0.44, light.mixed(with: .white, 0.25))
            context.disc(x + lean, top + 0.3, width * 0.72, width * 0.26, dark.mixed(with: .black, 0.75))
        }
    }

    private static func plates(_ context: CGContext, _ dark: RGBA, _ light: RGBA, _ random: inout Random) {
        context.line(CGPoint(x: 32, y: 56), CGPoint(x: 31, y: 24), 5, dark.mixed(with: .black, 0.5))
        for (y, width, x) in [(46.0, 34.0, 38.0), (37, 44, 27), (28, 38, 37), (19, 40, 29)] {
            let plate = shape { path in
                path.move(to: CGPoint(x: x - width / 2, y: y - 2.5))
                path.addQuadCurve(to: CGPoint(x: x + width / 2, y: y - 2), control: CGPoint(x: x, y: y - 7))
                path.addQuadCurve(to: CGPoint(x: x - width / 2, y: y - 2.5), control: CGPoint(x: x, y: y + 8))
            }
            context.shaded(plate, [light, dark, dark.mixed(with: .black, 0.65)], from: CGPoint(x: 0, y: y - 5), to: CGPoint(x: 0, y: y + 3)) {
                for _ in 0..<36 { context.disc(x + Double(random.float(-0.5...0.5)) * width, y - Double(random.float(1...4.5)), 0.9, 0.7, light.mixed(with: .white, 0.4)) }
            }
        }
    }

    private static func bubbles(_ context: CGContext, _ dark: RGBA, _ light: RGBA, _ random: inout Random) {
        let discs = (0..<74).map { _ -> (Double, Double, Double) in
            let angle = Double(random.float(0...3.14)), reach = sqrt(Double(random.float()))
            return (32 + cos(angle) * reach * 24, 54 - sin(angle) * reach * 27, Double(random.float(4...7)))
        }
        for (x, y, size) in discs.sorted(by: { $0.1 < $1.1 }) {
            let level = (54 - y) / 27
            context.disc(x, y, size, size, dark.mixed(with: .black, 0.5 - 0.3 * level))
            context.disc(x - size * 0.06, y - size * 0.08, size * 0.82, size * 0.82, dark.mixed(with: light, 0.25 + 0.5 * level))
            context.disc(x - size * 0.16, y - size * 0.2, size * 0.36, size * 0.32, light.mixed(with: .white, 0.5))
        }
    }
}

private enum Lily {
    /// Three leaves and a flower, from above.
    static func paint(_ context: CGContext, _ index: Int) {
        let center = CGPoint(x: 36, y: 36)
        if index == 3 {
            for (count, length, width, dark, light) in [(10, 25.0, 9.0, RGBA(0.85, 0.35, 0.6), RGBA(1, 0.78, 0.88)), (8, 19, 8, RGBA(0.92, 0.5, 0.72), RGBA(1, 0.88, 0.94)), (6, 12, 6, RGBA(0.98, 0.7, 0.84), RGBA(1, 0.97, 0.98))] {
                for i in 0..<count {
                    context.saveGState()
                    context.translateBy(x: center.x, y: center.y)
                    context.rotate(by: (Double(i) + Double(count) * 0.07) / Double(count) * 2 * .pi)
                    let petal = shape { path in
                        path.move(to: .zero)
                        path.addQuadCurve(to: CGPoint(x: length, y: 0), control: CGPoint(x: length * 0.6, y: -width))
                        path.addQuadCurve(to: .zero, control: CGPoint(x: length * 0.6, y: width))
                    }
                    context.shaded(petal, [dark, light, light.mixed(with: dark, 0.4)], from: .zero, to: CGPoint(x: length, y: 0)) {
                        for side in [-0.5, 0, 0.5] { context.line(.zero, CGPoint(x: length, y: side * 5), 0.4, dark.mixed(with: .white, 0.2)) }
                    }
                    context.addPath(petal)
                    context.setStrokeColor(CGColor(srgbRed: 0.5, green: 0.1, blue: 0.3, alpha: 0.35))
                    context.setLineWidth(0.5)
                    context.strokePath()
                    context.restoreGState()
                }
            }
            for i in 0..<22 {
                let angle = Double(i) * 2.4, reach = 0.95 * sqrt(Double(i))
                context.disc(center.x + cos(angle) * reach, center.y + sin(angle) * reach, 1.5, 1.5, RGBA(1, 0.78 + 0.1 * Double(i % 2), 0.2))
            }
            return
        }
        let radius = [33.0, 29, 31][index], notch = [0.5, 2.4, 4.4][index]
        let leaf = shape { path in
            path.move(to: center)
            path.addArc(center: center, radius: radius, startAngle: notch + 0.14, endAngle: notch - 0.14 + 2 * .pi, clockwise: false)
            path.closeSubpath()
        }
        let tint = [RGBA(0.24, 0.52, 0.2), RGBA(0.36, 0.58, 0.18), RGBA(0.2, 0.46, 0.27)][index]
        context.shaded(leaf, [tint.mixed(with: .white, 0.2), tint, tint.mixed(with: .black, 0.45)], from: CGPoint(x: 12, y: 8), to: CGPoint(x: 62, y: 66)) {
            for i in 0..<17 {
                let angle = notch + Double(i + 1) / 18 * 2 * .pi, fork = CGPoint(x: center.x + cos(angle) * radius * 0.62, y: center.y + sin(angle) * radius * 0.62)
                context.line(center, fork, 0.9, tint.mixed(with: .white, 0.38))
                for side in [-0.12, 0.12] {
                    context.line(fork, CGPoint(x: center.x + cos(angle + side) * radius, y: center.y + sin(angle + side) * radius), 0.55, tint.mixed(with: .white, 0.3))
                }
            }
        }
        context.addPath(leaf)
        context.setStrokeColor(RGBA(0.62, 0.34, 0.24).mixed(with: tint, 0.4).cgColor)
        context.setLineWidth(1.2)
        context.strokePath()
        // A few drops of water lie on the leaf.
        for (x, y, size) in [(24.0, 26.0, 3.4), (47, 45, 2.6), (30, 49, 2)] {
            context.disc(x, y, size, size, RGBA(0.85, 1, 0.9, 0.35))
            context.disc(x - size * 0.16, y - size * 0.18, size * 0.35, size * 0.35, RGBA(1, 1, 1, 0.9))
        }
    }
}

private enum Turtle {
    /// 0 is the shell with head and tail, 1 a front flipper, 2 a hind flipper; flippers hang from (32, 6).
    static func paint(_ context: CGContext, _ index: Int) {
        let skin = RGBA(0.42, 0.52, 0.3), pale = RGBA(0.82, 0.84, 0.6)
        guard index == 0 else {
            let length = index == 1 ? 36.0 : 19, width = index == 1 ? 9.0 : 7
            let flipper = shape { path in
                path.move(to: CGPoint(x: 28, y: 5))
                path.addCurve(to: CGPoint(x: 32 - length * 0.42, y: 5 + length), control1: CGPoint(x: 27 - width * 0.3, y: 5 + length * 0.35), control2: CGPoint(x: 25 - width * 0.3, y: 5 + length * 0.75))
                path.addCurve(to: CGPoint(x: 37, y: 6), control1: CGPoint(x: 32 + width * 0.7, y: 5 + length * 0.85), control2: CGPoint(x: 38 + width * 0.3, y: 5 + length * 0.4))
                path.closeSubpath()
            }
            context.shaded(flipper, [skin.mixed(with: .white, 0.15), skin.mixed(with: .black, 0.35)], from: CGPoint(x: 38, y: 5), to: CGPoint(x: 20, y: 36)) {
                spots(context, seed: UInt64(index + 4), x: 14...42, y: 5...42, count: 60, pale)
            }
            return
        }
        // Tail, neck and head behind the shell.
        context.disc(8.5, 27, 8, 3.4, skin.mixed(with: .black, 0.2))
        let head = shape { path in
            path.move(to: CGPoint(x: 44, y: 21))
            path.addCurve(to: CGPoint(x: 62, y: 20.5), control1: CGPoint(x: 49, y: 15), control2: CGPoint(x: 60, y: 13.5))
            path.addCurve(to: CGPoint(x: 45, y: 28), control1: CGPoint(x: 61.5, y: 26), control2: CGPoint(x: 52, y: 28))
        }
        context.shaded(head, [skin.mixed(with: .white, 0.25), skin, pale], from: CGPoint(x: 0, y: 14.5), to: CGPoint(x: 0, y: 28)) {
            spots(context, seed: 2, x: 46...60, y: 14...22, count: 24, pale)
        }
        context.disc(57, 19, 2.4, 2.4, RGBA(0.03, 0.03, 0.03))
        context.disc(57.4, 18.5, 0.8, 0.8, .white)
        context.line(CGPoint(x: 61.6, y: 21.8), CGPoint(x: 57.5, y: 23), 0.5, RGBA(0.1, 0.12, 0.05))
        let belly = shape { path in
            path.move(to: CGPoint(x: 9, y: 27))
            path.addCurve(to: CGPoint(x: 48, y: 26.5), control1: CGPoint(x: 18, y: 34), control2: CGPoint(x: 42, y: 34))
        }
        context.shaded(belly, [pale, pale.mixed(with: .black, 0.45)], from: CGPoint(x: 0, y: 26), to: CGPoint(x: 0, y: 32))
        let shell = shape { path in
            path.move(to: CGPoint(x: 5.5, y: 27.5))
            path.addCurve(to: CGPoint(x: 49.5, y: 25.5), control1: CGPoint(x: 14, y: 6.5), control2: CGPoint(x: 41, y: 7))
            path.addCurve(to: CGPoint(x: 5.5, y: 27.5), control1: CGPoint(x: 42, y: 30.5), control2: CGPoint(x: 18, y: 31))
        }
        context.shaded(shell, [RGBA(0.62, 0.5, 0.24), RGBA(0.4, 0.27, 0.12), RGBA(0.2, 0.13, 0.08)], from: CGPoint(x: 30, y: 10), to: CGPoint(x: 26, y: 31)) {
            // Plates: a row along the back and one below it, each with a pale seam and rays.
            let seam = RGBA(0.9, 0.8, 0.48, 0.75)
            for i in 0..<6 {
                let x = 9 + Double(i) * 7.6
                context.line(CGPoint(x: x + 2, y: 8), CGPoint(x: x + (i % 2 == 0 ? 0.6 : -0.6), y: 19), 0.8, seam)
                context.line(CGPoint(x: x + 3.6, y: 19.5), CGPoint(x: x + 2.4, y: 31), 0.8, seam)
                for ray in -2...2 { context.line(CGPoint(x: x + 5, y: 13), CGPoint(x: x + 5 + Double(ray) * 1.7, y: 18), 0.4, RGBA(0.95, 0.75, 0.35, 0.4)) }
            }
            context.setStrokeColor(seam.cgColor)
            context.setLineWidth(0.8)
            context.move(to: CGPoint(x: 6, y: 22.5))
            context.addQuadCurve(to: CGPoint(x: 49, y: 21), control: CGPoint(x: 28, y: 15.5))
            context.strokePath()
        }
        context.setStrokeColor(RGBA(0.95, 0.85, 0.55, 0.7).cgColor)
        context.setLineWidth(0.9)
        context.move(to: CGPoint(x: 6, y: 27.4))
        context.addCurve(to: CGPoint(x: 49, y: 25.8), control1: CGPoint(x: 18, y: 31), control2: CGPoint(x: 42, y: 30.5))
        context.strokePath()
    }

    private static func spots(_ context: CGContext, seed: UInt64, x: ClosedRange<Float>, y: ClosedRange<Float>, count: Int, _ light: RGBA) {
        var random = Random(seed: seed)
        for _ in 0..<count {
            let size = Double(random.float(1.4...3))
            context.disc(Double(random.float(x)), Double(random.float(y)), size, size * 0.8, RGBA(0.2, 0.24, 0.12, 0.6))
        }
        context.setBlendMode(.normal)
        for _ in 0..<count / 3 { context.disc(Double(random.float(x)), Double(random.float(y)), 0.8, 0.7, light) }
    }
}

private enum Ray {
    /// A manta seen a little from above, flying to the right. The wing tips lag behind the wing.
    static func paint(_ context: CGContext, _ phase: Double) {
        let root = sin(phase * 2 * .pi), tip = sin(phase * 2 * .pi - 1), m = 31.0
        let back = RGBA(0.12, 0.2, 0.3), pale = RGBA(0.75, 0.86, 0.92)
        context.setStrokeColor(back.cgColor)
        context.setLineWidth(1.1)
        context.move(to: CGPoint(x: 28, y: m))
        context.addQuadCurve(to: CGPoint(x: 1, y: m + 2 - 2 * root), control: CGPoint(x: 14, y: m - 1 + root))
        context.strokePath()
        // The far wing first, foreshortened and in shade.
        for (side, reach, light) in [(-1.0, 19.0, 0.0), (1, 25, 1)] {
            let lift = side < 0 ? 1.0 : 0.85
            let end = CGPoint(x: 38 - 4 * tip, y: m + side * reach * (0.86 + 0.12 * root) - 9.5 * tip * lift)
            let bend = CGPoint(x: 56, y: m + side * reach * 0.56 - 7 * root * lift)
            let wing = shape { path in
                path.move(to: CGPoint(x: 80, y: m))
                path.addCurve(to: end, control1: CGPoint(x: 73, y: m + side * 5), control2: bend)
                path.addCurve(to: CGPoint(x: 25, y: m), control1: CGPoint(x: 42, y: (end.y + m) / 2 + side * 1.5), control2: CGPoint(x: 34, y: m + side * 3.6))
                path.closeSubpath()
            }
            context.shaded(wing, [back.mixed(with: .white, 0.18 + 0.12 * light), back, back.mixed(with: .black, 0.3)], from: CGPoint(x: 70, y: m), to: CGPoint(x: end.x + 4, y: end.y)) {
                context.disc(60, m + side * 6, 16, 5, pale.mixed(with: back, 0.35))
                for i in 0..<6 { context.disc(50 - Double(i) * 3, m + side * (4 + Double(i % 3) * 2.4), 1.3, 1, RGBA(0.8, 0.9, 1, 0.55)) }
            }
            context.addPath(wing)
            context.setStrokeColor(pale.cgColor.copy(alpha: 0.35)!)
            context.setLineWidth(0.6)
            context.strokePath()
        }
        // Body ridge, head fins and eye.
        context.shaded(shape { $0.addEllipse(in: CGRect(x: 30, y: m - 5.4, width: 51, height: 10.8)) }, [back.mixed(with: .white, 0.34), back, back.mixed(with: .black, 0.25)], from: CGPoint(x: 0, y: m - 6), to: CGPoint(x: 0, y: m + 6))
        for side in [-1.0, 1] {
            let horn = shape { path in
                path.move(to: CGPoint(x: 76, y: m + side * 3.6))
                path.addQuadCurve(to: CGPoint(x: 90, y: m + side * 3.4), control: CGPoint(x: 85, y: m + side * 7))
                path.addQuadCurve(to: CGPoint(x: 78, y: m + side * 1.4), control: CGPoint(x: 84, y: m + side * 2.4))
            }
            context.shaded(horn, [back.mixed(with: .white, 0.25), back.mixed(with: .black, 0.2)], from: CGPoint(x: 0, y: m - 6), to: CGPoint(x: 0, y: m + 6))
        }
        context.disc(75, m + 4.2, 1.8, 1.8, RGBA(0.01, 0.01, 0.02))
        context.disc(75.3, m + 3.8, 0.6, 0.6, .white)
    }
}
