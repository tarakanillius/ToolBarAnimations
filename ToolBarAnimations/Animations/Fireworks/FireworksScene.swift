import Metal
import simd

/// Fireworks over a skyline or a lake. Every spark is a pure function of its burst's age, so the
/// CPU only keeps a handful of shells while the GPU draws thousands of moving points.
final class FireworksScene: ToolbarScene {
    static let info = SceneInfo(id: "fireworks", title: "Fireworks", symbol: "fireworks", summary: "Shells climb and open over a city or a lake: peonies, willows, rings and hearts, with quiet pauses and finales.", opacity: 0.95)

    /// Must match FireworksUniforms in FireworksScene.metal.
    private struct Uniforms {
        var skyTop, skyLow, window, facade: SIMD4<Float>
        var horizon, water, stars: Float
        var smoke: Float
        var lights: Float = 0, time: Float = 0
        var daylight, glow: Float
        var sky: Float
    }

    /// Must match FireworksSkyline in FireworksScene.metal.
    private struct Skyline {
        var horizon, tall, windows, kind, bridge: Float
    }

    /// Must match FireworksPuff in FireworksScene.metal.
    private struct Puff {
        var color: SIMD4<Float>
        var center: SIMD2<Float>
        var size, age: Float
    }

    /// Must match FireworksLantern in FireworksScene.metal.
    private struct Lantern {
        var x, depth, seed, size: Float
    }

    private let settings: FireworksSettings
    private let layout: Layout
    private var uniforms: Uniforms
    private var show: FireworksShow
    private var land: BakedPicture?
    private let clouds = BakedPicture(width: 512, height: 512, scale: 1) { $0.shader("fireworksClouds", SIMD4<Float>.zero) }
    private let lanterns: MTLBuffer
    private let lanternCount: Int

    init(settings: FireworksSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        let bar = SIMD2(layout.points, layout.height / layout.scale)
        let hasWater = settings.ground == .harbor || settings.ground == .lake
        let horizon = hasWater ? bar.y * 0.79 : bar.y + 0.5
        let day = layout.isDark ? 0.0 : 0.72, dusk = RGBA(0.86, 0.84, 0.95)
        uniforms = Uniforms(
            skyTop: settings.skyTop.mixed(with: dusk, day).simd, skyLow: settings.skyLow.mixed(with: RGBA(1, 0.88, 0.84), day).simd,
            window: RGBA(1, 0.8, 0.5).simd, facade: settings.skyLow.mixed(with: RGBA(0.2, 0.22, 0.3), 0.55).simd,
            horizon: horizon, water: hasWater ? 1 : 0, stars: Float(settings.stars) * 0.8,
            smoke: Float(settings.smoke), daylight: layout.isDark ? 0 : 1, glow: Float(settings.glow),
            sky: settings.ground == .none ? 0 : 1
        )
        let notch = layout.notch.map { $0.lowerBound / layout.scale...$0.upperBound / layout.scale }
        show = FireworksShow(settings, bar: bar, notch: notch, ground: horizon, hasWater: hasWater,
                             cover: layout.isDark ? (settings.ground == .none ? 0.6 : 0) : 1)
        if settings.ground != .none {
            let isLake = settings.ground == .lake
            let skyline = Skyline(horizon: horizon, tall: bar.y * (isLake ? 0.25 : 0.5) * Float(settings.skyline), windows: Float(settings.windows), kind: isLake ? 1 : 0,
                                   bridge: settings.ground == .harbor && settings.landmarks ? bar.x * (layout.isPreview ? 0.4 : 0.635) : 0)
            land = BakedPicture(width: layout.width, height: layout.height, scale: layout.scale) { $0.shader("fireworksSkylineBake", skyline) }
        }
        var random = Random(seed: 4), floating: [Lantern] = []
        if settings.lanterns, hasWater {
            // Clusters look like people set them out together.
            for _ in 0..<Int(bar.x / 34) + 2 {
                let x = random.float() * (bar.x + 40)
                for _ in 0..<random.int(1..<5) {
                    let depth = random.float()
                    floating.append(Lantern(x: x + random.float(-18...18), depth: depth, seed: random.float(), size: (0.4 + 0.5 * depth) * bar.y / 39))
                }
            }
            floating.sort { $0.depth < $1.depth }
        }
        (lanterns, lanternCount) = (GPU.shared.makeBuffer(floating), floating.count)
        // The show is already under way when it appears.
        for _ in 0..<240 { show.step(1 / 30, pointer: nil) }
    }

    func step(_ dt: Float, _ input: SceneInput) {
        uniforms.time = (uniforms.time + dt).truncatingRemainder(dividingBy: 7_200)
        show.step(dt, pointer: input.pointer.map { $0 / layout.scale })
    }

    func draw(in frame: Frame) {
        // One lamp per burning shell: color and brightness, middle, reach, age.
        var lamps: [Float] = []
        lamps.reserveCapacity(FireworksShow.limit * 8)
        for shell in show.shells where shell.hasOpened {
            let burst = shell.burst, age = shell.burstAge
            let color = burst.colorA + (burst.colorB - burst.colorA) * min(1, max(0, age / burst.life * 4 - 1))
            if burst.kind == Float(FireworksShow.Kind.fountain.rawValue) {
                let light = 0.3 * min(1, age * 2, max(0, burst.life - age))
                lamps += [color.x, color.y, color.z, light, burst.center.x, burst.center.y - burst.radius * 0.6, burst.radius, age]
            } else if shell.light > 0.01 {
                lamps += [color.x, color.y, color.z, shell.light, burst.center.x, burst.center.y, max(burst.radius, 4), age]
            }
        }
        uniforms.lights = Float(lamps.count / 8)
        if lamps.isEmpty { lamps = [Float](repeating: 0, count: 8) }

        if uniforms.sky > 0 || uniforms.lights > 0 { frame.shader("fireworksSky", uniforms, data: lamps) }
        if uniforms.smoke > 0 { drawSmoke(frame, lamps) }
        // On water the sparks are drawn after the land, so their reflections lie on top of its own.
        if uniforms.water == 0 { drawSparks(frame) }
        if let land {
            frame.bind(land)
            frame.shader("fireworksLand", uniforms, data: lamps)
            drawWheel(frame)
        }
        if uniforms.water > 0 { drawSparks(frame) }
        frame.instances(vertex: "fireworksLanternVertex", fragment: "fireworksLanternFragment", lanterns, count: lanternCount, vertexCount: 4, uniforms)
    }

    private func drawSmoke(_ frame: Frame, _ lamps: [Float]) {
        var puffs: [Puff] = []
        for shell in show.shells where shell.burstAge > 0.1 && shell.burst.kind != Float(FireworksShow.Kind.fountain.rawValue) {
            let burst = shell.burst, age = shell.burstAge
            let center = burst.center + SIMD2(1.6, -0.25) * age
            let thick = min(1, age * 1.4) * max(0, 1 - age / FireworksShow.Shell.smokeTime) * uniforms.smoke
            var light = SIMD3(uniforms.skyLow.x, uniforms.skyLow.y, uniforms.skyLow.z) * 0.9 + 0.04
            for i in stride(from: 0, to: lamps.count, by: 8) {
                let away = simd_distance_squared(SIMD2(lamps[i + 4], lamps[i + 5]), center) / (lamps[i + 6] * lamps[i + 6] * 2.6)
                light += SIMD3(lamps[i], lamps[i + 1], lamps[i + 2]) * (0.55 * lamps[i + 3] / (1 + 4 * away))
            }
            puffs.append(Puff(color: SIMD4(light, thick), center: center, size: max(4, burst.radius) * (0.75 + 0.2 * age.squareRoot()), age: age))
        }
        guard !puffs.isEmpty else { return }
        frame.bind(clouds)
        frame.encoder.setRenderPipelineState(GPU.shared.pipeline(vertex: "fireworksPuffVertex", fragment: "fireworksPuffFragment"))
        frame.encoder.setVertexBytes(puffs, length: puffs.count * MemoryLayout<Puff>.stride, index: 1)
        frame.encoder.setVertexBytes(&uniforms.horizon, length: 4, index: 2)
        frame.encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: puffs.count)
    }

    /// A big wheel by the water, its bulbs chasing each other around the rim.
    private func drawWheel(_ frame: Frame) {
        guard settings.landmarks, settings.ground == .city || settings.ground == .harbor else { return }
        let u = layout.height / 39, radius = 10.5 * u, count = 24
        let center = SIMD2(layout.width * (layout.isPreview ? 0.8 : 0.4), uniforms.horizon * layout.scale - radius - 2.6 * u)
        let steel = settings.skyLow.mixed(with: RGBA(0.55, 0.58, 0.7), 0.45).simd, turn = uniforms.time * 0.06
        var shapes = [Shape.ring(center.x, center.y, radius, width: 0.45 * u, steel), .ring(center.x, center.y, radius * 0.82, width: 0.3 * u, steel)]
        for side in [Float(-1), 1] {
            shapes.append(.line(center, center + SIMD2(side * 5 * u, radius + 2.4 * u), width: 0.8 * u, steel))
        }
        for i in 0..<count / 2 {
            let angle = turn + Float(i) / Float(count / 2) * 2 * .pi, out = SIMD2(cos(angle), sin(angle))
            shapes.append(.line(center, center + out * radius, width: 0.25 * u, steel * 0.8))
        }
        let bulbs = [settings.first, settings.third, settings.second]
        for i in 0..<count {
            let angle = turn + Float(i) / Float(count) * 2 * .pi, at = center + SIMD2(cos(angle), sin(angle)) * radius
            let chase = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(uniforms.time * 1.6 - Float(i) * 0.785), 2)
            let color = bulbs[i % 3].mixed(with: .white, 0.25)
            shapes.append(.glow(at.x, at.y, 2.6 * u, color.light(0.5 * chase)))
            shapes.append(.disc(at.x, at.y, 0.6 * u, color.simd(alpha: chase)))
        }
        shapes.append(.disc(center.x, center.y, 1.1 * u, bulbs[1].simd))
        frame.shapes(shapes)
    }

    private func drawSparks(_ frame: Frame) {
        // One pipeline for all bursts, so it is looked up and set only once.
        frame.encoder.setRenderPipelineState(GPU.shared.pipeline(vertex: "fireworksSparkVertex", fragment: "fireworksSparkFragment"))
        let length = MemoryLayout<FireworksShow.Burst>.stride
        for shell in show.shells where shell.age >= 0 && shell.burstAge < shell.burst.life {
            var burst = shell.burst
            burst.ripple = uniforms.time
            if shell.hasOpened {
                burst.age = shell.burstAge
            } else {
                burst.kind = Float(FireworksShow.Kind.rising.rawValue)
                burst.colorA = SIMD4(1, 0.78, 0.45, 1)
                burst.count = 22
                burst.age = shell.age
                burst.life = shell.rise
                burst.trail = 0.13
                burst.size = 0.55 * layout.height / layout.scale / 39
            }
            let copies = burst.water > 0 ? 2 : 1
            frame.encoder.setVertexBytes(&burst, length: length, index: 1)
            frame.encoder.setFragmentBytes(&burst, length: length, index: 1)
            frame.encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 16, instanceCount: Int(burst.count) * copies)
        }
    }
}
