import CoreGraphics
import Metal
import simd

/// The rare visitors: comets, ships and satellites, one at a time with quiet minutes between.
@MainActor
struct SpaceTraffic {
    /// Must match SpaceComet in SpacePlanets.metal.
    private struct Comet {
        var head: SIMD2<Float>, tail: SIMD2<Float>
        var light: Float, time: Float
    }

    private struct Ship {
        var place: SIMD2<Float>, speed: SIMD2<Float>
        var kind: Int
        var size: Float
        var age: Float = 0
    }

    private let settings: SpaceSettings
    private let layout: Layout
    private let bar: SIMD2<Float>
    private let sheet: SpriteSheet
    private var random = Random(seed: 9)
    private var comet: Comet?
    private var cometSpeed = SIMD2<Float>.zero
    private var cometAge: Float = 0, cometLife: Float = 30
    private var untilComet: Float = 1
    private var ship: Ship?
    private var untilShip: Float = 7

    init(_ settings: SpaceSettings, _ layout: Layout) {
        self.settings = settings
        self.layout = layout
        bar = SIMD2(layout.points, layout.height / layout.scale)
        sheet = Self.paintShips()
    }

    mutating func step(_ dt: Float) {
        if settings.comets { moveComet(dt) }
        if settings.ships { moveShip(dt) }
    }

    private mutating func moveComet(_ dt: Float) {
        if comet == nil {
            untilComet -= dt
            guard untilComet <= 0 else { return }
            let left = random.chance(0.5)
            cometSpeed = SIMD2(random.float(9...15) * (left ? 1 : -1), random.float(0.15...0.4))
            cometAge = 0
            cometLife = random.float(24...38)
            let tail = SIMD2(-simd_sign(cometSpeed.x), Float(-0.075)) * min(random.float(80...150), bar.x * 0.4)
            comet = Comet(head: SIMD2(random.float(left ? 0.05...0.7 : 0.3...0.95) * bar.x, random.float(0.18...0.42) * bar.y), tail: tail, light: 0, time: 0)
        }
        guard var current = comet else { return }
        cometAge += dt
        current.time = cometAge
        current.head += cometSpeed * dt
        current.light = min(1, cometAge / 4, (cometLife - cometAge) / 5)
        comet = current
        if cometAge > cometLife {
            comet = nil
            untilComet = random.float(12...35)
        }
    }

    private mutating func moveShip(_ dt: Float) {
        if ship == nil {
            untilShip -= dt
            guard untilShip <= 0 else { return }
            let left = random.chance(0.5), kind = random.int(0..<3)
            let size = random.float(0.75...1.15) * (kind == 0 ? 1 : 0.85)
            let speed = kind == 0 ? random.float(26...40) : random.float(9...14)
            ship = Ship(place: SIMD2(left ? -30 : bar.x + 30, random.float(0.22...0.7) * bar.y), speed: SIMD2(left ? speed : -speed, random.float(-0.12...0.12)), kind: kind, size: size)
        }
        guard var current = ship else { return }
        current.age += dt
        current.place += current.speed * dt
        ship = current
        if current.place.x < -40 || current.place.x > bar.x + 40 {
            ship = nil
            untilShip = random.float(14...40)
        }
    }

    func drawComet(_ frame: Frame, _ buffer: MTLBuffer) {
        guard let comet, comet.light > 0 else { return }
        frame.instances(vertex: "spaceCometVertex", fragment: "spaceCometFragment", buffer, count: 1, vertexCount: 4, comet)
    }

    func drawShip(_ frame: Frame) {
        guard let ship else { return }
        let u = layout.scale, k = ship.size * u, facing: Float = ship.speed.x < 0 ? -1 : 1
        let bob = SIMD2<Float>(0, 0.7 * sin(ship.age * 0.9)) * u
        let center = ship.place * u + bob
        var lights: [Shape] = []
        if ship.kind == 0 {
            // Engine plume that breathes, longest close to the nozzle.
            let pulse = 0.85 + 0.15 * sin(ship.age * 23) * sin(ship.age * 9.1)
            for (length, width, strength) in [(Float(15), Float(1.5), Float(0.35)), (8, 1.1, 0.6), (3.5, 0.8, 1)] {
                let from = center + SIMD2(-9.5 * facing, 0.2) * k
                var plume = Shape.line(from, from - SIMD2(length * pulse * facing, 0) * k, width: width * k, RGBA(0.35, 0.7, 1).light(strength * pulse))
                plume.softness = 1.6 * k
                lights.append(plume)
            }
        }
        frame.shapes(lights)
        var sprite = Sprite(center: center, halfSize: sheet.halfSize * k / 6, frame: ship.kind)
        sprite.halfSize.x *= facing
        sprite.rotation = ship.kind == 1 ? 0.12 * sin(ship.age * 0.21) : 0.02 * sin(ship.age * 0.7) * facing
        frame.sprites(sheet, [sprite])
        // Position lights: a short flash every second and a half.
        let beat = ship.age.truncatingRemainder(dividingBy: 1.5)
        guard beat < 0.16 else { return }
        let lamp = center + SIMD2((ship.kind == 0 ? -4 : 0) * facing, ship.kind == 0 ? -3.4 : -1.6) * k
        frame.shapes([.glow(lamp.x, lamp.y, 4 * k, RGBA(1, 0.3, 0.25).light(0.8)), .disc(lamp.x, lamp.y, 0.45 * k, RGBA.white.simd)])
    }

    /// An explorer ship, a satellite and a small station, at six pixels per point.
    private static func paintShips() -> SpriteSheet {
        SpriteSheet(count: 3, width: 168, height: 84) { context, kind in
            context.translateBy(x: 84, y: 42)
            context.scaleBy(x: 6, y: 6)
            switch kind {
            case 0: paintExplorer(context)
            case 1: paintSatellite(context)
            default: paintStation(context)
            }
        }
    }

    private static func fill(_ context: CGContext, _ points: [CGPoint], top: RGBA, bottom: RGBA) {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        context.saveGState()
        context.addPath(path)
        context.clip()
        let box = path.boundingBox
        let gradient = CGGradient(colorsSpace: nil, colors: [top.cgColor, bottom.cgColor] as CFArray, locations: nil)!
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: box.minY), end: CGPoint(x: 0, y: box.maxY), options: [])
        context.restoreGState()
    }

    private static func paintExplorer(_ context: CGContext) {
        let light = RGBA(0.86, 0.9, 0.95), dark = RGBA(0.2, 0.23, 0.3)
        // Far fin, hull, near wing, cockpit.
        fill(context, [CGPoint(x: -8, y: -1), CGPoint(x: -9.6, y: -3.6), CGPoint(x: -7.4, y: -3.6), CGPoint(x: -2.5, y: -1)], top: RGBA(0.55, 0.6, 0.68), bottom: dark)
        fill(context, [CGPoint(x: -9.4, y: -1.1), CGPoint(x: -3, y: -1.9), CGPoint(x: 5, y: -1.5), CGPoint(x: 11.4, y: 0.3), CGPoint(x: 5, y: 1.4), CGPoint(x: -9.4, y: 1.2)], top: light, bottom: dark)
        fill(context, [CGPoint(x: -8.6, y: 0.5), CGPoint(x: 1.6, y: 0.5), CGPoint(x: -4.4, y: 3), CGPoint(x: -8.8, y: 3.2)], top: RGBA(0.62, 0.67, 0.75), bottom: RGBA(0.13, 0.15, 0.2))
        fill(context, [CGPoint(x: 3.6, y: -1.35), CGPoint(x: 7.6, y: -0.75), CGPoint(x: 6.6, y: -0.25), CGPoint(x: 3.2, y: -0.4)], top: RGBA(0.35, 0.85, 1), bottom: RGBA(0.05, 0.2, 0.4))
        context.setFillColor(RGBA(1, 0.5, 0.15).cgColor)
        context.fill([CGRect(x: -6.8, y: -0.35, width: 7.6, height: 0.35)])
        context.setFillColor(RGBA(0.1, 0.12, 0.16, 0.8).cgColor)
        context.fill([CGRect(x: -2.2, y: -1.8, width: 0.2, height: 2.6), CGRect(x: 1.9, y: -1.6, width: 0.2, height: 2.6), CGRect(x: -9.9, y: -0.9, width: 0.8, height: 1.9)])
        context.setFillColor(RGBA(1, 0.92, 0.65).cgColor)
        for x in stride(from: -5.6, to: 1, by: 1.1) { context.fill([CGRect(x: x, y: -1.05, width: 0.45, height: 0.35)]) }
    }

    private static func paintPanel(_ context: CGContext, _ box: CGRect, cells: Int) {
        fill(context, [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY), CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY)],
             top: RGBA(0.32, 0.5, 0.95), bottom: RGBA(0.07, 0.12, 0.38))
        context.setStrokeColor(RGBA(0.75, 0.85, 1, 0.75).cgColor)
        context.setLineWidth(0.16)
        context.stroke(box)
        for i in 1..<cells {
            let x = box.minX + box.width * CGFloat(i) / CGFloat(cells)
            context.strokeLineSegments(between: [CGPoint(x: x, y: box.minY), CGPoint(x: x, y: box.maxY)])
        }
        context.strokeLineSegments(between: [CGPoint(x: box.minX, y: box.midY), CGPoint(x: box.maxX, y: box.midY)])
    }

    private static func paintSatellite(_ context: CGContext) {
        context.setFillColor(RGBA(0.7, 0.72, 0.78).cgColor)
        context.fill([CGRect(x: -11, y: -0.2, width: 22, height: 0.4)])
        paintPanel(context, CGRect(x: -11.5, y: -1.8, width: 8.4, height: 3.6), cells: 5)
        paintPanel(context, CGRect(x: 3.1, y: -1.8, width: 8.4, height: 3.6), cells: 5)
        fill(context, [CGPoint(x: -1.8, y: -1.9), CGPoint(x: 1.8, y: -1.9), CGPoint(x: 1.8, y: 1.9), CGPoint(x: -1.8, y: 1.9)], top: RGBA(1, 0.84, 0.45), bottom: RGBA(0.42, 0.25, 0.08))
        context.setFillColor(RGBA(0.92, 0.94, 0.98).cgColor)
        context.fillEllipse(in: CGRect(x: -1.7, y: 2.1, width: 3.4, height: 1.5))
        context.fill([CGRect(x: -0.12, y: -3.8, width: 0.24, height: 2)])
    }

    private static func paintStation(_ context: CGContext) {
        paintPanel(context, CGRect(x: -11.5, y: -5.4, width: 5, height: 3.6), cells: 3)
        paintPanel(context, CGRect(x: -11.5, y: 1.8, width: 5, height: 3.6), cells: 3)
        paintPanel(context, CGRect(x: 6.5, y: -5.4, width: 5, height: 3.6), cells: 3)
        paintPanel(context, CGRect(x: 6.5, y: 1.8, width: 5, height: 3.6), cells: 3)
        context.setFillColor(RGBA(0.6, 0.63, 0.7).cgColor)
        context.fill([CGRect(x: -9.2, y: -5, width: 0.4, height: 10), CGRect(x: 8.8, y: -5, width: 0.4, height: 10), CGRect(x: -9, y: -0.25, width: 18, height: 0.5)])
        for (x, width, height) in [(-5.5, 4.6, 2.4), (-0.7, 5.4, 3.0), (4.9, 2.6, 1.9)] {
            fill(context, [CGPoint(x: x, y: -height / 2), CGPoint(x: x + width, y: -height / 2), CGPoint(x: x + width, y: height / 2), CGPoint(x: x, y: height / 2)],
                 top: RGBA(0.92, 0.94, 0.97), bottom: RGBA(0.24, 0.26, 0.32))
        }
        context.setFillColor(RGBA(1, 0.88, 0.55).cgColor)
        for x in [-4.8, -3.7, 0.2, 1.4, 2.6] { context.fill([CGRect(x: x, y: -0.4, width: 0.5, height: 0.5)]) }
    }
}
