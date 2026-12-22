import Foundation

struct AquariumSettings: SceneSettings {
    enum Place: String, Codable, CaseIterable { case reef, kelp, deep, pond, open }
    enum Touch: String, Codable, CaseIterable { case scare, attract, ignore }

    var place = Place.reef
    var fish = 0.5
    var school = 0.5
    var jellies = 0.0
    var visitors = true
    var size = 1.0
    var speed = 1.0
    var touch = Touch.scare

    var corals = 0.7
    var plants = 0.5
    var bubbles = 0.4
    var background = true
    var rays = 0.6
    var caustics = 0.6

    var top = RGBA(0.05, 0.5, 0.68)
    var deep = RGBA(0.01, 0.12, 0.32)
    var light = RGBA(0.72, 0.97, 1)
    var sand = RGBA(0.74, 0.66, 0.5)
    var plant = RGBA(0.2, 0.62, 0.24)
    var glow = RGBA(0.95, 0.55, 0.8)
}

extension AquariumScene {
    static var themes: [Theme<AquariumSettings>] {
        [
            Theme("Coral reef"),
            Theme("Deep sea") {
                $0.place = .deep
                $0.fish = 0.35
                $0.school = 0.25
                $0.jellies = 0.35
                $0.visitors = false
                $0.speed = 0.7
                $0.corals = 0
                $0.plants = 0.15
                $0.bubbles = 0.1
                $0.rays = 0
                $0.caustics = 0
                $0.top = RGBA(0.012, 0.07, 0.17)
                $0.deep = RGBA(0.004, 0.015, 0.055)
                $0.light = RGBA(0.35, 0.75, 1)
                $0.sand = RGBA(0.16, 0.2, 0.28)
                $0.plant = RGBA(0.45, 0.12, 0.3)
                $0.glow = RGBA(0.25, 0.75, 1)
            },
            Theme("Koi pond") {
                $0.place = .pond
                $0.fish = 0.5
                $0.school = 0
                $0.visitors = false
                $0.speed = 0.8
                $0.touch = .attract
                $0.corals = 0
                $0.plants = 0.5
                $0.bubbles = 0
                $0.rays = 0.6
                $0.caustics = 0.55
                $0.top = RGBA(0.12, 0.4, 0.36)
                $0.deep = RGBA(0.01, 0.12, 0.13)
                $0.light = RGBA(0.85, 1, 0.92)
                $0.sand = RGBA(0.62, 0.6, 0.5)
                $0.plant = RGBA(0.25, 0.55, 0.2)
            },
            Theme("Jellyfish") {
                $0.place = .open
                $0.fish = 0
                $0.school = 0
                $0.jellies = 0.75
                $0.visitors = false
                $0.speed = 0.75
                $0.corals = 0
                $0.plants = 0
                $0.bubbles = 0.15
                $0.rays = 0.25
                $0.caustics = 0
                $0.top = RGBA(0.12, 0.1, 0.42)
                $0.deep = RGBA(0.03, 0.01, 0.13)
                $0.light = RGBA(0.6, 0.62, 1)
                $0.glow = RGBA(1, 0.45, 0.72)
            },
            Theme("Kelp forest") {
                $0.place = .kelp
                $0.fish = 0.3
                $0.school = 0.8
                $0.corals = 0.1
                $0.plants = 0.75
                $0.bubbles = 0.3
                $0.rays = 0.95
                $0.caustics = 0.4
                $0.top = RGBA(0.16, 0.5, 0.42)
                $0.deep = RGBA(0.01, 0.13, 0.14)
                $0.light = RGBA(0.95, 1, 0.68)
                $0.sand = RGBA(0.45, 0.46, 0.34)
                $0.plant = RGBA(0.42, 0.46, 0.1)
            },
            Theme("Minimal") {
                $0.place = .open
                $0.fish = 0.12
                $0.school = 0.7
                $0.visitors = false
                $0.speed = 0.8
                $0.corals = 0
                $0.plants = 0
                $0.bubbles = 0.2
                $0.background = false
            },
            Theme("Blue water") {
                $0.place = .open
                $0.fish = 0.2
                $0.school = 1
                $0.jellies = 0.1
                $0.corals = 0
                $0.plants = 0
                $0.bubbles = 0.3
                $0.rays = 1
                $0.top = RGBA(0.03, 0.42, 0.78)
                $0.deep = RGBA(0.005, 0.07, 0.3)
                $0.light = RGBA(0.7, 0.92, 1)
            },
        ]
    }

    static var controls: [ControlGroup<AquariumSettings>] {
        let isSea: (AquariumSettings) -> Bool = { $0.place != .pond }
        let hasFloor: (AquariumSettings) -> Bool = { $0.place != .pond && $0.place != .open }
        return [
            ControlGroup("Animals", [
                .slider("Fish", \.fish, 0...1),
                .slider("School", \.school, 0...1).when(isSea),
                .slider("Jellyfish", \.jellies, 0...1).when(isSea),
                .toggle("Turtle and ray pass by", \.visitors).when(isSea),
                .slider("Size", \.size, 0.6...1.6, .times),
                .slider("Speed", \.speed, 0.3...2.5, .times),
                .choice("Pointer", \.touch),
            ]),
            ControlGroup("Place", [
                .choice("Place", \.place),
                .slider("Corals", \.corals, 0...1).when(hasFloor),
                .slider("Plants", \.plants, 0...1).when { $0.place != .open },
                .slider("Bubbles", \.bubbles, 0...1).when(isSea),
                .toggle("Fill the background", \.background),
            ]),
            ControlGroup("Light", [
                .slider("Rays from above", \.rays, 0...1),
                .slider("Dancing light", \.caustics, 0...1),
            ]),
            ControlGroup("Colors", [
                .color("Upper water", \.top),
                .color("Deep water", \.deep),
                .color("Light", \.light),
                .color("Ground", \.sand).when { $0.place != .open },
                .color("Plants", \.plant).when { $0.place != .open && $0.place != .pond },
                .color("Jellyfish and anemones", \.glow).when(isSea),
            ]),
        ]
    }
}
