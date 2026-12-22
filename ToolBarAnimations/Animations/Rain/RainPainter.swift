import CoreGraphics
import Foundation

/// Works in units of a menu bar that is 78 pixels tall.
struct RainPainter {
    let context: CGContext
    let settings: RainSettings
    let width: Double
    let isPreview: Bool
    var random = Random(seed: 11)
    let ground = 78 * RainArt.horizon
    /// Colors of lit windows in every row of houses.
    var windowTones: [[RGBA]] = [[], [], []]

    init(context: CGContext, settings: RainSettings, width: Double, isPreview: Bool) {
        self.context = context
        self.settings = settings
        self.width = width
        self.isPreview = isPreview
        context.setLineCap(.round)
        context.setLineJoin(.round)
    }

    // MARK: Tools

    mutating func pick(_ low: Double, _ high: Double) -> Double { Double(random.float(Float(low)...Float(high))) }

    func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: RGBA) {
        context.setFillColor(color.cgColor)
        context.fill(CGRect(x: x, y: y, width: w, height: h))
    }

    func disc(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: RGBA) {
        context.setFillColor(color.cgColor)
        context.fillEllipse(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
    }

    func line(_ points: [(Double, Double)], _ width: Double, _ color: RGBA) {
        context.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.strokePath()
    }

    func shape(_ points: [(Double, Double)], _ color: RGBA) {
        context.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        context.closePath()
        context.setFillColor(color.cgColor)
        context.fillPath()
    }

    /// Light that fades out over `radius`.
    func glow(_ x: Double, _ y: Double, _ radius: Double, _ color: RGBA, _ strength: Double) {
        func c(_ a: Double) -> CGColor { CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: a * strength) }
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [c(1), c(0.4), c(0.1), c(0)] as CFArray, locations: [0, 0.25, 0.6, 1])!
        context.drawRadialGradient(gradient, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: radius, options: [])
    }

    func fall(_ rect: CGRect, _ top: RGBA, _ bottom: RGBA) {
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [top.cgColor, bottom.cgColor] as CFArray, locations: nil)!
        context.saveGState()
        context.clip(to: rect)
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.maxY), options: [])
        context.restoreGState()
    }

    /// Things far away take on the color of the horizon.
    func hazed(_ color: RGBA, _ distance: Double) -> RGBA { color.mixed(with: settings.skyLow, distance) }

    // MARK: Places

    mutating func landscape() {
        switch settings.place {
        case .city: city()
        case .neon: neon()
        case .jungle: jungle()
        case .meadow: meadow()
        }
    }

    mutating func city() {
        let dark = settings.skyTop.mixed(with: .black, 0.45)
        for layer in 0..<3 {
            let haze = [0.72, 0.42, 0.14][layer], tone = hazed(dark, haze)
            var x = -10.0
            while x < width {
                let w = pick([10, 14, 18][layer], [24, 34, 46][layer]), rise = 0.6 + 0.4 * Double(Noise.fractal(Float(x) / 130, seed: UInt32(layer + 2)))
                let tall = pick([24, 18, 10][layer], [54, 44, 29][layer]) * rise, top = ground - tall
                building(x, top, w, tall, tone, layer: layer)
                x += w + (random.chance(0.3) ? pick(1, layer == 2 ? 26 : 8) : 0)
            }
            // Haze gathers at the foot of each row.
            fall(CGRect(x: 0, y: ground - 24, width: width, height: 24), RGBA(settings.skyLow.red, settings.skyLow.green, settings.skyLow.blue, 0), RGBA(settings.skyLow.red, settings.skyLow.green, settings.skyLow.blue, 0.28 - 0.07 * Double(layer)))
        }
        var x = pick(30, 70)
        while x < width {
            lamp(x)
            x += pick(95, 190)
        }
        for _ in 0..<Int(width / 42) {
            let x = pick(0, width), size = pick(7, 13)
            tree(x, ground, size, dark.mixed(with: RGBA(0.1, 0.16, 0.12), 0.5))
        }
    }

    private mutating func building(_ x: Double, _ top: Double, _ w: Double, _ h: Double, _ tone: RGBA, layer: Int) {
        fall(CGRect(x: x, y: top, width: w, height: h), tone, tone.mixed(with: .black, 0.18))
        box(x, top, max(0.8, w * 0.05), h, tone.mixed(with: .white, 0.1))
        switch random.int(0..<6) {
        case 0: box(x + w * 0.2, top - 4, w * 0.6, 4.5, tone)
        case 1:
            box(x + w * 0.3, top - 3, w * 0.4, 3.5, tone)
            line([(x + w * 0.5, top - 3), (x + w * 0.5, top - 12)], 0.7, tone)
            if settings.lamps > 0.1 { glow(x + w * 0.5, top - 12, 3.4, RGBA(1, 0.2, 0.15), 0.9) }
        case 2: shape([(x, top + 0.5), (x + w * 0.5, top - 5), (x + w, top + 0.5)], tone)
        case 3:
            // A water tank on legs.
            box(x + w * 0.55, top - 6, 5, 4.4, tone.mixed(with: .black, 0.15))
            shape([(x + w * 0.55 - 0.6, top - 6), (x + w * 0.55 + 2.5, top - 8.4), (x + w * 0.55 + 5.6, top - 6)], tone)
            for leg in [0.6, 4.4] { line([(x + w * 0.55 + leg, top - 2), (x + w * 0.55 + leg, top)], 0.6, tone) }
        default: box(x - 0.5, top, w + 1, 1.1, tone.mixed(with: .white, 0.08))
        }
        // Windows: whole floors go dark together, so the lit ones form patches.
        let stepX = [2.6, 3.2, 4.2][layer], stepY = [3.0, 3.8, 5.0][layer], size = [1.0, 1.4, 2.0][layer]
        let pane = tone.mixed(with: .black, 0.22)
        if windowTones[layer].isEmpty {
            for _ in 0..<24 {
                let warm = random.chance(0.78) ? RGBA(1, pick(0.7, 0.85), pick(0.36, 0.6)) : RGBA(0.7, 0.86, 1)
                windowTones[layer].append(warm.mixed(with: tone, [0.55, 0.3, 0.12][layer] + pick(0, 0.25)))
            }
        }
        // One fill per color is several times faster than one per window.
        var dark: [CGRect] = [], lit = Array(repeating: [CGRect](), count: 24)
        var y = top + 2.6
        while y < ground - 3 {
            let floor = pick(0.15, 1) * settings.lamps
            var wx = x + 1.8
            while wx < x + w - size - 1 {
                if random.float() < Float(floor * 0.62) {
                    lit[random.int(0..<24)].append(CGRect(x: wx, y: y, width: size, height: size * 1.35))
                } else {
                    dark.append(CGRect(x: wx, y: y, width: size, height: size * 1.35))
                }
                wx += stepX
            }
            y += stepY
        }
        context.setFillColor(pane.cgColor)
        context.fill(dark)
        for (i, panes) in lit.enumerated() where !panes.isEmpty {
            context.setFillColor(windowTones[layer][i].cgColor)
            context.fill(panes)
        }
    }

    private mutating func lamp(_ x: Double) {
        let iron = RGBA(0.05, 0.05, 0.07), top = ground - 29, side = random.chance(0.5) ? 1.0 : -1
        line([(x, ground + 1), (x, top + 3)], 1.3, iron)
        line([(x, top + 3), (x + side * 1.5, top + 0.4), (x + side * 7, top)], 1, iron)
        box(x - 1.5, ground - 3, 3, 4, iron)
        shape([(x + side * 5, top + 0.4), (x + side * 9.6, top + 0.4), (x + side * 8.6, top - 1.1), (x + side * 5.8, top - 1.1)], iron)
        let strength = settings.lamps, light = settings.light
        glow(x + side * 7.4, top + 2, 40, light, 0.55 * strength)
        glow(x + side * 7.4, top + 1.6, 7, light.mixed(with: .white, 0.5), strength)
        // A cone of lit rain below the lamp.
        context.saveGState()
        context.addLines(between: [CGPoint(x: x + side * 5.6, y: top + 1), CGPoint(x: x + side * 9.2, y: top + 1), CGPoint(x: x + side * 7.4 + 13, y: ground), CGPoint(x: x + side * 7.4 - 13, y: ground)])
        context.clip()
        fall(CGRect(x: x - 30, y: top, width: 60, height: 32), light.withAlpha(0.45 * strength), light.withAlpha(0.05))
        context.restoreGState()
    }

    mutating func tree(_ x: Double, _ foot: Double, _ size: Double, _ color: RGBA) {
        let bark = color.mixed(with: .black, 0.4), lean = pick(-0.12, 0.12) * size, broad = pick(0.75, 1.15)
        line([(x, foot), (x + lean * 0.4, foot - size * 0.6), (x + lean, foot - size * 1.3)], size * 0.1, bark)
        for side in [-1.0, 1] { line([(x + lean * 0.4, foot - size * 0.6), (x + side * size * 0.42 * broad, foot - size * 1.1)], size * 0.055, bark) }
        // Several clumps of leaves, each lit from above.
        let tones = [color.mixed(with: .black, 0.2), color.mixed(with: .black, 0.14), color.mixed(with: .black, 0.08)] + [0.1, 0.2, 0.3].map { color.mixed(with: settings.skyLow, $0) }
        for clump in 0..<5 {
            let turn = Double(clump) * 1.26 + pick(-0.4, 0.4), reach = clump == 0 ? 0 : size * 0.42
            let cx = x + lean + cos(turn) * reach * 1.25 * broad, cy = foot - size * 1.12 + sin(turn) * reach * 0.75, r = size * pick(0.3, 0.44)
            for i in 0..<11 {
                let angle = pick(0, 6.28), away = sqrt(pick(0, 1)) * r * 0.8, dot = size * pick(0.13, 0.27), up = -sin(angle) * away / r
                let tone = tones[i < 4 ? 0 : 1 + Int((up + 1) * 2.49)]
                disc(cx + cos(angle) * away * 1.15 * broad, cy + sin(angle) * away, dot * 1.2, dot * 0.85, tone)
            }
        }
    }

    // MARK: Neon street

    mutating func neon() {
        let wall = RGBA(0.07, 0.05, 0.13)
        // Towers behind the shops.
        var x = -10.0
        while x < width {
            let w = pick(16, 40), h = pick(36, 62)
            building(x, ground - h, w, h, hazed(wall, 0.4), layer: 1)
            x += w + pick(0, 14)
        }
        let signs = [RGBA(1, 0.2, 0.55), RGBA(0.15, 0.85, 1), RGBA(1, 0.75, 0.2), RGBA(0.6, 0.35, 1), RGBA(0.25, 1, 0.6), RGBA(1, 0.35, 0.2)]
        x = -6
        while x < width {
            let w = pick(30, 58), h = pick(26, 44), top = ground - h, tone = wall.mixed(with: signs[random.int(0..<signs.count)], pick(0.03, 0.14))
            fall(CGRect(x: x, y: top, width: w, height: h), tone.mixed(with: .black, 0.1), tone.mixed(with: .black, 0.5))
            box(x, top, w, 1.2, tone.mixed(with: .white, 0.16))
            // Upper windows with curtains of light.
            var wx = x + 4
            while wx < x + w - 6 {
                if random.chance(0.6) {
                    let lit = random.chance(0.55), color = lit ? RGBA(1, pick(0.6, 0.85), pick(0.35, 0.7)).mixed(with: tone, 0.35) : tone.mixed(with: .black, 0.4)
                    box(wx, top + 5, 4, 5.4, color)
                    box(wx + 1.8, top + 5, 0.4, 5.4, tone.mixed(with: .black, 0.5))
                }
                wx += 7.4
            }
            shop(x + 2, w - 4, signs[random.int(0..<signs.count)], signs[random.int(0..<signs.count)])
            if random.chance(0.8) { sign(x + pick(5, w - 8), top + pick(2, 8), signs[random.int(0..<signs.count)]) }
            x += w + (random.chance(0.25) ? pick(3, 9) : 0.6)
        }
        // Lanterns on a sagging wire.
        x = pick(20, 90)
        while x < width {
            let span = pick(60, 100), y = pick(12, 20), color = signs[random.int(0..<3)]
            var last = (x, y)
            for i in 1...10 {
                let t = Double(i) / 10, next = (x + span * t, y + 9 * 4 * t * (1 - t))
                line([last, next], 0.4, RGBA(0, 0, 0, 0.8))
                if i % 2 == 0, i < 10 {
                    glow(next.0, next.1 + 3, 11, color, 0.5 * settings.lamps)
                    disc(next.0, next.1 + 3, 4, 4.6, color.mixed(with: .white, 0.25))
                    disc(next.0, next.1 + 3, 1.8, 4.6, color.mixed(with: .white, 0.6))
                }
                last = next
            }
            x += span + pick(80, 240)
        }
    }

    private mutating func shop(_ x: Double, _ w: Double, _ light: RGBA, _ stripe: RGBA) {
        let top = ground - 14, warm = RGBA(1, 0.82, 0.55).mixed(with: light, 0.4)
        fall(CGRect(x: x, y: top, width: w, height: 14), warm.mixed(with: .black, 0.1), warm.mixed(with: .black, 0.55))
        // Shelves, goods and posts stand dark against the light.
        for _ in 0..<Int(w / 2.4) {
            let gx = pick(x + 1, x + w - 3), gh = pick(1.5, 6)
            box(gx, ground - gh, pick(1, 2.6), gh, RGBA(pick(0.05, 0.35), pick(0.03, 0.2), pick(0.08, 0.3)))
        }
        for post in stride(from: x, through: x + w, by: max(6, w / 3)) { box(post - 0.5, top, 1, 14, RGBA(0.03, 0.02, 0.06)) }
        let door = x + w * pick(0.15, 0.7)
        box(door, ground - 11, 5.5, 11, warm.mixed(with: .white, 0.25))
        box(door + 2.5, ground - 11, 0.5, 11, RGBA(0.1, 0.05, 0.1))
        // Awning.
        let count = max(3, Int(w / 4)), step = w / Double(count)
        for i in 0..<count {
            let sx = x + Double(i) * step, color = i % 2 == 0 ? stripe.mixed(with: .black, 0.35) : RGBA(0.85, 0.82, 0.88).mixed(with: .black, 0.3)
            shape([(sx + 0.6, top - 3.5), (sx + step + 0.6, top - 3.5), (sx + step, top + 1.4), (sx, top + 1.4)], color)
            disc(sx + step / 2, top + 1.4, step, 2, color)
        }
        glow(x + w / 2, ground - 5, w * 0.7, warm, 0.34 * settings.lamps)
    }

    /// Glowing tubes bent into simple figures.
    private mutating func sign(_ x: Double, _ y: Double, _ color: RGBA) {
        let kind = random.int(0..<7), path = CGMutablePath()
        switch kind {
        case 0: path.addEllipse(in: CGRect(x: x - 5, y: y, width: 10, height: 10)); path.addEllipse(in: CGRect(x: x - 2.4, y: y + 2.6, width: 4.8, height: 4.8))
        case 1:
            let arrow: [(Double, Double)] = [(-7.0, 3.0), (2, 3), (2, 0), (8, 5), (2, 10), (2, 7), (-7, 7), (-7, 3)]
            path.addLines(between: arrow.map { CGPoint(x: x + $0.0, y: y + $0.1) })
        case 2:
            let cocktail: [(Double, Double)] = [(-6.0, 0.0), (6, 0), (0, 6.5), (0, 11), (-3, 11), (3, 11), (0, 11), (0, 6.5), (-6, 0)]
            path.addLines(between: cocktail.map { CGPoint(x: x + $0.0, y: y + $0.1) })
        case 3:
            // A star.
            path.addLines(between: (0..<11).map { i in
                let angle = Double(i) * .pi / 5, reach = i % 2 == 0 ? 6.0 : 2.7
                return CGPoint(x: x + sin(angle) * reach, y: y + 6 - cos(angle) * reach)
            })
        case 4:
            for i in 0..<3 {
                let level = y + Double(i) * 4
                path.addLines(between: [CGPoint(x: x - 6, y: level + 2), CGPoint(x: x - 2, y: level), CGPoint(x: x + 2, y: level + 2), CGPoint(x: x + 6, y: level)])
            }
        case 5:
            // A cup with steam.
            path.addLines(between: [(-5.0, 5.0), (5, 5), (3.6, 11.5), (-3.6, 11.5), (-5, 5)].map { CGPoint(x: x + $0.0, y: y + $0.1) })
            path.addEllipse(in: CGRect(x: x + 4.4, y: y + 6, width: 3.4, height: 3.6))
            for i in -1...1 {
                let steam = x + Double(i) * 2.6
                path.move(to: CGPoint(x: steam, y: y + 3))
                path.addQuadCurve(to: CGPoint(x: steam, y: y - 1), control: CGPoint(x: steam + 2, y: y + 1))
            }
        default:
            // An upright board with blocks of light.
            box(x - 4, y - 3, 8, 21, RGBA(0.03, 0.02, 0.05))
            path.addRect(CGRect(x: x - 3.4, y: y - 2.4, width: 6.8, height: 19.8))
            for i in 0..<4 where i != kind % 4 { path.addRect(CGRect(x: x - 1.6, y: y + Double(i) * 4.5 - 0.4, width: 3.2, height: 2.6)) }
        }
        glow(x, y + 6, 24, color, 0.5 * settings.lamps)
        for (width, tone) in [(2.6, color.withAlpha(0.4)), (1.3, color), (0.5, color.mixed(with: .white, 0.75))] {
            context.addPath(path)
            context.setStrokeColor(tone.cgColor)
            context.setLineWidth(width)
            context.strokePath()
        }
    }
}

extension RGBA {
    fileprivate func withAlpha(_ alpha: Double) -> RGBA { RGBA(red, green, blue, alpha) }
}
