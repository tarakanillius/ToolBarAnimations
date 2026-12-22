import XCTest
@testable import ToolBarAnimations

final class AudioTests: XCTestCase {
    func testRingReturnsNewestSamplesAcrossWrap() {
        let ring = SampleRing()
        ring.write([Float](repeating: 0, count: SampleRing.capacity - 3))
        ring.write((1...10).map(Float.init))
        XCTAssertEqual(ring.latest(10), (1...10).map(Float.init))
    }

    func testRingKeepsTailOfOversizedWrite() {
        let ring = SampleRing()
        ring.write((0..<(SampleRing.capacity + 100)).map(Float.init))
        XCTAssertEqual(ring.latest(1), [Float(SampleRing.capacity + 99)])
    }

    func testChannelSelectionFromInterleavedStereo() {
        let interleaved: [Float] = [1, 0, 1, 0, 1, 0]
        for (channel, expected) in [(Channel.mono, Float(0.5)), (.left, 1), (.right, 0)] {
            let ring = SampleRing()
            ring.setChannel(channel)
            interleaved.withUnsafeBufferPointer {
                ring.write(left: $0.baseAddress!, right: $0.baseAddress! + 1, stride: 2, frames: 3)
            }
            XCTAssertEqual(ring.latest(3), [expected, expected, expected])
        }
    }

    func testSilenceIsNotLoud() {
        let ring = SampleRing()
        ring.write([Float](repeating: 0, count: 512))
        XCTAssertFalse(ring.isLoud(within: 10))
        XCTAssertFalse(ring.hasHeardSound)
        ring.write(sine(440, count: 512))
        XCTAssertTrue(ring.isLoud(within: 10))
    }

    @MainActor
    func testWakeFiresOnceWhenSoundReturns() {
        let ring = SampleRing()
        let woke = expectation(description: "wake")
        ring.onWake { woke.fulfill() }
        ring.armWake()
        ring.write([Float](repeating: 0, count: 512))
        ring.write(sine(440, count: 512))
        ring.write(sine(440, count: 512))
        wait(for: [woke], timeout: 1)
    }

    func testSpectrumPeaksAtToneFrequency() {
        let spectrum = analyzer(playing: sine(3_000, amplitude: 1)).spectrum()
        let peak = spectrum.indices.max { spectrum[$0] < spectrum[$1] }!
        XCTAssertEqual(Double(peak) * 48_000 / Double(SignalAnalyzer.fftSize), 3_000, accuracy: 24)
        XCTAssertEqual(spectrum[peak], 1, accuracy: 0.1)
    }

    func testLoudestBarMatchesTone() {
        for scale in FrequencyScale.allCases {
            let tracker = LevelTracker()
            tracker.configure(look: Look { $0.symmetric = false; $0.scale = scale; $0.minFrequency = 40; $0.maxFrequency = 16_000 }, count: 32)
            let low = analyzer(playing: sine(120)), high = analyzer(playing: sine(9_000))
            for _ in 0..<30 { tracker.measure(low, dt: 1 / 60); tracker.step(dt: 1 / 60) }
            let lowBar = tracker.values.indices.max { tracker.values[$0] < tracker.values[$1] }!
            for _ in 0..<60 { tracker.measure(high, dt: 1 / 60); tracker.step(dt: 1 / 60) }
            let highBar = tracker.values.indices.max { tracker.values[$0] < tracker.values[$1] }!
            XCTAssertLessThan(lowBar, highBar, "\(scale)")
        }
    }

    func testMotionDoesNotDependOnFrameRate() {
        let signal = analyzer(playing: sine(1_000))
        func level(fps: Int) -> Float {
            let tracker = LevelTracker()
            tracker.configure(look: Look { $0.rise = 0.2 }, count: 16)
            for _ in 0..<(fps / 10) { tracker.measure(signal, dt: 1 / Float(fps)); tracker.step(dt: 1 / Float(fps)) }
            return tracker.values.max()!
        }
        XCTAssertEqual(level(fps: 30), level(fps: 120), accuracy: 0.12)
    }

    func testEveryStyleSettlesAfterSilence() {
        let signal = analyzer(playing: sine(440))
        for style in Style.allCases {
            let tracker = LevelTracker()
            tracker.configure(look: Look { $0.style = style; $0.peaks = true }, count: 32)
            for _ in 0..<20 { tracker.measure(signal, dt: 1 / 60); tracker.step(dt: 1 / 60) }
            XCTAssertFalse(tracker.isAtRest)
            XCTAssertTrue(tracker.values.allSatisfy { $0.isFinite && abs($0) <= 1 }, "\(style)")
            for _ in 0..<360 { tracker.measure(nil, dt: 1 / 60); tracker.step(dt: 1 / 60) }
            XCTAssertTrue(tracker.isAtRest, "\(style)")
        }
    }
}
