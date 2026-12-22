import Accelerate

/// One snapshot of recent audio, shared by every visualizer drawn in the same frame.
/// The spectrum is computed at most once per snapshot, and only if something asks for it.
final class SignalAnalyzer {
    static let fftSize = 2_048
    /// Extra history used to line waveforms up on a zero crossing.
    static let alignment = 1_024
    static let maxWindow = 4_096

    let samples = UnsafeMutableBufferPointer<Float>.allocate(capacity: maxWindow + alignment)
    private(set) var sampleRate = 48_000.0

    private let half = fftSize / 2
    private let log2n = vDSP_Length(fftSize.trailingZeroBitCount)
    private let setup: FFTSetup
    private let window: [Float]
    private var windowed = [Float](repeating: 0, count: fftSize)
    private var real = [Float](repeating: 0, count: fftSize / 2)
    private var imaginary = [Float](repeating: 0, count: fftSize / 2)
    private var magnitudes = [Float](repeating: 0, count: fftSize / 2)
    private var isSpectrumCurrent = false

    init() {
        setup = vDSP_create_fftsetup(vDSP_Length(Self.fftSize.trailingZeroBitCount), FFTRadix(kFFTRadix2))!
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: Self.fftSize, isHalfWindow: false)
        samples.initialize(repeating: 0)
    }

    deinit {
        vDSP_destroy_fftsetup(setup)
        samples.deallocate()
    }

    func capture(from ring: SampleRing) {
        ring.read(into: samples)
        sampleRate = ring.sampleRate
        isSpectrumCurrent = false
    }

    /// Magnitude per FFT bin, scaled so a full-scale sine peaks near 1.
    func spectrum() -> [Float] {
        if !isSpectrumCurrent {
            computeSpectrum()
            isSpectrumCurrent = true
        }
        return magnitudes
    }

    private func computeSpectrum() {
        let latest = samples.baseAddress! + samples.count - Self.fftSize
        vDSP_vmul(latest, 1, window, 1, &windowed, 1, vDSP_Length(Self.fftSize))
        real.withUnsafeMutableBufferPointer { re in
            imaginary.withUnsafeMutableBufferPointer { im in
                var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                windowed.withUnsafeBytes {
                    vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(half))
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                // The packed Nyquist term shares slot 0 with DC; neither is drawn.
                split.realp[0] = 0
                split.imagp[0] = 0
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(half))
            }
        }
        var scale = 2 / Float(Self.fftSize)
        vDSP_vsmul(magnitudes, 1, &scale, &magnitudes, 1, vDSP_Length(half))
    }
}
