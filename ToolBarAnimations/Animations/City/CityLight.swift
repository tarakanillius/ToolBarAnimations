import simd

/// The light of one moment of the day.
struct CityLight {
    var zenith: SIMD3<Float>, horizon: SIMD3<Float>, haze: SIMD3<Float>
    /// Light on every wall, and light from the sun or the moon.
    var ambient: SIMD3<Float>, key: SIMD3<Float>
    /// Shares of 0...1: lit windows, street lamps, stars.
    var windows: Float, lamps: Float, stars: Float

    private static let hours: [(Float, CityLight)] = [
        (0, CityLight(zenith: [0.012, 0.02, 0.065], horizon: [0.07, 0.085, 0.18], haze: [0.055, 0.068, 0.145], ambient: [0.10, 0.125, 0.23], key: [0.10, 0.15, 0.27], windows: 0.75, lamps: 1, stars: 1)),
        (4.6, CityLight(zenith: [0.025, 0.045, 0.13], horizon: [0.17, 0.16, 0.29], haze: [0.11, 0.115, 0.22], ambient: [0.14, 0.16, 0.28], key: [0.12, 0.14, 0.24], windows: 0.4, lamps: 1, stars: 0.7)),
        (6.2, CityLight(zenith: [0.17, 0.25, 0.48], horizon: [0.98, 0.58, 0.42], haze: [0.6, 0.42, 0.45], ambient: [0.33, 0.32, 0.43], key: [1, 0.52, 0.32], windows: 0.75, lamps: 0.7, stars: 0)),
        (7.4, CityLight(zenith: [0.30, 0.47, 0.72], horizon: [0.88, 0.80, 0.72], haze: [0.68, 0.70, 0.74], ambient: [0.5, 0.53, 0.6], key: [1, 0.80, 0.58], windows: 0.45, lamps: 0.15, stars: 0)),
        (12, CityLight(zenith: [0.20, 0.45, 0.80], horizon: [0.62, 0.79, 0.91], haze: [0.58, 0.71, 0.82], ambient: [0.56, 0.62, 0.7], key: [1, 0.96, 0.88], windows: 0.18, lamps: 0, stars: 0)),
        (16.5, CityLight(zenith: [0.22, 0.40, 0.70], horizon: [0.90, 0.76, 0.60], haze: [0.72, 0.65, 0.62], ambient: [0.48, 0.49, 0.56], key: [1, 0.78, 0.52], windows: 0.3, lamps: 0, stars: 0)),
        (18.4, CityLight(zenith: [0.15, 0.15, 0.40], horizon: [1, 0.47, 0.20], haze: [0.66, 0.33, 0.33], ambient: [0.27, 0.22, 0.34], key: [1, 0.48, 0.22], windows: 0.75, lamps: 0.75, stars: 0.05)),
        (19.2, CityLight(zenith: [0.055, 0.085, 0.27], horizon: [0.62, 0.36, 0.42], haze: [0.27, 0.23, 0.41], ambient: [0.16, 0.17, 0.32], key: [0.6, 0.33, 0.35], windows: 0.95, lamps: 1, stars: 0.3)),
        (20.2, CityLight(zenith: [0.03, 0.05, 0.17], horizon: [0.19, 0.22, 0.44], haze: [0.12, 0.145, 0.31], ambient: [0.125, 0.15, 0.28], key: [0.18, 0.2, 0.36], windows: 1, lamps: 1, stars: 0.6)),
        (22, CityLight(zenith: [0.014, 0.024, 0.075], horizon: [0.09, 0.105, 0.22], haze: [0.07, 0.085, 0.175], ambient: [0.105, 0.13, 0.235], key: [0.10, 0.15, 0.27], windows: 0.95, lamps: 1, stars: 0.9)),
    ]

    static func at(_ hour: Float) -> CityLight {
        let hour = hour - (hour / 24).rounded(.down) * 24
        let next = hours.firstIndex { $0.0 > hour }
        let (from, a) = hours[(next ?? hours.count) - 1], (to, b) = next.map { hours[$0] } ?? (24, hours[0].1)
        let t = (hour - from) / (to - from), s = t * t * (3 - 2 * t)
        func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { a + (b - a) * s }
        func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * s }
        return CityLight(zenith: mix(a.zenith, b.zenith), horizon: mix(a.horizon, b.horizon), haze: mix(a.haze, b.haze),
                         ambient: mix(a.ambient, b.ambient), key: mix(a.key, b.key),
                         windows: mix(a.windows, b.windows), lamps: mix(a.lamps, b.lamps), stars: mix(a.stars, b.stars))
    }

    /// Pulls every color toward `tint` without changing how bright it is.
    func tinted(_ tint: SIMD3<Float>, _ amount: Float) -> CityLight {
        let weights = SIMD3<Float>(0.3, 0.55, 0.15), hue = tint / max(0.15, simd_dot(tint, weights))
        func shift(_ c: SIMD3<Float>, _ k: Float = 1) -> SIMD3<Float> { c + (hue * simd_dot(c, weights) - c) * amount * k }
        var light = self
        light.zenith = shift(zenith, 0.8)
        light.horizon = shift(horizon) * (1 + amount * 0.7)
        light.haze = shift(haze) * (1 + amount * 0.5)
        light.ambient = shift(ambient, 0.6)
        return light
    }
}
