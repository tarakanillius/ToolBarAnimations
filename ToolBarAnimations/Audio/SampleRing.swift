import Accelerate
import CoreAudio
import QuartzCore
import os

/// Fixed-size history of recent samples. The audio thread writes, the main thread reads.
/// Writing never allocates, and the lock is only held for a short copy.
final class SampleRing: @unchecked Sendable {
    static let capacity = 32_768
    /// Peaks below this (about -60 dBFS) count as silence.
    static let silence: Float = 0.001

    private let samples = UnsafeMutablePointer<Float>.allocate(capacity: capacity)
    private let lock = OSAllocatedUnfairLock()
    private let wakeSource = DispatchSource.makeUserDataAddSource(queue: .main)

    private var head = 0
    private var rate = 48_000.0
    private var lastLoud = -Double.infinity
    private var wakeArmed = false
    private var channel = Channel.mono

    init() {
        samples.initialize(repeating: 0, count: Self.capacity)
    }

    deinit {
        wakeSource.setEventHandler(handler: nil)
        wakeSource.activate()
        wakeSource.cancel()
        samples.deallocate()
    }

    /// Called on the main queue when sound returns after `armWake()`.
    func onWake(_ handler: @escaping @MainActor () -> Void) {
        wakeSource.setEventHandler { MainActor.assumeIsolated(handler) }
        wakeSource.activate()
    }

    func setChannel(_ value: Channel) {
        lock.withLockUnchecked { channel = value }
    }

    func setSampleRate(_ value: Double) {
        lock.withLockUnchecked { rate = value }
    }

    var sampleRate: Double { lock.withLockUnchecked { rate } }

    /// False if no audible sample has ever arrived.
    var hasHeardSound: Bool { lock.withLockUnchecked { lastLoud > 0 } }

    func isLoud(within seconds: Double) -> Bool {
        let now = CACurrentMediaTime()
        return lock.withLockUnchecked { now - lastLoud < seconds }
    }

    func armWake() {
        lock.withLockUnchecked { wakeArmed = true }
    }

    // MARK: Writing

    func write(_ list: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        guard let first = buffers.first, let data = first.mData else { return }
        let left = data.assumingMemoryBound(to: Float.self)
        let stride = Swift.max(1, Int(first.mNumberChannels))
        let frames = Int(first.mDataByteSize) / (MemoryLayout<Float>.stride * stride)

        if buffers.count > 1, let second = buffers[1].mData {
            write(left: left, right: second.assumingMemoryBound(to: Float.self), stride: stride, frames: frames)
        } else {
            write(left: left, right: stride > 1 ? left + 1 : left, stride: stride, frames: frames)
        }
    }

    func write(left: UnsafePointer<Float>, right: UnsafePointer<Float>, stride: Int, frames: Int) {
        let skip = Swift.max(0, frames - Self.capacity)
        var remaining = frames - skip
        guard remaining > 0 else { return }
        var source = skip * stride
        let now = CACurrentMediaTime()
        var peak: Float = 0

        lock.lock()
        while remaining > 0 {
            let count = Swift.min(remaining, Self.capacity - head)
            let out = samples + head
            let n = vDSP_Length(count)
            var half: Float = 0.5, one: Float = 1
            switch channel {
            case .mono: vDSP_vasm(left + source, stride, right + source, stride, &half, out, 1, n)
            case .left: vDSP_vsmul(left + source, stride, &one, out, 1, n)
            case .right: vDSP_vsmul(right + source, stride, &one, out, 1, n)
            }
            var segmentPeak: Float = 0
            vDSP_maxmgv(out, 1, &segmentPeak, n)
            peak = Swift.max(peak, segmentPeak)
            head = (head + count) & (Self.capacity - 1)
            source += count * stride
            remaining -= count
        }
        var wake = false
        if peak > Self.silence {
            lastLoud = now
            wake = wakeArmed
            wakeArmed = false
        }
        lock.unlock()
        if wake { wakeSource.add(data: 1) }
    }

    // MARK: Reading

    /// Copies the most recent samples, oldest first.
    func read(into out: UnsafeMutableBufferPointer<Float>) {
        let count = Swift.min(out.count, Self.capacity)
        guard count > 0, let base = out.baseAddress else { return }
        lock.lock()
        let start = (head - count) & (Self.capacity - 1)
        let first = Swift.min(count, Self.capacity - start)
        base.update(from: samples + start, count: first)
        (base + first).update(from: samples, count: count - first)
        lock.unlock()
    }
}
