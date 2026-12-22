import CoreGraphics
import Foundation

/// Pictures for the ocean, painted once in the light of the scene. All of them are drawn at
/// twice their size on screen, in units of a menu bar that is 78 pixels tall.
@MainActor
struct OceanArt {
    let boat: SpriteSheet, gull: SpriteSheet, dolphin: SpriteSheet, tail: SpriteSheet
    let lighthouse: SpriteSheet, palms: SpriteSheet, cliffs: SpriteSheet, ice: SpriteSheet
    static let gullFrames = 16, scale = 2.0

    init(_ settings: OceanSettings) {
        let paint = Paint(settings)
        boat = Self.sheet(1, 66, 62) { paint.boat($0) }
        gull = Self.sheet(Self.gullFrames, 30, 22) { paint.gull($0, Double($1) / Double(Self.gullFrames)) }
        dolphin = Self.sheet(1, 44, 24) { context, _ in paint.dolphin(context) }
        tail = Self.sheet(1, 40, 30) { context, _ in paint.tail(context) }
        lighthouse = Self.sheet(1, 96, 60) { context, _ in paint.lighthouse(context) }
        palms = Self.sheet(1, 170, 52) { context, _ in paint.palms(context) }
        cliffs = Self.sheet(2, 260, 40) { paint.cliffs($0, $1) }
        ice = Self.sheet(4, 120, 46) { paint.iceberg($0, $1) }
    }

    private static func sheet(_ count: Int, _ width: Int, _ height: Int, _ draw: (CGContext, Int) -> Void) -> SpriteSheet {
        SpriteSheet(count: count, width: Int(Double(width) * scale), height: Int(Double(height) * scale)) { context, i in
            context.scaleBy(x: scale, y: scale)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            draw(context, i)
        }
    }

    private static func sheet(_ count: Int, _ width: Int, _ height: Int, _ draw: (CGContext) -> Void) -> SpriteSheet {
        sheet(count, width, height) { context, _ in draw(context) }
    }
}

/// Mixes object colors with the light of the scene and draws the outlines.
private struct Paint {
    let sun: RGBA, ambient: RGBA, haze: RGBA

    init(_ settings: OceanSettings) {
        sun = settings.light
        ambient = settings.skyTop.mixed(with: settings.skyLow, 0.6)
        haze = settings.skyLow
    }

    /// `light` 0 is the shadow side, 1 faces the sun; `far` sinks into the haze.
    func tone(_ r: Double, _ g: Double, _ b: Double, _ light: Double, far: Double = 0) -> CGColor {
        let a = 0.4 + 0.25 * light, s = 0.62 * light
        let color = RGBA(min(1, r * (ambient.red * a + sun.red * s + 0.05)), min(1, g * (ambient.green * a + sun.green * s + 0.05)),
                         min(1, b * (ambient.blue * a + sun.blue * s + 0.06)))
        return color.mixed(with: haze, far).cgColor
    }

    func path(_ points: [(Double, Double)], closed: Bool = true) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        if closed { path.closeSubpath() }
        return path
    }

    /// Fills a shape with a gradient between two points.
    func fill(_ context: CGContext, _ path: CGPath, _ colors: [CGColor], from: (Double, Double), to: (Double, Double)) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        // A gradient needs two colors, even when they are the same.
        let colors = colors.count > 1 ? colors : colors + colors
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray, locations: nil)!
        context.drawLinearGradient(gradient, start: CGPoint(x: from.0, y: from.1), end: CGPoint(x: to.0, y: to.1), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }

    func stroke(_ context: CGContext, _ points: [(Double, Double)], _ width: Double, _ color: CGColor) {
        context.addPath(path(points, closed: false))
        context.setStrokeColor(color)
        context.setLineWidth(width)
        context.strokePath()
    }

    // MARK: Boat and lighthouse

    func boat(_ context: CGContext) {
        // Main sail, bellied by the wind, with seams and a reef band.
        let main = CGMutablePath()
        main.move(to: CGPoint(x: 31, y: 5))
        main.addQuadCurve(to: CGPoint(x: 8, y: 44), control: CGPoint(x: 14, y: 22))
        main.addQuadCurve(to: CGPoint(x: 31, y: 45.5), control: CGPoint(x: 19, y: 47.5))
        main.closeSubpath()
        fill(context, main, [tone(1, 0.98, 0.93, 0.45), tone(1, 0.98, 0.93, 1), tone(1, 0.96, 0.9, 0.62)], from: (9, 40), to: (33, 26))
        let jib = CGMutablePath()
        jib.move(to: CGPoint(x: 33.5, y: 9))
        jib.addQuadCurve(to: CGPoint(x: 58, y: 47), control: CGPoint(x: 51, y: 27))
        jib.addQuadCurve(to: CGPoint(x: 34.5, y: 44), control: CGPoint(x: 43, y: 49))
        jib.addQuadCurve(to: CGPoint(x: 33.5, y: 9), control: CGPoint(x: 38.5, y: 28))
        fill(context, jib, [tone(0.98, 0.97, 0.95, 0.4), tone(1, 0.99, 0.96, 0.95)], from: (34, 40), to: (55, 34))
        context.saveGState()
        context.addPath(main)
        context.addPath(jib)
        context.clip()
        for i in 0..<4 { stroke(context, [(4, 15 + Double(i) * 8.5), (62, 19 + Double(i) * 8.5)], 0.4, tone(0.6, 0.6, 0.65, 0.5).copy(alpha: 0.5)!) }
        context.restoreGState()
        stroke(context, [(31, 30), (13.5, 33)], 1.6, tone(0.85, 0.25, 0.2, 0.8).copy(alpha: 0.75)!)
        // Rigging and boom.
        let wood = tone(0.62, 0.4, 0.24, 0.8)
        stroke(context, [(32.2, 3), (32.2, 50)], 1.2, wood)
        stroke(context, [(32.2, 46.2), (8, 46.6)], 1, wood)
        stroke(context, [(32.2, 3.5), (60, 49.5)], 0.35, tone(0.7, 0.7, 0.7, 0.6))
        stroke(context, [(32.2, 3.5), (5.5, 50)], 0.35, tone(0.7, 0.7, 0.7, 0.6))
        fill(context, path([(32.2, 2.5), (24, 4), (32.2, 6)]), [tone(0.95, 0.3, 0.2, 0.9)], from: (24, 0), to: (32, 0))
        // Hull with a bright rail, a cabin and a stripe above the water.
        fill(context, path([(20, 49), (22, 45.5), (30, 45.5), (32, 49)]), [tone(0.95, 0.93, 0.88, 0.9), tone(0.8, 0.78, 0.74, 0.4)], from: (0, 45), to: (0, 50))
        for x in [23.5, 26.5] { stroke(context, [(x, 47.3), (x + 1.4, 47.3)], 1.1, tone(0.15, 0.22, 0.3, 0.7)) }
        let hull = CGMutablePath()
        hull.move(to: CGPoint(x: 4.5, y: 48.5))
        hull.addQuadCurve(to: CGPoint(x: 62, y: 47.5), control: CGPoint(x: 34, y: 51.5))
        hull.addQuadCurve(to: CGPoint(x: 47, y: 60), control: CGPoint(x: 56, y: 57))
        hull.addLine(to: CGPoint(x: 13, y: 60))
        hull.addQuadCurve(to: CGPoint(x: 4.5, y: 48.5), control: CGPoint(x: 6, y: 56))
        fill(context, hull, [tone(0.35, 0.5, 0.68, 0.85), tone(0.12, 0.18, 0.3, 0.45), tone(0.55, 0.14, 0.12, 0.35)], from: (0, 48.5), to: (0, 58.5))
        context.addPath(hull)
        context.clip()
        stroke(context, [(4.5, 48.8), (34, 50.6), (62, 47.9)], 1.4, tone(1, 0.98, 0.94, 1))
    }

    func lighthouse(_ context: CGContext) {
        rocks(context, from: 6, to: 92, top: 38, base: 59, seed: 4, tint: (0.5, 0.46, 0.43))
        let tower = path([(42.5, 40), (44.8, 15), (53.2, 15), (55.5, 40)])
        fill(context, tower, [tone(0.95, 0.93, 0.9, 0.35), tone(1, 0.98, 0.95, 1), tone(0.9, 0.88, 0.86, 0.25)], from: (43, 0), to: (56, 0))
        context.saveGState()
        context.addPath(tower)
        context.clip()
        for y in [19.0, 29.5] {
            fill(context, CGPath(rect: CGRect(x: 40, y: y, width: 20, height: 5.4), transform: nil),
                 [tone(0.8, 0.16, 0.13, 0.35), tone(0.95, 0.22, 0.17, 1), tone(0.75, 0.13, 0.12, 0.25)], from: (43, 0), to: (56, 0))
        }
        context.restoreGState()
        for (x, y) in [(48.6, 26.8), (49.6, 36.5)] { stroke(context, [(x, y), (x, y + 1.4)], 1.2, tone(0.2, 0.2, 0.25, 0.4)) }
        // Gallery, lamp room and roof.
        stroke(context, [(43, 15), (55, 15)], 1.5, tone(0.25, 0.25, 0.3, 0.7))
        for x in stride(from: 43.5, through: 54.5, by: 2.2) { stroke(context, [(x, 12.6), (x, 15)], 0.4, tone(0.3, 0.3, 0.35, 0.7)) }
        context.setFillColor(CGColor(srgbRed: 1, green: 0.88, blue: 0.55, alpha: 1))
        context.fill(CGRect(x: 46, y: 9, width: 6, height: 5.4))
        for x in [46, 49, 52.0] { stroke(context, [(x, 9), (x, 14.4)], 0.5, tone(0.25, 0.25, 0.3, 0.6)) }
        fill(context, path([(44.8, 9.2), (49, 4.6), (53.2, 9.2)]), [tone(0.8, 0.18, 0.15, 1), tone(0.6, 0.12, 0.12, 0.3)], from: (45, 0), to: (54, 0))
        stroke(context, [(49, 4.6), (49, 2.4)], 0.6, tone(0.3, 0.3, 0.35, 0.6))
        // Keeper's house with a lit window.
        fill(context, CGPath(rect: CGRect(x: 58, y: 35, width: 12, height: 8), transform: nil), [tone(0.95, 0.92, 0.87, 0.9), tone(0.85, 0.82, 0.8, 0.4)], from: (58, 0), to: (70, 0))
        fill(context, path([(56.8, 35.4), (60, 31.2), (68, 31.2), (71.2, 35.4)]), [tone(0.7, 0.3, 0.22, 0.9), tone(0.5, 0.2, 0.18, 0.4)], from: (57, 0), to: (71, 0))
        context.setFillColor(CGColor(srgbRed: 1, green: 0.8, blue: 0.42, alpha: 0.95))
        context.fill(CGRect(x: 61, y: 37.6, width: 1.9, height: 2.2))
        context.fill(CGRect(x: 65.4, y: 37.6, width: 1.9, height: 2.2))
    }

    // MARK: Shores

    /// Facetted rocks: a rough outline, lit from the left and split by cracks.
    func rocks(_ context: CGContext, from: Double, to: Double, top: Double, base: Double, seed: UInt64, tint: (Double, Double, Double), far: Double = 0) {
        var random = Random(seed: seed)
        let steps = max(4, Int((to - from) / 5))
        var ridge: [(Double, Double)] = []
        for i in 0...steps {
            let t = Double(i) / Double(steps), dome = pow(sin(t * .pi), 0.75)
            let hills = 0.82 + 0.22 * Double(Noise.fractal(Float(t) * 4.5, seed: UInt32(seed)))
            ridge.append((from + (to - from) * t, base - (base - top) * dome * (hills + Double(random.float(-0.06...0.06)))))
        }
        let outline = path([(from, base)] + ridge + [(to, base)])
        fill(context, outline, [tone(tint.0, tint.1, tint.2, 0.85, far: far), tone(tint.0 * 0.6, tint.1 * 0.6, tint.2 * 0.65, 0.2, far: far)], from: (from, top), to: (to, base))
        context.saveGState()
        context.addPath(outline)
        context.clip()
        for i in 0..<steps {
            let a = ridge[i], b = ridge[i + 1], drop = (base - a.1) * Double(random.float(0.4...1))
            let light = b.1 < a.1 ? 1.0 : 0.15
            context.addPath(path([a, b, ((a.0 + b.0) / 2 + Double(random.float(-9...9)), a.1 + drop)]))
            context.setFillColor(tone(tint.0, tint.1, tint.2, light, far: far).copy(alpha: 0.38)!)
            context.fillPath()
        }
        for _ in 0..<steps * 3 {
            let x = Double(random.float(Float(from)...Float(to))), y = Double(random.float(Float(top)...Float(base)))
            stroke(context, [(x, y), (x + Double(random.float(-2...3)), y + Double(random.float(1...4)))], 0.5, tone(0.12, 0.12, 0.14, 0.3, far: far).copy(alpha: 0.5)!)
        }
        context.restoreGState()
    }

    func cliffs(_ context: CGContext, _ kind: Int) {
        rocks(context, from: 4, to: kind == 0 ? 150 : 250, top: kind == 0 ? 10 : 20, base: 39, seed: UInt64(21 + kind), tint: (0.5, 0.5, 0.52), far: 0.55)
        rocks(context, from: kind == 0 ? 90 : 30, to: kind == 0 ? 252 : 160, top: kind == 0 ? 20 : 8, base: 39.5, seed: UInt64(31 + kind), tint: (0.42, 0.42, 0.42), far: 0.32)
        context.setFillColor(tone(0.25, 0.42, 0.22, 0.6, far: 0.35).copy(alpha: 0.6)!)
        var random = Random(seed: UInt64(50 + kind))
        for _ in 0..<70 {
            let x = Double(random.float(100...150)), y = Double(random.float(20...30))
            context.fillEllipse(in: CGRect(x: x, y: y, width: Double(random.float(1...4)), height: 1.6))
        }
    }

    func palms(_ context: CGContext) {
        // Sand, bushes, then the trees that lean out over the water.
        let sand = CGMutablePath()
        sand.move(to: CGPoint(x: 6, y: 51))
        sand.addCurve(to: CGPoint(x: 164, y: 51), control1: CGPoint(x: 48, y: 39), control2: CGPoint(x: 112, y: 38))
        sand.closeSubpath()
        fill(context, sand, [tone(1, 0.92, 0.72, 1), tone(0.85, 0.72, 0.52, 0.4)], from: (0, 41), to: (0, 51))
        var random = Random(seed: 12)
        for _ in 0..<210 {
            let x = 84 + 44 * Double(random.float(-1...1)) * Double(random.float(0.3...1)), size = Double(random.float(2...5.5))
            let y = 44.5 - Double(random.float(0...8)) * (1 - abs(x - 84) / 60)
            context.setFillColor(tone(0.24, 0.55 + Double(random.float(-0.1...0.12)), 0.22, Double(random.float(0...0.9))))
            context.fillEllipse(in: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size * 0.72))
        }
        for tree in [(66.0, 43.0, 26.0, -12.0), (80, 42, 34, -3), (92, 42, 24, 5), (104, 43, 30, 12)] {
            palm(context, x: tree.0, base: tree.1, height: tree.2, lean: tree.3, &random)
        }
    }

    private func palm(_ context: CGContext, x: Double, base: Double, height: Double, lean: Double, _ random: inout Random) {
        let top = CGPoint(x: x + lean, y: base - height)
        let trunk = CGMutablePath()
        trunk.move(to: CGPoint(x: x, y: base))
        trunk.addQuadCurve(to: top, control: CGPoint(x: x - lean * 0.4, y: base - height * 0.55))
        for (width, light, shift) in [(1.9, 0.25, 0.0), (0.9, 1.0, -0.4)] {
            context.saveGState()
            context.translateBy(x: shift, y: 0)
            context.addPath(trunk)
            context.setLineWidth(width)
            context.setStrokeColor(tone(0.62, 0.47, 0.33, light))
            context.strokePath()
            context.restoreGState()
        }
        for i in 0..<11 {
            // Fronds arch out and hang; leaflets make the ragged lower edge.
            let angle = Double(i) / 11 * 2 * .pi + Double(random.float(-0.2...0.2)), reach = Double(random.float(12...16))
            let tip = CGPoint(x: top.x + cos(angle) * reach, y: top.y + sin(angle) * reach * 0.42 + 3.6)
            let control = CGPoint(x: top.x + cos(angle) * reach * 0.55, y: top.y + sin(angle) * reach * 0.3 - 3.4)
            let light = 0.5 - 0.5 * sin(angle)
            for step in 1...9 {
                let t = Double(step) / 9, s = 1 - t
                let px = s * s * top.x + 2 * s * t * control.x + t * t * tip.x, py = s * s * top.y + 2 * s * t * control.y + t * t * tip.y
                stroke(context, [(px, py), (px + cos(angle) * 1.2, py + 3.4 * s + 1)], 0.8, tone(0.2, 0.58, 0.24, light * 0.75))
            }
            context.move(to: top)
            context.addQuadCurve(to: tip, control: control)
            context.setStrokeColor(tone(0.42, 0.75, 0.32, light))
            context.setLineWidth(0.8)
            context.strokePath()
        }
    }

    func iceberg(_ context: CGContext, _ kind: Int) {
        let peaks: [[(Double, Double)]] = [
            [(6, 45), (14, 32), (24, 27), (33, 9), (41, 5), (50, 17), (63, 21), (74, 31), (92, 34), (108, 45)],
            [(10, 45), (16, 25), (30, 19), (84, 17), (97, 22), (103, 33), (112, 45)],
            [(22, 45), (30, 33), (39, 30), (46, 13), (53, 24), (60, 20), (71, 36), (86, 45)],
            [(30, 45), (37, 36), (50, 31), (62, 34), (75, 39), (84, 45)],
        ]
        let ridge = peaks[kind], outline = path(ridge)
        fill(context, outline, [tone(0.97, 1, 1, 0.95), tone(0.72, 0.9, 1, 0.6), tone(0.3, 0.72, 0.9, 0.55)], from: (0, 8), to: (0, 45))
        context.saveGState()
        context.addPath(outline)
        context.clip()
        var random = Random(seed: UInt64(70 + kind))
        for i in 0..<ridge.count - 1 {
            // Every facet falls from the ridge to the water, sunlit or in blue shade.
            let a = ridge[i], b = ridge[i + 1], foot = a.0 + Double(random.float(4...16))
            context.addPath(path([a, b, (foot + 7, 45), (foot - 5, 45)]))
            context.setFillColor((b.1 < a.1 ? tone(1, 1, 1, 1) : tone(0.45, 0.68, 0.88, 0.35)).copy(alpha: 0.62)!)
            context.fillPath()
        }
        for _ in 0..<16 {
            let x = Double(random.float(10...105)), y = Double(random.float(14...42))
            stroke(context, [(x, y), (x + Double(random.float(2...8)), y + Double(random.float(0...4)))], 0.4, tone(0.4, 0.75, 0.95, 0.7).copy(alpha: 0.6)!)
        }
        stroke(context, [(0, 44.6), (120, 44.6)], 2.4, tone(0.2, 0.75, 0.85, 0.7).copy(alpha: 0.75)!)
        context.restoreGState()
    }

    // MARK: Animals

    func gull(_ context: CGContext, _ phase: Double) {
        // Wings lead at the shoulder, and the tips follow a little later.
        let beat = sin(phase * 2 * .pi), lag = sin(phase * 2 * .pi - 0.9)
        let body = CGPoint(x: 15, y: 11.5 + beat * 0.7)
        let white = tone(1, 1, 1, 1), grey = tone(0.72, 0.76, 0.82, 0.7), black = tone(0.16, 0.17, 0.2, 0.6)
        for side in [1.0, -1.0] {
            let elbow = CGPoint(x: body.x + side * 5.2, y: body.y - 3.4 * beat - 1.4)
            let tip = CGPoint(x: body.x + side * (12.6 - 1.4 * abs(lag)), y: elbow.y - 5.2 * lag + 1.2)
            let wing = CGMutablePath()
            wing.move(to: CGPoint(x: body.x, y: body.y - 1.2))
            wing.addQuadCurve(to: tip, control: CGPoint(x: elbow.x, y: elbow.y - 1.2))
            wing.addQuadCurve(to: CGPoint(x: body.x, y: body.y + 1.3), control: CGPoint(x: elbow.x + side * 0.4, y: elbow.y + 2.5))
            context.addPath(wing)
            context.setFillColor(side > 0 ? grey : white)
            context.fillPath()
            stroke(context, [(tip.x - side * 2.4, tip.y + (elbow.y - tip.y) * 0.24), (tip.x, tip.y)], 1.1, black)
        }
        fill(context, path([(body.x - 6, body.y + 0.6), (body.x - 1, body.y - 1.5), (body.x + 4, body.y - 1.5), (body.x + 6, body.y), (body.x + 3.4, body.y + 1.7), (body.x - 2, body.y + 1.7)]),
             [white, grey], from: (0, body.y - 1), to: (0, body.y + 2))
        stroke(context, [(body.x + 5.8, body.y), (body.x + 7.2, body.y + 0.3)], 0.8, tone(1, 0.7, 0.2, 0.9))
    }

    func dolphin(_ context: CGContext) {
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 42, y: 14.5))
        body.addCurve(to: CGPoint(x: 34, y: 8.5), control1: CGPoint(x: 39.5, y: 13), control2: CGPoint(x: 38, y: 9.4))
        body.addCurve(to: CGPoint(x: 5, y: 14.5), control1: CGPoint(x: 24, y: 4.6), control2: CGPoint(x: 12, y: 8.5))
        body.addLine(to: CGPoint(x: 1, y: 20.5))
        body.addLine(to: CGPoint(x: 5.4, y: 18.6))
        body.addLine(to: CGPoint(x: 9.6, y: 21.5))
        body.addLine(to: CGPoint(x: 8.4, y: 16.4))
        body.addCurve(to: CGPoint(x: 34.5, y: 15.4), control1: CGPoint(x: 17, y: 14.2), control2: CGPoint(x: 27, y: 18.4))
        body.addQuadCurve(to: CGPoint(x: 42, y: 14.5), control: CGPoint(x: 38, y: 15.8))
        fill(context, body, [tone(0.6, 0.7, 0.8, 1), tone(0.32, 0.4, 0.5, 0.75), tone(0.85, 0.88, 0.92, 0.75)], from: (24, 6.5), to: (25.5, 17))
        let back = tone(0.28, 0.36, 0.46, 0.7)
        let fin = CGMutablePath()
        fin.move(to: CGPoint(x: 24.5, y: 6.8))
        fin.addQuadCurve(to: CGPoint(x: 17.6, y: 2), control: CGPoint(x: 21.5, y: 2.6))
        fin.addQuadCurve(to: CGPoint(x: 18.4, y: 7.6), control: CGPoint(x: 19.4, y: 5))
        fin.closeSubpath()
        fill(context, fin, [back], from: (0, 0), to: (0, 1))
        fill(context, path([(30.5, 14.5), (26.2, 21.4), (25.4, 21), (26.4, 15)]), [back], from: (0, 0), to: (0, 1))
        // Wet skin catches the light along the back.
        context.move(to: CGPoint(x: 11, y: 11.4))
        context.addCurve(to: CGPoint(x: 34.5, y: 9.5), control1: CGPoint(x: 17, y: 7.6), control2: CGPoint(x: 27, y: 6.4))
        context.setStrokeColor(tone(1, 1, 1, 1).copy(alpha: 0.6)!)
        context.setLineWidth(0.7)
        context.strokePath()
        context.setFillColor(tone(0.05, 0.06, 0.08, 0.3))
        context.fillEllipse(in: CGRect(x: 35, y: 11.6, width: 1.1, height: 1.1))
    }

    /// The flukes of a diving whale.
    func tail(_ context: CGContext) {
        let fluke = CGMutablePath()
        fluke.move(to: CGPoint(x: 16.5, y: 30))
        fluke.addQuadCurve(to: CGPoint(x: 18, y: 12.5), control: CGPoint(x: 19.4, y: 20))
        fluke.addCurve(to: CGPoint(x: 1.5, y: 4), control1: CGPoint(x: 13, y: 12.5), control2: CGPoint(x: 5, y: 10))
        fluke.addCurve(to: CGPoint(x: 20, y: 6.5), control1: CGPoint(x: 8, y: 2.4), control2: CGPoint(x: 15, y: 2))
        fluke.addCurve(to: CGPoint(x: 38.5, y: 3), control1: CGPoint(x: 25, y: 1.6), control2: CGPoint(x: 32, y: 1.4))
        fluke.addCurve(to: CGPoint(x: 22, y: 12.5), control1: CGPoint(x: 35, y: 9.6), control2: CGPoint(x: 27, y: 12.5))
        fluke.addQuadCurve(to: CGPoint(x: 26, y: 30), control: CGPoint(x: 21.6, y: 21))
        fluke.closeSubpath()
        fill(context, fluke, [tone(0.42, 0.5, 0.58, 1), tone(0.14, 0.18, 0.24, 0.4)], from: (10, 3), to: (24, 24))
        context.move(to: CGPoint(x: 3, y: 4.2))
        context.addCurve(to: CGPoint(x: 20, y: 7.2), control1: CGPoint(x: 9, y: 3), control2: CGPoint(x: 15, y: 3))
        context.addCurve(to: CGPoint(x: 37, y: 3.6), control1: CGPoint(x: 25, y: 2.8), control2: CGPoint(x: 31, y: 2.4))
        context.setStrokeColor(tone(1, 1, 1, 1).copy(alpha: 0.5)!)
        context.setLineWidth(0.7)
        context.strokePath()
    }
}
