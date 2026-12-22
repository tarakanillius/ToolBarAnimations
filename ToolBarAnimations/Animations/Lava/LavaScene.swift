import Foundation
import simd

struct LavaSettings: SceneSettings {
    enum Style: String, Codable, CaseIterable { case wax, molten, chrome, ink, bubbles }
    enum Touch: String, Codable, CaseIterable { case attract, push, ignore }

    var style = Style.wax
    var amount = 0.5
    var size = 1.0
    var speed = 1.0
    var tension = 0.5
    var turbulence = 0.4
    var touch = Touch.attract
    var pools = true
    var background = true
    var particles = true
    var glow = 0.6
    var gloss = 0.6
    var rim = 0.6
    var hot = RGBA(1, 0.58, 0.12)
    var cool = RGBA(0.86, 0.07, 0.2)
    var edge = RGBA(1, 0.45, 0.75)
    var liquid = RGBA(0.2, 0.03, 0.3)
}

/// Fluid blobs that warm up below, rise, cool down and sink. They pull together where they
/// touch, so they merge and pinch off like wax; each style lights the same fluid differently.
final class LavaScene: ToolbarScene {
    typealias Settings = LavaSettings

    static let info = SceneInfo(id: "lava", title: "Lava", symbol: "drop.halffull",
                                summary: "Slow glowing fluid that rises, merges and splits: wax, molten rock, mercury, ink or soap. Your pointer draws it in.", opacity: 0.95)

    static var themes: [Theme<LavaSettings>] {
        [
            Theme("Classic lamp"),
            Theme("Molten rock") {
                $0.style = .molten
                $0.hot = RGBA(1, 0.72, 0.22)
                $0.cool = RGBA(0.86, 0.13, 0.02)
                $0.edge = RGBA(0.36, 0.42, 0.55)
                $0.liquid = RGBA(0.1, 0.085, 0.085)
            },
            Theme("Mercury") {
                $0.style = .chrome
                $0.amount = 0.6
                $0.pools = false
                $0.hot = RGBA(0.93, 0.96, 1)
                $0.cool = RGBA(0.1, 0.14, 0.22)
                $0.edge = RGBA(0.45, 0.72, 1)
                $0.liquid = RGBA(0.05, 0.06, 0.09)
            },
            Theme("Ink in water") {
                $0.style = .ink
                $0.touch = .push
                $0.hot = RGBA(0.98, 0.3, 0.5)
                $0.cool = RGBA(0.12, 0.3, 0.95)
                $0.edge = RGBA(0.2, 0.9, 0.85)
                $0.liquid = RGBA(0.02, 0.04, 0.1)
            },
            Theme("Soap bubbles") {
                $0.style = .bubbles
                $0.amount = 0.65
                $0.pools = false
                $0.touch = .push
                $0.hot = RGBA(1, 0.62, 0.8)
                $0.cool = RGBA(0.4, 0.75, 1)
                $0.edge = RGBA(0.85, 0.95, 1)
                $0.liquid = RGBA(0.06, 0.05, 0.14)
            },
            Theme("Lagoon lamp") {
                $0.size = 1.45
                $0.speed = 0.7
                $0.amount = 0.35
                $0.tension = 0.85
                $0.hot = RGBA(0.16, 0.8, 0.6)
                $0.cool = RGBA(0.02, 0.45, 0.75)
                $0.edge = RGBA(0.6, 0.95, 1)
                $0.liquid = RGBA(0.02, 0.1, 0.24)
            },
            Theme("Liquid gold") {
                $0.style = .chrome
                $0.amount = 0.75
                $0.size = 0.85
                $0.tension = 0.8
                $0.hot = RGBA(1, 0.8, 0.42)
                $0.cool = RGBA(0.3, 0.1, 0.03)
                $0.edge = RGBA(1, 0.55, 0.25)
                $0.liquid = RGBA(0.09, 0.03, 0.05)
            },
        ]
    }

    static var controls: [ControlGroup<LavaSettings>] {
        let hasBlobs: (LavaSettings) -> Bool = { $0.style != .molten && $0.style != .ink }
        return [
            ControlGroup("Fluid", [
                .choice("Style", \.style),
                .slider("Amount", \.amount, 0.05...1),
                .slider("Size", \.size, 0.5...1.8, .times),
                .slider("Surface tension", \.tension, 0...1).when(hasBlobs),
                .toggle("Pools at top and bottom", \.pools).when(hasBlobs),
            ]),
            ControlGroup("Motion", [
                .slider("Speed", \.speed, 0.2...3, .times, curve: 1.5),
                .slider("Turbulence", \.turbulence, 0...1),
                .choice("Pointer", \.touch),
            ]),
            ControlGroup("Light", [
                .slider("Glow", \.glow, 0...1),
                .slider("Gloss", \.gloss, 0...1),
                .slider("Rim light", \.rim, 0...1),
                .toggle("Bubbles and sparks", \.particles).when { $0.style != .chrome && $0.style != .ink },
                .toggle("Fill the background", \.background).when(hasBlobs),
            ]),
            ControlGroup("Colors", [
                .color("Hot", \.hot),
                .color("Cool", \.cool),
                .color("Edge", \.edge),
                .color("Background", \.liquid),
            ]),
        ]
    }

    private struct Blob {
        var x: Float, y: Float
        var vx: Float = 0, vy: Float = 0
        var radius: Float
        /// 1 is hot and rises, 0 is cold and sinks.
        var heat: Float
        /// Where it belongs, so the fluid stays spread over the bar.
        var home: Float
        var phase: Float
    }

    private struct Mote {
        var x: Float, y: Float
        var size: Float, speed: Float
        var phase: Float, life: Float
    }

    /// Must match LavaUniforms in Lava.metal and LavaFlowUniforms in LavaFlow.metal.
    private struct Uniforms {
        var hot: SIMD4<Float>, cool: SIMD4<Float>, edge: SIMD4<Float>, liquid: SIMD4<Float>
        /// Pointer x, and how strongly it warms (or, below 0, parts) the fluid.
        var touch: SIMD2<Float>
        var clock: Float, threshold: Float
        var glow: Float, gloss: Float, rim: Float
        var pools: Float, background: Float, size: Float
        var turbulence: Float
        var bin: Float
        var bins: Int32
    }

    private var settings: LavaSettings
    private let layout: Layout
    private var random = Random(seed: 77)
    private var blobs: [Blob] = []
    private var motes: [Mote] = []
    private var clock: Float = 40
    private var touch = SIMD2<Float>(-1e5, 0)
    private var touchStrength: Float = 0
    private let bin: Float
    private let bins: Int

    init(settings: LavaSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        bin = max(16, layout.height * 0.8)
        bins = Int(layout.width / bin) + 1
        fill()
        for _ in 0..<240 { move(1 / 12, nil) }
    }

    func apply(_ settings: LavaSettings) -> Bool {
        let old = self.settings
        guard old.amount == settings.amount, old.size == settings.size, old.style == settings.style, old.particles == settings.particles else { return false }
        self.settings = settings
        return true
    }

    private func fill() {
        let h = layout.height, crowd: Float = layout.isPreview ? 1.7 : 1.1
        let count = max(1, Int(layout.width / h * (0.35 + 1.15 * Float(settings.amount)) * crowd))
        let step = layout.width / Float(count)
        for i in 0..<count {
            let home = (Float(i) + random.float(0.05...0.95)) * step
            // Mostly small drops and a few large ones.
            let radius = h * (0.14 + 0.26 * pow(random.float(), 1.8)) * Float(settings.size)
            blobs.append(Blob(x: home, y: random.float(0.1...0.9) * h, radius: radius, heat: random.float(), home: home, phase: random.float(0...100)))
        }
        guard settings.particles, settings.style != .ink, settings.style != .chrome else { return }
        let motesPerHeight: Float = settings.style == .molten ? 1.7 : 1.1
        for _ in 0..<Int(layout.width / h * motesPerHeight) { motes.append(makeMote(anywhere: true)) }
    }

    private func makeMote(anywhere: Bool) -> Mote {
        let h = layout.height
        return Mote(x: random.float() * layout.width, y: anywhere ? random.float() * h : h * random.float(0.7...1.05),
                    size: (0.35 + 1.1 * pow(random.float(), 3)) * layout.scale, speed: h * random.float(0.06...0.2),
                    phase: random.float(0...6.28), life: anywhere ? random.float(0.1...1) : 1)
    }

    func step(_ dt: Float, _ input: SceneInput) {
        move(dt * Float(settings.speed), input.pointer)
        let target: Float = input.pointer == nil || settings.touch == .ignore ? 0 : 1
        touchStrength += (target - touchStrength) * min(1, dt * 3)
        if let pointer = input.pointer { touch = pointer }
    }

    private func move(_ dt: Float, _ pointer: SIMD2<Float>?) {
        clock += dt
        if clock > 7200 { clock -= 7200 }
        moveBlobs(dt, pointer)
        moveMotes(dt)
    }

    private func moveBlobs(_ dt: Float, _ pointer: SIMD2<Float>?) {
        let h = layout.height, floats = settings.style == .chrome || settings.style == .bubbles
        let buoyancy = h * (floats ? 0.035 : 0.09), wander = h * (0.02 + 0.1 * Float(settings.turbulence))
        let pull: Float = settings.touch == .attract ? 1 : settings.touch == .push ? -1.6 : 0
        let stickiness = h * 0.09 * (0.4 + Float(settings.tension)), speed = max(0.3, Float(settings.speed))
        var blobs = self.blobs
        self.blobs = []
        for i in blobs.indices {
            var blob = blobs[i]
            // The lamp heats from below; big drops change temperature slowly.
            let level = blob.y / h, rate = 0.04 * h / blob.radius
            if level > 0.72 { blob.heat += (1.1 - blob.heat) * rate * dt } else if level < 0.3 { blob.heat += (-0.1 - blob.heat) * rate * dt }
            var ax = (blob.home - blob.x) * 0.012, ay = -(blob.heat - 0.5) * buoyancy
            ax += Noise.value(clock * 0.09 + blob.phase, seed: 5) * wander * 0.7
            ay += Noise.value(clock * 0.13 + blob.phase, seed: 9) * wander * 0.35
            // Neighbors touching at the rim pull together; overlapping centers push apart.
            for j in max(0, i - 2)..<min(blobs.count, i + 3) where j != i {
                let d = SIMD2(blobs[j].x - blob.x, blobs[j].y - blob.y)
                let distance = simd_length(d) + 0.01, touching = blob.radius + blobs[j].radius
                guard distance < touching * 1.25 else { continue }
                let force = (distance / touching - 0.75) * stickiness
                ax += d.x / distance * force
                ay += d.y / distance * force
            }
            if let pointer, pull != 0 {
                let d = pointer - SIMD2(blob.x, blob.y), distance = simd_length(d) + 1, reach = h * 1.7
                if distance < reach {
                    let force = pull * (1 - distance / reach) * h * 0.9 / speed
                    ax += d.x / distance * force
                    ay += d.y / distance * force
                }
            }
            blob.vx = (blob.vx + ax * dt) * (1 - 0.35 * dt)
            blob.vy = (blob.vy + ay * dt) * (1 - 0.35 * dt)
            blob.x += blob.vx * dt
            blob.y += blob.vy * dt
            let margin = floats ? h * 0.2 : h * 0.02
            if blob.y < margin { blob.vy += (margin - blob.y) * 0.9 * dt } else if blob.y > h - margin { blob.vy += (h - margin - blob.y) * 0.9 * dt }
            blob.y = blob.y.clamped(to: -h...2 * h)
            blobs[i] = blob
        }
        self.blobs = blobs
    }

    private func moveMotes(_ dt: Float) {
        let h = layout.height, isSpark = settings.style == .molten
        for i in motes.indices {
            var mote = motes[i]
            mote.phase += dt * (isSpark ? 3 : 1.6)
            mote.y -= mote.speed * dt * (isSpark ? 0.4 + 0.9 * mote.life : 1)
            mote.x += (sin(mote.phase) * 0.05 + (isSpark ? 0.12 : 0)) * h * dt
            if isSpark { mote.life -= dt * 0.22 }
            if mote.y < -4 || mote.life <= 0 { mote = makeMote(anywhere: false) }
            motes[i] = mote
        }
    }

    func draw(in frame: Frame) {
        let fragment = switch settings.style {
        case .wax: "lavaWax"
        case .molten: "lavaMolten"
        case .chrome: "lavaChrome"
        case .ink: "lavaInk"
        case .bubbles: "lavaBubbles"
        }
        frame.shader(fragment, Uniforms(
            hot: settings.hot.simd, cool: settings.cool.simd, edge: settings.edge.simd, liquid: settings.liquid.simd,
            touch: SIMD2(touch.x, touchStrength * (settings.touch == .push ? -1 : 1)),
            clock: clock, threshold: 0.42 - 0.24 * Float(settings.tension),
            glow: Float(settings.glow), gloss: Float(settings.gloss), rim: Float(settings.rim),
            pools: settings.pools ? 1 : 0, background: settings.background ? 1 : 0, size: Float(settings.size),
            turbulence: Float(settings.turbulence), bin: bin, bins: Int32(bins)
        ), data: field())
        drawMotes(in: frame)
    }

    /// For each stretch of the bar, which blobs reach it: first index and count per bin, then
    /// the blobs from left to right.
    private func field() -> [Float] {
        let sorted = blobs.sorted { $0.x < $1.x }
        // Kernels are wider than the visible drop, so drops feel each other before they touch.
        let spread: Float = 2.05
        var data = [Float](repeating: 0, count: bins * 2 + sorted.count * 4)
        for (i, blob) in sorted.enumerated() {
            let reach = blob.radius * spread
            let from = max(0, Int((blob.x - reach) / bin)), to = min(bins - 1, Int((blob.x + reach) / bin))
            if from <= to, blob.x + reach > 0 {
                for b in from...to {
                    if data[b * 2 + 1] == 0 { data[b * 2] = Float(i) }
                    data[b * 2 + 1] = Float(i + 1) - data[b * 2]
                }
            }
            let at = bins * 2 + i * 4
            data[at] = blob.x
            data[at + 1] = blob.y
            data[at + 2] = 1 / (reach * reach)
            data[at + 3] = blob.heat.clamped(to: 0...1)
        }
        return data
    }

    private func drawMotes(in frame: Frame) {
        guard !motes.isEmpty else { return }
        var shapes: [Shape] = []
        shapes.reserveCapacity(motes.count * 2)
        let halo = settings.cool.light(0.45), core = settings.hot.light(1.3), light = settings.edge.light(0.16)
        for mote in motes where !layout.isHidden(mote.x, margin: 6) {
            if settings.style == .molten {
                let flicker = (0.6 + 0.4 * sin(mote.phase * 5)) * min(1, mote.life * 2) * min(1, (1 - mote.life) * 6)
                shapes.append(.glow(mote.x, mote.y, mote.size * 5, halo * flicker))
                shapes.append(.glow(mote.x, mote.y, mote.size * 1.5, core * flicker))
            } else {
                shapes.append(.ring(mote.x, mote.y, mote.size * 1.2, width: 0.8, light))
                shapes.append(.glow(mote.x - mote.size * 0.4, mote.y - mote.size * 0.4, mote.size, light * 1.5))
            }
        }
        frame.shapes(shapes)
    }
}
