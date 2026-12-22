import AppKit

/// Hand drawn pictures: cars, people and neon signs. Drawn at two pixels per unit.
@MainActor
enum CityArt {
    // MARK: Cars

    nonisolated static let bus = 9
    nonisolated static let carLengths: [Float] = [23, 23, 21, 24, 22, 26, 23, 20, 27, 42]
    /// Units covered by a car picture; the wheels stand on its lower edge, minus one.
    static let carSize = SIMD2<Float>(48, 18)

    static func cars() -> SpriteSheet {
        let paints: [RGBA] = [
            RGBA(0.62, 0.10, 0.10), RGBA(0.80, 0.81, 0.83), RGBA(0.13, 0.24, 0.42), RGBA(0.95, 0.70, 0.12), RGBA(0.12, 0.13, 0.15),
            RGBA(0.86, 0.86, 0.82), RGBA(0.95, 0.70, 0.12), RGBA(0.20, 0.42, 0.36), RGBA(0.36, 0.40, 0.46), RGBA(0.72, 0.20, 0.16),
        ]
        return SpriteSheet(count: paints.count, width: 96, height: 36) { context, i in
            context.scaleBy(x: 2, y: 2)
            let length = CGFloat(carLengths[i]), left = 24 - length / 2, paint = paints[i]
            let dark = paint.mixed(with: .black, 0.55).cgColor, light = paint.mixed(with: .white, 0.35).cgColor
            let glass = CGColor(srgbRed: 0.10, green: 0.14, blue: 0.19, alpha: 1), shine = CGColor(srgbRed: 0.45, green: 0.55, blue: 0.65, alpha: 1)
            let body = CGMutablePath()
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: CGColor, radius: CGFloat = 0) {
                context.setFillColor(color)
                context.addPath(CGPath(roundedRect: CGRect(x: left + x, y: y, width: w, height: h), cornerWidth: radius, cornerHeight: radius, transform: nil))
                context.fillPath()
            }
            // Shadow under the car.
            box(0.5, 15.4, length - 1, 1.8, CGColor(gray: 0, alpha: 0.5), radius: 0.9)
            switch i {
            case 9:
                box(0, 2.5, length, 12.5, paint.cgColor, radius: 1.4)
                box(0, 2.5, length, 1.2, light, radius: 0.6)
                box(0, 11.5, length, 3.5, dark, radius: 1)
                box(1.5, 4.8, length - 3, 4.6, glass, radius: 0.6)
                for x in stride(from: 6.5, to: length - 4, by: 6) { box(x, 4.8, 0.7, 4.6, paint.cgColor) }
                for x in stride(from: 3, to: length - 3, by: 6) where Int(x) % 4 != 1 { box(x, 6.6, 1.8, 2.8, CGColor(srgbRed: 0.9, green: 0.72, blue: 0.5, alpha: 0.75), radius: 0.8) }
            case 5, 8:
                // Van.
                body.move(to: CGPoint(x: left, y: 14.6))
                body.addLine(to: CGPoint(x: left, y: 4.4))
                body.addQuadCurve(to: CGPoint(x: left + 1.4, y: 3.4), control: CGPoint(x: left, y: 3.4))
                body.addLine(to: CGPoint(x: left + length * 0.72, y: 3.4))
                body.addLine(to: CGPoint(x: left + length * 0.86, y: 8.6))
                body.addQuadCurve(to: CGPoint(x: left + length, y: 10.6), control: CGPoint(x: left + length, y: 8.8))
                body.addLine(to: CGPoint(x: left + length, y: 14.6))
                body.closeSubpath()
                fill(context, body, light, paint.cgColor, dark, 3.4, 14.6)
                context.setFillColor(glass)
                context.addLines(between: [CGPoint(x: left + length * 0.60, y: 4.6), CGPoint(x: left + length * 0.71, y: 4.6), CGPoint(x: left + length * 0.82, y: 8.6), CGPoint(x: left + length * 0.60, y: 8.6)])
                context.fillPath()
                box(length * 0.56, 4, 0.5, 9.5, dark)
            default:
                // Sedans and small cars differ in the shape of the cabin.
                let isShort = length < 22, back: CGFloat = isShort ? 0.02 : 0.14, roof: CGFloat = isShort ? 4.4 : 5
                body.move(to: CGPoint(x: left, y: 14.4))
                body.addLine(to: CGPoint(x: left + 0.2, y: 10.2))
                body.addQuadCurve(to: CGPoint(x: left + length * back + 1, y: 9), control: CGPoint(x: left + 0.4, y: 9.2))
                body.addLine(to: CGPoint(x: left + length * (back + 0.13), y: roof + 0.4))
                body.addQuadCurve(to: CGPoint(x: left + length * (back + 0.2), y: roof), control: CGPoint(x: left + length * (back + 0.15), y: roof))
                body.addLine(to: CGPoint(x: left + length * 0.58, y: roof))
                body.addQuadCurve(to: CGPoint(x: left + length * 0.74, y: 9), control: CGPoint(x: left + length * 0.64, y: roof))
                body.addQuadCurve(to: CGPoint(x: left + length, y: 11), control: CGPoint(x: left + length * 0.98, y: 9.2))
                body.addLine(to: CGPoint(x: left + length, y: 14.4))
                body.closeSubpath()
                fill(context, body, light, paint.cgColor, dark, roof, 14.4)
                context.setFillColor(glass)
                context.addLines(between: [CGPoint(x: left + length * (back + 0.09), y: 8.9), CGPoint(x: left + length * (back + 0.19), y: roof + 0.9), CGPoint(x: left + length * 0.57, y: roof + 0.9), CGPoint(x: left + length * 0.69, y: 8.9)])
                context.fillPath()
                box(length * 0.42, roof + 0.6, 0.7, 8, paint.cgColor)
                context.setStrokeColor(shine)
                context.setLineWidth(0.5)
                context.strokeLineSegments(between: [CGPoint(x: left + length * 0.58, y: roof + 1.3), CGPoint(x: left + length * 0.67, y: 8.4)])
                if i == 3 || i == 6 {
                    box(length * 0.40, roof - 1.3, 4, 1.5, CGColor(srgbRed: 1, green: 0.95, blue: 0.7, alpha: 1), radius: 0.5)
                    for x in stride(from: 0, to: length * 0.7, by: 1.6) { box(3 + x, 10.6 + (Int(x / 1.6) % 2 == 0 ? 0 : 0.8), 0.8, 0.8, CGColor(gray: 0.06, alpha: 1)) }
                }
            }
            box(0, 11, 0.9, 1.7, CGColor(srgbRed: 0.8, green: 0.08, blue: 0.06, alpha: 1))
            box(length - 1, 11, 1, 1.6, CGColor(srgbRed: 1, green: 0.96, blue: 0.85, alpha: 1))
            for x in [length * 0.19, length * 0.81] {
                context.setFillColor(CGColor(gray: 0.03, alpha: 1))
                context.fillEllipse(in: CGRect(x: left + x - 2.3, y: 12, width: 4.6, height: 4.6))
                context.setFillColor(CGColor(gray: 0.5, alpha: 1))
                context.fillEllipse(in: CGRect(x: left + x - 1.1, y: 13.2, width: 2.2, height: 2.2))
            }
        }
    }

    private static func fill(_ context: CGContext, _ path: CGPath, _ top: CGColor, _ middle: CGColor, _ bottom: CGColor, _ from: CGFloat, _ to: CGFloat) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [top, middle, middle, bottom] as CFArray, locations: [0, 0.25, 0.6, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to), options: [])
        context.restoreGState()
    }

    // MARK: People

    nonisolated static let people = 7
    static let steps = 4
    static let personSize = SIMD2<Float>(12, 15)

    static func walkers(umbrellas: Bool) -> SpriteSheet {
        let coats: [RGBA] = [
            RGBA(0.62, 0.20, 0.18), RGBA(0.16, 0.20, 0.30), RGBA(0.72, 0.62, 0.44), RGBA(0.20, 0.38, 0.40),
            RGBA(0.12, 0.12, 0.13), RGBA(0.50, 0.34, 0.52), RGBA(0.80, 0.80, 0.78),
        ]
        return SpriteSheet(count: people * steps, width: 24, height: 30) { context, i in
            let look = i / steps, swing = [1.0, 0.25, -0.8, 0.2][i % steps], bob = i % 2 == 0 ? 0.0 : -0.35
            context.scaleBy(x: 2, y: 2)
            context.setLineCap(.round)
            func line(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ width: CGFloat, _ color: RGBA) {
                context.setStrokeColor(color.cgColor)
                context.setLineWidth(width)
                context.strokeLineSegments(between: [CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y1)])
            }
            let trousers = RGBA(0.13, 0.14, 0.19), skin = [RGBA(0.86, 0.66, 0.52), RGBA(0.52, 0.34, 0.24), RGBA(0.72, 0.52, 0.38)][look % 3]
            line(6, 10.6 + bob, 6 - 1.4 * swing, 13.8, 1.1, trousers.mixed(with: .black, 0.3))
            line(6, 10.6 + bob, 6 + 1.5 * swing, 13.8, 1.1, trousers)
            line(6, 7.8 + bob, 6, 10.4 + bob, 2.5, coats[look])
            line(6, 7.8 + bob, 6 - 1.3 * swing, 9.9 + bob, 0.9, coats[look].mixed(with: .black, 0.3))
            context.setFillColor(skin.cgColor)
            context.fillEllipse(in: CGRect(x: 5, y: 4.3 + bob, width: 2.1, height: 2.3))
            context.setFillColor(CGColor(srgbRed: 0.16, green: 0.10, blue: 0.08, alpha: 1))
            context.fillEllipse(in: CGRect(x: 4.8, y: 4 + bob, width: 2.2, height: 1.4))
            if umbrellas, look % 4 != 3 {
                let cloth = coats[(look + 3) % coats.count].mixed(with: .white, 0.12)
                line(6.6, 2.4 + bob, 6.9, 8.6 + bob, 0.4, RGBA(0.3, 0.3, 0.32))
                context.setFillColor(cloth.cgColor)
                context.addArc(center: CGPoint(x: 6.5, y: 4.6 + bob), radius: 4.4, startAngle: .pi, endAngle: 0, clockwise: false)
                context.closePath()
                context.fillPath()
                line(2.6, 4.2 + bob, 6.4, 0.8 + bob, 0.4, cloth.mixed(with: .white, 0.4))
            }
        }
    }

    // MARK: Neon

    static let neonColors: [RGBA] = [
        RGBA(1, 0.18, 0.42), RGBA(0.15, 0.85, 1), RGBA(1, 0.62, 0.12), RGBA(0.35, 1, 0.55), RGBA(0.72, 0.35, 1), RGBA(1, 0.3, 0.85), RGBA(0.25, 0.5, 1),
    ]
    static let tallSigns = 7, wideSigns = 11
    /// Units covered by a sign picture.
    static let signSize: Float = 32

    static func signColor(_ sign: Int) -> RGBA { neonColors[(sign * 3 + sign / 7) % neonColors.count] }

    /// Two pictures per sign: everything lit, and the other half of its blinking.
    static func neon() -> SpriteSheet {
        SpriteSheet(count: (tallSigns + wideSigns) * 2, width: 64, height: 64) { context, i in
            let sign = i / 2, isSecond = i % 2 == 1
            context.scaleBy(x: 2, y: 2)
            context.translateBy(x: 16, y: 16)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            let main = signColor(sign), other = neonColors[(sign * 3 + sign / 7 + 2) % neonColors.count]
            if sign < tallSigns { drawTall(sign, context, main, other, isSecond) } else { drawWide(sign - tallSigns, context, main, other, isSecond) }
        }
    }

    /// A glass tube: a wide soft light, the color, and a white-hot core.
    private static func tube(_ context: CGContext, _ color: RGBA, width: CGFloat = 1, isLit: Bool = true, _ path: CGPath) {
        guard isLit else {
            context.addPath(path)
            context.setStrokeColor(color.mixed(with: .black, 0.75).cgColor)
            context.setLineWidth(width)
            context.strokePath()
            return
        }
        for (wide, alpha) in [(5.0, 0.10), (3.0, 0.2)] {
            context.addPath(path)
            context.setStrokeColor(RGBA(color.red, color.green, color.blue, alpha).cgColor)
            context.setLineWidth(width + wide)
            context.strokePath()
        }
        context.addPath(path)
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width * 1.25)
        context.strokePath()
        context.addPath(path)
        context.setStrokeColor(color.mixed(with: .white, 0.72).cgColor)
        context.setLineWidth(width * 0.5)
        context.strokePath()
    }

    private static func lines(_ points: [(Double, Double)], closed: Bool = false) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        if closed { path.closeSubpath() }
        return path
    }

    private static func letters(_ context: CGContext, _ text: String, _ color: RGBA, size: CGFloat, at center: CGPoint, stacked: Bool, isLit: Bool = true) {
        let font = NSFont.systemFont(ofSize: size, weight: .semibold), all = CGMutablePath()
        var offset: CGFloat = 0
        for letter in text {
            var glyph = CGGlyph(0), character = Array(String(letter).utf16)[0]
            CTFontGetGlyphsForCharacters(font, &character, &glyph, 1)
            guard let outline = CTFontCreatePathForGlyph(font, glyph, nil) else { continue }
            let box = outline.boundingBox
            let place = stacked ? CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -box.midX, ty: offset + box.height) : CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: offset - box.minX, ty: box.height / 2)
            all.addPath(outline, transform: place)
            offset += stacked ? box.height + size * 0.22 : box.width + size * 0.14
        }
        var move = CGAffineTransform(translationX: center.x - all.boundingBox.midX, y: center.y - all.boundingBox.midY)
        tube(context, color, width: 0.55, isLit: isLit, all.copy(using: &move)!)
    }

    private static func drawTall(_ kind: Int, _ context: CGContext, _ main: RGBA, _ other: RGBA, _ isSecond: Bool) {
        let frame = CGPath(roundedRect: CGRect(x: -3.6, y: -12.5, width: 7.2, height: 25), cornerWidth: 1.6, cornerHeight: 1.6, transform: nil)
        context.setFillColor(CGColor(srgbRed: 0.03, green: 0.03, blue: 0.05, alpha: 0.85))
        context.addPath(frame)
        context.fillPath()
        switch kind {
        case 0, 1, 2:
            tube(context, other, width: 0.7, frame)
            letters(context, ["HOTEL", "BAR", "JAZZ"][kind], main, size: [4.6, 6.8, 5.6][kind], at: .zero, stacked: true, isLit: kind != 1 || !isSecond)
        case 3:
            // Arrow with running lights.
            tube(context, main, width: 1, lines([(0, -11), (0, 5)]))
            tube(context, main, width: 1, lines([(-2.6, 5), (0, 10), (2.6, 5)]))
            for i in 0..<6 where (i + (isSecond ? 1 : 0)) % 2 == 0 {
                context.setFillColor(other.mixed(with: .white, 0.5).cgColor)
                context.fillEllipse(in: CGRect(x: -2.9, y: -10 + Double(i) * 2.8, width: 1.1, height: 1.1))
                context.fillEllipse(in: CGRect(x: 1.9, y: -10 + Double(i) * 2.8, width: 1.1, height: 1.1))
            }
        case 4:
            // Stack of abstract characters.
            tube(context, main, width: 0.7, frame)
            for (i, strokes) in [[[(-2.0, -9.0), (2.0, -9.0)], [(0, -9.8), (0, -5.0)], [(-2, -5), (1.8, -6.4)]], [[(-2, -2), (2, -2)], [(-2, 0), (2, 0)], [(-1, -3), (-1.6, 2)], [(1, -3), (1.4, 2)]], [[(-2, 5), (2, 5), (1.4, 9)], [(-0.4, 5), (-2, 9.6)]]].enumerated() {
                for stroke in strokes { tube(context, other, width: 0.6, isLit: !(isSecond && i == 1), lines(stroke)) }
            }
        case 5:
            // Glass with an olive.
            tube(context, main, width: 0.8, lines([(-3, -8), (3, -8), (0, -2)], closed: true))
            tube(context, main, width: 0.8, lines([(0, -2), (0, 5)]))
            tube(context, main, width: 0.8, lines([(-2.4, 5), (2.4, 5)]))
            tube(context, other, width: 0.8, isLit: !isSecond, CGPath(ellipseIn: CGRect(x: -0.8, y: -7, width: 1.8, height: 1.8), transform: nil))
        default:
            // Chevrons that climb.
            for i in 0..<5 { tube(context, i % 2 == (isSecond ? 1 : 0) ? main : other, width: 0.9, lines([(-2.4, -7 + Double(i) * 4.2), (0, -9.6 + Double(i) * 4.2), (2.4, -7 + Double(i) * 4.2)])) }
        }
    }

    private static func drawWide(_ kind: Int, _ context: CGContext, _ main: RGBA, _ other: RGBA, _ isSecond: Bool) {
        switch kind {
        case 0...4:
            let words = ["CAFE", "24H", "OPEN", "CLUB", "NOODLES"]
            let path = CGPath(roundedRect: CGRect(x: -11, y: -4.4, width: 22, height: 8.8), cornerWidth: 2.4, cornerHeight: 2.4, transform: nil)
            context.setFillColor(CGColor(srgbRed: 0.03, green: 0.03, blue: 0.05, alpha: 0.8))
            context.addPath(path)
            context.fillPath()
            tube(context, other, width: 0.6, isLit: kind != 2 || !isSecond, path)
            letters(context, words[kind], main, size: kind == 4 ? 4.4 : 6.4, at: .zero, stacked: false)
        case 5:
            // Cup with steam.
            tube(context, main, width: 0.8, lines([(-4, -1), (3, -1), (2.2, 4), (-3.2, 4)], closed: true))
            tube(context, main, width: 0.8, CGPath(ellipseIn: CGRect(x: 2.4, y: -0.4, width: 3, height: 2.8), transform: nil))
            for x in [-2.0, 0.5] { tube(context, other, width: 0.6, isLit: !isSecond || x > 0, lines([(x, -2.4), (x + 0.8, -3.6), (x, -4.8)])) }
        case 6:
            let heart = CGMutablePath()
            heart.move(to: CGPoint(x: 0, y: 4.6))
            heart.addCurve(to: CGPoint(x: 0, y: -2.4), control1: CGPoint(x: -8.6, y: -1.4), control2: CGPoint(x: -3.4, y: -6.6))
            heart.addCurve(to: CGPoint(x: 0, y: 4.6), control1: CGPoint(x: 3.4, y: -6.6), control2: CGPoint(x: 8.6, y: -1.4))
            tube(context, main, width: isSecond ? 0.7 : 1.1, heart)
        case 7:
            // Star.
            let points = (0..<10).map { i -> (Double, Double) in
                let a = Double(i) * .pi / 5 - .pi / 2, r = i % 2 == 0 ? 5.4 : 2.3
                return (cos(a) * r, sin(a) * r)
            }
            tube(context, isSecond ? other : main, width: 0.9, lines(points, closed: true))
        case 8:
            // Waves.
            for row in 0..<2 {
                tube(context, row == 0 ? main : other, width: 0.9, lines((0...16).map { (Double($0) - 8, sin(Double($0) * 0.8 + (isSecond ? 1.6 : 0)) * 1.4 + Double(row) * 4 - 2) }))
            }
        case 9:
            // Crescent moon and a star.
            let moon = CGMutablePath()
            moon.addArc(center: .zero, radius: 4.6, startAngle: 0.7, endAngle: 5.6, clockwise: false)
            moon.addArc(center: CGPoint(x: 2.6, y: 0), radius: 3.2, startAngle: 5.3, endAngle: 1, clockwise: true)
            moon.closeSubpath()
            tube(context, main, width: 0.9, moon)
            tube(context, other, width: 0.7, isLit: !isSecond, lines([(5.6, -2), (5.6, 2)]))
            tube(context, other, width: 0.7, isLit: !isSecond, lines([(3.6, 0), (7.6, 0)]))
        default:
            // Notes.
            tube(context, main, width: 0.9, lines([(-2.6, 3.4), (-2.6, -4), (3.4, -5.2), (3.4, 2.2)]))
            for x in [-3.8, 2.2] { tube(context, other, width: 1.1, CGPath(ellipseIn: CGRect(x: x, y: x < 0 ? 2.6 : 1.4, width: 1.8, height: 1.4), transform: nil)) }
        }
    }
}
