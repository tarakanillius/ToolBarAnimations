import AppKit
import IOSurface
import Metal

/// Shows one scene in one place: a menu bar or a picture in the panel.
///
/// The GPU draws frames ahead of time into shared memory, and they are queued as short Core
/// Animation clips. The window server plays them at the full display rate while the app
/// sleeps, so 120 fps costs about as many wake-ups as 15.
@MainActor
final class ScenePlayer {
    /// Add this to a view.
    let layer = CALayer()

    private(set) var kind: SceneKind?
    private var scene: (any ToolbarScene)?
    private var settings: (any SceneSettings)?
    private var layout: Layout?
    private let isPreview: Bool

    private var pictures: [Picture] = []
    private var nextPicture = 0
    private var clip = 0
    private var queueEnd = 0.0
    private var time = 0.0
    private var lastPointer: SIMD2<Float>?
    private var holdsLastFrame = false

    /// Memory that the GPU draws into and the window server shows.
    private struct Picture {
        let surface: IOSurface
        let texture: MTLTexture
    }

    init(isPreview: Bool = false) {
        self.isPreview = isPreview
        layer.contentsGravity = .resize
        layer.actions = ["contents": NSNull(), "opacity": NSNull(), "bounds": NSNull(), "position": NSNull()]
    }

    var isAtRest: Bool { scene == nil || (scene!.isAtRest && holdsLastFrame) }

    /// Rebuilds the scene if needed. `notch` is in points from the left edge.
    func configure(kind: SceneKind, settings: any SceneSettings, size: CGSize, scale: CGFloat, notch: ClosedRange<CGFloat>? = nil, isDark: Bool = true) {
        let new = Layout(
            width: Float((size.width * scale).rounded()), height: Float((size.height * scale).rounded()), scale: Float(scale),
            notch: notch.map { Float($0.lowerBound * scale)...Float($0.upperBound * scale) }, isDark: isDark, isPreview: isPreview
        )
        guard new.width > 8, new.height > 8 else {
            scene = nil
            return
        }
        if let scene, kind.id == self.kind?.id, new == layout, let old = self.settings {
            if kind.isEqual(old, settings) { return }
            self.settings = settings
            if scene.applyAny(settings) {
                holdsLastFrame = false
                return
            }
        }
        if new.width != layout?.width || new.height != layout?.height {
            pictures = []
            nextPicture = 0
        }
        self.kind = kind
        self.settings = settings
        layout = new
        scene = kind.make(settings, new)
        holdsLastFrame = false
        time = 0
    }

    /// Queues enough frames to last until `horizon`. `now` is when the next frame can appear.
    func update(in batch: Batch, now: Double, horizon: Double, fps: Int, input: SceneInput) {
        guard let scene, let layout else { return }
        if scene.isAtRest, input.signal == nil, holdsLastFrame { return }

        let step = 1 / Double(fps)
        // Start over after a pause; otherwise continue exactly where the queue ends.
        if queueEnd < now - step / 2 { queueEnd = now + step / 2 }
        let count = min(16, Int(((horizon - queueEnd) * Double(fps)).rounded(.up)))
        guard count > 0 else { return }

        var input = input
        input.signalSpan = Float(step) * Float(count)
        let from = lastPointer ?? input.pointer, to = input.pointer
        lastPointer = to
        // One batch on screen, one queued, one being drawn.
        while pictures.count < count * 2 + 6 {
            guard let picture = makePicture(layout) else { return }
            pictures.insert(picture, at: nextPicture)
        }
        var info = FrameInfo(size: SIMD2(layout.width, layout.height), pointer: SIMD2(repeating: -1e5),
                             notch: layout.notch.map { SIMD2($0.lowerBound, $0.upperBound) } ?? .zero, scale: layout.scale, time: 0)
        var surfaces: [IOSurface] = []
        for i in 1...count {
            if let from, let to {
                input.pointer = from + (to - from) * Float(i) / Float(count)
                info.pointer = input.pointer!
            }
            time = (time + step).truncatingRemainder(dividingBy: 7_200)
            info.time = Float(time)
            scene.step(Float(step), input)
            let picture = pictures[nextPicture]
            nextPicture = (nextPicture + 1) % pictures.count
            batch.draw(into: picture.texture, info: info, scene.draw)
            surfaces.append(picture.surface)
        }
        play(surfaces, step: step)
        holdsLastFrame = scene.isAtRest
    }

    private func play(_ surfaces: [IOSurface], step: Double) {
        let playback = CAKeyframeAnimation(keyPath: "contents")
        playback.values = surfaces
        playback.keyTimes = (0...surfaces.count).map { NSNumber(value: Double($0) / Double(surfaces.count)) }
        playback.calculationMode = .discrete
        playback.beginTime = queueEnd
        playback.duration = step * Double(surfaces.count)
        // Hold the last frame until the next clip takes over.
        playback.fillMode = .forwards
        playback.isRemovedOnCompletion = false
        let rate = Float((1 / step).rounded())
        playback.preferredFrameRateRange = CAFrameRateRange(minimum: rate / 2, maximum: rate, preferred: rate)
        queueEnd += playback.duration
        clip = (clip + 1) % 3
        layer.add(playback, forKey: "clip\(clip)")
    }

    private func makePicture(_ layout: Layout) -> Picture? {
        let width = Int(layout.width), height = Int(layout.height)
        guard let surface = IOSurface(properties: [.width: width, .height: height, .bytesPerElement: 4, .pixelFormat: kCVPixelFormatType_32BGRA]) else { return nil }
        if let space = CGColorSpace(name: CGColorSpace.sRGB)?.copyPropertyList() { IOSurfaceSetValue(surface, kIOSurfaceColorSpace, space) }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        return GPU.shared.device.makeTexture(descriptor: descriptor, iosurface: surface, plane: 0).map { Picture(surface: surface, texture: $0) }
    }
}
