import Foundation
import simd

/// One swimming fish. The GPU bends its picture; this moves it.
struct AquariumFish {
    /// What the shader needs. Must match AquariumFishLook in AquariumLife.metal.
    struct Look {
        var center: SIMD2<Float>
        var halfSize: SIMD2<Float>
        var facing: Float
        var phase: Float
        var bend: Float
        var tilt: Float
        var kind: Float
        var fog: Float
        var glow: Float
        var shade: Float
    }

    var position: SIMD2<Float>
    var velocity: SIMD2<Float>
    /// Half the length in pixels.
    var size: Float
    var kind: Int
    /// 0 is far away, 1 close to the glass.
    var depth: Float
    /// Cruising speed in pixels per second, and which way it wants to go.
    var cruise: Float
    var heading: Float
    var facing: Float
    var phase: Float
    var seed: Float
    var fright: Float = 0
    var glow: Float = 0

    /// A fish that wanders along at its own depth and turns round now and then.
    mutating func swim(_ dt: Float, clock: Float, pointer: SIMD2<Float>?, touch: Float, in area: ClosedRange<Float>, width: Float, unit: Float) {
        let mood = Noise.value(clock * 0.07 + seed, seed: 2)
        let urge = Noise.value(clock * 0.045 + seed * 3, seed: 8)
        if position.x < -size * 2 { heading = 1 } else if position.x > width + size * 2 { heading = -1 } else if abs(urge) > 0.72 { heading = urge > 0 ? 1 : -1 }
        var wish = SIMD2(heading * cruise * (1 + 0.55 * mood), cruise * 0.35 * Noise.value(clock * 0.16 + seed * 5, seed: 4))
        let top = area.lowerBound + size * 0.4, bottom = max(top, area.upperBound - size * 0.4)
        if position.y < top { wish.y += (top - position.y) * 0.8 } else if position.y > bottom { wish.y += (bottom - position.y) * 0.8 }
        fright *= 1 - min(1, dt * 0.9)
        if let pointer, touch != 0 {
            let away = position - pointer, distance = simd_length(away) + 1, reach = 85 * unit
            if distance < reach {
                let force = (1 - distance / reach) * touch
                wish += away / distance * force * 120 * unit
                fright = max(fright, abs(force))
            }
        }
        velocity += (wish - velocity) * min(1, dt * (1.1 + 3 * fright))
        position += velocity * dt
        // Turning round takes a moment, and shows the fish from the front.
        let side: Float = velocity.x >= 0 ? 1 : -1
        facing += (side - facing).clamped(to: -1...1) * min(1, dt * 3.4)
        phase += dt * (3.2 + 0.16 * simd_length(velocity) / size * 14)
        if phase > 1000 * .pi { phase -= 1000 * .pi }
    }

    /// Seen from above it simply turns towards where it wants to go.
    mutating func glide(_ dt: Float, clock: Float, pointer: SIMD2<Float>?, touch: Float, size area: SIMD2<Float>, unit: Float) {
        var wish = heading + 1.1 * Noise.value(clock * 0.11 + seed, seed: 6) * dt * 1.6
        let direction = SIMD2(cos(heading), sin(heading))
        var target: SIMD2<Float>?
        if position.y < area.y * 0.16 { target = SIMD2(position.x + (direction.x < 0 ? -90 : 90) * unit, area.y * 0.6) }
        if position.y > area.y * 0.84 { target = SIMD2(position.x + (direction.x < 0 ? -90 : 90) * unit, area.y * 0.4) }
        if position.x < -size { target = SIMD2(area.x, area.y / 2) }
        if position.x > area.x + size { target = SIMD2(0, area.y / 2) }
        var pace = cruise * (1 + 0.6 * Noise.value(clock * 0.13 + seed * 2, seed: 12))
        if let pointer, touch != 0, simd_length(pointer - position) < 260 * unit {
            target = touch < 0 ? pointer : position * 2 - pointer
            let distance = simd_length(pointer - position)
            pace *= touch < 0 ? min(1.7, 0.25 + distance / (70 * unit)) : 2.2
        }
        if let target {
            let d = target - position
            var turn = atan2(d.y, d.x) - heading
            turn -= (turn / (2 * .pi)).rounded() * 2 * .pi
            wish += turn.clamped(to: -1.2...1.2) * dt * 1.1
        }
        // The body curves into the turn.
        facing += ((wish - heading) / max(dt, 0.001) - facing) * min(1, dt * 2)
        heading = wish
        velocity += (direction * pace - velocity) * min(1, dt * 1.5)
        position += velocity * dt
        phase += dt * (1.6 + 2.6 * simd_length(velocity) / size)
        if phase > 1000 * .pi { phase -= 1000 * .pi }
    }

    func look(isPond: Bool, unit: Float, deep: Bool) -> Look {
        let half = SIMD2(size, size * Float(FishArt.height / FishArt.width))
        if isPond {
            return Look(center: position, halfSize: half, facing: 1, phase: phase, bend: 0.2, tilt: heading, kind: Float(kind), fog: 0.3 * (1 - depth), glow: 0, shade: 0.8 + 0.2 * depth)
        }
        let speed = simd_length(velocity)
        let tilt = atan2(velocity.y, max(abs(velocity.x), 6 * unit)) * 0.7 * facing.clamped(to: -1...1)
        // The picture never gets thinner than the body is thick.
        let face = abs(facing) < 0.22 ? (facing < 0 ? -0.22 : 0.22) : facing
        return Look(center: position, halfSize: half, facing: face, phase: phase, bend: 0.15 + min(0.13, speed / (size * 40)), tilt: tilt, kind: Float(kind),
                    fog: (deep ? 0.35 : 0.62) * (1 - depth), glow: glow, shade: 0.72 + 0.3 * depth)
    }
}

/// Small fish that keep together. Each one minds only a few neighbors, which is enough for the
/// whole school to turn like one animal.
struct AquariumSchool {
    private(set) var fish: [AquariumFish] = []
    private var leader: SIMD2<Float>
    private var direction: Float = 1
    private let width: Float, height: Float, unit: Float

    init(count: Int, kind: Int, size: Float, start: Float, speed: Float, layout: Layout, _ random: inout Random) {
        width = layout.width
        height = layout.height
        unit = layout.height / 78
        leader = SIMD2(start, height * 0.45)
        for i in 0..<count {
            let depth = 0.35 + 0.65 * Float(i) / Float(max(1, count))
            let spread = SIMD2(random.float(-1...1), random.float(-1...1)) * SIMD2(18 + 1.2 * Float(count), 22) * unit
            fish.append(AquariumFish(position: leader + spread, velocity: SIMD2(20 * unit, 0), size: size * (0.65 + 0.35 * depth) * random.float(0.85...1.1), kind: kind,
                                     depth: depth, cruise: 24 * unit * speed, heading: 1, facing: 1, phase: random.float(0...6.28), seed: random.float(0...900)))
        }
    }

    mutating func step(_ dt: Float, clock: Float, pointer: SIMD2<Float>?, touch: Float) {
        guard let cruise = fish.first?.cruise else { return }
        leader.x += direction * cruise * (1 + 0.5 * Noise.value(clock * 0.1, seed: 14)) * dt
        leader.y = height * (0.45 + 0.2 * Noise.value(clock * 0.09, seed: 15))
        let margin = 60 * unit
        if leader.x > width + margin { direction = -1 } else if leader.x < -margin { direction = 1 }
        let count = fish.count, length = 18 * unit + 1.15 * unit * Float(count), reach = 95 * unit
        var fish = self.fish
        self.fish = []
        for i in 0..<count {
            var one = fish[i]
            // Where it belongs in the school; the places drift, so the shape keeps changing.
            let place = SIMD2(sin(one.seed + clock * 0.11 * one.depth) * length, sin(one.seed * 1.7 + clock * 0.17) * sin(one.seed * 5.1 + clock * 0.07) * height * 0.38)
            var wish = SIMD2(direction * cruise, 0) + (leader + place - one.position) * SIMD2(0.55, 0.8)
            for step in stride(from: 1, to: 12, by: 5) {
                let other = fish[(i + step) % count], d = one.position - other.position, distance = simd_length(d) + 0.1
                if distance < one.size * 1.5 { wish += d / distance * cruise * 0.9 * (1.5 - distance / one.size) }
                wish += (other.velocity - one.velocity) * 0.12
            }
            one.fright *= 1 - min(1, dt * 0.8)
            if let pointer, touch != 0 {
                let away = one.position - pointer, distance = simd_length(away) + 1
                if distance < reach {
                    let force = (1 - distance / reach) * touch
                    wish += away / distance * force * 170 * unit
                    one.fright = max(one.fright, abs(force))
                }
            }
            let edge = one.size * 0.4
            if one.position.y < edge { wish.y += (edge - one.position.y) * 3 } else if one.position.y > height * 0.88 { wish.y += (height * 0.88 - one.position.y) * 3 }
            one.velocity += (wish - one.velocity) * min(1, dt * (1.6 + 4 * one.fright))
            one.position += one.velocity * dt
            let side: Float = one.velocity.x >= 0 ? 1 : -1
            one.facing += (side - one.facing).clamped(to: -1...1) * min(1, dt * 6)
            one.phase += dt * (6 + 0.35 * simd_length(one.velocity) / unit * 0.6)
            if one.phase > 1000 * .pi { one.phase -= 1000 * .pi }
            fish[i] = one
        }
        self.fish = fish
    }
}
