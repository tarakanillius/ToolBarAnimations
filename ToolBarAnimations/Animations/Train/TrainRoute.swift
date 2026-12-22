import simd

/// What the line passes: stations, bridges and tunnels, laid out ahead of the train as it goes.
struct TrainRoute {
    enum Kind { case station, stoneBridge, greenBridge, redBridge, tunnel }

    struct Place {
        var kind: Kind
        /// Units from the start of the journey.
        var start: Double
        var length: Double
        var end: Double { start + length }
    }

    private(set) var places: [Place] = []
    private var random = Random(seed: 23)
    private let kinds: [Kind]
    private var last: Kind?
    private var nextStart: Double

    init(_ settings: TrainSettings, view: Double) {
        var kinds: [Kind] = []
        if settings.stations { kinds.append(.station) }
        if settings.bridges { kinds += [.stoneBridge, .greenBridge, .redBridge] }
        if settings.tunnels { kinds.append(.tunnel) }
        self.kinds = kinds
        nextStart = view > 1_000 ? 640 : view + 400
        extend(to: view)
    }

    /// Plans everything up to `distance` plus a bit, and forgets what is far behind.
    mutating func extend(to distance: Double, from passed: Double = 0) {
        places.removeAll { $0.end < passed - 60 }
        guard !kinds.isEmpty else { return }
        while nextStart < distance + 300 {
            var choices = kinds.filter { $0 != last }
            if choices.isEmpty { choices = kinds }
            let kind = choices[random.int(0..<choices.count)]
            let length: Double = switch kind {
            case .station: Double(TrainStation.length)
            case .tunnel: Double(random.float(300...560))
            default: Double(random.float(280...640))
            }
            places.append(Place(kind: kind, start: nextStart, length: length))
            last = kind
            nextStart += length + Double(random.float(900...3_000))
        }
    }

    func first(_ matches: (Kind) -> Bool) -> Place? { places.first { matches($0.kind) } }
}

extension TrainStation {
    nonisolated static var length: Float { 460 }
}
