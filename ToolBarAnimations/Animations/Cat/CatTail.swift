import Foundation
import simd

/// A tail of springy segments. Each one follows the one before it a little late, so every
/// movement of the body runs through the tail as a wave.
struct CatTail {
    static let segments = 9
    private var angles: [Float]
    private var speeds = [Float](repeating: 0, count: segments)
    private var clock: Float = 0
    private(set) var points = [SIMD2<Float>](repeating: .zero, count: segments + 1)

    init(_ pose: CatPose) {
        angles = (0..<Self.segments).map { Self.rest(pose.tail, $0) }
        place(pose)
    }

    /// Where a segment points when the cat holds still; 0 is forward, a quarter turn is up.
    private static func rest(_ tail: SIMD4<Float>, _ i: Int) -> Float {
        tail.x + tail.y * Float(min(i, 4)) + tail.z * Float(max(0, i - 4))
    }

    /// `pull` is the acceleration of the body, which drags the tail along.
    mutating func step(_ dt: Float, _ pose: CatPose, pull: SIMD2<Float>, tempo: Float) {
        clock += dt * tempo
        var bend: Float = 0
        for i in 0..<Self.segments {
            let t = Float(i) / Float(Self.segments - 1), rest = Self.rest(pose.tail, i)
            let sway = pose.tail.w * (0.3 + 1.5 * t) * sin(clock * 1.9 - t * 2.6) * (0.7 + 0.3 * sin(clock * 0.53))
            let goal = rest + sway + bend * 0.75, stiff = 95 - 50 * t
            let drag = (pull.x * sin(angles[i]) - pull.y * cos(angles[i])) * 0.035 * (0.4 + t)
            speeds[i] += ((goal - angles[i]) * stiff + drag * stiff - speeds[i] * (13 - 5 * t)) * dt
            angles[i] += speeds[i] * dt
            bend = angles[i] - rest - sway
        }
        place(pose)
    }

    private mutating func place(_ pose: CatPose) {
        var p = pose.hip + SIMD2(-2.5, 1.3 - 2.6 * pose.fold)
        points[0] = p
        for i in 0..<Self.segments {
            p += SIMD2(cos(angles[i]), sin(angles[i])) * 1.55
            // It lies on the ground instead of going through it.
            p.y = max(p.y, 0.85)
            points[i + 1] = p
        }
    }
}
