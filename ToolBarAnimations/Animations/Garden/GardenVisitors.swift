import CoreGraphics
import Foundation
import simd

/// Butterflies, bees, drifting seeds and a shy rabbit.
@MainActor
struct GardenVisitors {
    enum Wings: String, Codable, CaseIterable, Sendable {
        case mixed, orange, blue, yellow, white, peacock, moth

        /// Pictures of the wing sheet to choose from.
        var pictures: [Int] {
            switch self {
            case .mixed: [0, 1, 2, 3, 4]
            case .orange: [0]
            case .blue: [1]
            case .yellow: [2]
            case .white: [3]
            case .peacock: [4]
            case .moth: [5]
            }
        }
    }

    private struct Flyer {
        var isBee: Bool
        var position: SIMD2<Float>, velocity = SIMD2<Float>.zero
        var size: Float
        var picture: Int
        var yaw: Float, pitch: Float = 0
        var flap: Float
        var seed: Float
        /// The bloom it is heading for or sitting on.
        var perch: Int?
        /// A place in the air to pass through first.
        var waypoint: SIMD2<Float>?
        /// Seconds left on the bloom; 0 in flight.
        var rest: Float = 0
        var fear: Float = 0
        var clock: Float = 0
    }

    private struct Seed {
        var position: SIMD2<Float>
        var angle: Float, phase: Float, size: Float
    }

    private struct Rabbit {
        var x: Float = 0
        var clock: Float = -1
        var wait: Float = 11
        var flip: Float = 1
    }

    /// Must match GardenWing in GardenVisitors.metal.
    private struct Wing {
        /// x, y, size, yaw
        var place: SIMD4<Float>
        /// flap, pitch, side, picture
        var pose: SIMD4<Float>
    }

    private let layout: Layout, unit: Float
    private let light: SIMD4<Float>
    private let hasRabbit: Bool
    private var flyers: [Flyer] = []
    private var seeds: [Seed] = []
    private var rabbit = Rabbit()
    private var random = Random(seed: 87)
    private let wings: SpriteSheet, bees: SpriteSheet, parachute: SpriteSheet, rabbits: SpriteSheet

    init(_ settings: GardenSettings, _ layout: Layout, unit: Float, light: SIMD4<Float>, field: GardenField) {
        self.layout = layout
        self.unit = unit
        self.light = light
        hasRabbit = settings.rabbit && !layout.isPreview
        wings = GardenPictures.wings()
        bees = GardenPictures.bees()
        parachute = GardenPictures.parachute()
        rabbits = GardenPictures.rabbit()
        // A card shows a small piece of the meadow, so it gets a few visitors of its own.
        let share = layout.isPreview ? 0.4 : 1
        for isBee in [false, true] {
            let count = Int(((isBee ? settings.bees : settings.butterflies) * share).rounded(.up))
            for i in 0..<count {
                let x = (Float(i) + random.float(0.15...0.85)) / Float(count) * layout.width
                let size = (isBee ? random.float(3.1...3.9) : random.float(6.4...8.6)) * unit * Float(settings.visitorSize)
                var flyer = Flyer(isBee: isBee, position: SIMD2(x, random.float(0.2...0.6) * layout.height), size: size,
                                  picture: settings.wings.pictures[random.int(0..<settings.wings.pictures.count)],
                                  yaw: random.chance(0.5) ? 0.4 : .pi - 0.4, flap: random.float(0...6), seed: random.float(0...500))
                flyer.perch = choosePerch(field, near: x, within: 60 * unit)
                if let perch = flyer.perch, random.chance(0.4) {
                    flyer.position = field.top(of: field.perches[perch]).point
                    flyer.rest = random.float(2...9)
                }
                flyers.append(flyer)
            }
        }
        for _ in 0..<Int(Float(settings.seeds) * layout.width / unit / 60) {
            seeds.append(Seed(position: SIMD2(random.float() * layout.width, random.float(0...0.8) * layout.height),
                              angle: random.float(-0.3...0.3), phase: random.float(0...6), size: random.float(3.0...5.2) * unit))
        }
    }

    private mutating func choosePerch(_ field: GardenField, near x: Float, within reach: Float) -> Int? {
        guard !field.perches.isEmpty else { return nil }
        var best: Int?, bestDistance = Float.infinity
        for _ in 0..<14 {
            let index = random.int(0..<field.perches.count), distance = abs(field.perches[index].shape.x - x)
            if distance < reach, random.chance(0.4) { return index }
            if distance < bestDistance { (best, bestDistance) = (index, distance) }
        }
        return best
    }

    // MARK: Movement

    mutating func step(_ dt: Float, _ pointer: SIMD2<Float>?, _ field: GardenField) {
        for i in flyers.indices { move(i, dt, pointer, field) }
        for i in seeds.indices {
            var seed = seeds[i]
            seed.phase += dt
            let push = field.push(at: seed.position.x)
            seed.position.x += (4 + 26 * push) * unit * dt
            seed.position.y += (sin(seed.phase * 0.9) * 2.4 + 0.7 - 2.5 * push) * unit * dt
            seed.angle += (0.55 * push + 0.18 * sin(seed.phase * 1.3) - seed.angle) * min(1, 1.6 * dt)
            if let pointer {
                let away = seed.position - pointer, distance = simd_length(away)
                if distance < 26 * unit, distance > 0.1 { seed.position += away / distance * (26 * unit - distance) * 2 * dt }
            }
            if seed.position.x > layout.width + 10 * unit { seed.position = SIMD2(-8 * unit, random.float(0.05...0.7) * layout.height) }
            seed.position.y = seed.position.y.clamped(to: -4 * unit...layout.height * 0.9)
            seeds[i] = seed
        }
        stepRabbit(dt, pointer, field)
    }

    private mutating func move(_ i: Int, _ dt: Float, _ pointer: SIMD2<Float>?, _ field: GardenField) {
        var flyer = flyers[i]
        defer { flyers[i] = flyer }
        flyer.clock += dt
        if let pointer, flyer.fear <= 0, simd_distance(flyer.position, pointer) < 24 * unit {
            // Startled: up and away from the pointer.
            let side: Float = flyer.position.x > pointer.x ? 1 : -1
            flyer.velocity = SIMD2(side * 85, -40) * unit
            flyer.waypoint = SIMD2(flyer.position.x + side * random.float(60...130) * unit, random.float(0.12...0.35) * layout.height)
            flyer.perch = choosePerch(field, near: flyer.position.x + side * 150 * unit, within: 90 * unit)
            flyer.rest = 0
            flyer.fear = 1.2
        }
        flyer.fear = max(0, flyer.fear - dt)

        if flyer.rest > 0, let perch = flyer.perch {
            let top = field.top(of: field.perches[perch])
            flyer.position += (top.point - flyer.position) * min(1, 16 * dt)
            flyer.pitch += (0.25 - top.lean * (cos(flyer.yaw) > 0 ? 0.8 : -0.8) - flyer.pitch) * min(1, 6 * dt)
            flyer.velocity = .zero
            // Wings open and close slowly, with long pauses.
            let breath = 0.5 + 0.5 * sin(flyer.clock * 1.5 + flyer.seed), goal = 1.42 - 1.0 * breath * breath * breath
            flyer.flap += (goal - flyer.flap) * min(1, 7 * dt)
            flyer.rest -= dt
            guard flyer.rest <= 0 else { return }
            flyer.rest = 0
            flyer.clock = 0
            flyer.velocity = SIMD2(random.float(-14...14), -26) * unit
            flyer.waypoint = SIMD2(flyer.position.x + random.float(-90...90) * unit, random.float(0.1...0.45) * layout.height)
            flyer.perch = choosePerch(field, near: flyer.position.x, within: 130 * unit)
        }

        let landing = flyer.perch.map { field.top(of: field.perches[$0]).point }
        let goal = flyer.waypoint ?? landing ?? SIMD2(flyer.position.x + 40 * unit * sin(flyer.clock * 0.3 + flyer.seed), layout.height * 0.35)
        let way = goal - flyer.position, distance = max(0.01, simd_length(way))
        let isArriving = flyer.waypoint == nil && landing != nil && distance < 16 * unit
        let cruise: Float = (flyer.isBee ? 34 : 25) * unit * (1 + 1.4 * flyer.fear)
        let calm = isArriving ? max(0.12, distance / (16 * unit)) : 1
        // The flight of a butterfly is a string of little detours.
        let drift = SIMD2(Noise.value(flyer.clock * 1.3 + flyer.seed), Noise.value(flyer.clock * 1.9 + flyer.seed + 60)) * cruise * SIMD2(0.8, 0.95) * calm
        let wanted = way / distance * cruise * max(0.35, calm) + drift + SIMD2(field.push(at: flyer.position.x) * 8 * unit * calm, 0)
        flyer.velocity += (wanted - flyer.velocity) * min(1, (isArriving ? 7 : 3.2) * dt)
        flyer.position += flyer.velocity * dt
        flyer.position.y = flyer.position.y.clamped(to: 5 * unit...max(6 * unit, layout.height - 5 * unit))
        if flyer.waypoint != nil, distance < 9 * unit { flyer.waypoint = nil }
        if flyer.waypoint == nil, landing != nil, distance < 1.6 * unit {
            flyer.rest = flyer.isBee ? random.float(1.2...4) : random.float(4...14)
            flyer.clock = 0
        }

        let heading: Float = flyer.velocity.x >= 0 ? 0.42 : .pi - 0.42
        if abs(flyer.velocity.x) > 5 * unit { flyer.yaw += (heading - flyer.yaw) * min(1, 5 * dt) }
        let climb = (-flyer.velocity.y / (50 * unit)).clamped(to: -0.5...0.8)
        flyer.pitch += (0.15 + climb * 0.8 - flyer.pitch) * min(1, 5 * dt)
        // Short glides between bursts of beats.
        let glides = !flyer.isBee && flyer.fear <= 0 && Noise.value(flyer.clock * 0.9 + flyer.seed + 9) > 0.45
        let beat = glides ? 0.5 : 0.42 + 0.95 * sin(flyer.clock * (34 + 12 * flyer.fear) + flyer.seed)
        flyer.flap += (beat - flyer.flap) * min(1, (glides ? 8 : 60) * dt)
    }

    private mutating func stepRabbit(_ dt: Float, _ pointer: SIMD2<Float>?, _ field: GardenField) {
        guard hasRabbit else { return }
        if rabbit.clock < 0 {
            rabbit.wait -= dt
            guard rabbit.wait < 0 else { return }
            // It likes a gap between the flowers.
            var most: Float = -1
            for _ in 0..<12 {
                let x = random.float(0.06...0.95) * layout.width
                if let notch = layout.notch, x > notch.lowerBound - 30 * unit, x < notch.upperBound + 30 * unit { continue }
                let room = field.perches.reduce(Float.infinity) { min($0, abs($1.shape.x - x)) }
                if room > most { (rabbit.x, most) = (x, room) }
            }
            rabbit.flip = random.chance(0.5) ? 1 : -1
            rabbit.clock = 0
        }
        rabbit.clock += dt
        // It ducks as soon as the pointer comes near.
        if let pointer, abs(pointer.x - rabbit.x) < 40 * unit, rabbit.clock < 7 { rabbit.clock = 7 }
        if rabbit.clock > 8 {
            rabbit.clock = -1
            rabbit.wait = random.float(18...40)
        }
    }

    // MARK: Drawing

    /// Peeks out between the far and the near grass.
    func drawRabbit(in frame: Frame) {
        guard rabbit.clock >= 0 else { return }
        func ease(_ t: Float) -> Float { let t = t.clamped(to: 0...1); return t * t * (3 - 2 * t) }
        // First only the ears, then the whole face.
        let up = 0.45 * ease(rabbit.clock / 0.5) + 0.55 * ease((rabbit.clock - 1.3) / 0.5) - ease((rabbit.clock - 7) / 0.35)
        let half = 13 * unit, y = layout.height + 14 * unit - up * 33 * unit
        let twitch = ease(sin(rabbit.clock * 2.7) * 6 - 4.6), look = 0.10 * sin(rabbit.clock * 0.9)
        let near = Sprite(center: SIMD2(rabbit.x, y), halfSize: SIMD2(half * rabbit.flip, half), rotation: look)
        func ear(_ dx: Float, _ angle: Float, _ picture: Int) -> Sprite {
            var ear = near
            ear.center.x += dx * unit * rabbit.flip
            ear.rotation = look + angle * rabbit.flip
            ear.frame = Float(picture)
            return ear
        }
        var parts = [ear(1.5, 0.16 - 0.1 * twitch, 1), ear(-0.5, -0.12 - 0.34 * twitch, 1), near]
        for i in parts.indices { parts[i].tint = SIMD4(light.x, light.y, light.z, 1) * SIMD4(0.92, 0.92, 0.92, 1) }
        frame.sprites(rabbits, parts)
    }

    func draw(in frame: Frame) {
        let tint = SIMD4(light.x, light.y, light.z, 1)
        frame.sprites(parachute, seeds.filter { !layout.isHidden($0.position.x, margin: 10) }.map {
            var sprite = Sprite(center: $0.position, halfSize: SIMD2($0.size * 0.8, $0.size), rotation: $0.angle)
            sprite.tint = tint * 0.85
            return sprite
        })
        var far: [Wing] = [], near: [Wing] = [], bodies: [Shape] = [], swarm: [Sprite] = []
        for flyer in flyers where !layout.isHidden(flyer.position.x, margin: 20) {
            let isFlying = flyer.rest <= 0
            var p = flyer.position
            if flyer.isBee {
                // Bees tremble while they hover and nod while they drink.
                p.y += isFlying ? sin(flyer.clock * 9 + flyer.seed) * 0.8 * unit : -flyer.size * 0.35
                let faces: Float = cos(flyer.yaw) > 0 ? 1 : -1
                var bee = Sprite(center: p, halfSize: SIMD2(flyer.size * faces, flyer.size * 0.83), rotation: faces * (isFlying ? -0.12 : 0.25 + 0.12 * sin(flyer.clock * 7)),
                                 frame: isFlying ? Int(flyer.clock * 48) % 3 : 1)
                bee.tint = tint
                swarm.append(bee)
                continue
            }
            // The body lifts with every downstroke.
            p.y += isFlying ? sin(flyer.clock * 34 + flyer.seed + 1.2) * 0.9 * unit : -1.2 * unit
            let side: Float = cos(flyer.yaw) > 0 ? 1 : -1, place = SIMD4(p.x, p.y, flyer.size, flyer.yaw)
            far.append(Wing(place: place, pose: SIMD4(flyer.flap, flyer.pitch, side, Float(flyer.picture))))
            near.append(Wing(place: place, pose: SIMD4(flyer.flap, flyer.pitch, -side, Float(flyer.picture))))
            let forward = SIMD2(cos(flyer.yaw) * cos(flyer.pitch), -(sin(flyer.pitch) * 0.9 + sin(flyer.yaw) * cos(flyer.pitch) * 0.44)) * flyer.size
            let dark = SIMD4<Float>(0.11, 0.08, 0.07, 1), head = p + forward * 0.42
            bodies.append(.line(p - forward * 0.36, p + forward * 0.1, width: flyer.size * 0.13, dark))
            bodies.append(.line(p, head, width: flyer.size * 0.17, dark * SIMD4(1.7, 1.6, 1.5, 1)))
            for lift: Float in [0.32, 0.18] {
                bodies.append(.line(head, head + forward * 0.36 - SIMD2(0, flyer.size * lift), width: max(0.9, 0.36 * unit), dark))
            }
        }
        frame.moving(vertex: "gardenWingVertex", fragment: "gardenWingFragment", far, vertexCount: 4, tint, sheet: wings)
        frame.shapes(bodies)
        frame.moving(vertex: "gardenWingVertex", fragment: "gardenWingFragment", near, vertexCount: 4, tint, sheet: wings)
        frame.sprites(bees, swarm)
    }
}
