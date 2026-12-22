import simd

/// One world. Everything up to `padding` must match SpacePlanet in SpacePlanets.metal.
struct SpacePlanet {
    enum Kind: Int { case gas, rock, ice, living, molten }

    var colorA, colorB, colorC, air: SIMD4<Float>
    var sun = SIMD4<Float>.zero, sunColor = SIMD4<Float>.zero
    var center: SIMD2<Float>
    var radius, kind: Float
    var turn, lean, ring, seed: Float
    var time: Float = 0
    var padding: Float = 0
    /// Resting place on the panorama and the share of the drift it follows. Not read by the shader.
    var home: SIMD2<Float>
    var depth, turnSpeed: Float

    init(_ kind: Kind, _ colors: [RGBA], air: RGBA, home: SIMD2<Float>, radius: Float, depth: Float, lean: Float, ring: Float, seed: Float, turnSpeed: Float) {
        colorA = colors[0].simd
        colorB = colors[1].simd
        colorC = colors[2].simd
        // Straight alpha: it says how thick the air is.
        self.air = SIMD4(Float(air.red), Float(air.green), Float(air.blue), Float(air.alpha))
        self.kind = Float(kind.rawValue)
        self.home = home
        self.radius = radius
        self.depth = depth
        self.lean = lean
        self.ring = ring
        self.seed = seed
        self.turnSpeed = turnSpeed
        center = home
        turn = seed
    }

    mutating func light(from direction: SIMD3<Float>, _ color: RGBA) {
        sun = SIMD4(direction, 0)
        sunColor = color.simd
    }

    mutating func move(_ dt: Float, spin: Float, time: Float) {
        turn = (turn + dt * turnSpeed * spin).truncatingRemainder(dividingBy: 2 * .pi)
        self.time = time
    }

    /// Planets leave on the left and return on the right after a stretch of empty sky.
    mutating func place(drift: Float, shift: SIMD2<Float>, bar: SIMD2<Float>) {
        center = home - shift * (0.6 + 2 * depth)
        guard depth > 0 else { return }
        let margin: Float = 120, loop = bar.x + 2 * margin
        let x = (home.x + margin - drift * depth) / loop
        center.x = (x - x.rounded(.down)) * loop - margin - shift.x * (0.6 + 2 * depth)
    }

    // MARK: Systems

    private static let looks: [(kind: Kind, colors: [RGBA], air: RGBA)] = [
        (.gas, [RGBA(0.72, 0.5, 0.34), RGBA(0.93, 0.82, 0.66), RGBA(0.82, 0.36, 0.2)], RGBA(1, 0.8, 0.55, 0.45)),
        (.living, [RGBA(0.03, 0.16, 0.42), RGBA(0.16, 0.38, 0.14), RGBA(0.62, 0.48, 0.28)], RGBA(0.35, 0.65, 1, 1)),
        (.rock, [RGBA(0.5, 0.24, 0.14), RGBA(0.78, 0.45, 0.27), RGBA(0.95, 0.9, 0.86)], RGBA(1, 0.6, 0.4, 0.4)),
        (.gas, [RGBA(0.16, 0.36, 0.72), RGBA(0.36, 0.68, 0.92), RGBA(0.86, 0.95, 1)], RGBA(0.45, 0.75, 1, 0.7)),
        (.ice, [RGBA(0.55, 0.75, 0.86), RGBA(0.86, 0.94, 0.98), RGBA(0.2, 0.42, 0.6)], RGBA(0.7, 0.9, 1, 0.5)),
        (.rock, [RGBA(0.32, 0.31, 0.32), RGBA(0.56, 0.54, 0.52), RGBA(0.7, 0.7, 0.7)], RGBA(0.6, 0.65, 0.7, 0)),
        (.molten, [RGBA(0.09, 0.06, 0.06), RGBA(0.3, 0.18, 0.15), RGBA(1, 0.3, 0.05)], RGBA(1, 0.35, 0.12, 0.5)),
        (.gas, [RGBA(0.45, 0.3, 0.6), RGBA(0.85, 0.65, 0.8), RGBA(0.98, 0.9, 0.8)], RGBA(0.85, 0.65, 1, 0.5)),
    ]

    @MainActor static func system(_ settings: SpaceSettings, bar: SIMD2<Float>, isPreview: Bool) -> [SpacePlanet] {
        let size = Float(settings.planetSize) * bar.y / 39
        let order: [Int]
        switch settings.planets {
        case .none: return []
        case .horizon: return horizon(bar, size, isPreview)
        case .mixed: order = [1, 0, 2, 4, 3, 5, 7, 6]
        case .giants: order = [0, 3, 7, 0, 5, 7, 3, 0]
        case .frozen: order = [4, 3, 5, 4, 1, 4, 3, 5]
        case .molten: order = [6, 5, 2, 6, 0, 6, 5, 2]
        }
        // The first two stand in the free stretches beside the camera housing.
        let places: [Float] = isPreview ? [0.3, 0.76, 0.52, 0.12, 0.9, 0.42, 0.64, 0.2] : [0.365, 0.665, 0.06, 0.865, 0.21, 0.78, 0.96, 0.5]
        let radii: [Float] = isPreview ? [15, 11, 4, 3.5, 5, 3, 4, 3] : [14, 21, 6, 9.5, 4.5, 6.5, 12, 5]
        var random = Random(seed: 12)
        return (0..<min(8, max(1, Int(settings.planetCount.rounded())))).map { i in
            let look = looks[order[i]], radius = radii[i] * size
            let hasRing = settings.rings && look.kind == .gas
            return SpacePlanet(
                look.kind, look.colors, air: look.air,
                home: SIMD2(places[i] * bar.x, bar.y * random.float(0.36...0.62)), radius: radius,
                depth: 0.35 + 0.02 * radius, lean: random.float(-0.55 ... -0.2), ring: hasRing ? random.float(2.05...2.35) : 0,
                seed: Float(i) * 3.7 + 1.3, turnSpeed: random.float(0.02...0.05)
            )
        }.sorted { $0.radius < $1.radius }
    }

    /// Huge worlds seen from orbit: only the lit edge rises into the picture.
    private static func horizon(_ bar: SIMD2<Float>, _ size: Float, _ isPreview: Bool) -> [SpacePlanet] {
        let living = looks[1], moon = looks[5]
        let radius = (isPreview ? 230 : 620) * size, second = 420 * size
        var worlds = [
            SpacePlanet(living.kind, living.colors, air: living.air, home: SIMD2(bar.x * (isPreview ? 0.62 : 0.3), bar.y * 0.42 + radius),
                        radius: radius, depth: 0, lean: 1.35, ring: 0, seed: 5.3, turnSpeed: 0.0022),
            SpacePlanet(moon.kind, moon.colors, air: moon.air, home: SIMD2(bar.x * (isPreview ? 0.2 : 0.47), bar.y * 0.34),
                        radius: 5.5 * size, depth: 0.12, lean: 0.2, ring: 0, seed: 2, turnSpeed: 0.01),
        ]
        if !isPreview {
            let ice = looks[4]
            worlds.insert(SpacePlanet(ice.kind, ice.colors, air: RGBA(0.45, 0.8, 1, 1), home: SIMD2(bar.x * 0.76, bar.y * 0.55 + second),
                                      radius: second, depth: 0, lean: -1.2, ring: 0, seed: 9.1, turnSpeed: 0.002), at: 0)
        }
        return worlds
    }
}
