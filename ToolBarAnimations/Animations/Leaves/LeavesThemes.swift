extension LeavesScene {
    static var themes: [Theme<LeavesSettings>] {
        [
            Theme("Autumn wood"),
            Theme("Cherry blossom") {
                $0.maple = 0
                $0.oak = 0
                $0.birch = 0
                $0.sakura = 1
                $0.falling = 0.85
                $0.foliage = 1
                $0.branches = 0.6
                $0.wind = 0.4
                $0.speed = 0.85
                $0.carpet = 0.6
                $0.backdrop = .mountains
                $0.sky = RGBA(0.20, 0.24, 0.42)
                $0.horizon = RGBA(0.66, 0.44, 0.56)
                $0.distance = RGBA(0.20, 0.17, 0.32)
                $0.sun = RGBA(1, 0.74, 0.68)
                $0.sunPosition = 0.86
                $0.sunHeight = 0.6
                $0.wood = RGBA(0.24, 0.15, 0.17)
                $0.mist = 0.6
                $0.rays = 0.3
                $0.robin = false
            },
            Theme("Ginkgo gold") {
                $0.maple = 0
                $0.oak = 0
                $0.birch = 0
                $0.ginkgo = 1
                $0.first = RGBA(0.98, 0.76, 0.10)
                $0.second = RGBA(1, 0.84, 0.22)
                $0.third = RGBA(0.90, 0.70, 0.16)
                $0.carpet = 0.9
                $0.sky = RGBA(0.05, 0.12, 0.17)
                $0.horizon = RGBA(0.22, 0.32, 0.31)
                $0.distance = RGBA(0.05, 0.10, 0.12)
                $0.sun = RGBA(1, 0.86, 0.50)
                $0.wood = RGBA(0.25, 0.21, 0.18)
            },
            Theme("Green summer") {
                $0.maple = 0.35
                $0.oak = 0.8
                $0.birch = 1
                $0.first = RGBA(0.24, 0.52, 0.14)
                $0.second = RGBA(0.42, 0.66, 0.18)
                $0.third = RGBA(0.34, 0.60, 0.26)
                $0.falling = 0.16
                $0.carpet = 0.25
                $0.branches = 0.9
                $0.foliage = 1
                $0.wind = 0.25
                $0.gusts = 0.3
                $0.whirls = false
                $0.sky = RGBA(0.06, 0.16, 0.15)
                $0.horizon = RGBA(0.20, 0.33, 0.20)
                $0.distance = RGBA(0.04, 0.11, 0.07)
                $0.sun = RGBA(1, 0.93, 0.60)
                $0.rays = 0.7
            },
            Theme("October storm") {
                $0.falling = 1
                $0.wind = 0.95
                $0.gusts = 1
                $0.speed = 1.5
                $0.foliage = 0.35
                $0.size = 0.85
                $0.first = RGBA(0.62, 0.26, 0.12)
                $0.second = RGBA(0.72, 0.44, 0.16)
                $0.third = RGBA(0.52, 0.34, 0.18)
                $0.sky = RGBA(0.13, 0.15, 0.19)
                $0.horizon = RGBA(0.32, 0.33, 0.35)
                $0.distance = RGBA(0.09, 0.10, 0.13)
                $0.sun = RGBA(0.72, 0.74, 0.78)
                $0.rays = 0
                $0.mist = 0.9
                $0.robin = false
            },
            Theme("Harvest moon") {
                $0.maple = 1
                $0.oak = 0.1
                $0.birch = 0.2
                $0.first = RGBA(0.86, 0.14, 0.12)
                $0.second = RGBA(0.92, 0.30, 0.10)
                $0.third = RGBA(0.72, 0.10, 0.20)
                $0.backdrop = .night
                $0.sky = RGBA(0.03, 0.04, 0.12)
                $0.horizon = RGBA(0.20, 0.17, 0.30)
                $0.distance = RGBA(0.05, 0.05, 0.11)
                $0.sun = RGBA(1, 0.84, 0.60)
                $0.sunPosition = 0.68
                $0.sunHeight = 0.62
                $0.falling = 0.35
                $0.speed = 0.8
                $0.rays = 0.25
                $0.robin = false
            },
            Theme("Clear air") {
                $0.backdrop = .clear
                $0.carpet = 0.4
            },
        ]
    }
}
