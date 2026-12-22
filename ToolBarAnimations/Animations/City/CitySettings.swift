struct CitySettings: SceneSettings {
    enum Clock: String, Codable, CaseIterable, Sendable { case fixed, cycle, real }
    enum Weather: String, Codable, CaseIterable, Sendable { case dry, rain, snow }

    var clock = Clock.fixed
    var hour = 19.6
    /// Minutes for a whole day in cycle mode.
    var dayLength = 12.0

    var weather = Weather.dry
    var weatherAmount = 0.5
    var wind = 0.3
    var clouds = 0.45
    var haze = 0.4
    var storm = false

    var heights = 0.6
    var variety = 1.0
    var bridge = true
    var windows = 0.6
    var restless = 0.5
    var neon = 0.4

    var traffic = 0.6
    var trafficSpeed = 1.0
    var trains = true
    var planes = true
    var people = true
    var fireworks = false

    var windowColor = RGBA(1, 0.76, 0.42)
    var secondWindow = RGBA(0.72, 0.87, 1)
    var tint = RGBA(0.75, 0.2, 1)
    var tintAmount = 0.0
    var lampColor = RGBA(1, 0.68, 0.36)
}

extension CitySettings {
    static var themes: [Theme<CitySettings>] {
        [
            Theme("Blue hour"),
            Theme("Neon district") {
                $0.hour = 21.5
                $0.weather = .rain
                $0.weatherAmount = 0.35
                $0.haze = 0.7
                $0.clouds = 0.3
                $0.heights = 0.95
                $0.windows = 0.55
                $0.neon = 1
                $0.windowColor = RGBA(1, 0.42, 0.72)
                $0.secondWindow = RGBA(0.25, 0.9, 1)
                $0.tint = RGBA(0.72, 0.16, 1)
                $0.tintAmount = 0.75
                $0.lampColor = RGBA(0.3, 0.85, 1)
            },
            Theme("Sunset") {
                $0.hour = 18.45
                $0.clouds = 0.7
                $0.haze = 0.45
                $0.windows = 0.4
                $0.neon = 0.25
                $0.heights = 0.5
            },
            Theme("Midnight") {
                $0.hour = 0.5
                $0.clouds = 0.12
                $0.haze = 0.2
                $0.windows = 0.35
                $0.neon = 0.2
                $0.traffic = 0.25
                $0.restless = 0.25
                $0.fireworks = true
            },
            Theme("Foggy morning") {
                $0.hour = 6.9
                $0.haze = 1
                $0.clouds = 0.6
                $0.windows = 0.35
                $0.neon = 0
                $0.traffic = 0.45
                $0.trafficSpeed = 0.7
            },
            Theme("Rainy night") {
                $0.hour = 22
                $0.weather = .rain
                $0.weatherAmount = 0.85
                $0.wind = 0.6
                $0.clouds = 0.9
                $0.haze = 0.5
                $0.storm = true
                $0.windows = 0.6
                $0.neon = 0.55
            },
            Theme("Snowfall") {
                $0.hour = 20.2
                $0.weather = .snow
                $0.weatherAmount = 0.65
                $0.wind = 0.2
                $0.clouds = 0.7
                $0.haze = 0.55
                $0.heights = 0.4
                $0.windows = 0.7
                $0.neon = 0.15
                $0.traffic = 0.4
                $0.trafficSpeed = 0.65
                $0.windowColor = RGBA(1, 0.72, 0.36)
            },
            Theme("Around the clock") {
                $0.clock = .real
                $0.clouds = 0.5
                $0.haze = 0.35
            },
        ]
    }

    static var controls: [ControlGroup<CitySettings>] {
        [
            ControlGroup("Time of day", [
                .choice("Time", \.clock),
                .slider("Hour", \.hour, 0...24, .whole).when { $0.clock == .fixed },
                .slider("Day minutes", \.dayLength, 1...60, .whole, curve: 2).when { $0.clock == .cycle },
            ]),
            ControlGroup("Weather", [
                .choice("Weather", \.weather),
                .slider("Strength", \.weatherAmount, 0.05...1).when { $0.weather != .dry },
                .slider("Wind", \.wind, 0...1),
                .toggle("Thunderstorm", \.storm).when { $0.weather == .rain },
                .slider("Clouds", \.clouds, 0...1),
                .slider("Haze", \.haze, 0...1),
            ]),
            ControlGroup("Buildings", [
                .slider("Height", \.heights, 0...1),
                .slider("Street plan", \.variety, 1...20, .whole),
                .toggle("River and bridge", \.bridge),
                .slider("Lit windows", \.windows, 0...1),
                .slider("Switching", \.restless, 0...1),
                .slider("Neon signs", \.neon, 0...1),
            ]),
            ControlGroup("Life", [
                .slider("Traffic", \.traffic, 0...1),
                .slider("Car speed", \.trafficSpeed, 0.2...2, .times),
                .toggle("People", \.people),
                .toggle("Elevated train", \.trains),
                .toggle("Planes and meteors", \.planes),
                .toggle("Fireworks", \.fireworks),
            ]),
            ControlGroup("Color", [
                .color("Windows", \.windowColor),
                .color("Cool windows", \.secondWindow),
                .color("Street lamps", \.lampColor),
                .slider("Mood", \.tintAmount, 0...1),
                .color("Mood color", \.tint).when { $0.tintAmount > 0 },
            ]),
        ]
    }
}
