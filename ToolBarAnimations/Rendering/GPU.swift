import Metal

/// The Metal objects everything shares.
@MainActor
final class GPU {
    static let shared = GPU()

    let device: MTLDevice
    let library: MTLLibrary
    private let queue: MTLCommandQueue
    private var pipelines: [PipelineKey: MTLRenderPipelineState] = [:]
    private let scratch: ScratchPool

    private struct PipelineKey: Hashable {
        let vertex: String, fragment: String
    }

    private init() {
        // Every Mac that runs macOS 14 has Metal, so there is no fallback.
        device = MTLCreateSystemDefaultDevice()!
        queue = device.makeCommandQueue()!
        library = Self.loadLibrary(device)
        scratch = ScratchPool(device: device)
    }

    private static func loadLibrary(_ device: MTLDevice) -> MTLLibrary {
        // The preview tool keeps the compiled shaders next to itself instead of in an app bundle.
        let loose = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("default.metallib")
        return device.makeDefaultLibrary() ?? (try! device.makeLibrary(URL: loose))
    }

    /// Records work for any number of pictures and sends it to the GPU in one go.
    @discardableResult
    func batch(_ record: (Batch) -> Void) -> MTLCommandBuffer {
        let commands = queue.makeCommandBuffer()!
        let batch = Batch(commands: commands, scratch: scratch.take())
        record(batch)
        let pool = scratch, used = batch.scratch
        commands.addCompletedHandler { _ in pool.giveBack(used) }
        commands.commit()
        return commands
    }

    /// Pipelines blend premultiplied colors, so a color with alpha 0 adds light.
    func pipeline(vertex: String, fragment: String) -> MTLRenderPipelineState {
        let key = PipelineKey(vertex: vertex, fragment: fragment)
        if let pipeline = pipelines[key] { return pipeline }
        guard let vertexFunction = library.makeFunction(name: vertex), let fragmentFunction = library.makeFunction(name: fragment) else {
            fatalError("Missing shader \(vertex) or \(fragment)")
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "\(vertex), \(fragment)"
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        let target = descriptor.colorAttachments[0]!
        target.pixelFormat = .bgra8Unorm
        target.isBlendingEnabled = true
        target.sourceRGBBlendFactor = .one
        target.sourceAlphaBlendFactor = .one
        target.destinationRGBBlendFactor = .oneMinusSourceAlpha
        target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        let pipeline = try! device.makeRenderPipelineState(descriptor: descriptor)
        pipelines[key] = pipeline
        return pipeline
    }

    /// Memory for data that never changes, such as the blades of a lawn.
    func makeBuffer<Element>(_ elements: [Element]) -> MTLBuffer {
        elements.withUnsafeBytes { bytes in
            bytes.isEmpty ? device.makeBuffer(length: 16)! : device.makeBuffer(bytes: bytes.baseAddress!, length: bytes.count, options: .storageModeShared)!
        }
    }
}

/// All drawing for one wake-up of the app.
@MainActor
final class Batch {
    let commands: MTLCommandBuffer
    fileprivate let scratch: Scratch

    fileprivate init(commands: MTLCommandBuffer, scratch: Scratch) {
        self.commands = commands
        self.scratch = scratch
    }

    /// Paints one picture, which may hold several frames below each other. Starting a pass costs
    /// more than most scenes do, so sharing one saves a good part of the work.
    func paint(_ texture: MTLTexture, _ content: (Pass) -> Void) {
        let description = MTLRenderPassDescriptor()
        description.colorAttachments[0].texture = texture
        description.colorAttachments[0].loadAction = .clear
        description.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        description.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: description) else { return }
        content(Pass(encoder: encoder, scratch: scratch))
        encoder.endEncoding()
    }

    func draw(into texture: MTLTexture, info: FrameInfo, _ content: (Frame) -> Void) {
        paint(texture) { $0.draw(row: 0, info: info, content) }
    }
}

/// Draws frames into the rows of one picture.
@MainActor
struct Pass {
    fileprivate let encoder: MTLRenderCommandEncoder
    fileprivate let scratch: Scratch

    func draw(row: Int, info: FrameInfo, _ content: (Frame) -> Void) {
        let width = Int(info.size.x), height = Int(info.size.y)
        var info = info
        info.top = Float(row * height)
        encoder.setViewport(MTLViewport(originX: 0, originY: Double(row * height), width: Double(width), height: Double(height), znear: 0, zfar: 1))
        encoder.setScissorRect(MTLScissorRect(x: 0, y: row * height, width: width, height: height))
        encoder.setVertexBytes(&info, length: MemoryLayout<FrameInfo>.stride, index: 0)
        encoder.setFragmentBytes(&info, length: MemoryLayout<FrameInfo>.stride, index: 0)
        content(Frame(encoder: encoder, scratch: scratch))
    }
}

/// Short-lived memory for one batch, filled front to back.
final class Scratch: @unchecked Sendable {
    fileprivate var buffer: MTLBuffer
    fileprivate var used = 0

    fileprivate init(_ buffer: MTLBuffer) { self.buffer = buffer }

    func store<Element>(_ elements: [Element]) -> (buffer: MTLBuffer, offset: Int) {
        let size = elements.count * MemoryLayout<Element>.stride
        if used + size > buffer.length {
            // Commands already recorded keep the old buffer alive.
            buffer = buffer.device.makeBuffer(length: max(buffer.length * 2, size), options: [.storageModeShared, .cpuCacheModeWriteCombined])!
            used = 0
        }
        let offset = used
        elements.withUnsafeBytes { if let base = $0.baseAddress { memcpy(buffer.contents() + offset, base, size) } }
        used = (used + size + 255) & ~255
        return (buffer, offset)
    }
}

/// Hands out scratch memory the GPU is no longer reading.
private final class ScratchPool: @unchecked Sendable {
    private let device: MTLDevice
    private let lock = NSLock()
    private var free: [Scratch] = []

    init(device: MTLDevice) { self.device = device }

    func take() -> Scratch {
        lock.withLock { free.popLast() } ?? Scratch(device.makeBuffer(length: 1 << 18, options: [.storageModeShared, .cpuCacheModeWriteCombined])!)
    }

    func giveBack(_ scratch: Scratch) {
        scratch.used = 0
        lock.withLock { free.append(scratch) }
    }
}
