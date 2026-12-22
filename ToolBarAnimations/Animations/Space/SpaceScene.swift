import Metal
import simd

/// A slow flight past nebulae and planets. The deep background is painted once and scrolls;
/// stars, worlds and rocks move at their own depth in front of it.
final class SpaceScene: ToolbarScene {
    static let info = SceneInfo(id: "space", title: "Space", symbol: "globe.americas", summary: "A slow flight past nebulae, ringed planets, asteroids and a black hole. Or jump to warp speed.", opacity: 0.95)

    /// Must match SpaceUniforms in SpaceCommon.h.
    private struct Uniforms {
        var gasA, gasB, gasC, sky, sun, sunColor: SIMD4<Float>
        var hole = SIMD4<Float>.zero
        var shift = SIMD2<Float>.zero
        var drift: Float = 0, time: Float = 0
        var nebula, dust, stars, spikes: Float
        var warp: Float
        var warpTime: Float = 0
        var daylight, twinkle, loop: Float
    }

    /// Must match SpaceBackdrop in SpaceSky.metal.
    private struct Backdrop: Equatable {
        var gasA, gasB, gasC, sky: SIMD4<Float>
        var nebula, dust, stars, galaxies, seed: Float
    }

    /// Must match SpaceStar in SpaceStars.metal.
    private struct Star {
        var color: SIMD4<Float>
        var place: SIMD2<Float>
        var depth, size, phase, spikes: Float
    }

    /// Must match SpaceRock in SpacePlanets.metal.
    private struct Rock {
        var place: SIMD2<Float>
        var size, depth, seed, spin: Float
    }

    private let settings: SpaceSettings
    private let layout: Layout
    private let bar: SIMD2<Float>
    private var uniforms: Uniforms
    private let backdrop: BakedPicture
    private let stars: MTLBuffer, starCount: Int
    private let brightStars: MTLBuffer, brightCount: Int
    private let rocks: MTLBuffer, rockCount: Int
    private var planets: [SpacePlanet]
    private var traffic: SpaceTraffic
    private var shift = SIMD2<Float>.zero

    init(settings: SpaceSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        let bar = SIMD2(layout.points, layout.height / layout.scale)
        self.bar = bar
        let s = settings, sun = simd_normalize(SIMD3<Float>(-0.72, -0.42, 0.42))
        uniforms = Uniforms(
            gasA: s.gasA.simd, gasB: s.gasB.simd, gasC: s.gasC.simd, sky: s.sky.simd, sun: SIMD4(sun, 0), sunColor: s.sun.simd,
            nebula: Float(s.nebula), dust: Float(s.dust), stars: Float(s.stars), spikes: Float(s.spikes),
            warp: s.flight == .warp ? Float(s.warpLength) : 0,
            daylight: layout.isDark ? 0 : 0.85, twinkle: Float(s.twinkle), loop: bar.x
        )
        if s.blackHole, s.flight == .cruise {
            let x = layout.notch == nil ? layout.width * 0.62 : layout.width * 0.335
            uniforms.hole = SIMD4(x, layout.height * 0.5, layout.height * 0.185, 1)
        }
        let sky = Backdrop(gasA: s.gasA.simd, gasB: s.gasB.simd, gasC: s.gasC.simd, sky: s.sky.simd,
                           nebula: Float(s.nebula) * 1.5, dust: Float(s.dust), stars: s.flight == .warp ? 0 : Float(s.stars),
                           galaxies: s.flight == .warp ? 0 : Float(s.galaxies), seed: 2.7)
        backdrop = BakedPicture(width: layout.width, height: layout.height, scale: layout.scale) { $0.shader("spaceBackdrop", sky) }

        var random = Random(seed: 77)
        let isWarp = s.flight == .warp
        let field = Self.makeStars(Int((isWarp ? 150 + bar.x * 0.55 : bar.x * 0.32) * Float(s.stars)), size: 0.42...0.85, spikes: false, settings, bar, &random)
        let bright = isWarp ? [] : Self.makeStars(Int((bar.x * Float(s.stars) * 0.016).rounded(.up)), size: 0.75...1.35, spikes: true, settings, bar, &random)
        let belt = isWarp ? [] : Self.makeRocks(Int(bar.x * Float(s.asteroids) * 0.28), bar, &random)
        (stars, starCount) = (GPU.shared.makeBuffer(field), field.count)
        (brightStars, brightCount) = (GPU.shared.makeBuffer(bright), bright.count)
        (rocks, rockCount) = (GPU.shared.makeBuffer(belt), belt.count)
        planets = isWarp ? [] : SpacePlanet.system(settings, bar: bar, isPreview: layout.isPreview)
        traffic = SpaceTraffic(settings, layout)
        // From orbit the sun stands low, so day turns to night along the horizon.
        let low = simd_normalize(SIMD3<Float>(-0.9, -0.27, -0.2))
        for i in planets.indices { planets[i].light(from: s.planets == .horizon && planets[i].depth == 0 ? low : sun, s.sun) }
    }

    private static func makeStars(_ count: Int, size: ClosedRange<Float>, spikes: Bool, _ settings: SpaceSettings, _ bar: SIMD2<Float>, _ random: inout Random) -> [Star] {
        let tints = [RGBA(1, 0.72, 0.52), RGBA(1, 0.86, 0.7), RGBA(1, 0.97, 0.94), RGBA(0.8, 0.88, 1), RGBA(0.6, 0.75, 1)]
        return (0..<count).map { _ in
            let power = pow(random.float(), 2.2)
            let radius = (size.lowerBound + (size.upperBound - size.lowerBound) * power) * Float(settings.starSize)
            return Star(color: tints[random.int(0..<tints.count)].simd * (0.35 + 0.65 * power),
                        place: SIMD2(random.float(0...bar.x + 60), random.float(0...bar.y)),
                        depth: random.float(), size: radius, phase: random.float(), spikes: spikes ? 0.35 + 0.65 * power : 0)
        }
    }

    /// Rocks gather in clumps along a slanting belt; big ones are rare and close.
    private static func makeRocks(_ count: Int, _ bar: SIMD2<Float>, _ random: inout Random) -> [Rock] {
        var rocks: [Rock] = []
        while rocks.count < count {
            let x = random.float(0...bar.x + 60)
            guard random.chance(0.15 + 0.85 * max(0, 0.5 + 0.8 * Noise.value(x / 140, seed: 5))) else { continue }
            let depth = pow(random.float(), 2.2)
            let scatter = (random.float(-1...1) + random.float(-1...1)) * 0.27 * bar.y
            let y = bar.y * (0.58 + 0.2 * Noise.value(x / 330, seed: 9)) + scatter
            rocks.append(Rock(place: SIMD2(x, y), size: (0.4 + 5.2 * pow(depth, 2.4)) * random.float(0.7...1.3), depth: depth,
                              seed: random.float(), spin: random.float(-0.5...0.5)))
        }
        return rocks.sorted { $0.depth < $1.depth }
    }

    func step(_ dt: Float, _ input: SceneInput) {
        let speed = Float(settings.speed)
        // One lap takes hours, and the scenery repeats exactly after it.
        uniforms.drift = (uniforms.drift + dt * 1.6 * speed).truncatingRemainder(dividingBy: (bar.x + 60) * 1_000)
        uniforms.warpTime = (uniforms.warpTime + dt * 1.5 * speed).truncatingRemainder(dividingBy: 10_000)
        uniforms.time = (uniforms.time + dt).truncatingRemainder(dividingBy: 7_200)
        var target = SIMD2<Float>.zero
        if let pointer = input.pointer {
            target = (pointer / SIMD2(layout.width, layout.height) - 0.5) * SIMD2(46, 5) * layout.scale * Float(settings.parallax)
        }
        shift += (target - shift) * min(1, dt * 2.5)
        uniforms.shift = shift
        for i in planets.indices { planets[i].move(dt, spin: Float(settings.spin), time: uniforms.time) }
        if uniforms.warp == 0 { traffic.step(dt) }
    }

    func draw(in frame: Frame) {
        frame.bind(backdrop)
        frame.shader("spaceSky", uniforms)
        if uniforms.warp > 0 {
            frame.instances(vertex: "spaceWarpVertex", fragment: "spaceWarpFragment", stars, count: starCount, vertexCount: 4, uniforms)
            return
        }
        frame.instances(vertex: "spaceStarVertex", fragment: "spaceStarFragment", stars, count: starCount, vertexCount: 4, uniforms)
        frame.instances(vertex: "spaceStarVertex", fragment: "spaceStarFragment", brightStars, count: brightCount, vertexCount: 4, uniforms)
        traffic.drawComet(frame, rocks)
        for planet in planets {
            var planet = planet
            planet.place(drift: uniforms.drift, shift: shift / layout.scale, bar: bar)
            let reach = max(planet.ring, 1.3) * planet.radius
            guard planet.center.x + reach > 0, planet.center.x - reach < bar.x else { continue }
            frame.instances(vertex: "spacePlanetVertex", fragment: "spacePlanetFragment", rocks, count: 1, vertexCount: 4, planet)
        }
        traffic.drawShip(frame)
        frame.instances(vertex: "spaceRockVertex", fragment: "spaceRockFragment", rocks, count: rockCount, vertexCount: 4, uniforms)
    }
}
