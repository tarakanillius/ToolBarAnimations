import AppKit

/// A pen for pictures that come in pairs: the thing itself, and only its lamps on the second.
struct TrainPen {
    let context: CGContext
    let isLights: Bool

    func polygon(_ points: [(Double, Double)], _ color: RGBA) {
        guard !isLights else { return }
        context.setFillColor(color.cgColor)
        context.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        context.fillPath()
    }

    func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: RGBA) { polygon([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], color) }

    func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ color: RGBA) {
        guard !isLights else { return }
        context.setFillColor(color.cgColor)
        context.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry))
    }

    func line(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double, _ width: Double, _ color: RGBA) {
        guard !isLights else { return }
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.strokeLineSegments(between: [CGPoint(x: x0, y: y0), CGPoint(x: x1, y: y1)])
    }

    func window(_ x: Double, _ y: Double, _ w: Double = 2.2, _ h: Double = 2.8, frame: RGBA = RGBA(0.86, 0.82, 0.74)) {
        if isLights {
            context.setFillColor(RGBA.white.cgColor)
            context.fill(CGRect(x: x, y: y, width: w, height: h))
        } else {
            box(x - 0.4, y - 0.4, w + 0.8, h + 0.8, frame)
            box(x, y, w, h, RGBA(0.16, 0.20, 0.27))
        }
    }

    /// A box whose color runs from top to bottom, as on a rounded roof or a boiler.
    func barrel(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: RGBA, radius: Double = 0, shine: Double = 0.45) {
        guard !isLights else { return }
        let colors = [color.mixed(with: .white, shine * 0.5), color.mixed(with: .white, shine), color, color.mixed(with: .black, 0.5)].map(\.cgColor)
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, 0.2, 0.5, 1])!
        context.saveGState()
        context.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: min(radius, w / 2, h / 2), cornerHeight: min(radius, w / 2, h / 2), transform: nil))
        context.clip()
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: y), end: CGPoint(x: 0, y: y + h), options: [])
        context.restoreGState()
    }

    /// A lamp of its own color.
    func lamp(_ x: Double, _ y: Double, _ r: Double, _ color: RGBA) {
        context.setFillColor(color.cgColor)
        context.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
}
