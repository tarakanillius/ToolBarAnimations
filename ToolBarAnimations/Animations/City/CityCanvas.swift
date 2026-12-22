import simd

/// Two pictures of the same size painted together: the walls, and the lights that can be
/// switched on in them. Painting pixels directly is far quicker than Core Graphics for the
/// tens of thousands of windows a skyline has.
final class CityCanvas {
    typealias Color = SIMD3<Float>

    /// What a lit pixel belongs to. Must match City.metal.
    enum Lamp: UInt32 { case window = 255, shop = 200, screen = 150, always = 100, bulb = 60 }

    let width: Int, height: Int
    let walls: UnsafeMutablePointer<UInt32>
    let lights: UnsafeMutablePointer<UInt32>

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        walls = .allocate(capacity: width * height)
        lights = .allocate(capacity: width * height)
        walls.initialize(repeating: 0, count: width * height)
        lights.initialize(repeating: 0, count: width * height)
    }

    deinit {
        walls.deallocate()
        lights.deallocate()
    }

    /// `c` is premultiplied.
    private static func pack(_ c: Color, _ alpha: Float = 1) -> UInt32 {
        let v = simd_clamp(c, .zero, .one) * 255
        return UInt32(alpha * 255) << 24 | UInt32(v.x) << 16 | UInt32(v.y) << 8 | UInt32(v.z)
    }

    private func clip(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> (Range<Int>, Range<Int>)? {
        let x0 = max(0, x), x1 = min(width, x + w), y0 = max(0, y), y1 = min(height, y + h)
        return x0 < x1 && y0 < y1 ? (x0..<x1, y0..<y1) : nil
    }

    func fill(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Color) {
        guard let (xs, ys) = clip(x, y, w, h) else { return }
        let value = Self.pack(color)
        for row in ys { for column in xs {
            walls[row * width + column] = value
            lights[row * width + column] = 0
        } }
    }

    /// Multiplies what is already painted, for shade and highlights.
    func shade(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ amount: Float) {
        guard let (xs, ys) = clip(x, y, w, h) else { return }
        for row in ys { for column in xs {
            let old = walls[row * width + column]
            guard old >> 24 > 0 else { continue }
            let c = Color(Float(old >> 16 & 255), Float(old >> 8 & 255), Float(old & 255)) / 255
            walls[row * width + column] = Self.pack(c * amount, Float(old >> 24) / 255)
        } }
    }

    /// A pane that can light up. Panes with the same `id` switch together; `tone` picks the color.
    func pane(_ x: Int, _ y: Int, _ w: Int, _ h: Int, id: UInt32, tone: Float, _ lamp: Lamp = .window, glass: Color? = nil) {
        guard let (xs, ys) = clip(x, y, w, h) else { return }
        let value = (id >> 8 & 255) << 24 | lamp.rawValue << 16 | (id & 255) << 8 | UInt32(tone * 255)
        for row in ys { for column in xs {
            if let glass { walls[row * width + column] = Self.pack(glass) }
            lights[row * width + column] = value
        } }
    }

    /// Paints any shape; `distance` is negative inside.
    func shape(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float, _ color: Color, _ distance: (SIMD2<Float>) -> Float) {
        guard let (xs, ys) = clip(Int(x0) - 1, Int(y0) - 1, Int(x1 - x0) + 4, Int(y1 - y0) + 4) else { return }
        for row in ys { for column in xs {
            let alpha = simd_clamp(0.5 - distance(SIMD2(Float(column) + 0.5, Float(row) + 0.5)), 0, 1)
            guard alpha > 0.02 else { continue }
            let old = walls[row * width + column], a = Float(old >> 24) / 255
            let under = Color(Float(old >> 16 & 255), Float(old >> 8 & 255), Float(old & 255)) / 255
            let total = alpha + a * (1 - alpha)
            walls[row * width + column] = Self.pack(color * alpha + under * (1 - alpha), total)
            if alpha > 0.5 { lights[row * width + column] = 0 }
        } }
    }

    func line(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ lineWidth: Float, _ color: Color) {
        let d = b - a, square = max(1e-4, simd_length_squared(d))
        shape(min(a.x, b.x) - lineWidth, min(a.y, b.y) - lineWidth, max(a.x, b.x) + lineWidth, max(a.y, b.y) + lineWidth, color) { p in
            simd_length(p - a - d * simd_clamp(simd_dot(p - a, d) / square, 0, 1)) - lineWidth / 2
        }
    }

    func disc(_ x: Float, _ y: Float, _ rx: Float, _ ry: Float, _ color: Color) {
        shape(x - rx, y - ry, x + rx, y + ry, color) { p in (simd_length((p - SIMD2(x, y)) / SIMD2(rx, ry)) - 1) * min(rx, ry) }
    }

    /// Triangle or trapezoid standing on `base`.
    func roof(_ x: Float, _ top: Float, _ halfTop: Float, _ base: Float, _ halfBase: Float, _ color: Color) {
        shape(x - max(halfTop, halfBase), top, x + max(halfTop, halfBase), base, color) { p in
            let t = (p.y - top) / max(0.1, base - top)
            return max(abs(p.x - x) - (halfTop + (halfBase - halfTop) * t), top - p.y, p.y - base)
        }
    }
}
