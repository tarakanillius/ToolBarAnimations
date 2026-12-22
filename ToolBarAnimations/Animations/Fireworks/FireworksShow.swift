import Foundation
import simd

/// Decides what is launched when. A show breathes: single shells, a quiet pause, a pair or a
/// volley, and now and then a finale. The sparks themselves are computed on the GPU.
struct FireworksShow {
    /// Same order as FireworksKind in FireworksSparks.metal.
    enum Kind: Int { case peony, chrysanthemum, willow, palm, ring, crackle, heart, multi, bees, rising, fountain }

    /// Must match FireworksBurst in FireworksSparks.metal.
    struct Burst {
        var colorA, colorB: SIMD4<Float>
        var center, origin: SIMD2<Float>
        var age, life, radius, gravity: Float
        var drag, trail, size, seed: Float
        var kind, wind, water, cover: Float
        var count, glitter, turn: Float
        var ripple: Float = 0
    }

    /// A shell from launch to the last spark.
    struct Shell {
        var burst: Burst
        /// Seconds since launch; negative while it waits its turn.
        var age: Float
        var rise: Float
        /// How long its smoke stays.
        static let smokeTime: Float = 7
        var hasOpened: Bool { age >= rise }
        var burstAge: Float { age - rise }
        var isDone: Bool { burstAge > max(burst.life, burst.kind == Float(Kind.fountain.rawValue) ? 0 : Self.smokeTime) }

        /// Light the burst still gives, 0...1.
        var light: Float {
            guard hasOpened, burstAge < burst.life else { return 0 }
            let t = burstAge / burst.life
            return (0.7 * (1 - t * t) + 0.5 * exp(-burstAge * 5)) * min(1, burstAge * 20)
        }
    }

    private(set) var shells: [Shell] = []
    private let settings: FireworksSettings
    private let bar: SIMD2<Float>
    private let notch: ClosedRange<Float>?
    private let ground: Float
    private let water: Float
    private let cover: Float
    private let palette: [RGBA]
    private var random = Random(seed: 31)
    private var untilNext: Float = 0.4
    private var untilFinale: Float = 38
    private var finaleLeft = 0
    private var lastPlace: Float = 0.5
    /// The GPU loops over every burst for each pixel, so their number is limited.
    static let limit = 24

    init(_ settings: FireworksSettings, bar: SIMD2<Float>, notch: ClosedRange<Float>?, ground: Float, hasWater: Bool, cover: Float) {
        self.settings = settings
        self.bar = bar
        self.notch = notch
        self.ground = ground
        water = hasWater ? ground : 0
        self.cover = cover
        palette = [settings.first, settings.second, settings.third, settings.fourth, settings.fifth]
    }

    mutating func step(_ dt: Float, pointer: SIMD2<Float>?) {
        let dt = dt * Float(settings.pace)
        for i in shells.indices { shells[i].age += dt }
        shells.removeAll { $0.isDone }
        untilNext -= dt
        untilFinale -= dt
        if settings.finales, untilFinale <= 0 {
            finaleLeft = 9 + Int(Float(settings.amount) * 10)
            untilFinale = random.float(55...85)
            untilNext = 0
        }
        guard untilNext <= 0 else { return }
        if finaleLeft > 0 {
            finaleLeft -= 1
            launch(pointer, grand: true)
            untilNext = finaleLeft == 0 ? random.float(4...6) : random.float(0.22...0.55)
        } else {
            planCalm(pointer)
        }
    }

    private mutating func planCalm(_ pointer: SIMD2<Float>?) {
        let amount = Float(settings.amount), gap = (0.24 + 1.7 * pow(1 - amount, 2)) * max(1, min(2.5, 1_300 / bar.x))
        untilNext = gap * random.float(0.6...1.5)
        if random.chance(0.1 * Float(settings.quiet)) { untilNext += random.float(2...5) * Float(settings.quiet) }
        switch random.float() {
        case ..<0.68:
            launch(pointer)
        case ..<0.9:
            // Two shells that open together, side by side.
            lastPlace = (lastPlace + 0.618).truncatingRemainder(dividingBy: 1)
            let first = lastPlace, delay = random.float(0...0.25)
            launch(pointer, at: first)
            launch(pointer, at: first + random.float(50...110) / bar.x * (first > 0.5 ? -1 : 1), delay: delay)
        default:
            fountains()
        }
    }

    /// A short row of fountains on the roofs or the water.
    private mutating func fountains() {
        let middle = visible(random.float(0.05...0.95)), color = palette[random.int(0..<palette.count)]
        for i in -1...1 {
            var burst = makeBurst(.fountain, at: SIMD2(middle + Float(i) * 17, ground - 1), color, color.mixed(with: .white, 0.6))
            burst.origin = burst.center
            burst.radius = random.float(10...13) * bar.y / 39
            burst.life = 4.5
            add(Shell(burst: burst, age: -0.3 * Float(abs(i)), rise: 0))
        }
    }

    private mutating func launch(_ pointer: SIMD2<Float>?, grand: Bool = false, at share: Float? = nil, delay: Float = 0) {
        // Steps of the golden ratio visit the whole bar evenly without a visible order.
        if share == nil { lastPlace = (lastPlace + 0.618 + random.float(-0.09...0.09)).truncatingRemainder(dividingBy: 1) }
        let place = share ?? lastPlace
        var x = visible(place)
        if let pointer, settings.followsPointer, random.chance(0.7) { x = pointer.x + random.float(-45...45) }

        let kind = pickKind(grand), unit = bar.y / 39
        let lowest = ground * 0.52, highest = ground * 0.16
        var y = lowest + (highest - lowest) * Float(settings.height) + random.float(-4...4) * unit
        if kind == .willow || kind == .palm { y -= 3 * unit }
        let a = palette[random.int(0..<palette.count)], other = palette[random.int(0..<palette.count)]
        var burst = makeBurst(kind, at: SIMD2(x, y), a, random.chance(0.45) ? a : other)
        if grand { burst.radius *= 1.12 }
        burst.origin = SIMD2(x + random.float(-10...10), ground - 1.5)
        add(Shell(burst: burst, age: -delay, rise: random.float(0.95...1.35)))
    }

    private func visible(_ share: Float) -> Float {
        let x = min(max(share, 0.02), 0.98) * bar.x
        guard let notch, notch.contains(x) else { return x }
        return x < (notch.lowerBound + notch.upperBound) / 2 ? notch.lowerBound - 25 : notch.upperBound + 25
    }

    private mutating func add(_ shell: Shell) {
        // Old smoke makes room for new shells.
        if shells.count >= Self.limit, let old = shells.firstIndex(where: { $0.burstAge > $0.burst.life }) { shells.remove(at: old) }
        guard shells.count < Self.limit else { return }
        shells.append(shell)
    }

    private mutating func pickKind(_ grand: Bool) -> Kind {
        let kinds: [Kind] = switch settings.style {
        case .mixed: [.peony, .peony, .chrysanthemum, .chrysanthemum, .willow, .palm, .ring, .crackle, .multi, .bees, .heart]
        case .classic: [.peony, .chrysanthemum, .chrysanthemum, .ring, .palm, .willow]
        case .willows: [.willow, .willow, .palm, .chrysanthemum, .multi]
        case .shapes: [.ring, .ring, .heart, .heart, .bees, .peony, .multi]
        case .crackling: [.crackle, .crackle, .chrysanthemum, .multi, .willow]
        }
        if grand, random.chance(0.3) { return .chrysanthemum }
        return kinds[random.int(0..<kinds.count)]
    }

    private mutating func makeBurst(_ kind: Kind, at center: SIMD2<Float>, _ a: RGBA, _ b: RGBA) -> Burst {
        let unit = bar.y / 39, size = Float(settings.size), trails = Float(settings.trails)
        // Life, reach, gravity, drag, trail seconds, star size, number of stars.
        let shape: (Float, Float, Float, Float, Float, Float, Float) = switch kind {
        case .peony: (2.3, 24, 9, 2.6, 0.2, 0.72, 128)
        case .chrysanthemum: (2.7, 27, 8, 2.2, 0.7, 0.55, 130)
        case .willow: (4.2, 27, 10, 1.9, 1.7, 0.45, 104)
        case .palm: (3.1, 28, 12, 1.9, 0.85, 0.72, 66)
        case .ring: (2.4, 21, 7, 2.6, 0.2, 0.72, 60)
        case .crackle: (2.9, 25, 8, 2.5, 0.45, 0.55, 120)
        case .heart: (2.7, 16, 5, 2.8, 0.14, 0.75, 46)
        case .multi: (2.6, 30, 8, 2.4, 0.3, 0.55, 99)
        case .bees: (2.8, 19, 6, 2.6, 0.45, 0.56, 48)
        case .rising: (1.2, 0, 0, 1, 0.16, 0.6, 20)
        case .fountain: (4.5, 11, 0, 1, 0.12, 0.42, 60)
        }
        let isGold = kind == .willow || kind == .palm
        let warm = RGBA(1, 0.78, 0.42)
        let start = isGold ? a.mixed(with: warm, 0.45) : a, end = kind == .willow ? a.mixed(with: RGBA(1, 0.5, 0.16), 0.5) : b
        let wide = random.float(0.82...1.18) * size * unit
        return Burst(
            colorA: start.simd, colorB: end.simd, center: center, origin: center,
            age: 0, life: shape.0 * random.float(0.92...1.1), radius: shape.1 * wide, gravity: shape.2 * Float(settings.gravity) * unit,
            drag: shape.3, trail: shape.4 * trails * 1.6, size: shape.5 * max(0.8, min(1.3, sqrt(size))) * unit, seed: random.float(0...90),
            kind: Float(kind.rawValue), wind: Float(settings.wind) * 5 * unit, water: water, cover: cover,
            count: shape.6, glitter: kind == .heart || kind == .ring ? 0 : Float(settings.glitter), turn: random.float(-0.7...0.7)
        )
    }
}
