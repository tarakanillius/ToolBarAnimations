import Accelerate

/// Turns sound into fluid motion for one look.
///
/// Each value first follows the music with separate rise and fall times, then passes through a
/// second short filter. The two together ease in and out like a damped spring, without jitter.
final class LevelTracker {
    /// Current levels: 0...1, or -1...1 for `wave`.
    private(set) var values: [Float] = []
    /// Two copies of `values` that trail behind it, for layered and ghosted styles.
    private(set) var echoes: [[Float]] = [[], []]
    private(set) var peaks: [Float] = []
    /// Travel of the `flow` ribbons, in radians.
    private(set) var phase: Float = 0
    /// Progress of `timeline` towards its next step, 0...1.
    private(set) var scroll: Float = 0
    private(set) var isAtRest = true

    /// Steps per second taken by `timeline`.
    private static let scrollRate: Float = 9

    private var look = Look()
    private var targets: [Float] = []
    private var followed: [Float] = []
    private var peakAges: [Float] = []

    private var bands: [Band] = []
    private var bandRate = 0.0
    private var bandLevels: [Float] = []
    /// Recent loudness of each band and of the whole signal. Levels are measured against these,
    /// so every bar uses its full range whatever the volume or mix.
    private var bandLoudness: [Float] = []
    private var loudness: Float = 0
    private var timelineTarget: Float = 0
    private var hasSignal = false

    private struct Band {
        var low: Int
        var count: Int
        var center: Float
        var gain: Float
    }

    func configure(look: Look, count: Int) {
        let restart = look.style != self.look.style || count != values.count
        self.look = look
        bandRate = 0
        guard restart else { return }
        values = [Float](repeating: 0, count: count)
        targets = values
        followed = values
        peaks = values
        peakAges = values
        echoes = [values, values]
        bandLoudness = []
        loudness = 0
        scroll = 0
    }

    /// Reads new targets from the sound; `dt` is the time since the last reading.
    /// Pass nil when there is no sound, so everything settles.
    func measure(_ signal: SignalAnalyzer?, dt: Float) {
        guard !values.isEmpty else { return }
        hasSignal = signal != nil
        guard let signal else {
            vDSP.fill(&targets, with: 0)
            timelineTarget = 0
            return
        }
        isAtRest = false
        switch look.style {
        case .timeline: measureTimeline(signal, dt: dt)
        case .wave: measureWave(signal, dt: dt)
        default: measureBands(signal, dt: dt)
        }
    }

    /// Moves everything one frame closer to its target. Cheap enough to run several times per reading.
    func step(dt: Float) {
        guard !values.isEmpty, !isAtRest else { return }
        if look.style == .timeline { scrollTimeline(dt: dt) } else { follow(dt: dt) }
        if look.style == .flow || look.style == .layers {
            let energy = values.reduce(0, +) / Float(values.count)
            phase = (phase + dt * (1.6 + 5 * energy)).truncatingRemainder(dividingBy: 200 * .pi)
        }
        if !hasSignal { settle() }
    }

    // MARK: Bands

    private func measureBands(_ signal: SignalAnalyzer, dt: Float) {
        let count = values.count
        let isMirrored = look.symmetric && look.style.isSpectrum
        let bandCount = isMirrored ? (count + 1) / 2 : count
        if signal.sampleRate != bandRate || bands.count != bandCount {
            layOutBands(bandCount, sampleRate: signal.sampleRate)
        }

        signal.spectrum().withUnsafeBufferPointer { bins in
            for (i, band) in bands.enumerated() {
                var level: Float = 0
                if band.count > 1 {
                    vDSP_rmsqv(bins.baseAddress! + band.low, 1, &level, vDSP_Length(band.count))
                } else {
                    // Narrower than one bin: interpolate so neighbouring bars differ.
                    let fraction = band.center - Float(band.low)
                    level = bins[band.low] + (bins[band.low + 1] - bins[band.low]) * fraction
                }
                bandLevels[i] = level * band.gain
            }
        }
        normalizeBands(dt: dt)

        for i in 0..<count {
            guard isMirrored else {
                targets[i] = bandLevels[i]
                continue
            }
            let half = count / 2
            targets[i] = bandLevels[count % 2 == 1 ? abs(i - half) : i < half ? half - 1 - i : i - half]
        }
    }

    private func normalizeBands(dt: Float) {
        var overall: Float = 0
        vDSP_rmsqv(bandLevels, 1, &overall, vDSP_Length(bandLevels.count))
        loudness += (overall - loudness) * ease(dt, overall > loudness ? 0.1 : 2.5)

        let up = ease(dt, 0.12), down = ease(dt, 2.5)
        let gate = Float(look.gate), contrast = Float(look.contrast) * 1.25, gain = Float(look.sensitivity) * 1.15
        for i in bandLevels.indices {
            let level = bandLevels[i]
            bandLoudness[i] += (level - bandLoudness[i]) * (level > bandLoudness[i] ? up : down)
            // Bands with little energy stay low instead of having their noise blown up.
            let reference = max(bandLoudness[i], loudness * 0.35, 0.002)
            let relative = min(level / reference, 1.6)
            bandLevels[i] = relative > gate ? min(1, pow(relative, contrast) * gain) : 0
        }
        guard bandLevels.count > 5 else { return }
        // A light blur across neighbours makes them move as one surface.
        var previous = bandLevels[0]
        for i in 1..<(bandLevels.count - 1) {
            let current = bandLevels[i]
            bandLevels[i] = current * 0.64 + (previous + bandLevels[i + 1]) * 0.18
            previous = current
        }
    }

    private func layOutBands(_ count: Int, sampleRate: Double) {
        bandRate = sampleRate
        bandLevels = [Float](repeating: 0, count: count)
        if bandLoudness.count != count { bandLoudness = bandLevels }

        let binCount = SignalAnalyzer.fftSize / 2
        let hertzPerBin = sampleRate / Double(SignalAnalyzer.fftSize)
        let top = min(look.maxFrequency, sampleRate / 2 * 0.98)
        let bottom = min(look.minFrequency, top / 2)

        func frequency(_ t: Double) -> Double {
            switch look.scale {
            case .linear:
                return bottom + (top - bottom) * t
            case .logarithmic:
                return bottom * pow(top / bottom, t)
            case .mel:
                let low = log(1 + bottom / 700), high = log(1 + top / 700)
                return 700 * (exp(low + (high - low) * t) - 1)
            }
        }

        bands = (0..<count).map { i in
            let low = frequency(Double(i) / Double(count)) / hertzPerBin
            let high = frequency(Double(i + 1) / Double(count)) / hertzPerBin
            let middle = frequency((Double(i) + 0.5) / Double(count))
            let tone = middle < 250 ? look.bass : middle < 4_000 ? look.mid : look.treble
            // Music loses energy with frequency; tilt it back so treble stays visible.
            let tilt = pow(middle / 1_000, 0.45)

            let first = Int(low.rounded()).clamped(to: 1...binCount - 2)
            let last = Int(high.rounded()).clamped(to: first...binCount - 1)
            if last - first > 1 {
                return Band(low: first, count: last - first, center: 0, gain: Float(tone * tilt))
            }
            let center = (middle / hertzPerBin).clamped(to: 1...Double(binCount - 2))
            return Band(low: Int(center), count: 1, center: Float(center), gain: Float(tone * tilt))
        }
    }

    // MARK: Waveform

    private func measureWave(_ signal: SignalAnalyzer, dt: Float) {
        let window = min(look.window, SignalAnalyzer.maxWindow)
        let latest = signal.samples.baseAddress! + signal.samples.count - window
        // Start on a rising zero crossing so steady tones stand still.
        var start = latest
        for offset in 0..<SignalAnalyzer.alignment where latest[-offset - 1] < 0 && latest[-offset] >= 0 {
            start = latest - offset
            break
        }
        let count = targets.count
        for i in 0..<count {
            let from = i * window / count
            // Averaging drops hiss and leaves the smooth shape of the sound.
            vDSP_meanv(start + from, 1, &targets[i], vDSP_Length(max(1, (i + 1) * window / count - from)))
        }

        var peak: Float = 0
        vDSP_maxmgv(targets, 1, &peak, vDSP_Length(count))
        loudness += (peak - loudness) * ease(dt, peak > loudness ? 0.06 : 2)
        let scale = Float(look.sensitivity) * 0.9 / max(loudness, 0.004)
        let gate = Float(look.gate)
        for i in 0..<count {
            let level = targets[i] * scale
            targets[i] = abs(level) > gate ? max(-1, min(1, level)) : 0
        }
    }

    // MARK: Timeline

    private func measureTimeline(_ signal: SignalAnalyzer, dt: Float) {
        let count = 1_024
        var level: Float = 0
        vDSP_rmsqv(signal.samples.baseAddress! + signal.samples.count - count, 1, &level, vDSP_Length(count))
        loudness += (level - loudness) * ease(dt, level > loudness ? 0.15 : 3)
        let relative = min(level / max(loudness, 0.004), 1.4)
        timelineTarget = relative > Float(look.gate) ? min(1, pow(relative, Float(look.contrast) * 1.6) * Float(look.sensitivity) * 0.85) : 0
    }

    private func scrollTimeline(dt: Float) {
        scroll += dt * Self.scrollRate
        while scroll >= 1 {
            scroll -= 1
            values.removeFirst()
            values.append(0)
        }
        // The newest bar swells to the loudest moment of its step.
        let last = values.count - 1
        values[last] += (max(timelineTarget, values[last]) - values[last]) * ease(dt, 0.04)
    }

    // MARK: Motion

    private func ease(_ dt: Float, _ time: Float) -> Float { 1 - exp(-dt / time) }

    private func follow(dt: Float) {
        let rise = ease(dt, Float(look.rise)), fall = ease(dt, Float(look.fall))
        let spring = ease(dt, 0.03)
        let first = ease(dt, 0.12), second = ease(dt, 0.2)
        for i in values.indices {
            let target = targets[i]
            followed[i] += (target - followed[i]) * (abs(target) > abs(followed[i]) ? rise : fall)
            values[i] += (followed[i] - values[i]) * spring
            echoes[0][i] += (values[i] - echoes[0][i]) * first
            echoes[1][i] += (echoes[0][i] - echoes[1][i]) * second
        }
        guard look.peaks, look.style == .bars else { return }
        for i in values.indices {
            if values[i] >= peaks[i] {
                peaks[i] = values[i]
                peakAges[i] = 0
            } else {
                peakAges[i] += dt
                if peakAges[i] > 0.4 { peaks[i] = max(values[i], peaks[i] - dt * 1.1) }
            }
        }
    }

    private func settle() {
        for set in [values, echoes[0], echoes[1], peaks] {
            var largest: Float = 0
            vDSP_maxmgv(set, 1, &largest, vDSP_Length(set.count))
            if largest >= 0.01 { return }
        }
        vDSP.fill(&values, with: 0)
        followed = values
        echoes = [values, values]
        peaks = values
        scroll = 0
        isAtRest = true
    }
}
