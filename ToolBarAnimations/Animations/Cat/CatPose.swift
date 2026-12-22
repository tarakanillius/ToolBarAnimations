import Foundation
import simd

/// Where the joints of the cat are, in cat units with y pointing up. The cat faces right and
/// stands on the origin. Poses blend into each other, so every movement is continuous.
struct CatPose {
    var hip: SIMD2<Float>, belly: SIMD2<Float>, chest: SIMD2<Float>, head: SIMD2<Float>
    /// Near and far paw, relative to the origin.
    var fore: SIMD4<Float>, hind: SIMD4<Float>
    /// 0 stands on its toes, 1 rests on the whole foot.
    var fold: Float
    /// Turn, nod and tilt of the head, and how far the eyes are open.
    var face: SIMD4<Float>
    /// Direction of the tail at its root, bend of the first and the last part, amount of swaying.
    var tail: SIMD4<Float>
    /// Hip, belly and chest.
    var girth: SIMD3<Float> = SIMD3(3.2, 3.05, 3.3)

    mutating func approach(_ goal: CatPose, _ t: Float) {
        hip += (goal.hip - hip) * t
        belly += (goal.belly - belly) * t
        chest += (goal.chest - chest) * t
        head += (goal.head - head) * t
        fore += (goal.fore - fore) * t
        hind += (goal.hind - hind) * t
        fold += (goal.fold - fold) * t
        face += (goal.face - face) * t
        tail += (goal.tail - tail) * t
        girth += (goal.girth - girth) * t
    }

    static let stand = CatPose(
        hip: SIMD2(-5.4, 9.1), belly: SIMD2(-0.2, 8.6), chest: SIMD2(5.0, 9.2), head: SIMD2(9.5, 11.9),
        fore: SIMD4(5.4, 0, 6.2, 0), hind: SIMD4(-5.8, 0, -4.9, 0), fold: 0,
        face: SIMD4(1.15, 0, 0, 1), tail: SIMD4(2.35, -0.10, -0.62, 0.16)
    )
    static let sit = CatPose(
        hip: SIMD2(-3.4, 3.6), belly: SIMD2(-1.3, 6.3), chest: SIMD2(1.5, 9.0), head: SIMD2(3.3, 13.7),
        fore: SIMD4(3.2, 0, 4.2, 0), hind: SIMD4(1.0, 0, 1.6, 0), fold: 1,
        face: SIMD4(0.55, 0, 0, 1), tail: SIMD4(3.30, 0.02, -0.28, 0.12), girth: SIMD3(3.75, 3.9, 3.3)
    )
    static let groom = CatPose(
        hip: SIMD2(-3.4, 3.6), belly: SIMD2(-1.2, 6.2), chest: SIMD2(1.7, 8.7), head: SIMD2(4.0, 13.3),
        fore: SIMD4(6.7, 10.2, 4.0, 0), hind: SIMD4(1.0, 0, 1.6, 0), fold: 1,
        face: SIMD4(0.92, -0.22, 0.10, 0.05), tail: SIMD4(3.30, 0.02, -0.28, 0.08), girth: SIMD3(3.75, 3.9, 3.3)
    )
    static let stretch = CatPose(
        hip: SIMD2(-5.2, 9.6), belly: SIMD2(-0.6, 6.7), chest: SIMD2(4.4, 4.2), head: SIMD2(8.0, 7.2),
        fore: SIMD4(10.2, 0, 11.2, 0), hind: SIMD4(-5.8, 0, -4.9, 0), fold: 0,
        face: SIMD4(0.95, 0.10, 0.10, 0.05), tail: SIMD4(2.45, -0.10, -0.42, 0.12)
    )
    static let loaf = CatPose(
        hip: SIMD2(-4.2, 3.6), belly: SIMD2(0, 3.9), chest: SIMD2(3.8, 4.1), head: SIMD2(6.0, 8.3),
        fore: SIMD4(5.6, 0, 6.6, 0), hind: SIMD4(-1.2, 0, -0.6, 0), fold: 1,
        face: SIMD4(0.6, -0.02, 0, 0.62), tail: SIMD4(3.35, 0.04, -0.22, 0.07), girth: SIMD3(3.8, 3.9, 3.6)
    )
    static let sleep = CatPose(
        hip: SIMD2(-3.9, 3.5), belly: SIMD2(-0.2, 4.2), chest: SIMD2(3.2, 3.4), head: SIMD2(6.9, 3.5),
        fore: SIMD4(6.6, 0, 7.4, 0), hind: SIMD4(0.4, 0, 1.0, 0), fold: 1,
        face: SIMD4(0.50, -0.10, -0.22, 0), tail: SIMD4(4.0, 0.52, 0.02, 0.0), girth: SIMD3(3.9, 4.2, 3.6)
    )
    static let stalk = CatPose(
        hip: SIMD2(-5.2, 6.4), belly: SIMD2(-0.2, 5.0), chest: SIMD2(4.8, 5.0), head: SIMD2(9.6, 7.6),
        fore: SIMD4(6.0, 0, 7.0, 0), hind: SIMD4(-4.8, 0, -3.9, 0), fold: 0.35,
        face: SIMD4(0.95, 0.04, 0, 1), tail: SIMD4(3.1, -0.02, -0.22, 0.32)
    )
    static let leap = CatPose(
        hip: SIMD2(-5.2, 8.6), belly: SIMD2(0, 9.4), chest: SIMD2(5.2, 10.6), head: SIMD2(9.9, 13.0),
        fore: SIMD4(11.6, 9.8, 12.2, 8.0), hind: SIMD4(-9.8, 4.2, -9.2, 3.2), fold: 0,
        face: SIMD4(0.98, 0.08, 0, 1), tail: SIMD4(2.9, -0.05, -0.10, 0.10)
    )
    static let bat = CatPose(
        hip: SIMD2(-3.6, 3.7), belly: SIMD2(-1.0, 5.9), chest: SIMD2(2.2, 8.0), head: SIMD2(4.8, 12.6),
        fore: SIMD4(8.0, 4.2, 4.0, 0), hind: SIMD4(0.4, 0, 1.0, 0), fold: 1,
        face: SIMD4(0.85, -0.18, 0, 1), tail: SIMD4(3.15, 0.02, -0.30, 0.42), girth: SIMD3(3.75, 3.8, 3.3)
    )
}

/// The middle joint of a two-bone limb. `side` picks the direction in which it bends.
func catJoint(_ from: SIMD2<Float>, _ to: SIMD2<Float>, _ upper: Float, _ lower: Float, _ side: Float) -> SIMD2<Float> {
    let way = to - from, distance = max(0.01, simd_length(way)), along = way / distance
    let reach = min(distance, (upper + lower) * 0.998)
    let first = (reach * reach + upper * upper - lower * lower) / (2 * reach), height = sqrt(max(0, upper * upper - first * first))
    var joint = from + along * first + SIMD2(-along.y, along.x) * height * side
    // Folded limbs rest on the ground.
    joint.y = max(joint.y, 1.1)
    return joint
}
