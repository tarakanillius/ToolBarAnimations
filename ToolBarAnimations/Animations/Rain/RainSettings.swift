import Foundation

struct RainSettings: SceneSettings {
    enum View: String, Codable, CaseIterable { case outside, window, rainOnly = "rain only" }
    enum Place: String, Codable, CaseIterable { case city, neon, jungle, meadow }

    var view = View.outside
    var place = Place.city
    var amount = 0.45
    var speed = 1.0
    var size = 1.0
    var wind = 0.25
    var splashes = 0.8
    var shelter = true

    var lightning = 0.0
    var clouds = 0.6
    var mist = 0.3
    var wet = 0.85
    var lamps = 0.7
    var life = 0.5
    var fog = 0.7
    var sun = false

    var skyTop = RGBA(0.13, 0.17, 0.27)
    var skyLow = RGBA(0.42, 0.42, 0.5)
    var light = RGBA(1, 0.74, 0.42)
    var rain = RGBA(0.75, 0.84, 0.95)
    var ground = RGBA(0.13, 0.14, 0.17)
}

extension RainScene {
    static var themes: [Theme<RainSettings>] {
        [
            Theme("City drizzle"),
            Theme("Thunderstorm") {
                $0.place = .meadow
                $0.amount = 0.85
                $0.speed = 1.35
                $0.wind = 0.7
                $0.lightning = 0.7
                $0.clouds = 0.95
                $0.mist = 0.35
                $0.life = 0.15
                $0.lamps = 0.2
                $0.skyTop = RGBA(0.045, 0.055, 0.1)
                $0.skyLow = RGBA(0.17, 0.2, 0.28)
                $0.light = RGBA(0.7, 0.78, 1)
                $0.rain = RGBA(0.68, 0.78, 0.95)
                $0.ground = RGBA(0.06, 0.08, 0.08)
            },
            Theme("Neon street") {
                $0.place = .neon
                $0.amount = 0.5
                $0.wind = 0.1
                $0.clouds = 0.2
                $0.mist = 0.35
                $0.wet = 1
                $0.lamps = 1
                $0.life = 0.8
                $0.skyTop = RGBA(0.035, 0.02, 0.08)
                $0.skyLow = RGBA(0.16, 0.06, 0.24)
                $0.light = RGBA(1, 0.35, 0.75)
                $0.rain = RGBA(0.75, 0.75, 1)
                $0.ground = RGBA(0.06, 0.05, 0.09)
            },
            Theme("Window at night") {
                $0.view = .window
                $0.amount = 0.5
                $0.lamps = 0.8
                $0.skyTop = RGBA(0.02, 0.035, 0.09)
                $0.skyLow = RGBA(0.07, 0.09, 0.2)
                $0.rain = RGBA(0.62, 0.72, 0.9)
            },
            Theme("Monsoon forest") {
                $0.place = .jungle
                $0.amount = 1
                $0.speed = 1.2
                $0.size = 1.2
                $0.wind = 0.05
                $0.clouds = 0.5
                $0.mist = 0.8
                $0.wet = 0.7
                $0.lamps = 0.3
                $0.life = 0
                $0.skyTop = RGBA(0.16, 0.3, 0.27)
                $0.skyLow = RGBA(0.45, 0.6, 0.5)
                $0.light = RGBA(0.85, 1, 0.75)
                $0.rain = RGBA(0.86, 0.97, 0.9)
                $0.ground = RGBA(0.1, 0.13, 0.08)
            },
            Theme("Golden hour") {
                $0.place = .meadow
                $0.amount = 0.4
                $0.speed = 0.8
                $0.wind = 0.15
                $0.clouds = 0.5
                $0.mist = 0.35
                $0.sun = true
                $0.life = 0.2
                $0.lamps = 0.2
                $0.skyTop = RGBA(0.3, 0.24, 0.42)
                $0.skyLow = RGBA(0.86, 0.5, 0.28)
                $0.light = RGBA(1, 0.78, 0.42)
                $0.rain = RGBA(1, 0.86, 0.66)
                $0.ground = RGBA(0.2, 0.14, 0.1)
            },
            Theme("Rainy day indoors") {
                $0.view = .window
                $0.place = .jungle
                $0.amount = 0.8
                $0.size = 1.25
                $0.fog = 0.45
                $0.lamps = 0.25
                $0.life = 0
                $0.skyTop = RGBA(0.24, 0.32, 0.36)
                $0.skyLow = RGBA(0.4, 0.5, 0.48)
                $0.rain = RGBA(0.8, 0.9, 0.92)
            },
            Theme("Just rain") {
                $0.view = .rainOnly
                $0.amount = 0.65
                $0.wind = 0.4
            },
        ]
    }

    static var controls: [ControlGroup<RainSettings>] {
        let isWindow: (RainSettings) -> Bool = { $0.view == .window }
        let isOutside: (RainSettings) -> Bool = { $0.view == .outside }
        return [
            ControlGroup("Rain", [
                .choice("View", \.view),
                .slider("Amount", \.amount, 0.05...1),
                .slider("Speed", \.speed, 0.4...2, .times),
                .slider("Drop size", \.size, 0.5...2, .times),
                .slider("Wind", \.wind, -1...1).when { !isWindow($0) },
                .slider("Splashes", \.splashes, 0...1).when { !isWindow($0) },
                .toggle("Umbrella at the pointer", \.shelter).when { !isWindow($0) },
                .toggle("Pointer wipes the glass", \.shelter).when(isWindow),
                .slider("Fogged glass", \.fog, 0...1).when(isWindow),
            ]),
            ControlGroup("Place", [
                .choice("Place", \.place).when { $0.view != .rainOnly },
                .slider("Lights", \.lamps, 0...1).when { $0.view != .rainOnly },
                .slider("People and cars", \.life, 0...1).when { $0.view != .rainOnly },
                .slider("Wet ground", \.wet, 0...1).when(isOutside),
            ]),
            ControlGroup("Weather", [
                .slider("Lightning", \.lightning, 0...1),
                .slider("Clouds", \.clouds, 0...1).when(isOutside),
                .slider("Mist", \.mist, 0...1).when(isOutside),
                .toggle("Low sun", \.sun).when(isOutside),
            ]),
            ControlGroup("Colors", [
                .color("Rain", \.rain),
                .color("Upper sky", \.skyTop).when { $0.view != .rainOnly },
                .color("Horizon", \.skyLow).when { $0.view != .rainOnly },
                .color("Sun and lamps", \.light).when(isOutside),
                .color("Ground", \.ground).when(isOutside),
            ]),
        ]
    }
}
