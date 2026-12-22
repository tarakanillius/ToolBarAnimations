import simd

/// Cars on two lanes that keep their distance and stop for red lights, and people on the sidewalk.
struct CityTraffic {
    struct Car {
        var x: Float, speed: Float
        var wish: Float
        var length: Float
        var look: Int
        var brake: Float = 0
    }

    struct Lane {
        /// 1 drives to the right, -1 to the left.
        var direction: Float
        /// Where the wheels touch the road.
        var y: Float
        var size: Float
        /// The first car drives ahead of the others.
        var cars: [Car] = []
    }

    struct Walker {
        var x: Float, speed: Float
        var phase: Float
        var y: Float
        var look: Int
    }

    private(set) var lanes: [Lane] = []
    private(set) var walkers: [Walker] = []
    let crossings: [Float]
    private let unit: Float, start: Float, loop: Float
    private var time: Float = 0
    private static let cycle: Float = 17

    init(width: Float, unit: Float, crossings: [Float], amount: Float, people: Bool, random: inout Random) {
        self.unit = unit
        self.crossings = crossings
        start = -40 * unit
        loop = width + 80 * unit
        lanes = [Lane(direction: -1, y: 71.4 * unit, size: 0.86), Lane(direction: 1, y: 76.6 * unit, size: 1)]
        for i in lanes.indices where amount > 0 {
            var x = loop - random.float(0...60) * unit
            while x > 34 * unit {
                var look = random.chance(0.05) ? CityArt.bus : random.int(0..<CityArt.bus)
                if look == lanes[i].cars.last?.look { look = (look + 1) % CityArt.bus }
                let wish = random.float(26...38) * unit, length = CityArt.carLengths[look] * unit * lanes[i].size
                lanes[i].cars.append(Car(x: x, speed: wish, wish: wish, length: length, look: look))
                // Cars come in loose groups.
                x -= length + (random.chance(0.4) ? random.float(8...26) : random.float(30...190) / max(0.12, amount)) * unit
            }
        }
        guard people else { return }
        for _ in 0..<Int(width / unit / 62) {
            walkers.append(Walker(x: random.float() * width, speed: random.float(3.6...6.4) * unit * (random.chance(0.5) ? 1 : -1),
                                  phase: random.float(0...4), y: random.float(64.6...66) * unit, look: random.int(0..<CityArt.people)))
        }
    }

    /// 0 green, 1 yellow, 2 red.
    func signal(_ crossing: Int) -> Int {
        let t = (time + Float(crossing) * 6.3).truncatingRemainder(dividingBy: Self.cycle)
        return t < 10.5 ? 0 : t < 12 ? 1 : 2
    }

    /// Lane positions run in driving direction; this turns one into a place on the screen.
    func screenX(_ car: Car, _ lane: Lane) -> Float { lane.direction > 0 ? start + car.x : start + loop - car.x }

    mutating func step(_ dt: Float, speed: Float) {
        time += dt
        for l in lanes.indices {
            var cars = lanes[l].cars
            lanes[l].cars = []
            let direction = lanes[l].direction
            for i in cars.indices {
                var car = cars[i]
                let ahead = i == 0 ? cars[cars.count - 1].x + loop : cars[i - 1].x
                var gap = cars.count > 1 ? ahead - car.x - car.length : 1e5
                for (c, crossing) in crossings.enumerated() where signal(c) > 0 {
                    let line = direction > 0 ? crossing - start - 12 * unit : start + loop - crossing - 12 * unit
                    let room = line - car.x
                    if room > -2 * unit, room < 70 * unit { gap = min(gap, max(0, room)) }
                }
                let target = min(car.wish * speed, max(0, gap - 5 * unit) * 1.15)
                let push = (target - car.speed) * (target < car.speed ? 3.2 : 0.8)
                car.speed = max(0, car.speed + push * dt)
                car.brake += ((push < -3 * unit || car.speed < 1.5 * unit ? 1 : 0) - car.brake) * min(1, 9 * dt)
                car.x += car.speed * dt
                cars[i] = car
            }
            // The leader starts over behind everyone else.
            if let first = cars.first, first.x > loop {
                var car = cars.removeFirst()
                car.x -= loop
                if let last = cars.last { car.x = min(car.x, last.x - car.length) }
                cars.append(car)
            }
            lanes[l].cars = cars
        }
        for i in walkers.indices {
            walkers[i].x += walkers[i].speed * dt
            walkers[i].phase += abs(walkers[i].speed) / unit * dt * 0.95
            if walkers[i].x < start { walkers[i].x += loop } else if walkers[i].x > start + loop { walkers[i].x -= loop }
        }
    }
}
