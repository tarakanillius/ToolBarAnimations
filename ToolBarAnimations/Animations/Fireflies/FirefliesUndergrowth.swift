import Foundation
import Metal
import simd

/// Grass, ferns, reeds and glowing mushrooms along the forest floor.
@MainActor
struct FirefliesUndergrowth {
    /// Must match FirefliesStalk in Fireflies.metal.
    struct Stalk {
        /// x, length, half width, lean
        var shape: SIMD4<Float>
        /// seed, picture, depth, base above the bottom edge
        var trait: SIMD4<Float>
    }

    @MainActor
    struct Bed {
        let buffer: MTLBuffer, count: Int

        init(_ stalks: [Stalk]) {
            buffer = GPU.shared.makeBuffer(stalks)
            count = stalks.count
        }
    }

    let backGrass: Bed, frontGrass: Bed
    let backPlants: Bed, frontPlants: Bed
    let mushrooms: Bed

    init(_ settings: FirefliesSettings, _ layout: Layout, unit u: Float) {
        var random = Random(seed: 97)
        let isMarsh = settings.pond, grass = Float(settings.grass), width = layout.width / u

        func lawn(_ spacing: Float, _ length: ClosedRange<Float>, _ half: ClosedRange<Float>, depth: Float, base: Float) -> Bed {
            var blades: [Stalk] = []
            for _ in 0..<Int(width / spacing * grass) {
                let x = random.float() * layout.width
                guard !layout.isHidden(x, margin: 16 * u) else { continue }
                let clump = Noise.value(x / (21 * u), seed: 9)
                // On the bank of the pond grass grows in tussocks, with open water between.
                if isMarsh, clump < 0.1 { continue }
                blades.append(Stalk(shape: SIMD4(x, random.float(length) * (0.85 + 0.35 * clump) * u, random.float(half) * u, random.float(-0.6...0.6)),
                                    trait: SIMD4(random.float(), 0, depth, base * u * random.float(0.7...1.2))))
            }
            return Bed(blades)
        }
        backGrass = lawn(1.5, 3...7, 0.3...0.5, depth: 0.55, base: isMarsh ? 0 : 3.6)
        frontGrass = lawn(1.4, 4...12, 0.45...0.85, depth: 1, base: 0)

        func bed(_ share: Float, _ pictures: Range<Int>, _ height: ClosedRange<Float>, spacing: Float, depth: Float, base: Float, wide: Float) -> [Stalk] {
            var plants: [Stalk] = []
            var x = random.float(0...spacing) * u
            while share > 0, x < layout.width {
                let tall = random.float(height) * u * (0.8 + 0.2 * depth)
                if !layout.isHidden(x, margin: 14 * u) {
                    plants.append(Stalk(shape: SIMD4(x, tall, tall * wide, random.float(-0.12...0.12)), trait: SIMD4(random.float(), Float(random.int(pictures)), depth, base * u)))
                }
                // They like company: small groups, then a gap.
                x += (random.chance(0.45) ? random.float(0.2...0.45) : random.float(0.8...1.9)) * spacing * u / (0.3 + share)
            }
            return plants
        }
        let ferns = 0..<FirefliesPictures.ferns, reeds = ferns.upperBound..<ferns.upperBound + FirefliesPictures.reeds
        let caps = reeds.upperBound..<reeds.upperBound + FirefliesPictures.mushrooms
        let share = Float(settings.ferns)
        backPlants = Bed(bed(share, ferns, 7...11, spacing: 17, depth: 0.5, base: isMarsh ? 8 : 3.5, wide: 0.667))
        frontPlants = Bed(isMarsh ? bed(share, reeds, 15...25, spacing: 30, depth: 1, base: 0, wide: 0.667) : bed(share, ferns, 10...17, spacing: 27, depth: 1, base: 0, wide: 0.667))
        mushrooms = Bed(bed(Float(settings.mushrooms), caps, 5...10, spacing: 34, depth: 1, base: isMarsh ? 8.6 : 1.2, wide: 0.667))
    }
}
