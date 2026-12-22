import Foundation
import simd

/// The wind among the trees and what every shader of the scene needs to know.
@MainActor
struct LeavesAir {
    /// Must match LeavesAir in Leaves.metal.
    struct Uniforms {
        var wind = SIMD4<Float>(0.7, 2.4, 1.1, 0), gust = SIMD4<Float>(0, 1, 0, 0), pointer = SIMD4<Float>(0, 0, 0, 1)
        var light: SIMD4<Float>, haze: SIMD4<Float>, sun: SIMD4<Float>, wood: SIMD4<Float>
        var unit: Float
    }

    private(set) var uniforms: Uniforms
    private let strength: Float, speed: Float, gustiness: Float, width: Float
    private var random = Random(seed: 5)
    private var untilGust: Float = 4
    private var gustSpeed: Float = 0

    init(_ uniforms: Uniforms, width: Float, strength: Float, speed: Float, gustiness: Float) {
        self.uniforms = uniforms
        self.width = width
        self.strength = strength
        self.speed = speed
        self.gustiness = gustiness
        self.uniforms.wind.w = strength
        self.uniforms.pointer.w = 16 * uniforms.unit
    }

    mutating func step(_ dt: Float, _ pointer: SIMD2<Float>?) {
        let turn = Float.pi * 2, travel = dt * (0.5 + 0.5 * speed)
        uniforms.wind.x = (uniforms.wind.x + 0.8 * travel).truncatingRemainder(dividingBy: turn)
        uniforms.wind.y = (uniforms.wind.y + 1.5 * travel).truncatingRemainder(dividingBy: turn)
        uniforms.wind.z = (uniforms.wind.z + 0.27 * travel).truncatingRemainder(dividingBy: turn)
        uniforms.gust.w += travel
        if let pointer {
            if uniforms.pointer.z < 0.02 { (uniforms.pointer.x, uniforms.pointer.y) = (pointer.x, pointer.y) }
            let follow = min(1, 14 * dt)
            uniforms.pointer.x += (pointer.x - uniforms.pointer.x) * follow
            uniforms.pointer.y += (pointer.y - uniforms.pointer.y) * follow
            uniforms.pointer.z += (1 - uniforms.pointer.z) * min(1, 7 * dt)
        } else {
            uniforms.pointer.z -= uniforms.pointer.z * min(1, 3 * dt)
        }
        stepGust(dt)
    }

    /// Gusts sweep through from left to right and pick up what lies on the ground.
    private mutating func stepGust(_ dt: Float) {
        guard gustiness > 0 else { return }
        if gustSpeed > 0 {
            uniforms.gust.x += gustSpeed * dt
            if uniforms.gust.x > width + 3 * uniforms.gust.y {
                gustSpeed = 0
                uniforms.gust.z = 0
                untilGust = random.float(5...16) / (0.4 + gustiness)
            }
            return
        }
        untilGust -= dt
        guard untilGust < 0 else { return }
        let reach = random.float(45...95) * uniforms.unit
        gustSpeed = random.float(150...240) * uniforms.unit
        uniforms.gust = SIMD4(-3 * reach, reach, random.float(0.45...1) * (0.35 + 0.75 * gustiness), uniforms.gust.w)
    }

    /// The same push as in Leaves.metal, about -0.3...1.
    func push(at x: Float) -> Float {
        let a = uniforms, s = x / a.unit, g = (x - a.gust.x) / a.gust.y
        let push = 0.3 + 0.32 * sin(s * 0.0102 - a.wind.x) + 0.2 * sin(s * 0.026 - a.wind.y + 1.2 * sin(s * 0.0058 - a.wind.z))
        return push * a.wind.w + (abs(g) < 4 ? a.gust.z * exp(-g * g) : 0)
    }
}
