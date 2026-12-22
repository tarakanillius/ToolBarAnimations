struct FireSettings: SceneSettings {
    enum Fuel: String, Codable, CaseIterable {
        case logs, coals, gas, candles, none
    }

    enum Backdrop: String, Codable, CaseIterable {
        case forest, dark, clear
    }

    var flames = 0.72
    var brightness = 0.9
    var speed = 1.0
    var turbulence = 1.2
    var wind = 0.15
    var stirs = true

    var fuel = Fuel.logs
    var heat = 0.8
    var candles = 0.5

    var sparks = 0.5
    var sparkSize = 1.0
    var smoke = 0.45

    var backdrop = Backdrop.forest
    var glow = 0.8

    var core = RGBA(1, 0.86, 0.45)
    var middle = RGBA(1, 0.44, 0.06)
    var edge = RGBA(0.72, 0.1, 0.02)
    var night = RGBA(0.018, 0.022, 0.04)
    var wax = RGBA(0.98, 0.9, 0.76)
}

extension FireScene {
    static var themes: [Theme<FireSettings>] {
        [
            Theme("Campfire"),
            Theme("Embers") {
                $0.fuel = .coals
                $0.flames = 0
                $0.heat = 1
                $0.sparks = 0.35
                $0.smoke = 0.35
                $0.backdrop = .dark
                $0.speed = 0.6
                $0.night = RGBA(0.022, 0.014, 0.016)
            },
            Theme("Blue gas") {
                $0.fuel = .gas
                $0.flames = 0.5
                $0.sparks = 0
                $0.smoke = 0
                $0.wind = 0
                $0.turbulence = 0.7
                $0.backdrop = .dark
                $0.core = RGBA(0.82, 0.95, 1)
                $0.middle = RGBA(0.22, 0.55, 1)
                $0.edge = RGBA(0.16, 0.2, 0.95)
                $0.night = RGBA(0.012, 0.014, 0.024)
            },
            Theme("Witchfire") {
                $0.core = RGBA(0.88, 1, 0.62)
                $0.middle = RGBA(0.2, 0.95, 0.3)
                $0.edge = RGBA(0.02, 0.42, 0.3)
                $0.night = RGBA(0.02, 0.014, 0.045)
                $0.flames = 0.75
                $0.speed = 0.7
                $0.turbulence = 1.5
                $0.sparks = 0.7
                $0.smoke = 0.7
                $0.wind = -0.2
            },
            Theme("Inferno") {
                $0.fuel = .none
                $0.flames = 1
                $0.brightness = 0.85
                $0.core = RGBA(1, 0.7, 0.2)
                $0.middle = RGBA(0.98, 0.36, 0.04)
                $0.speed = 1.35
                $0.turbulence = 1.3
                $0.wind = 0.5
                $0.sparks = 1
                $0.smoke = 1
                $0.glow = 1
                $0.backdrop = .dark
                $0.night = RGBA(0.075, 0.02, 0.015)
                $0.edge = RGBA(0.72, 0.07, 0.02)
            },
            Theme("Candles") {
                $0.fuel = .candles
                $0.sparks = 0
                $0.smoke = 0
                $0.wind = 0
                $0.speed = 0.7
                $0.backdrop = .dark
                $0.core = RGBA(1, 0.9, 0.55)
                $0.middle = RGBA(1, 0.58, 0.18)
                $0.night = RGBA(0.03, 0.017, 0.02)
            },
            Theme("Just flames") {
                $0.fuel = .none
                $0.backdrop = .clear
                $0.flames = 0.4
                $0.smoke = 0
                $0.sparks = 0.35
                $0.glow = 0.5
            },
        ]
    }

    static var controls: [ControlGroup<FireSettings>] {
        [
            ControlGroup("Flames", [
                .slider("Height", \.flames, 0...1),
                .slider("Brightness", \.brightness, 0.3...1),
                .slider("Speed", \.speed, 0.2...2.5, .times),
                .slider("Turbulence", \.turbulence, 0...2, .times),
                .slider("Wind", \.wind, -1...1),
                .toggle("Pointer stirs the fire", \.stirs),
            ]),
            ControlGroup("Fuel", [
                .choice("Burning", \.fuel),
                .slider("Glowing heat", \.heat, 0...1).when { $0.fuel != .candles && $0.fuel != .none },
                .slider("Candles", \.candles, 0.1...1).when { $0.fuel == .candles },
                .color("Wax", \.wax).when { $0.fuel == .candles },
            ]),
            ControlGroup("Air", [
                .slider("Sparks", \.sparks, 0...1),
                .slider("Spark size", \.sparkSize, 0.5...2, .times).when { $0.sparks > 0 },
                .slider("Smoke", \.smoke, 0...1).when { $0.fuel != .candles && $0.fuel != .gas },
            ]),
            ControlGroup("Surroundings", [
                .choice("Backdrop", \.backdrop),
                .slider("Glow", \.glow, 0...1),
                .color("Night", \.night).when { $0.backdrop != .clear },
            ]),
            ControlGroup("Colors", [
                .color("Hottest", \.core),
                .color("Flame", \.middle),
                .color("Edge", \.edge),
            ]),
        ]
    }
}
