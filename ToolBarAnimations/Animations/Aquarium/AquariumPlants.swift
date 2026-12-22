import Foundation
import Metal
import simd

/// Everything that grows on the ground. Plants never change after they are planted, so the
/// GPU can bend them without help from the CPU.
@MainActor
struct AquariumPlants {
    /// Must match AquariumBlade in AquariumLife.metal.
    struct Blade {
        var root: SIMD2<Float>
        var height: Float, width: Float
        var phase: Float
        var along: Float = 0
        var side: Float = 0
        var kind: Float
        var fog: Float
        var hue: Float
    }

    struct Rock {
        var x: Float, y: Float, size: Float
        var kind: Int
        var fog: Float
        var isFlipped: Bool
    }

    struct Group {
        let stems: MTLBuffer, leaves: MTLBuffer
        let stemCount: Int, leafCount: Int

        @MainActor
        init(_ blades: [Blade]) {
            let stems = blades.filter { $0.along == 0 }, leaves = blades.filter { $0.along > 0 }
            self.stems = GPU.shared.makeBuffer(stems)
            self.leaves = GPU.shared.makeBuffer(leaves)
            stemCount = stems.count
            leafCount = leaves.count
        }
    }

    let back: Group, front: Group
    private(set) var corals: [Rock] = []

    init(_ settings: AquariumSettings, _ layout: Layout) {
        var random = Random(seed: 314)
        let h = layout.height, unit = h / 78, w = layout.width
        var far: [Blade] = [], near: [Blade] = []
        let plants = Float(settings.plants)

        /// Gardens with gaps between them look more natural than an even row.
        func garden(_ x: Float) -> Float { 0.5 + 0.5 * Noise.fractal(x / (h * 2.6), octaves: 2, seed: 33) }

        if settings.place == .kelp || settings.place == .reef || settings.place == .deep {
            let isKelp = settings.place == .kelp
            if isKelp {
                for i in 0..<Int(plants * w / h * (layout.isPreview ? 6 : 2.6)) {
                    let x = random.float() * w, depth = random.float()
                    guard garden(x) > 0.38 || layout.isPreview else { continue }
                    let height = h * (0.72 + 0.45 * random.float()), phase = random.float(0...6.28), root = SIMD2(x, h * (0.88 + 0.13 * depth))
                    let fog = 0.68 * (1 - depth), hue = random.float(), width = (4.2 + 4.6 * depth) * unit
                    var plant = [Blade(root: root, height: height, width: width, phase: phase, kind: 1, fog: fog, hue: hue)]
                    for leaf in 0..<11 {
                        plant.append(Blade(root: root, height: height, width: width * random.float(0.7...1.05), phase: phase, along: 0.12 + Float(leaf) * 0.078,
                                           side: leaf % 2 == 0 ? 1 : -1, kind: 1, fog: fog, hue: hue + random.float(-0.15...0.15)))
                    }
                    if depth > 0.62, i % 2 == 0 { near += plant } else { far += plant }
                }
            }
            // Grass stands in tufts.
            for _ in 0..<Int(plants * w / h * (isKelp ? 1.6 : 3)) {
                let x = random.float() * w, depth = random.float(), hue = random.float(), tall = random.float(0.16...0.42)
                guard garden(x + 900) > 0.4 else { continue }
                for _ in 0..<random.int(4..<10) {
                    let blade = Blade(root: SIMD2(x + random.float(-9...9) * unit, h * (0.9 + 0.12 * depth)), height: h * tall * random.float(0.6...1.1) * (0.6 + 0.4 * depth), width: random.float(2.2...4) * unit,
                                      phase: random.float(0...6.28), kind: 0, fog: 0.5 * (1 - depth), hue: hue + random.float(-0.2...0.2))
                    if depth > 0.7 { near.append(blade) } else { far.append(blade) }
                }
            }
        }

        let hasFloor = settings.place != .pond && settings.place != .open
        if hasFloor, settings.corals > 0 {
            // Colonies: a few large corals with smaller ones crowding round them.
            for _ in 0..<Int((Float(settings.corals) * w / h * (layout.isPreview ? 1 : 0.68)).rounded(.up)) {
                let center = random.float() * w, main = random.int(0..<ReefArt.coralKinds)
                for i in 0..<random.int(3..<8) {
                    let depth = random.float(), x = center + random.float(-1...1) * h * (i == 0 ? 0.1 : 0.72)
                    let size = i == 0 ? random.float(0.85...1.05) : (0.3 + 0.36 * depth) * random.float(0.75...1.15)
                    corals.append(Rock(x: x, y: h * (0.9 + 0.12 * depth), size: size * unit, kind: random.chance(0.3) ? main : random.int(0..<ReefArt.coralKinds), fog: 0.62 * (1 - depth), isFlipped: random.chance(0.5)))
                }
            }
            corals.sort { $0.y < $1.y }
            // Anemones: a crowd of short soft arms.
            for _ in 0..<Int(Float(settings.corals) * w / h * 0.38 + 0.6) {
                let x = random.float(0.03...0.97) * w, tone = random.float(), size = random.float(0.8...1.25)
                for i in 0..<20 {
                    let across = (Float(i) + random.float(0...0.8)) / 20 * 2 - 1
                    near.append(Blade(root: SIMD2(x + across * 13 * unit * size, h * 0.985 + abs(across) * 2 * unit), height: (17 - 6 * across * across) * unit * size * random.float(0.75...1.1),
                                      width: 3.4 * unit * size, phase: random.float(0...1.6) + across, kind: 2, fog: 0, hue: tone * 0.7 + random.float(0...0.3)))
                }
            }
        }
        far.sort { $0.fog > $1.fog }
        back = Group(far)
        front = Group(near)
    }
}
