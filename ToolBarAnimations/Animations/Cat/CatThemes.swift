extension CatScene {
    static var themes: [Theme<CatSettings>] {
        [
            Theme("Ginger on the fence"),
            Theme("Over the roofs") {
                $0.coat = .black
                $0.place = .roofs
                $0.toy = .none
                $0.energy = 0.7
                $0.eyes = RGBA(0.98, 0.82, 0.25)
                $0.sky = RGBA(0.03, 0.05, 0.15)
                $0.horizon = RGBA(0.17, 0.18, 0.36)
                $0.distance = RGBA(0.05, 0.05, 0.12)
                $0.wood = RGBA(0.42, 0.24, 0.22)
                $0.glow = RGBA(1, 0.80, 0.48)
                $0.lamp = 0.62
            },
            Theme("Rainy window") {
                $0.coat = .siamese
                $0.place = .window
                $0.energy = 0.2
                $0.toy = .none
                $0.sky = RGBA(0.09, 0.14, 0.24)
                $0.horizon = RGBA(0.22, 0.29, 0.38)
                $0.distance = RGBA(0.07, 0.10, 0.16)
                $0.wood = RGBA(0.56, 0.42, 0.31)
                $0.glow = RGBA(1, 0.74, 0.44)
                $0.lamp = 0.3
            },
            Theme("Calico and butterfly") {
                $0.coat = .calico
                $0.toy = .butterfly
                $0.toyColor = RGBA(0.35, 0.62, 1)
                $0.energy = 0.8
                $0.sky = RGBA(0.13, 0.27, 0.36)
                $0.horizon = RGBA(0.36, 0.48, 0.36)
                $0.distance = RGBA(0.09, 0.24, 0.13)
                $0.wood = RGBA(0.62, 0.60, 0.56)
                $0.glow = RGBA(1, 0.92, 0.66)
            },
            Theme("Two friends") {
                $0.coat = .tuxedo
                $0.hasFriend = true
                $0.friend = .ginger
                $0.place = .roofs
                $0.life = 0.9
                $0.energy = 0.45
                $0.sky = RGBA(0.16, 0.15, 0.32)
                $0.horizon = RGBA(0.62, 0.34, 0.34)
                $0.distance = RGBA(0.14, 0.09, 0.18)
                $0.wood = RGBA(0.30, 0.30, 0.38)
                $0.glow = RGBA(1, 0.68, 0.42)
                $0.lamp = 0.3
            },
            Theme("Sleepy grey") {
                $0.coat = .grey
                $0.energy = 0
                $0.fluff = 0.6
                $0.place = .window
                $0.life = 0
                $0.toy = .none
                $0.sky = RGBA(0.18, 0.12, 0.25)
                $0.horizon = RGBA(0.52, 0.32, 0.32)
                $0.distance = RGBA(0.14, 0.09, 0.17)
                $0.wood = RGBA(0.42, 0.30, 0.27)
                $0.glow = RGBA(1, 0.66, 0.36)
            },
            Theme("Just the cat") {
                $0.place = .none
            },
        ]
    }
}
