import simd

/// Designs a skyline: three rows of buildings with everything that stands on and in front of them.
/// Measures are "units", 1/78 of the height of the bar, so a small card shows the same city.
struct CityArchitect {
    typealias Color = SIMD3<Float>
    typealias Point = SIMD2<Float>

    struct Sign {
        var center: Point
        /// Hangs from a wall and is taller than wide.
        var isTall: Bool
    }

    /// Design height of the bar in units.
    static let streetTop: Float = 66

    let unit: Float
    let width: Int, height: Int
    let far: CityCanvas, middle: CityCanvas, near: CityCanvas
    private(set) var lamps: [Point] = []
    private(set) var beacons: [Point] = []
    private(set) var signs: [Sign] = []
    private(set) var crossings: [Float] = []
    /// Left and right bank; empty when there is no river.
    private(set) var river: SIMD2<Float> = .zero

    private var random: Random
    private let heights: Float
    private let seed: UInt32

    private static let walls: [Color] = [
        [0.50, 0.27, 0.20], [0.42, 0.24, 0.19], [0.62, 0.50, 0.38], [0.55, 0.53, 0.50], [0.36, 0.38, 0.42],
        [0.66, 0.60, 0.50], [0.30, 0.33, 0.40], [0.46, 0.34, 0.28], [0.40, 0.45, 0.50], [0.58, 0.42, 0.30],
    ]
    private static let glass: [Color] = [[0.20, 0.30, 0.42], [0.16, 0.26, 0.32], [0.26, 0.30, 0.38], [0.14, 0.20, 0.32], [0.30, 0.36, 0.40]]

    init(width: Int, height: Int, heights: Float, plan: Int, hasRiver: Bool) {
        self.width = width
        self.height = height
        self.heights = heights
        unit = Float(height) / 78
        seed = UInt32(plan) &* 97
        random = Random(seed: UInt64(plan) &* 7919 &+ 5)
        far = CityCanvas(width: width, height: height)
        middle = CityCanvas(width: width, height: height)
        near = CityCanvas(width: width, height: height)
        let span = Float(width) / unit
        if hasRiver, span > 1_400 {
            let left = Float(width) * random.float(0.27...0.30)
            river = SIMD2(left, left + min(520 * unit, Float(width) * 0.14))
        }
        buildFar()
        buildMiddle()
        buildViaduct()
        if river.y > river.x { buildBridge() }
        buildNear()
        buildSidewalk()
    }

    // MARK: Rows

    /// How tall the city is around `x`: a few centers with quieter quarters in between.
    private func envelope(_ x: Float, _ row: UInt32) -> Float {
        let units = x / unit
        let quarter = 0.5 + 0.5 * Noise.fractal(units / 310, octaves: 2, seed: seed &+ row * 3)
        let center = exp(-pow((x / Float(width) - 0.67) * 6.5, 2)) * 0.35 + exp(-pow((x / Float(width) - 0.19) * 9, 2)) * 0.15
        return min(1.1, (0.25 + 0.75 * quarter + center) * (0.55 + 0.75 * heights))
    }

    private mutating func buildFar() {
        var x = -10 * unit
        while x < Float(width) {
            let w = random.float(9...26) * unit, h = (12 + 46 * envelope(x, 1) * random.float(0.55...1.1)) * unit
            let isTower = random.chance(0.2)
            block(far, x, w * (isTower ? 0.7 : 1), min(62 * unit, h * (isTower ? 1.2 : 1)), base: 66 * unit, detail: 0.5,
                  color: Color(0.40, 0.42, 0.48) * random.float(0.8...1.15))
            x += w * random.float(0.55...1.05)
        }
    }

    private mutating func buildMiddle() {
        var x = -14 * unit
        while x < Float(width) {
            let w = random.float(16...40) * unit
            defer { x += w * random.float(0.85...1.25) + (random.chance(0.12) ? 18 * unit : 0) }
            if x + w > river.x - 8 * unit, x < river.y + 8 * unit { continue }
            let h = min(58, 14 + 38 * envelope(x, 2) * random.float(0.5...1.15)) * unit
            let color = random.chance(0.4) ? pick(Self.glass) : pick(Self.walls)
            block(middle, x, w, h, base: 66 * unit, detail: 0.78, color: color * random.float(0.75...1))
            if random.chance(0.06) { crane(x + w * 0.5, top: 66 * unit - min(60 * unit, h + 14 * unit)) }
        }
    }

    private mutating func buildNear() {
        var x = -random.float(4...30) * unit
        while x < Float(width) {
            let w = random.float(24...62) * unit
            if x + w > river.x - 14 * unit, x < river.y + 14 * unit {
                x = max(x + 10 * unit, river.y + 14 * unit)
                continue
            }
            let level = envelope(x + w / 2, 3)
            let h = (9 + 34 * pow(level, 1.3) * random.float(0.25...1.35)) * unit
            if random.chance(0.09) {
                park(x, w)
            } else {
                let color = random.chance(level > 0.75 ? 0.5 : 0.25) ? pick(Self.glass) : pick(Self.walls)
                block(near, x, w, min(50 * unit, h), base: 63 * unit, detail: 1, color: color)
            }
            x += w
            if random.chance(0.16) {
                // A cross street, where cars stop for the lights.
                if x > 40 * unit, x < Float(width) - 40 * unit, crossings.last.map({ x - $0 > 330 * unit }) ?? true { crossings.append(x + 8 * unit) }
                x += 16 * unit
            }
        }
    }

    private mutating func pick(_ colors: [Color]) -> Color { colors[random.int(0..<colors.count)] }
    private func px(_ units: Float) -> Int { max(1, Int((units * unit).rounded())) }

    // MARK: Buildings

    /// `detail` is 1 in front and smaller farther away.
    private mutating func block(_ canvas: CityCanvas, _ left: Float, _ width: Float, _ tall: Float, base: Float, detail: Float, color: Color) {
        let x = Int(left), w = max(3, Int(width)), bottom = Int(base), top = bottom - max(3, Int(tall))
        let isNear = detail == 1, h = bottom - top, u = unit * detail
        let isTall = Float(h) > 1.15 * Float(w)
        let kind = random.float()
        let id = UInt32(random.int(1..<60_000)), tone = random.float(0...0.62)
        let ground = isNear ? px(8) : 0

        if isTall && kind < 0.26 {
            // Setbacks and a spire.
            let steps = 3
            for step in (0..<steps).reversed() {
                let inset = Int(Float(w) * 0.13 * Float(step)), y = bottom - h * (step + 2) / (steps + 1)
                wall(canvas, x + inset, y, w - 2 * inset, bottom - y, color)
                canvas.fill(x + inset, y, w - 2 * inset, 1, color * 1.35)
                grid(canvas, x + inset, y + px(2 * detail), w - 2 * inset, (step == 0 ? bottom - ground : bottom - h * (step + 1) / (steps + 1)) - y - px(2 * detail), detail, id: id, tone: tone, pitch: 4.4)
            }
            let middle = Float(x) + Float(w) / 2, tip = Float(top) - Float(w) * 0.25
            canvas.roof(middle, Float(top) - Float(w) * 0.12, 0.8, Float(top) + 1, Float(w) * 0.2, color * 1.1)
            canvas.line(Point(middle, max(3 * unit, tip - 5 * u)), Point(middle, Float(top)), max(1, u), color * 0.7)
            beacons.append(Point(middle, max(3 * unit, tip - 5 * u)))
        } else if isTall && kind < 0.5 {
            // Curtain wall: ribbons of glass between thin piers.
            wall(canvas, x, top, w, h, color)
            grid(canvas, x, top + px(3 * detail), w, h - ground - px(3 * detail), detail, id: id, tone: 0.55 + tone * 0.6, pitch: 3, ribbons: true)
            for pier in stride(from: x, to: x + w, by: px(9 * detail)) { canvas.shade(pier, top, 1, h - ground, 1.3) }
            canvas.fill(x, top, w, px(1.5 * detail), color * 0.6)
            if random.chance(0.45) {
                canvas.pane(x + 1, top + 1, w - 2, 1, id: id, tone: random.float(), .always)
            } else if random.chance(0.5) {
                let mast = Float(x) + Float(w) * random.float(0.3...0.7), tip = max(3 * unit, Float(top) - 9 * u)
                canvas.line(Point(mast, tip), Point(mast, Float(top)), max(1, u), color * 0.6)
                beacons.append(Point(mast, tip))
            }
        } else if isTall && kind < 0.62 {
            // A slanted top.
            let slope = Float(w) * 0.32 * (random.chance(0.5) ? 1 : -1), center = Float(x) + Float(w) / 2
            wall(canvas, x, top, w, h, color)
            canvas.shape(Float(x), Float(top) - abs(slope) / 2, Float(x + w), Float(top) + 1, color * 1.12) { p in
                max(abs(p.x - center) - Float(w) / 2, Float(top) - abs(slope) / 2 - p.y + (p.x - center) / Float(w) * slope + 0, p.y - Float(top) - 1)
            }
            grid(canvas, x, top + px(2 * detail), w, h - ground - px(2 * detail), detail, id: id, tone: tone, pitch: 3.6, ribbons: random.chance(0.5))
        } else if isTall && kind < 0.72 {
            // Pyramid roof, lit from below at night.
            wall(canvas, x, top, w, h, color)
            canvas.roof(Float(x) + Float(w) / 2, Float(top) - Float(w) * 0.5, 0.6, Float(top), Float(w) / 2, Color(0.24, 0.42, 0.36))
            canvas.pane(x, top, w, 1, id: id, tone: 0.1, .always)
            grid(canvas, x, top + px(3 * detail), w, h - ground - px(3 * detail), detail, id: id, tone: tone, pitch: 4.2)
        } else {
            // Houses and flats: cornice, regular windows, things on the roof.
            wall(canvas, x, top, w, h, color)
            canvas.fill(x - (isNear ? 1 : 0), top, w + (isNear ? 2 : 0), px(1.4 * detail), color * 1.3)
            canvas.shade(x, top + px(1.4 * detail), w, 1, 0.55)
            let hasBalconies = kind > 0.88
            grid(canvas, x, top + px(3 * detail), w, h - ground - px(3 * detail), detail, id: id, tone: tone, pitch: hasBalconies ? 6 : 4.8, balconies: hasBalconies)
            roofGarden(canvas, x, top, w, detail, color)
        }
        guard isNear else { return }
        shops(canvas, x, bottom - ground, w, ground, color, id: id)
        decorate(x, top, w, h, color)
    }

    /// A wall with a lit corner, a shaded side and a little weathering.
    private mutating func wall(_ canvas: CityCanvas, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Color) {
        canvas.fill(x, y, w, h, color)
        let side = w / 5
        canvas.shade(x + w - side, y, side, h, 0.66)
        canvas.shade(x, y, 1, h, 1.25)
        for column in stride(from: x + 1, to: x + w - side, by: 1) where random.chance(0.22) { canvas.shade(column, y, 1, h, random.float(0.88...1.08)) }
    }

    private mutating func grid(_ canvas: CityCanvas, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ detail: Float, id: UInt32, tone: Float,
                               pitch: Float, ribbons: Bool = false, balconies: Bool = false) {
        let isFar = detail < 0.6
        let paneWidth = isFar ? 1 : px((ribbons ? pitch - 0.7 : 2.1) * detail), paneHeight = isFar ? 1 : px((ribbons ? 2.2 : 2.9) * detail)
        let stepX = max(paneWidth + 1, px(pitch * detail)), stepY = max(paneHeight + 1, px((ribbons ? 4.2 : 5.6) * detail))
        let columns = (w - 2) / stepX
        guard columns > 0, h > paneHeight else { return }
        let start = x + (w - columns * stepX + stepX - paneWidth) / 2
        var row = 0
        for top in stride(from: y, through: y + h - paneHeight, by: stepY) {
            var shared = id &+ UInt32(row) &* 131, left = 0
            for column in 0..<columns {
                // Offices switch several windows at a time, homes one by one.
                if left == 0 {
                    shared = shared &* 1_103_515_245 &+ 12_345
                    left = ribbons ? random.int(2..<7) : 1
                }
                left -= 1
                let mood = min(0.99, max(0, tone + random.float(-0.18...0.18) + (random.chance(0.05) ? 0.6 : 0)))
                canvas.pane(start + column * stepX, top, paneWidth, paneHeight, id: shared >> 7 & 0xFFFF, tone: mood, glass: ribbons ? [0.17, 0.24, 0.33] : [0.11, 0.14, 0.19])
                if balconies { canvas.fill(start + column * stepX - 1, top + paneHeight, paneWidth + 2, 1, [0.55, 0.55, 0.56]) }
                else if !isFar, !ribbons, detail == 1 { canvas.shade(start + column * stepX - 1, top + paneHeight, paneWidth + 2, 1, 1.35) }
            }
            row += 1
        }
    }

    private mutating func roofGarden(_ canvas: CityCanvas, _ x: Int, _ top: Int, _ w: Int, _ detail: Float, _ color: Color) {
        let u = unit * detail, y = Float(top)
        for _ in 0..<(w > px(26) ? 2 : 1) {
            let at = Float(x) + Float(w) * random.float(0.18...0.82)
            switch random.int(0..<6) {
            case 0:
                // Water tank on legs.
                for leg in [-2.6, 0, 2.6] as [Float] { canvas.line(Point(at + leg * u, y - 4 * u), Point(at + leg * u * 1.15, y), max(0.8, 0.7 * u), [0.2, 0.16, 0.14]) }
                canvas.fill(Int(at - 3 * u), Int(y - 9 * u), px(6.4 * detail), px(5.4 * detail), [0.45, 0.30, 0.20])
                canvas.shade(Int(at + 1 * u), Int(y - 9 * u), px(2.4 * detail), px(5.4 * detail), 0.65)
                canvas.roof(at + 0.2 * u, y - 12 * u, 0.3, y - 9 * u, 3.8 * u, [0.28, 0.20, 0.16])
            case 1:
                canvas.fill(Int(at - 4 * u), Int(y - 4 * u), px(8 * detail), px(4 * detail), color * 0.8)
                canvas.pane(Int(at - 1 * u), Int(y - 3 * u), px(2 * detail), px(2 * detail), id: UInt32(random.int(1..<60_000)), tone: 0.2)
            case 2:
                // Aerials.
                for i in 0..<2 {
                    let mast = at + Float(i) * 3 * u, tip = y - random.float(5...10) * u
                    canvas.line(Point(mast, tip), Point(mast, y), max(0.8, 0.6 * u), [0.22, 0.23, 0.26])
                    canvas.line(Point(mast - 1.8 * u, tip + 2 * u), Point(mast + 1.8 * u, tip + 2 * u), max(0.7, 0.5 * u), [0.22, 0.23, 0.26])
                }
            case 3:
                // Vents.
                for i in 0..<3 { canvas.fill(Int(at + Float(i * 4) * u), Int(y - 2.4 * u), px(2.6 * detail), px(2.4 * detail), [0.44, 0.46, 0.48]) }
            case 4:
                // A roof garden with a string of bulbs.
                for i in 0..<4 { canvas.disc(at + Float(i) * 2.8 * u, y - 1.4 * u, 1.9 * u, 1.7 * u, Color(0.16, 0.30, 0.15) * random.float(0.8...1.3)) }
                for i in 0..<5 { canvas.pane(Int(at + Float(i) * 2.6 * u - 2 * u), Int(y - (5.2 - abs(Float(i) - 2) * -0.5) * u), 1, 1, id: UInt32(i), tone: 0.1, .bulb, glass: [0.3, 0.3, 0.3]) }
            default:
                canvas.fill(Int(at - 1.5 * u), Int(y - 5 * u), px(3 * detail), px(5 * detail), color * 0.7)
                canvas.fill(Int(at - 2 * u), Int(y - 5 * u), px(4 * detail), 1, color * 1.1)
            }
        }
    }

    /// Shop windows, awnings and doors at street level.
    private mutating func shops(_ canvas: CityCanvas, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Color, id: UInt32) {
        canvas.fill(x, y, w, h, color * 0.45)
        canvas.fill(x, y, w, 1, color * 1.15)
        var at = x + px(2)
        var count: UInt32 = 0
        while at + px(7) < x + w {
            let room = x + w - px(2) - at, shop = min(room, px(random.float(9...19)))
            count += 1
            let tone = random.float()
            if random.chance(0.82) {
                canvas.pane(at, y + px(2.4), shop, h - px(3.2), id: id &+ count &* 991, tone: tone, .shop, glass: [0.14, 0.16, 0.19])
                for mullion in stride(from: at + px(4), to: at + shop, by: px(5)) { canvas.fill(mullion, y + px(2.4), 1, h - px(3.2), [0.08, 0.08, 0.1]) }
                if random.chance(0.6) {
                    let stripes: [Color] = [[0.55, 0.14, 0.13], [0.13, 0.34, 0.27], [0.15, 0.24, 0.46], [0.60, 0.40, 0.12], [0.36, 0.15, 0.36]]
                    let cloth = pick(stripes)
                    for stripe in 0..<shop { canvas.fill(at + stripe, y + px(1), 1, px(2), stripe / px(1.6) % 2 == 0 ? cloth : [0.68, 0.65, 0.60]) }
                }
            } else {
                canvas.fill(at, y + px(2), shop, h - px(2), color * 0.32)
                canvas.pane(at + shop / 2, y + px(3), px(2), 1, id: 7, tone: 0.1, .always)
            }
            at += shop + px(2)
        }
    }

    /// Neon signs, light walls and fire escapes on the front row.
    private mutating func decorate(_ x: Int, _ top: Int, _ w: Int, _ h: Int, _ color: Color) {
        let isRoomy = h > px(20)
        if isRoomy, w > px(30), random.chance(0.2) {
            // Light wall.
            let wide = Int(Float(w) * random.float(0.34...0.55)), tall = min(h - px(14), px(random.float(11...20)))
            let left = x + random.int(2..<max(3, w - wide - px(4))), y = top + px(4)
            near.fill(left - 1, y - 1, wide + 2, tall + 2, [0.07, 0.07, 0.09])
            near.pane(left, y, wide, tall, id: UInt32(random.int(1..<60_000)), tone: random.float(), .screen, glass: [0.06, 0.06, 0.08])
        } else if isRoomy, random.chance(0.42) {
            signs.append(Sign(center: Point(Float(x) + Float(w) * (random.chance(0.5) ? 0.12 : 0.86), Float(top) + min(Float(h) * 0.42, 20 * unit)), isTall: true))
        } else if random.chance(0.26) {
            signs.append(Sign(center: Point(Float(x) + Float(w) * random.float(0.3...0.7), Float(top) - 5.5 * unit), isTall: false))
            for post in [-4, 4] as [Float] { near.line(Point(signs.last!.center.x + post * unit, Float(top) - 3 * unit), Point(signs.last!.center.x + post * unit, Float(top)), max(0.8, 0.7 * unit), [0.14, 0.14, 0.17]) }
        } else if isRoomy, random.chance(0.4) {
            // Fire escape: landings joined by ladders.
            let left = x + w / 5, wide = px(9)
            for (i, y) in stride(from: top + px(8), to: top + h - px(9), by: px(5.6)).enumerated() {
                near.fill(left, y, wide, 1, [0.10, 0.09, 0.10])
                let flip = i % 2 == 0
                near.line(Point(Float(left + (flip ? 1 : wide - 1)), Float(y)), Point(Float(left + (flip ? wide - 1 : 1)), Float(y) + 5.6 * unit), max(0.8, 0.6 * unit), [0.10, 0.09, 0.10])
            }
        }
    }

    // MARK: Structures

    private mutating func crane(_ x: Float, top: Float) {
        let steel: Color = [0.72, 0.50, 0.14], u = unit, side: Float = random.chance(0.5) ? 1 : -1
        middle.line(Point(x - 0.9 * u, top), Point(x - 0.9 * u, 60 * u), 0.8 * u, steel)
        middle.line(Point(x + 0.9 * u, top), Point(x + 0.9 * u, 60 * u), 0.8 * u, steel * 0.8)
        for y in stride(from: top, to: 60 * u, by: 2.4 * u) { middle.line(Point(x - 0.9 * u, y), Point(x + 0.9 * u, y + 2.4 * u), 0.6 * u, steel * 0.7) }
        let reach = 34 * u * side
        middle.line(Point(x - reach * 0.35, top), Point(x + reach, top), 0.9 * u, steel)
        middle.line(Point(x, top - 4 * u), Point(x + reach * 0.95, top - 0.6 * u), 0.6 * u, steel * 0.8)
        middle.line(Point(x, top - 4 * u), Point(x - reach * 0.33, top - 0.4 * u), 0.6 * u, steel * 0.8)
        middle.line(Point(x, top - 4.4 * u), Point(x, top), 0.9 * u, steel)
        middle.fill(Int(x - reach * 0.35 - 2 * u), Int(top), px(4), px(3), [0.4, 0.4, 0.42])
        let hook = x + reach * 0.66
        middle.line(Point(hook, top), Point(hook, top + 11 * u), 0.6 * u, [0.3, 0.3, 0.33])
        middle.fill(Int(hook - 2.5 * u), Int(top + 11 * u), px(5), px(2), steel * 0.6)
        beacons.append(Point(x, top - 5 * u))
        beacons.append(Point(x + reach, top - u))
    }

    /// Steel viaduct of the elevated railway, between the middle and the front row.
    private mutating func buildViaduct() {
        let steel: Color = [0.24, 0.27, 0.31], u = unit
        for x in stride(from: 12 * u, to: Float(width), by: 46 * u) where x < river.x || x > river.y || river.y == 0 {
            middle.fill(Int(x), Int(54 * u), px(2), px(12), steel)
            middle.shade(Int(x), Int(54 * u), 1, px(12), 1.4)
            middle.line(Point(x - 5 * u, 54.5 * u), Point(x + u, 59 * u), 0.9 * u, steel)
            middle.line(Point(x + 7 * u, 54.5 * u), Point(x + u, 59 * u), 0.9 * u, steel)
        }
        middle.fill(0, Int(51.6 * u), width, px(3), steel)
        middle.fill(0, Int(51.6 * u), width, 1, steel * 1.7)
        for x in stride(from: 0, to: width, by: px(5)) { middle.fill(x, Int(52.6 * u) + 1, 1, px(1.6), steel * 0.6) }
    }

    private mutating func buildBridge() {
        let u = unit, left = river.x - 30 * u, right = river.y + 30 * u, span = right - left
        let steel: Color = [0.80, 0.34, 0.26], deck = 52 * u, top = 15 * u
        let towers = [left + span * 0.23, left + span * 0.77]
        // Height of the main cable.
        func cable(_ x: Float) -> Float {
            if x < towers[0] { return deck - (deck - top) * pow((x - left) / (towers[0] - left), 1.5) }
            if x > towers[1] { return deck - (deck - top) * pow((right - x) / (right - towers[1]), 1.5) }
            let t = (x - towers[0]) / (towers[1] - towers[0]) * 2 - 1
            return deck - 5 * u - (deck - 5 * u - top) * t * t
        }
        for (i, x) in stride(from: left, to: right, by: 7 * u).enumerated() {
            let y = cable(x)
            middle.line(Point(x, y), Point(x, deck), max(0.7, 0.45 * u), steel * 0.75)
            middle.line(Point(x, y), Point(min(right, x + 7 * u), cable(min(right, x + 7 * u))), 1.3 * u, steel)
            middle.pane(Int(x), Int(y) - 1, px(1.4), px(1.4), id: UInt32(i), tone: 0.12, .bulb, glass: [0.6, 0.6, 0.6])
        }
        for tower in towers {
            for leg in [-3.4, 3.4] as [Float] {
                middle.fill(Int(tower + leg * u - u), Int(top - 2 * u), px(2.4), px(50), steel)
                middle.shade(Int(tower + leg * u - u), Int(top - 2 * u), 1, px(50), 1.35)
            }
            for y in [top, top + 12 * u, top + 24 * u] { middle.fill(Int(tower - 3 * u), Int(y), px(7), px(1.8), steel * 0.9) }
            middle.fill(Int(tower - 7 * u), Int(62 * u), px(14), px(4), [0.36, 0.36, 0.38])
            beacons.append(Point(tower, top - 3 * u))
        }
        middle.fill(Int(left), Int(deck), Int(span), px(2.6), steel * 0.8)
        middle.fill(Int(left), Int(deck), Int(span), 1, steel * 1.5)
    }

    private mutating func park(_ x: Float, _ w: Float) {
        near.fill(Int(x), Int(61 * unit), Int(w), px(3), [0.15, 0.25, 0.13])
        for at in stride(from: x + 5 * unit, to: x + w - 3 * unit, by: 9 * unit) { tree(at + random.float(-2...2) * unit, random.float(11...19)) }
    }

    private mutating func tree(_ x: Float, _ tall: Float) {
        let u = unit, base = 64 * u, top = base - tall * u, tone = random.float(0.75...1.2)
        near.line(Point(x, base), Point(x, top + tall * 0.4 * u), max(1, 1.1 * u), [0.19, 0.13, 0.10])
        for _ in 0..<9 {
            let a = random.float(0...6.28), r = random.float(0...1)
            let leaf = Point(x + cos(a) * r * tall * 0.27 * u, top + tall * 0.34 * u + sin(a) * r * tall * 0.27 * u)
            // Leaves are lighter on top, where the sky reaches them.
            let light = 0.75 + 0.5 * (top + tall * 0.6 * u - leaf.y) / (tall * 0.6 * u)
            near.disc(leaf.x, leaf.y, 2.3 * u, 1.9 * u, Color(0.17, 0.29, 0.13) * tone * light)
        }
    }

    private mutating func buildSidewalk() {
        let u = unit, top = Int(63 * u), bottom = Int(Self.streetTop * u)
        near.fill(0, top, width, max(1, bottom - top), [0.42, 0.42, 0.43])
        near.fill(0, bottom - 1, width, 1, [0.62, 0.62, 0.62])
        for x in stride(from: 0, to: width, by: px(6)) { near.shade(x, top, 1, bottom - top, 0.75) }
        if river.y > river.x {
            // Railing along the water.
            near.fill(Int(river.x), Int(58.6 * u), Int(river.y - river.x), 1, [0.30, 0.32, 0.35])
            near.fill(Int(river.x), Int(60.6 * u), Int(river.y - river.x), 1, [0.22, 0.24, 0.27])
            for x in stride(from: Int(river.x), to: Int(river.y), by: px(5)) { near.fill(x, Int(58.6 * u), 1, px(4.6), [0.26, 0.28, 0.31]) }
        }
        var x = random.float(14...40) * u
        while x < Float(width) {
            let isRiver = x > river.x && x < river.y
            // Lamp with a curved neck.
            let iron: Color = [0.13, 0.14, 0.16]
            near.line(Point(x, 65 * u), Point(x, 49.5 * u), max(1, 0.9 * u), iron)
            near.line(Point(x, 49.5 * u), Point(x + 4 * u, 48 * u), max(1, 0.8 * u), iron)
            near.pane(Int(x + 3 * u), Int(48.4 * u), px(2.4), px(1), id: 3, tone: 0, .always, glass: [0.5, 0.5, 0.48])
            lamps.append(Point(x + 4 * u, 49 * u))
            if random.chance(0.55), !isRiver { tree(x + random.float(16...30) * u, random.float(9...13)) }
            if random.chance(0.12), !isRiver { busStop(x + 34 * u) }
            x += random.float(52...86) * u
        }
        for x in crossings {
            near.line(Point(x - 9 * u, 65 * u), Point(x - 9 * u, 53 * u), max(1, 0.8 * u), [0.12, 0.13, 0.15])
            near.fill(Int(x - 10 * u), Int(50.5 * u), px(2.6), px(5), [0.08, 0.08, 0.09])
        }
    }

    private mutating func busStop(_ x: Float) {
        let u = unit
        near.fill(Int(x), Int(56 * u), px(15), 1, [0.35, 0.38, 0.42])
        near.fill(Int(x), Int(56 * u), 1, px(8), [0.28, 0.30, 0.33])
        near.fill(Int(x + 15 * u), Int(56 * u), 1, px(8), [0.28, 0.30, 0.33])
        near.pane(Int(x + 11 * u), Int(57.5 * u), px(3), px(5), id: 77, tone: 0.8, .shop, glass: [0.3, 0.32, 0.36])
        near.fill(Int(x + 3 * u), Int(61.5 * u), px(6), 1, [0.40, 0.27, 0.17])
    }
}
