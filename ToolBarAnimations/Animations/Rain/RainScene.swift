import Foundation
import Metal
import simd

/// Rain over a place at the edge of the light, or running down a window in front of it.
/// Falling drops and splashes live entirely on the GPU; this class handles what has a will of
/// its own: lightning, people, cars, the umbrella and the water on the glass.
final class RainScene: ToolbarScene {
    typealias Settings = RainSettings

    static let info = SceneInfo(id: "rain", title: "Rain", symbol: "cloud.rain",
                                summary: "Rain on shining streets, in the jungle or on your window. The pointer opens an umbrella, or wipes the glass.", opacity: 0.96)

    /// Must match RainUniforms in Rain.h.
    private struct Uniforms {
        var skyTop: SIMD4<Float>, skyLow: SIMD4<Float>, light: SIMD4<Float>, rain: SIMD4<Float>, ground: SIMD4<Float>
        var shelter: SIMD4<Float>
        var flash: SIMD2<Float>, sun: SIMD2<Float>
        var clock: Float, fall: Float
        var horizon: Float
        var wind: Float, streak: Float, brightness: Float
        var mist: Float, wet: Float, clouds: Float
        var hasScene: Float
        var splash: Float
    }

    /// Must match RainGlassUniforms in RainGlass.metal.
    private struct GlassUniforms {
        var tint: SIMD4<Float>
        var cars: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
        var flash: SIMD2<Float>
        var clock: Float
        var fog: Float, beads: Float
        var cell: Float
        var columns: Int32, rows: Int32
    }

    /// Must match RainDrop in Rain.metal.
    private struct Drop {
        var place: Float, start: Float
        var depth: Float
        var seed: Float
    }

    private struct Walker {
        var x: Float
        var speed: Float
        var phase: Float
        var coat: Int
        var size: Float
    }

    private struct Car {
        var x: Float
        /// Pixels per second; negative to the left.
        var speed: Float
        var y: Float
    }

    private struct Bolt {
        var strokes: [(from: SIMD2<Float>, to: SIMD2<Float>, width: Float)]
        var age: Float = 0
    }

    private var settings: RainSettings
    private let layout: Layout
    private let art: RainArt
    private let glass: RainGlass?
    private let drops: MTLBuffer, dropCount: Int, splashCount: Int
    private var random = Random(seed: 61)
    private var clock: Float = 50, fall: Float = 100
    private var walkers: [Walker] = []
    private var cars: [Car] = []
    private var bolts: [Bolt] = []
    private var flash = SIMD2<Float>.zero
    private var nextBolt: Float = 2.93
    private var shelter = SIMD2<Float>.zero, shelterOpen: Float = 0

    private var unit: Float { layout.height / 78 }
    private var horizon: Float { layout.height * Float(RainArt.horizon) }

    init(settings: RainSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        art = RainArt(settings, layout)
        glass = settings.view == .window ? RainGlass(settings, layout) : nil
        dropCount = settings.view == .window ? 0 : Int(Float(settings.amount) * layout.width / layout.height * 52)
        // Not every drop needs to be seen landing.
        splashCount = dropCount * 2 / 5
        var random = Random(seed: 17)
        let rain = (0..<max(1, dropCount)).map { _ in Drop(place: random.float(), start: random.float(), depth: pow(random.float(), 1.4), seed: random.float()) }
        drops = GPU.shared.makeBuffer(rain)
        // A card shows its first strike right away.
        if layout.isPreview { nextBolt = 1.9 }
        populate()
    }

    func apply(_ settings: RainSettings) -> Bool {
        var old = self.settings, new = settings
        // These only change numbers the shaders read.
        let light: [WritableKeyPath<RainSettings, Double>] = [\.mist, \.wet, \.lightning, \.splashes], motion: [WritableKeyPath<RainSettings, Double>] = [\.speed, \.size, \.wind, \.clouds]
        for path in light { old[keyPath: path] = 0; new[keyPath: path] = 0 }
        if settings.view != .window {
            for path in motion { old[keyPath: path] = 0; new[keyPath: path] = 0 }
            old.shelter = false
            new.shelter = false
        }
        guard old == new else { return false }
        self.settings = settings
        return true
    }

    private func populate() {
        guard settings.view != .rainOnly else { return }
        let span = layout.width / layout.height, life = Float(settings.life)
        if settings.view == .outside {
            for _ in 0..<Int((span * life * 0.24).rounded(.up)) {
                walkers.append(Walker(x: random.float() * layout.width, speed: random.float(8...13) * unit * (random.chance(0.5) ? 1 : -1), phase: random.float(), coat: random.int(0..<RainArt.coats), size: random.float(0.72...0.86)))
            }
        }
        let hasRoad = settings.place == .city || settings.place == .neon || settings.view == .window
        for i in 0..<(life > 0 && hasRoad ? min(4, Int(life * 3) + 1) : 0) {
            cars.append(Car(x: random.float() * layout.width, speed: random.float(38...62) * unit * (i % 2 == 0 ? 1 : -1), y: i % 2 == 0 ? 0.945 : 0.875))
        }
    }

    // MARK: Movement

    func step(_ dt: Float, _ input: SceneInput) {
        clock += dt
        fall += dt * Float(settings.speed)
        if clock > 7200 { clock -= 7200 }
        if fall > 7200 { fall -= 7200 }
        for i in walkers.indices {
            walkers[i].x += walkers[i].speed * dt
            walkers[i].phase += abs(walkers[i].speed) * dt / (17 * unit * walkers[i].size)
            if walkers[i].phase > 1 { walkers[i].phase -= 1 }
            if walkers[i].x > layout.width + 30 * unit { walkers[i].x = -30 * unit } else if walkers[i].x < -30 * unit { walkers[i].x = layout.width + 30 * unit }
        }
        for i in cars.indices {
            cars[i].x += cars[i].speed * dt
            // A longer way outside the picture leaves pauses in the traffic.
            let room = layout.height * 9
            if cars[i].x > layout.width + room { cars[i].x = -room } else if cars[i].x < -room { cars[i].x = layout.width + room }
        }
        storm(dt)
        if let glass { return glass.step(dt, input.pointer) }
        if let pointer = input.pointer, settings.shelter {
            // The umbrella swings a little behind the pointer.
            shelter = shelterOpen < 0.02 ? pointer : shelter + (pointer - shelter) * min(1, dt * 14)
            shelterOpen += (1 - shelterOpen) * min(1, dt * 7)
        } else {
            shelterOpen *= 1 - min(1, dt * 6)
        }
    }

    // MARK: Lightning

    private func storm(_ dt: Float) {
        for i in bolts.indices { bolts[i].age += dt }
        bolts.removeAll { $0.age > 1.6 }
        guard settings.lightning > 0 else { return flash = .zero }
        nextBolt -= dt
        if nextBolt < 0 {
            nextBolt = random.float(4...13) / Float(0.35 + settings.lightning)
            strike()
        }
        guard let age = bolts.last?.age else {
            flash.y *= 1 - min(1, dt * 3)
            return
        }
        // The first stroke, a weaker second one, and a slow afterglow.
        flash.y = Float(0.5 + 0.5 * settings.lightning) * (0.75 * exp(-age * 9) + (age > 0.13 ? 0.6 * exp(-(age - 0.13) * 7) : 0) + 0.22 * exp(-age * 2.4))
    }

    private func strike() {
        let u = unit, x = random.float(0.03...0.97) * layout.width, isCrawler = random.chance(0.45)
        flash.x = x
        var strokes: [(from: SIMD2<Float>, to: SIMD2<Float>, width: Float)] = []

        /// Jagged steps that keep their general direction and send out thinner arms.
        func grow(_ start: SIMD2<Float>, _ angle: Float, _ length: Float, _ width: Float, _ depth: Int) {
            var at = start, left = length, heading = angle
            while left > 0, strokes.count < 130 {
                let step = random.float(3...8) * u
                heading = angle + random.float(-0.85...0.85)
                let next = at + SIMD2(cos(heading), sin(heading)) * step
                strokes.append((at, next, width * (0.45 + 0.55 * left / length)))
                if depth < 3, random.chance(0.17) {
                    grow(next, angle + random.float(0.35...0.95) * (random.chance(0.5) ? 1 : -1), left * random.float(0.25...0.6), width * 0.55, depth + 1)
                }
                at = next
                left -= step
                if at.y > horizon - 5 * u { break }
            }
        }
        if isCrawler {
            // Runs along the clouds in both directions.
            for angle: Float in [0.06, 3.08] { grow(SIMD2(x, random.float(6...16) * u), angle, random.float(120...260) * u, 1.5 * u, 0) }
        } else {
            grow(SIMD2(x, -4 * u), .pi / 2 + random.float(-0.35...0.35), 95 * u, 2 * u, 0)
        }
        bolts.append(Bolt(strokes: strokes))
    }

    private func drawBolts(in frame: Frame) {
        for bolt in bolts {
            let light = max(0, 1.15 * exp(-bolt.age * 6) + (bolt.age > 0.13 ? 0.85 * exp(-(bolt.age - 0.13) * 5) : 0)), ember = 0.3 * exp(-bolt.age * 2.6)
            guard light + ember > 0.02 else { continue }
            var shapes: [Shape] = []
            for stroke in bolt.strokes where !layout.isHidden(stroke.from.x, margin: 6) {
                var halo = Shape.line(stroke.from, stroke.to, width: stroke.width, SIMD4(0.3, 0.36, 0.95, 0) * (0.28 * light + 0.3 * ember))
                halo.softness = 7 * unit
                shapes.append(halo)
            }
            for stroke in bolt.strokes where !layout.isHidden(stroke.from.x, margin: 6) {
                shapes.append(.line(stroke.from, stroke.to, width: stroke.width * 0.8, SIMD4(0.9 * min(1, light) + 0.35 * ember, 0.92 * min(1, light) + 0.3 * ember, min(1, light) + 0.7 * ember, min(1, light * 0.6))))
            }
            frame.shapes(shapes)
        }
    }

    // MARK: Drawing

    func draw(in frame: Frame) {
        if let glass { return drawWindow(glass, in: frame) }
        let hasScene = settings.view == .outside, u = unit
        let half = 32 * u * shelterOpen
        // Without a background the drops have to stand out from a light menu bar too.
        let rainColor = hasScene || layout.isDark ? settings.rain.simd : settings.rain.mixed(with: RGBA(0.05, 0.15, 0.35), 0.7).simd
        let uniforms = Uniforms(
            skyTop: settings.skyTop.simd, skyLow: settings.skyLow.simd, light: settings.light.simd, rain: rainColor, ground: settings.ground.simd,
            shelter: SIMD4(shelter.x, shelter.y, half, shelterOpen > 0.05 ? 1 : 0), flash: flash,
            sun: settings.sun ? SIMD2(layout.width * 0.38, layout.height * 0.4) : SIMD2(-1e5, 0), clock: clock, fall: fall, horizon: horizon,
            wind: Float(settings.wind), streak: Float(settings.size), brightness: hasScene ? 1 : 1.7, mist: Float(settings.mist), wet: Float(settings.wet), clouds: Float(settings.clouds),
            hasScene: hasScene ? 1 : 0, splash: Float(settings.splashes)
        )
        frame.encoder.setFragmentTexture(art.picture.texture, index: 0)
        frame.encoder.setVertexTexture(art.picture.texture, index: 0)
        if hasScene {
            frame.shader("rainBack", uniforms)
            drawBolts(in: frame)
            drawStreet(in: frame)
        } else {
            drawBolts(in: frame)
        }
        frame.encoder.setVertexTexture(art.picture.texture, index: 0)
        frame.instances(vertex: "rainStreakVertex", fragment: "rainStreakFragment", drops, count: dropCount, vertexCount: 4, uniforms)
        if settings.splashes > 0 { frame.instances(vertex: "rainSplashVertex", fragment: "rainSplashFragment", drops, count: splashCount, vertexCount: 4, uniforms) }
        drawUmbrella(in: frame)
    }

    private func drawStreet(in frame: Frame) {
        let u = unit
        var sprites: [Sprite] = []
        for walker in walkers where !layout.isHidden(walker.x, margin: 14 * u) {
            let half = art.people.halfSize / Float(RainArt.scale) * walker.size * u, foot = horizon + 5 * u
            let picture = walker.coat * RainArt.steps + min(RainArt.steps - 1, Int(walker.phase * Float(RainArt.steps))), facing: Float = walker.speed > 0 ? 1 : -1
            sprites.append(Sprite(center: SIMD2(walker.x + sin(clock * 3 + walker.x) * 0.5 * u, foot + half.y * 0.72), halfSize: SIMD2(half.x * facing, -half.y * 0.75), alpha: 0.28 * Float(settings.wet), frame: picture))
            sprites.append(Sprite(center: SIMD2(walker.x, foot - half.y), halfSize: SIMD2(half.x * facing, half.y), frame: picture))
        }
        var shapes: [Shape] = []
        // Cars are far enough away to be only a dark body between their lights.
        if settings.view == .outside {
            for car in cars where !layout.isHidden(car.x, margin: 30 * u) && car.x > -60 * u && car.x < layout.width + 60 * u {
                addCar(car, to: &shapes)
            }
        }
        frame.sprites(art.people, sprites)
        frame.shapes(shapes)
    }

    private func addCar(_ car: Car, to shapes: inout [Shape]) {
        let u = unit, way: Float = car.speed > 0 ? 1 : -1, y = layout.height * car.y, x = car.x
        let body = SIMD4<Float>(0.035, 0.04, 0.06, 1), pane = settings.skyLow.mixed(with: settings.light, 0.3).simd(alpha: 0.55)
        func box(_ cx: Float, _ cy: Float, _ w: Float, _ h: Float, _ r: Float, _ color: SIMD4<Float>) {
            shapes.append(Shape(center: SIMD2(x + cx * way * u, y + cy * u), halfSize: SIMD2(w, h) * u, color: color, radius: r * u))
        }
        // Shadow, light on the wet road, spray, then the car.
        shapes.append(Shape(center: SIMD2(x, y + 1 * u), halfSize: SIMD2(17, 0.6) * u, color: SIMD4(0, 0, 0, 0.6), radius: 0.6 * u, softness: 3 * u))
        for (side, color) in [(Float(1), SIMD4<Float>(1, 0.92, 0.72, 0)), (-1, SIMD4<Float>(1, 0.12, 0.06, 0))] {
            let reach: Float = side > 0 ? 26 : 9
            shapes.append(Shape(center: SIMD2(x + side * way * (17 + reach * 0.75) * u, y + 1.4 * u), halfSize: SIMD2(reach * 0.55, 0.4) * u, color: color * (side > 0 ? 0.4 : 0.28), radius: 0.4 * u, softness: 7 * u))
        }
        for i in 0..<5 {
            let t = (clock * 2.3 + Float(i) * 0.2).truncatingRemainder(dividingBy: 1)
            shapes.append(.glow(x - way * (13 + 14 * t) * u, y - (0.5 + 5 * t * (1 - t) * 2.4) * u, (2 + 3 * t) * u, settings.rain.simd(alpha: 0.24 * (1 - t))))
        }
        box(-1, -9.2, 9, 3.4, 3, body)
        box(-1, -9, 7.6, 2.3, 1.8, pane)
        box(-1, -9, 0.5, 2.6, 0, body)
        box(0, -4.4, 16.5, 3.2, 2.2, body)
        shapes.append(.line(SIMD2(x - 14 * u, y - 7.2 * u), SIMD2(x + 14 * u, y - 7.2 * u), width: 0.7 * u, settings.skyLow.simd(alpha: 0.5)))
        for wheel: Float in [-9.5, 9.5] {
            box(wheel, -1.2, 2.7, 2.7, 2.7, SIMD4(0.01, 0.01, 0.015, 1))
            box(wheel, -1.2, 1.2, 1.2, 1.2, SIMD4(0.2, 0.21, 0.24, 1))
        }
        let front = SIMD2(x + 16 * way * u, y - 4.8 * u), rear = SIMD2(x - 16.2 * way * u, y - 5 * u)
        shapes.append(.glow(front.x, front.y, 13 * u, SIMD4(0.9, 0.8, 0.58, 0) * 0.55))
        shapes.append(.glow(front.x, front.y, 3.4 * u, SIMD4(1, 0.97, 0.88, 0) * 1.5))
        shapes.append(.glow(rear.x, rear.y, 8 * u, SIMD4(1, 0.1, 0.05, 0) * 0.45))
        shapes.append(.glow(rear.x, rear.y, 2.4 * u, SIMD4(1, 0.25, 0.15, 0) * 1.4))
    }

    private func drawUmbrella(in frame: Frame) {
        guard shelterOpen > 0.03 else { return }
        let u = unit, half = art.umbrella.halfSize / Float(RainArt.scale) * u * SIMD2(0.35 + 0.6 * shelterOpen, 0.95)
        let tilt = Float(settings.wind) * -0.22 + 0.03 * sin(clock * 1.3)
        frame.sprites(art.umbrella, [Sprite(center: shelter + SIMD2(0, 13 * u), halfSize: half, alpha: min(1, shelterOpen * 1.4), rotation: tilt)])
        // Rain bursts on the cloth and runs off its edge.
        let light = settings.rain.simd(alpha: 0.7 * shelterOpen)
        var shapes: [Shape] = []
        for i in 0..<16 {
            let turn = fall * (1.7 + 0.1 * Float(i % 5)) + Float(i) * 0.37, t = turn - turn.rounded(.down), spot = (turn.rounded(.down) * 0.618 + Float(i) * 0.383).truncatingRemainder(dividingBy: 1) * 2 - 1
            if i < 11 {
                let x = spot * 30, y = -9 + 19 * pow(abs(spot), 2.2)
                for side: Float in [-1, 1] { shapes.append(.disc(shelter.x + (x + side * t * 5) * u, shelter.y + (y - 8 * t * (1 - t) * 2) * u, 0.7 * u, light * (1 - t))) }
            } else {
                let x = [-32, -21, 21, 32, -10][i - 11] as Float, y = 12 + 46 * t * t
                shapes.append(.line(shelter + SIMD2(x, y) * u, shelter + SIMD2(x, y + 1 + 4 * t) * u, width: 1.1 * u, light * 0.8))
            }
        }
        frame.shapes(shapes)
    }

    private func drawWindow(_ glass: RainGlass, in frame: Frame) {
        func lights(_ i: Int) -> SIMD4<Float> {
            guard i < cars.count else { return .zero }
            let car = cars[i]
            return SIMD4(car.x, layout.height * (car.speed > 0 ? 0.72 : 0.6), (car.speed > 0 ? 13 : 9) * unit, car.speed > 0 ? 1 : -1)
        }
        let uniforms = GlassUniforms(tint: settings.rain.simd, cars: (lights(0), lights(1), lights(2), lights(3)), flash: flash, clock: clock, fog: Float(settings.fog),
                                     beads: Float(0.35 + 0.6 * settings.amount), cell: glass.cell, columns: Int32(glass.columns), rows: Int32(glass.rows))
        frame.encoder.setFragmentTexture(art.picture.texture, index: 0)
        frame.shader("rainGlass", uniforms, data: glass.wiped)
        glass.draw(in: frame, uniforms)
    }
}
