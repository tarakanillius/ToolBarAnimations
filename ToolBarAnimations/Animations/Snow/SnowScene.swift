import CoreGraphics
import Foundation
import simd

struct SnowSettings: SceneSettings {
    var amount = 0.5
    var speed = 1.0
    var size = 1.0
    var wind = 0.35
    var depth = 0.35
    var settles = true
    var crystals = true
    var landscape = true
    var trees = 0.6
    var cabins = true
    var color = RGBA(0.95, 0.98, 1)
    var shade = RGBA(0.62, 0.76, 0.95)
    var forest = RGBA(0.09, 0.17, 0.25)
    var window = RGBA(1, 0.76, 0.36)
}

/// Snowfall in three depths. Near flakes are crystals that turn as they fall; flakes that
/// reach the ground build up a drift, which slides back to its chosen depth.
final class SnowScene: ToolbarScene {
    static let info = SceneInfo(id: "snow", title: "Snow", symbol: "snowflake", summary: "Soft snowfall with gusts of wind. Flakes settle into drifts, and your pointer stirs them up.")

    static var themes: [Theme<SnowSettings>] {
        [
            Theme("Gentle"),
            Theme("Blizzard") {
                $0.amount = 0.75
                $0.speed = 1.7
                $0.wind = 1
                $0.size = 0.85
                $0.depth = 0.5
            },
            Theme("Big flakes") {
                $0.amount = 0.3
                $0.speed = 0.6
                $0.size = 1.7
                $0.wind = 0.15
            },
            Theme("Night blue") {
                $0.color = RGBA(0.72, 0.85, 1)
                $0.shade = RGBA(0.3, 0.42, 0.85)
            },
            Theme("Rose") {
                $0.color = RGBA(1, 0.9, 0.95)
                $0.shade = RGBA(0.95, 0.55, 0.75)
            },
            Theme("Air only") {
                $0.settles = false
                $0.landscape = false
                $0.amount = 0.4
            },
        ]
    }

    static var controls: [ControlGroup<SnowSettings>] {
        [
            ControlGroup("Snowfall", [
                .slider("Amount", \.amount, 0.05...1),
                .slider("Speed", \.speed, 0.3...2.5, .times),
                .slider("Size", \.size, 0.5...2, .times),
                .slider("Wind", \.wind, 0...1),
                .toggle("Crystal flakes", \.crystals),
            ]),
            ControlGroup("Ground", [
                .toggle("Snow settles", \.settles),
                .slider("Depth", \.depth, 0.1...0.8).when(\.settles),
            ]),
            ControlGroup("Landscape", [
                .toggle("Hills and forest", \.landscape),
                .slider("Trees", \.trees, 0...1).when(\.landscape),
                .toggle("Cabins", \.cabins).when(\.landscape),
            ]),
            ControlGroup("Color", [
                .color("Snow", \.color),
                .color("Shade", \.shade),
                .color("Forest", \.forest).when(\.landscape),
                .color("Windows", \.window).when { $0.landscape && $0.cabins },
            ]),
        ]
    }

    private struct Flake {
        var x: Float, y: Float
        /// 0 is far away, 1 close by.
        var depth: Float
        var fall: Float
        var sway: Float, swaySpeed: Float
        var phase: Float
        var angle: Float, spin: Float
        var push = SIMD2<Float>.zero
    }

    /// Must match GroundUniforms in Snow.metal.
    private struct Ground {
        var snow: SIMD4<Float>, shade: SIMD4<Float>
        var cell: Float
        var count: Int32
    }

    /// Must match SnowLandscape in Snow.metal.
    private struct Landscape {
        var near: SIMD4<Float>, far: SIMD4<Float>, snow: SIMD4<Float>, window: SIMD4<Float>
        var base: Float, trees: Float, cabins: Float
    }

    private let settings: SnowSettings
    private let layout: Layout
    private let crystals: SpriteSheet
    private var random = Random(seed: 41)
    private var wind: Wind
    private var flakes: [Flake] = []

    /// Snow height every few pixels, and the shape it settles back to.
    private let cell: Float
    private var drift: [Float] = []
    private var shape: [Float] = []

    init(settings: SnowSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        let u = layout.scale
        wind = Wind(strength: Float(settings.wind) * 90 * u, width: layout.width, gustWidth: 260 * u, speed: 110 * u)
        crystals = Self.makeCrystals(settings.color)
        cell = 4 * u
        if settings.settles {
            let target = Float(settings.depth) * layout.height
            shape = (0..<Int(layout.width / cell) + 2).map { target * (0.62 + 0.38 * Noise.fractal(Float($0) * cell / (55 * u), seed: 3)) }
            drift = shape
        }
        for _ in 0..<Int(layout.points * Float(settings.amount) * 0.6) {
            var flake = makeFlake()
            flake.y = random.float(-0.1...1) * layout.height
            flakes.append(flake)
        }
        // Far flakes are drawn first.
        flakes.sort { $0.depth < $1.depth }
    }

    private func makeFlake(depth: Float? = nil) -> Flake {
        let u = layout.scale, depth = depth ?? pow(random.float(), 1.7)
        return Flake(
            x: random.float() * layout.width, y: -5 * u, depth: depth,
            fall: (6 + 11 * depth) * random.float(0.85...1.2) * u * Float(settings.speed),
            sway: random.float(1.5...5) * u, swaySpeed: random.float(0.8...2), phase: random.float(0...6.28),
            angle: random.float(0...6.28), spin: random.float(-0.9...0.9)
        )
    }

    func step(_ dt: Float, _ input: SceneInput) {
        wind.step(dt)
        let reach = 34 * layout.scale
        // Working on local copies lets the compiler skip safety checks for every flake.
        var flakes = self.flakes, drift = self.drift
        self.flakes = []
        self.drift = []
        let wind = wind, width = layout.width, height = layout.height, settles = !drift.isEmpty
        let damping = 1 - 2.2 * dt, last = Float(drift.count) - 1.01, perCell = 1 / cell
        let above = height * (0.85 - Float(settings.depth))
        for i in flakes.indices {
            var flake = flakes[i]
            flake.phase += flake.swaySpeed * dt
            flake.angle += flake.spin * dt
            if let pointer = input.pointer {
                let away = SIMD2(flake.x, flake.y) - pointer, distance = simd_length(away)
                if distance < reach, distance > 0.1 { flake.push += away / distance * (reach - distance) * 9 * dt }
            }
            flake.push *= damping
            flake.x += (wind.push(at: flake.x) * (0.4 + 0.6 * flake.depth) + cos(flake.phase) * flake.sway * flake.swaySpeed + flake.push.x) * dt
            flake.y += (flake.fall + flake.push.y) * dt
            if flake.x > width + 10 { flake.x -= width + 20 } else if flake.x < -10 { flake.x += width + 20 }

            // Only flakes low enough to touch the snow need its exact height.
            var ground = height + 10
            if settles, flake.y > above {
                let position = max(0, min(last, flake.x * perCell)), cell = Int(position)
                ground = height + 2 - drift[cell] - (drift[cell + 1] - drift[cell]) * (position - Float(cell))
            }
            if flake.y > ground {
                if settles { settle(&drift, at: flake.x, amount: 0.06 + 0.16 * flake.depth) }
                flake = makeFlake(depth: flake.depth)
            }
            flakes[i] = flake
        }
        if settles { relax(&drift, dt) }
        self.flakes = flakes
        self.drift = drift
    }

    private func settle(_ drift: inout [Float], at x: Float, amount: Float) {
        let center = Int(x / cell)
        for offset in -2...2 where drift.indices.contains(center + offset) {
            drift[center + offset] += amount * layout.scale * (1 - 0.3 * Float(abs(offset)))
        }
    }

    /// Snow slides downhill and slowly packs back to the chosen depth.
    private func relax(_ drift: inout [Float], _ dt: Float) {
        let shape = shape
        for i in 1..<drift.count - 1 {
            drift[i] += ((drift[i - 1] + drift[i + 1]) / 2 - drift[i]) * 0.5 * dt + (shape[i] - drift[i]) * 0.06 * dt
        }
    }

    func draw(in frame: Frame) {
        let u = layout.scale, size = Float(settings.size) * u
        let near = settings.color.simd, far = settings.shade.mixed(with: settings.color, 0.45).simd
        var soft: [Shape] = [], sharp: [Sprite] = []
        soft.reserveCapacity(flakes.count)
        for flake in flakes where !layout.isHidden(flake.x, margin: 8) {
            if settings.crystals, flake.depth > 0.5 {
                let half = (1.6 + 2.6 * flake.depth) * size
                sharp.append(Sprite(center: SIMD2(flake.x, flake.y), halfSize: SIMD2(half, half), alpha: 0.35 + 0.65 * flake.depth,
                                    rotation: flake.angle, frame: Int(flake.fall) % crystals.count))
            } else {
                let radius = (0.5 + 1.5 * flake.depth) * size
                var shape = Shape.disc(flake.x, flake.y, radius * 0.6, (far + (near - far) * flake.depth) * (0.55 + 0.45 * flake.depth))
                shape.softness = radius * 0.9
                soft.append(shape)
            }
        }
        if settings.landscape {
            frame.shader("snowLandscape", Landscape(
                near: settings.forest.simd, far: settings.forest.mixed(with: settings.shade, 0.5).simd, snow: settings.shade.mixed(with: settings.color, 0.6).simd,
                window: settings.window.simd, base: settings.settles ? Float(settings.depth) * layout.height * 0.5 : 0,
                trees: Float(settings.trees), cabins: settings.cabins ? 1 : 0
            ))
        }
        frame.shapes(soft)
        frame.sprites(crystals, sharp)
        guard !drift.isEmpty else { return }
        frame.shader("snowGround", Ground(snow: near, shade: settings.shade.simd, cell: cell, count: Int32(drift.count)), data: drift)
    }

    /// Four different six-armed crystals.
    private static func makeCrystals(_ color: RGBA) -> SpriteSheet {
        let size = 48, r = 21.0
        return SpriteSheet(count: 4, width: size, height: size) { context, kind in
            context.translateBy(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
            context.setStrokeColor(color.cgColor)
            context.setFillColor(color.cgColor)
            context.setLineWidth(3.4)
            context.setLineCap(.round)
            for _ in 0..<6 {
                context.move(to: .zero)
                context.addLine(to: CGPoint(x: r, y: 0))
                let branches: [(at: Double, length: Double)] = [[(0.55, 7)], [(0.4, 6), (0.7, 5)], [(0.72, 8)], [(0.35, 8), (0.62, 6)]][kind]
                for branch in branches {
                    for side in [-1.0, 1] {
                        context.move(to: CGPoint(x: r * branch.at, y: 0))
                        context.addLine(to: CGPoint(x: r * branch.at + branch.length * 0.6, y: side * branch.length))
                    }
                }
                context.strokePath()
                context.rotate(by: .pi / 3)
            }
            if kind == 2 { context.fillEllipse(in: CGRect(x: -5, y: -5, width: 10, height: 10)) }
        }
    }
}
