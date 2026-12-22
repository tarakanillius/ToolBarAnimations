import Foundation
import Metal
@testable import ToolBarAnimations

func sine(_ frequency: Float, amplitude: Float = 0.5, count: Int = 32_768, rate: Float = 48_000) -> [Float] {
    (0..<count).map { sin(2 * .pi * frequency * Float($0) / rate) * amplitude }
}

extension SampleRing {
    func write(_ samples: [Float]) {
        samples.withUnsafeBufferPointer {
            write(left: $0.baseAddress!, right: $0.baseAddress!, stride: 1, frames: $0.count)
        }
    }

    func latest(_ count: Int) -> [Float] {
        var out = [Float](repeating: .nan, count: count)
        out.withUnsafeMutableBufferPointer { read(into: $0) }
        return out
    }
}

func analyzer(playing samples: [Float]) -> SignalAnalyzer {
    let ring = SampleRing()
    ring.write(samples)
    let analyzer = SignalAnalyzer()
    analyzer.capture(from: ring)
    return analyzer
}

extension Layout {
    static func test(_ width: Float = 1200, _ height: Float = 78, notch: ClosedRange<Float>? = nil, isDark: Bool = true, isPreview: Bool = false) -> Layout {
        Layout(width: width, height: height, scale: 2, notch: notch, isDark: isDark, isPreview: isPreview)
    }
}

/// Draws scenes into a texture the test can read.
@MainActor
final class Stage {
    let layout: Layout
    private let texture: MTLTexture
    private var info: FrameInfo

    init(_ layout: Layout) {
        self.layout = layout
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(layout.width), height: Int(layout.height), mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        texture = GPU.shared.device.makeTexture(descriptor: descriptor)!
        info = FrameInfo(size: SIMD2(layout.width, layout.height), pointer: SIMD2(repeating: -1e5), notch: .zero, scale: layout.scale, time: 0)
    }

    /// Pixels as blue, green, red, alpha. Returns nil when the GPU reports an error.
    @discardableResult
    func draw(_ content: (Frame) -> Void) -> [SIMD4<UInt8>]? {
        read(GPU.shared.batch { $0.draw(into: texture, info: info, content) })
    }

    /// Draws the same frame into every row of the picture.
    func drawRows(_ rows: Int, of layout: Layout, _ content: (Frame) -> Void) -> [SIMD4<UInt8>]? {
        var info = info
        info.size = SIMD2(layout.width, layout.height)
        info.time = 0.25
        return read(GPU.shared.batch { $0.paint(texture) { pass in for row in 0..<rows { pass.draw(row: row, info: info, content) } } })
    }

    private func read(_ commands: MTLCommandBuffer) -> [SIMD4<UInt8>]? {
        commands.waitUntilCompleted()
        guard commands.error == nil else { return nil }
        var pixels = [SIMD4<UInt8>](repeating: .zero, count: texture.width * texture.height)
        texture.getBytes(&pixels, bytesPerRow: texture.width * 4, from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        return pixels
    }

    @discardableResult
    func play(_ scene: any ToolbarScene, frames: Int, input: SceneInput = SceneInput()) -> [SIMD4<UInt8>]? {
        info.pointer = input.pointer ?? SIMD2(repeating: -1e5)
        for _ in 0..<max(1, frames) {
            info.time += 1 / 120
            scene.step(1 / 120, input)
        }
        return draw(scene.draw)
    }
}

extension Look {
    init(_ configure: (inout Look) -> Void) {
        self.init()
        configure(&self)
    }
}
