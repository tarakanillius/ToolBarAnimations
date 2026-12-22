import CoreGraphics
import Foundation

extension RainPainter {
    /// Someone hurrying home under an umbrella; faces right, feet at (15, 35).
    static func walker(_ context: CGContext, step: Double, coat: Int, _ settings: RainSettings) {
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let canopy = [RGBA(0.78, 0.13, 0.16), RGBA(0.12, 0.14, 0.2), RGBA(0.95, 0.66, 0.12), RGBA(0.1, 0.42, 0.55)][coat]
        let cloth = [RGBA(0.13, 0.14, 0.2), RGBA(0.32, 0.25, 0.2), RGBA(0.1, 0.17, 0.22), RGBA(0.22, 0.2, 0.26)][coat], skin = RGBA(0.72, 0.52, 0.42)
        let swing = sin(step * 2 * .pi), bob = abs(cos(step * 2 * .pi)) * 0.7
        func line(_ points: [(Double, Double)], _ width: Double, _ color: RGBA) {
            context.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
            context.setStrokeColor(color.cgColor)
            context.setLineWidth(width)
            context.strokePath()
        }
        for side in [-1.0, 1] {
            let s = swing * side, knee = (15 + s * 2 + 0.8, 29.4 - bob * 0.5), foot = (15 + s * 4.2, 34.4 - max(0, -s * cos(step * 2 * .pi) * side) * 1.4)
            line([(15, 24.5 - bob), knee, foot, (foot.0 + 1.4, foot.1)], 1.7, side < 0 ? cloth.mixed(with: .black, 0.5) : cloth.mixed(with: .black, 0.25))
        }
        // Coat with a light edge towards the lamps.
        let body = CGMutablePath()
        body.move(to: CGPoint(x: 13.4, y: 15.6 - bob))
        body.addQuadCurve(to: CGPoint(x: 11.6, y: 27.4 - bob), control: CGPoint(x: 11.6, y: 20))
        body.addLine(to: CGPoint(x: 18.6, y: 27.4 - bob))
        body.addQuadCurve(to: CGPoint(x: 16.8, y: 15.6 - bob), control: CGPoint(x: 18.4, y: 20))
        body.closeSubpath()
        context.addPath(body)
        context.setFillColor(cloth.cgColor)
        context.fillPath()
        line([(13.2, 16.4 - bob), (11.8, 26.8 - bob)], 0.5, cloth.mixed(with: settings.light, 0.6))
        context.setFillColor(skin.cgColor)
        context.fillEllipse(in: CGRect(x: 13.4, y: 11.2 - bob, width: 3.9, height: 4.3))
        context.setFillColor(RGBA(0.1, 0.07, 0.06).cgColor)
        context.fillEllipse(in: CGRect(x: 12.9, y: 10.7 - bob, width: 3.6, height: 3))
        line([(14.6, 17.6 - bob), (17.6, 20.2 - bob), (18.6, 16.6 - bob)], 1.3, cloth.mixed(with: .white, 0.08))
        line([(18.6, 17 - bob), (17, 3 - bob)], 0.6, RGBA(0.2, 0.2, 0.22))
        let dome = CGMutablePath()
        dome.move(to: CGPoint(x: 5.4, y: 9.4 - bob))
        dome.addCurve(to: CGPoint(x: 27.4, y: 7.6 - bob), control1: CGPoint(x: 7.4, y: -0.8), control2: CGPoint(x: 23.4, y: -1.8))
        for i in 0..<4 { dome.addQuadCurve(to: CGPoint(x: 27.4 - Double(i + 1) * 5.5, y: 7.6 - bob + Double(i + 1) * 0.45), control: CGPoint(x: 27.4 - Double(i) * 5.5 - 2.75, y: 6 - bob + Double(i) * 0.45)) }
        context.saveGState()
        context.addPath(dome)
        context.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [canopy.mixed(with: .white, 0.4).cgColor, canopy.cgColor, canopy.mixed(with: .black, 0.45).cgColor] as CFArray, locations: nil)!
        context.drawLinearGradient(gradient, start: CGPoint(x: 11, y: 0), end: CGPoint(x: 22, y: 11), options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
        for x in [11.0, 16.5, 22] { line([(16.6, 1.2 - bob), (x, 9.6 - bob)], 0.35, canopy.mixed(with: .black, 0.4)) }
        context.restoreGState()
    }

    /// The umbrella that follows the pointer; the tip is at (36, 4).
    static func openUmbrella(_ context: CGContext) {
        context.setLineCap(.round)
        let red = RGBA(0.86, 0.16, 0.2)
        context.setStrokeColor(RGBA(0.78, 0.8, 0.84).cgColor)
        context.setLineWidth(1.4)
        context.move(to: CGPoint(x: 36, y: 3))
        context.addLine(to: CGPoint(x: 36, y: 46))
        context.strokePath()
        context.setStrokeColor(RGBA(0.5, 0.3, 0.17).cgColor)
        context.setLineWidth(2.4)
        context.move(to: CGPoint(x: 36, y: 41))
        context.addLine(to: CGPoint(x: 36, y: 48))
        context.addArc(center: CGPoint(x: 39.4, y: 48), radius: 3.4, startAngle: .pi, endAngle: 0.1, clockwise: true)
        context.strokePath()
        // Eight panels; the ones that face the light are brighter.
        let ribs = [2.0, 11.5, 24, 36, 48, 60.5, 70]
        for i in 0..<6 {
            let a = ribs[i], b = ribs[i + 1]
            func rim(_ x: Double) -> Double { 26 - 3.4 * (1 - pow((x - 36) / 34, 2)) }
            let panel = CGMutablePath()
            panel.move(to: CGPoint(x: 36, y: 6))
            panel.addQuadCurve(to: CGPoint(x: a, y: rim(a)), control: CGPoint(x: 36 + (a - 36) * 0.8, y: 6.5))
            panel.addQuadCurve(to: CGPoint(x: b, y: rim(b)), control: CGPoint(x: (a + b) / 2, y: rim((a + b) / 2) - 4))
            panel.addQuadCurve(to: CGPoint(x: 36, y: 6), control: CGPoint(x: 36 + (b - 36) * 0.8, y: 6.5))
            let light = [0.1, 0.32, 0.42, 0.22, 0.05, 0][i], dark = [0.3, 0.12, 0.05, 0.16, 0.32, 0.48][i]
            context.saveGState()
            context.addPath(panel)
            context.clip()
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [red.mixed(with: .white, light).cgColor, red.mixed(with: .black, dark + 0.12).cgColor] as CFArray, locations: nil)!
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 6), end: CGPoint(x: 0, y: 27), options: [])
            context.restoreGState()
            context.addPath(panel)
            context.setStrokeColor(RGBA(0.3, 0.02, 0.06, 0.6).cgColor)
            context.setLineWidth(0.6)
            context.strokePath()
        }
        // Wet shine.
        context.setStrokeColor(RGBA(1, 1, 1, 0.55).cgColor)
        context.setLineWidth(1.2)
        context.move(to: CGPoint(x: 15, y: 15))
        context.addQuadCurve(to: CGPoint(x: 29, y: 8.6), control: CGPoint(x: 21, y: 10))
        context.strokePath()
    }
}
