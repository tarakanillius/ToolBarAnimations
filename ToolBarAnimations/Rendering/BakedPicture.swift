import Metal
import simd

/// A picture the GPU paints once, for detail that is too costly to paint every frame.
@MainActor
final class BakedPicture {
    let texture: MTLTexture

    init(width: Float, height: Float, scale: Float, draw: (Frame) -> Void) {
        // Metal cannot make textures wider than 16384 pixels.
        let width = max(1, min(16_384, width.rounded(.up))), height = max(1, min(16_384, height.rounded(.up)))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(width), height: Int(height), mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        texture = GPU.shared.device.makeTexture(descriptor: descriptor)!
        let info = FrameInfo(size: SIMD2(width, height), pointer: SIMD2(repeating: -1e5), notch: .zero, scale: scale, time: 0)
        // Later batches wait for this one by themselves.
        GPU.shared.batch { $0.draw(into: texture, info: info, draw) }
    }

    /// Scenery for the whole bar, painted by one shader.
    convenience init<Uniforms>(_ fragment: String, _ uniforms: Uniforms, layout: Layout) {
        self.init(width: layout.width, height: layout.height, scale: layout.scale) { $0.shader(fragment, uniforms) }
    }

    /// Runs a shader that finds the picture in texture 0 and adds what is alive.
    func draw<Uniforms>(in frame: Frame, with fragment: String, _ uniforms: Uniforms) {
        frame.bind(self)
        frame.shader(fragment, uniforms)
    }
}

extension Frame {
    /// Makes baked pictures visible to the next fragment shaders, starting at texture 0.
    func bind(_ pictures: BakedPicture?...) {
        for (index, picture) in pictures.enumerated() { encoder.setFragmentTexture(picture?.texture, index: index) }
    }
}
