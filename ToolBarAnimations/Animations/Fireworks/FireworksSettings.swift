struct FireworksSettings: SceneSettings {
    enum Style: String, Codable, CaseIterable {
        case mixed, classic, willows, shapes, crackling
    }

    enum Ground: String, Codable, CaseIterable {
        case city, harbor, lake, none
    }

    var amount = 0.5
    var pace = 1.0
    var finales = true
    var quiet = 0.5
    var followsPointer = true

    var style = Style.mixed
    var size = 1.0
    var height = 0.6
    var trails = 0.6
    var gravity = 1.0
    var glitter = 0.4
    var wind = 0.3

    var ground = Ground.city
    var skyline = 1.0
    var windows = 0.55
    var landmarks = true
    var lanterns = false
    var smoke = 0.6
    var glow = 0.75
    var stars = 0.4

    var first = RGBA(1, 0.26, 0.3)
    var second = RGBA(0.3, 0.62, 1)
    var third = RGBA(1, 0.76, 0.3)
    var fourth = RGBA(0.35, 0.95, 0.5)
    var fifth = RGBA(0.86, 0.4, 1)
    var skyTop = RGBA(0.012, 0.018, 0.05)
    var skyLow = RGBA(0.095, 0.085, 0.19)
}

extension FireworksScene {
    static var themes: [Theme<FireworksSettings>] {
        [
            Theme("City night"),
            Theme("New Year gold") {
                $0.style = .willows
                $0.size = 1.25
                $0.trails = 0.95
                $0.glitter = 0.9
                $0.amount = 0.6
                $0.quiet = 0.3
                $0.skyline = 1.25
                $0.windows = 0.75
                $0.first = RGBA(1, 0.76, 0.32)
                $0.second = RGBA(1, 0.9, 0.62)
                $0.third = RGBA(1, 0.62, 0.2)
                $0.fourth = RGBA(1, 0.96, 0.86)
                $0.fifth = RGBA(1, 0.7, 0.42)
                $0.skyTop = RGBA(0.02, 0.014, 0.03)
                $0.skyLow = RGBA(0.13, 0.075, 0.065)
            },
            Theme("Lake festival") {
                $0.ground = .lake
                $0.lanterns = true
                $0.style = .classic
                $0.trails = 0.75
                $0.windows = 0.6
                $0.stars = 0.75
                $0.skyline = 0.9
                $0.first = RGBA(1, 0.45, 0.4)
                $0.second = RGBA(0.45, 0.95, 0.85)
                $0.third = RGBA(1, 0.82, 0.45)
                $0.fourth = RGBA(0.55, 0.68, 1)
                $0.fifth = RGBA(1, 0.55, 0.78)
                $0.skyTop = RGBA(0.016, 0.035, 0.11)
                $0.skyLow = RGBA(0.10, 0.155, 0.30)
            },
            Theme("Neon harbor") {
                $0.ground = .harbor
                $0.style = .shapes
                $0.trails = 0.35
                $0.glitter = 0.2
                $0.glow = 1
                $0.amount = 0.6
                $0.skyline = 1.15
                $0.windows = 0.7
                $0.first = RGBA(1, 0.1, 0.62)
                $0.second = RGBA(0.05, 0.95, 1)
                $0.third = RGBA(0.75, 1, 0.15)
                $0.fourth = RGBA(0.6, 0.25, 1)
                $0.fifth = RGBA(1, 0.42, 0.12)
                $0.skyTop = RGBA(0.03, 0.008, 0.075)
                $0.skyLow = RGBA(0.15, 0.03, 0.2)
            },
            Theme("Silver") {
                $0.style = .crackling
                $0.trails = 0.8
                $0.glitter = 0.75
                $0.windows = 0.3
                $0.first = RGBA(0.95, 0.97, 1)
                $0.second = RGBA(0.78, 0.85, 0.96)
                $0.third = RGBA(1, 0.99, 0.95)
                $0.fourth = RGBA(0.68, 0.76, 0.88)
                $0.fifth = RGBA(0.88, 0.92, 0.98)
                $0.skyTop = RGBA(0.018, 0.021, 0.028)
                $0.skyLow = RGBA(0.075, 0.085, 0.105)
            },
            Theme("Little party") {
                $0.ground = .none
                $0.size = 0.6
                $0.amount = 0.6
                $0.height = 0.5
                $0.smoke = 0
                $0.glow = 0.25
                $0.finales = false
                $0.trails = 0.45
            },
            Theme("Grand finale") {
                $0.ground = .harbor
                $0.amount = 1
                $0.quiet = 0
                $0.size = 1.35
                $0.smoke = 1
                $0.trails = 0.8
                $0.skyline = 0.8
            },
        ]
    }

    static var controls: [ControlGroup<FireworksSettings>] {
        [
            ControlGroup("Show", [
                .slider("Shells", \.amount, 0.05...1),
                .slider("Pace", \.pace, 0.4...2, .times),
                .slider("Quiet moments", \.quiet, 0...1),
                .toggle("Finales", \.finales),
                .toggle("Follow the pointer", \.followsPointer),
            ]),
            ControlGroup("Bursts", [
                .choice("Style", \.style),
                .slider("Size", \.size, 0.4...2, .times),
                .slider("Height", \.height, 0...1),
                .slider("Trails", \.trails, 0...1),
                .slider("Glitter", \.glitter, 0...1),
                .slider("Gravity", \.gravity, 0...2.5, .times),
                .slider("Wind", \.wind, 0...1),
            ]),
            ControlGroup("Place", [
                .choice("Ground", \.ground),
                .slider("Skyline height", \.skyline, 0.4...1.6, .times).when { $0.ground != .none },
                .slider("Lit windows", \.windows, 0...1).when { $0.ground != .none },
                .toggle("Wheel and bridge", \.landmarks).when { $0.ground == .city || $0.ground == .harbor },
                .toggle("Floating lanterns", \.lanterns).when { $0.ground == .lake || $0.ground == .harbor },
                .slider("Smoke", \.smoke, 0...1),
                .slider("Glow", \.glow, 0...1),
                .slider("Stars", \.stars, 0...1).when { $0.ground != .none },
            ]),
            ControlGroup("Colors", [
                .color("First", \.first),
                .color("Second", \.second),
                .color("Third", \.third),
                .color("Fourth", \.fourth),
                .color("Fifth", \.fifth),
                .color("Upper sky", \.skyTop).when { $0.ground != .none },
                .color("Lower sky", \.skyLow).when { $0.ground != .none },
            ]),
        ]
    }
}
