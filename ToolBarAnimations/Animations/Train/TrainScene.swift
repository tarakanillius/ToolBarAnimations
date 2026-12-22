import Foundation
import Metal
import simd

/// A train journey. The camera travels with the train; the land is computed on the GPU from the
/// distance covered, so it goes on for hours without repeating, and nothing is stored.
final class TrainScene: ToolbarScene {
    static let info = SceneInfo(id: "train", title: "Train", symbol: "train.side.front.car",
                                summary: "A long train travels through a changing landscape, past stations, over bridges and through tunnels. Point at the train and it whistles.", opacity: 0.95)
    static var themes: [Theme<TrainSettings>] { TrainSettings.themes }
    static var controls: [ControlGroup<TrainSettings>] { TrainSettings.controls }

    /// Must match TrainWorld in TrainWorld.h.
    private struct World {
        var zenith: SIMD4<Float> = .zero, horizon: SIMD4<Float> = .zero, haze: SIMD4<Float> = .zero
        var ambient: SIMD4<Float> = .zero, key: SIMD4<Float> = .zero, orb: SIMD4<Float> = .zero
        var grass: SIMD4<Float> = .zero, field: SIMD4<Float> = .zero, forest: SIMD4<Float> = .zero, rock: SIMD4<Float> = .zero
        var lamp: SIMD4<Float> = .zero
        var bridges: (SIMD4<Float>, SIMD4<Float>) = (.zero, .zero)
        var tunnel: SIMD4<Float> = .zero
        var scroll: SIMD4<Float> = .zero, scroll2: SIMD4<Float> = .zero
        var meteor: SIMD4<Float> = .zero
        var unit: Float = 1, night: Float = 0
        var stars: Float = 0, clouds: Float = 0, aurora: Float = 0
        var mountains: Float = 0, forests: Float = 0, villages: Float = 0, water: Float = 0
        var snow: Float = 0, desert: Float = 0
        var exposure: Float = 1, lift: Float = 0
        var layer: Int32 = 0
        /// Fills the last 16 bytes, so `Row` lines up with its Metal twin.
        var padding: SIMD2<Float> = .zero
    }

    /// Must match TrainRow in TrainTrack.metal.
    private struct Row {
        var world: World
        var layer: Int32
        var spacing: Float, scale: Float, haze: Float
    }

    /// Must match TrainFall in TrainTrack.metal.
    private struct Fall {
        var color: SIMD4<Float>
        var unit: Float, drift: Float, travel: Float
        var isSnow: Int32
    }

    private struct Wagon {
        var vehicle: TrainVehicles.Vehicle
        /// First picture in the sheet.
        var picture: Int
        /// Units from the front of the train to the middle of this wagon.
        var place: Float
        var phase: Float
        let wheels: [(x: Float, radius: Float)]
        let hasPassengers: Bool
    }

    private struct Visitor {
        var position: SIMD2<Float>, speed: Float
        /// Balloon picture, or nil for a flock of birds.
        var balloon: Int?
        var scale: Float
    }

    private var settings: TrainSettings
    private let layout: Layout
    private let unit: Float
    private var random = Random(seed: 6)
    private let nothing = GPU.shared.makeBuffer([Float](repeating: 0, count: 4))

    private var nature: SpriteSheet
    private var vehicles: SpriteSheet
    private let wheels = TrainVehicles.wheels(), puffs = TrainStation.puffs(), balloons = TrainStation.balloons()
    private var station: SpriteSheet

    private var world = World()
    private var route: TrainRoute
    private var wagons: [Wagon] = []
    private var steam: TrainSteam
    private var visitors: [Visitor] = []

    private var time: Float = 0
    /// Units traveled.
    private var distance = 0.0
    private var pace: Float
    private var front: Float = 0
    private var toot: Float = 9, untilToot: Float = 0
    private var untilVisitor: Float = 4
    private var meteor = (x: Float(0), y: Float(0), age: Float(9)), untilMeteor: Float = 9

    init(settings: TrainSettings, layout: Layout) {
        self.settings = settings
        self.layout = layout
        unit = layout.height / 78
        steam = TrainSteam(unit: unit)
        nature = TrainNature.sheet(TrainLand.of(settings.land).pictures)
        station = TrainStation.sheet(isSnowy: settings.land == .winter)
        vehicles = Self.paint(settings)
        route = TrainRoute(settings, view: Double(layout.width / unit))
        pace = Self.speed(settings)
        wagons = Self.couple(settings)
        world.unit = unit
        world.lift = layout.isDark ? 0 : 0.55
        takeSettings()
        // Start with the plume already in the air.
        for _ in 0..<240 { step(1 / 60, SceneInput()) }
    }

    func apply(_ settings: TrainSettings) -> Bool {
        let old = self.settings
        self.settings = settings
        if settings.land != old.land {
            nature = TrainNature.sheet(TrainLand.of(settings.land).pictures)
            if (settings.land == .winter) != (old.land == .winter) { station = TrainStation.sheet(isSnowy: settings.land == .winter) }
        }
        if settings.kind != old.kind || settings.paint != old.paint || settings.stripe != old.stripe { vehicles = Self.paint(settings) }
        if settings.kind != old.kind || settings.wagons != old.wagons { wagons = Self.couple(settings) }
        if settings.stations != old.stations || settings.bridges != old.bridges || settings.tunnels != old.tunnels {
            distance = 0
            route = TrainRoute(settings, view: Double(layout.width / unit))
        }
        takeSettings()
        return true
    }

    // MARK: Setting up

    private static func rollingStock(_ kind: TrainSettings.Kind) -> [TrainVehicles.Vehicle] {
        switch kind {
        case .steam: [.steamEngine, .tender, .coach, .diner]
        case .express: [.expressHead, .expressCar, .expressTail]
        case .sleeper: [.electricEngine, .sleepingCar, .diner]
        case .freight: [.dieselEngine, .boxcar, .tanker, .hopper, .containers, .timber, .caboose]
        }
    }

    private static func paint(_ settings: TrainSettings) -> SpriteSheet {
        TrainVehicles.sheet(rollingStock(settings.kind), paint: settings.paint, stripe: settings.stripe)
    }

    private static func speed(_ settings: TrainSettings) -> Float {
        let base: Float = switch settings.kind {
        case .steam: 74
        case .express: 135
        case .sleeper: 80
        case .freight: 62
        }
        return base * Float(settings.speed)
    }

    private static func couple(_ settings: TrainSettings) -> [Wagon] {
        let stock = rollingStock(settings.kind), count = Int(settings.wagons)
        var random = Random(seed: 31), order: [TrainVehicles.Vehicle] = []
        switch settings.kind {
        case .steam:
            order = [.steamEngine, .tender] + (0..<count).map { $0 % 6 == 3 ? .diner : .coach }
        case .express:
            order = [.expressHead] + Array(repeating: .expressCar, count: max(0, count - 1)) + [.expressTail]
        case .sleeper:
            order = [.electricEngine] + (0..<count).map { $0 % 7 == 2 ? .diner : .sleepingCar }
        case .freight:
            order = [.dieselEngine] + (count > 8 ? [.dieselEngine] : [])
            var kind = random.int(1..<6)
            while order.count < count {
                // Goods wagons travel in blocks of the same kind.
                for _ in 0..<random.int(1..<4) { order.append(stock[kind]) }
                kind = 1 + (kind + random.int(0..<4)) % 5
            }
            order.append(.caboose)
        }
        var place: Float = 0
        return order.enumerated().map { i, vehicle in
            let gap: Float = settings.kind == .express ? 1 : 2.4
            defer { place += vehicle.length + gap }
            let picture = (stock.firstIndex(of: vehicle)! * TrainVehicles.looks + (i * 7 / 3) % TrainVehicles.looks) * 2
            return Wagon(vehicle: vehicle, picture: picture, place: place + vehicle.length / 2, phase: random.float(0...6.28),
                         wheels: vehicle.wheels, hasPassengers: vehicle.hasPassengers)
        }
    }

    private func takeSettings() {
        let light = TrainLight.at(settings.light), land = TrainLand.of(settings.land)
        let gloom: Float = settings.weather == .dry ? 0 : 0.35
        world.zenith = SIMD4(light.zenith, 1)
        let grey = simd_dot(light.horizon, [0.3, 0.55, 0.15]) * SIMD3<Float>(0.85, 0.9, 1)
        world.horizon = SIMD4(light.horizon + (grey - light.horizon) * gloom, 1)
        world.haze = SIMD4(light.haze, 1)
        world.ambient = SIMD4(light.ambient, 1)
        world.key = SIMD4(light.key * (1 - gloom), 1)
        world.orb = SIMD4(light.orb.x * layout.width, light.orb.y * unit, light.orb.z, light.isMoon ? 1 : 0)
        world.grass = SIMD4(land.grass, 1)
        world.field = SIMD4(land.field, 1)
        world.forest = SIMD4(land.forest, 1)
        world.rock = SIMD4(land.rock, 1)
        world.lamp = settings.windowColor.simd
        world.night = light.night
        world.stars = light.stars * (1 - gloom)
        world.clouds = Float(settings.clouds)
        world.aurora = settings.aurora && light.isMoon ? 1 : 0
        world.mountains = Float(settings.mountains)
        world.forests = Float(settings.forests)
        world.villages = Float(settings.villages)
        world.water = Float(settings.water)
        world.snow = land.snow
        world.desert = land.desert
        let day = min(1, simd_dot(light.ambient, [0.3, 0.55, 0.15]) / 0.45)
        world.exposure = layout.isDark ? 1 - 0.26 * day * day : 1
    }

    // MARK: Movement

    func step(_ dt: Float, _ input: SceneInput) {
        time = (time + dt).truncatingRemainder(dividingBy: 7_200)
        let view = Double(layout.width / unit)
        front = layout.width * Float(settings.position) + sin(time * 0.045) * 40 * unit

        // Slow down for stations.
        let middle = distance + Double(front / unit) - 200
        let isNearStation = route.places.contains { $0.kind == .station && $0.start - 500 < middle && $0.end + 200 > middle }
        let target = Self.speed(settings) * (isNearStation ? 0.55 : 1)
        pace += (target - pace) * min(1, dt * 0.55)
        distance += Double(pace * dt)
        route.extend(to: distance + view, from: distance)
        placeRoute()

        func lap(_ share: Double) -> Float { Float((distance * share + 5_000).truncatingRemainder(dividingBy: 262_144)) }
        world.scroll = SIMD4(lap(0.03), lap(0.075), lap(0.2), lap(0.5))
        world.scroll2 = SIMD4(lap(1), lap(1.55), Float((distance * 0.012 + Double(time) * 0.6).truncatingRemainder(dividingBy: 82_000)), 0)

        stepSteam(dt, input.pointer)
        stepSky(dt)
    }

    private func screen(_ place: TrainRoute.Place) -> SIMD4<Float> {
        SIMD4(Float(place.start - distance) * unit, Float(place.end - distance) * unit, 0, 0)
    }

    private func placeRoute() {
        var bridges: [SIMD4<Float>] = []
        world.tunnel = .zero
        for place in route.places where place.start < distance + Double(layout.width / unit) {
            switch place.kind {
            case .station: continue
            case .tunnel: world.tunnel = screen(place)
            default:
                var edges = screen(place)
                edges.z = place.kind == .stoneBridge ? 0 : place.kind == .greenBridge ? 1 : 2
                bridges.append(edges)
            }
        }
        world.bridges = (bridges.first ?? .zero, bridges.dropFirst().first ?? .zero)
    }

    private func isInTunnel(_ x: Float) -> Bool { x > world.tunnel.x && x < world.tunnel.y }

    private func stepSteam(_ dt: Float, _ pointer: SIMD2<Float>?) {
        toot += dt
        untilToot -= dt
        let length = (wagons.last.map { $0.place + $0.vehicle.length / 2 } ?? 0) * unit
        if let pointer, pointer.x < front, pointer.x > front - length, pointer.y > 32 * unit, untilToot < 0 {
            toot = 0
            untilToot = 3
        }
        steam.step(dt, kind: settings.kind, amount: Float(settings.steam), front: front, pace: pace, tunnel: SIMD2(world.tunnel.x, world.tunnel.y), isWhistling: toot < 0.75)
    }

    private func stepSky(_ dt: Float) {
        for i in visitors.indices { visitors[i].position.x += (visitors[i].speed - pace * 0.05) * unit * dt }
        visitors.removeAll { $0.position.x < -60 * unit || $0.position.x > layout.width + 90 * unit }
        untilVisitor -= dt
        if untilVisitor < 0 {
            untilVisitor = random.float(14...34)
            let isBalloon = random.chance(0.45) && world.night < 0.8 && settings.weather == .dry
            if isBalloon {
                visitors.append(Visitor(position: SIMD2(layout.width + 40 * unit, random.float(12...22) * unit), speed: random.float(-1.5...1.5), balloon: random.int(0..<3), scale: random.float(0.24...0.42)))
            } else if world.night < 0.95 {
                visitors.append(Visitor(position: SIMD2(-50 * unit, random.float(8...20) * unit), speed: random.float(20...32), balloon: nil, scale: random.float(0.8...1.3)))
            }
        }
        meteor.age += dt
        untilMeteor -= dt
        if untilMeteor < 0 {
            untilMeteor = random.float(14...36)
            meteor = (random.float(0.1...1) * layout.width, random.float(1...7) * unit, 0)
        }
        world.meteor = SIMD4(meteor.x - meteor.age * 210 * unit, meteor.y + meteor.age * 63 * unit, world.stars * max(0, 1 - meteor.age / 0.8) * min(1, meteor.age * 9), 0)
    }

    // MARK: Drawing

    func draw(in frame: Frame) {
        frame.shader("trainSkyFragment", world)
        drawVisitors(frame)
        drawLand(frame, 0)
        drawLand(frame, 1)
        if world.water > 0 { frame.instances(vertex: "trainWaterVertex", fragment: "trainWater", nothing, count: 1, vertexCount: 4, world) }
        drawLand(frame, 2)
        frame.encoder.setFragmentTexture(nature.texture, index: 0)
        drawScenery(frame, layer: 2, spacing: 6.5, scale: 0.27, haze: 0.3)
        drawLand(frame, 3)
        frame.encoder.setFragmentTexture(nature.texture, index: 0)
        drawScenery(frame, layer: 3, spacing: 12, scale: 0.5, haze: 0.1)
        drawScenery(frame, layer: 4, spacing: 41, scale: 0.62, haze: 0.03)
        if settings.poles {
            var line = world
            line.layer = settings.kind == .express || settings.kind == .sleeper ? 1 : 0
            frame.instances(vertex: "trainWireVertex", fragment: "trainWire", nothing, count: (Int(layout.width / unit / 128) + 3) * 2, vertexCount: 4, line)
        }
        if world.bridges.0.y != 0 { frame.instances(vertex: "trainBridgeVertex", fragment: "trainBridge", nothing, count: 2, vertexCount: 4, world) }
        drawStations(frame)
        if world.tunnel.y > world.tunnel.x { frame.instances(vertex: "trainTunnelVertex", fragment: "trainTunnel", nothing, count: 1, vertexCount: 4, world) }
        drawTrain(frame)
        drawSteam(frame)
        drawLand(frame, 4)
        guard settings.weather != .dry else { return }
        let isSnow = settings.weather == .snow, amount = Float(settings.weatherAmount)
        let c = simd_min(isSnow ? world.ambient * 1.9 + 0.28 : world.ambient + 0.15, .one)
        let fall = Fall(color: SIMD4(c.x, c.y, c.z, isSnow ? 1 : 0.4), unit: unit, drift: pace / 100, travel: Float(distance.truncatingRemainder(dividingBy: 100_000)), isSnow: isSnow ? 1 : 0)
        frame.instances(vertex: "trainDropVertex", fragment: "trainDrop", nothing, count: Int(layout.width / unit * amount * (isSnow ? 0.6 : 0.4)), vertexCount: 4, fall)
    }

    private func drawLand(_ frame: Frame, _ layer: Int32) {
        var world = world
        world.layer = layer
        let step: Float = layer == 4 ? 1 : layer == 0 ? 2 : 4
        frame.instances(vertex: "trainLandVertex", fragment: "trainLand", nothing, count: 1, vertexCount: (Int(layout.width / unit / step) + 3) * 2, world)
    }

    private func drawScenery(_ frame: Frame, layer: Int32, spacing: Float, scale: Float, haze: Float) {
        let row = Row(world: world, layer: layer, spacing: spacing, scale: scale, haze: haze)
        frame.instances(vertex: "trainSceneryVertex", fragment: "trainScenery", nothing, count: Int(layout.width / unit / spacing) + 7, vertexCount: 4, row)
    }

    /// Color of a thing beside the track in the light of the day.
    private var tint: SIMD4<Float> {
        let c = simd_min((world.ambient + world.key * 0.62) * world.exposure + world.lift * 0.4, .one)
        return SIMD4(c.x, c.y, c.z, 1)
    }

    private func drawVisitors(_ frame: Frame) {
        guard settings.visitors, !visitors.isEmpty else { return }
        var pictures: [Sprite] = [], birds: [Shape] = []
        let far = tint * 0.75 + world.haze * 0.25
        for visitor in visitors where !layout.isHidden(visitor.position.x, margin: 60 * unit) {
            if let balloon = visitor.balloon {
                let y = visitor.position.y + sin(time * 0.3 + visitor.scale * 40) * 1.5 * unit
                var picture = Sprite(center: SIMD2(visitor.position.x, y), halfSize: SIMD2(24, 32) * visitor.scale * unit, frame: balloon)
                picture.tint = SIMD4(far.x, far.y, far.z, 1)
                pictures.append(picture)
                continue
            }
            // A loose V of birds.
            let ink = world.ambient * 0.35 * world.exposure
            for i in 0..<9 {
                let rank = Float((i + 1) / 2), side: Float = i % 2 == 0 ? 1 : -1
                let at = visitor.position + SIMD2(-rank * 6.5 + sin(time * 0.7 + Float(i)) * 1.2, side * rank * 1.7 + cos(time * 0.9 + Float(i) * 2) * 0.7) * unit
                let flap = sin(time * 7 + Float(i) * 1.3) * 1.3 * unit, wing = 2 * visitor.scale * unit
                for tip in [-wing, wing] { birds.append(.line(at, at + SIMD2(tip, -flap), width: 0.75 * unit, SIMD4(ink.x, ink.y, ink.z, 1))) }
            }
        }
        frame.sprites(balloons, pictures)
        frame.shapes(birds)
    }

    private func drawStations(_ frame: Frame) {
        for place in route.places where place.kind == .station {
            let edges = screen(place)
            guard edges.x < layout.width, edges.y > 0 else { continue }
            let half = TrainStation.size / 2 * unit, center = SIMD2((edges.x + edges.y) / 2, 69 * unit - half.y)
            var wall = Sprite(center: center, halfSize: half, frame: 0), lamps = wall
            wall.tint = tint
            lamps.frame = 1
            lamps.tint = settings.windowColor.light(world.night)
            frame.sprites(station, [wall, lamps])
            guard world.night > 0.1 else { continue }
            var glow: [Shape] = []
            for left in [28, 292] as [Float] {
                for i in 0..<6 {
                    let x = edges.x + (left + 17.5 + Float(i) * 21) * unit
                    glow.append(.glow(x, 47.5 * unit, 12 * unit, settings.windowColor.light(0.3 * world.night)))
                }
            }
            frame.shapes(glow)
        }
    }

    private func drawTrain(_ frame: Frame) {
        let half = TrainVehicles.size / 2 * unit, sway = Float(settings.sway), tint = tint, rail = 69 * unit
        var bodies: [Sprite] = [], discs: [Sprite] = [], shadows: [Shape] = [], light: [Shape] = [], rods: [Shape] = []
        bodies.reserveCapacity(wagons.count * 2)
        discs.reserveCapacity(wagons.count * 4)
        shadows.reserveCapacity(wagons.count)
        light.reserveCapacity(wagons.count + 8)
        let turned = Float(distance.truncatingRemainder(dividingBy: 40_000))
        let glow = settings.windowColor.light(0.2 * world.night)
        for wagon in wagons {
            let x = front - wagon.place * unit, reach = wagon.vehicle.length / 2 * unit
            guard x + reach > 0, x - reach < layout.width, !layout.isHidden(x, margin: reach) else { continue }
            let rock = sin(time * 2.6 + wagon.phase) * sway, bob = (0.22 * rock + 0.16 * sin(time * 7.1 + wagon.phase * 2) * sway) * unit
            var body = Sprite(center: SIMD2(x, rail + 2 * unit - half.y + bob), halfSize: half, rotation: rock * 0.0022, frame: wagon.picture)
            body.tint = tint
            bodies.append(body)
            body.frame += 1
            body.tint = settings.windowColor.light(isInTunnel(x) ? 1 : 0.12 + 0.88 * world.night)
            bodies.append(body)

            var shadow = Shape.glow(x, rail + 1 * unit, 4 * unit, SIMD4(0, 0, 0, 0.6))
            shadow.halfSize = SIMD2(reach - 2 * unit, 0.8 * unit)
            shadows.append(shadow)
            for wheel in wagon.wheels {
                let r = wheel.radius * unit
                var disc = Sprite(center: SIMD2(x - reach + wheel.x * unit, rail - r), halfSize: SIMD2(r, r) * 1.09, rotation: turned / wheel.radius, frame: wheel.radius > 4 ? 0 : 1)
                disc.tint = tint
                discs.append(disc)
            }
            if wagon.vehicle == .steamEngine { addRods(&rods, rear: x - reach, turned: turned) }
            if wagon.hasPassengers, world.night > 0.05 {
                // Light from the windows falls on the track bed.
                var pool = Shape.glow(x, rail + 4.5 * unit, 5 * unit, glow)
                pool.halfSize = SIMD2(reach - 6 * unit, 0.6 * unit)
                light.append(pool)
            }
        }
        frame.shapes(shadows)
        frame.sprites(vehicles, bodies)
        frame.sprites(wheels, discs)
        addHeadlights(&light)
        frame.shapes(rods + light)
    }

    /// Side rods of the steam engine, driven by the piston.
    private func addRods(_ rods: inout [Shape], rear: Float, turned: Float) {
        let axle = 69 - 5.8 as Float, angle = turned / 5.8, crank = SIMD2(cos(angle), sin(angle)) * 2.7
        let steel = SIMD4(tint.x * 0.86, tint.y * 0.86, tint.z * 0.9, 1), dark = SIMD4(tint.x * 0.4, tint.y * 0.4, tint.z * 0.44, 1)
        func at(_ x: Float, _ y: Float) -> SIMD2<Float> { SIMD2(rear + x * unit, y * unit) }
        let pins = [15, 27.5, 40].map { at($0 + crank.x, axle + crank.y) }
        let piston = at(47.5 + crank.x * 0.9 - 1.5, 62.7)
        rods.append(.line(at(44, 62.7), at(48.5, 62.7), width: 0.9 * unit, steel))
        rods.append(.line(pins[1], piston, width: 1.3 * unit, dark))
        rods.append(.line(pins[1], piston, width: 0.7 * unit, steel))
        rods.append(.line(pins[0], pins[2], width: 1.7 * unit, dark))
        rods.append(.line(pins[0], pins[2], width: 1 * unit, steel))
        for pin in pins { rods.append(.disc(pin.x, pin.y, 1.1 * unit, steel)) }
    }

    private func addHeadlights(_ light: inout [Shape]) {
        let need = max(world.night, isInTunnel(front) ? 1 : 0.12), blink: Float = settings.kind != .steam && toot < 0.8 && Int(toot * 8) % 2 == 0 ? 1.8 : 1
        let white = SIMD4<Float>(1, 0.94, 0.78, 0) * need * blink
        let (back, y): (Float, Float) = switch settings.kind {
        case .steam: (4, 42.6)
        case .express: (6.4, 59.8)
        case .sleeper: (1, 58)
        case .freight: (3.6, 51)
        }
        let x = front - back * unit
        light.append(.glow(x, y * unit, 9 * unit, white * 0.8))
        var beam = Shape.glow(x + 46 * unit, (y + 6) * unit, 13 * unit, white * 0.16)
        beam.halfSize = SIMD2(34 * unit, 0.5 * unit)
        beam.radius = 0.5 * unit
        beam.rotation = 0.12
        light.append(beam)
        var spot = Shape.glow(x + 52 * unit, 70.5 * unit, 9 * unit, white * 0.22)
        spot.halfSize = SIMD2(26 * unit, 0.4 * unit)
        spot.radius = 0.4 * unit
        light.append(spot)
        if settings.kind == .steam, world.night > 0.1 {
            // The fire door glows in the cab.
            light.append(.glow(front - 57 * unit, 55 * unit, 9 * unit, SIMD4(1, 0.42, 0.12, 0) * (0.35 + 0.12 * sin(time * 11) * sin(time * 7.3)) * world.night))
        }
        guard let last = wagons.last else { return }
        let tail = front - (last.place + last.vehicle.length / 2) * unit
        light.append(.glow(tail + unit, 58 * unit, 5 * unit, SIMD4(1, 0.12, 0.07, 0) * (0.25 + 0.6 * need)))
    }

    private func drawSteam(_ frame: Frame) {
        guard !steam.puffs.isEmpty else { return }
        let isSmoke = settings.kind == .freight
        let base = simd_min((world.ambient * 1.15 + world.key * 0.62) * world.exposure + (isSmoke ? 0 : 0.04) + world.lift * 0.3, .one) * (isSmoke ? 0.55 : 1)
        var pictures: [Sprite] = []
        pictures.reserveCapacity(steam.puffs.count)
        for puff in steam.puffs where !layout.isHidden(puff.position.x, margin: puff.size) {
            let t = puff.age / puff.life, alpha = puff.alpha * min(1, puff.age * 12) * pow(1 - t, 1.3)
            var picture = Sprite(center: puff.position, halfSize: SIMD2(puff.size, puff.size * 0.86) * 1.5, rotation: puff.angle, frame: puff.look)
            // Fresh steam above the fire is warm at night.
            let warm = world.night * max(0, 1 - puff.age * 2.4) * 0.5
            picture.tint = SIMD4(min(1, base.x + warm), min(1, base.y + warm * 0.5), base.z + warm * 0.12, 1) * alpha
            pictures.append(picture)
        }
        frame.sprites(puffs, pictures)
    }
}
