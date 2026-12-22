extension FirefliesScene {
    static var themes: [Theme<FirefliesSettings>] {
        [
            Theme("Summer night"),
            Theme("In unison") {
                $0.unison = 1
                $0.amount = 0.9
                $0.pace = 0.9
                $0.trees = .broadleaf
                $0.light = RGBA(1, 0.78, 0.28)
                $0.accent = RGBA(1, 0.56, 0.22)
                $0.sky = RGBA(0.09, 0.05, 0.17)
                $0.horizon = RGBA(0.33, 0.17, 0.30)
                $0.mistColor = RGBA(0.30, 0.18, 0.31)
                $0.forest = RGBA(0.05, 0.03, 0.08)
                $0.moon = RGBA(1, 0.74, 0.66)
                $0.moonSize = 0
                $0.shafts = 0.2
                $0.mushrooms = 0
                $0.stag = false
            },
            Theme("Silver birches") {
                $0.trees = .birches
                $0.density = 1
                $0.moonPosition = 0.3
                $0.moonSize = 0.75
                $0.moonHeight = 0.62
                $0.shafts = 1
                $0.mist = 0.8
                $0.sky = RGBA(0.05, 0.09, 0.20)
                $0.horizon = RGBA(0.20, 0.32, 0.46)
                $0.mistColor = RGBA(0.25, 0.37, 0.48)
                $0.forest = RGBA(0.05, 0.08, 0.12)
                $0.light = RGBA(0.90, 0.96, 0.70)
                $0.foliage = RGBA(0.42, 0.55, 0.42)
                $0.amount = 0.35
                $0.mushrooms = 0
            },
            Theme("Enchanted") {
                $0.trees = .broadleaf
                $0.density = 0.8
                $0.mushrooms = 1
                $0.variety = 0.5
                $0.blink = .glow
                $0.light = RGBA(0.40, 0.90, 1)
                $0.accent = RGBA(1, 0.45, 0.90)
                $0.spore = RGBA(0.55, 0.50, 1)
                $0.sky = RGBA(0.06, 0.03, 0.15)
                $0.horizon = RGBA(0.14, 0.11, 0.33)
                $0.mistColor = RGBA(0.20, 0.13, 0.38)
                $0.forest = RGBA(0.04, 0.03, 0.09)
                $0.foliage = RGBA(0.30, 0.48, 0.50)
                $0.moon = RGBA(0.82, 0.78, 1)
                $0.moonSize = 0.3
                $0.stag = false
            },
            Theme("Marsh") {
                $0.pond = true
                $0.trees = .broadleaf
                $0.density = 0.45
                $0.ferns = 0.7
                $0.grass = 0.8
                $0.mushrooms = 0
                $0.moonPosition = 0.7
                $0.moonSize = 0.6
                $0.sky = RGBA(0.02, 0.08, 0.10)
                $0.horizon = RGBA(0.12, 0.28, 0.25)
                $0.mistColor = RGBA(0.17, 0.33, 0.28)
                $0.forest = RGBA(0.02, 0.06, 0.05)
                $0.moon = RGBA(0.96, 0.96, 0.80)
                $0.light = RGBA(0.66, 1, 0.45)
                $0.distant = 1
                $0.stag = false
            },
            Theme("Before dawn") {
                $0.density = 0.8
                $0.amount = 0.25
                $0.distant = 0.2
                $0.blink = .glow
                $0.pace = 0.6
                $0.moonSize = 0
                $0.moonPosition = 0.76
                $0.moonHeight = 0.35
                $0.moon = RGBA(1, 0.72, 0.52)
                $0.shafts = 0.8
                $0.mist = 1
                $0.sky = RGBA(0.16, 0.20, 0.34)
                $0.horizon = RGBA(0.50, 0.38, 0.40)
                $0.mistColor = RGBA(0.40, 0.35, 0.42)
                $0.forest = RGBA(0.08, 0.09, 0.13)
                $0.foliage = RGBA(0.40, 0.50, 0.30)
                $0.light = RGBA(1, 0.86, 0.45)
                $0.mushrooms = 0
            },
            Theme("Only lights") {
                $0.hasSky = false
                $0.grass = 0.5
                $0.ferns = 0.35
                $0.amount = 0.75
                $0.stag = false
            },
        ]
    }
}
