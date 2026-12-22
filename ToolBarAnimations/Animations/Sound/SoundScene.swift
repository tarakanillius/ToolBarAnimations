import Foundation

/// The visualizer: moves with whatever the Mac is playing and disappears in silence.
final class SoundScene: ToolbarScene {
    static let info = SceneInfo(id: "sound", title: "Sound", symbol: "waveform", summary: "Bars, waves and ribbons that follow the music your Mac is playing.", opacity: 0.6)

    static var themes: [Theme<Look>] {
        [
            Theme("Spectrum"),
            Theme("Island") {
                $0.primary = .pink
                $0.secondary = .orange
                $0.spacing = 12
                $0.symmetric = false
                $0.maxFrequency = 6_000
            },
            Theme("Mono") {
                $0.colorMode = .auto
                $0.spacing = 11
                $0.thickness = 0.45
            },
            Theme("Flow") {
                $0.style = .flow
                $0.primary = .cyan
                $0.secondary = .purple
                $0.height = 0.9
                $0.fall = 0.35
            },
            Theme("Hills") {
                $0.style = .hills
                $0.primary = .mint
                $0.secondary = .blue
                $0.spacing = 27
                $0.centered = false
                $0.height = 0.95
                $0.fall = 0.3
            },
            Theme("Dusk") {
                $0.style = .layers
                $0.primary = .pink
                $0.secondary = .indigo
                $0.spacing = 32
                $0.centered = false
                $0.height = 0.95
                $0.fall = 0.3
            },
            Theme("Memo") {
                $0.style = .timeline
                $0.colorMode = .solid
                $0.primary = .red
                $0.spacing = 8.7
                $0.thickness = 0.5
            },
            Theme("Bubbles") {
                $0.style = .bubbles
                $0.primary = .indigo
                $0.secondary = .cyan
                $0.spacing = 21
            },
            Theme("Thread") {
                $0.style = .wave
                $0.primary = .green
                $0.secondary = .mint
                $0.spacing = 21
                $0.height = 0.95
                $0.sensitivity = 1.3
                $0.trail = 0.5
            },
        ]
    }

    static var controls: [ControlGroup<Look>] {
        let usesBands: (Look) -> Bool = { $0.style.isSpectrum || $0.style == .flow }
        return [
            ControlGroup("Shape", [
                .choice("Style", \.style),
                .slider("Height", \.height, Look.Limits.height),
                .slider("Spacing", \.spacing, Look.Limits.spacing, .points, curve: 2).when { $0.style != .flow },
                .slider("Thickness", \.thickness, Look.Limits.thickness).when { $0.style.hasBars && $0.style != .bubbles },
                .slider("Roundness", \.roundness, 0...1).when { $0.style.hasBars && $0.style != .bubbles },
                .slider("Line", \.lineWidth, Look.Limits.lineWidth, .points).when { [.hills, .flow, .wave].contains($0.style) },
                .toggle("Bass in the middle", \.symmetric).when(\.style.isSpectrum),
                .toggle("Grow from center", \.centered).when { $0.style.isSpectrum && $0.style != .bubbles },
                .toggle("Peak markers", \.peaks).when { $0.style == .bars },
                .toggle("Visible when silent", \.restingLine),
            ]),
            ControlGroup("Color", [
                .choice("Mode", \.colorMode),
                .color("First color", \.primary).when { $0.colorMode != .auto },
                .color("Second color", \.secondary).when { $0.colorMode != .auto && $0.colorMode != .solid },
                .slider("Glow", \.glow, 0...1),
                .slider("Glow size", \.glowRadius, Look.Limits.glowRadius, .points).when { $0.glow > 0 },
                .slider("Trail", \.trail, 0...1).when { $0.style == .wave },
            ]),
            ControlGroup("Motion", [
                .slider("Smoothness", \.fall, Look.Limits.fall, .milliseconds, curve: 2),
                .slider("Attack", \.rise, Look.Limits.rise, .milliseconds, curve: 2),
                .slider("Punch", \.contrast, Look.Limits.contrast, .times),
                .slider("Sensitivity", \.sensitivity, Look.Limits.sensitivity, .times),
                .slider("Ignore quiet", \.gate, Look.Limits.gate),
            ]),
            ControlGroup("Equalizer", [
                .slider("Bass", \.bass, Look.Limits.boost, .times).when(usesBands),
                .slider("Mids", \.mid, Look.Limits.boost, .times).when(usesBands),
                .slider("Treble", \.treble, Look.Limits.boost, .times).when(usesBands),
                .slider("Lowest", \.minFrequency, Look.Limits.minFrequency, .hertz, curve: 2).when(usesBands),
                .slider("Highest", \.maxFrequency, Look.Limits.maxFrequency, .hertz).when(usesBands),
                .choice("Channel", \.channel),
            ]),
        ]
    }

    static func traits(for look: Look) -> SceneTraits { SceneTraits(isMirrored: true, usesAudio: true) }

    /// Must match SoundUniforms in Sound.metal.
    private struct Uniforms {
        var first: SIMD4<Float>, second: SIMD4<Float>, third: SIMD4<Float>
        var reach: Float, lineWidth: Float
        var phase: Float = 0
        var trail: Float, glow: Float, glowRadius: Float
        var taper: Float
        var count: Int32, style: Int32
        var centered: Int32, resting: Int32, byLevel: Int32
    }

    private let layout: Layout
    private let tracker = LevelTracker()
    private var look = Look()
    private var signalID = -1
    private var reach: Float = 0

    // Bar layout, in pixels.
    private var count = 0
    private var slot: Float = 0
    private var barWidth: Float = 0
    private var originX: Float = 0

    init(settings: Look, layout: Layout) {
        self.layout = layout
        _ = apply(settings)
    }

    func apply(_ new: Look) -> Bool {
        look = new
        let u = layout.scale
        let blur = look.glow > 0 ? Float(look.glowRadius) * u : 0
        reach = max(2, (layout.height - 2 * max(u, min(blur * 0.5, layout.height * 0.16))) * Float(look.height))
        look.density = max(3, Int(layout.points / Float(look.spacing)))
        if look.style.hasBars {
            // Whole-pixel bars and gaps keep every bar identical and sharp.
            slot = max(3, (Float(look.spacing) * u).rounded())
            count = max(1, Int(layout.width / slot))
            barWidth = max(1, min(slot - 1, (slot * Float(look.thickness)).rounded()))
            originX = ((layout.width - Float(count) * slot + slot - barWidth) / 2).rounded(.down)
            if look.style == .timeline { count += 2 }
        } else {
            count = look.style == .flow ? 3 : max(4, look.density)
        }
        tracker.configure(look: look, count: count)
        return true
    }

    var isAtRest: Bool { tracker.isAtRest }

    func step(_ dt: Float, _ input: SceneInput) {
        if input.signal == nil || input.signalID != signalID {
            signalID = input.signalID
            tracker.measure(input.signal, dt: input.signal == nil ? dt : input.signalSpan)
        }
        tracker.step(dt: dt)
    }

    // MARK: Drawing

    private var primary: RGBA {
        look.colorMode == .auto ? (layout.isDark ? RGBA(1, 1, 1, 0.92) : RGBA(0, 0, 0, 0.85)) : look.primary
    }
    private var secondary: RGBA { look.colorMode == .auto || look.colorMode == .solid ? primary : look.secondary }

    private func color(x: Float, level: Float) -> SIMD4<Float> {
        primary.simd + (secondary.simd - primary.simd) * (look.colorMode == .level ? min(1, abs(level)) : look.colorMode == .gradient ? x / layout.width : 0)
    }

    func draw(in frame: Frame) {
        if look.style.hasBars {
            frame.shapes(bars())
            return
        }
        let styles: [Style: Int32] = [.hills: 0, .layers: 1, .flow: 2, .wave: 3]
        let isFlow = look.style == .flow
        var uniforms = Uniforms(
            first: primary.simd, second: primary.mixed(with: secondary, 0.5).simd, third: secondary.simd,
            reach: reach, lineWidth: Float(look.lineWidth) * layout.scale, trail: Float(look.trail), glow: Float(look.glow),
            glowRadius: Float(look.glowRadius) * layout.scale,
            // Flow needs the number of waves here, the others how far their ends fade.
            taper: isFlow ? pow(max(1, layout.width / layout.height / 5), 0.6) : min(layout.width * 0.22, layout.height * 3),
            count: Int32(count), style: styles[look.style]!, centered: look.centered ? 1 : 0, resting: look.restingLine ? 1 : 0,
            byLevel: look.colorMode == .level ? 1 : 0
        )
        uniforms.phase = tracker.phase
        let isLive: Float = tracker.values.contains { abs($0) > 0.03 } ? 1 : 0
        frame.shader("soundFragment", uniforms, data: isFlow ? tracker.values : tracker.values + tracker.echoes[0] + tracker.echoes[1] + [isLive])
    }

    private func bars() -> [Shape] {
        var shapes: [Shape] = []
        shapes.reserveCapacity(count * (look.glow > 0 ? 2 : 1))
        let u = layout.scale, middle = layout.height / 2, ground = middle + reach / 2
        let radius = Float(look.roundness)

        func add(_ x: Float, _ y: Float, _ width: Float, _ height: Float, _ color: SIMD4<Float>) {
            var shape = Shape(center: SIMD2(x, y), halfSize: SIMD2(width, height) / 2, color: color, radius: min(width, height) / 2 * radius)
            if look.glow > 0 {
                shape.softness = Float(look.glowRadius) * u
                shape.color *= Float(look.glow) * 0.6
                shapes.append(shape)
                shape.softness = 0
                shape.color = color
            }
            shapes.append(shape)
        }
        /// Quiet bars rest as round dots.
        func size(_ level: Float) -> Float {
            let rest = look.restingLine ? min(barWidth, 3 * u) : 0
            return rest + max(0, level) * (reach - rest)
        }

        for (i, level) in tracker.values.enumerated() {
            let x = originX + Float(i) * slot + barWidth / 2
            switch look.style {
            case .bubbles:
                let largest = min(reach, slot * 1.1), smallest = look.restingLine ? max(2 * u, largest * 0.22) : 0
                let size = smallest + max(0, level) * (largest - smallest)
                if size > 0.5 { add(x, middle, size, size, color(x: x, level: level) * (0.58 + 0.42 * min(1, max(0, level)))) }
            case .blocks:
                let block = 2 * u, pitch = 3 * u, rows = max(3, Int((reach + u) / pitch))
                let bottom = middle + (Float(rows) * pitch - u) / 2
                for row in 0..<rows {
                    let position = look.centered ? abs(Float(row) - Float(rows - 1) / 2) / (Float(rows) / 2) : Float(row) / Float(rows)
                    // Blocks fade in rather than snapping on.
                    let lit = min(1, max(0, (level - position) * Float(rows) / (look.centered ? 2 : 1)))
                    let strength = look.restingLine ? 0.14 + 0.86 * lit : lit
                    if strength > 0.02 { add(x, bottom - Float(row) * pitch - block / 2, barWidth, block, color(x: x, level: position) * strength) }
                }
            case .timeline:
                let position = layout.width + (Float(i - count + 1) + 1 - tracker.scroll) * slot - barWidth / 2
                let fade = min(1, max(0, position / (layout.height * 2))) * min(1, max(0, (layout.width - position) / slot + 0.5))
                let height = size(level)
                if height > 0.25, fade > 0 { add(position, middle, barWidth, height, color(x: position, level: level) * fade) }
            default:
                let height = size(level), paint = color(x: x, level: level)
                if height > 0.25 { add(x, look.centered ? middle : ground - height / 2, barWidth, height, paint) }
                if look.peaks, tracker.peaks[i] > level + 0.03 {
                    let peak = size(tracker.peaks[i])
                    add(x, look.centered ? middle - peak / 2 : ground - peak, barWidth, u, paint * 0.55)
                    if look.centered { add(x, middle + peak / 2, barWidth, u, paint * 0.55) }
                }
            }
        }
        return shapes
    }
}
