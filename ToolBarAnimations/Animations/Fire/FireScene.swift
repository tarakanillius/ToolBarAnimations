import Metal
import simd

/// Fire along the lower edge of the menu bar. Flames are sheets of rising noise colored by heat;
/// logs, coals and trees are painted once and lit again every frame by the fire's own light.
final class FireScene: ToolbarScene {
    static let info = SceneInfo(id: "fire", title: "Fire", symbol: "flame", summary: "A crackling campfire with glowing logs and sparks. Also embers, a gas burner, witchfire and a row of candles.", opacity: 0.95)

    /// Must match FireUniforms in FireCommon.h.
    private struct Uniforms {
        var core, middle, edge, night: SIMD4<Float>
        var rise: Float = 0, flicker: Float = 0, time: Float = 0
        var wind, height, bed, turbulence, brightness: Float
        var smoke, glow, fuel, backdrop: Float
        var daylight, stir, heat, gaps: Float
        var crack = SIMD2<Float>(0, 100)
    }

    /// Must match FireBed in FireBed.metal.
    private struct Bed: Equatable {
        var level, fuel, seed: Float
    }

    /// Must match FireSpark in FireFlames.metal.
    private struct Spark {
        var x, period, delay, size, seed, speed: Float
    }

    /// Must match FireCandle in FireCandles.metal.
    private struct Candle {
        var wax: SIMD4<Float>
        var x, foot, wide, tall, seed, lean, flame: Float
        var padding: Float = 0
    }

    private let settings: FireSettings
    private let layout: Layout
    private var uniforms: Uniforms
    private let noise = BakedPicture(width: 512, height: 512, scale: 1) { $0.shader("fireNoiseBake", SIMD4<Float>.zero) }
    private var bed: BakedPicture?
    private var trees: BakedPicture?
    private let sparks: MTLBuffer, sparkCount: Int
    private let candles: MTLBuffer, candleCount: Int
    private var random = Random(seed: 11)
    private var nextCrack: Float = 5

    init(settings: FireSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        let bar = SIMD2(layout.points, layout.height / layout.scale), unit = bar.y / 39
        // Points from the top to the foot of the flames.
        let foot: Float = switch settings.fuel {
        case .logs: bar.y - 7 * unit
        case .coals: bar.y - 11 * unit
        case .gas: bar.y - 9 * unit
        case .candles: bar.y - 4 * unit
        case .none: bar.y + 1
        }
        let tall = Float(settings.flames)
        uniforms = Uniforms(
            core: settings.core.simd, middle: settings.middle.simd, edge: settings.edge.simd, night: settings.night.simd,
            wind: Float(settings.wind),
            height: settings.fuel == .candles ? 0.7 + 0.6 * tall : settings.fuel == .gas ? (6 + 24 * tall) * unit : tall * 38 * unit,
            bed: foot, turbulence: Float(settings.turbulence), brightness: Float(settings.brightness),
            smoke: settings.fuel == .gas || settings.fuel == .candles ? 0 : Float(settings.smoke), glow: Float(settings.glow),
            fuel: Float(FireSettings.Fuel.allCases.firstIndex(of: settings.fuel) ?? 0),
            backdrop: settings.backdrop == .forest ? 2 : settings.backdrop == .dark ? 1 : 0,
            daylight: layout.isDark ? 0 : settings.backdrop == .clear ? 1 : 0.9, stir: settings.stirs ? 1 : 0,
            heat: Float(settings.heat), gaps: settings.fuel == .logs ? 0.12 : 0.3
        )
        let shape = Bed(level: foot, fuel: settings.fuel == .coals ? 1 : 0, seed: 3)
        if settings.fuel == .logs || settings.fuel == .coals {
            bed = BakedPicture(width: layout.width, height: layout.height, scale: layout.scale) { $0.shader("fireBedBake", shape) }
        }
        if settings.backdrop == .forest {
            trees = BakedPicture(width: layout.width, height: layout.height, scale: layout.scale) { $0.shader("fireBackdropBake", shape) }
        }

        var random = Random(seed: 6)
        let flying = (0..<Int((bar.x * 0.16 + 8) * Float(settings.sparks))).map { _ in
            let power = pow(random.float(), 3)
            return Spark(x: random.float(), period: random.float(1.6...4.4), delay: random.float(), size: (0.26 + 0.55 * power) * Float(settings.sparkSize) * unit,
                         seed: random.float(), speed: random.float(9...19) * unit)
        }
        (sparks, sparkCount) = (GPU.shared.makeBuffer(flying), flying.count)
        let row = settings.fuel == .candles ? Self.makeCandles(settings, bar, foot, unit, layout.isPreview, &random) : []
        (candles, candleCount) = (GPU.shared.makeBuffer(row), row.count)
        // Different clocks start apart, so the fire is already moving in all its rhythms.
        uniforms.rise = 20
        uniforms.flicker = 37
    }

    /// Candles stand in loose groups, small ones in front of tall ones.
    private static func makeCandles(_ settings: FireSettings, _ bar: SIMD2<Float>, _ foot: Float, _ unit: Float, _ isPreview: Bool, _ random: inout Random) -> [Candle] {
        var candles: [Candle] = []
        let gap = 62 - 44 * Float(settings.candles)
        var x = gap * 0.4
        while x < bar.x {
            for i in 0..<random.int(1..<4) {
                let isWide = random.chance(0.3), tone = random.float(-0.05...0.05)
                let wax = settings.wax.mixed(with: random.chance(0.18) ? RGBA(0.72, 0.16, 0.13) : settings.wax, 0.85)
                candles.append(Candle(
                    wax: wax.simd * (1 + tone), x: x + Float(i) * random.float(8.5...11) * unit, foot: foot + random.float(0.4...2.4) * unit,
                    wide: (isWide ? random.float(2.9...3.9) : random.float(1.6...2.3)) * unit, tall: random.float(4.5...14.5) * unit,
                    seed: random.float(), lean: 0, flame: random.float(6.4...8.4) * unit
                ))
            }
            x += gap * random.float(0.75...1.5) + 12 * unit
        }
        return candles.sorted { $0.foot < $1.foot }
    }

    func step(_ dt: Float, _ input: SceneInput) {
        let speed = Float(settings.speed)
        // The noise picture repeats every eight cells, so these large steps back are invisible.
        uniforms.rise = (uniforms.rise + dt * 1.15 * speed).truncatingRemainder(dividingBy: 3_200)
        uniforms.flicker = (uniforms.flicker + dt * speed).truncatingRemainder(dividingBy: 7_200)
        uniforms.time = (uniforms.time + dt).truncatingRemainder(dividingBy: 7_200)
        guard settings.fuel == .logs || settings.fuel == .coals, settings.sparks > 0 else { return }
        uniforms.crack.y += dt
        nextCrack -= dt
        if nextCrack <= 0 {
            nextCrack = random.float(9...26)
            uniforms.crack = SIMD2(random.float(0...layout.points), 0)
        }
    }

    func draw(in frame: Frame) {
        frame.bind(noise, trees ?? noise)
        if settings.backdrop != .clear { frame.shader("fireBackdrop", uniforms) }
        switch settings.fuel {
        case .gas:
            frame.shader("fireGas", uniforms)
            // 24 flames on every burner, one burner each 112 points: see FireGas.metal.
            let jets = (Int(layout.points / 112) + 1) * 24
            frame.instances(vertex: "fireJetVertex", fragment: "fireJetFragment", candles, count: jets, vertexCount: 4, uniforms)
        case .candles:
            frame.shader("fireTable", uniforms)
            frame.encoder.setFragmentBuffer(candles, offset: 0, index: 2)
            frame.instances(vertex: "fireCandleVertex", fragment: "fireCandleFragment", candles, count: candleCount, vertexCount: 4, uniforms)
        case .logs, .coals, .none:
            // Flames rise from behind the logs, which stay dark against them.
            frame.shader("fireFlames", uniforms)
            if let bed {
                frame.bind(noise, bed)
                frame.shader("fireBed", uniforms)
            }
        }
        frame.instances(vertex: "fireSparkVertex", fragment: "fireSparkFragment", sparks, count: sparkCount, vertexCount: 4, uniforms)
        if uniforms.crack.y < 2 {
            frame.instances(vertex: "fireCrackVertex", fragment: "fireSparkFragment", sparks, count: 46, vertexCount: 4, uniforms)
        }
    }
}
