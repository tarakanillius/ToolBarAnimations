import Foundation
import Metal
import simd

/// A city that is awake. The skyline is designed and painted once; a shader then lights it,
/// switches its windows and mirrors it in the street, while cars, people and trains go about.
final class CityScene: ToolbarScene {
    static let info = SceneInfo(id: "city", title: "City", symbol: "building.2",
                                summary: "A living skyline with traffic, trains and neon, at any hour and in any weather. Windows light up where you point.", opacity: 0.95)
    static var themes: [Theme<CitySettings>] { CitySettings.themes }
    static var controls: [ControlGroup<CitySettings>] { CitySettings.controls }

    /// Must match CityUniforms in City.metal.
    private struct Uniforms {
        var zenith: SIMD4<Float> = .zero, horizon: SIMD4<Float> = .zero, haze: SIMD4<Float> = .zero
        var ambient: SIMD4<Float> = .zero, key: SIMD4<Float> = .zero
        var warm: SIMD4<Float> = .zero, cool: SIMD4<Float> = .zero, lamp: SIMD4<Float> = .zero
        var orb: SIMD4<Float> = .zero, plane: SIMD4<Float> = .zero, meteor: SIMD4<Float> = .zero, train: SIMD4<Float> = .zero
        var river: SIMD2<Float> = .zero
        var road: Float = 0, unit: Float = 1
        var lit: Float = 0, pace: Float = 0, schedule: Float = 0
        var lamps: Float = 0, stars: Float = 0, clouds: Float = 0, cloudDrift: Float = 0, fog: Float = 0, wet: Float = 0, snow: Float = 0
        var flash: Float = 0, exposure: Float = 1, lift: Float = 0
    }

    /// Must match CityFall in City.metal.
    private struct Fall {
        var color: SIMD4<Float>
        var unit: Float, slant: Float, speed: Float, road: Float
        var isSnow: Int32
    }

    private struct Neon {
        var center: SIMD2<Float>
        var sign: Int
        var phase: Float
    }

    private struct Burst {
        var center: SIMD2<Float>
        var color: SIMD4<Float>
        var age: Float
        var seed: UInt64
        static let duration: Float = 2.2
    }

    private var settings: CitySettings
    private let layout: Layout
    private let unit: Float
    private var random = Random(seed: 19)

    private var skyline: SpriteSheet
    private var plan: (lamps: [SIMD2<Float>], beacons: [SIMD2<Float>], crossings: [Float])
    private var neon: [Neon]
    private let cars = CityArt.cars(), signs = CityArt.neon()
    private var people: SpriteSheet
    private let nothing = GPU.shared.makeBuffer([Float](repeating: 0, count: 4))

    private var traffic: CityTraffic
    private var uniforms = Uniforms()
    private var hour: Float
    private var time: Float = 0
    private var untilClock: Float = 0

    private var train = (x: Float(-1e5), direction: Float(1)), untilTrain: Float = 3
    private var plane = (x: Float(-1e5), y: Float(0), direction: Float(1)), untilPlane: Float = 1
    private var meteor = (x: Float(0), y: Float(0), direction: Float(1), age: Float(9)), untilMeteor: Float = 12
    private var untilStrike: Float = 5, strike: Float = 9
    private var bursts: [Burst] = [], untilBurst: Float = 2.5

    init(settings: CitySettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        let architect = Self.makeArchitect(settings, layout)
        unit = architect.unit
        skyline = Self.makeSkyline(architect)
        plan = (architect.lamps, architect.beacons, architect.crossings)
        neon = Self.hang(architect.signs)
        people = CityArt.walkers(umbrellas: settings.weather == .rain)
        traffic = CityTraffic(width: layout.width, unit: architect.unit, crossings: architect.crossings, amount: Float(settings.traffic), people: settings.people, random: &random)
        hour = Float(settings.hour)
        uniforms.unit = unit
        uniforms.road = (CityArchitect.streetTop * unit).rounded()
        uniforms.river = architect.river
        uniforms.schedule = 40
        uniforms.lift = layout.isDark ? 0 : 0.55
        // Open with a train on its way in and a plane over the left side.
        train = (0.05 * layout.width, 1)
        plane = (0.16 * layout.width, 9 * unit, 1)
        takeSettings()
    }

    func apply(_ settings: CitySettings) -> Bool {
        let old = self.settings
        self.settings = settings
        if settings.heights != old.heights || Int(settings.variety) != Int(old.variety) || settings.bridge != old.bridge { return false }
        if settings.weather != old.weather { people = CityArt.walkers(umbrellas: settings.weather == .rain) }
        if settings.traffic != old.traffic || settings.people != old.people {
            traffic = CityTraffic(width: layout.width, unit: unit, crossings: plan.crossings, amount: Float(settings.traffic), people: settings.people, random: &random)
        }
        if settings.clock != old.clock || settings.clock == .fixed { hour = Float(settings.hour) }
        untilClock = 0
        takeSettings()
        return true
    }

    private static func makeArchitect(_ settings: CitySettings, _ layout: Layout) -> CityArchitect {
        CityArchitect(width: max(1, Int(layout.width)), height: max(1, Int(layout.height)), heights: Float(settings.heights), plan: Int(settings.variety), hasRiver: settings.bridge)
    }

    /// Slices: walls and lights of the far, middle and near row.
    private static func makeSkyline(_ architect: CityArchitect) -> SpriteSheet {
        let rows = [architect.far, architect.middle, architect.near]
        return SpriteSheet(count: 6, width: architect.width, height: architect.height) { context, i in
            let row = rows[i / 2], pixels = i % 2 == 0 ? row.walls : row.lights
            memcpy(context.data!, pixels, row.width * row.height * 4)
        }
    }

    private static func hang(_ signs: [CityArchitect.Sign]) -> [Neon] {
        var random = Random(seed: 5), tall = random.int(0..<CityArt.tallSigns), wide = random.int(0..<CityArt.wideSigns)
        return signs.map { sign in
            // Walk through the designs, so neighbors always differ.
            tall += 1
            wide += 1
            let design = sign.isTall ? tall * 3 % CityArt.tallSigns : CityArt.tallSigns + wide * 4 % CityArt.wideSigns
            return Neon(center: sign.center, sign: design, phase: random.float(0...30))
        }
    }

    /// Everything the shader needs that does not change from frame to frame.
    private func takeSettings() {
        let isWet = settings.weather == .rain, amount = Float(settings.weatherAmount)
        uniforms.warm = settings.windowColor.simd
        uniforms.cool = settings.secondWindow.simd
        uniforms.lamp = settings.lampColor.simd
        uniforms.clouds = Float(settings.clouds)
        uniforms.fog = Float(settings.haze)
        uniforms.wet = isWet ? 0.45 + 0.55 * amount : 0
        uniforms.snow = settings.weather == .snow ? 0.55 + 0.45 * amount : 0
        uniforms.pace = 0.002 + 0.05 * Float(settings.restless * settings.restless)
        takeHour()
    }

    private func takeHour() {
        var light = CityLight.at(hour)
        if settings.tintAmount > 0 {
            light = light.tinted(SIMD3(settings.tint.simd.x, settings.tint.simd.y, settings.tint.simd.z), Float(settings.tintAmount))
        }
        // Heavy clouds take the sun away.
        let gloom = settings.weather == .dry ? 0 : 0.5 * uniforms.clouds
        let grey = simd_dot(light.horizon, [0.3, 0.55, 0.15])
        light.horizon += (SIMD3(repeating: grey * 0.8) * SIMD3(0.95, 1, 1.1) - light.horizon) * gloom * (1 - Float(settings.tintAmount))
        light.key *= 1 - gloom
        uniforms.zenith = SIMD4(light.zenith, 1)
        uniforms.horizon = SIMD4(light.horizon, 1)
        uniforms.haze = SIMD4(light.haze, 1)
        uniforms.ambient = SIMD4(light.ambient, 1)
        uniforms.key = SIMD4(light.key, 1)
        uniforms.lit = light.windows * Float(settings.windows)
        uniforms.lamps = light.lamps
        uniforms.stars = light.stars * (1 - gloom * 1.6)
        // Daylight is dimmed, so white menu text stays readable.
        let day = min(1, simd_dot(light.ambient, [0.3, 0.55, 0.15]) / 0.55)
        uniforms.exposure = layout.isDark ? 1 - 0.36 * day * day : 1

        let isMoon = hour < 5.6 || hour > 18.9
        let span: Float = isMoon ? 10.7 : 13.3
        let along = ((hour < 5.6 ? hour + 24 : hour) - (isMoon ? 18.9 : 5.6)) / span, rise = sin(along * .pi)
        if isMoon {
            uniforms.orb = SIMD4(layout.width * (0.3 + 0.62 * along), (10 + 7 * pow(1 - rise, 3)) * unit, 6.5 * unit, 1)
        } else {
            uniforms.orb = SIMD4(layout.width * (0.08 + 0.62 * along), (11 + 27 * pow(1 - rise, 2)) * unit, (6 + 3 * (1 - rise)) * unit, 0)
        }
    }

    // MARK: Movement

    func step(_ dt: Float, _ input: SceneInput) {
        time += dt
        if time > 7_200 { time -= 7_200 }
        uniforms.schedule += dt * uniforms.pace
        uniforms.cloudDrift += dt * (0.004 + 0.03 * Float(settings.wind))
        traffic.step(dt, speed: Float(settings.trafficSpeed))
        stepClock(dt)
        stepRailway(dt)
        stepSky(dt)
    }

    private func stepClock(_ dt: Float) {
        switch settings.clock {
        case .fixed: return
        case .cycle:
            hour = (hour + dt * 24 / Float(settings.dayLength * 60)).truncatingRemainder(dividingBy: 24)
            takeHour()
        case .real:
            untilClock -= dt
            guard untilClock <= 0 else { return }
            untilClock = 10
            let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
            hour = Float(now.hour ?? 0) + Float(now.minute ?? 0) / 60
            takeHour()
        }
    }

    private func stepRailway(_ dt: Float) {
        let length = 248 * unit
        if train.x > -length - 60 * unit, train.x < layout.width + 60 * unit {
            train.x += train.direction * 92 * unit * dt
            uniforms.train = settings.trains ? SIMD4(train.x, train.x + length, train.direction, 0) : .zero
            untilTrain = random.float(9...26)
        } else {
            uniforms.train = .zero
            untilTrain -= dt
            if untilTrain < 0 { train = random.chance(0.5) ? (-length - 50 * unit, 1) : (layout.width + 50 * unit, -1) }
        }
    }

    private func stepSky(_ dt: Float) {
        plane.x += plane.direction * 30 * unit * dt
        uniforms.plane = .zero
        if plane.x > -30 * unit, plane.x < layout.width + 30 * unit {
            untilPlane = random.float(6...25)
            if settings.planes { uniforms.plane = SIMD4(plane.x, plane.y, plane.direction, max(0.01, 1 - uniforms.lamps)) }
        } else {
            untilPlane -= dt
            if untilPlane < 0 { plane = random.chance(0.5) ? (-25 * unit, random.float(5...13) * unit, 1) : (layout.width + 25 * unit, random.float(5...13) * unit, -1) }
        }

        meteor.age += dt
        untilMeteor -= dt
        if untilMeteor < 0 {
            untilMeteor = random.float(16...40)
            meteor = (random.float(0.05...0.95) * layout.width, random.float(1...8) * unit, random.chance(0.5) ? 1 : -1, 0)
        }
        let travel = meteor.age * 230 * unit
        let shine = settings.planes ? uniforms.stars * max(0, 1 - meteor.age / 0.75) * min(1, meteor.age * 9) : 0
        uniforms.meteor = SIMD4(meteor.x + meteor.direction * travel * 0.95, meteor.y + travel * 0.3, meteor.direction, shine)

        strike += dt
        untilStrike -= dt
        if untilStrike < 0 {
            untilStrike = random.float(9...24)
            strike = 0
        }
        // Two quick flickers and a slow end.
        let pulse = exp(-strike * 9) + 0.7 * exp(-pow((strike - 0.22) * 14, 2)) + 0.25 * exp(-strike * 2.2)
        uniforms.flash = settings.storm && settings.weather == .rain ? 0.42 * pulse * min(1, strike * 30) : 0

        for i in bursts.indices { bursts[i].age += dt }
        bursts.removeAll { $0.age > Burst.duration }
        untilBurst -= dt
        if untilBurst < 0 {
            // A few shells in a row, then a long pause.
            untilBurst = random.chance(0.72) ? random.float(0.35...1.1) : random.float(16...32)
            if settings.fireworks, uniforms.lamps > 0.5 {
                let colors = CityArt.neonColors, x = random.float(0.05...0.95) * layout.width
                if !layout.isHidden(x) { bursts.append(Burst(center: SIMD2(x, random.float(9...20) * unit), color: colors[random.int(0..<colors.count)].mixed(with: .white, 0.25).simd, age: 0, seed: UInt64(random.int(1..<9_999)))) }
            }
        }
    }

    // MARK: Drawing

    func draw(in frame: Frame) {
        frame.encoder.setFragmentTexture(skyline.texture, index: 0)
        frame.shader("cityFrame", uniforms)

        var lights: [Shape] = []
        lights.reserveCapacity(420)
        addFireworks(&lights)
        addLamps(&lights)
        let signPictures = settings.neon > 0 ? addNeon(&lights) : []
        frame.shapes(lights)
        frame.sprites(signs, signPictures)
        drawStreet(frame)

        guard settings.weather != .dry else { return }
        let isSnow = settings.weather == .snow, amount = Float(settings.weatherAmount)
        let base = uniforms.ambient * 0.9 + uniforms.lamp * uniforms.lamps * 0.16
        let color = isSnow ? simd_min(base * 2 + 0.25, .one) : base * 1.2 + 0.12
        let fall = Fall(color: SIMD4(color.x, color.y, color.z, isSnow ? 1 : 0.35), unit: unit, slant: Float(settings.wind) * (isSnow ? 0.8 : 0.45), speed: 1, road: uniforms.road, isSnow: isSnow ? 1 : 0)
        frame.instances(vertex: "cityDropVertex", fragment: "cityDrop", nothing, count: Int(layout.width / unit * amount * (isSnow ? 0.6 : 0.35)), vertexCount: 4, fall)
    }

    /// Color of a thing on the street, lit by the sky and the lamps.
    private var streetTint: SIMD4<Float> {
        let light = uniforms.ambient * 0.95 + uniforms.key * 0.45 + uniforms.lamp * uniforms.lamps * 0.34
        let c = simd_min(light * uniforms.exposure + uniforms.lift * 0.5, .one)
        return SIMD4(c.x, c.y, c.z, 1)
    }

    private func addLamps(_ lights: inout [Shape]) {
        let power = uniforms.lamps
        if power > 0.02 {
            let color = settings.lampColor.light(power)
            for lamp in plan.lamps where !layout.isHidden(lamp.x, margin: 20 * unit) {
                lights.append(.glow(lamp.x, lamp.y, (9 + 6 * uniforms.fog) * unit, color * 0.55))
                // Pool of light on the ground.
                var pool = Shape.glow(lamp.x, 67 * unit, 6 * unit, color * 0.22)
                pool.halfSize = SIMD2(13 * unit, 0.5 * unit)
                lights.append(pool)
                if uniforms.wet > 0 { lights.append(streak(lamp.x, color * 0.3 * uniforms.wet)) }
            }
            for (i, beacon) in plan.beacons.enumerated() where !layout.isHidden(beacon.x) {
                let pulse = pow(max(0, sin(time * 1.7 + Float(i) * 2.4)), 4) * power
                guard pulse > 0.02 else { continue }
                lights.append(.glow(beacon.x, beacon.y, 4.5 * unit, SIMD4(1, 0.12, 0.07, 0) * pulse * 0.8))
            }
        }
        for (i, x) in plan.crossings.enumerated() where !layout.isHidden(x) {
            let state = traffic.signal(i), color = [SIMD4<Float>(0.15, 1, 0.45, 0), SIMD4(1, 0.72, 0.1, 0), SIMD4(1, 0.13, 0.1, 0)][state]
            let y = (54.4 - Float(state) * 1.4) * unit
            lights.append(.glow(x - 8.8 * unit, y, 5 * unit, color * 0.55))
            lights.append(.disc(x - 8.8 * unit, y, 0.8 * unit, color + SIMD4(0, 0, 0, 1)))
            if uniforms.wet > 0 { lights.append(streak(x - 8.8 * unit, color * 0.3 * uniforms.wet)) }
        }
        addBoat(&lights)
        guard uniforms.train.y > uniforms.train.x else { return }
        let nose = train.direction > 0 ? uniforms.train.y : uniforms.train.x
        var beam = Shape.glow(nose + train.direction * 13 * unit, 48.5 * unit, 6 * unit, SIMD4(1, 0.93, 0.75, 0) * 0.2)
        beam.halfSize = SIMD2(12 * unit, 0.4 * unit)
        lights.append(beam)
        lights.append(.glow(nose, 48.5 * unit, 6 * unit, SIMD4(1, 0.93, 0.75, 0) * 0.75))
    }

    /// A small ferry that goes back and forth on the river.
    private func addBoat(_ lights: inout [Shape]) {
        guard uniforms.river.y > uniforms.river.x else { return }
        let left = uniforms.river.x + 24 * unit, right = uniforms.river.y - 24 * unit, turn = sin(time * 2 * .pi / 150)
        let x = (left + right) / 2 + (right - left) / 2 * turn, y = 57.6 * unit + sin(time * 1.1) * 0.3 * unit
        guard !layout.isHidden(x, margin: 20 * unit) else { return }
        let wall = streetTint
        var hull = Shape(center: SIMD2(x, y), halfSize: SIMD2(12 * unit, 1.6 * unit), color: SIMD4(wall.x * 0.28, wall.y * 0.3, wall.z * 0.38, 1), radius: 1.4 * unit)
        lights.append(hull)
        hull.center = SIMD2(x - 1 * unit, y - 3 * unit)
        hull.halfSize = SIMD2(8 * unit, 1.7 * unit)
        hull.color = SIMD4(wall.x * 0.75, wall.y * 0.75, wall.z * 0.75, 1)
        hull.radius = 0.6 * unit
        lights.append(hull)
        let warm = settings.windowColor.simd * (0.35 + 0.65 * uniforms.lamps)
        for i in 0..<5 { lights.append(Shape(center: SIMD2(x + (Float(i) * 3 - 7) * unit, y - 3 * unit), halfSize: SIMD2(1 * unit, 0.8 * unit), color: SIMD4(warm.x, warm.y, warm.z, 1))) }
        lights.append(.glow(x, y - 2 * unit, 13 * unit, settings.windowColor.light(0.22 * uniforms.lamps)))
        var mirror = Shape.glow(x, y + 3 * unit, 2 * unit, settings.windowColor.light(0.45 * uniforms.lamps))
        mirror.halfSize = SIMD2(9 * unit, 0.8 * unit)
        lights.append(mirror)
    }

    /// Long reflection in the wet road.
    private func streak(_ x: Float, _ color: SIMD4<Float>, y: Float = 71.5) -> Shape {
        var shape = Shape.glow(x + sin(time * 2.3 + x) * 0.5 * unit, y * unit, 2.6 * unit, color)
        shape.halfSize = SIMD2(0.3 * unit, 4 * unit)
        return shape
    }

    private func addNeon(_ lights: inout [Shape]) -> [Sprite] {
        let power = (0.25 + 0.75 * uniforms.lamps) * min(1, 0.6 + Float(settings.neon)), side = CityArt.signSize / 2 * unit
        // A lower amount hangs fewer signs.
        let share = 0.2 + 0.8 * Float(settings.neon)
        var pictures: [Sprite] = []
        for (i, sign) in neon.enumerated() where !layout.isHidden(sign.center.x, margin: side) {
            guard Float(i * 37 % 100) / 100 < share else { continue }
            let beat = (time + sign.phase).truncatingRemainder(dividingBy: 23)
            // Tubes stutter now and then.
            let stutter: Float = beat < 0.5 ? (Int(beat * 22) % 3 == 0 ? 0.25 : 1) : 1
            let isSecond = Int((time + sign.phase) * 1.1) % 2 == 1
            pictures.append(Sprite(center: sign.center, halfSize: SIMD2(side, side), alpha: power * stutter, frame: sign.sign * 2 + (isSecond ? 1 : 0)))
            let glow = CityArt.signColor(sign.sign).light(power * stutter * (0.16 + 0.12 * uniforms.fog))
            var halo = Shape.glow(sign.center.x, sign.center.y, 20 * unit, glow)
            halo.halfSize = SIMD2(2 * unit, 4 * unit)
            lights.append(halo)
            lights.append(streak(sign.center.x, glow * (0.7 + 2.4 * uniforms.wet)))
        }
        return pictures
    }

    private func addFireworks(_ lights: inout [Shape]) {
        for burst in bursts {
            var random = Random(seed: burst.seed)
            let age = burst.age, spread = 21 * unit * (1 - exp(-2.6 * age)), fade = pow(max(0, 1 - age / Burst.duration), 1.4)
            lights.append(.glow(burst.center.x, burst.center.y, 34 * unit, burst.color * SIMD4(1, 1, 1, 0) * 0.35 * exp(-age * 3)))
            for _ in 0..<44 {
                let angle = random.float(0...6.283), reach = spread * random.float(0.55...1), twinkle = 0.6 + 0.4 * sin(age * 30 + angle * 9)
                let direction = SIMD2(cos(angle), sin(angle)), at = burst.center + direction * reach + SIMD2(0, 7 * unit * age * age)
                let tail = at - direction * min(reach, 5 * unit * exp(-1.4 * age))
                let color = burst.color * fade * twinkle
                lights.append(.line(tail, at, width: 0.9 * unit, SIMD4(color.x, color.y, color.z, 0)))
            }
        }
    }

    private func drawStreet(_ frame: Frame) {
        let tint = streetTint, person = CityArt.personSize / 2 * unit, car = CityArt.carSize / 2 * unit
        var walkers: [Sprite] = []
        for walker in traffic.walkers where !layout.isHidden(walker.x) {
            let picture = walker.look * CityArt.steps + Int(walker.phase) % CityArt.steps
            var sprite = Sprite(center: SIMD2(walker.x, walker.y - person.y + 1.2 * unit), halfSize: SIMD2(walker.speed > 0 ? person.x : -person.x, person.y), frame: picture)
            sprite.tint = tint
            walkers.append(sprite)
        }
        frame.sprites(people, walkers)

        let night = min(1, uniforms.lamps * 1.2 + 0.15 + uniforms.fog * 0.4)
        for lane in traffic.lanes {
            var bodies: [Sprite] = [], lights: [Shape] = []
            bodies.reserveCapacity(lane.cars.count)
            lights.reserveCapacity(lane.cars.count * 6)
            for item in lane.cars {
                let front = traffic.screenX(item, lane), x = front - lane.direction * item.length / 2
                guard !layout.isHidden(x, margin: 60 * unit) else { continue }
                let size = car * lane.size, back = front - lane.direction * item.length
                var body = Sprite(center: SIMD2(x, lane.y - size.y + 1.6 * unit * lane.size), halfSize: SIMD2(size.x * lane.direction, size.y), frame: item.look)
                body.tint = tint
                bodies.append(body)
                let y = lane.y - 5.1 * unit * lane.size, d = lane.direction
                var beam = Shape.glow(front + d * 15 * unit, lane.y - 0.6 * unit, 4.5 * unit, SIMD4(1, 0.93, 0.76, 0) * 0.2 * night)
                beam.halfSize = SIMD2(12 * unit, 0.5 * unit)
                lights.append(beam)
                lights.append(.glow(front, y, 5 * unit, SIMD4(1, 0.95, 0.82, 0) * 0.8 * night))
                let red = SIMD4<Float>(1, 0.09, 0.05, 0) * (0.35 + 0.65 * item.brake)
                lights.append(.glow(back, y, (3.6 + 2.4 * item.brake) * unit, red * night))
                if uniforms.wet > 0 {
                    lights.append(streak(front + d * unit, SIMD4(1, 0.93, 0.76, 0) * 0.34 * uniforms.wet, y: lane.y / unit + 1.5))
                    lights.append(streak(back, red * 0.6 * uniforms.wet, y: lane.y / unit + 1.5))
                }
            }
            frame.sprites(cars, bodies)
            frame.shapes(lights)
        }
    }
}
