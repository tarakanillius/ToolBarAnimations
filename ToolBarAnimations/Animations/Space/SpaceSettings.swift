struct SpaceSettings: SceneSettings {
    enum Flight: String, Codable, CaseIterable {
        case cruise, warp
    }

    enum Planets: String, Codable, CaseIterable {
        case mixed, giants, frozen, molten, horizon, none
    }

    var flight = Flight.cruise
    var speed = 1.0
    var warpLength = 0.5
    var parallax = 0.5

    var nebula = 0.7
    var dust = 0.7
    var stars = 0.6
    var starSize = 1.0
    var spikes = 0.7
    var twinkle = 0.5
    var galaxies = 0.12

    var planets = Planets.mixed
    var planetCount = 4.0
    var planetSize = 1.0
    var rings = true
    var spin = 1.0

    var asteroids = 0.0
    var blackHole = false
    var comets = true
    var ships = true

    var gasA = RGBA(0.16, 0.3, 0.95)
    var gasB = RGBA(0.78, 0.2, 0.75)
    var gasC = RGBA(1, 0.52, 0.5)
    var sky = RGBA(0.01, 0.012, 0.035)
    var sun = RGBA(1, 0.95, 0.86)
}

extension SpaceScene {
    static var themes: [Theme<SpaceSettings>] {
        [
            Theme("Nebula voyage"),
            Theme("Ringed giants") {
                $0.planets = .giants
                $0.planetCount = 3
                $0.planetSize = 1.5
                $0.nebula = 0.45
                $0.dust = 1
                $0.gasA = RGBA(0.5, 0.26, 0.12)
                $0.gasB = RGBA(0.85, 0.5, 0.25)
                $0.gasC = RGBA(1, 0.85, 0.6)
                $0.sky = RGBA(0.022, 0.012, 0.01)
                $0.sun = RGBA(1, 0.88, 0.7)
            },
            Theme("Black hole") {
                $0.blackHole = true
                $0.planets = .none
                $0.nebula = 0.3
                $0.gasA = RGBA(0.75, 0.16, 0.06)
                $0.gasB = RGBA(0.3, 0.12, 0.35)
                $0.gasC = RGBA(1, 0.62, 0.24)
                $0.sky = RGBA(0.006, 0.005, 0.012)
                $0.stars = 0.8
                $0.speed = 0.4
            },
            Theme("Asteroid belt") {
                $0.asteroids = 0.75
                $0.planets = .molten
                $0.planetCount = 2
                $0.nebula = 0.5
                $0.gasA = RGBA(0.1, 0.32, 0.36)
                $0.gasB = RGBA(0.55, 0.25, 0.14)
                $0.gasC = RGBA(1, 0.6, 0.3)
                $0.sky = RGBA(0.012, 0.016, 0.02)
                $0.speed = 1.4
            },
            Theme("Blue horizon") {
                $0.planets = .horizon
                $0.nebula = 0.25
                $0.gasA = RGBA(0.1, 0.28, 0.7)
                $0.gasB = RGBA(0.15, 0.5, 0.75)
                $0.gasC = RGBA(0.75, 0.9, 1)
                $0.sky = RGBA(0.004, 0.008, 0.024)
                $0.stars = 0.75
                $0.speed = 0.6
            },
            Theme("Ice worlds") {
                $0.planets = .frozen
                $0.planetCount = 5
                $0.planetSize = 1.15
                $0.nebula = 0.8
                $0.dust = 0.35
                $0.gasA = RGBA(0.05, 0.45, 0.6)
                $0.gasB = RGBA(0.25, 0.75, 0.75)
                $0.gasC = RGBA(0.85, 1, 0.92)
                $0.sky = RGBA(0.006, 0.022, 0.035)
                $0.sun = RGBA(0.88, 0.96, 1)
            },
            Theme("Warp speed") {
                $0.flight = .warp
                $0.stars = 0.75
                $0.nebula = 1
                $0.gasA = RGBA(0.1, 0.25, 1)
                $0.gasB = RGBA(0.45, 0.15, 0.95)
                $0.gasC = RGBA(0.6, 0.82, 1)
            },
            Theme("Deep field") {
                $0.galaxies = 0.9
                $0.nebula = 0.2
                $0.gasA = RGBA(0.1, 0.2, 0.6)
                $0.gasB = RGBA(0.3, 0.15, 0.55)
                $0.gasC = RGBA(0.5, 0.5, 0.9)
                $0.planets = .none
                $0.stars = 0.35
                $0.spikes = 1
                $0.speed = 0.5
                $0.sky = RGBA(0.008, 0.008, 0.016)
            },
        ]
    }

    static var controls: [ControlGroup<SpaceSettings>] {
        [
            ControlGroup("Flight", [
                .choice("Drive", \.flight),
                .slider("Speed", \.speed, 0...4, .times),
                .slider("Streak length", \.warpLength, 0.1...1).when { $0.flight == .warp },
                .slider("Pointer parallax", \.parallax, 0...1),
            ]),
            ControlGroup("Sky", [
                .slider("Nebula", \.nebula, 0...1),
                .slider("Dust lanes", \.dust, 0...1).when { $0.nebula > 0 },
                .slider("Galaxies", \.galaxies, 0...1),
                .slider("Stars", \.stars, 0...1),
                .slider("Star size", \.starSize, 0.5...2, .times),
                .slider("Star spikes", \.spikes, 0...1),
                .slider("Twinkle", \.twinkle, 0...1),
            ]),
            ControlGroup("Worlds", [
                .choice("Planets", \.planets),
                .slider("Number", \.planetCount, 1...8, .whole).when { $0.planets != .none && $0.planets != .horizon },
                .slider("Size", \.planetSize, 0.4...2, .times).when { $0.planets != .none },
                .slider("Rotation", \.spin, 0...5, .times).when { $0.planets != .none },
                .toggle("Rings", \.rings).when { $0.planets != .none && $0.planets != .horizon },
            ]),
            ControlGroup("Sights", [
                .toggle("Black hole", \.blackHole),
                .slider("Asteroids", \.asteroids, 0...1),
                .toggle("Comets", \.comets),
                .toggle("Passing ships", \.ships),
            ]),
            ControlGroup("Colors", [
                .color("Outer gas", \.gasA),
                .color("Inner gas", \.gasB),
                .color("Hot light", \.gasC),
                .color("Background", \.sky),
                .color("Sunlight", \.sun),
            ]),
        ]
    }
}
