import Foundation
import simd

/// Leaves in the air and those that just landed. A falling leaf swings like a pendulum: it
/// glides along its own plane, stalls at the turning point and slips back the other way.
@MainActor
struct LeavesFall {
    private enum State { case falling, lying, whirling }

    private struct Leaf {
        var state = State.falling
        /// The point the leaf swings around.
        var position: SIMD2<Float>
        var kick = SIMD2<Float>.zero
        var size: Float, depth: Float
        var fall: Float
        var phase: Float, rate: Float, reach: Float
        var swing: Float = 0, pitch: Float, turn: Float
        var spin: Float, turnSpeed: Float
        var curl: Float, picture: Float, shade: Float
        var clock: Float = 0, rest: Float = 0, alpha: Float = 1
    }

    /// A small whirlwind that wanders over the ground and carries leaves up.
    private struct Whirl {
        var x: Float = 0, speed: Float = 0
        var age: Float = 0, life: Float = 0
        var wait: Float = 9
    }

    private let layout: Layout, unit: Float, settings: LeavesSettings
    private let picture: (inout Random, Bool) -> Int?
    private let tips: [SIMD2<Float>]
    private let ground: [Float]
    private var leaves: [Leaf] = []
    private var whirl = Whirl()
    private var random = Random(seed: 19)
    private(set) var drawn: [LeavesLeaf] = []

    init(_ settings: LeavesSettings, _ layout: Layout, unit: Float, ground: [Float], tips: [SIMD2<Float>], picture: @escaping (inout Random, Bool) -> Int?) {
        self.settings = settings
        self.layout = layout
        self.unit = unit
        self.ground = ground
        self.tips = tips
        self.picture = picture
        for _ in 0..<Int(layout.width / unit * Float(settings.falling) * 0.16) {
            guard var leaf = makeLeaf() else { break }
            leaf.position.y = random.float(-0.1...1) * layout.height
            leaf.position.x = random.float() * layout.width
            if settings.settles, random.chance(0.3) {
                leaf.position.y = floor(at: leaf.position.x)
                land(&leaf)
                leaf.rest *= random.float()
                leaf.pitch = random.chance(0.6) ? 1.15 : .pi - 1.15
            }
            leaves.append(leaf)
        }
        leaves.sort { $0.depth < $1.depth }
    }

    private mutating func makeLeaf(depth: Float? = nil) -> Leaf? {
        guard let picture = picture(&random, false) else { return nil }
        let u = unit, depth = depth ?? random.float().squareRoot(), isPetal = picture / LeavesPictures.variants == LeavesPictures.Species.sakura.rawValue
        var start = SIMD2(random.float() * layout.width, -5 * u)
        // Most leaves let go of a branch.
        if !tips.isEmpty, random.chance(0.7) { start = tips[random.int(0..<tips.count)] }
        return Leaf(
            position: start, size: (isPetal ? random.float(1.2...1.9) : random.float(2.6...5.2)) * u * Float(settings.size) * (0.62 + 0.38 * depth), depth: depth,
            fall: random.float(5.5...9.5) * (isPetal ? 0.72 : 1) * (0.65 + 0.35 * depth) * u,
            phase: random.float(0...6.28), rate: random.float(1.5...2.5), reach: random.float(2.5...7) * u,
            pitch: random.float(-1.5...1.5), turn: random.float(-0.7...0.7),
            // Some glide quietly, some tumble head over heels.
            spin: random.chance(0.35) ? random.float(1.6...3.6) * (random.chance(0.5) ? 1 : -1) : random.float(-0.35...0.35), turnSpeed: random.float(-0.5...0.5),
            curl: random.float(-0.12...0.42), picture: Float(picture), shade: random.float(0.86...1.14)
        )
    }

    private func floor(at x: Float) -> Float {
        guard ground.count > 1 else { return layout.height }
        let position = (x / layout.width * Float(ground.count - 1)).clamped(to: 0...Float(ground.count) - 1.01), i = Int(position)
        return layout.height - (ground[i] + (ground[i + 1] - ground[i]) * (position - Float(i)))
    }

    private mutating func land(_ leaf: inout Leaf) {
        leaf.state = .lying
        leaf.clock = 0
        leaf.kick = .zero
        leaf.rest = random.float(10...34)
        leaf.spin = random.float(-0.4...0.4)
    }

    private mutating func lift(_ leaf: inout Leaf, _ kick: SIMD2<Float>) {
        leaf.state = .falling
        leaf.kick = kick
        leaf.clock = 0
        leaf.alpha = 1
        leaf.spin = random.float(2...6) * (random.chance(0.5) ? 1 : -1)
    }

    mutating func step(_ dt: Float, _ pointer: SIMD2<Float>?, _ air: LeavesAir) {
        stepWhirl(dt)
        let u = unit, speed = Float(settings.speed), reach = 20 * u
        var leaves = self.leaves
        self.leaves = []
        for i in leaves.indices {
            var leaf = leaves[i]
            leaf.clock += dt
            let push = air.push(at: leaf.position.x)
            var away = SIMD2<Float>.zero
            if let pointer {
                away = leaf.position - pointer
                let distance = simd_length(away)
                away = distance < reach && distance > 0.1 ? away / distance * (1 - distance / reach) : .zero
            }
            if whirl.life > 0, leaf.state != .whirling, abs(leaf.position.x - whirl.x) < 9 * u, leaf.position.y > layout.height * 0.55, whirl.age < whirl.life - 1.5 {
                leaf.state = .whirling
                leaf.clock = 0
                leaf.phase = random.float(0...6.28)
                leaf.alpha = 1
            }
            switch leaf.state {
            case .falling:
                leaf.phase += leaf.rate * dt * (0.7 + 0.3 * speed)
                let turn = sin(leaf.phase)
                leaf.position.x += (push * 34 * u * (0.45 + 0.55 * leaf.depth) * speed + leaf.kick.x) * dt
                leaf.position.y += (leaf.fall * speed * (1 - 0.35 * abs(turn)) + leaf.kick.y - max(0, push - 0.5) * 14 * u) * dt
                leaf.kick += away * 260 * u * dt
                leaf.kick *= 1 - 2.4 * dt
                let gone = leaf.kick.x / (60 * u)
                leaf.swing += (-0.75 * turn - gone - push * 0.35 - leaf.swing) * min(1, 6 * dt)
                // A push makes it tumble; in calm air it settles into its own rhythm.
                leaf.pitch += (leaf.spin * (0.6 + abs(push)) + simd_length(leaf.kick) / (14 * u) * (leaf.spin < 0 ? -1 : 1)) * dt
                leaf.turn += leaf.turnSpeed * dt
                if leaf.position.x > layout.width + 8 * u { leaf.position.x -= layout.width + 16 * u } else if leaf.position.x < -8 * u { leaf.position.x += layout.width + 16 * u }
                if leaf.position.y > floor(at: leaf.position.x) {
                    if settings.settles, leaf.depth > 0.35 {
                        land(&leaf)
                    } else if leaf.position.y > layout.height + 6 * u, let fresh = makeLeaf(depth: leaf.depth) {
                        leaf = fresh
                    }
                }
                if leaf.position.y < -8 * u { leaf.kick.y = max(leaf.kick.y, 0) }
            case .lying:
                // Ease down flat onto the pile.
                let whole = ((leaf.pitch - .pi / 2) / (2 * .pi)).rounded() * 2 * .pi, rest = leaf.pitch - whole
                let flat = whole + (rest < .pi / 2 ? 1.15 : .pi - 1.15)
                leaf.pitch += (flat - leaf.pitch) * min(1, 5 * dt)
                leaf.swing += (leaf.spin - leaf.swing) * min(1, 5 * dt)
                leaf.position.y += (floor(at: leaf.position.x) + 1.5 * u * (leaf.depth - 0.4) - leaf.position.y) * min(1, 6 * dt)
                if simd_length_squared(away) > 0.01 {
                    lift(&leaf, SIMD2(away.x * 46 + random.float(-6...6), -random.float(22...46)) * u)
                } else if push > 0.62, random.chance(push * 2.2 * dt) {
                    lift(&leaf, SIMD2(random.float(16...44), -random.float(16...50)) * u)
                }
                leaf.alpha = min(1, max(0, (leaf.rest - leaf.clock) / 2))
                if leaf.clock > leaf.rest, let fresh = makeLeaf(depth: leaf.depth) { leaf = fresh }
            case .whirling:
                let height = leaf.clock * 11 * u, radius = 2.5 * u + height * 0.26
                leaf.phase += dt * (7.5 - 1.6 * min(3, leaf.clock))
                let goal = SIMD2(whirl.x + cos(leaf.phase) * radius, floor(at: whirl.x) - height)
                leaf.position += (goal - leaf.position) * min(1, 9 * dt)
                leaf.pitch += 5 * dt
                leaf.swing = 0.5 * sin(leaf.phase)
                leaf.turn += 2 * dt
                if height > 30 * u || whirl.life <= 0 { lift(&leaf, SIMD2(-sin(leaf.phase) * 26 + 10, -8) * u) }
            }
            leaves[i] = leaf
        }
        self.leaves = leaves
    }

    private mutating func stepWhirl(_ dt: Float) {
        guard settings.whirls, settings.settles else { return }
        if whirl.life > 0 {
            whirl.age += dt
            whirl.x += whirl.speed * (1 + 0.6 * sin(whirl.age * 1.7)) * dt
            if whirl.age > whirl.life || whirl.x > layout.width + 20 * unit {
                whirl.life = 0
                whirl.wait = random.float(12...30)
            }
            return
        }
        whirl.wait -= dt
        guard whirl.wait < 0 else { return }
        whirl = Whirl(x: random.float(0.05...0.8) * layout.width, speed: random.float(9...19) * unit, age: 0, life: random.float(5...8), wait: 0)
    }

    mutating func prepare() {
        drawn.removeAll(keepingCapacity: true)
        for leaf in leaves where !layout.isHidden(leaf.position.x, margin: 16 * unit) {
            var p = leaf.position
            if leaf.state == .falling {
                // The path of the pendulum: lowest in the middle of each swing.
                let settle = min(1, leaf.clock * 2)
                p.x += sin(leaf.phase) * leaf.reach * settle
                p.y += (cos(2 * leaf.phase) - 1) * leaf.reach * 0.17 * settle
            }
            drawn.append(LeavesLeaf(place: SIMD4(p.x, p.y, leaf.size, leaf.alpha), pose: SIMD4(leaf.swing, leaf.pitch, leaf.turn, leaf.curl), look: SIMD4(leaf.picture, leaf.shade, leaf.depth, 0)))
        }
    }
}
