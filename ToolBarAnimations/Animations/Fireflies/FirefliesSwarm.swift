import Foundation
import simd

/// The fireflies. Each one drifts about and flashes at its own pace; with `unison` they listen
/// to each other until the whole forest blinks together.
@MainActor
struct FirefliesSwarm {
    enum Blink: String, Codable, CaseIterable, Sendable {
        case flash, glow, steady
    }

    enum Pointer: String, Codable, CaseIterable, Sendable {
        case attract, scatter, ignore
    }

    private struct Fly {
        var position: SIMD2<Float>, velocity = SIMD2<Float>.zero
        /// 0 is deep in the forest, 1 close by.
        var depth: Float
        var phase: Float, period: Float
        var seed: Float
        var home: SIMD2<Float>
        var color: SIMD4<Float>
        var light: Float = 0
    }

    /// Must match FirefliesLight in Fireflies.metal.
    struct Light {
        var color: SIMD4<Float>
        /// x, y, radius of the glow, size of the lamp
        var place: SIMD4<Float>
        /// radius of the light on its surroundings, strength
        var reach: SIMD4<Float>
    }

    private(set) var lights: [Light] = []
    /// How much light reaches the ground along the bar.
    private(set) var field: [Float]

    private let layout: Layout, unit: Float, settings: FirefliesSettings
    private var flies: [Fly] = []
    private var random = Random(seed: 53)
    private var clock: Float = 0
    private var chorus: Float = 0
    private static let chorusPeriod: Float = 2.6

    init(_ settings: FirefliesSettings, _ layout: Layout, unit: Float, bins: Int) {
        self.settings = settings
        self.layout = layout
        self.unit = unit
        field = [Float](repeating: 0, count: bins)
        let count = Int((Float(settings.amount) * layout.width / unit / 2_056 * 170).rounded(.up)) + (layout.isPreview ? Int(settings.amount * 9) : 0)
        for i in 0..<count {
            let depth = random.float().squareRoot()
            let home = SIMD2((Float(i) + random.float()) / Float(count) * layout.width, layout.height - random.float(8...31) * unit)
            let main = settings.light.mixed(with: settings.accent, Double(random.chance(Float(settings.variety)) ? random.float(0.7...1) : random.float(0...0.12)))
            flies.append(Fly(position: home, depth: depth, phase: random.float(), period: random.float(2.2...5) / Float(settings.pace),
                             seed: random.float(0...900), home: home, color: main.light()))
        }
        flies.sort { $0.depth < $1.depth }
    }

    mutating func step(_ dt: Float, _ pointer: SIMD2<Float>?) {
        clock += dt
        let common = Self.chorusPeriod / Float(settings.pace), unison = Float(settings.unison), u = unit
        chorus = (chorus + dt / common).truncatingRemainder(dividingBy: 1)
        for i in field.indices { field[i] = 0 }
        let bin = layout.width / Float(field.count - 1), reach = 15 * u, isPointed = settings.pointer != .ignore
        var flies = self.flies
        self.flies = []
        for i in flies.indices {
            var fly = flies[i]
            // Lazy loops around a place that itself wanders.
            let t = clock * 0.22 * Float(settings.speed), scale = (0.5 + 0.5 * fly.depth) * u * Float(settings.speed)
            var goal = SIMD2(Noise.value(t * 1.7 + fly.seed), Noise.value(t * 2.1 + fly.seed + 300) * 0.55) * 24 * scale
            goal += (fly.home - fly.position) * 0.10
            if isPointed, let pointer {
                let way = pointer - fly.position, distance = max(1, simd_length(way))
                if distance < 70 * u {
                    let pull = 1 - distance / (70 * u)
                    if settings.pointer == .attract {
                        // They circle around the pointer instead of crowding onto it.
                        goal += (way / distance * (distance - 11 * u) * 1.6 + SIMD2(-way.y, way.x) / distance * 12 * u) * pull
                    } else {
                        goal -= way / distance * 90 * u * pull * pull
                    }
                }
            }
            fly.velocity += (goal - fly.velocity) * min(1, 2.2 * dt)

            let period = fly.period + (common - fly.period) * unison
            fly.phase += dt / period
            if unison > 0 {
                // The chorus runs through the forest as a wave.
                var lag = chorus - fly.position.x / layout.width * 0.9 - fly.phase
                lag -= lag.rounded()
                fly.phase += lag * unison * 1.6 * dt
            }
            fly.phase -= fly.phase.rounded(.down)
            fly.light = light(fly.phase * period, fly.phase)
            // Many species climb while they flash.
            fly.position += (fly.velocity - SIMD2(0, settings.blink == .flash ? fly.light * 7 * scale : 0)) * dt
            fly.position.y = fly.position.y.clamped(to: 3 * u...max(4 * u, layout.height - 3 * u))

            if fly.light > 0.03, fly.depth > 0.3 {
                let height = (layout.height - fly.position.y) / (20 * u), strength = fly.light * exp(-height * height) * fly.depth * Float(settings.reach)
                let first = max(0, Int((fly.position.x - reach * 1.6) / bin)), last = min(field.count - 1, Int((fly.position.x + reach * 1.6) / bin) + 1)
                if first <= last {
                    for k in first...last {
                        let d = (Float(k) * bin - fly.position.x) / reach
                        field[k] += strength * exp(-2.4 * d * d)
                    }
                }
            }
            flies[i] = fly
        }
        self.flies = flies
    }

    private func light(_ seconds: Float, _ phase: Float) -> Float {
        switch settings.blink {
        // Lights up at once and dies away slowly.
        case .flash: seconds < 0.14 ? seconds / 0.14 : exp(-(seconds - 0.14) * 1.9)
        case .glow: pow(0.5 - 0.5 * cos(phase * 2 * .pi), 2)
        case .steady: 0.85 + 0.15 * sin(phase * 2 * .pi)
        }
    }

    mutating func prepare() {
        lights.removeAll(keepingCapacity: true)
        let size = Float(settings.size), reach = Float(settings.reach)
        for fly in flies where fly.light > 0.012 && !layout.isHidden(fly.position.x, margin: 24 * unit) {
            let near = 0.35 + 0.65 * fly.depth
            lights.append(Light(color: fly.color * fly.light * (0.45 + 0.55 * fly.depth),
                                place: SIMD4(fly.position.x, fly.position.y, 11 * near * size * unit, 0.95 * near * size * unit),
                                reach: SIMD4((10 + 11 * fly.depth) * unit * (0.6 + 0.4 * reach), reach * 1.2, 0, 0)))
        }
    }
}
