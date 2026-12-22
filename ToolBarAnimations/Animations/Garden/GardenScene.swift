import Foundation
import Metal
import simd

struct GardenSettings: SceneSettings {
    enum Backdrop: String, Codable, CaseIterable, Sendable {
        case clear, soft, hills, night
    }

    var grass = 0.65
    var height = 0.6
    var closeUp = true
    var wind = 0.42
    var windSpeed = 1.0

    var flowers = 0.55
    var flowerSize = 1.0
    var poppies = 0.75
    var daisies = 0.55
    var lavender = 0.45
    var tulips = 0.0
    var cornflowers = 0.65
    var dandelions = 0.35
    var tallGrass = 0.12
    var wheat = 0.0

    var butterflies = 7.0
    var wings = GardenVisitors.Wings.mixed
    var bees = 4.0
    var rabbit = true
    var visitorSize = 1.0
    var pollen = 0.5
    var seeds = 0.35
    var dew = 0.2

    var backdrop = Backdrop.soft
    var sunPosition = 0.76
    var sunHeight = 0.95
    var rays = 0.6
    var bokeh = 0.8
    var brightness = 1.0

    var sky = RGBA(0.05, 0.16, 0.21)
    var horizon = RGBA(0.27, 0.42, 0.25)
    var distance = RGBA(0.08, 0.21, 0.14)
    var sun = RGBA(1, 0.80, 0.42)
    var blades = RGBA(0.47, 0.70, 0.18)
    var shade = RGBA(0.03, 0.12, 0.06)
    var poppy = RGBA(0.94, 0.17, 0.08)
    var tulip = RGBA(0.96, 0.30, 0.45)
    var tulipAccent = RGBA(1, 0.76, 0.20)
    var lavenderColor = RGBA(0.56, 0.42, 0.88)
    var cornflower = RGBA(0.20, 0.38, 0.96)
    var straw = RGBA(0.82, 0.68, 0.38)
    var dewColor = RGBA(0.85, 0.96, 1)
}

/// A meadow close to the ground: grass and flowers bend in gusts that travel across the menu
/// bar, butterflies and bees visit the blooms, and the pointer parts the blades.
final class GardenScene: ToolbarScene {
    static let info = SceneInfo(id: "garden", title: "Garden", symbol: "camera.macro", summary: "A living meadow with flowers in the wind, butterflies and bees. Your pointer parts the grass.")

    static var controls: [ControlGroup<GardenSettings>] {
        [
            ControlGroup("Meadow", [
                .slider("Grass", \.grass, 0...1),
                .slider("Height", \.height, 0.15...1),
                .slider("Wind", \.wind, 0...1),
                .slider("Wind speed", \.windSpeed, 0.2...2.5, .times),
                .toggle("Blades up close", \.closeUp),
            ]),
            ControlGroup("Flowers", [
                .slider("Amount", \.flowers, 0...1),
                .slider("Size", \.flowerSize, 0.6...1.5, .times),
                .slider("Poppies", \.poppies, 0...1),
                .slider("Daisies", \.daisies, 0...1),
                .slider("Lavender", \.lavender, 0...1),
                .slider("Tulips", \.tulips, 0...1),
                .slider("Cornflowers", \.cornflowers, 0...1),
                .slider("Dandelions", \.dandelions, 0...1),
                .slider("Tall grass", \.tallGrass, 0...1),
                .slider("Wheat", \.wheat, 0...1),
            ]),
            ControlGroup("Visitors", [
                .slider("Butterflies", \.butterflies, 0...20, .whole),
                .choice("Wings", \.wings).when { $0.butterflies >= 0.5 },
                .slider("Bees", \.bees, 0...15, .whole),
                .slider("Size", \.visitorSize, 0.6...1.8, .times),
                .toggle("Shy rabbit", \.rabbit),
                .slider("Pollen", \.pollen, 0...1),
                .slider("Seeds", \.seeds, 0...1),
                .slider("Dew", \.dew, 0...1),
            ]),
            ControlGroup("Light", [
                .choice("Backdrop", \.backdrop),
                .slider("Sun or moon", \.sunPosition, 0...1),
                .slider("Its height", \.sunHeight, 0.2...1.3),
                .slider("Rays", \.rays, 0...1).when { $0.backdrop != .clear },
                .slider("Soft spots", \.bokeh, 0...1).when { $0.backdrop != .clear },
                .slider("Brightness", \.brightness, 0.4...1.4),
            ]),
            ControlGroup("Colors", [
                .color("Sky", \.sky).when { $0.backdrop != .clear },
                .color("Horizon", \.horizon).when { $0.backdrop != .clear },
                .color("Distance", \.distance).when { $0.backdrop != .clear },
                .color("Light", \.sun),
                .color("Grass", \.blades),
                .color("Shade", \.shade),
                .color("Poppies", \.poppy).when { $0.poppies > 0 },
                .color("Lavender", \.lavenderColor).when { $0.lavender > 0 },
                .color("Tulips", \.tulip).when { $0.tulips > 0 },
                .color("More tulips", \.tulipAccent).when { $0.tulips > 0 },
                .color("Cornflowers", \.cornflower).when { $0.cornflowers > 0 },
                .color("Tall grass", \.straw).when { $0.tallGrass + $0.wheat > 0 },
                .color("Dew", \.dewColor).when { $0.dew > 0 },
            ]),
        ]
    }

    /// Must match GardenSky in GardenSky.metal.
    private struct Sky {
        var top: SIMD4<Float>, low: SIMD4<Float>, land: SIMD4<Float>, sun: SIMD4<Float>
        var kind: Float, bokeh: Float, rays: Float, height: Float
    }

    /// Must match GardenDew in Garden.metal.
    private struct Dew {
        var meadow: GardenField.Uniforms
        var color: SIMD4<Float>
        var radius: Float, share: Float
    }

    /// Must match GardenPollen in Garden.metal.
    private struct Pollen {
        var color: SIMD4<Float>, sun: SIMD4<Float>
        var drift: SIMD2<Float>
        var size: Float, unit: Float
    }

    private let settings: GardenSettings
    private let unit: Float
    private var field: GardenField
    private var visitors: GardenVisitors
    private let plants: SpriteSheet
    private let sky: Sky?
    private let backdrop: BakedPicture?
    private let motes: MTLBuffer
    private let moteCount: Int
    private var drift = SIMD2<Float>.zero

    init(settings: GardenSettings, layout: Layout) {
        self.settings = settings
        unit = layout.height / 39
        let isNight = settings.backdrop == .night
        // Black menu text needs a pale morning instead of deep colors.
        func scenery(_ color: RGBA) -> RGBA { layout.isDark ? color : color.lighter(0.62) }
        func packed(_ color: RGBA, _ w: Double) -> SIMD4<Float> { SIMD4(Float(color.red), Float(color.green), Float(color.blue), Float(w)) }

        let sunX = settings.sunPosition * Double(layout.width), level = settings.brightness
        // Under the moon everything turns dim and blue.
        let light = isNight ? RGBA(0.34 * level, 0.46 * level, 0.78 * level) : RGBA(level, level, level).mixed(with: RGBA(settings.sun.red * level, settings.sun.green * level, settings.sun.blue * level), 0.12)
        let hasSky = settings.backdrop != .clear
        let uniforms = GardenField.Uniforms(
            root: packed(settings.shade, 1), tip: packed(settings.blades, 1),
            haze: packed(scenery(settings.horizon.mixed(with: settings.distance, 0.5)), hasSky ? 0.62 : 0),
            light: packed(light, isNight ? 0.45 : 0.42), sun: packed(isNight ? settings.sun.darker(0.6) : settings.sun, sunX), unit: unit
        )
        field = GardenField(settings, layout, uniforms: uniforms)
        visitors = GardenVisitors(settings, layout, unit: unit, light: uniforms.light, field: field)
        plants = GardenPlants(
            poppy: settings.poppy, tulip: settings.tulip, tulipAccent: settings.tulipAccent, lavender: settings.lavenderColor, cornflower: settings.cornflower,
            stem: settings.blades.mixed(with: settings.shade, 0.3), straw: settings.straw
        ).sheet()
        sky = hasSky ? Sky(
            top: packed(scenery(settings.sky), 1), low: packed(scenery(settings.horizon), 1), land: packed(scenery(settings.distance), 1), sun: packed(settings.sun, sunX),
            kind: settings.backdrop == .soft ? 1 : settings.backdrop == .hills ? 2 : 3,
            bokeh: Float(settings.bokeh), rays: Float(settings.rays), height: Float(settings.sunHeight)
        ) : nil
        backdrop = sky.map { BakedPicture("gardenScenery", $0, layout: layout) }
        var random = Random(seed: 61)
        moteCount = Int(layout.width / unit * Float(settings.pollen) * 0.16)
        motes = GPU.shared.makeBuffer((0..<moteCount).map { _ in SIMD4(random.float(), random.float(), pow(random.float(), 1.6), random.float()) })
    }

    func step(_ dt: Float, _ input: SceneInput) {
        field.step(dt, input.pointer)
        visitors.step(dt, input.pointer, field)
        drift += SIMD2(5 + 26 * Float(settings.wind), 2.2) * unit * Float(settings.windSpeed) * dt
    }

    func draw(in frame: Frame) {
        if let sky, let backdrop { backdrop.draw(in: frame, with: "gardenSky", sky) }
        for (index, layer) in field.layers.enumerated() {
            if index == 2 { visitors.drawRabbit(in: frame) }
            if layer.isGrass {
                frame.instances(vertex: "gardenBladeVertex", fragment: "gardenBladeFragment", layer.buffer, count: layer.count, vertexCount: 14, field.uniforms)
            } else {
                frame.encoder.setFragmentTexture(plants.texture, index: 0)
                frame.instances(vertex: "gardenPlantVertex", fragment: "gardenPlantFragment", layer.buffer, count: layer.count, vertexCount: 18, field.uniforms)
            }
        }
        if settings.dew > 0, let lawn = field.dewy {
            let dew = Dew(meadow: field.uniforms, color: settings.dewColor.simd, radius: 2.6 * unit, share: Float(settings.dew) * 0.6)
            frame.instances(vertex: "gardenDewVertex", fragment: "gardenDotFragment", lawn.buffer, count: lawn.count, vertexCount: 4, dew)
        }
        let pollen = Pollen(color: settings.sun.mixed(with: .white, 0.35).simd(alpha: 0.75), sun: field.uniforms.sun, drift: drift, size: 1, unit: unit)
        frame.instances(vertex: "gardenPollenVertex", fragment: "gardenDotFragment", motes, count: moteCount, vertexCount: 4, pollen)
        visitors.draw(in: frame)
    }
}
