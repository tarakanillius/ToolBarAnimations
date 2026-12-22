struct MatrixSettings: SceneSettings {
    enum Flow: String, Codable, CaseIterable, Sendable { case down, right, left }
    enum Blend: String, Codable, CaseIterable, Sendable { case solid, across, drifting, streams }
    enum Words: String, Codable, CaseIterable, Sendable { case off, phrases, time, both }

    var glyphs = GlyphSet.katakana
    var flow = Flow.down
    var bold = false
    var flips = true

    var speed = 1.0
    var density = 0.82
    var trail = 7.0
    var mutation = 0.5
    var size = 8.0

    var far = 0.6
    var near = 0.45
    var blur = 0.5
    var glow = 0.6
    var brightness = 0.9
    var backdrop = 0.92

    var words = Words.both
    var wordPause = 14.0
    var surges = true
    var scanlines = 0.0

    var blend = Blend.solid
    var head = RGBA(0.86, 1, 0.9)
    var body = RGBA(0.13, 0.92, 0.36)
    var tail = RGBA(0, 0.36, 0.2)
    var second = RGBA(0.2, 0.9, 0.95)
    var room = RGBA(0.01, 0.055, 0.035)
}

extension MatrixSettings {
    static var themes: [Theme<MatrixSettings>] {
        [
            Theme("Classic"),
            Theme("Amber terminal") {
                $0.glyphs = .latin
                $0.bold = true
                $0.flips = false
                $0.size = 9.5
                $0.speed = 0.75
                $0.trail = 9
                $0.density = 0.6
                $0.far = 0
                $0.near = 0
                $0.glow = 0.9
                $0.scanlines = 0.75
                $0.head = RGBA(1, 0.95, 0.75)
                $0.body = RGBA(1, 0.62, 0.08)
                $0.tail = RGBA(0.45, 0.16, 0)
                $0.room = RGBA(0.09, 0.04, 0.005)
            },
            Theme("Ice") {
                $0.glyphs = .runes
                $0.size = 9
                $0.speed = 0.45
                $0.trail = 11
                $0.density = 0.55
                $0.mutation = 0.2
                $0.far = 0.9
                $0.near = 0.85
                $0.blur = 0.9
                $0.blend = .drifting
                $0.head = RGBA(0.97, 1, 1)
                $0.body = RGBA(0.5, 0.82, 1)
                $0.tail = RGBA(0.08, 0.2, 0.55)
                $0.second = RGBA(0.55, 0.55, 1)
                $0.room = RGBA(0.02, 0.045, 0.11)
            },
            Theme("Binary") {
                $0.glyphs = .binary
                $0.size = 6
                $0.speed = 1.6
                $0.trail = 5
                $0.density = 0.9
                $0.mutation = 1
                $0.flips = false
                $0.far = 0.3
                $0.near = 0
                $0.glow = 0.35
                $0.words = .time
                $0.head = RGBA(1, 1, 1)
                $0.body = RGBA(0.1, 0.82, 0.72)
                $0.tail = RGBA(0.02, 0.24, 0.32)
                $0.room = RGBA(0.01, 0.04, 0.06)
            },
            Theme("Neon stream") {
                $0.flow = .right
                $0.glyphs = .mixed
                $0.size = 7.5
                $0.speed = 1.3
                $0.trail = 26
                $0.density = 0.9
                $0.glow = 0.85
                $0.blend = .across
                $0.head = RGBA(1, 0.95, 1)
                $0.body = RGBA(1, 0.18, 0.66)
                $0.tail = RGBA(0.35, 0.03, 0.5)
                $0.second = RGBA(0.1, 0.78, 1)
                $0.room = RGBA(0.05, 0.015, 0.1)
            },
            Theme("Ghost") {
                $0.speed = 0.5
                $0.density = 0.5
                $0.trail = 10
                $0.mutation = 0.25
                $0.far = 0.8
                $0.near = 0.7
                $0.blur = 1
                $0.glow = 0.3
                $0.brightness = 0.7
                $0.backdrop = 0
                $0.wordPause = 24
                $0.head = RGBA(1, 1, 1)
                $0.body = RGBA(0.72, 0.76, 0.82)
                $0.tail = RGBA(0.32, 0.35, 0.42)
                $0.second = RGBA(0.8, 0.7, 1)
            },
            Theme("Red alert") {
                $0.flow = .left
                $0.glyphs = .hex
                $0.bold = true
                $0.flips = false
                $0.size = 11
                $0.speed = 0.9
                $0.trail = 16
                $0.density = 0.65
                $0.far = 0.9
                $0.near = 0
                $0.scanlines = 0.45
                $0.head = RGBA(1, 0.9, 0.8)
                $0.body = RGBA(1, 0.17, 0.12)
                $0.tail = RGBA(0.4, 0.01, 0.05)
                $0.room = RGBA(0.07, 0.005, 0.015)
            },
            Theme("Aurora blocks") {
                $0.glyphs = .blocks
                $0.size = 10
                $0.speed = 0.6
                $0.trail = 6
                $0.blend = .streams
                $0.flips = false
                $0.words = .off
                $0.glow = 0.9
                $0.near = 0.2
                $0.head = RGBA(0.9, 1, 0.95)
                $0.body = RGBA(0.15, 0.85, 0.6)
                $0.tail = RGBA(0.03, 0.2, 0.35)
                $0.second = RGBA(0.62, 0.34, 1)
                $0.room = RGBA(0.02, 0.03, 0.08)
            },
        ]
    }

    static var controls: [ControlGroup<MatrixSettings>] {
        [
            ControlGroup("Rain", [
                .choice("Glyphs", \.glyphs),
                .choice("Direction", \.flow),
                .slider("Amount", \.density, 0.1...1),
                .slider("Speed", \.speed, 0.1...3, .times, curve: 1.5),
                .slider("Trail", \.trail, 2...40, .whole, curve: 2),
                .slider("Size", \.size, 5...18, .points),
                .toggle("Bold glyphs", \.bold),
            ]),
            ControlGroup("Life", [
                .slider("Changes", \.mutation, 0...2, .times),
                .toggle("Glyphs flip around", \.flips),
                .toggle("Waves of light", \.surges),
                .choice("Words", \.words),
                .slider("Pause", \.wordPause, 4...60, .seconds).when { $0.words != .off },
            ]),
            ControlGroup("Depth and light", [
                .slider("Far layer", \.far, 0...1),
                .slider("Near layer", \.near, 0...1),
                .slider("Blur", \.blur, 0...1).when { $0.far > 0 || $0.near > 0 },
                .slider("Glow", \.glow, 0...1),
                .slider("Brightness", \.brightness, 0.2...1),
                .slider("Scanlines", \.scanlines, 0...1),
            ]),
            ControlGroup("Color", [
                .choice("Blend", \.blend),
                .color("Leading glyph", \.head),
                .color("Glyphs", \.body),
                .color("Fading glyphs", \.tail),
                .color("Second color", \.second).when { $0.blend != .solid },
                .color("Background", \.room).when { $0.backdrop > 0 },
                .slider("Background", \.backdrop, 0...1),
            ]),
        ]
    }
}
