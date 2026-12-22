import AppKit

/// Engines and wagons, seen from the side and driving to the right. Measures are units.
@MainActor
enum TrainVehicles {
    enum Vehicle: Int, CaseIterable, Sendable {
        case steamEngine, tender, coach, diner, expressHead, expressCar, expressTail, electricEngine, sleepingCar
        case dieselEngine, boxcar, tanker, hopper, containers, timber, caboose

        var length: Float {
            switch self {
            case .steamEngine: 64
            case .tender: 31
            case .coach, .diner, .sleepingCar: 88
            case .expressHead, .expressTail: 104
            case .expressCar: 98
            case .electricEngine: 66
            case .dieselEngine: 72
            case .boxcar, .tanker, .hopper: 58
            case .containers, .timber: 72
            case .caboose: 42
            }
        }

        /// Turning wheels: distance from the rear end, and radius.
        var wheels: [(x: Float, radius: Float)] {
            switch self {
            case .steamEngine: [(15, 5.8), (27.5, 5.8), (40, 5.8), (50, 2.9), (57, 2.9)]
            case .expressHead, .expressCar, .expressTail: []
            case .tender: [(5, 2.9), (12, 2.9), (19, 2.9), (26, 2.9)]
            default: [(9, 2.9), (17, 2.9), (length - 17, 2.9), (length - 9, 2.9)]
            }
        }

        var hasPassengers: Bool { [.coach, .diner, .expressHead, .expressCar, .expressTail, .sleepingCar, .caboose].contains(self) }
    }

    /// Units covered by a picture. The rails are two units above its lower edge.
    static let size = SIMD2<Float>(112, 40)
    /// Looks of one vehicle: other passengers, other loads.
    static let looks = 2

    static func sheet(_ vehicles: [Vehicle], paint: RGBA, stripe: RGBA) -> SpriteSheet {
        SpriteSheet(count: vehicles.count * looks * 2, width: 224, height: 80) { context, i in
            let vehicle = vehicles[i / (looks * 2)]
            context.scaleBy(x: 2, y: 2)
            context.translateBy(x: CGFloat(size.x - vehicle.length) / 2, y: 0)
            var artist = Artist(pen: TrainPen(context: context, isLights: i % 2 == 1), paint: paint, stripe: stripe, length: Double(vehicle.length), look: i / 2 % looks)
            artist.draw(vehicle)
        }
    }

    static func wheels() -> SpriteSheet {
        // A spoked driving wheel with its counterweight, and a small disc wheel.
        SpriteSheet(count: 2, width: 48, height: 48) { context, i in
            context.translateBy(x: 24, y: 24)
            context.setStrokeColor(RGBA(0.62, 0.62, 0.64).cgColor)
            context.setLineWidth(2)
            context.strokeEllipse(in: CGRect(x: -21, y: -21, width: 42, height: 42))
            context.setStrokeColor((i == 0 ? RGBA(0.52, 0.13, 0.12) : RGBA(0.16, 0.16, 0.18)).cgColor)
            context.setLineWidth(4)
            context.strokeEllipse(in: CGRect(x: -18, y: -18, width: 36, height: 36))
            if i == 0 {
                context.setLineWidth(2.2)
                for spoke in 0..<12 {
                    let a = Double(spoke) * .pi / 6
                    context.strokeLineSegments(between: [.zero, CGPoint(x: cos(a) * 18, y: sin(a) * 18)])
                }
                context.setFillColor(RGBA(0.42, 0.10, 0.09).cgColor)
                context.addArc(center: .zero, radius: 18, startAngle: 2.3, endAngle: 3.98, clockwise: false)
                context.fillPath()
            } else {
                context.setFillColor(RGBA(0.24, 0.24, 0.27).cgColor)
                context.fillEllipse(in: CGRect(x: -16, y: -16, width: 32, height: 32))
                context.setFillColor(RGBA(0.38, 0.38, 0.41).cgColor)
                for hole in 0..<4 { context.fillEllipse(in: CGRect(x: cos(Double(hole) * .pi / 2) * 10 - 2.5, y: sin(Double(hole) * .pi / 2) * 10 - 2.5, width: 5, height: 5)) }
            }
            context.setFillColor(RGBA(0.70, 0.70, 0.72).cgColor)
            context.fillEllipse(in: CGRect(x: -4, y: -4, width: 8, height: 8))
        }
    }

    // MARK: Painting

    /// The rails are at y = 38.
    private struct Artist {
        let pen: TrainPen
        let paint: RGBA, stripe: RGBA
        let length: Double
        let look: Int
        let iron = RGBA(0.13, 0.13, 0.15), brass = RGBA(0.88, 0.68, 0.30)
        var random = Random(seed: 1)

        mutating func draw(_ vehicle: Vehicle) {
            random = Random(seed: UInt64(vehicle.rawValue * 10 + look + 3))
            switch vehicle {
            case .steamEngine: steamEngine()
            case .tender: tender()
            case .coach: coach(isDiner: false)
            case .diner: coach(isDiner: true)
            case .sleepingCar: sleepingCar()
            case .expressHead: express(nose: 1)
            case .expressTail: express(nose: -1)
            case .expressCar: express(nose: 0)
            case .electricEngine: electricEngine()
            case .dieselEngine: dieselEngine()
            case .boxcar: boxcar()
            case .tanker: tanker()
            case .hopper: hopper()
            case .containers: containers()
            case .timber: timber()
            case .caboose: caboose()
            }
        }

        // MARK: Shared parts

        func bogies(_ centers: [Double]) {
            for x in centers {
                pen.box(x - 8, 33.2, 16, 1.6, iron)
                pen.box(x - 2, 31.4, 4, 4, RGBA(0.20, 0.20, 0.22))
                for side in [-4.0, 4] { pen.box(x + side - 1.2, 34.2, 2.4, 1.8, RGBA(0.24, 0.24, 0.26)) }
            }
        }

        func frame(_ y: Double = 30.6) {
            pen.box(0, y, length, 1.8, iron)
            pen.box(-1.4, y + 0.3, 1.8, 1.2, RGBA(0.32, 0.32, 0.34))
            pen.box(length - 0.4, y + 0.3, 1.8, 1.2, RGBA(0.32, 0.32, 0.34))
        }

        /// A window; at night its room glows and shows who is inside.
        mutating func window(_ x: Double, _ y: Double, _ w: Double, _ h: Double, hasGuest: Bool? = nil, hasCurtain: Bool = false, frame: RGBA? = nil) {
            let warm = RGBA(1, 1, 1, Double(random.float(0.72...1)))
            if !pen.isLights {
                pen.box(x - 0.5, y - 0.5, w + 1, h + 1, frame ?? stripe.mixed(with: .black, 0.25))
                pen.box(x, y, w, h, RGBA(0.17, 0.21, 0.27))
                pen.polygon([(x, y), (x + w * 0.45, y), (x, y + h * 0.8)], RGBA(0.42, 0.50, 0.58))
            } else {
                pen.context.setFillColor(warm.cgColor)
                pen.context.fill(CGRect(x: x, y: y, width: w, height: h))
                pen.context.setFillColor(RGBA(1, 0.9, 0.7).cgColor)
                pen.context.fill(CGRect(x: x, y: y, width: w, height: 0.6))
            }
            let shadow = pen.isLights ? RGBA(0.20, 0.13, 0.09) : RGBA(0.09, 0.10, 0.13)
            pen.context.setFillColor(shadow.cgColor)
            if hasCurtain {
                pen.context.setFillColor(shadow.mixed(with: RGBA(0.62, 0.20, 0.16), 0.7).cgColor)
                for (at, width) in [(x, w * 0.2), (x + w * 0.8, w * 0.2)] { pen.context.fill(CGRect(x: at, y: y, width: width, height: h)) }
                pen.context.setFillColor(shadow.cgColor)
            }
            guard hasGuest ?? random.chance(0.62) else { return }
            let at = x + w * Double(random.float(0.3...0.7)), head = min(1.15, w * 0.26)
            pen.context.saveGState()
            pen.context.clip(to: CGRect(x: x, y: y, width: w, height: h))
            pen.context.fillEllipse(in: CGRect(x: at - head, y: y + h * 0.36, width: head * 2, height: head * 2.2))
            pen.context.fillEllipse(in: CGRect(x: at - head * 1.9, y: y + h * 0.78, width: head * 3.8, height: h * 0.5))
            pen.context.restoreGState()
        }

        // MARK: Steam

        func steamEngine() {
            let green = paint, dark = RGBA(0.11, 0.11, 0.13)
            pen.box(3, 29, 54, 3, iron)
            // Cow catcher, buffer beam and cylinder.
            pen.polygon([(57, 31), (60, 31), (64, 37.4), (57, 37.4)], RGBA(0.45, 0.12, 0.11))
            for x in [58.5, 60, 61.5] { pen.line(x, 31.6, x + 1.6, 37, 0.5, RGBA(0.75, 0.30, 0.24)) }
            pen.barrel(47, 29.4, 9.5, 5, dark, radius: 1.4)
            pen.box(46.4, 31, 0.8, 1.6, brass)
            // Boiler: smoke box in front, polished bands around it.
            pen.barrel(17, 13, 31, 15.4, green, radius: 1)
            pen.barrel(46, 12.4, 12.5, 16.4, dark, radius: 1.5, shine: 0.3)
            pen.barrel(57.6, 14.6, 1.8, 12, RGBA(0.28, 0.28, 0.31), radius: 0.8)
            for x in [18.0, 25, 32, 39, 45.4] { pen.box(x, 13, 0.7, 15.4, brass.mixed(with: .black, 0.1)) }
            pen.line(17, 17.4, 56, 17.4, 0.5, RGBA(0.78, 0.76, 0.70))
            // Chimney, domes, whistle and bell.
            pen.polygon([(50, 13), (50.6, 5), (55.4, 5), (56, 13)], dark)
            pen.polygon([(50.6, 5), (52, 5), (51.6, 13), (50, 13)], RGBA(0.36, 0.36, 0.40))
            pen.barrel(49.4, 3.2, 7.2, 2.4, dark, radius: 0.8)
            pen.box(49.6, 5.2, 6.8, 0.6, brass)
            pen.barrel(33, 8, 8, 6.4, brass, radius: 3.4, shine: 0.6)
            pen.barrel(24.4, 9.6, 6, 4.6, green.mixed(with: .black, 0.2), radius: 2.4)
            pen.line(21, 13, 21, 8.4, 0.9, brass)
            pen.oval(44, 10.6, 1.5, 1.7, brass)
            pen.line(42.2, 9, 45.8, 9, 0.5, dark)
            // Running board and pipes.
            pen.box(16, 27.4, 42, 1.4, RGBA(0.36, 0.36, 0.39))
            pen.box(16, 27.4, 42, 0.4, stripe)
            pen.line(30, 21, 46, 21, 0.6, RGBA(0.75, 0.48, 0.26))
            // Cab.
            pen.box(2, 9, 16, 20.4, green)
            pen.box(2, 9, 16, 1, green.mixed(with: .white, 0.3))
            pen.box(14.6, 10, 3.4, 19.4, green.mixed(with: .black, 0.3))
            pen.barrel(-1, 5.6, 20.5, 3.8, dark, radius: 1.6)
            pen.box(3, 23, 11.4, 4.6, stripe.mixed(with: .black, 0.1))
            pen.box(3.6, 23.6, 10.2, 3.4, green)
            pen.window(4.4, 11.6, 6.6, 7, frame: stripe)
            pen.context.setFillColor(RGBA(0.09, 0.08, 0.09).cgColor)
            pen.context.fillEllipse(in: CGRect(x: 6.2, y: 13.4, width: 2.6, height: 2.8))
            pen.context.fill(CGRect(x: 5.2, y: 16, width: 4.4, height: 2.6))
            pen.box(5.8, 13, 3.6, 0.8, RGBA(0.18, 0.22, 0.34))
            // Head lamp.
            pen.barrel(56.6, 9.6, 3.6, 4, dark, radius: 1)
            pen.lamp(60, 11.6, 1.5, RGBA(1, 0.97, 0.86))
        }

        func tender() {
            pen.box(0, 30, length, 2, iron)
            pen.barrel(1, 15, length - 2, 15.4, paint, radius: 1)
            pen.box(1, 15, length - 2, 0.8, paint.mixed(with: .white, 0.35))
            pen.box(3, 18, length - 6, 9, stripe.mixed(with: .black, 0.1))
            pen.box(3.6, 18.6, length - 7.2, 7.8, paint)
            for i in 0..<16 {
                let x = 4 + Double(i) * 1.5, y = 14.4 - 2.8 * sin(Double(i) / 15 * .pi) + Double(i % 3) * 0.5
                pen.oval(x, y, 1.7, 1.5, RGBA(0.10, 0.10, 0.12).mixed(with: .white, i % 4 == 0 ? 0.2 : 0.04))
            }
            pen.box(3, 14, length - 6, 1.4, RGBA(0.09, 0.09, 0.10))
        }

        mutating func coach(isDiner: Bool) {
            frame()
            bogies([13, length - 13])
            pen.box(27, 32, 34, 2.4, RGBA(0.17, 0.17, 0.19))
            for x in [30.0, 40, 52] { pen.box(x, 32.4, 6, 3, RGBA(0.25, 0.24, 0.24)) }
            pen.barrel(0.5, 11, length - 1, 20, paint, radius: 0.8, shine: 0.22)
            // Clerestory roof with ventilators.
            pen.barrel(-0.5, 7.4, length + 1, 4.4, RGBA(0.34, 0.34, 0.37), radius: 2, shine: 0.55)
            pen.barrel(6, 5.4, length - 12, 2.8, RGBA(0.42, 0.42, 0.45), radius: 1.2, shine: 0.5)
            for x in stride(from: 12.0, to: length - 8, by: 9) { pen.box(x, 4.6, 3, 1.2, RGBA(0.28, 0.28, 0.30)) }
            pen.box(0.5, 13, length - 1, 0.7, stripe)
            pen.box(0.5, 25.4, length - 1, 1, stripe)
            pen.box(0.5, 28.6, length - 1, 0.4, stripe.mixed(with: .black, 0.25))
            for x in [2.2, length - 6.4] {
                pen.box(x, 14.6, 4.2, 15.4, paint.mixed(with: .black, 0.3))
                window(x + 0.9, 15.8, 2.4, 5, hasGuest: false)
                pen.box(x + 3.2, 23, 0.5, 1.4, brass)
            }
            let count = isDiner ? 6 : 9, step = (length - 18) / Double(count)
            for i in 0..<count {
                let x = 9 + (Double(i) + 0.5) * step
                if isDiner {
                    window(x - 4, 15.4, 8, 7.4, hasGuest: true, hasCurtain: true)
                    // Table lamps.
                    pen.context.setFillColor((pen.isLights ? RGBA(1, 0.62, 0.35) : RGBA(0.62, 0.28, 0.18)).cgColor)
                    pen.context.addLines(between: [CGPoint(x: x - 1, y: 21), CGPoint(x: x - 0.4, y: 19.4), CGPoint(x: x + 0.4, y: 19.4), CGPoint(x: x + 1, y: 21)])
                    pen.context.fillPath()
                } else {
                    window(x - 2.5, 15.4, 5, 7.2)
                }
                pen.box(x - 2, 26.8, 4, 0.4, stripe.mixed(with: .black, 0.4))
            }
        }

        mutating func sleepingCar() {
            frame()
            bogies([13, length - 13])
            pen.box(30, 32, 28, 3, RGBA(0.18, 0.18, 0.21))
            pen.barrel(0.5, 9, length - 1, 22, paint, radius: 2.4, shine: 0.25)
            pen.barrel(0.5, 6.6, length - 1, 4.6, RGBA(0.52, 0.54, 0.58), radius: 2.4, shine: 0.6)
            pen.box(0.5, 12, length - 1, 0.6, stripe)
            pen.box(0.5, 25, length - 1, 0.6, stripe)
            pen.box(0.5, 26.2, length - 1, 0.4, stripe)
            for i in 0..<11 {
                let x = 9.4 + Double(i) * 6.6
                // Some berths are dark, with the blind half down.
                if random.chance(0.35) {
                    let blind = Double(random.float(0.45...1))
                    if pen.isLights { continue }
                    pen.box(x - 0.5, 14.5, 5, 7, stripe.mixed(with: .black, 0.2))
                    pen.box(x, 15, 4, 6, RGBA(0.13, 0.16, 0.22))
                    pen.box(x, 15, 4, 6 * blind, RGBA(0.50, 0.46, 0.40))
                } else {
                    window(x, 15, 4, 6, hasGuest: random.chance(0.4), hasCurtain: true)
                }
            }
            for x in [2.6, length - 6.4] {
                pen.box(x, 13, 3.8, 17, paint.mixed(with: .black, 0.35))
                window(x + 0.9, 15, 2, 5, hasGuest: false)
            }
            pen.lamp(1, 27, 0.6, RGBA(1, 0.25, 0.2))
        }

        // MARK: Modern

        /// `nose` is 1 for the front, -1 for the rear and 0 for a middle car.
        mutating func express(nose: Double) {
            let context = pen.context
            if nose < 0 {
                context.translateBy(x: length, y: 0)
                context.scaleBy(x: -1, y: 1)
            }
            let body = CGMutablePath()
            body.move(to: CGPoint(x: 0, y: 35.6))
            body.addLine(to: CGPoint(x: 0, y: 9.6))
            if nose == 0 {
                body.addLine(to: CGPoint(x: length, y: 9.6))
                body.addLine(to: CGPoint(x: length, y: 35.6))
            } else {
                body.addLine(to: CGPoint(x: 58, y: 9.6))
                body.addCurve(to: CGPoint(x: 101, y: 28), control1: CGPoint(x: 78, y: 9.8), control2: CGPoint(x: 90, y: 21))
                body.addCurve(to: CGPoint(x: 97, y: 36.4), control1: CGPoint(x: 105, y: 31), control2: CGPoint(x: 103, y: 36))
                body.addLine(to: CGPoint(x: 0, y: 36.4))
            }
            body.closeSubpath()
            context.saveGState()
            context.addPath(body)
            context.clip()
            pen.barrel(-1, 9.4, length + 4, 27.4, paint, shine: 0.7)
            pen.box(-1, 31.8, length + 4, 6, RGBA(0.24, 0.26, 0.30))
            pen.polygon([(0, 23.4), (length * 0.62, 23.4), (length + 4, 30.4), (length + 4, 32.4), (length * 0.6, 26), (0, 26)], stripe)
            if nose == 0 { pen.box(length * 0.55, 23.4, length * 0.5, 2.6, stripe) }
            pen.box(-1, 26.8, nose == 0 ? length + 2 : 58, 0.7, stripe.mixed(with: .white, 0.45))
            // One dark band of glass with seats behind it.
            let end = nose == 0 ? length - 11 : 60.0
            pen.box(9, 13.6, end - 9, 7, RGBA(0.09, 0.11, 0.15))
            for x in stride(from: 10.0, to: end - 5, by: 6.8) { window(x, 14.4, 5.6, 5.4, frame: RGBA(0.09, 0.11, 0.15)) }
            if nose != 0 {
                pen.polygon([(76, 14.8), (81, 14.6), (90.5, 20.2), (86, 21.6), (77, 19.6)], RGBA(0.08, 0.10, 0.14))
                pen.polygon([(78, 15.2), (81, 15), (87, 18.6), (83, 18.4)], RGBA(0.40, 0.50, 0.60))
                pen.line(64, 12, 64, 31.6, 0.4, paint.mixed(with: .black, 0.4))
                pen.line(68.6, 12, 68.6, 31.6, 0.4, paint.mixed(with: .black, 0.4))
            }
            for x in [3.0, nose == 0 ? length - 7.2 : -20] {
                pen.box(x, 12.6, 4.2, 19, paint.mixed(with: .black, 0.16))
                window(x + 1, 14.4, 2.2, 6, hasGuest: false, frame: RGBA(0.09, 0.11, 0.15))
            }
            context.restoreGState()
            // Wheels show below the skirt.
            for x in [13.0, 21, length - (nose == 0 ? 21 : 34), length - (nose == 0 ? 13 : 26)] {
                pen.oval(x, 35.6, 2.4, 2.4, RGBA(0.10, 0.10, 0.12))
                pen.oval(x, 35.6, 1, 1, RGBA(0.40, 0.40, 0.42))
            }
            pen.box(24, 8, 12, 2, RGBA(0.50, 0.52, 0.56))
            if nose >= 0, look == 0 || nose > 0 {
                // Pantograph.
                pen.line(40, 9.4, 46, 5.4, 0.7, RGBA(0.25, 0.26, 0.28))
                pen.line(46, 5.4, 41, 0.9, 0.7, RGBA(0.25, 0.26, 0.28))
                pen.line(38, 0.8, 44, 0.8, 0.8, RGBA(0.35, 0.36, 0.38))
            }
            if nose > 0 { pen.lamp(97.6, 28.8, 1.3, RGBA(1, 0.98, 0.92)) }
            if nose < 0 { pen.lamp(97.6, 28.8, 1.3, RGBA(1, 0.16, 0.12)) }
        }

        func electricEngine() {
            frame()
            bogies([13, length - 13])
            pen.polygon([(2, 30.8), (2, 14), (7, 9.6), (length - 7, 9.6), (length - 1, 17), (length, 30.8)], paint)
            pen.barrel(8, 9.4, length - 16, 9, paint, radius: 1.4, shine: 0.4)
            pen.box(1.6, 22, length - 2, 2.4, stripe)
            pen.box(1.4, 25.4, length - 1.6, 0.6, stripe)
            for x in stride(from: 17.0, to: 48, by: 8) {
                pen.box(x, 13, 5.6, 6.4, RGBA(0.20, 0.22, 0.27))
                for y in stride(from: 13.8, to: 19, by: 1.3) { pen.box(x + 0.4, y, 4.8, 0.5, RGBA(0.42, 0.45, 0.52)) }
            }
            pen.window(4.6, 12.6, 5.4, 5.6, frame: RGBA(0.15, 0.16, 0.2))
            pen.window(length - 10.4, 12.6, 6, 5.6, frame: RGBA(0.15, 0.16, 0.2))
            pen.box(16, 7.4, 34, 2.2, RGBA(0.30, 0.31, 0.35))
            for x in [20.0, 28, 36, 44] { pen.box(x, 6, 1.6, 1.8, RGBA(0.52, 0.30, 0.22)) }
            pen.line(42, 7.4, 48, 4.2, 0.8, RGBA(0.25, 0.26, 0.28))
            pen.line(48, 4.2, 43, 0.9, 0.8, RGBA(0.25, 0.26, 0.28))
            pen.line(40, 0.8, 46, 0.8, 0.8, RGBA(0.40, 0.40, 0.43))
            pen.lamp(length - 1.2, 20, 1.1, RGBA(1, 0.97, 0.88))
            pen.lamp(length - 1, 27.4, 1.1, RGBA(1, 0.97, 0.88))
        }

        // MARK: Freight

        func dieselEngine() {
            frame(29.6)
            bogies([13, length - 13])
            pen.box(26, 31.4, 20, 4, RGBA(0.18, 0.18, 0.20))
            // Long hood, cab and short nose.
            pen.barrel(2, 12, 44, 17.8, paint, radius: 1.2, shine: 0.3)
            pen.barrel(45, 8, 13, 21.8, paint, radius: 1.6, shine: 0.3)
            pen.barrel(57, 16, 11.6, 13.8, paint, radius: 1.8, shine: 0.35)
            pen.polygon([(2, 23), (46, 23), (58, 27), (68.6, 27), (68.6, 29.8), (2, 29.8)], stripe)
            for x in stride(from: 6.0, to: 26, by: 5) {
                pen.box(x, 14, 3.8, 7, paint.mixed(with: .black, 0.35))
                for y in stride(from: 14.6, to: 20.6, by: 1.2) { pen.box(x + 0.3, y, 3.2, 0.4, paint.mixed(with: .black, 0.65)) }
            }
            for x in [30.0, 38] {
                pen.oval(x, 12.2, 3, 1.6, RGBA(0.26, 0.26, 0.28))
                pen.box(x - 3, 12, 6, 1.6, paint)
            }
            pen.box(33, 9.6, 2.4, 2.8, RGBA(0.20, 0.20, 0.22))
            pen.window(47.2, 11, 4.2, 5.4, frame: RGBA(0.14, 0.15, 0.18))
            pen.window(52.8, 11, 3.8, 5.4, frame: RGBA(0.14, 0.15, 0.18))
            // Handrails along the walkway.
            pen.line(1, 24.4, 44, 24.4, 0.4, RGBA(0.86, 0.86, 0.84))
            for x in stride(from: 1.0, to: 46, by: 7) { pen.line(x, 24.4, x, 29.6, 0.4, RGBA(0.86, 0.86, 0.84)) }
            for x in stride(from: 58.0, to: 72, by: 6) { pen.line(x, 23, x, 29.6, 0.4, RGBA(0.86, 0.86, 0.84)) }
            pen.box(length - 4, 30.4, 4, 4.4, RGBA(0.75, 0.62, 0.14))
            pen.lamp(57.6, 9.4, 1, RGBA(1, 0.97, 0.88))
            pen.lamp(68.4, 20, 1.3, RGBA(1, 0.97, 0.88))
        }

        mutating func boxcar() {
            let color = [RGBA(0.50, 0.21, 0.15), RGBA(0.24, 0.36, 0.42)][look]
            frame()
            bogies([13, length - 13])
            pen.barrel(0.8, 8.6, length - 1.6, 22.4, color, radius: 0.6, shine: 0.12)
            pen.box(0.4, 7.6, length - 0.8, 1.4, RGBA(0.42, 0.42, 0.44))
            for x in stride(from: 3.0, to: length - 2, by: 2.6) { pen.box(x, 9.2, 0.5, 21, color.mixed(with: .black, 0.3)) }
            pen.box(22, 9.4, 14, 20.6, color.mixed(with: .white, 0.12))
            for x in [22.0, 28.8, 35.6] { pen.box(x, 9.4, 0.7, 20.6, color.mixed(with: .black, 0.45)) }
            pen.box(5, 13, 11, 5, RGBA(0.86, 0.84, 0.78, 0.75))
            pen.box(6, 14.4, 9, 0.7, color)
            pen.box(6, 16, 6, 0.7, color)
            // Rust below the roof.
            for _ in 0..<9 { pen.box(Double(random.float(2...54)), 9.4, 0.7, Double(random.float(2...9)), RGBA(0.36, 0.17, 0.09, 0.5)) }
        }

        func tanker() {
            let color = [RGBA(0.78, 0.78, 0.76), RGBA(0.18, 0.18, 0.20)][look]
            frame()
            bogies([13, length - 13])
            pen.barrel(2, 12, length - 4, 17.6, color, radius: 7, shine: 0.6)
            for x in [9.0, 20, 37, 48] { pen.box(x, 12, 0.7, 17.6, color.mixed(with: .black, 0.35)) }
            pen.barrel(25, 8.4, 8, 4.4, color, radius: 1.4)
            pen.line(4, 10, length - 4, 10, 0.4, RGBA(0.50, 0.50, 0.52))
            for x in stride(from: 5.0, to: length - 3, by: 6) { pen.line(x, 10, x, 13, 0.4, RGBA(0.50, 0.50, 0.52)) }
            pen.box(38.4, 18, 7, 4.4, stripe.mixed(with: RGBA(0.9, 0.4, 0.1), 0.6))
            pen.line(29, 13, 29, 30, 0.5, RGBA(0.40, 0.40, 0.42))
            pen.line(31, 13, 31, 30, 0.5, RGBA(0.40, 0.40, 0.42))
        }

        func hopper() {
            let color = [RGBA(0.32, 0.34, 0.37), RGBA(0.46, 0.30, 0.20)][look], load = [RGBA(0.11, 0.11, 0.13), RGBA(0.66, 0.50, 0.32)][look]
            frame()
            bogies([13, length - 13])
            for i in 0..<34 {
                let x = 3 + Double(i) * 1.56, hill = 2.6 * abs(sin(Double(i) / 33 * .pi * 2)) + 0.6
                pen.oval(x, 12.6 - hill, 1.6, 1.5, load.mixed(with: .white, i % 5 == 0 ? 0.22 : i % 3 == 0 ? 0.08 : 0))
                pen.box(x - 1, 12.6 - hill, 2, hill + 1, load)
            }
            pen.polygon([(0.8, 12), (length - 0.8, 12), (length - 0.8, 24), (length - 8, 31), (8, 31), (0.8, 24)], color)
            pen.box(0.4, 11.6, length - 0.8, 1.4, color.mixed(with: .white, 0.3))
            for x in stride(from: 5.0, to: length - 3, by: 6) { pen.box(x, 13, 1.1, 16, color.mixed(with: .black, 0.35)) }
            for x in stride(from: 6.2, to: length - 3, by: 6) { pen.box(x, 13, 0.4, 16, color.mixed(with: .white, 0.18)) }
        }

        mutating func containers() {
            frame(29.6)
            bogies([13, length - 13])
            let colors = [RGBA(0.74, 0.20, 0.15), RGBA(0.13, 0.36, 0.56), RGBA(0.86, 0.54, 0.14), RGBA(0.20, 0.46, 0.34), RGBA(0.72, 0.73, 0.74), RGBA(0.42, 0.22, 0.42)]
            var x = 1.6
            while x < length - 30 {
                let color = colors[random.int(0..<colors.count)], w = 33.8
                pen.barrel(x, 12, w, 17.8, color, shine: 0.12)
                for rib in stride(from: x + 1.2, to: x + w - 1, by: 1.7) { pen.box(rib, 13, 0.6, 15.8, color.mixed(with: .black, 0.24)) }
                pen.box(x, 12, w, 0.8, color.mixed(with: .white, 0.3))
                pen.box(x, 12, 0.8, 17.8, color.mixed(with: .white, 0.15))
                pen.box(x + 6, 17, 13, 4.4, RGBA(0.94, 0.94, 0.92, 0.8))
                pen.box(x + 7.4, 18.6, 10, 1.1, color)
                x += w + 1
            }
        }

        mutating func timber() {
            frame(29.6)
            bogies([13, length - 13])
            for row in 0..<4 {
                let y = 27.6 - Double(row) * 4
                for part in 0..<2 {
                    let x = 2 + Double(part) * 34.6 + Double(random.float(0...1.4)), w = 32.0
                    pen.barrel(x, y - 2, w, 4, RGBA(0.45, 0.30, 0.19).mixed(with: .black, Double(random.float(0...0.25))), radius: 1.6, shine: 0.25)
                    pen.oval(x + w - 1, y, 1.4, 1.8, RGBA(0.83, 0.66, 0.43))
                    pen.oval(x + w - 1, y, 0.6, 0.8, RGBA(0.62, 0.44, 0.27))
                }
            }
            for x in stride(from: 4.0, to: length, by: 10.5) { pen.box(x, 10.6, 1, 19.4, RGBA(0.30, 0.31, 0.34)) }
        }

        mutating func caboose() {
            let red = RGBA(0.64, 0.15, 0.12)
            frame()
            bogies([12, length - 12])
            pen.barrel(4, 12, length - 8, 19, red, radius: 0.8, shine: 0.2)
            pen.barrel(1.6, 10, length - 3.2, 2.6, RGBA(0.28, 0.28, 0.30), radius: 1)
            pen.barrel(14, 5, 13, 6.4, red, radius: 0.8, shine: 0.2)
            pen.barrel(13, 3.6, 15, 2, RGBA(0.28, 0.28, 0.30), radius: 0.8)
            window(16, 6.6, 3.6, 3, hasGuest: false)
            window(21.6, 6.6, 3.6, 3, hasGuest: false)
            for x in [8.0, 19, 30] { window(x, 16, 4, 5) }
            for x in [0.8, length - 1.4] {
                pen.box(x, 22, 0.6, 9, RGBA(0.86, 0.80, 0.60))
                pen.box(min(x, length - 4), 22, 3.4, 0.5, RGBA(0.86, 0.80, 0.60))
            }
            pen.lamp(0.8, 20, 1, RGBA(1, 0.18, 0.12))
        }
    }
}
