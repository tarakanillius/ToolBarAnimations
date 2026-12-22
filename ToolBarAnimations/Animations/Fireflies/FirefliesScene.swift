import Foundation
import Metal
import simd

struct FirefliesSettings: SceneSettings {
    enum Trees: String, Codable, CaseIterable, Sendable {
        case none, pines, broadleaf, birches
    }

    var amount = 0.55
    var size = 1.0
    var speed = 1.0
    var reach = 0.8
    var blink = FirefliesSwarm.Blink.flash
    var pace = 1.0
    var unison = 0.0
    var distant = 0.6
    var pointer = FirefliesSwarm.Pointer.attract

    var hasSky = true
    var trees = Trees.pines
    var density = 0.6
    var pond = false
    var grass = 0.7
    var ferns = 0.6
    var mushrooms = 0.12
    var wind = 0.25
    var owl = true
    var stag = true

    var moonPosition = 0.63
    var moonHeight = 0.72
    var moonSize = 0.45
    var shafts = 0.6
    var mist = 0.6
    var brightness = 1.0

    var light = RGBA(0.80, 1, 0.28)
    var accent = RGBA(1, 0.72, 0.24)
    var variety = 0.15
    var spore = RGBA(0.25, 0.95, 0.80)
    var moon = RGBA(0.80, 0.90, 1)
    var sky = RGBA(0.03, 0.06, 0.14)
    var horizon = RGBA(0.08, 0.20, 0.27)
    var mistColor = RGBA(0.13, 0.27, 0.33)
    var forest = RGBA(0.02, 0.05, 0.06)
    var foliage = RGBA(0.36, 0.52, 0.24)
}

/// A forest at night. Every firefly really lights the bark, moss and grass around it.
final class FirefliesScene: ToolbarScene {
    static let info = SceneInfo(id: "fireflies", title: "Fireflies", symbol: "sparkles", summary: "A misty forest at night. Fireflies light up the trees around them and gather at your pointer; an owl keeps watch.")

    static var controls: [ControlGroup<FirefliesSettings>] {
        [
            ControlGroup("Fireflies", [
                .slider("Amount", \.amount, 0...1),
                .slider("Size", \.size, 0.5...2, .times),
                .slider("Speed", \.speed, 0.2...2.5, .times),
                .slider("Light", \.reach, 0...1.5),
                .slider("In the distance", \.distant, 0...1),
                .choice("Pointer", \.pointer),
            ]),
            ControlGroup("Blinking", [
                .choice("Rhythm", \.blink),
                .slider("Pace", \.pace, 0.4...2.5, .times),
                .slider("In unison", \.unison, 0...1),
            ]),
            ControlGroup("Forest", [
                .toggle("Night sky", \.hasSky),
                .choice("Trees", \.trees).when(\.hasSky),
                .slider("Density", \.density, 0.1...1).when { $0.hasSky && $0.trees != .none },
                .toggle("Pond", \.pond).when(\.hasSky),
                .slider("Grass", \.grass, 0...1),
                .slider("Ferns", \.ferns, 0...1),
                .slider("Mushrooms", \.mushrooms, 0...1),
                .slider("Wind", \.wind, 0...1),
                .toggle("Owl", \.owl).when { $0.hasSky && $0.trees != .none },
                .toggle("Stag", \.stag).when { $0.hasSky && !$0.pond },
            ]),
            ControlGroup("Moonlight", [
                .slider("Moon", \.moonPosition, 0...1),
                .slider("Its height", \.moonHeight, 0.2...1.2),
                .slider("Its size", \.moonSize, 0...1),
                .slider("Shafts", \.shafts, 0...1),
                .slider("Mist", \.mist, 0...1),
                .slider("Brightness", \.brightness, 0.3...1.6),
            ]),
            ControlGroup("Colors", [
                .color("Fireflies", \.light),
                .color("Some others", \.accent),
                .slider("How many", \.variety, 0...1),
                .color("Mushrooms", \.spore).when { $0.mushrooms > 0 },
                .color("Moon", \.moon).when(\.hasSky),
                .color("Sky", \.sky).when(\.hasSky),
                .color("Horizon", \.horizon).when(\.hasSky),
                .color("Mist", \.mistColor).when(\.hasSky),
                .color("Trees", \.forest).when(\.hasSky),
                .color("Plants", \.foliage),
            ]),
        ]
    }

    /// Must match FirefliesForest in FirefliesForest.metal.
    private struct Forest {
        var top: SIMD4<Float>, low: SIMD4<Float>, trees: SIMD4<Float>, mist: SIMD4<Float>, moon: SIMD4<Float>
        var moonHeight: Float, moonSize: Float, density: Float, kind: Float, owl: Float, pond: Float, shafts: Float
    }

    /// Must match FirefliesGlow in Fireflies.metal.
    private struct Uniforms {
        var fly: SIMD4<Float>, ambient: SIMD4<Float>, haze: SIMD4<Float>, blade: SIMD4<Float>, spore: SIMD4<Float>
        var pointer: SIMD4<Float>
        var unit: Float, clock: Float, bins: Float, wind: Float
    }

    private let settings: FirefliesSettings
    private let layout: Layout
    private var uniforms: Uniforms
    private var swarm: FirefliesSwarm
    private var visitors: FirefliesVisitors
    private let undergrowth: FirefliesUndergrowth
    private let plants: SpriteSheet
    private let forest: Forest?
    private let scenery: BakedPicture?, relief: BakedPicture?
    private let sparks: MTLBuffer, sparkCount: Int

    init(settings: FirefliesSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        let u = layout.height / 39
        func scenery(_ color: RGBA) -> RGBA { layout.isDark ? color : color.lighter(0.55) }
        func packed(_ color: RGBA, _ w: Double = 1) -> SIMD4<Float> { SIMD4(Float(color.red), Float(color.green), Float(color.blue), Float(w)) }

        let level = 0.62 * settings.brightness, hasTrees = settings.hasSky && settings.trees != .none
        // Plants close by get their light from the moon and the pale mist.
        let night = settings.moon.mixed(with: settings.mistColor, 0.45)
        let ambient = SIMD4(Float(night.red * level), Float(night.green * level), Float(night.blue * level), 1) * 1.35
        uniforms = Uniforms(
            fly: settings.light.light(Float(settings.reach)), ambient: ambient, haze: packed(scenery(settings.mistColor), settings.hasSky ? 0.6 * settings.mist : 0),
            blade: packed(settings.foliage), spore: packed(settings.spore, 0.9), pointer: SIMD4(0, 0, 13 * u, 0),
            unit: u, clock: 40, bins: 400, wind: Float(settings.wind)
        )
        // Beside the menu titles, on the side away from the camera housing.
        let owlX: Float? = settings.owl && hasTrees ? layout.width / u * (layout.width / u > 600 ? 0.395 : 0.22) : nil
        let new = settings.hasSky ? Forest(
            top: packed(scenery(settings.sky)), low: packed(scenery(settings.horizon)), trees: packed(settings.forest), mist: packed(scenery(settings.mistColor), settings.mist),
            moon: packed(settings.moon, settings.moonPosition * Double(layout.width)),
            moonHeight: Float(settings.moonHeight), moonSize: Float(settings.moonSize) * 13, density: hasTrees ? Float(settings.density) : 0,
            kind: settings.trees == .birches ? 2 : settings.trees == .broadleaf ? 1 : 0, owl: owlX ?? -1, pond: settings.pond ? 8 : 0, shafts: Float(settings.shafts)
        ) : nil
        forest = new
        self.scenery = new.map { BakedPicture("firefliesScenery", $0, layout: layout) }
        relief = new.map { BakedPicture("firefliesRelief", $0, layout: layout) }
        swarm = FirefliesSwarm(settings, layout, unit: u, bins: 400)
        undergrowth = FirefliesUndergrowth(settings, layout, unit: u)
        visitors = FirefliesVisitors(settings, layout, unit: u, owl: owlX.map { SIMD2($0 * u, layout.height - 15.6 * u) }, ground: layout.height - 5.6 * u, ambient: ambient * 1.3)
        plants = FirefliesPictures.plants()
        var random = Random(seed: 3)
        sparkCount = settings.hasSky ? Int(layout.width / u * Float(settings.distant) * 0.3) : 0
        sparks = GPU.shared.makeBuffer((0..<sparkCount).map { _ in SIMD4(random.float() * layout.width, layout.height - random.float(8...21) * u, random.float(), random.float()) })
    }

    func step(_ dt: Float, _ input: SceneInput) {
        uniforms.clock += dt
        if let pointer = input.pointer {
            if uniforms.pointer.y < 0.02 { uniforms.pointer.x = pointer.x }
            uniforms.pointer.x += (pointer.x - uniforms.pointer.x) * min(1, 12 * dt)
            uniforms.pointer.y += (1 - uniforms.pointer.y) * min(1, 6 * dt)
        } else {
            uniforms.pointer.y -= uniforms.pointer.y * min(1, 2.5 * dt)
        }
        swarm.step(dt, input.pointer)
        visitors.step(dt, input.pointer)
    }

    func draw(in frame: Frame) {
        if let forest, let scenery { scenery.draw(in: frame, with: "firefliesNight", forest) }
        swarm.prepare()
        frame.instances(vertex: "firefliesFarVertex", fragment: "firefliesGlowFragment", sparks, count: sparkCount, vertexCount: 4, uniforms)
        if let relief, settings.reach > 0 {
            frame.encoder.setFragmentTexture(relief.texture, index: 0)
            frame.moving(vertex: "firefliesLitVertex", fragment: "firefliesLitFragment", swarm.lights, vertexCount: 4, uniforms)
        }
        visitors.draw(in: frame)

        swarm.field.withUnsafeBytes { frame.encoder.setVertexBytes($0.baseAddress!, length: $0.count, index: 3) }
        grow(undergrowth.backGrass, in: frame)
        show(undergrowth.backPlants, in: frame)
        frame.instances(vertex: "firefliesHaloVertex", fragment: "firefliesHaloFragment", undergrowth.mushrooms.buffer, count: undergrowth.mushrooms.count, vertexCount: 4, uniforms)
        show(undergrowth.mushrooms, in: frame)
        show(undergrowth.frontPlants, in: frame)
        grow(undergrowth.frontGrass, in: frame)
        frame.moving(vertex: "firefliesGlowVertex", fragment: "firefliesGlowFragment", swarm.lights, vertexCount: 4, uniforms)
    }

    private func grow(_ bed: FirefliesUndergrowth.Bed, in frame: Frame) {
        frame.instances(vertex: "firefliesBladeVertex", fragment: "firefliesBladeFragment", bed.buffer, count: bed.count, vertexCount: 12, uniforms)
    }

    private func show(_ bed: FirefliesUndergrowth.Bed, in frame: Frame) {
        frame.encoder.setFragmentTexture(plants.texture, index: 0)
        frame.instances(vertex: "firefliesPlantVertex", fragment: "firefliesPlantFragment", bed.buffer, count: bed.count, vertexCount: 12, uniforms)
    }
}
