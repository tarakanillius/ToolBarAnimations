import Foundation
import Metal
import simd

/// Must match LeavesLeaf in Leaves.metal.
struct LeavesLeaf {
    /// x, y, size, alpha
    var place: SIMD4<Float>
    /// swing, pitch, turn, curl
    var pose: SIMD4<Float>
    /// picture, shade, depth, seed
    var look: SIMD4<Float>
}

/// Branches that reach in from the top edge, and the leaves on them.
@MainActor
struct LeavesTree {
    /// Must match LeavesTwig in Leaves.metal.
    private struct Twig {
        var ends: SIMD4<Float>
        var shape: SIMD4<Float>
        var look: SIMD4<Float>
    }

    let twigs: MTLBuffer, twigCount: Int
    let leaves: MTLBuffer, leafCount: Int
    /// Places where falling leaves start.
    let tips: [SIMD2<Float>]

    init(depth: Float, amount: Float, reach: Float, foliage: Float, leafSize: Float, unit u: Float, layout: Layout, seed: UInt64, picture: (inout Random, Bool) -> Int?) {
        var random = Random(seed: seed), twigs: [Twig] = [], leaves: [LeavesLeaf] = [], tips: [SIMD2<Float>] = []
        let lowest = (6 + 13 * reach) * u * (0.75 + 0.25 * depth)

        func addLeaf(at p: SIMD2<Float>) {
            guard random.chance(foliage), let kind = picture(&random, true) else { return }
            let isBlossom = kind / LeavesPictures.variants == LeavesPictures.Species.blossom.rawValue
            let size = random.float(isBlossom ? 1.7...2.7 : 2.7...4.3) * leafSize * u * (0.7 + 0.3 * depth)
            // Blossoms sit in clusters all around the twig.
            let p = isBlossom ? p + SIMD2(random.float(-1.5...1.5), random.float(-1.6...1.9)) * u : p
            leaves.append(LeavesLeaf(
                place: SIMD4(p.x, p.y, size, 1),
                pose: SIMD4(random.float(-0.75...0.75), random.float(-0.75...0.75), isBlossom ? random.float(0.1...6) : 0, random.float(-0.05...0.35)),
                look: SIMD4(Float(kind), random.float(0.82...1.12), depth, random.float())
            ))
        }

        func grow(_ from: SIMD2<Float>, _ angle: Float, _ length: Float, _ width: Float, _ level: Int) {
            var to = from + SIMD2(cos(angle), sin(angle)) * length
            to.y = min(to.y, lowest * random.float(0.7...1))
            // Boughs sag under their weight and lift again at the tip.
            let control = (from + to) / 2 + SIMD2(random.float(-0.08...0.08), random.float(0.02...0.20)) * length
            let thin = level == 2 ? 0.16 * u : width * 0.45
            twigs.append(Twig(ends: SIMD4(from.x, from.y, to.x, to.y), shape: SIMD4(control.x, control.y, width, thin), look: SIMD4(depth, random.float(), 0, 0)))
            func point(_ t: Float) -> SIMD2<Float> { let a = from + (control - from) * t, b = control + (to - control) * t; return a + (b - a) * t }
            if level > 0 {
                let count = max(2, Int(length / u / 1.5))
                for i in 1...count { addLeaf(at: point(Float(i) / Float(count))) }
                tips.append(to)
            }
            guard level < 2 else { return }
            let count = level == 0 ? random.int(4..<7) : random.int(2..<4)
            for i in 0..<count {
                let t = (Float(i) + random.float(0.5...1)) / Float(count), side: Float = i % 2 == 0 ? 1 : -1
                grow(point(t), angle + side * random.float(0.35...0.85) * (cos(angle) > 0 ? 1 : -1), length * random.float(0.34...0.55), max(0.22 * u, width * (1 - 0.55 * t) * 0.55), level + 1)
            }
        }

        if amount > 0 {
            var x = random.float(-10...40) * u
            while x < layout.width + 20 * u {
                let side: Float = random.chance(0.5) ? 1 : -1, slope = random.float(0.16...0.42)
                if !layout.isHidden(x, margin: 30 * u) {
                    grow(SIMD2(x, -5 * u), side > 0 ? slope : .pi - slope, random.float(24...50) * u, random.float(0.9...1.7) * u * (0.6 + 0.4 * depth), 0)
                }
                x += random.float(38...120) / (0.35 + 1.1 * amount) * u
            }
        }
        // Leaves at the back of a bough are covered by those in front.
        leaves.shuffle(using: &random)
        self.tips = tips.filter { $0.x > 0 && $0.x < layout.width }
        self.twigs = GPU.shared.makeBuffer(twigs)
        self.leaves = GPU.shared.makeBuffer(leaves)
        twigCount = twigs.count
        leafCount = leaves.count
    }
}
