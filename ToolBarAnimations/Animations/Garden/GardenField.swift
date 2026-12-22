import Foundation
import Metal
import simd

/// Everything rooted in the ground, in layers from far to near, and the wind that bends it.
@MainActor
struct GardenField {
    /// Must match GardenStalk in Garden.metal.
    struct Stalk {
        /// x, length, half width, lean
        var shape: SIMD4<Float>
        /// seed, hue, depth, picture
        var trait: SIMD4<Float>
    }

    /// Must match GardenMeadow in Garden.metal.
    struct Uniforms {
        var wind = SIMD4<Float>.zero, gust = SIMD4<Float>(0, 1, 0, 0), pointer = SIMD4<Float>(0, 1, 0, 0)
        var root: SIMD4<Float>, tip: SIMD4<Float>, haze: SIMD4<Float>, light: SIMD4<Float>, sun: SIMD4<Float>
        var unit: Float
    }

    struct Layer {
        let isGrass: Bool
        let buffer: MTLBuffer
        let count: Int
    }

    private(set) var uniforms: Uniforms
    private(set) var layers: [Layer] = []
    /// Blades of the front lawn, which carry the dew.
    private(set) var dewy: Layer?
    /// Blooms that visitors can land on.
    private(set) var perches: [Stalk] = []

    private let layout: Layout
    private let strength: Float, speed: Float
    private var random = Random(seed: 23)
    private var untilGust: Float = 6
    private var gustSpeed: Float = 0

    init(_ settings: GardenSettings, _ layout: Layout, uniforms: Uniforms) {
        self.uniforms = uniforms
        self.layout = layout
        strength = Float(settings.wind)
        speed = Float(settings.windSpeed)
        self.uniforms.wind = SIMD4(0.8, 2.1, 4, strength)
        plant(settings)
    }

    // MARK: Planting

    private mutating func plant(_ settings: GardenSettings) {
        let u = uniforms.unit, tall = Float(settings.height), dense = Float(settings.grass)
        // Spacing and size of the blades of each lawn, in units.
        let lawns: [(depth: Float, spacing: Float, length: ClosedRange<Float>, half: ClosedRange<Float>)] = [
            (0, 1.75, 12...21, 0.42...0.7), (0.5, 2.0, 12...25, 0.6...1.0), (1, 3.0, 9...25, 0.85...1.5),
        ]
        let blooms: [(depth: Float, share: Float, length: ClosedRange<Float>)] = [(0.25, 0.40, 17...26), (0.65, 0.36, 18...31), (1, 0.24, 19...35)]
        for (lawn, bloom) in zip(lawns, blooms) {
            var blades: [Stalk] = []
            let count = dense <= 0 ? 0 : Int(layout.width / (lawn.spacing * u) * (0.35 + 1.1 * dense))
            for i in 0..<count {
                let x = (Float(i) + random.float(-0.8...0.8)) / Float(count) * layout.width
                guard !layout.isHidden(x, margin: 40 * u) else { continue }
                // Tussocks: the lawn is taller and thicker in places.
                let clump = 0.82 + 0.38 * Noise.value(x / (34 * u), seed: UInt32(lawn.depth * 10) + 3)
                let length = random.float(lawn.length) * clump * u * (0.5 + 0.9 * tall)
                blades.append(Stalk(shape: SIMD4(x, length, random.float(lawn.half) * u, random.float(-0.42...0.42)),
                                    trait: SIMD4(random.float(), random.float(), lawn.depth, 0)))
            }
            blades.shuffle(using: &random)
            let layer = Layer(isGrass: true, buffer: GPU.shared.makeBuffer(blades), count: blades.count)
            layers.append(layer)
            if lawn.depth == 1 { dewy = layer }

            let plants = plantBlooms(settings, depth: bloom.depth, share: bloom.share, length: bloom.length)
            layers.append(Layer(isGrass: false, buffer: GPU.shared.makeBuffer(plants), count: plants.count))
            if bloom.depth > 0.5 { perches += plants.filter { Int($0.trait.w) / GardenPlants.variants < GardenPlants.Species.grass.rawValue } }
        }
        // A short dense fringe hides the feet of the flowers, and a few blades stand before the lens.
        var fringe: [Stalk] = []
        for _ in 0..<(dense <= 0 ? 0 : Int(layout.width / u * 0.42)) {
            let x = random.float() * layout.width
            guard !layout.isHidden(x, margin: 20 * u) else { continue }
            fringe.append(Stalk(shape: SIMD4(x, random.float(5...12) * u * (0.6 + 0.6 * tall), random.float(0.8...1.5) * u, random.float(-0.7...0.7)),
                                trait: SIMD4(random.float(), random.float(), 0.95, 0)))
        }
        if settings.closeUp, dense > 0 {
            var x = random.float(20...90) * u
            while x < layout.width {
                for _ in 0..<random.int(2..<5) {
                    fringe.append(Stalk(shape: SIMD4(x + random.float(-16...16) * u, random.float(16...31) * u, random.float(1.0...1.9) * u, random.float(-0.8...0.8)),
                                        trait: SIMD4(random.float(), 0.3, 1.5, 0)))
                }
                x += random.float(90...260) * u
            }
        }
        layers.append(Layer(isGrass: true, buffer: GPU.shared.makeBuffer(fringe), count: fringe.count))
    }

    private mutating func plantBlooms(_ settings: GardenSettings, depth: Float, share: Float, length: ClosedRange<Float>) -> [Stalk] {
        let amounts = [settings.poppies, settings.daisies, settings.lavender, settings.tulips, settings.cornflowers, settings.dandelions, settings.tallGrass, settings.wheat].map(Float.init)
        let total = amounts.reduce(0, +), u = uniforms.unit
        guard total > 0 else { return [] }
        // Relative to the lawn: tulips stand low, tall grasses rise above everything.
        let sizes: [Float] = [1, 0.84, 0.98, 0.86, 1.0, 0.9, 1.14, 1.06]
        var plants: [Stalk] = []
        let count = Int(layout.width / u * Float(settings.flowers) * share * min(1.6, 0.35 + total * 0.4) * 0.31)
        for i in 0..<max(1, count) {
            var x = (Float(i) + random.float()) / Float(max(1, count)) * layout.width
            // Flowers of a kind grow in drifts: each has its own places where it does well.
            var best = 0, bestScore: Float = -1
            for (kind, amount) in amounts.enumerated() where amount > 0 {
                let favor = 0.5 + 0.5 * Noise.value(x / (62 * u), seed: UInt32(kind) * 17 + 5)
                let score = amount * (0.15 + favor * favor) * random.float(0.35...1)
                if score > bestScore { (best, bestScore) = (kind, score) }
            }
            x += random.float(-3...3) * u
            guard !layout.isHidden(x, margin: 24 * u) else { continue }
            // Leave gaps, so the meadow breathes.
            guard Noise.value(x / (48 * u), seed: 77 + UInt32(depth * 10)) > -0.45 - Float(settings.flowers) * 0.4 else { continue }
            let tall = random.float(length) * sizes[best] * u * (0.5 + 0.83 * Float(settings.height)) * Float(settings.flowerSize)
            let half = tall * Float(GardenPlants.width) / Float(GardenPlants.height) / 2 * (0.72 + 0.28 * Float(settings.flowerSize))
            plants.append(Stalk(shape: SIMD4(x, tall, half, random.float(-0.16...0.16)),
                                trait: SIMD4(random.float(), random.float(), depth, Float(best * GardenPlants.variants + random.int(0..<GardenPlants.variants)))))
        }
        plants.shuffle(using: &random)
        return plants
    }

    // MARK: Wind

    mutating func step(_ dt: Float, _ pointer: SIMD2<Float>?) {
        let turn = Float.pi * 2, travel = dt * speed
        uniforms.wind.x = (uniforms.wind.x + 0.95 * travel).truncatingRemainder(dividingBy: turn)
        uniforms.wind.y = (uniforms.wind.y + 1.65 * travel).truncatingRemainder(dividingBy: turn)
        uniforms.wind.z = (uniforms.wind.z + 0.31 * travel).truncatingRemainder(dividingBy: turn)
        uniforms.gust.w += travel
        stepGust(dt)
        part(dt, pointer)
    }

    /// Now and then a strong gust rolls through the whole meadow.
    private mutating func stepGust(_ dt: Float) {
        guard strength > 0 else { return }
        if gustSpeed > 0 {
            uniforms.gust.x += gustSpeed * dt
            if uniforms.gust.x > layout.width + uniforms.gust.y * 3 {
                gustSpeed = 0
                uniforms.gust.z = 0
                untilGust = random.float(9...24)
            }
            return
        }
        untilGust -= dt
        guard untilGust < 0 else { return }
        let width = random.float(60...130) * uniforms.unit
        gustSpeed = random.float(190...300) * uniforms.unit
        uniforms.gust = SIMD4(-width * 3, width, random.float(0.5...0.9) * min(1, 0.3 + strength), uniforms.gust.w)
    }

    /// The pointer parts the grass; a moving pointer also drags it along.
    private mutating func part(_ dt: Float, _ pointer: SIMD2<Float>?) {
        var p = uniforms.pointer
        p.y = 17 * uniforms.unit
        if let pointer {
            if p.z < 0.02 { p.x = pointer.x }
            let speed = (pointer.x - p.x) * 14
            p.x += speed * dt
            p.z += (1 - p.z) * min(1, 7 * dt)
            p.w += ((speed / (900 * uniforms.unit)).clamped(to: -0.8...0.8) - p.w) * min(1, 8 * dt)
        } else {
            p.z -= p.z * min(1, 2.2 * dt)
            p.w -= p.w * min(1, 3 * dt)
        }
        uniforms.pointer = p
    }

    /// The same push as in Garden.metal.
    func push(at x: Float) -> Float {
        let m = uniforms, s = x / m.unit, g = (x - m.gust.x) / m.gust.y
        let push = 0.28 + 0.34 * sin(s * 0.0105 - m.wind.x) + 0.2 * sin(s * 0.027 - m.wind.y + 1.2 * sin(s * 0.0061 - m.wind.z))
        return push * m.wind.w + (abs(g) < 4 ? m.gust.z * exp(-g * g) : 0)
    }

    /// Where a bloom is right now, and how far it leans.
    func top(of plant: Stalk) -> (point: SIMD2<Float>, lean: Float) {
        let m = uniforms, x = plant.shape.x, seed = plant.trait.x, push = push(at: x)
        var bend = plant.shape.w + (push + sin(m.gust.w * (2.1 + 1.7 * seed) + seed * 40) * (0.035 + 0.09 * abs(push))) * 0.62
        let d = (x - m.pointer.x) / m.pointer.y
        if abs(d) < 4 { bend += m.pointer.z * d * 3.4 * exp(-d * d * 1.8) + m.pointer.w * exp(-d * d * 0.7) }
        bend = 1.35 * tanh(bend / 1.35)
        return (SIMD2(x, layout.height + 2) + SIMD2(sin(bend), -cos(bend)) * plant.shape.y * 0.86, bend)
    }
}
