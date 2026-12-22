import CoreGraphics
import Foundation

/// Paints the fish: one picture per kind, facing right, all with the same shading so they
/// look like they live in the same water.
struct FishArt {
    /// Size of a picture in drawing units; the sheet holds two pixels per unit.
    static let width = 96.0, height = 64.0, scale = 2.0

    let sheet: SpriteSheet

    @MainActor
    /// Paints only the kinds that will swim here, in the order given.
    init(kinds: [Int], koi: Bool) {
        sheet = SpriteSheet(count: kinds.count, width: Int(Self.width * Self.scale), height: Int(Self.height * Self.scale)) { context, i in
            context.scaleBy(x: Self.scale, y: Self.scale)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            if koi { KoiPattern.all[kinds[i]].paint(context, seed: UInt64(kinds[i] + 3)) } else { FishSpecies.all[kinds[i]].paint(context) }
        }
    }
}

private extension CGContext {
    func fill(_ path: CGPath, _ color: RGBA) {
        addPath(path)
        setFillColor(color.cgColor)
        fillPath()
    }

    func stroke(_ path: CGPath, _ color: RGBA, _ width: Double) {
        addPath(path)
        setStrokeColor(color.cgColor)
        setLineWidth(width)
        strokePath()
    }

    func gradient(_ stops: [(Double, RGBA)], from: CGPoint, to: CGPoint) {
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: stops.map(\.1.cgColor) as CFArray, locations: stops.map { CGFloat($0.0) })!
        drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func clipped(to path: CGPath, _ draw: () -> Void) {
        saveGState()
        addPath(path)
        clip()
        draw()
        restoreGState()
    }
}

private func curve(_ build: (CGMutablePath) -> Void) -> CGPath {
    let path = CGMutablePath()
    build(path)
    return path
}

private func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }

/// A fish seen from the side.
struct FishSpecies {
    enum Tail { case fork, fan, lyre, round }
    enum Pattern { case plain, bands, stripes, neon, spots, mask, patches, lights }

    /// Height of the body above and below its middle line, and where its tail begins.
    var top = 14.0, bottom = 13.0, root = 25.0
    var tail = Tail.fork
    var tailSize = 13.0
    var dorsal = 8.0, anal = 7.0
    var back: RGBA, side: RGBA, belly: RGBA
    var fin: RGBA, mark: RGBA
    var pattern = Pattern.plain
    var eye = 2.6
    /// A light on a rod, for the hunter of the deep.
    var hasLure = false

    private let middle = 32.0

    init(_ back: RGBA, _ side: RGBA, _ belly: RGBA, fin: RGBA, mark: RGBA, _ pattern: Pattern, _ change: (inout FishSpecies) -> Void = { _ in }) {
        self.back = back
        self.side = side
        self.belly = belly
        self.fin = fin
        self.mark = mark
        self.pattern = pattern
        change(&self)
    }

    private var body: CGPath {
        curve { path in
            path.move(to: point(89, middle + 1))
            path.addCurve(to: point(root, middle - 3.2), control1: point(83, middle - top * 1.3), control2: point(48, middle - top * 1.42))
            path.addLine(to: point(root, middle + 3.2))
            path.addCurve(to: point(89, middle + 1), control1: point(48, middle + bottom * 1.42), control2: point(83, middle + bottom * 1.3))
        }
    }

    private var tailFin: CGPath {
        let t = tailSize, r = root + 1.5, m = middle
        return curve { path in
            path.move(to: point(r, m - 3))
            switch tail {
            case .fork:
                path.addQuadCurve(to: point(r - 21, m - t), control: point(r - 9, m - 5))
                path.addQuadCurve(to: point(r - 21, m + t), control: point(r - 7, m))
                path.addQuadCurve(to: point(r, m + 3), control: point(r - 9, m + 5))
            case .lyre:
                path.addCurve(to: point(r - 24, m - t), control1: point(r - 8, m - t * 0.8), control2: point(r - 14, m - t * 0.9))
                path.addCurve(to: point(r - 24, m + t), control1: point(r - 6, m - t * 0.45), control2: point(r - 6, m + t * 0.45))
                path.addCurve(to: point(r, m + 3), control1: point(r - 14, m + t * 0.9), control2: point(r - 8, m + t * 0.8))
            case .fan, .round:
                let bulge = tail == .round ? 22.0 : 17.0
                path.addQuadCurve(to: point(r - 15, m - t), control: point(r - 7, m - t * 0.85))
                path.addQuadCurve(to: point(r - 15, m + t), control: point(r - bulge - 3, m))
                path.addQuadCurve(to: point(r, m + 3), control: point(r - 7, m + t * 0.85))
            }
            path.closeSubpath()
        }
    }

    func paint(_ context: CGContext) {
        let m = middle
        let dorsalFin = curve { path in
            path.move(to: point(68, m - top * 0.8))
            path.addCurve(to: point(37, m - top * 0.75 - dorsal), control1: point(62, m - top - dorsal * 1.15), control2: point(48, m - top - dorsal * 0.8))
            path.addQuadCurve(to: point(31, m - top * 0.4), control: point(33, m - top * 0.7))
            path.closeSubpath()
        }
        let analFin = curve { path in
            path.move(to: point(54, m + bottom * 0.9))
            path.addCurve(to: point(35, m + bottom * 0.7 + anal), control1: point(50, m + bottom + anal * 0.7), control2: point(42, m + bottom + anal))
            path.addQuadCurve(to: point(31, m + bottom * 0.35), control: point(33, m + bottom * 0.7))
            path.closeSubpath()
        }
        let pelvicFin = curve { path in
            path.move(to: point(66, m + bottom * 0.85))
            path.addQuadCurve(to: point(55, m + bottom + anal * 0.95), control: point(60, m + bottom + anal * 0.3))
            path.addQuadCurve(to: point(60, m + bottom * 0.8), control: point(57, m + bottom))
        }
        for (path, hub) in [(dorsalFin, point(56, m + 8)), (analFin, point(50, m - 6)), (pelvicFin, point(68, m + 4)), (tailFin, point(root + 12, m))] {
            membrane(context, path, hub: hub)
        }

        context.clipped(to: body) {
            context.gradient([(0, back), (0.42, side), (0.7, side), (1, belly)], from: point(0, m - top), to: point(0, m + bottom))
            markings(context)
            scales(context)
            // Round form: a soft light from above, a dark underside, and darkness behind the gill.
            context.gradient([(0, RGBA(1, 1, 1, 0.34)), (0.3, RGBA(1, 1, 1, 0.05)), (0.62, RGBA(0, 0, 0, 0.02)), (1, RGBA(0, 0.02, 0.1, 0.42))],
                             from: point(0, m - top * 1.02), to: point(0, m + bottom * 1.02))
            let gill = curve { path in
                path.move(to: point(73, m - top * 0.55))
                path.addQuadCurve(to: point(71.5, m + bottom * 0.6), control: point(66.5, m + 1))
            }
            context.stroke(gill, RGBA(0, 0, 0.05, 0.32), 1.3)
            context.translateBy(x: 1.1, y: 0)
            context.stroke(gill, RGBA(1, 1, 1, 0.22), 0.7)
        }
        context.stroke(body, RGBA(0, 0.02, 0.08, 0.3), 0.6)
        if pattern == .lights { photophores(context) }

        // Side fin, folded back.
        let side = curve { path in
            path.move(to: point(67, m + 2.5))
            path.addQuadCurve(to: point(52, m + 9.5), control: point(58, m + 1))
            path.addQuadCurve(to: point(66, m + 6.5), control: point(59, m + 11.5))
            path.closeSubpath()
        }
        membrane(context, side, hub: point(69, m + 4))

        // Mouth and eye.
        context.stroke(curve { $0.move(to: point(88.6, m + 2)); $0.addQuadCurve(to: point(84, m + 3.6), control: point(86.5, m + 3.8)) }, RGBA(0, 0, 0, 0.45), 0.8)
        let center = point(79.5, m - 2.6)
        context.fill(CGPath(ellipseIn: CGRect(x: center.x - eye, y: center.y - eye, width: eye * 2, height: eye * 2), transform: nil), RGBA(0.98, 0.93, 0.72))
        context.fill(CGPath(ellipseIn: CGRect(x: center.x - eye * 0.62, y: center.y - eye * 0.64, width: eye * 1.28, height: eye * 1.28), transform: nil), RGBA(0.02, 0.02, 0.05))
        context.fill(CGPath(ellipseIn: CGRect(x: center.x + eye * 0.05, y: center.y - eye * 0.6, width: eye * 0.52, height: eye * 0.52), transform: nil), .white)
        if hasLure { lure(context) }
    }

    /// Thin skin between rays that spread from `hub`.
    private func membrane(_ context: CGContext, _ path: CGPath, hub: CGPoint) {
        context.clipped(to: path) {
            let box = path.boundingBox
            context.gradient([(0, fin), (1, fin.mixed(with: mark, 0.25))], from: point(box.maxX, box.midY), to: point(box.minX, box.midY))
            let rays = 16, start = atan2(box.minY - hub.y, box.midX - hub.x)
            for i in -rays...rays {
                let angle = start + Double(i) * 0.11
                let line = curve { $0.move(to: hub); $0.addLine(to: point(hub.x + cos(angle) * 60, hub.y + sin(angle) * 60)) }
                context.stroke(line, i % 2 == 0 ? RGBA(1, 1, 1, 0.24) : RGBA(0, 0, 0.05, 0.2), 0.55)
            }
        }
        context.stroke(path, fin.mixed(with: .white, 0.35), 0.6)
    }

    private func scales(_ context: CGContext) {
        for row in 0..<13 {
            for column in 0..<17 {
                let x = 26 + Double(column) * 2.9 + (row % 2 == 0 ? 0 : 1.45), y = middle - 17 + Double(row) * 2.7
                guard x < 69 else { continue }
                let arc = curve { $0.addArc(center: point(x + 1.4, y), radius: 1.8, startAngle: .pi * 0.62, endAngle: .pi * 1.38, clockwise: false) }
                context.stroke(arc, RGBA(0, 0.02, 0.1, 0.13), 0.5)
            }
        }
    }

    private func markings(_ context: CGContext) {
        let m = middle
        func band(_ x: Double, _ width: Double, _ bow: Double, _ color: RGBA) {
            context.stroke(curve { $0.move(to: point(x, m - 24)); $0.addQuadCurve(to: point(x, m + 24), control: point(x + bow, m)) }, color, width)
        }
        switch pattern {
        case .plain, .lights: break
        case .bands:
            for (x, width) in [(67.0, 4.2), (43, 3.4)] {
                band(x, width + 2, 7, RGBA(0.05, 0.03, 0.05, 0.85))
                band(x, width, 7, mark)
            }
        case .stripes:
            for i in 0..<5 { band(80 - Double(i) * 11, i == 0 ? 3.4 : 4.6, 5, mark) }
        case .mask:
            band(79.5, 5.6, 2, mark)
            band(30, 5, 2, mark)
            for i in 0..<7 {
                context.stroke(curve { $0.move(to: point(68 - Double(i) * 5, m - 16)); $0.addLine(to: point(58 - Double(i) * 5, m + 14)) }, mark.mixed(with: side, 0.55), 0.6)
            }
        case .neon:
            context.stroke(curve { $0.move(to: point(84, m - 3)); $0.addQuadCurve(to: point(28, m - 2.4), control: point(56, m - 6)) }, mark, 4)
            context.stroke(curve { $0.move(to: point(82, m - 4)); $0.addQuadCurve(to: point(32, m - 3.2), control: point(56, m - 7)) }, mark.mixed(with: .white, 0.6), 1.2)
        case .spots:
            var random = Random(seed: 9)
            for _ in 0..<70 {
                let x = Double(random.float(26...76)), y = m + Double(random.float(-15...9)), size = Double(random.float(0.9...2.3))
                context.fill(CGPath(ellipseIn: CGRect(x: x, y: y, width: size, height: size), transform: nil), mark)
            }
        case .patches:
            context.fill(curve { path in
                path.move(to: point(74, m - 20))
                path.addCurve(to: point(26, m + 3), control1: point(66, m + 6), control2: point(44, m + 7))
                path.addLine(to: point(24, m - 20))
            }, mark)
            context.stroke(curve { $0.move(to: point(88, m)); $0.addLine(to: point(70, m + 5)) }, mark.mixed(with: .white, 0.4), 1.4)
        }
    }

    private func photophores(_ context: CGContext) {
        for i in 0..<11 {
            let x = 30 + Double(i) * 4.4, y = middle + bottom * (0.62 + 0.3 * sin(Double(i) / 10 * .pi))
            context.fill(CGPath(ellipseIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4), transform: nil), RGBA(mark.red, mark.green, mark.blue, 0.35))
            context.fill(CGPath(ellipseIn: CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8), transform: nil), mark.mixed(with: .white, 0.6))
        }
    }

    private func lure(_ context: CGContext) {
        let m = middle, tip = point(92.5, m - 15)
        context.stroke(curve { $0.move(to: point(72, m - top * 0.86)); $0.addQuadCurve(to: tip, control: point(80, m - top - 13)) }, back.mixed(with: .white, 0.25), 1)
        // A wide jaw with uneven glassy teeth.
        context.fill(curve { path in
            path.move(to: point(90, m + 3))
            path.addQuadCurve(to: point(70, m + 7), control: point(80, m + 2))
            path.addQuadCurve(to: point(89, m + 9), control: point(80, m + 14))
        }, RGBA(0.08, 0.01, 0.03))
        for i in 0..<7 {
            let x = 73.5 + Double(i) * 2.5, length = [3.0, 4.6, 2.8, 5.2, 3.4, 4.8, 3][i]
            context.fill(curve { $0.addLines(between: [point(x, m + 4.6), point(x + 0.8, m + 4.6 + length), point(x + 1.5, m + 4.4)]) }, RGBA(0.85, 0.95, 0.95, 0.9))
        }
        for (radius, alpha) in [(3.4, 0.25), (2.3, 0.5), (1.4, 1.0)] {
            context.fill(CGPath(ellipseIn: CGRect(x: tip.x - radius, y: tip.y - radius, width: radius * 2, height: radius * 2), transform: nil),
                         mark.mixed(with: .white, alpha * 0.6).withAlpha(alpha))
        }
    }

    /// Kinds in the order of the sheet. Reef fish come first, then the small ones of a school,
    /// then those of the kelp and of the deep.
    static let all: [FishSpecies] = [
        FishSpecies(RGBA(0.5, 0.04, 0.08), RGBA(0.76, 0.12, 0.1), RGBA(0.92, 0.3, 0.16), fin: RGBA(0.98, 0.6, 0.12), mark: RGBA(1, 0.86, 0.5), .bands) { $0.tail = .round; $0.tailSize = 10; $0.top = 15 },
        FishSpecies(RGBA(0.98, 0.78, 0.05), RGBA(1, 0.88, 0.16), RGBA(1, 0.93, 0.45), fin: RGBA(1, 0.8, 0.1), mark: RGBA(1, 0.95, 0.6), .plain) {
            $0.top = 18; $0.bottom = 17; $0.dorsal = 9; $0.anal = 9; $0.tail = .fan; $0.tailSize = 10
        },
        FishSpecies(RGBA(0.1, 0.13, 0.4), RGBA(0.25, 0.42, 0.85), RGBA(0.45, 0.65, 0.95), fin: RGBA(1, 0.76, 0.15), mark: RGBA(1, 0.86, 0.25), .stripes) {
            $0.top = 18.5; $0.bottom = 17; $0.dorsal = 11; $0.anal = 11; $0.tail = .fan; $0.tailSize = 11
        },
        FishSpecies(RGBA(0.98, 0.85, 0.25), RGBA(0.98, 0.97, 0.9), RGBA(1, 1, 0.96), fin: RGBA(1, 0.82, 0.12), mark: RGBA(0.08, 0.07, 0.1), .mask) {
            $0.top = 17.5; $0.bottom = 16.5; $0.dorsal = 7; $0.anal = 7; $0.tail = .fan; $0.tailSize = 9
        },
        FishSpecies(RGBA(0.05, 0.5, 0.55), RGBA(0.12, 0.74, 0.68), RGBA(0.55, 0.88, 0.5), fin: RGBA(0.98, 0.42, 0.55), mark: RGBA(0.2, 0.42, 0.85), .patches) {
            $0.top = 13.5; $0.bottom = 13; $0.tail = .lyre; $0.tailSize = 13; $0.dorsal = 6
        },
        FishSpecies(RGBA(0.62, 0.08, 0.1), RGBA(0.86, 0.2, 0.15), RGBA(0.98, 0.55, 0.42), fin: RGBA(0.8, 0.18, 0.18), mark: RGBA(0.6, 0.85, 1), .spots) {
            $0.top = 15; $0.bottom = 14; $0.tail = .round; $0.tailSize = 12; $0.dorsal = 9
        },
        FishSpecies(RGBA(0.95, 0.4, 0.55), RGBA(1, 0.6, 0.45), RGBA(1, 0.8, 0.6), fin: RGBA(0.95, 0.45, 0.75), mark: RGBA(1, 0.8, 0.85), .plain) {
            $0.top = 11.5; $0.bottom = 11; $0.tail = .lyre; $0.tailSize = 16; $0.dorsal = 10
        },
        FishSpecies(RGBA(0.1, 0.25, 0.4), RGBA(0.85, 0.2, 0.2), RGBA(0.95, 0.9, 0.9), fin: RGBA(0.75, 0.85, 0.95, 0.75), mark: RGBA(0.1, 0.8, 1), .neon) {
            $0.top = 9.5; $0.bottom = 9; $0.dorsal = 6; $0.anal = 5; $0.eye = 3.4; $0.tailSize = 10
        },
        FishSpecies(RGBA(0.18, 0.38, 0.5), RGBA(0.7, 0.84, 0.9), RGBA(0.95, 0.98, 1), fin: RGBA(0.6, 0.75, 0.78, 0.8), mark: RGBA(1, 0.9, 0.35), .neon) {
            $0.top = 8.5; $0.bottom = 9; $0.dorsal = 5; $0.anal = 4; $0.eye = 3.2; $0.tailSize = 12
        },
        FishSpecies(RGBA(0.85, 0.3, 0.02), RGBA(1, 0.46, 0.05), RGBA(1, 0.62, 0.2), fin: RGBA(1, 0.42, 0.04), mark: RGBA(1, 0.65, 0.2), .plain) {
            $0.top = 16.5; $0.bottom = 15; $0.dorsal = 10; $0.anal = 9; $0.tailSize = 14
        },
        FishSpecies(RGBA(0.03, 0.05, 0.12), RGBA(0.08, 0.13, 0.24), RGBA(0.16, 0.24, 0.36), fin: RGBA(0.12, 0.2, 0.32, 0.8), mark: RGBA(0.3, 0.9, 1), .lights) {
            $0.top = 10; $0.bottom = 10; $0.eye = 4; $0.tailSize = 11; $0.dorsal = 5
        },
        FishSpecies(RGBA(0.13, 0.07, 0.1), RGBA(0.24, 0.13, 0.15), RGBA(0.3, 0.18, 0.18), fin: RGBA(0.28, 0.16, 0.2, 0.85), mark: RGBA(0.45, 1, 0.85), .plain) {
            $0.top = 18; $0.bottom = 19; $0.eye = 1.8; $0.tail = .fan; $0.tailSize = 11; $0.dorsal = 5; $0.hasLure = true
        },
    ]
}

/// A koi seen from above, facing right.
struct KoiPattern {
    let base: RGBA, patches: RGBA, ink: RGBA?
    /// Metallic koi have one color and a net of bright scales.
    var isMetallic = false

    static let all: [KoiPattern] = [
        KoiPattern(base: RGBA(0.98, 0.96, 0.92), patches: RGBA(0.93, 0.24, 0.08), ink: nil),
        KoiPattern(base: RGBA(0.98, 0.96, 0.92), patches: RGBA(0.9, 0.2, 0.07), ink: RGBA(0.08, 0.08, 0.1)),
        KoiPattern(base: RGBA(0.13, 0.12, 0.14), patches: RGBA(0.95, 0.35, 0.1), ink: RGBA(0.95, 0.92, 0.88)),
        KoiPattern(base: RGBA(0.96, 0.62, 0.12), patches: RGBA(1, 0.78, 0.3), ink: nil, isMetallic: true),
        KoiPattern(base: RGBA(0.42, 0.55, 0.68), patches: RGBA(0.85, 0.35, 0.15), ink: nil, isMetallic: true),
        KoiPattern(base: RGBA(0.97, 0.45, 0.08), patches: RGBA(1, 0.6, 0.2), ink: RGBA(0.12, 0.08, 0.08)),
    ]

    func paint(_ context: CGContext, seed: UInt64) {
        let m = 32.0
        var random = Random(seed: seed)
        let body = curve { path in
            path.move(to: point(90, m))
            path.addCurve(to: point(66, m - 9.6), control1: point(89.5, m - 6), control2: point(80, m - 9.4))
            path.addCurve(to: point(20, m - 1.6), control1: point(50, m - 10), control2: point(34, m - 4.6))
            path.addLine(to: point(20, m + 1.6))
            path.addCurve(to: point(66, m + 9.6), control1: point(34, m + 4.6), control2: point(50, m + 10))
            path.addCurve(to: point(90, m), control1: point(80, m + 9.4), control2: point(89.5, m + 6))
        }
        // Veils: the tail in two lobes, and two pairs of side fins.
        for side in [-1.0, 1] {
            let lobe = curve { path in
                path.move(to: point(23, m))
                path.addCurve(to: point(2, m + side * 7.5), control1: point(16, m + side * 2.5), control2: point(8, m + side * 7.5))
                path.addQuadCurve(to: point(9, m), control: point(8, m + side * 2.5))
            }
            veil(context, lobe, from: point(24, m), to: point(2, m + side * 7))
            let front = curve { path in
                path.move(to: point(70, m + side * 7.5))
                path.addCurve(to: point(55, m + side * 23), control1: point(70, m + side * 15), control2: point(63, m + side * 23))
                path.addCurve(to: point(62, m + side * 8), control1: point(54, m + side * 17), control2: point(57, m + side * 11))
            }
            veil(context, front, from: point(68, m + side * 7), to: point(56, m + side * 23))
            let rear = curve { path in
                path.move(to: point(46, m + side * 6))
                path.addQuadCurve(to: point(35, m + side * 13), control: point(43, m + side * 12))
                path.addQuadCurve(to: point(40, m + side * 5), control: point(37, m + side * 8))
            }
            veil(context, rear, from: point(45, m + side * 5), to: point(35, m + side * 13))
        }
        context.clipped(to: body) {
            context.setFillColor(base.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 96, height: 64))
            // Blotches made of overlapping discs have the soft lobed outline of real ones.
            var x = 78.0
            while x > 22 {
                let reach = Double(random.float(4...8)), y = m + Double(random.float(-5...5))
                for _ in 0..<9 {
                    let r = reach * Double(random.float(0.4...0.8))
                    context.fill(CGPath(ellipseIn: CGRect(x: x + Double(random.float(-6...6)) - r, y: y + Double(random.float(-4...4)) - r, width: r * 2, height: r * 1.7), transform: nil),
                                 isMetallic ? patches.withAlpha(0.35) : patches)
                }
                x -= reach * 2 + Double(random.float(4...10))
            }
            if let ink {
                for _ in 0..<9 {
                    let x = Double(random.float(26...82)), y = m + Double(random.float(-8...6)), r = Double(random.float(1.2...3.6))
                    context.fill(CGPath(ellipseIn: CGRect(x: x, y: y, width: r * 2.1, height: r * 1.3), transform: nil), ink)
                }
            }
            for row in -4...4 {
                for column in 0..<17 {
                    let x = 22 + Double(column) * 2.8 + (row % 2 == 0 ? 0 : 1.4), y = m + Double(row) * 2.3
                    let arc = curve { $0.addArc(center: point(x + 1.4, y), radius: 1.6, startAngle: .pi * 0.6, endAngle: .pi * 1.4, clockwise: false) }
                    context.stroke(arc, isMetallic ? RGBA(1, 1, 0.9, 0.4) : RGBA(0.1, 0.05, 0.05, 0.13), 0.5)
                }
            }
            context.gradient([(0, RGBA(0, 0, 0.04, 0.5)), (0.3, RGBA(0, 0, 0, 0.04)), (0.45, RGBA(1, 1, 1, 0.3)), (0.62, RGBA(0, 0, 0, 0.04)), (1, RGBA(0, 0, 0.04, 0.55))],
                             from: point(0, m - 10), to: point(0, m + 10))
        }
        // Fin along the back, eyes and whiskers.
        context.stroke(curve { $0.move(to: point(62, m)); $0.addQuadCurve(to: point(34, m), control: point(48, m - 1.8)) }, base.mixed(with: .white, 0.4).withAlpha(0.75), 1.5)
        for side in [-1.0, 1] {
            context.fill(CGPath(ellipseIn: CGRect(x: 80.5, y: m + side * 6.1 - 1.2, width: 2.6, height: 2.4), transform: nil), RGBA(0.03, 0.03, 0.05))
            context.stroke(curve { $0.move(to: point(88.5, m + side * 2.6)); $0.addQuadCurve(to: point(91.5, m + side * 6), control: point(91.5, m + side * 3.4)) }, base.mixed(with: .black, 0.2), 0.6)
        }
    }

    private func veil(_ context: CGContext, _ path: CGPath, from: CGPoint, to: CGPoint) {
        let color = base.mixed(with: .white, 0.3)
        context.clipped(to: path) {
            context.gradient([(0, color.withAlpha(0.95)), (1, color.withAlpha(0.42))], from: from, to: to)
            let angle = atan2(to.y - from.y, to.x - from.x)
            for i in -6...6 {
                let a = angle + Double(i) * 0.1
                context.stroke(curve { $0.move(to: from); $0.addLine(to: point(from.x + cos(a) * 34, from.y + sin(a) * 34)) }, RGBA(0.2, 0.1, 0.1, 0.2), 0.5)
            }
        }
        context.stroke(path, color.withAlpha(0.55), 0.5)
    }
}

extension RGBA {
    fileprivate func withAlpha(_ alpha: Double) -> RGBA { RGBA(red, green, blue, alpha) }
}
