import Foundation

/// A short synthetic loop (kick, notes, hi-hat) that animates previews when nothing is playing.
final class DemoSignal {
    let ring = SampleRing()

    private static let rate: Float = 48_000
    /// Every part repeats within four seconds, so the loop is made once and then only copied.
    private static let loop = makeLoop(seconds: 4)
    private var position = 0

    init() {
        ring.setSampleRate(Double(Self.rate))
        for _ in 0..<6 { advance(by: 0.1) }
    }

    func advance(by seconds: Double) {
        var remaining = min(Self.loop.count, Int(seconds * Double(Self.rate)))
        Self.loop.withUnsafeBufferPointer { loop in
            while remaining > 0 {
                let count = min(remaining, loop.count - position), start = loop.baseAddress! + position
                ring.write(left: start, right: start, stride: 1, frames: count)
                position = (position + count) % loop.count
                remaining -= count
            }
        }
    }

    private static func makeLoop(seconds: Int) -> [Float] {
        var noise: UInt32 = 0x9E37_79B9
        var lastNoise: Float = 0
        return (0..<seconds * Int(rate)).map { i in
            let t = Float(i) / rate
            let notes: (Float, Float, Float) = t < 2 ? (110, 330, 554) : (98, 294, 494)
            let beat = t.truncatingRemainder(dividingBy: 0.5)
            let step = t.truncatingRemainder(dividingBy: 0.125)
            let kick = sin(2 * .pi * (52 * beat + 6 * (1 - exp(-beat * 30)))) * exp(-beat * 9)
            // Sawtooth notes carry harmonics across the whole spectrum.
            let pluck = saw(notes.1 * t) * exp(-step * 14) + saw(notes.2 * t) * exp(-beat * 6)
            let pad = saw(notes.0 * t) * (0.6 + 0.4 * sin(2 * .pi * t * 0.75))

            noise ^= noise << 13
            noise ^= noise >> 17
            noise ^= noise << 5
            let white = Float(noise) / Float(UInt32.max) * 2 - 1
            let hat = (white - lastNoise) * exp(-(t + 0.125).truncatingRemainder(dividingBy: 0.25) * 24)
            lastNoise = white
            return kick * 0.4 + pluck * 0.16 + pad * 0.1 + hat * 0.07
        }
    }

    private static func saw(_ phase: Float) -> Float {
        2 * (phase - phase.rounded(.down)) - 1
    }
}
