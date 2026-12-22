import Foundation
import Metal
import simd

struct LeavesSettings: SceneSettings {
    enum Backdrop: String, Codable, CaseIterable, Sendable {
        case clear, woods, mountains, night
    }

    var falling = 0.5
    var size = 1.0
    var speed = 1.0
    var wind = 0.35
    var gusts = 0.5
    var whirls = true

    var maple = 0.9
    var oak = 0.5
    var birch = 0.5
    var ginkgo = 0.0
    var sakura = 0.0

    var branches = 0.5
    var reach = 0.45
    var foliage = 0.8

    var settles = true
    var carpet = 0.55
    var robin = true

    var backdrop = Backdrop.woods
    var sunPosition = 0.72
    var sunHeight = 0.8
    var rays = 0.6
    var mist = 0.45
    var brightness = 1.0

    var first = RGBA(0.86, 0.22, 0.08)
    var second = RGBA(0.96, 0.52, 0.10)
    var third = RGBA(0.95, 0.74, 0.18)
    var petal = RGBA(1, 0.76, 0.84)
    var wood = RGBA(0.30, 0.20, 0.15)
    var sky = RGBA(0.12, 0.13, 0.15)
    var horizon = RGBA(0.44, 0.31, 0.17)
    var distance = RGBA(0.13, 0.09, 0.08)
    var sun = RGBA(1, 0.74, 0.40)
}

/// Leaves let go of their branches, swing and tumble down, gather on the ground and are blown
/// up again by gusts, small whirlwinds and the pointer.
final class LeavesScene: ToolbarScene {
    static let info = SceneInfo(id: "leaves", title: "Leaves", symbol: "leaf", summary: "Leaves tumble from their branches and gather on the ground, until a gust or your pointer lifts them again.")

    static var controls: [ControlGroup<LeavesSettings>] {
        [
            ControlGroup("Falling", [
                .slider("Amount", \.falling, 0.05...1),
                .slider("Size", \.size, 0.5...1.8, .times),
                .slider("Speed", \.speed, 0.3...2.5, .times),
                .slider("Wind", \.wind, 0...1),
                .slider("Gusts", \.gusts, 0...1),
                .toggle("Whirlwinds", \.whirls).when(\.settles),
            ]),
            ControlGroup("Trees", [
                .slider("Maple", \.maple, 0...1),
                .slider("Oak", \.oak, 0...1),
                .slider("Birch", \.birch, 0...1),
                .slider("Ginkgo", \.ginkgo, 0...1),
                .slider("Cherry", \.sakura, 0...1),
                .slider("Branches", \.branches, 0...1),
                .slider("Reach", \.reach, 0...1).when { $0.branches > 0 },
                .slider("Foliage", \.foliage, 0...1).when { $0.branches > 0 },
            ]),
            ControlGroup("Ground", [
                .toggle("Leaves settle", \.settles),
                .slider("Carpet", \.carpet, 0...1),
                .toggle("Robin visits", \.robin),
            ]),
            ControlGroup("Light", [
                .choice("Backdrop", \.backdrop),
                .slider("Sun or moon", \.sunPosition, 0...1),
                .slider("Its height", \.sunHeight, 0.2...1.2),
                .slider("Rays", \.rays, 0...1).when { $0.backdrop != .clear },
                .slider("Mist", \.mist, 0...1).when { $0.backdrop != .clear },
                .slider("Brightness", \.brightness, 0.4...1.4),
            ]),
            ControlGroup("Colors", [
                .color("Leaves", \.first),
                .color("Second", \.second),
                .color("Third", \.third),
                .color("Blossom", \.petal).when { $0.sakura > 0 },
                .color("Wood", \.wood),
                .color("Light", \.sun),
                .color("Sky", \.sky).when { $0.backdrop != .clear },
                .color("Horizon", \.horizon).when { $0.backdrop != .clear },
                .color("Distance", \.distance).when { $0.backdrop != .clear },
            ]),
        ]
    }

    /// Must match LeavesSky in LeavesSky.metal.
    private struct Sky {
        var top: SIMD4<Float>, low: SIMD4<Float>, land: SIMD4<Float>, leaf: SIMD4<Float>, sun: SIMD4<Float>
        var kind: Float, rays: Float, mist: Float, height: Float
    }

    private let layout: Layout
    private let unit: Float
    private var air: LeavesAir
    private var fall: LeavesFall
    private var robin: LeavesRobin?
    private let sheet: SpriteSheet
    private let sky: Sky?
    private let backdrop: BakedPicture?
    private let farTree: LeavesTree, nearTree: LeavesTree
    private let carpet: MTLBuffer, carpetCount: Int
    /// Height of the pile along the bar.
    private let ground: [Float]

    init(settings: LeavesSettings, layout: Layout) {
        self.layout = layout
        let u = layout.height / 39
        unit = u
        let isNight = settings.backdrop == .night
        func scenery(_ color: RGBA) -> RGBA { layout.isDark ? color : color.lighter(0.62) }
        func packed(_ color: RGBA, _ w: Double) -> SIMD4<Float> { SIMD4(Float(color.red), Float(color.green), Float(color.blue), Float(w)) }

        let level = settings.brightness, sunX = settings.sunPosition * Double(layout.width)
        let light = isNight ? RGBA(0.55 * level, 0.62 * level, 0.88 * level) : RGBA(level, 0.98 * level, 0.94 * level)
        let hasSky = settings.backdrop != .clear
        let uniforms = LeavesAir.Uniforms(
            light: packed(light, 1), haze: packed(scenery(settings.horizon.mixed(with: settings.distance, 0.4)), hasSky ? 0.55 : 0.1),
            sun: packed(isNight ? settings.sun.darker(0.5) : settings.sun, sunX), wood: packed(settings.wood, 1), unit: u
        )
        air = LeavesAir(uniforms, width: layout.width, strength: Float(settings.wind), speed: Float(settings.speed), gustiness: Float(settings.gusts))
        sheet = LeavesPictures(colors: [settings.first, settings.second, settings.third], petal: settings.petal).sheet()
        sky = hasSky ? Sky(
            top: packed(scenery(settings.sky), 1), low: packed(scenery(settings.horizon), 1), land: packed(scenery(settings.distance), 1),
            leaf: packed(settings.sakura > 0.5 ? settings.petal : settings.second, 1), sun: packed(settings.sun, sunX),
            kind: settings.backdrop == .woods ? 1 : settings.backdrop == .mountains ? 2 : 3,
            rays: Float(settings.rays), mist: Float(settings.mist), height: Float(settings.sunHeight)
        ) : nil
        backdrop = sky.map { BakedPicture("leavesScenery", $0, layout: layout) }

        let shares = [settings.maple, settings.oak, settings.birch, settings.ginkgo, settings.sakura].map(Float.init), total = shares.reduce(0, +)
        /// Picks a leaf by the chosen mix; cherry trees carry blossoms and drop petals.
        let picture: (inout Random, Bool) -> Int? = { random, isOnTree in
            guard total > 0 else { return nil }
            var rest = random.float() * total * 0.9999, kind = 0
            while kind < shares.count - 1, rest >= shares[kind] { rest -= shares[kind]; kind += 1 }
            if kind == LeavesPictures.Species.sakura.rawValue, isOnTree { kind = LeavesPictures.Species.blossom.rawValue }
            return kind * LeavesPictures.variants + random.int(0..<LeavesPictures.variants)
        }
        let branches = Float(settings.branches), reach = Float(settings.reach), foliage = Float(settings.foliage), size = Float(settings.size)
        farTree = LeavesTree(depth: 0.35, amount: branches, reach: reach, foliage: foliage, leafSize: size, unit: u, layout: layout, seed: 12, picture: picture)
        nearTree = LeavesTree(depth: 1, amount: branches * 0.75, reach: reach, foliage: foliage, leafSize: size, unit: u, layout: layout, seed: 40, picture: picture)

        // Leaves drift together in some places and leave others almost bare.
        let pile = Float(settings.carpet)
        ground = (0..<max(2, Int(layout.width / (6 * u)) + 2)).map { i in
            pile <= 0 ? 0.5 * u : (1.2 + pile * (7 + 5.5 * Noise.fractal(Float(i) * 6 / 64, seed: 3))) * u
        }
        fall = LeavesFall(settings, layout, unit: u, ground: ground, tips: nearTree.tips + farTree.tips, picture: picture)
        (carpet, carpetCount) = Self.layCarpet(settings, layout, u, ground, picture)
        robin = settings.robin && settings.settles ? LeavesRobin(layout, unit: u, light: uniforms.light) : nil
    }

    private static func layCarpet(_ settings: LeavesSettings, _ layout: Layout, _ u: Float, _ ground: [Float], _ picture: (inout Random, Bool) -> Int?) -> (MTLBuffer, Int) {
        var random = Random(seed: 71), leaves: [LeavesLeaf] = []
        for _ in 0..<Int(layout.width / u * Float(settings.carpet) * 2.1) {
            let x = random.float() * layout.width, height = ground[min(ground.count - 1, Int(x / layout.width * Float(ground.count - 1)))]
            guard !layout.isHidden(x, margin: 16 * u), let kind = picture(&random, false) else { continue }
            let isPetal = kind / LeavesPictures.variants == LeavesPictures.Species.sakura.rawValue
            // The deeper in the pile, the darker.
            let t = random.float(), y = layout.height - height * (1 - t * 1.05)
            leaves.append(LeavesLeaf(
                place: SIMD4(x, y, (isPetal ? random.float(1.3...2.1) : random.float(2.6...4.2)) * Float(settings.size) * u * (0.72 + 0.28 * t), 1),
                pose: SIMD4(random.float(-0.45...0.45), random.chance(0.6) ? random.float(0.7...1.3) : .pi - random.float(0.7...1.3), random.float(0...6.28), random.float(-0.1...0.5)),
                look: SIMD4(Float(kind), isPetal ? random.float(0.95...1.25) : random.float(0.62...1.05) * (0.7 + 0.3 * t), 0.6 + 0.4 * t, random.float())
            ))
        }
        leaves.sort { $0.place.y < $1.place.y }
        return (GPU.shared.makeBuffer(leaves), leaves.count)
    }

    func step(_ dt: Float, _ input: SceneInput) {
        air.step(dt, input.pointer)
        fall.step(dt, input.pointer, air)
        let layout = layout, ground = ground
        robin?.step(dt, input.pointer) { x in
            layout.height - ground[Int((x / layout.width * Float(ground.count - 1)).clamped(to: 0...Float(ground.count - 1)))] * 0.8
        }
    }

    func draw(in frame: Frame) {
        if let sky, let backdrop { backdrop.draw(in: frame, with: "leavesSky", sky) }
        for tree in [farTree, nearTree] {
            frame.instances(vertex: "leavesTwigVertex", fragment: "leavesTwigFragment", tree.twigs, count: tree.twigCount, vertexCount: 14, air.uniforms)
            frame.encoder.setFragmentTexture(sheet.texture, index: 0)
            frame.instances(vertex: "leavesHangingVertex", fragment: "leavesFragment", tree.leaves, count: tree.leafCount, vertexCount: 10, air.uniforms)
        }
        frame.instances(vertex: "leavesCarpetVertex", fragment: "leavesFragment", carpet, count: carpetCount, vertexCount: 10, air.uniforms)
        robin?.draw(in: frame)
        fall.prepare()
        frame.moving(vertex: "leavesFallingVertex", fragment: "leavesFragment", fall.drawn, vertexCount: 10, air.uniforms, sheet: sheet)
    }
}
