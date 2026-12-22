import simd

/// The plume: puffs that leave with the train, slow down in the still air and thin out.
struct TrainSteam {
    struct Puff {
        var position: SIMD2<Float>, velocity: SIMD2<Float>
        var age: Float = 0, life: Float
        var size: Float, growth: Float
        var alpha: Float
        var angle: Float, spin: Float
        var look: Int
    }

    private(set) var puffs: [Puff] = []
    private let unit: Float
    private var random = Random(seed: 61)
    private var untilPuff: Float = 0

    init(unit: Float) { self.unit = unit }

    /// `front` is the tip of the engine in pixels, `pace` its speed in units per second.
    mutating func step(_ dt: Float, kind: TrainSettings.Kind, amount: Float, front: Float, pace: Float, tunnel: SIMD2<Float>, isWhistling: Bool) {
        move(dt, air: -pace * 0.92 * unit, tunnel: tunnel)
        if kind == .steam, amount > 0 {
            // Four beats for every turn of the driving wheels.
            untilPuff -= pace * dt
            while untilPuff < 0 {
                untilPuff += max(9.1, pace * 0.055)
                add(at: SIMD2(front + (random.float(-1...1) - 11) * unit, 33 * unit), up: random.float(34...50), life: 2.2 + 3.2 * amount, size: 2.6, growth: 5.5 + 5 * amount, alpha: 0.35 + 0.6 * amount)
                if random.chance(0.22) {
                    // Drains beside the cylinders.
                    add(at: SIMD2(front - 12 * unit, 66 * unit), up: random.float(2...9), sideways: random.float(4...16), life: 1.1, size: 1.6, growth: 7, alpha: 0.35 * amount)
                }
            }
        } else if kind == .freight, amount > 0 {
            untilPuff -= dt
            if untilPuff < 0 {
                untilPuff = 0.11
                add(at: SIMD2(front - 37.6 * unit, 40 * unit), up: random.float(22...30), life: 1.6 + amount, size: 1.6, growth: 5, alpha: 0.22 * amount + 0.05)
            }
        }
        if kind == .steam, isWhistling, puffs.count < 230 {
            add(at: SIMD2(front - 43 * unit, 39 * unit), up: random.float(60...95), sideways: random.float(-5...12), life: 1.5, size: 1.5, growth: 11, alpha: 0.95)
        }
    }

    private mutating func move(_ dt: Float, air: Float, tunnel: SIMD2<Float>) {
        for i in puffs.indices {
            var puff = puffs[i]
            puff.age += dt
            puff.velocity.x += (air - puff.velocity.x) * min(1, 2.1 * dt)
            puff.velocity.y += (-2.2 * unit - puff.velocity.y) * min(1, 1.9 * dt)
            puff.position += puff.velocity * dt
            puff.angle += puff.spin * dt
            puff.size += puff.growth * unit * dt * exp(-puff.age * 0.45)
            // The roof of a tunnel holds it down.
            if puff.position.x > tunnel.x, puff.position.x < tunnel.y { puff.position.y = max(puff.position.y, 44 * unit) }
            puffs[i] = puff
        }
        puffs.removeAll { $0.age > $0.life }
    }

    private mutating func add(at position: SIMD2<Float>, up: Float, sideways: Float? = nil, life: Float, size: Float, growth: Float, alpha: Float) {
        puffs.append(Puff(position: position, velocity: SIMD2(sideways ?? random.float(-2...5), -up) * unit, life: life * random.float(0.75...1.2), size: size * unit * random.float(0.8...1.25),
                          growth: growth * random.float(0.75...1.3), alpha: alpha, angle: random.float(-0.5...0.5), spin: random.float(-0.35...0.35), look: random.int(0..<5)))
    }
}
