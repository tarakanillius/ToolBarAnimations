import Metal

/// Memory for instances that change every frame. It hands out a different buffer each time and
/// has more of them than the engine ever keeps in flight, so the GPU never reads one being written.
@MainActor
final class AquariumBuffer<Element> {
    private let buffers: [MTLBuffer]
    private let capacity: Int
    private var turn = 0

    init(capacity: Int) {
        self.capacity = max(1, capacity)
        let length = max(16, self.capacity * MemoryLayout<Element>.stride)
        buffers = (0..<40).map { _ in GPU.shared.device.makeBuffer(length: length, options: .storageModeShared)! }
    }

    /// Stores as many elements as fit and returns where they are and how many.
    func store(_ elements: [Element]) -> (buffer: MTLBuffer, count: Int) {
        turn = (turn + 1) % buffers.count
        let count = min(elements.count, capacity), buffer = buffers[turn]
        elements.withUnsafeBytes { bytes in
            if let base = bytes.baseAddress { buffer.contents().copyMemory(from: base, byteCount: count * MemoryLayout<Element>.stride) }
        }
        return (buffer, count)
    }
}
