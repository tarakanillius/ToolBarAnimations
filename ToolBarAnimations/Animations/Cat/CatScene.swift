import AppKit
import simd

struct CatSettings: SceneSettings {
    enum Coat: String, Codable, CaseIterable, Sendable {
        case ginger, black, tuxedo, calico, siamese, grey, white, custom
    }

    enum Place: String, Codable, CaseIterable, Sendable {
        case none, fence, roofs, window
    }

    var coat = Coat.ginger
    var size = 1.0
    var fluff = 0.25
    var energy = 0.55
    var tempo = 1.0
    var chasesPointer = true
    var toy = CatToys.Toy.yarn
    var dreams = true

    var hasFriend = false
    var friend = Coat.black

    var place = Place.fence
    var life = 0.6
    var plants = true
    var lamp = 0.72
    var brightness = 1.0

    var fur = RGBA(0.55, 0.42, 0.34)
    var marks = RGBA(0.26, 0.18, 0.14)
    var eyes = RGBA(0.70, 0.66, 0.30)
    var toyColor = RGBA(0.90, 0.22, 0.32)
    var sky = RGBA(0.13, 0.17, 0.33)
    var horizon = RGBA(0.50, 0.33, 0.38)
    var distance = RGBA(0.05, 0.16, 0.12)
    var wood = RGBA(0.48, 0.34, 0.25)
    var glow = RGBA(1, 0.72, 0.42)
}

/// A cat that lives on the lower edge of the menu bar. It strolls, plays, washes and sleeps,
/// and hunts the pointer when it comes by.
final class CatScene: ToolbarScene {
    static let info = SceneInfo(id: "cat", title: "Cat", symbol: "cat", summary: "A cat with a mind of its own. It strolls, plays with yarn, washes, naps and hunts your pointer.")

    static var controls: [ControlGroup<CatSettings>] {
        [
            ControlGroup("Cat", [
                .choice("Coat", \.coat),
                .slider("Size", \.size, 0.6...1.25, .times),
                .slider("Fluff", \.fluff, 0...1),
                .slider("Energy", \.energy, 0...1),
                .slider("Tempo", \.tempo, 0.5...1.6, .times),
                .toggle("Hunts the pointer", \.chasesPointer),
                .toggle("Dreams", \.dreams),
            ]),
            ControlGroup("Company", [
                .choice("Toy", \.toy),
                .toggle("Second cat", \.hasFriend),
                .choice("Its coat", \.friend).when(\.hasFriend),
            ]),
            ControlGroup("Place", [
                .choice("Setting", \.place),
                .slider("Windows, rain", \.life, 0...1).when { $0.place == .roofs || $0.place == .window },
                .toggle("Flower pots", \.plants).when { $0.place == .window },
                .slider("Light from", \.lamp, 0...1),
                .slider("Brightness", \.brightness, 0.4...1.4),
            ]),
            ControlGroup("Colors", [
                .color("Fur", \.fur).when { $0.coat == .custom || $0.hasFriend && $0.friend == .custom },
                .color("Markings", \.marks).when { $0.coat == .custom || $0.hasFriend && $0.friend == .custom },
                .color("Eyes", \.eyes),
                .color("Toy", \.toyColor).when { $0.toy != .none },
                .color("Light", \.glow),
                .color("Sky", \.sky).when { $0.place != .none },
                .color("Horizon", \.horizon).when { $0.place != .none },
                .color("Distance", \.distance).when { $0.place != .none },
                .color("Wood or tiles", \.wood).when { $0.place != .none },
            ]),
        ]
    }

    /// Must match CatSetting in CatSetting.metal.
    private struct Setting {
        var top: SIMD4<Float>, low: SIMD4<Float>, land: SIMD4<Float>, wood: SIMD4<Float>, glow: SIMD4<Float>
        var kind: Float, ground: Float, life: Float
    }

    private struct Dream {
        var position: SIMD2<Float>, age: Float
    }

    private let settings: CatSettings
    private let layout: Layout
    private let unit: Float
    /// Pixels per cat unit, and where the cat walks.
    private let scale: Float, ground: Float
    private let setting: Setting?, backdrop: BakedPicture?
    private let light: SIMD4<Float>, rim: SIMD4<Float>
    private var cats: [CatActor]
    private var toy: CatToys
    private let pots: SpriteSheet?
    private let letters: SpriteSheet
    private var dreams: [Dream] = [], untilDream: Float = 0

    init(settings: CatSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        let u = layout.height / 39
        unit = u
        scale = 1.7 * u * Float(settings.size)
        func scenery(_ color: RGBA) -> RGBA { layout.isDark ? color : color.lighter(0.55) }
        func packed(_ color: RGBA, _ w: Double = 1) -> SIMD4<Float> { SIMD4(Float(color.red), Float(color.green), Float(color.blue), Float(w)) }

        let step: Double = switch settings.place {
        case .none: 1
        case .fence, .roofs: 5.5
        case .window: 5
        }
        ground = layout.height - Float(step) * u
        let lampX = settings.lamp * Double(layout.width / u)
        let new = settings.place == .none ? nil : Setting(
            top: packed(scenery(settings.sky)), low: packed(scenery(settings.horizon)), land: packed(layout.isDark ? settings.distance : settings.distance.lighter(0.22)), wood: packed(settings.wood), glow: packed(settings.glow, lampX),
            kind: settings.place == .fence ? 1 : settings.place == .roofs ? 2 : 3, ground: Float(step), life: Float(settings.life)
        )
        setting = new
        backdrop = new.map { BakedPicture("catScenery", $0, layout: layout) }

        let level = settings.brightness * (settings.place == .roofs ? 0.82 : 1)
        let warm = RGBA.white.mixed(with: settings.glow, 0.28).mixed(with: settings.place == .none ? .white : settings.sky.lighter(0.4), 0.18)
        light = packed(RGBA(warm.red * level, warm.green * level, warm.blue * level), settings.lamp < 0.5 ? -1 : 1)
        rim = packed(settings.glow, settings.place == .none ? 0.7 : 1)

        let scale = scale, width = layout.width / scale
        let hidden = layout.notch.map { $0.lowerBound / scale...$0.upperBound / scale }
        let stage = CatActor.Stage(width: width, hidden: hidden, energy: Float(settings.energy), tempo: Float(settings.tempo), chasesPointer: settings.chasesPointer, isPreview: layout.isPreview)
        let start = width * (layout.isPreview ? 0.42 : 0.36)
        cats = [CatActor(coat: Self.coat(settings.coat, settings, seed: 2), stage: stage, x: start, seed: 8, mood: layout.isPreview ? .sitting : .strolling)]
        if settings.hasFriend {
            cats.insert(CatActor(coat: Self.coat(settings.friend, settings, seed: 7), stage: stage, x: width * (layout.isPreview ? 0.78 : 0.66), seed: 21, mood: .loafing), at: 0)
        }
        toy = CatToys(settings.toy, x: width * (layout.isPreview ? 0.66 : 0.40), width: width, ceiling: 24 / Float(settings.size), hidden: hidden, color: settings.toyColor)
        pots = settings.place == .window && settings.plants ? CatPictures.pots() : nil
        letters = SpriteSheet(text: ["z"], font: .systemFont(ofSize: 26, weight: .semibold), color: settings.glow.lighter(0.5))
    }

    private static func coat(_ coat: CatSettings.Coat, _ settings: CatSettings, seed: Float) -> CatActor.Coat {
        // Base, markings, third color, pattern of Cat.metal.
        let look: (RGBA, RGBA, RGBA, Float) = switch coat {
        case .ginger: (RGBA(0.73, 0.52, 0.33), RGBA(0.45, 0.25, 0.12), RGBA(0.93, 0.85, 0.75), 1)
        case .black: (RGBA(0.115, 0.105, 0.115), RGBA(0.18, 0.165, 0.17), .white, 0)
        case .tuxedo: (RGBA(0.115, 0.11, 0.12), RGBA(0.90, 0.89, 0.87), .white, 2)
        case .calico: (RGBA(0.80, 0.46, 0.20), RGBA(0.13, 0.11, 0.11), RGBA(0.91, 0.89, 0.85), 3)
        case .siamese: (RGBA(0.84, 0.76, 0.65), RGBA(0.20, 0.13, 0.10), .white, 4)
        case .grey: (RGBA(0.36, 0.385, 0.43), RGBA(0.50, 0.53, 0.58), .white, 0)
        case .white: (RGBA(0.89, 0.87, 0.84), RGBA(0.97, 0.95, 0.93), .white, 0)
        case .custom: (settings.fur, settings.marks, settings.fur.lighter(0.6), 1)
        }
        func packed(_ color: RGBA, _ w: Float) -> SIMD4<Float> { SIMD4(Float(color.red), Float(color.green), Float(color.blue), w) }
        let eye = coat == .siamese ? RGBA(0.36, 0.58, 0.82) : settings.eyes
        return CatActor.Coat(base: packed(look.0, look.3), second: packed(look.1, Float(settings.fluff)), third: packed(look.2, seed), eye: packed(eye, 1))
    }

    func step(_ dt: Float, _ input: SceneInput) {
        let pointer = input.pointer.map { SIMD2($0.x / scale, (ground - $0.y) / scale) }
        for i in cats.indices {
            let other = cats.count > 1 ? cats[1 - i].x : nil
            // The second cat minds its own business; the first one hunts and plays.
            var idle = CatToys.none
            if i == cats.count - 1 { cats[i].step(dt, pointer, &toy, other: other) } else { cats[i].step(dt, nil, &idle, other: other) }
        }
        toy.perch = toy.kind == .butterfly && cats.last!.mood == .sleeping ? cats.last!.perch : nil
        toy.step(dt, pointer)
        stepDreams(dt)
    }

    private func stepDreams(_ dt: Float) {
        guard settings.dreams else { return }
        untilDream -= dt
        if untilDream < 0 {
            for cat in cats { if let place = cat.dreams { dreams.append(Dream(position: place, age: 0)) } }
            untilDream = 1.7
        }
        for i in dreams.indices {
            dreams[i].age += dt
            dreams[i].position += SIMD2(0.9 + 1.1 * sin(dreams[i].age * 2.2), 2.6) * dt
        }
        dreams.removeAll { $0.age > 3.4 }
    }

    func draw(in frame: Frame) {
        if let setting, let backdrop { backdrop.draw(in: frame, with: "catAir", setting) }
        if let pots { frame.sprites(pots, placePots(pots)) }
        for cat in cats where !layout.isHidden(cat.x * scale, margin: 20 * scale) { cat.draw(in: frame, scale: scale, ground: ground, light: light, rim: rim) }
        if !layout.isHidden(toy.position.x * scale, margin: 8 * scale) { toy.draw(in: frame, ground: ground, scale: scale, color: settings.toyColor.simd, light: light) }
        frame.sprites(letters, dreams.map {
            let t = $0.age / 3.4, size = (0.9 + 1.5 * t) * scale
            return Sprite(center: SIMD2($0.position.x * scale, ground - $0.position.y * scale), halfSize: SIMD2(size * 0.62, size), alpha: min(1, $0.age * 3) * (1 - t) * 0.85, rotation: 0.2 * sin($0.age * 2))
        })
    }

    private func placePots(_ sheet: SpriteSheet) -> [Sprite] {
        // Groups stand beside the posts of the window, where the curtains hang.
        let pane = 74 * unit, half = SIMD2<Float>(8, 10) * unit
        return stride(from: Float(0), through: layout.width + pane, by: pane).enumerated().flatMap { i, post in
            [(-9.5, i * 2), (10.5, i * 2 + 1)].map { (dx: Float, kind: Int) in
                Sprite(center: SIMD2(post + dx * unit, ground - half.y + 0.4 * unit), halfSize: half * (0.85 + 0.15 * Float((i * 5 + kind) % 3)) , frame: (kind * 7 + i) % sheet.count)
            }
        }.map { pot in
            var pot = pot
            pot.center.y = ground - pot.halfSize.y + 0.4 * unit
            pot.tint = SIMD4(light.x * 0.8, light.y * 0.8, light.z * 0.8, 1)
            return pot
        }
    }
}

extension CatToys {
    static var none: CatToys { CatToys(.none, x: 0, width: 1, ceiling: 1, color: .white) }
}
