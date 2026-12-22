import CoreGraphics
import Foundation

/// Paints single leaves, stem at the bottom and tip at the top, in three colorings each.
@MainActor
struct LeavesPictures {
    enum Species: Int, CaseIterable {
        case maple, oak, birch, ginkgo, sakura, blossom
    }

    static let variants = 3
    private static let size = 96

    var colors: [RGBA]
    var petal: RGBA

    func sheet() -> SpriteSheet {
        SpriteSheet(count: Species.allCases.count * Self.variants, width: Self.size, height: Self.size) { context, index in
            context.setLineCap(.round)
            context.setLineJoin(.round)
            let variant = index % Self.variants, color = colors[variant]
            var random = Random(seed: UInt64(index) + 3)
            switch Species(rawValue: index / Self.variants)! {
            case .maple: paintMaple(context, color, &random)
            case .oak: paintOak(context, color, &random)
            case .birch: paintBirch(context, color, &random)
            case .ginkgo: paintGinkgo(context, color)
            case .sakura: paintPetal(context, variant)
            case .blossom: paintBlossom(context, variant)
            }
        }
    }

    /// Leaf coordinates: x to the right, y up, about -1...1.
    private func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: 48 + x * 43, y: 48 - y * 43) }

    private func paintStem(_ context: CGContext, from y: Double, _ color: RGBA) {
        let stem = CGPath.make { $0.move(to: point(0, y)); $0.addQuadCurve(to: point(0.05, -0.97), control: point(-0.05, (y - 1) / 2)) }
        context.stroke(stem, color.darker(0.45), width: 3.2)
        context.stroke(stem, color.lighter(0.1), width: 1.2)
    }

    /// Color runs from the ribs to the rim, with freckles and a dark outline.
    private func paintBlade(_ context: CGContext, _ blade: CGPath, _ color: RGBA, heart: CGPoint, _ random: inout Random) {
        let glow = color.mixed(with: RGBA(1, 0.86, 0.35), 0.42)
        context.fill(blade, [glow, color.lighter(0.06), color, color.darker(0.30)], around: heart, radius: 50)
        context.saveGState()
        context.addPath(blade)
        context.clip()
        // One half lies in the shade of the fold.
        context.setFillColor(RGBA(0, 0, 0, 0.13).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 48, height: 96))
        for _ in 0..<26 {
            context.dot(CGFloat(random.float(6...90)), CGFloat(random.float(6...80)), CGFloat(random.float(0.6...2.2)), (random.chance(0.6) ? color.darker(0.5) : glow).faded(Double(random.float(0.12...0.4))))
        }
        context.restoreGState()
        context.stroke(blade, color.darker(0.5).faded(0.8), width: 1.4)
    }

    /// Ribs: a dark groove with a light ridge beside it.
    private func paintVeins(_ context: CGContext, _ lines: [(CGPoint, CGPoint)], _ color: RGBA, width: CGFloat) {
        for (from, to) in lines {
            let control = CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2 + abs(to.x - from.x) * 0.08)
            func curve(_ dx: CGFloat) -> CGPath { .make { $0.move(to: CGPoint(x: from.x + dx, y: from.y)); $0.addQuadCurve(to: to, control: CGPoint(x: control.x + dx, y: control.y)) } }
            context.stroke(curve(0.9), color.darker(0.45).faded(0.55), width: width)
            context.stroke(curve(0), color.lighter(0.5).faded(0.85), width: width * 0.7)
        }
    }

    private func paintMaple(_ context: CGContext, _ color: RGBA, _ random: inout Random) {
        let half: [(Double, Double)] = [
            (0.09, 0.76), (0.22, 0.79), (0.17, 0.56), (0.19, 0.36), (0.36, 0.52), (0.44, 0.68), (0.54, 0.60), (0.86, 0.66), (0.74, 0.44), (0.84, 0.30),
            (0.60, 0.24), (0.44, 0.08), (0.62, 0.06), (0.78, -0.12), (0.54, -0.16), (0.48, -0.30), (0.26, -0.24), (0.10, -0.30),
        ]
        paintStem(context, from: -0.24, color.darker(0.1))
        let blade = CGPath.make {
            $0.move(to: point(0, 0.99))
            for (x, y) in half { $0.addLine(to: point(x, y)) }
            $0.addLine(to: point(0, -0.24))
            for (x, y) in half.reversed() { $0.addLine(to: point(-x, y)) }
            $0.closeSubpath()
        }
        paintBlade(context, blade, color, heart: point(0, -0.05), &random)
        let hub = point(0, -0.22)
        var veins = [(hub, point(0, 0.88))]
        for side in [-1.0, 1] {
            veins += [(hub, point(side * 0.74, 0.58)), (hub, point(side * 0.62, -0.10))]
            veins += [(point(0, 0.22), point(side * 0.13, 0.46)), (point(0, 0.46), point(side * 0.15, 0.68)), (point(side * 0.36, 0.17), point(side * 0.66, 0.28)), (point(side * 0.38, 0.20), point(side * 0.40, 0.52))]
        }
        paintVeins(context, veins, color, width: 1.7)
    }

    private func paintOak(_ context: CGContext, _ color: RGBA, _ random: inout Random) {
        func rim(_ t: Double) -> Double {
            let lobes = 0.70 + 0.30 * cos(2 * .pi * (4.2 * t + 0.42))
            return 0.60 * pow(max(0, sin(.pi * pow(t, 1.18))), 0.62) * lobes
        }
        let steps = stride(from: 0.0, through: 1, by: 0.02)
        paintStem(context, from: -0.62, color.darker(0.1))
        let blade = CGPath.make {
            $0.addLines(between: steps.map { point(rim($0), 0.97 - 1.62 * (1 - $0) * 1) } + steps.reversed().map { point(-rim($0), 0.97 - 1.62 * (1 - $0)) })
            $0.closeSubpath()
        }
        paintBlade(context, blade, color, heart: point(0, 0.1), &random)
        var veins = [(point(0, -0.66), point(0, 0.86))]
        for k in 0..<4 { for side in [-1.0, 1] {
            let y = -0.42 + Double(k) * 0.33
            veins.append((point(0, y), point(side * (0.40 - Double(abs(k - 2)) * 0.07), y + 0.27)))
        } }
        paintVeins(context, veins, color, width: 1.6)
    }

    private func paintBirch(_ context: CGContext, _ color: RGBA, _ random: inout Random) {
        paintStem(context, from: -0.55, color.darker(0.1))
        let count = 13
        func rim(_ t: Double) -> Double { 0.62 * pow(sin(.pi * pow(t, 0.60)), 0.9) }
        let blade = CGPath.make {
            $0.move(to: point(0, -0.58))
            for side in [1.0, -1] {
                for i in 1...count {
                    // Saw teeth that point towards the tip.
                    let k = side > 0 ? i : count - i, t = Double(k) / Double(count), y = -0.58 + t * 1.54
                    $0.addLine(to: point(side * (rim(t) + 0.045), y + 0.03))
                    $0.addLine(to: point(side * max(0, rim(t) - 0.02), y + (side > 0 ? 0.045 : -0.02)))
                }
            }
            $0.closeSubpath()
        }
        paintBlade(context, blade, color, heart: point(0, -0.05), &random)
        var veins = [(point(0, -0.6), point(0, 0.86))]
        for k in 0..<6 { for side in [-1.0, 1] {
            let y = -0.44 + Double(k) * 0.2
            veins.append((point(0, y), point(side * rim(0.16 + Double(k) * 0.14) * 0.86, y + 0.24)))
        } }
        paintVeins(context, veins, color, width: 1.3)
    }

    private func paintGinkgo(_ context: CGContext, _ color: RGBA) {
        let hub = point(0, -0.42)
        paintStem(context, from: -0.40, color.darker(0.05))
        let blade = CGPath.make {
            $0.move(to: hub)
            $0.addQuadCurve(to: point(-0.93, 0.30), control: point(-0.42, -0.20))
            for i in 0...30 {
                let t = Double(i) / 30, a = .pi * (0.842 - 0.684 * t), split = 0.42 * exp(-pow((t - 0.5) / 0.035, 2))
                let r = (1.13 + 0.09 * sin(.pi * t) + 0.018 * sin(t * 46)) - split
                $0.addLine(to: point(cos(a) * r * 0.92, -0.42 + sin(a) * r * 1.12))
            }
            $0.addQuadCurve(to: hub, control: point(0.42, -0.20))
        }
        context.fill(blade, [color.mixed(with: RGBA(0.62, 0.72, 0.25), 0.35), color, color.lighter(0.22), color.darker(0.12)], around: hub, radius: 60)
        context.saveGState()
        context.addPath(blade)
        context.clip()
        context.setFillColor(RGBA(0, 0, 0, 0.09).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 48, height: 96))
        for i in 0..<34 {
            let a = .pi * (0.85 - 0.70 * Double(i) / 33)
            context.stroke(.make { $0.move(to: hub); $0.addLine(to: point(cos(a) * 1.3, -0.42 + sin(a) * 1.4)) }, (i % 2 == 0 ? color.darker(0.4) : color.lighter(0.5)).faded(0.42), width: 0.9)
        }
        context.restoreGState()
        context.stroke(blade, color.darker(0.4).faded(0.8), width: 1.3)
    }

    /// One cherry petal with the small notch at its tip.
    private func petalPath(length: Double, width: Double, notch: Double) -> CGPath {
        .make {
            $0.move(to: .zero)
            $0.addCurve(to: CGPoint(x: width * 0.28, y: -length), control1: CGPoint(x: width * 0.72, y: -length * 0.22), control2: CGPoint(x: width * 0.86, y: -length * 0.92))
            $0.addLine(to: CGPoint(x: 0, y: -length + notch))
            $0.addLine(to: CGPoint(x: -width * 0.28, y: -length))
            $0.addCurve(to: .zero, control1: CGPoint(x: -width * 0.86, y: -length * 0.92), control2: CGPoint(x: -width * 0.72, y: -length * 0.22))
        }
    }

    private func paintPetal(_ context: CGContext, _ variant: Int) {
        let color = [petal, petal.lighter(0.45), petal.darker(0.08)][variant]
        context.saveGState()
        context.translateBy(x: 48, y: 84)
        let path = petalPath(length: 74, width: 58, notch: 11)
        context.fill(path, [color.mixed(with: RGBA(0.90, 0.25, 0.45), 0.5), color, color.lighter(0.45), color.lighter(0.25)], around: .zero, radius: 80)
        for i in -3...3 {
            context.stroke(.make { $0.move(to: .zero); $0.addQuadCurve(to: CGPoint(x: Double(i) * 6.5, y: -58), control: CGPoint(x: Double(i) * 5.5, y: -26)) }, color.darker(0.22).faded(0.35), width: 0.9)
        }
        context.stroke(path, color.darker(0.28).faded(0.5), width: 1)
        context.restoreGState()
    }

    private func paintBlossom(_ context: CGContext, _ variant: Int) {
        let color = [petal, petal.lighter(0.4), petal.darker(0.1)][variant], center = CGPoint(x: 48, y: 48)
        for i in [0, 2, 4, 1, 3] {
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.rotate(by: Double(i) / 5 * 2 * .pi + Double(variant) * 0.4)
            let path = petalPath(length: 43, width: 40, notch: 7)
            context.fill(path, [color.mixed(with: RGBA(0.88, 0.20, 0.42), 0.6), color, color.lighter(0.5)], around: .zero, radius: 44)
            context.stroke(path, color.darker(0.32).faded(0.6), width: 1)
            context.restoreGState()
        }
        for i in 0..<14 {
            let a = Double(i) * 0.449, r = i % 2 == 0 ? 17.0 : 12, end = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
            context.stroke(.make { $0.move(to: center); $0.addLine(to: end) }, RGBA(1, 0.92, 0.95, 0.8), width: 0.9)
            context.dot(end.x, end.y, 1.9, RGBA(0.98, 0.78, 0.28))
        }
        context.dot(48, 48, 3.5, RGBA(0.78, 0.25, 0.42))
    }

    // MARK: Robin

    /// 0 standing, 1 pecking, 2 and 3 flying with wings up and down. Faces right.
    static func robin() -> SpriteSheet {
        SpriteSheet(count: 4, width: 96, height: 80) { context, pose in
            context.setLineCap(.round)
            let brown = RGBA(0.42, 0.33, 0.24), red = RGBA(0.91, 0.39, 0.13), belly = RGBA(0.90, 0.86, 0.80), leg = RGBA(0.38, 0.22, 0.14)
            let isFlying = pose > 1
            if !isFlying {
                for x in [42.0, 50] {
                    context.stroke(.make { $0.move(to: CGPoint(x: x, y: 56)); $0.addLine(to: CGPoint(x: x + 2, y: 74)); $0.addLine(to: CGPoint(x: x + 9, y: 75)); $0.move(to: CGPoint(x: x + 2, y: 74)); $0.addLine(to: CGPoint(x: x - 4, y: 75)) }, leg, width: 2)
                }
            }
            context.saveGState()
            context.translateBy(x: 46, y: 44)
            context.rotate(by: pose == 1 ? 0.62 : isFlying ? 0.12 : -0.12)
            let tail = CGPath.make { $0.addLines(between: [CGPoint(x: -16, y: 2), CGPoint(x: -43, y: 9), CGPoint(x: -41, y: 15), CGPoint(x: -14, y: 11)]); $0.closeSubpath() }
            context.fill(tail, [brown, brown.darker(0.45)], from: CGPoint(x: 0, y: 2), to: CGPoint(x: 0, y: 15))
            let body = CGPath.make {
                $0.move(to: CGPoint(x: -22, y: 6))
                $0.addCurve(to: CGPoint(x: 12, y: -26), control1: CGPoint(x: -14, y: -10), control2: CGPoint(x: -4, y: -24))
                $0.addCurve(to: CGPoint(x: 31, y: -14), control1: CGPoint(x: 23, y: -28), control2: CGPoint(x: 31, y: -23))
                $0.addCurve(to: CGPoint(x: 4, y: 18), control1: CGPoint(x: 32, y: 4), control2: CGPoint(x: 20, y: 18))
                $0.addCurve(to: CGPoint(x: -22, y: 6), control1: CGPoint(x: -8, y: 18), control2: CGPoint(x: -18, y: 13))
            }
            context.fill(body, [brown.lighter(0.22), brown, belly.darker(0.08), belly.darker(0.3)], from: CGPoint(x: 0, y: -26), to: CGPoint(x: 0, y: 19))
            context.saveGState()
            context.addPath(body)
            context.clip()
            context.fill(CGPath(ellipseIn: CGRect(x: 6, y: -23, width: 32, height: 34), transform: nil), [red.lighter(0.25), red, red.darker(0.2)], around: CGPoint(x: 24, y: -10), radius: 20)
            context.restoreGState()
            context.dot(19, -18, 2.8, RGBA(0.05, 0.04, 0.04))
            context.dot(20, -19, 0.9, .white)
            context.fill(.make { $0.addLines(between: [CGPoint(x: 30, y: -19), CGPoint(x: 41, y: -14.5), CGPoint(x: 30, y: -13)]); $0.closeSubpath() }, [RGBA(0.42, 0.36, 0.30), RGBA(0.18, 0.15, 0.13)], from: CGPoint(x: 0, y: -19), to: CGPoint(x: 0, y: -13))
            let wing = CGPath.make {
                switch pose {
                case 2: $0.move(to: CGPoint(x: 10, y: -8)); $0.addCurve(to: CGPoint(x: -26, y: -40), control1: CGPoint(x: 2, y: -28), control2: CGPoint(x: -12, y: -38)); $0.addCurve(to: CGPoint(x: -10, y: 0), control1: CGPoint(x: -26, y: -22), control2: CGPoint(x: -20, y: -8))
                case 3: $0.move(to: CGPoint(x: 10, y: -8)); $0.addCurve(to: CGPoint(x: -22, y: 32), control1: CGPoint(x: 6, y: 14), control2: CGPoint(x: -8, y: 28)); $0.addCurve(to: CGPoint(x: -12, y: -6), control1: CGPoint(x: -24, y: 16), control2: CGPoint(x: -20, y: 2))
                default: $0.move(to: CGPoint(x: 9, y: -9)); $0.addCurve(to: CGPoint(x: -30, y: 8), control1: CGPoint(x: -2, y: -16), control2: CGPoint(x: -18, y: -4)); $0.addCurve(to: CGPoint(x: 9, y: -9), control1: CGPoint(x: -10, y: 12), control2: CGPoint(x: 8, y: 8))
                }
                $0.closeSubpath()
            }
            context.fill(wing, [brown.lighter(0.12), brown.darker(0.35)], from: CGPoint(x: 6, y: -10), to: CGPoint(x: -22, y: 10))
            context.saveGState()
            context.addPath(wing)
            context.clip()
            for i in 0..<5 {
                let y = Double(i) * 4 - 8
                context.stroke(.make { $0.move(to: CGPoint(x: 8, y: -8)); $0.addLine(to: CGPoint(x: -30, y: pose == 2 ? y - 34 + Double(i) * 6 : pose == 3 ? y + 30 : y + 8)) }, brown.lighter(0.35).faded(0.55), width: 0.9)
            }
            context.restoreGState()
            context.restoreGState()
        }
    }
}
