struct TrainSettings: SceneSettings {
    enum Kind: String, Codable, CaseIterable, Sendable { case steam, express, sleeper, freight }
    enum Land: String, Codable, CaseIterable, Sendable { case alpine, meadows, autumn, winter, desert, coast }
    enum Light: String, Codable, CaseIterable, Sendable { case morning, noon, sunset, dusk, night }
    enum Weather: String, Codable, CaseIterable, Sendable { case dry, snow, rain }

    var kind = Kind.steam
    var wagons = 18.0
    var position = 0.74
    var paint = RGBA(0.55, 0.11, 0.12)
    var stripe = RGBA(0.93, 0.80, 0.52)
    var windowColor = RGBA(1, 0.80, 0.48)

    var speed = 1.0
    var steam = 0.7
    var sway = 0.5

    var land = Land.alpine
    var mountains = 0.8
    var forests = 0.6
    var villages = 0.45
    var water = 0.35
    var poles = true
    var bridges = true
    var tunnels = true
    var stations = true

    var light = Light.morning
    var weather = Weather.dry
    var weatherAmount = 0.5
    var clouds = 0.45
    var aurora = false
    var visitors = true
}

extension TrainSettings {
    static var themes: [Theme<TrainSettings>] {
        [
            Theme("Alpine steam"),
            Theme("Night sleeper") {
                $0.kind = .sleeper
                $0.wagons = 16
                $0.paint = RGBA(0.10, 0.16, 0.36)
                $0.stripe = RGBA(0.86, 0.70, 0.36)
                $0.speed = 0.8
                $0.land = .meadows
                $0.light = .night
                $0.mountains = 0.5
                $0.forests = 0.75
                $0.villages = 0.7
                $0.clouds = 0.2
            },
            Theme("Bullet at sunset") {
                $0.kind = .express
                $0.wagons = 15
                $0.paint = RGBA(0.93, 0.94, 0.96)
                $0.stripe = RGBA(0.12, 0.34, 0.72)
                $0.speed = 1.2
                $0.steam = 0
                $0.sway = 0.1
                $0.land = .meadows
                $0.light = .sunset
                $0.mountains = 0.6
                $0.forests = 0.35
                $0.villages = 0.6
                $0.water = 0.45
                $0.clouds = 0.65
            },
            Theme("Winter express") {
                $0.paint = RGBA(0.10, 0.30, 0.22)
                $0.stripe = RGBA(0.90, 0.72, 0.36)
                $0.speed = 0.75
                $0.steam = 0.9
                $0.land = .winter
                $0.light = .dusk
                $0.mountains = 0.9
                $0.forests = 0.8
                $0.water = 0.2
                $0.weather = .snow
                $0.weatherAmount = 0.45
                $0.clouds = 0.15
                $0.aurora = true
            },
            Theme("Desert freight") {
                $0.kind = .freight
                $0.wagons = 24
                $0.paint = RGBA(0.86, 0.46, 0.12)
                $0.stripe = RGBA(0.16, 0.18, 0.22)
                $0.speed = 0.7
                $0.steam = 0.35
                $0.land = .desert
                $0.light = .noon
                $0.mountains = 0.85
                $0.forests = 0.4
                $0.villages = 0.15
                $0.water = 0
                $0.clouds = 0.25
                $0.tunnels = false
            },
            Theme("Coastal") {
                $0.wagons = 7
                $0.position = 0.86
                $0.paint = RGBA(0.13, 0.42, 0.52)
                $0.stripe = RGBA(0.95, 0.90, 0.78)
                $0.speed = 0.8
                $0.steam = 0.5
                $0.land = .coast
                $0.light = .noon
                $0.mountains = 0.12
                $0.forests = 0.45
                $0.villages = 0.5
                $0.water = 0.8
                $0.clouds = 0.55
                $0.tunnels = false
            },
            Theme("Autumn morning") {
                $0.paint = RGBA(0.16, 0.24, 0.18)
                $0.stripe = RGBA(0.88, 0.62, 0.28)
                $0.wagons = 10
                $0.speed = 0.85
                $0.land = .autumn
                $0.mountains = 0.45
                $0.forests = 0.95
                $0.villages = 0.35
                $0.water = 0.4
                $0.clouds = 0.35
            },
            Theme("Rainy commute") {
                $0.kind = .express
                $0.wagons = 6
                $0.position = 0.42
                $0.paint = RGBA(0.72, 0.15, 0.14)
                $0.stripe = RGBA(0.94, 0.94, 0.92)
                $0.speed = 0.9
                $0.steam = 0
                $0.land = .meadows
                $0.light = .dusk
                $0.mountains = 0.3
                $0.villages = 0.9
                $0.weather = .rain
                $0.weatherAmount = 0.6
                $0.clouds = 0.9
            },
        ]
    }

    static var controls: [ControlGroup<TrainSettings>] {
        [
            ControlGroup("Train", [
                .choice("Train", \.kind),
                .slider("Wagons", \.wagons, 1...30, .whole),
                .slider("Position", \.position, 0.1...1),
                .slider("Speed", \.speed, 0.1...2.5, .times),
                .slider("Steam", \.steam, 0...1).when { $0.kind == .steam || $0.kind == .freight },
                .slider("Rocking", \.sway, 0...1),
            ]),
            ControlGroup("Landscape", [
                .choice("Country", \.land),
                .slider("Mountains", \.mountains, 0...1),
                .slider("Forests", \.forests, 0...1),
                .slider("Villages", \.villages, 0...1),
                .slider("Water", \.water, 0...1),
            ]),
            ControlGroup("Along the line", [
                .toggle("Stations", \.stations),
                .toggle("Bridges", \.bridges),
                .toggle("Tunnels", \.tunnels),
                .toggle("Poles and wires", \.poles),
                .toggle("Birds and balloons", \.visitors),
            ]),
            ControlGroup("Light and weather", [
                .choice("Time of day", \.light),
                .slider("Clouds", \.clouds, 0...1),
                .toggle("Northern lights", \.aurora).when { $0.light == .night || $0.light == .dusk },
                .choice("Weather", \.weather),
                .slider("Strength", \.weatherAmount, 0.05...1).when { $0.weather != .dry },
            ]),
            ControlGroup("Color", [
                .color("Paint", \.paint),
                .color("Stripes", \.stripe),
                .color("Windows", \.windowColor),
            ]),
        ]
    }
}
