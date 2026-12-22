extension GardenScene {
    static var themes: [Theme<GardenSettings>] {
        [
            Theme("Spring meadow"),
            Theme("Poppy field") {
                $0.poppies = 1
                $0.cornflowers = 0.3
                $0.daisies = 0.12
                $0.lavender = 0
                $0.dandelions = 0
                $0.tallGrass = 0.05
                $0.wheat = 0.5
                $0.flowers = 0.85
                $0.height = 0.68
                $0.backdrop = .hills
                $0.sunPosition = 0.18
                $0.sunHeight = 0.62
                $0.sky = RGBA(0.20, 0.20, 0.38)
                $0.horizon = RGBA(0.72, 0.42, 0.32)
                $0.distance = RGBA(0.17, 0.14, 0.22)
                $0.sun = RGBA(1, 0.66, 0.30)
                $0.blades = RGBA(0.62, 0.62, 0.20)
                $0.shade = RGBA(0.10, 0.09, 0.05)
                $0.bokeh = 0
                $0.wings = .white
            },
            Theme("Lavender") {
                $0.lavender = 1
                $0.poppies = 0.06
                $0.cornflowers = 0
                $0.daisies = 0
                $0.dandelions = 0
                $0.tallGrass = 0.06
                $0.flowers = 1
                $0.flowerSize = 1.05
                $0.grass = 0.4
                $0.wind = 0.3
                $0.backdrop = .hills
                $0.sunPosition = 0.8
                $0.sunHeight = 0.55
                $0.sky = RGBA(0.16, 0.13, 0.36)
                $0.horizon = RGBA(0.72, 0.42, 0.60)
                $0.distance = RGBA(0.17, 0.12, 0.32)
                $0.sun = RGBA(1, 0.62, 0.52)
                $0.blades = RGBA(0.44, 0.54, 0.38)
                $0.shade = RGBA(0.08, 0.07, 0.15)
                $0.butterflies = 4
                $0.bees = 10
                $0.wings = .white
                $0.bokeh = 0
                $0.seeds = 0
            },
            Theme("Moonlit") {
                $0.backdrop = .night
                $0.daisies = 1
                $0.poppies = 0.15
                $0.cornflowers = 0.6
                $0.lavender = 0.5
                $0.dandelions = 0.6
                $0.tallGrass = 0.1
                $0.flowers = 0.5
                $0.wind = 0.26
                $0.windSpeed = 0.7
                $0.sunPosition = 0.72
                $0.sunHeight = 0.72
                $0.sky = RGBA(0.02, 0.04, 0.13)
                $0.horizon = RGBA(0.11, 0.22, 0.38)
                $0.distance = RGBA(0.03, 0.08, 0.15)
                $0.sun = RGBA(0.78, 0.88, 1)
                $0.dew = 1
                $0.dewColor = RGBA(0.45, 0.88, 1)
                $0.butterflies = 4
                $0.wings = .moth
                $0.bees = 0
                $0.pollen = 0.35
                $0.bokeh = 0
                $0.rays = 0.5
            },
            Theme("Tulips") {
                $0.tulips = 1
                $0.poppies = 0
                $0.cornflowers = 0
                $0.daisies = 0.12
                $0.lavender = 0
                $0.dandelions = 0
                $0.tallGrass = 0
                $0.flowers = 1
                $0.flowerSize = 1.12
                $0.wind = 0.25
                $0.sky = RGBA(0.07, 0.19, 0.38)
                $0.horizon = RGBA(0.36, 0.52, 0.62)
                $0.distance = RGBA(0.14, 0.30, 0.34)
                $0.sun = RGBA(1, 0.90, 0.70)
                $0.sunPosition = 0.3
                $0.blades = RGBA(0.36, 0.66, 0.30)
                $0.shade = RGBA(0.03, 0.12, 0.10)
                $0.wings = .yellow
                $0.seeds = 0
            },
            Theme("Autumn") {
                $0.poppies = 0
                $0.cornflowers = 0
                $0.daisies = 0.1
                $0.lavender = 0
                $0.dandelions = 0.6
                $0.tallGrass = 0.7
                $0.wheat = 0.4
                $0.flowers = 0.5
                $0.wind = 0.62
                $0.sky = RGBA(0.15, 0.11, 0.10)
                $0.horizon = RGBA(0.56, 0.31, 0.12)
                $0.distance = RGBA(0.25, 0.13, 0.07)
                $0.sun = RGBA(1, 0.60, 0.22)
                $0.sunHeight = 0.7
                $0.blades = RGBA(0.74, 0.46, 0.14)
                $0.shade = RGBA(0.13, 0.06, 0.04)
                $0.straw = RGBA(0.86, 0.60, 0.32)
                $0.butterflies = 3
                $0.wings = .peacock
                $0.bees = 1
                $0.seeds = 1
                $0.pollen = 0.7
            },
            Theme("Zen reeds") {
                $0.poppies = 0
                $0.cornflowers = 0
                $0.daisies = 0
                $0.lavender = 0
                $0.dandelions = 0
                $0.tallGrass = 1
                $0.flowers = 0.42
                $0.flowerSize = 1.15
                $0.grass = 0.34
                $0.height = 0.62
                $0.closeUp = false
                $0.wind = 0.34
                $0.windSpeed = 0.6
                $0.backdrop = .hills
                $0.sky = RGBA(0.17, 0.22, 0.25)
                $0.horizon = RGBA(0.54, 0.54, 0.48)
                $0.distance = RGBA(0.17, 0.22, 0.24)
                $0.sun = RGBA(0.96, 0.88, 0.72)
                $0.sunPosition = 0.66
                $0.sunHeight = 0.6
                $0.blades = RGBA(0.66, 0.60, 0.40)
                $0.shade = RGBA(0.16, 0.15, 0.12)
                $0.straw = RGBA(0.86, 0.78, 0.62)
                $0.butterflies = 0
                $0.bees = 0
                $0.rabbit = false
                $0.seeds = 0.15
                $0.dew = 0
                $0.pollen = 0.2
                $0.bokeh = 0
                $0.rays = 0.3
            },
            Theme("Clear air") {
                $0.backdrop = .clear
                $0.height = 0.5
                $0.pollen = 0.25
            },
        ]
    }
}
