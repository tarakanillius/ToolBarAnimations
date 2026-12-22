import Foundation
import Metal
import simd

/// Drops on a window. They grow until they are too heavy to hold on, run down in fits and
/// starts, swallow what is in their way and leave a clear track in the condensation.
@MainActor
final class RainGlass {
    /// Must match RainBead in RainGlass.metal.
    private struct Look {
        var center: SIMD2<Float>
        var halfSize: SIMD2<Float>
        var seed: Float
        var tail: Float
        var padding = SIMD2<Float>.zero
    }

    private struct Bead {
        var x: Float, y: Float
        var radius: Float
        var speed: Float = 0
        /// Seconds until a running drop hesitates or goes on.
        var pause: Float = 0
        var seed: Float
        var isRunning = false
    }

    let cell: Float, columns: Int, rows: Int
    /// 1 where the glass is clear, sinking back to 0 as it fogs up again.
    private(set) var wiped: [Float]

    private let layout: Layout
    private let unit: Float, size: Float, speed: Float, target: Int, isWiping: Bool
    private var random = Random(seed: 88)
    private var beads: [Bead] = []
    private var lastPointer: SIMD2<Float>?
    /// More buffers than the engine ever keeps in flight.
    private let buffers: [MTLBuffer]
    private var turn = 0
    private static let limit = 700

    init(_ settings: RainSettings, _ layout: Layout) {
        self.layout = layout
        unit = layout.height / 78
        size = Float(settings.size) * unit
        speed = Float(settings.speed)
        isWiping = settings.shelter
        cell = max(3, 7 * unit)
        columns = Int(layout.width / cell) + 2
        rows = Int(layout.height / cell) + 3
        wiped = [Float](repeating: 0, count: columns * rows)
        target = min(Self.limit - 100, Int(Float(settings.amount) * layout.width / layout.height * 9))
        buffers = (0..<40).map { _ in GPU.shared.device.makeBuffer(length: Self.limit * MemoryLayout<Look>.stride, options: .storageModeShared)! }
        for _ in 0..<target { beads.append(makeBead()) }
        for _ in 0..<160 { step(1 / 20, nil) }
    }

    private func makeBead() -> Bead {
        Bead(x: random.float() * layout.width, y: random.float(-0.05...1) * layout.height, radius: (1.3 + 4.2 * pow(random.float(), 2.6)) * size, seed: random.float(0...10))
    }

    func step(_ dt: Float, _ pointer: SIMD2<Float>?) {
        let h = layout.height, heavy = 5.6 * size
        wiped.withUnsafeMutableBufferPointer { cells in
            let keep = 1 - dt * 0.055
            for i in cells.indices { cells[i] *= keep }
        }
        if beads.count < target, random.chance(min(1, Float(target) * 0.16 * dt * speed)) { beads.append(makeBead()) }

        var i = 0
        while i < beads.count {
            var bead = beads[i]
            if !bead.isRunning {
                bead.radius += dt * 0.055 * size * speed * (0.4 + 0.12 * bead.seed)
                bead.isRunning = bead.radius > heavy * (0.75 + 0.05 * bead.seed)
                beads[i] = bead
                i += 1
                continue
            }
            bead.pause -= dt
            if bead.pause < 0 {
                // Mostly slow, sometimes stuck, sometimes in a rush.
                bead.pause = random.float(0.25...1.3)
                bead.seed = random.float(0...10)
            }
            let wish = (bead.seed < 2.5 ? 3 : bead.seed < 8 ? 24 : 62) * unit * speed * (bead.radius / heavy)
            bead.speed += (wish - bead.speed) * min(1, dt * 3.5)
            bead.y += bead.speed * dt
            bead.x += Noise.value(bead.y / (15 * unit) + bead.radius, seed: 3) * bead.speed * 0.32 * dt
            // It loses water to its track, and leaves small drops behind.
            bead.radius -= bead.speed * dt * 0.0075
            clean(bead.x, bead.y - bead.radius * 0.4, bead.radius * 0.95)
            if random.chance(min(1, bead.speed * dt * 0.045 / unit)), beads.count < Self.limit - 10 {
                beads.append(Bead(x: bead.x + random.float(-1.2...1.2) * unit, y: bead.y - bead.radius * 1.9, radius: random.float(0.7...1.7) * size, seed: random.float(0...10)))
            }
            var j = 0
            while j < beads.count {
                let other = beads[j], reach = bead.radius + other.radius * 0.75
                if j != i, abs(other.x - bead.x) < reach, abs(other.y - bead.y - bead.radius * 0.3) < reach, other.y > bead.y - bead.radius {
                    bead.radius = min(heavy * 1.7, sqrt(bead.radius * bead.radius + other.radius * other.radius * 0.55))
                    beads.swapAt(j, beads.count - 1)
                    beads.removeLast()
                    // The drop itself may just have moved to the free place.
                    if i == beads.count { i = j }
                    continue
                }
                j += 1
            }
            if bead.radius < heavy * 0.42 { bead.isRunning = false; bead.speed = 0 }
            if bead.y > h + bead.radius * 2.5 {
                beads.swapAt(i, beads.count - 1)
                beads.removeLast()
                continue
            }
            beads[i] = bead
            i += 1
        }
        wipe(pointer)
    }

    /// The pointer works like a fingertip: it clears the fog and gathers the drops it meets.
    private func wipe(_ pointer: SIMD2<Float>?) {
        defer { lastPointer = pointer }
        guard isWiping, let pointer else { return }
        let from = lastPointer ?? pointer, distance = simd_length(pointer - from), steps = min(24, Int(distance / (6 * unit)) + 1), reach = 11 * unit
        guard distance > 0.2 else { return }
        for s in 1...steps {
            let at = from + (pointer - from) * Float(s) / Float(steps)
            clean(at.x, at.y, reach)
        }
        let low = min(from.x, pointer.x) - reach, high = max(from.x, pointer.x) + reach
        beads.removeAll { $0.x > low && $0.x < high && abs($0.y - pointer.y) < reach }
        // What was gathered runs off now and then.
        if random.chance(min(0.3, distance / (90 * unit))), beads.count < Self.limit - 10 {
            beads.append(Bead(x: pointer.x, y: pointer.y + reach, radius: random.float(3...5.4) * size, seed: random.float(0...10), isRunning: random.chance(0.4)))
        }
    }

    private func clean(_ x: Float, _ y: Float, _ radius: Float) {
        let reach = radius + cell * 0.7
        let left = max(0, Int((x - reach) / cell - 0.5)), right = min(columns - 1, Int((x + reach) / cell + 0.5))
        let top = max(0, Int((y - reach) / cell - 0.5)), bottom = min(rows - 1, Int((y + reach) / cell + 0.5))
        guard left <= right, top <= bottom else { return }
        for row in top...bottom {
            for column in left...right {
                let d = SIMD2((Float(column) + 0.5) * cell - x, (Float(row) + 0.5) * cell - y)
                let amount = (1.25 - simd_length(d) / reach).clamped(to: 0...1)
                wiped[row * columns + column] = max(wiped[row * columns + column], amount)
            }
        }
    }

    func draw<Uniforms>(in frame: Frame, _ uniforms: Uniforms) {
        turn = (turn + 1) % buffers.count
        let buffer = buffers[turn], looks = buffer.contents().bindMemory(to: Look.self, capacity: Self.limit)
        var count = 0
        for bead in beads where count < Self.limit && !layout.isHidden(bead.x, margin: 12) {
            let rush = min(1, bead.speed / (40 * unit)), r = bead.radius
            looks[count] = Look(center: SIMD2(bead.x, bead.y - r * 0.5 * rush), halfSize: SIMD2(r * (0.94 - 0.08 * rush), r * (1.06 + 0.75 * rush)), seed: bead.isRunning ? 3 : bead.seed, tail: rush)
            count += 1
        }
        frame.instances(vertex: "rainBeadVertex", fragment: "rainBeadFragment", buffer, count: count, vertexCount: 4, uniforms)
    }
}
