import CoreGraphics
import Metal

/// Core Graphics helpers for painting sprite sheets.
extension CGContext {
    /// Fills a shape with a gradient that runs from one point to another.
    func fill(_ path: CGPath, _ colors: [RGBA], from start: CGPoint, to end: CGPoint) {
        saveGState()
        addPath(path)
        clip()
        drawLinearGradient(Self.gradient(colors), start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        restoreGState()
    }

    /// Fills a shape with a gradient that runs outwards from a point.
    func fill(_ path: CGPath, _ colors: [RGBA], around center: CGPoint, radius: CGFloat) {
        saveGState()
        addPath(path)
        clip()
        drawRadialGradient(Self.gradient(colors), startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: .drawsAfterEndLocation)
        restoreGState()
    }

    func stroke(_ path: CGPath, _ color: RGBA, width: CGFloat) {
        addPath(path)
        setStrokeColor(color.cgColor)
        setLineWidth(width)
        strokePath()
    }

    func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: RGBA) {
        setFillColor(color.cgColor)
        fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private static func gradient(_ colors: [RGBA]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors.map(\.cgColor) as CFArray, locations: nil)!
    }
}

extension CGPath {
    static func make(_ build: (CGMutablePath) -> Void) -> CGPath {
        let path = CGMutablePath()
        build(path)
        return path
    }
}

extension RGBA {
    func darker(_ amount: Double) -> RGBA { mixed(with: RGBA(0, 0, 0, alpha), amount) }
    func lighter(_ amount: Double) -> RGBA { mixed(with: RGBA(1, 1, 1, alpha), amount) }
    func faded(_ amount: Double) -> RGBA { RGBA(red, green, blue, alpha * amount) }
}

extension Frame {
    /// Like `instances`, but for a few things that move on the CPU. The items are copied into
    /// the frame, at most 4 KB at a time. The fragment shader finds `sheet` in texture 0.
    func moving<Item, Uniforms>(vertex: String, fragment: String, _ items: [Item], vertexCount: Int, _ uniforms: Uniforms, sheet: SpriteSheet? = nil) {
        guard !items.isEmpty else { return }
        encoder.setRenderPipelineState(GPU.shared.pipeline(vertex: vertex, fragment: fragment))
        withUnsafeBytes(of: uniforms) {
            let length = max(16, MemoryLayout<Uniforms>.stride)
            encoder.setVertexBytes($0.baseAddress!, length: length, index: 1)
            encoder.setFragmentBytes($0.baseAddress!, length: length, index: 1)
        }
        if let sheet { encoder.setFragmentTexture(sheet.texture, index: 0) }
        let stride = MemoryLayout<Item>.stride, most = 4_096 / stride
        items.withUnsafeBytes { bytes in
            for first in Swift.stride(from: 0, to: items.count, by: most) {
                let count = min(most, items.count - first)
                encoder.setVertexBytes(bytes.baseAddress! + first * stride, length: count * stride, index: 2)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: vertexCount, instanceCount: count)
            }
        }
    }
}
