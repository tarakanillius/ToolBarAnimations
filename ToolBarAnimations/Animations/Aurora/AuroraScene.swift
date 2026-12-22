import Metal
import simd

struct AuroraSettings: SceneSettings {
    enum Ground: String, Codable, CaseIterable {
        case mountains, forest, lake, none
    }

    var brightness = 0.6
    var height = 1.0
    var curtains = 3.0
    var folds = 0.8
    var rays = 0.75
    var speed = 1.0
    var pulses = 0.5
    var reactsToPointer = true

    var ground = Ground.mountains
    var trees = 0.6
    var peaks = 1.0
    var snow = 0.7
    var cabins = true

    var stars = 0.7
    var shootingStars = 0.5

    var low = RGBA(0.38, 1, 0.42)
    var mid = RGBA(0.1, 0.85, 0.62)
    var high = RGBA(0.58, 0.25, 0.9)
    var fringe = RGBA(1, 0.3, 0.65)
    var skyTop = RGBA(0.012, 0.025, 0.075)
    var skyLow = RGBA(0.03, 0.085, 0.14)
    var land = RGBA(0.72, 0.85, 1)
}

/// Northern lights over a winter panorama. Each curtain is a folded ribbon built by a vertex
/// shader, so light gathers in its folds the way it does in the sky.
final class AuroraScene: ToolbarScene {
    static let info = SceneInfo(id: "aurora", title: "Aurora", symbol: "sparkles", summary: "Curtains of northern light fold and flare over snowy mountains, with stars, cabins and a still lake.", opacity: 0.95)

    static var themes: [Theme<AuroraSettings>] {
        [
            Theme("Arctic green"),
            Theme("Magenta storm") {
                $0.low = RGBA(1, 0.32, 0.72)
                $0.mid = RGBA(0.86, 0.2, 0.85)
                $0.high = RGBA(0.36, 0.25, 1)
                $0.fringe = RGBA(0.45, 1, 0.75)
                $0.skyTop = RGBA(0.035, 0.012, 0.085)
                $0.skyLow = RGBA(0.12, 0.04, 0.17)
                $0.ground = .forest
                $0.trees = 0.95
                $0.peaks = 0.7
                $0.folds = 0.85
                $0.speed = 1.5
                $0.pulses = 0.9
                $0.curtains = 4
            },
            Theme("Blue hour") {
                $0.brightness = 0.42
                $0.low = RGBA(0.35, 1, 0.82)
                $0.mid = RGBA(0.2, 0.72, 0.95)
                $0.high = RGBA(0.4, 0.42, 1)
                $0.skyTop = RGBA(0.05, 0.12, 0.34)
                $0.skyLow = RGBA(0.5, 0.36, 0.42)
                $0.stars = 0.35
                $0.land = RGBA(0.42, 0.52, 0.72)
                $0.trees = 0.3
                $0.peaks = 1.25
                $0.snow = 0.95
                $0.curtains = 2
                $0.pulses = 0.2
            },
            Theme("Fjord reflection") {
                $0.ground = .lake
                $0.low = RGBA(0.45, 1, 0.45)
                $0.mid = RGBA(0.1, 0.9, 0.72)
                $0.high = RGBA(0.25, 0.4, 0.95)
                $0.skyTop = RGBA(0.01, 0.035, 0.08)
                $0.skyLow = RGBA(0.03, 0.12, 0.17)
                $0.peaks = 0.85
                $0.trees = 0.5
                $0.speed = 0.7
            },
            Theme("Solar storm") {
                $0.low = RGBA(1, 0.5, 0.25)
                $0.mid = RGBA(1, 0.14, 0.2)
                $0.high = RGBA(0.75, 0.05, 0.35)
                $0.fringe = RGBA(0.6, 1, 0.3)
                $0.skyTop = RGBA(0.05, 0.008, 0.03)
                $0.skyLow = RGBA(0.14, 0.035, 0.05)
                $0.land = RGBA(0.75, 0.6, 0.62)
                $0.height = 1.3
                $0.curtains = 3
                $0.brightness = 0.5
                $0.rays = 1
                $0.pulses = 1
                $0.speed = 1.3
                $0.peaks = 1.2
                $0.trees = 0.35
                $0.cabins = false
            },
            Theme("Pastel") {
                $0.ground = .lake
                $0.brightness = 0.5
                $0.low = RGBA(1, 0.72, 0.62)
                $0.mid = RGBA(0.98, 0.55, 0.8)
                $0.high = RGBA(0.55, 0.55, 1)
                $0.fringe = RGBA(1, 0.9, 0.6)
                $0.skyTop = RGBA(0.14, 0.13, 0.3)
                $0.skyLow = RGBA(0.42, 0.28, 0.42)
                $0.rays = 0.35
                $0.land = RGBA(0.5, 0.56, 0.75)
                $0.folds = 0.4
                $0.stars = 0.4
                $0.speed = 0.6
                $0.pulses = 0.15
                $0.trees = 0.7
                $0.peaks = 0.6
            },
            Theme("Only light") {
                $0.ground = .none
                $0.stars = 0.9
                $0.height = 1.25
                $0.low = RGBA(0.55, 1, 0.35)
                $0.mid = RGBA(0.2, 0.95, 0.5)
                $0.high = RGBA(0.95, 0.25, 0.6)
                $0.skyTop = RGBA(0.005, 0.01, 0.03)
                $0.skyLow = RGBA(0.01, 0.03, 0.05)
            },
        ]
    }

    static var controls: [ControlGroup<AuroraSettings>] {
        [
            ControlGroup("Lights", [
                .slider("Brightness", \.brightness, 0.1...1),
                .slider("Height", \.height, 0.4...2, .times),
                .slider("Curtains", \.curtains, 1...4, .whole),
                .slider("Folds", \.folds, 0...1),
                .slider("Rays", \.rays, 0...1),
            ]),
            ControlGroup("Movement", [
                .slider("Speed", \.speed, 0.1...3, .times),
                .slider("Brightening pulses", \.pulses, 0...1),
                .toggle("Pointer stirs the light", \.reactsToPointer),
            ]),
            ControlGroup("Landscape", [
                .choice("Ground", \.ground),
                .slider("Mountains", \.peaks, 0.3...1.5, .times).when { $0.ground != .none },
                .slider("Trees", \.trees, 0...1).when { $0.ground != .none },
                .slider("Snow", \.snow, 0...1).when { $0.ground != .none },
                .toggle("Cabins", \.cabins).when { $0.ground != .none },
            ]),
            ControlGroup("Sky", [
                .slider("Stars", \.stars, 0...1),
                .slider("Shooting stars", \.shootingStars, 0...1),
                .color("Upper sky", \.skyTop),
                .color("Horizon", \.skyLow),
            ]),
            ControlGroup("Colors", [
                .color("Lower edge", \.low),
                .color("Middle", \.mid),
                .color("Top", \.high),
                .color("Flare", \.fringe),
                .color("Snow", \.land),
            ]),
        ]
    }

    /// Must match AuroraUniforms in AuroraCommon.h.
    private struct Uniforms {
        var low, mid, high, fringe, skyTop, skyLow, land, lamp: SIMD4<Float>
        var meteor = SIMD4<Float>(0, 0, 1, 1)
        var flow: Float = 40, rays: Float = 0, pulse: Float = 0, twinkle: Float = 0
        var brightness, rayStrength, height, folds: Float
        var stars, horizon, water: Float
        var meteorLight: Float = 0
        var pulses, cabins, daylight, bend: Float
    }

    /// Must match AuroraLand in AuroraLand.metal.
    private struct Land: Equatable {
        var horizon, peaks, forest, water, snow, cabins: Float
    }

    /// Must match AuroraCurtain in AuroraSky.metal.
    private struct Curtain {
        var base, height, seed, light, fold, speed, hue: Float
        var padding: Float = 0
    }

    private var settings: AuroraSettings
    private let layout: Layout
    private var uniforms: Uniforms
    private var land: BakedPicture?
    private var landShape: Land?
    private let curtains: MTLBuffer
    private var random = Random(seed: 23)
    private var meteorAge: Float = 0
    private var meteorLife: Float = 1
    private var untilMeteor: Float = 5
    private var meteorPath = SIMD4<Float>.zero

    init(settings: AuroraSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        uniforms = Self.uniforms(settings, layout)
        // Far to near: small high folds first, then the great sheet in front.
        curtains = GPU.shared.makeBuffer([
            Curtain(base: 0.66, height: 0.95, seed: 1.3, light: 0.95, fold: 1, speed: 1, hue: 0.15),
            Curtain(base: 0.45, height: 0.6, seed: 7.9, light: 0.7, fold: 0.62, speed: 0.8, hue: 0.45),
            Curtain(base: 0.84, height: 0.75, seed: 4.2, light: 0.75, fold: 0.8, speed: 1.2, hue: -0.1),
            Curtain(base: 0.3, height: 0.8, seed: 12.7, light: 0.75, fold: 1.5, speed: 0.7, hue: 0.8),
        ])
        bakeLand()
    }

    func apply(_ settings: AuroraSettings) -> Bool {
        self.settings = settings
        var fresh = Self.uniforms(settings, layout)
        (fresh.flow, fresh.rays, fresh.pulse, fresh.twinkle) = (uniforms.flow, uniforms.rays, uniforms.pulse, uniforms.twinkle)
        (fresh.meteor, fresh.meteorLight) = (uniforms.meteor, uniforms.meteorLight)
        uniforms = fresh
        bakeLand()
        return true
    }

    private static func uniforms(_ s: AuroraSettings, _ layout: Layout) -> Uniforms {
        let height = layout.height
        let horizon: Float = switch s.ground {
        case .none: height + 4
        case .lake: height * 0.74
        case .mountains, .forest: height * 0.93
        }
        // Under black menu text the same sky becomes a pale winter morning.
        let day = layout.isDark ? 0 : 0.78
        let sky = { (color: RGBA) in color.mixed(with: RGBA(0.84, 0.91, 0.98), day).simd }
        return Uniforms(
            low: s.low.simd, mid: s.mid.simd, high: s.high.simd, fringe: s.fringe.simd,
            skyTop: sky(s.skyTop), skyLow: sky(s.skyLow), land: s.land.simd, lamp: RGBA(1, 0.66, 0.28).simd,
            brightness: Float(s.brightness) * 1.5, rayStrength: Float(s.rays), height: Float(s.height), folds: Float(s.folds),
            stars: Float(s.stars), horizon: horizon, water: s.ground == .lake ? 1 : 0,
            pulses: Float(s.pulses), cabins: s.cabins && s.ground != .none ? 1 : 0, daylight: Float(day), bend: s.reactsToPointer ? 1 : 0
        )
    }

    private func bakeLand() {
        guard settings.ground != .none else {
            land = nil
            landShape = nil
            return
        }
        let shape = Land(horizon: uniforms.horizon, peaks: Float(settings.peaks) * (settings.ground == .forest ? 0.7 : 1) * (layout.isPreview ? 1.5 : 1),
                         forest: Float(settings.trees), water: uniforms.water, snow: Float(settings.snow), cabins: uniforms.cabins)
        guard shape != landShape else { return }
        landShape = shape
        land = BakedPicture(width: layout.width, height: layout.height, scale: layout.scale) { $0.shader("auroraLandBake", shape) }
    }

    func step(_ dt: Float, _ input: SceneInput) {
        let speed = Float(settings.speed)
        uniforms.flow = (uniforms.flow + dt * 0.035 * speed).truncatingRemainder(dividingBy: 4_000)
        uniforms.rays = (uniforms.rays + dt * 0.5 * speed).truncatingRemainder(dividingBy: 4_000)
        uniforms.pulse = (uniforms.pulse + dt * 0.16 * speed).truncatingRemainder(dividingBy: 4_000)
        uniforms.twinkle = (uniforms.twinkle + dt).truncatingRemainder(dividingBy: 4_000)
        moveMeteor(dt)
    }

    private func moveMeteor(_ dt: Float) {
        guard settings.shootingStars > 0 else { return uniforms.meteorLight = 0 }
        untilMeteor -= dt
        if untilMeteor <= 0 {
            untilMeteor = random.float(6...26) / Float(settings.shootingStars * 1.6 + 0.2)
            meteorAge = 0
            meteorLife = random.float(0.7...1.3)
            let left = random.chance(0.5), travel = random.float(90...230) * layout.scale * (left ? 1 : -1)
            meteorPath = SIMD4(random.float(0.06...0.94) * layout.width, random.float(0.02...0.25) * layout.height, travel, abs(travel) * random.float(0.05...0.14))
        }
        meteorAge += dt
        let t = meteorAge / meteorLife
        guard t < 1 else { return uniforms.meteorLight = 0 }
        let path = SIMD2(meteorPath.z, meteorPath.w), head = SIMD2(meteorPath.x, meteorPath.y) + path * t
        let tail = path * -(0.05 + 0.3 * min(1, t * 2.5))
        uniforms.meteor = SIMD4(head.x, head.y, tail.x, tail.y)
        uniforms.meteorLight = min(1, t * 6) * (1 - t * t)
    }

    func draw(in frame: Frame) {
        let count = Int(settings.curtains.rounded())
        frame.shader("auroraSky", uniforms)
        curtainPass(frame, count, mirrored: false)
        if uniforms.water > 0 { curtainPass(frame, count, mirrored: true) }
        guard let land else { return }
        frame.bind(land)
        frame.shader("auroraGroundFragment", uniforms)
    }

    private func curtainPass(_ frame: Frame, _ count: Int, mirrored: Bool) {
        var pass = uniforms
        pass.water = mirrored ? 1 : 0
        frame.instances(vertex: "auroraCurtainVertex", fragment: "auroraCurtainFragment", curtains, count: count, vertexCount: 2_400, pass)
    }
}
