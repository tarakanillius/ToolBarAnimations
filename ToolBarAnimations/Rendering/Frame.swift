import AppKit
import Metal
import simd

/// What every shader knows about the frame. Must match `FrameInfo` in Common.h.
struct FrameInfo {
    /// Pixels.
    var size: SIMD2<Float>
    /// Pointer in pixels; far outside the picture when there is none.
    var pointer: SIMD2<Float>
    /// Left and right edge of the camera housing in pixels, or 0, 0.
    var notch: SIMD2<Float>
    /// Pixels per point.
    var scale: Float
    /// Seconds since the scene started. Restarts from 0 every two hours to stay precise.
    var time: Float
    /// Where the frame starts in a picture that holds several. Set by `Pass`.
    var top: Float = 0
}

/// One frame being drawn. Things drawn later cover things drawn earlier.
@MainActor
struct Frame {
    let encoder: MTLRenderCommandEncoder
    fileprivate let scratch: Scratch

    init(encoder: MTLRenderCommandEncoder, scratch: Scratch) {
        self.encoder = encoder
        self.scratch = scratch
    }

    /// Runs a fragment shader over the whole picture. The shader finds `uniforms` in buffer 1
    /// and `data` in buffer 2.
    func shader<Uniforms>(_ fragment: String, _ uniforms: Uniforms, data: [Float] = []) {
        encoder.setRenderPipelineState(GPU.shared.pipeline(vertex: "fullVertex", fragment: fragment))
        withUnsafeBytes(of: uniforms) { encoder.setFragmentBytes($0.baseAddress!, length: max(16, MemoryLayout<Uniforms>.stride), index: 1) }
        if !data.isEmpty {
            let stored = scratch.store(data)
            encoder.setFragmentBuffer(stored.buffer, offset: stored.offset, index: 2)
        }
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }

    /// Draws discs, capsules, boxes, rings and glows.
    func shapes(_ shapes: [Shape]) {
        guard !shapes.isEmpty else { return }
        let stored = scratch.store(shapes)
        encoder.setRenderPipelineState(GPU.shared.pipeline(vertex: "shapeVertex", fragment: "shapeFragment"))
        encoder.setVertexBuffer(stored.buffer, offset: stored.offset, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: shapes.count)
    }

    /// Draws pictures from a sheet.
    func sprites(_ sheet: SpriteSheet, _ sprites: [Sprite]) {
        guard !sprites.isEmpty else { return }
        let stored = scratch.store(sprites)
        encoder.setRenderPipelineState(GPU.shared.pipeline(vertex: "spriteVertex", fragment: "spriteFragment"))
        encoder.setVertexBuffer(stored.buffer, offset: stored.offset, index: 1)
        encoder.setFragmentTexture(sheet.texture, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: sprites.count)
    }

    /// Draws `count` copies of a triangle strip whose shape comes from your own vertex shader.
    /// Both shaders find `uniforms` in buffer 1; the vertex shader finds `instances` in buffer 2.
    func instances<Uniforms>(vertex: String, fragment: String, _ instances: MTLBuffer, count: Int, vertexCount: Int, _ uniforms: Uniforms) {
        guard count > 0 else { return }
        encoder.setRenderPipelineState(GPU.shared.pipeline(vertex: vertex, fragment: fragment))
        withUnsafeBytes(of: uniforms) {
            let length = max(16, MemoryLayout<Uniforms>.stride)
            encoder.setVertexBytes($0.baseAddress!, length: length, index: 1)
            encoder.setFragmentBytes($0.baseAddress!, length: length, index: 1)
        }
        encoder.setVertexBuffer(instances, offset: 0, index: 2)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: vertexCount, instanceCount: count)
    }
}

/// A rounded box. With equal half sizes and a full radius it is a disc; with `softness` it glows.
/// Must match `Shape` in Shapes.metal.
struct Shape {
    var center: SIMD2<Float>
    var halfSize: SIMD2<Float>
    /// Premultiplied; see `RGBA.simd`. Alpha 0 adds light.
    var color: SIMD4<Float>
    /// Radians, clockwise.
    var rotation: Float = 0
    var radius: Float = 0
    /// Distance over which the edge fades out, in pixels. 0 is a crisp edge.
    var softness: Float = 0
    /// Above 0 draws only an outline of this width.
    var stroke: Float = 0

    static func disc(_ x: Float, _ y: Float, _ radius: Float, _ color: SIMD4<Float>) -> Shape {
        Shape(center: SIMD2(x, y), halfSize: SIMD2(radius, radius), color: color, radius: radius)
    }

    /// Light that fades out over `radius`.
    static func glow(_ x: Float, _ y: Float, _ radius: Float, _ color: SIMD4<Float>) -> Shape {
        Shape(center: SIMD2(x, y), halfSize: .zero, color: color, softness: radius)
    }

    static func ring(_ x: Float, _ y: Float, _ radius: Float, width: Float, _ color: SIMD4<Float>) -> Shape {
        Shape(center: SIMD2(x, y), halfSize: SIMD2(radius, radius), color: color, radius: radius, stroke: width)
    }

    /// A stroke with round ends.
    static func line(_ from: SIMD2<Float>, _ to: SIMD2<Float>, width: Float, _ color: SIMD4<Float>) -> Shape {
        let d = to - from, length = simd_length(d)
        return Shape(center: (from + to) / 2, halfSize: SIMD2((length + width) / 2, width / 2), color: color, rotation: atan2(d.y, d.x), radius: width / 2)
    }
}

/// One picture from a `SpriteSheet`. Must match `Sprite` in Shapes.metal.
struct Sprite {
    var center: SIMD2<Float>
    /// Half the size on screen in pixels. Negative values flip the picture.
    var halfSize: SIMD2<Float>
    /// Multiplies the picture's premultiplied color. Use (a, a, a, a) to fade it.
    var tint = SIMD4<Float>(repeating: 1)
    var rotation: Float = 0
    /// Which picture of the sheet; fractions are rounded down.
    var frame: Float = 0
    private var padding = SIMD2<Float>.zero

    init(center: SIMD2<Float>, halfSize: SIMD2<Float>, alpha: Float = 1, rotation: Float = 0, frame: Int = 0) {
        self.center = center
        self.halfSize = halfSize
        tint = SIMD4(repeating: alpha)
        self.rotation = rotation
        self.frame = Float(frame)
    }
}

/// Pictures of equal size, drawn once with Core Graphics: letters, leaves, frames of a wing beat.
@MainActor
final class SpriteSheet {
    let texture: MTLTexture
    let count: Int
    /// Size of one picture in pixels.
    let size: SIMD2<Float>
    var halfSize: SIMD2<Float> { size / 2 }

    /// `draw` gets the index and paints in pixels, origin at the top left and y pointing down.
    /// Leave a clear pixel around the edge so rotated pictures stay smooth.
    init(count: Int, width: Int, height: Int, draw: (CGContext, Int) -> Void) {
        self.count = count
        size = SIMD2(Float(width), Float(height))
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type2DArray
        descriptor.pixelFormat = .bgra8Unorm
        descriptor.width = width
        descriptor.height = height
        descriptor.arrayLength = count
        descriptor.mipmapLevelCount = max(1, Int(log2(Double(max(width, height)))))
        descriptor.usage = [.shaderRead, .renderTarget]
        texture = GPU.shared.device.makeTexture(descriptor: descriptor)!
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        for index in 0..<count {
            context.clear(CGRect(x: 0, y: 0, width: width, height: height))
            context.saveGState()
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            draw(context, index)
            context.restoreGState()
            texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, slice: index, withBytes: context.data!, bytesPerRow: width * 4, bytesPerImage: 0)
        }
        if texture.mipmapLevelCount > 1 {
            GPU.shared.batch { batch in
                let encoder = batch.commands.makeBlitCommandEncoder()!
                encoder.generateMipmaps(for: texture)
                encoder.endEncoding()
            }
        }
    }

    /// One picture per string, centered.
    convenience init(text: [String], font: NSFont, color: RGBA = .white) {
        let lines = text.map { CTLineCreateWithAttributedString(NSAttributedString(string: $0, attributes: [.font: font, .foregroundColor: NSColor(cgColor: color.cgColor)!])) }
        let widths = lines.map { CTLineGetTypographicBounds($0, nil, nil, nil) }
        let height = font.ascender - font.descender
        let width = Int((widths.max() ?? 1).rounded(.up)) + 4
        self.init(count: text.count, width: width, height: Int(height.rounded(.up)) + 4) { context, i in
            context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            context.textPosition = CGPoint(x: (CGFloat(width) - widths[i]) / 2, y: font.ascender + 2)
            CTLineDraw(lines[i], context)
        }
    }
}

extension RGBA {
    /// Premultiplied, ready for shaders and shapes.
    var simd: SIMD4<Float> { SIMD4(Float(red * alpha), Float(green * alpha), Float(blue * alpha), Float(alpha)) }

    func simd(alpha: Float) -> SIMD4<Float> { simd * alpha }

    /// Adds light instead of covering what is behind.
    func light(_ strength: Float = 1) -> SIMD4<Float> { SIMD4(simd.x, simd.y, simd.z, 0) * strength }
}
