import Foundation

/// A fast repeatable random generator.
struct Random: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state &* 0x2545_F491_4F6C_DD1D
    }

    mutating func float(_ range: ClosedRange<Float> = 0...1) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * Float(next() >> 40) / Float(1 << 24)
    }

    mutating func int(_ range: Range<Int>) -> Int { range.lowerBound + Int(next() >> 33) % range.count }
    mutating func chance(_ probability: Float) -> Bool { float() < probability }
}

/// Smooth random values between -1 and 1 that change by one step per unit.
enum Noise {
    static func value(_ x: Float, seed: UInt32 = 0) -> Float {
        let cell = x.rounded(.down), t = x - cell
        let i = Int32(truncatingIfNeeded: Int(cell))
        let a = hash(i, seed), b = hash(i &+ 1, seed)
        return a + (b - a) * t * t * t * (t * (t * 6 - 15) + 10)
    }

    /// Several octaves, for natural outlines.
    static func fractal(_ x: Float, octaves: Int = 3, seed: UInt32 = 0) -> Float {
        var sum: Float = 0, amount: Float = 1, total: Float = 0, x = x
        for octave in 0..<octaves {
            sum += value(x, seed: seed &+ UInt32(octave) &* 101) * amount
            total += amount
            amount *= 0.5
            x *= 2.03
        }
        return sum / total
    }

    private static func hash(_ i: Int32, _ seed: UInt32) -> Float {
        var h = UInt32(bitPattern: i) &* 0x27D4_EB2D ^ seed &* 0x1656_67B1
        h = (h ^ h >> 15) &* 0x85EB_CA6B
        h = (h ^ h >> 13) &* 0xC2B2_AE35
        return Float((h ^ h >> 16) >> 8) / Float(1 << 23) - 1
    }
}

/// Wind that travels across the menu bar in gusts. Cheap to ask for thousands of positions.
struct Wind {
    /// Push of a full gust, in whatever unit the scene likes.
    var strength: Float
    /// Width of a gust in pixels.
    let gustWidth: Float
    /// Gust travel in pixels per second.
    let speed: Float
    private var time: Float = 0
    private var table: [Float]
    private let cell: Float

    init(strength: Float, width: Float, gustWidth: Float = 500, speed: Float = 220) {
        self.strength = strength
        self.gustWidth = gustWidth
        self.speed = speed
        cell = gustWidth / 12
        table = [Float](repeating: 0, count: Int(width / cell) + 3)
        step(0)
    }

    mutating func step(_ dt: Float) {
        time += dt
        for i in table.indices {
            let x = Float(i) * cell / gustWidth
            table[i] = 0.35 + 0.5 * Noise.value(x - time * speed / gustWidth, seed: 7) + 0.15 * Noise.value(x * 3.1 - time * 1.3, seed: 19)
        }
    }

    /// Push at `x`: mostly positive (to the right), about -0.3...1 times `strength`.
    func push(at x: Float) -> Float {
        let position = max(0, min(Float(table.count) - 1.01, x / cell)), i = Int(position)
        return strength * (table[i] + (table[i + 1] - table[i]) * (position - Float(i)))
    }
}
