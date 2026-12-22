import simd

/// Light of a time of day.
struct TrainLight {
    var zenith: SIMD3<Float>, horizon: SIMD3<Float>, haze: SIMD3<Float>
    var ambient: SIMD3<Float>, key: SIMD3<Float>
    /// Need for lamps, and visibility of the stars, 0...1.
    var night: Float, stars: Float
    /// Sun or moon: share of the width, units from the top, radius in units.
    var orb: SIMD3<Float>, isMoon = false

    static func at(_ light: TrainSettings.Light) -> TrainLight {
        switch light {
        case .morning: TrainLight(zenith: [0.20, 0.40, 0.68], horizon: [0.90, 0.79, 0.70], haze: [0.64, 0.66, 0.74], ambient: [0.36, 0.41, 0.52], key: [0.94, 0.79, 0.60], night: 0.18, stars: 0, orb: [0.36, 20, 5])
        case .noon: TrainLight(zenith: [0.11, 0.36, 0.70], horizon: [0.56, 0.74, 0.86], haze: [0.50, 0.65, 0.77], ambient: [0.40, 0.46, 0.54], key: [0.88, 0.82, 0.70], night: 0, stars: 0, orb: [0.62, 8, 4.4])
        case .sunset: TrainLight(zenith: [0.15, 0.14, 0.38], horizon: [1, 0.48, 0.22], haze: [0.66, 0.35, 0.35], ambient: [0.25, 0.22, 0.34], key: [0.98, 0.46, 0.20], night: 0.6, stars: 0.05, orb: [0.35, 33, 7])
        case .dusk: TrainLight(zenith: [0.04, 0.07, 0.22], horizon: [0.48, 0.35, 0.43], haze: [0.22, 0.25, 0.39], ambient: [0.17, 0.215, 0.34], key: [0.40, 0.36, 0.42], night: 0.92, stars: 0.55, orb: [0.33, 14, 4.6], isMoon: true)
        case .night: TrainLight(zenith: [0.010, 0.020, 0.065], horizon: [0.085, 0.115, 0.235], haze: [0.065, 0.09, 0.185], ambient: [0.13, 0.17, 0.29], key: [0.24, 0.32, 0.50], night: 1, stars: 1, orb: [0.36, 13, 5.4], isMoon: true)
        }
    }
}

/// Colors of a country, and what grows and stands in it: four plants, then four buildings.
struct TrainLand {
    var grass: SIMD3<Float>, field: SIMD3<Float>, forest: SIMD3<Float>, rock: SIMD3<Float>
    var pictures: [TrainNature.Picture]
    var snow: Float = 0, desert: Float = 0

    static func of(_ land: TrainSettings.Land) -> TrainLand {
        switch land {
        case .alpine: TrainLand(grass: [0.30, 0.44, 0.20], field: [0.46, 0.52, 0.25], forest: [0.13, 0.26, 0.18], rock: [0.46, 0.45, 0.50],
                                pictures: [.pine, .tallPine, .pine, .round, .chalet, .chalet, .church, .cabin])
        case .meadows: TrainLand(grass: [0.33, 0.46, 0.20], field: [0.66, 0.60, 0.28], forest: [0.17, 0.31, 0.16], rock: [0.42, 0.42, 0.48],
                                 pictures: [.round, .poplar, .birch, .bush, .house, .windmill, .barn, .church])
        case .autumn: TrainLand(grass: [0.44, 0.40, 0.18], field: [0.66, 0.46, 0.20], forest: [0.44, 0.23, 0.10], rock: [0.42, 0.38, 0.40],
                                pictures: [.golden, .red, .birch, .pine, .barn, .house, .cabin, .church])
        case .winter: TrainLand(grass: [0.36, 0.38, 0.34], field: [0.44, 0.42, 0.36], forest: [0.14, 0.23, 0.22], rock: [0.40, 0.43, 0.52],
                                pictures: [.snowPine, .snowPine, .bare, .snowPine, .snowChalet, .snowChalet, .snowChurch, .snowChalet], snow: 1)
        case .desert: TrainLand(grass: [0.52, 0.42, 0.24], field: [0.76, 0.52, 0.31], forest: [0.40, 0.36, 0.20], rock: [0.68, 0.35, 0.21],
                                pictures: [.cactus, .boulder, .scrub, .cactus, .waterTower, .adobe, .adobe, .windPump], desert: 1)
        case .coast: TrainLand(grass: [0.38, 0.48, 0.24], field: [0.62, 0.58, 0.33], forest: [0.18, 0.33, 0.20], rock: [0.50, 0.47, 0.44],
                               pictures: [.palm, .round, .bush, .palm, .cottage, .lighthouse, .cottage, .house])
        }
    }
}
