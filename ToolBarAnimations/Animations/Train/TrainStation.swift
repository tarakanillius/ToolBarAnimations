import AppKit

/// A small country station with its platform and waiting people, a balloon and a puff of steam.
@MainActor
enum TrainStation {
    /// Units covered by the station picture; its lower edge is level with the rails.
    static let size = SIMD2<Float>(460, 50)

    static func sheet(isSnowy: Bool) -> SpriteSheet {
        SpriteSheet(count: 2, width: 920, height: 100) { context, i in
            context.scaleBy(x: 2, y: 2)
            draw(TrainPen(context: context, isLights: i == 1), isSnowy)
        }
    }

    private static func draw(_ pen: TrainPen, _ isSnowy: Bool) {
        var random = Random(seed: 12)
        let brick = RGBA(0.60, 0.32, 0.23), stone = RGBA(0.80, 0.74, 0.64), iron = RGBA(0.16, 0.27, 0.25), white = RGBA(0.94, 0.97, 1)
        let roof = isSnowy ? white : RGBA(0.33, 0.35, 0.40)

        // Main house with a clock gable.
        pen.box(172, 14, 116, 30, brick)
        for y in stride(from: 15.0, to: 43, by: 1.6) { pen.box(172, y, 116, 0.3, brick.mixed(with: .black, 0.16)) }
        for x in [172.0, 208, 250, 285.4] { pen.box(x, 14, 2.6, 30, stone) }
        pen.box(170, 12.6, 120, 1.8, stone)
        pen.polygon([(168, 13), (178, 4), (282, 4), (292, 13)], roof)
        for x in stride(from: 176.0, to: 286, by: 3) { pen.line(x, 12.6, x < 230 ? x + 3 : x - 3, 4.4, 0.3, roof.mixed(with: .black, 0.2)) }
        for x in [184.0, 272] { pen.box(x, 1, 4.6, 6, brick.mixed(with: .black, 0.2)) }
        pen.polygon([(208, 13), (230, 0.6), (252.6, 13)], stone)
        pen.polygon([(211, 13), (230, 2.4), (249.6, 13)], brick)
        pen.context.setFillColor((pen.isLights ? RGBA(1, 0.95, 0.8) : RGBA(0.95, 0.93, 0.86)).cgColor)
        pen.context.fillEllipse(in: CGRect(x: 226.4, y: 5, width: 7.4, height: 7.4))
        pen.context.setStrokeColor(RGBA(0.1, 0.1, 0.1).cgColor)
        pen.context.setLineWidth(0.6)
        pen.context.strokeLineSegments(between: [CGPoint(x: 230.1, y: 8.7), CGPoint(x: 230.1, y: 6), CGPoint(x: 230.1, y: 8.7), CGPoint(x: 232, y: 9.6)])
        for x in stride(from: 178.0, to: 280, by: 9.4) where abs(x - 229) > 7 { pen.window(x, 17.4, 4.4, 6.4, frame: stone) }
        for x in stride(from: 179.0, to: 282, by: 13) { pen.window(x, 30, 6.4, 13.6, frame: stone) }

        // Canopies on iron posts, with lamps under the edge.
        for (left, right) in [(28.0, 168.0), (292.0, 432.0)] {
            pen.polygon([(left, 22.6), (left + 6, 18.4), (right - 6, 18.4), (right, 22.6)], isSnowy ? white : RGBA(0.42, 0.50, 0.50))
            pen.box(left, 22.4, right - left, 1.5, iron)
            for x in stride(from: left, to: right, by: 2.4) { pen.polygon([(x, 23.8), (x + 2.4, 23.8), (x + 1.2, 25.8)], stone) }
            for x in stride(from: left + 7, to: right, by: 21) {
                pen.box(x, 23.8, 1.3, 20.4, iron)
                pen.line(x - 4.4, 24, x + 0.6, 29.4, 0.8, iron)
                pen.line(x + 5.8, 24, x + 0.6, 29.4, 0.8, iron)
                pen.box(x - 0.6, 42.4, 2.5, 1.8, iron)
            }
            for x in stride(from: left + 17.5, to: right - 4, by: 21) {
                pen.line(x, 23.8, x, 26.4, 0.4, iron)
                pen.box(x - 1.6, 26.2, 3.2, 0.9, iron)
                pen.lamp(x, 27.7, 1.2, RGBA(1, 0.93, 0.76))
            }
            // Name board and a bench.
            pen.box(left + 52, 28.6, 26, 5, RGBA(0.14, 0.24, 0.42))
            pen.box(left + 52.6, 29.2, 24.8, 3.8, RGBA(0.93, 0.92, 0.86))
            pen.box(left + 56, 30.4, 18, 1.4, RGBA(0.14, 0.24, 0.42))
            for x in [left + 34, left + 96] {
                pen.box(x, 39.4, 12, 1, RGBA(0.46, 0.30, 0.19))
                pen.box(x, 36.6, 12, 1.4, RGBA(0.46, 0.30, 0.19))
                pen.box(x + 1, 40.4, 0.8, 3.6, iron)
                pen.box(x + 10, 40.4, 0.8, 3.6, iron)
            }
        }
        // Luggage cart.
        pen.box(300, 39, 15, 1, RGBA(0.42, 0.30, 0.20))
        for (x, y, w, h, color) in [(301.0, 34.6, 5.0, 4.4, RGBA(0.50, 0.30, 0.18)), (306.6, 35.8, 6, 3.2, RGBA(0.22, 0.34, 0.40)), (302, 31.6, 4, 3, RGBA(0.66, 0.52, 0.32))] {
            pen.box(x, y, w, h, color)
            pen.box(x, y, w, 0.5, color.mixed(with: .white, 0.4))
        }
        for x in [303.0, 312] { pen.oval(x, 42.2, 1.9, 1.9, iron) }

        // Platform.
        pen.box(0, 44, 460, 6, RGBA(0.55, 0.52, 0.49))
        pen.box(0, 44, 460, 1, isSnowy ? white : RGBA(0.78, 0.75, 0.70))
        pen.box(0, 45, 460, 0.5, RGBA(0.86, 0.70, 0.24))
        for x in stride(from: 0.0, to: 460, by: 7) { pen.box(x, 45.6, 0.5, 4.4, RGBA(0.36, 0.34, 0.33)) }
        for x in [8.0, 448] {
            pen.line(x, 44, x, 26, 0.9, iron)
            pen.lamp(x, 24.6, 1.6, RGBA(1, 0.93, 0.76))
        }

        // People.
        let coats = [RGBA(0.62, 0.18, 0.16), RGBA(0.18, 0.24, 0.38), RGBA(0.74, 0.62, 0.42), RGBA(0.22, 0.40, 0.34), RGBA(0.13, 0.13, 0.15), RGBA(0.56, 0.36, 0.56), RGBA(0.84, 0.82, 0.78)]
        var x = 16.0
        while x < 446 {
            defer { x += Double(random.float(5...26)) }
            let coat = coats[random.int(0..<coats.count)], tall = Double(random.chance(0.18) ? random.float(6.6...7.6) : random.float(9.4...10.8)), top = 44 - tall
            pen.line(x - 0.6, 40.4, x - 0.7, 43.8, 1, RGBA(0.15, 0.15, 0.2))
            pen.line(x + 0.6, 40.4, x + 0.8, 43.8, 1, RGBA(0.15, 0.15, 0.2))
            pen.line(x, top + 3.4, x, 40.6, 2.6, coat)
            pen.line(x - 0.6, top + 3.2, x - 0.6, 40.4, 0.5, coat.mixed(with: .white, 0.35))
            pen.oval(x, top + 1.1, 1.15, 1.25, [RGBA(0.88, 0.68, 0.54), RGBA(0.55, 0.36, 0.26)][random.int(0..<2)])
            pen.oval(x, top + 0.4, 1.3, 0.7, random.chance(0.4) ? coat.mixed(with: .black, 0.3) : RGBA(0.24, 0.15, 0.10))
            if random.chance(0.4) { pen.box(x + 1.6, 41.4, 2.2, 2.6, RGBA(0.40, 0.26, 0.17)) }
        }
    }

    // MARK: In the air

    static func balloons() -> SpriteSheet {
        let colors: [(RGBA, RGBA)] = [(RGBA(0.86, 0.24, 0.18), RGBA(0.97, 0.80, 0.34)), (RGBA(0.18, 0.44, 0.70), RGBA(0.95, 0.94, 0.88)), (RGBA(0.30, 0.55, 0.34), RGBA(0.96, 0.62, 0.22))]
        return SpriteSheet(count: colors.count, width: 48, height: 64) { context, i in
            let (first, second) = colors[i]
            context.saveGState()
            let body = CGMutablePath()
            body.move(to: CGPoint(x: 20, y: 46))
            body.addCurve(to: CGPoint(x: 24, y: 3), control1: CGPoint(x: -2, y: 26), control2: CGPoint(x: 4, y: 3))
            body.addCurve(to: CGPoint(x: 28, y: 46), control1: CGPoint(x: 44, y: 3), control2: CGPoint(x: 50, y: 26))
            body.closeSubpath()
            context.addPath(body)
            context.clip()
            context.setFillColor(first.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 48, height: 64))
            context.setFillColor(second.cgColor)
            for x in [7.0, 21, 35] { context.fill(CGRect(x: x, y: 0, width: 6, height: 48)) }
            let shade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [RGBA(1, 1, 1, 0.35), RGBA(1, 1, 1, 0), RGBA(0, 0, 0.1, 0.45)].map(\.cgColor) as CFArray, locations: [0, 0.4, 1])!
            context.drawLinearGradient(shade, start: CGPoint(x: 6, y: 10), end: CGPoint(x: 44, y: 34), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            context.restoreGState()
            context.setStrokeColor(RGBA(0.3, 0.22, 0.16).cgColor)
            context.setLineWidth(1)
            context.strokeLineSegments(between: [CGPoint(x: 20.5, y: 46), CGPoint(x: 21.5, y: 54), CGPoint(x: 27.5, y: 46), CGPoint(x: 26.5, y: 54)])
            context.setFillColor(RGBA(0.46, 0.30, 0.18).cgColor)
            context.fill(CGRect(x: 20.5, y: 54, width: 7, height: 5.5))
        }
    }

    /// Soft lumps of vapor, bright above and grey below.
    static func puffs() -> SpriteSheet {
        var random = Random(seed: 8)
        return SpriteSheet(count: 5, width: 64, height: 64) { context, _ in
            for i in 0..<20 {
                let layer = CGFloat(i) / 20, a = CGFloat(random.float(0...6.283)), r = CGFloat(random.float(0...14)) * (1 - 0.35 * layer)
                let center = CGPoint(x: 32 + cos(a) * r - layer * 3, y: 33 + sin(a) * r - layer * 5), size = CGFloat(random.float(9...15)) * (1 - 0.3 * layer)
                let light = 0.66 + 0.34 * layer
                let colors = [RGBA(light, light, light, 0.42), RGBA(light, light, light, 0.24), RGBA(light, light, light, 0)].map(\.cgColor)
                let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, 0.5, 1])!
                context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: size, options: [])
            }
        }
    }
}
