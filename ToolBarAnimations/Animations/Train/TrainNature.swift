import AppKit

/// Pictures of trees and buildings beside the line. Every picture stands on the lower edge of a
/// square 48 units wide and comes with a second one that holds its lit windows.
@MainActor
enum TrainNature {
    enum Picture: Int32, CaseIterable, Sendable {
        case pine, tallPine, snowPine, round, poplar, birch, bush, golden, red, bare, palm, cactus, scrub, boulder
        case chalet, snowChalet, cabin, house, church, snowChurch, barn, windmill, lighthouse, cottage, adobe, waterTower, windPump
    }

    static func sheet(_ pictures: [Picture]) -> SpriteSheet {
        SpriteSheet(count: pictures.count * 2, width: 96, height: 96) { context, i in
            context.scaleBy(x: 2, y: 2)
            draw(pictures[i / 2], TrainPen(context: context, isLights: i % 2 == 1))
        }
    }

    private static func draw(_ picture: Picture, _ pen: TrainPen) {
        var random = Random(seed: UInt64(picture.rawValue) + 3)
        let white = RGBA(0.94, 0.97, 1)
        switch picture {
        case .pine, .tallPine, .snowPine:
            guard !pen.isLights else { return }
            let isTall = picture == .tallPine, top = isTall ? 2.0 : 9, half = isTall ? 7.5 : 9.5
            pen.box(23.1, 40, 1.8, 8, RGBA(0.30, 0.21, 0.15))
            let tiers = isTall ? 9 : 7
            for tier in 0..<tiers {
                let t = Double(tier) / Double(tiers - 1), y = top + (42 - top) * t, wide = 1.6 + half * pow(t, 0.9)
                let green = RGBA(0.13, 0.29, 0.19).mixed(with: RGBA(0.08, 0.19, 0.15), t * 0.7)
                // Drooping branches with ragged tips.
                var edge: [(Double, Double)] = [(24, y - 5)]
                for side in [1.0, -1.0] {
                    let steps = 5
                    let run = (1...steps).map { step -> (Double, Double) in
                        let s = Double(step) / Double(steps)
                        return (24 + side * wide * s, y - 5 + 6.4 * s + (step % 2 == 0 ? 1.2 : 0) + Double(random.float(-0.4...0.4)))
                    }
                    edge += side > 0 ? run + [(24, y + 0.8)] : run.reversed()
                }
                pen.polygon(edge, green)
                pen.polygon([(24, y - 5), (24 - wide * 0.82, y + 0.8), (24 - wide * 0.25, y - 0.2)], green.mixed(with: RGBA(0.45, 0.58, 0.30), 0.42))
                if picture == .snowPine { pen.polygon([(24, y - 5.2), (24 - wide * 0.94, y + 0.9), (24 - wide * 0.5, y - 0.9), (24 + wide * 0.1, y - 1.4), (24 + wide * 0.75, y + 0.2)], white) }
            }
        case .round, .golden, .red, .birch, .poplar, .bush, .scrub:
            guard !pen.isLights else { return }
            let leaf: RGBA = switch picture {
            case .golden: RGBA(0.80, 0.52, 0.13)
            case .red: RGBA(0.66, 0.24, 0.11)
            case .birch: RGBA(0.52, 0.56, 0.22)
            case .poplar: RGBA(0.24, 0.40, 0.17)
            case .scrub: RGBA(0.46, 0.42, 0.24)
            default: RGBA(0.23, 0.40, 0.17)
            }
            let isLow = picture == .bush || picture == .scrub
            let middle = isLow ? 41.0 : picture == .poplar ? 23 : 21, rx = picture == .poplar ? 4.6 : isLow ? 9 : picture == .birch ? 7.5 : 11.5, ry = picture == .poplar ? 19 : isLow ? 5 : 12.5
            if !isLow {
                let bark = picture == .birch ? RGBA(0.82, 0.80, 0.74) : RGBA(0.32, 0.22, 0.16)
                pen.line(24, 47.5, 24, middle, 2, bark)
                pen.line(24, 36, 24 - rx * 0.45, middle + 4, 1.1, bark)
                pen.line(24, 34, 24 + rx * 0.5, middle + 2, 1.1, bark)
                if picture == .birch { for y in stride(from: 32.0, to: 46, by: 3) { pen.line(23.4, y, 24.4, y, 0.6, RGBA(0.2, 0.2, 0.2)) } }
            }
            // Clumps from the dark inside to the sunny outside.
            for i in 0..<70 {
                let layer = Double(i) / 70, a = Double(random.float(0...6.283)), r = Double(random.float(0...1)).squareRoot() * (1 - 0.12 * layer)
                let x = 24 + cos(a) * rx * r - layer * 1.4, y = middle + sin(a) * ry * r - layer * 1.6
                let light = 0.62 + 0.5 * layer + 0.25 * (-(x - 24) / rx - (y - middle) / ry) * layer
                let size = Double(random.float(1.7...3.4)) * (isLow ? 0.8 : 1)
                pen.oval(x, min(46, y), size, size * 0.85, leaf.mixed(with: light > 1 ? RGBA(1, 0.95, 0.6) : .black, min(0.6, abs(light - 1) * 0.75)))
            }
        case .bare:
            func branch(_ x: Double, _ y: Double, _ angle: Double, _ length: Double, _ width: Double) {
                let x1 = x + cos(angle) * length, y1 = y + sin(angle) * length
                pen.line(x, y, x1, y1, width, RGBA(0.27, 0.22, 0.21))
                pen.line(x - 0.2, y - 0.4, x1 - 0.2, y1 - 0.4, width * 0.4, white)
                guard length > 2.6 else { return }
                for _ in 0..<2 { branch(x1, y1, angle + Double(random.float(-0.75...0.75)), length * Double(random.float(0.62...0.82)), width * 0.66) }
            }
            branch(24, 48, -1.57, 11, 1.9)
        case .palm:
            var x = 20.0
            for i in 0..<12 {
                let next = 20 + 5.5 * pow(Double(i + 1) / 12, 1.7)
                pen.line(x, 47.5 - Double(i) * 2.7, next, 44.8 - Double(i) * 2.7, 2 - Double(i) * 0.06, RGBA(0.47, 0.37, 0.26).mixed(with: .black, i % 2 == 0 ? 0 : 0.18))
                x = next
            }
            for (i, angle) in [-2.9, -2.4, -1.9, -1.3, -0.8, -0.3, 0.1, 3.0].enumerated() {
                let green = RGBA(0.22, 0.42, 0.17).mixed(with: i % 2 == 0 ? RGBA(0.62, 0.68, 0.28) : .black, 0.25)
                var from = (25.5, 15.0)
                for s in 1...6 {
                    let t = Double(s) / 6, to = (25.5 + cos(angle) * 14 * t, 15 + sin(angle) * 11 * t + 11 * t * t)
                    pen.line(from.0, from.1, to.0, to.1, 2.3 * (1 - t) + 0.7, green)
                    pen.line(to.0, to.1, to.0 - cos(angle), to.1 + 2.6 * (1.2 - t), 0.8, green)
                    from = to
                }
            }
            pen.oval(25, 16.5, 1.4, 1.4, RGBA(0.36, 0.24, 0.12))
        case .cactus:
            let green = RGBA(0.30, 0.42, 0.23), light = RGBA(0.52, 0.60, 0.34)
            func stem(_ points: [(Double, Double)], _ width: Double) {
                for (a, b) in zip(points, points.dropFirst()) { pen.line(a.0, a.1, b.0, b.1, width, green) }
                for (a, b) in zip(points, points.dropFirst()) { pen.line(a.0 - width * 0.25, a.1, b.0 - width * 0.25, b.1, width * 0.22, light) }
            }
            stem([(24, 47), (24, 20)], 4.4)
            stem([(24, 36), (17, 36), (17, 27)], 3)
            stem([(24, 32), (31, 32), (31, 22)], 3)
        case .boulder:
            pen.polygon([(9, 48), (12, 40), (19, 36), (28, 37), (36, 42), (39, 48)], RGBA(0.60, 0.33, 0.21))
            pen.polygon([(12, 40), (19, 36), (28, 37), (24, 41), (16, 43)], RGBA(0.80, 0.50, 0.32))
            pen.polygon([(28, 37), (36, 42), (39, 48), (30, 48), (24, 41)], RGBA(0.42, 0.22, 0.16))
        case .chalet, .snowChalet, .cabin, .house, .cottage, .barn, .adobe:
            home(picture, pen)
        case .church, .snowChurch:
            let wall = RGBA(0.86, 0.82, 0.74), roof = picture == .church ? RGBA(0.42, 0.20, 0.16) : white
            pen.box(20, 34, 22, 14, wall)
            pen.box(36, 34, 6, 14, wall.mixed(with: .black, 0.25))
            pen.polygon([(18.5, 34.5), (24, 26), (38, 26), (43.5, 34.5)], roof)
            pen.box(10, 20, 10, 28, wall.mixed(with: .white, 0.2))
            pen.box(17, 20, 3, 28, wall.mixed(with: .black, 0.25))
            pen.polygon([(9, 20.5), (15, 3), (21, 20.5)], roof.mixed(with: .black, 0.15))
            pen.polygon([(9, 20.5), (15, 3), (14, 20.5)], roof)
            pen.line(15, 3, 15, 0.6, 0.6, RGBA(0.8, 0.68, 0.3))
            pen.oval(15, 25, 2, 2, RGBA(0.94, 0.92, 0.86))
            pen.line(15, 25, 15, 23.7, 0.4, .black)
            pen.window(13.6, 31, 2.6, 5)
            for x in [23.0, 28.5, 34] { pen.window(x, 37, 2, 5) }
        case .windmill:
            pen.polygon([(17, 48), (20, 22), (29, 22), (32, 48)], RGBA(0.84, 0.79, 0.70))
            pen.polygon([(26, 22), (29, 22), (32, 48), (27, 48)], RGBA(0.62, 0.57, 0.51))
            pen.polygon([(19, 22.5), (24.5, 15), (30, 22.5)], RGBA(0.40, 0.24, 0.17))
            for angle in [0.5, 2.07, 3.64, 5.21] {
                let c = cos(angle), s = sin(angle)
                pen.line(24.5, 20, 24.5 + c * 17, 20 + s * 17, 0.8, RGBA(0.33, 0.24, 0.18))
                for t in stride(from: 5.0, through: 16, by: 1.8) { pen.line(24.5 + c * t, 20 + s * t, 24.5 + c * t - s * 3.2, 20 + s * t + c * 3.2, 0.6, RGBA(0.86, 0.82, 0.74)) }
                pen.line(24.5 + c * 5 - s * 3.2, 20 + s * 5 + c * 3.2, 24.5 + c * 16 - s * 3.2, 20 + s * 16 + c * 3.2, 0.6, RGBA(0.86, 0.82, 0.74))
            }
            pen.window(22.6, 30)
            pen.window(22.4, 39, 2.6, 3)
        case .lighthouse:
            for i in 0..<5 {
                let y = 14 + Double(i) * 6.8, a = 3.6 + Double(i) * 0.7, b = a + 0.7
                pen.polygon([(24 - a, y), (24 + a, y), (24 + b, y + 6.8), (24 - b, y + 6.8)], i % 2 == 0 ? RGBA(0.92, 0.91, 0.88) : RGBA(0.74, 0.17, 0.14))
                pen.polygon([(24 + a * 0.35, y), (24 + a, y), (24 + b, y + 6.8), (24 + b * 0.35, y + 6.8)], RGBA(0, 0, 0, 0.22))
            }
            pen.box(19, 13, 10, 1.3, RGBA(0.2, 0.2, 0.22))
            pen.window(21.6, 8, 4.8, 5, frame: RGBA(0.2, 0.2, 0.22))
            pen.polygon([(20.4, 8), (24, 3.6), (27.6, 8)], RGBA(0.74, 0.17, 0.14))
            pen.box(29, 41, 11, 7, RGBA(0.90, 0.88, 0.84))
            pen.polygon([(28, 41.4), (31, 36.6), (38, 36.6), (41, 41.4)], RGBA(0.55, 0.22, 0.17))
            pen.window(33, 43)
        case .waterTower:
            for x in [15.0, 21, 27, 33] { pen.line(24 + (x - 24) * 0.8, 24, x, 48, 1, RGBA(0.36, 0.26, 0.19)) }
            pen.line(15.5, 45, 31, 26, 0.6, RGBA(0.36, 0.26, 0.19))
            pen.line(32.5, 45, 17, 26, 0.6, RGBA(0.36, 0.26, 0.19))
            pen.box(14, 10, 20, 15, RGBA(0.56, 0.38, 0.25))
            for x in stride(from: 14.0, to: 34, by: 2.5) { pen.line(x, 10, x, 25, 0.35, RGBA(0.33, 0.22, 0.15)) }
            pen.box(28, 10, 6, 15, RGBA(0, 0, 0, 0.25))
            for y in [13.0, 21] { pen.box(14, y, 20, 0.7, RGBA(0.24, 0.20, 0.18)) }
            pen.polygon([(12.5, 10.4), (24, 3), (35.5, 10.4)], RGBA(0.44, 0.24, 0.17))
        case .windPump:
            pen.line(24, 14, 19, 48, 0.8, RGBA(0.42, 0.42, 0.42))
            pen.line(24, 14, 29, 48, 0.8, RGBA(0.36, 0.36, 0.36))
            for y in [22.0, 30, 38] { pen.line(24 - (y - 14) * 0.147, y, 24 + (y + 8 - 14) * 0.147, y + 8, 0.5, RGBA(0.40, 0.40, 0.40)) }
            for i in 0..<12 {
                let a = Double(i) * .pi / 6
                pen.line(24 + cos(a) * 2, 13 + sin(a) * 2, 24 + cos(a) * 8, 13 + sin(a) * 8, 1.4, RGBA(0.74, 0.74, 0.72).mixed(with: .black, i % 2 == 0 ? 0 : 0.25))
            }
            pen.polygon([(25, 12.6), (35, 10), (35, 16), (25, 13.4)], RGBA(0.62, 0.22, 0.16))
        }
    }

    private static func home(_ picture: Picture, _ pen: TrainPen) {
        let white = RGBA(0.94, 0.97, 1)
        let (wall, roof): (RGBA, RGBA) = switch picture {
        case .chalet: (RGBA(0.52, 0.33, 0.20), RGBA(0.33, 0.20, 0.15))
        case .snowChalet: (RGBA(0.46, 0.28, 0.18), white)
        case .cabin: (RGBA(0.42, 0.28, 0.18), RGBA(0.24, 0.30, 0.24))
        case .barn: (RGBA(0.62, 0.17, 0.13), RGBA(0.34, 0.30, 0.30))
        case .cottage: (RGBA(0.92, 0.89, 0.82), RGBA(0.66, 0.30, 0.20))
        case .adobe: (RGBA(0.78, 0.56, 0.38), RGBA(0.66, 0.45, 0.30))
        default: (RGBA(0.86, 0.76, 0.60), RGBA(0.56, 0.24, 0.18))
        }
        if picture == .adobe {
            pen.box(9, 33, 22, 15, wall)
            pen.box(24, 38, 16, 10, wall.mixed(with: .black, 0.2))
            pen.box(8.5, 32.4, 23, 1.4, wall.mixed(with: .white, 0.25))
            for x in stride(from: 11.0, to: 30, by: 4) { pen.oval(x, 35.4, 0.6, 0.6, RGBA(0.3, 0.2, 0.14)) }
            pen.window(12, 38)
            pen.window(20, 38)
            pen.window(33, 41)
            pen.box(16, 42, 2.8, 6, RGBA(0.32, 0.20, 0.13))
            return
        }
        // A gable to the left and the long side to the right.
        let base = picture == .barn ? 30.0 : 33, ridge = picture == .barn ? 17.0 : 20, front = 20.0
        pen.box(32, ridge - 2, 3, 8, RGBA(0.46, 0.30, 0.25))
        if picture == .snowChalet { pen.box(31.6, ridge - 3, 3.8, 1.2, white) }
        pen.polygon([(6, 48), (6, base), (6 + front / 2 - 2, ridge), (24, base), (24, 48)], wall)
        pen.box(24, base, 18, 48 - base, wall.mixed(with: .black, 0.28))
        pen.polygon([(14, ridge - 0.6), (37, ridge - 0.6), (44.5, base + 2), (24.5, base + 2)], roof.mixed(with: .black, 0.12))
        for i in 1..<4 where picture != .snowChalet {
            let t = Double(i) / 4
            pen.line(14 + 10.5 * t, ridge + (base - ridge) * t, 37 + 7.5 * t, ridge + (base - ridge) * t, 0.35, roof.mixed(with: .black, 0.4))
        }
        pen.line(14, ridge - 0.4, 4, base + 2.4, 1.5, roof)
        pen.line(14, ridge - 0.4, 25, base + 2.4, 1.5, roof.mixed(with: .white, 0.12))
        if picture == .barn {
            pen.box(10, 38, 9, 10, RGBA(0.90, 0.87, 0.80))
            pen.box(10.8, 38.8, 7.4, 9.2, wall.mixed(with: .black, 0.2))
            pen.line(11, 39, 18, 47.6, 0.7, RGBA(0.90, 0.87, 0.80))
            pen.line(18, 39, 11, 47.6, 0.7, RGBA(0.90, 0.87, 0.80))
            pen.window(13.2, 29, 2.4, 2.6)
            return
        }
        if picture == .chalet || picture == .snowChalet {
            pen.box(6, 40, 18, 8, RGBA(0.84, 0.80, 0.72))
            pen.box(5, 39.4, 20, 1.2, wall.mixed(with: .black, 0.45))
            for x in stride(from: 7.0, to: 24, by: 3) { pen.oval(x, 39, 0.8, 0.7, RGBA(0.80, 0.20, 0.20)) }
        }
        pen.window(9.4, 34)
        pen.window(16.6, 34)
        pen.window(13, 27.4, 2, 2.4)
        pen.window(9.4, 42)
        pen.box(16.4, 41.6, 3, 6.4, RGBA(0.30, 0.20, 0.14))
        for x in [28.0, 33.6, 38.6] { pen.window(x, 38) }
    }
}
