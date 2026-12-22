import Foundation

struct OceanSettings: SceneSettings {
    enum Shore: String, Codable, CaseIterable { case none, palms, cliffs, ice }

    var height = 0.8
    var length = 1.0
    var chop = 0.45
    var speed = 1.0
    var foam = 0.45
    var glitter = 0.7
    var glow = 0.0
    var ripples = true

    var clouds = 0.45
    var haze = 0.1
    var stars = 0.0
    var aurora = 0.0
    var lightning = false
    var rain = 0.0
    var moon = false
    var lampX = 0.33
    var lampY = 0.72

    var shore = Shore.palms
    var boat = true
    var lighthouse = false
    var gulls = 0.4
    var animals = true

    var skyTop = RGBA(0.05, 0.33, 0.68)
    var skyLow = RGBA(0.46, 0.74, 0.86)
    var light = RGBA(1, 0.95, 0.8)
    var deep = RGBA(0.01, 0.2, 0.4)
    var shallow = RGBA(0.08, 0.72, 0.72)
    var foamColor = RGBA(0.94, 0.98, 1)
}

extension OceanScene {
    static var themes: [Theme<OceanSettings>] {
        [
            Theme("Tropical noon"),
            Theme("Sunset") {
                $0.height = 0.7
                $0.foam = 0.25
                $0.glitter = 1
                $0.clouds = 0.62
                $0.haze = 0.2
                $0.lampY = 0.24
                $0.shore = .cliffs
                $0.skyTop = RGBA(0.17, 0.1, 0.33)
                $0.skyLow = RGBA(0.82, 0.34, 0.2)
                $0.light = RGBA(1, 0.66, 0.3)
                $0.deep = RGBA(0.09, 0.05, 0.2)
                $0.shallow = RGBA(0.62, 0.27, 0.2)
                $0.foamColor = RGBA(1, 0.8, 0.7)
            },
            Theme("Moonlight") {
                $0.height = 0.6
                $0.speed = 0.8
                $0.foam = 0.2
                $0.glitter = 0.9
                $0.clouds = 0.36
                $0.stars = 0.8
                $0.moon = true
                $0.lampX = 0.3
                $0.lampY = 0.62
                $0.shore = .none
                $0.lighthouse = true
                $0.gulls = 0
                $0.skyTop = RGBA(0.015, 0.03, 0.1)
                $0.skyLow = RGBA(0.09, 0.17, 0.32)
                $0.light = RGBA(0.86, 0.92, 1)
                $0.deep = RGBA(0.01, 0.035, 0.09)
                $0.shallow = RGBA(0.06, 0.22, 0.34)
                $0.foamColor = RGBA(0.5, 0.62, 0.78)
            },
            Theme("Storm") {
                $0.height = 1.7
                $0.length = 1.15
                $0.chop = 0.85
                $0.speed = 1.35
                $0.foam = 0.8
                $0.glitter = 0
                $0.clouds = 0.9
                $0.haze = 0.25
                $0.lightning = true
                $0.rain = 0.6
                $0.lampX = 0.72
                $0.lampY = 0.4
                $0.shore = .cliffs
                $0.lighthouse = true
                $0.gulls = 0.15
                $0.animals = false
                $0.skyTop = RGBA(0.05, 0.07, 0.11)
                $0.skyLow = RGBA(0.25, 0.32, 0.38)
                $0.light = RGBA(0.62, 0.68, 0.7)
                $0.deep = RGBA(0.03, 0.09, 0.12)
                $0.shallow = RGBA(0.13, 0.38, 0.38)
                $0.foamColor = RGBA(0.72, 0.8, 0.82)
            },
            Theme("Arctic lights") {
                $0.height = 0.4
                $0.speed = 0.7
                $0.foam = 0.1
                $0.glitter = 0.5
                $0.clouds = 0
                $0.stars = 1
                $0.aurora = 1
                $0.moon = true
                $0.lampX = 0.86
                $0.lampY = 0.5
                $0.shore = .ice
                $0.boat = false
                $0.gulls = 0
                $0.skyTop = RGBA(0.01, 0.04, 0.12)
                $0.skyLow = RGBA(0.08, 0.27, 0.36)
                $0.light = RGBA(0.85, 0.95, 1)
                $0.deep = RGBA(0.01, 0.07, 0.13)
                $0.shallow = RGBA(0.1, 0.5, 0.52)
                $0.foamColor = RGBA(0.75, 0.92, 1)
            },
            Theme("Glowing tide") {
                $0.height = 0.9
                $0.chop = 0.6
                $0.speed = 0.85
                $0.foam = 0.5
                $0.glitter = 0.25
                $0.glow = 0.9
                $0.clouds = 0.3
                $0.stars = 1
                $0.moon = true
                $0.lampX = 0.6
                $0.lampY = 0.7
                $0.shore = .palms
                $0.boat = false
                $0.gulls = 0
                $0.skyTop = RGBA(0.02, 0.015, 0.09)
                $0.skyLow = RGBA(0.14, 0.09, 0.3)
                $0.light = RGBA(0.75, 0.75, 1)
                $0.deep = RGBA(0.01, 0.02, 0.09)
                $0.shallow = RGBA(0, 0.62, 0.95)
                $0.foamColor = RGBA(0.35, 0.75, 0.95)
            },
            Theme("Misty dawn") {
                $0.height = 0.45
                $0.length = 1.5
                $0.chop = 0.2
                $0.speed = 0.6
                $0.foam = 0.08
                $0.glitter = 0.75
                $0.clouds = 0.35
                $0.haze = 0.75
                $0.lampY = 0.42
                $0.shore = .cliffs
                $0.gulls = 0.6
                $0.skyTop = RGBA(0.25, 0.36, 0.52)
                $0.skyLow = RGBA(0.68, 0.55, 0.55)
                $0.light = RGBA(1, 0.84, 0.66)
                $0.deep = RGBA(0.13, 0.2, 0.31)
                $0.shallow = RGBA(0.36, 0.5, 0.55)
                $0.foamColor = RGBA(0.95, 0.9, 0.88)
            },
        ]
    }

    static var controls: [ControlGroup<OceanSettings>] {
        [
            ControlGroup("Waves", [
                .slider("Height", \.height, 0...2, .times),
                .slider("Length", \.length, 0.5...2, .times),
                .slider("Choppiness", \.chop, 0...1),
                .slider("Speed", \.speed, 0.2...2.5, .times),
                .slider("Foam", \.foam, 0...1),
                .toggle("Pointer makes ripples", \.ripples),
            ]),
            ControlGroup("Light", [
                .toggle("Moon instead of sun", \.moon),
                .slider("Position", \.lampX, 0...1),
                .slider("Height in the sky", \.lampY, 0...1),
                .slider("Glitter", \.glitter, 0...1),
                .slider("Glowing plankton", \.glow, 0...1),
            ]),
            ControlGroup("Sky", [
                .slider("Clouds", \.clouds, 0...1),
                .slider("Haze", \.haze, 0...1),
                .slider("Stars", \.stars, 0...1),
                .slider("Northern lights", \.aurora, 0...1),
                .slider("Rain", \.rain, 0...1),
                .toggle("Lightning", \.lightning),
            ]),
            ControlGroup("Life and land", [
                .choice("Shore", \.shore),
                .toggle("Sailing boat", \.boat),
                .toggle("Lighthouse", \.lighthouse),
                .slider("Gulls", \.gulls, 0...1),
                .toggle("Dolphins and whales", \.animals),
            ]),
            ControlGroup("Colors", [
                .color("Upper sky", \.skyTop),
                .color("Horizon", \.skyLow),
                .color("Sun or moon", \.light),
                .color("Deep water", \.deep),
                .color("Light in the waves", \.shallow),
                .color("Foam", \.foamColor),
            ]),
        ]
    }
}
