import Foundation

enum Style: String, Codable, CaseIterable, Identifiable, Sendable {
    case bars, bubbles, blocks, hills
    case layers, flow, wave, timeline

    var id: Self { self }
    var title: String { rawValue.capitalized }
    /// Styles that lay frequencies out from left to right.
    var isSpectrum: Bool {
        switch self {
        case .bars, .bubbles, .blocks, .hills, .layers: true
        case .flow, .wave, .timeline: false
        }
    }
    var hasBars: Bool { self == .bars || self == .bubbles || self == .blocks || self == .timeline }
    /// Styles that keep moving even while their levels hold still.
    var isContinuous: Bool { self == .flow || self == .timeline }
}

enum ColorMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Black or white, whichever suits the current menu bar.
    case auto
    case solid, gradient, level

    var id: Self { self }
    var title: String { rawValue.capitalized }
}

enum FrequencyScale: String, Codable, CaseIterable, Identifiable, Sendable {
    case logarithmic, mel, linear

    var id: Self { self }
    var title: String { self == .logarithmic ? "Log" : rawValue.capitalized }
}

enum Channel: String, Codable, CaseIterable, Identifiable, Sendable {
    case mono, left, right

    var id: Self { self }
    var title: String { rawValue.capitalized }
}

/// Everything that defines how the visualizer looks and moves.
struct Look: SceneSettings {
    var style = Style.bars

    var colorMode = ColorMode.gradient
    var primary = RGBA.blue
    var secondary = RGBA.pink

    /// Distance between bars, or between points along a curve, in points.
    var spacing = 9.6
    /// Number of bars or curve points; the scene derives it from `spacing`.
    var density = 15
    /// Share of each bar slot that is filled.
    var thickness = 0.55
    var lineWidth = 1.5
    var roundness = 1.0
    var height = 0.85
    var centered = true
    /// Puts bass in the middle and mirrors it outward.
    var symmetric = true
    var peaks = false
    var restingLine = false

    var sensitivity = 1.0
    var bass = 1.0
    var mid = 1.0
    var treble = 1.0
    var gate = 0.0
    /// Below 1 lifts quiet detail; above 1 exaggerates loud peaks.
    var contrast = 1.2
    var scale = FrequencyScale.logarithmic
    var minFrequency = 40.0
    var maxFrequency = 12_000.0
    var channel = Channel.mono
    /// Samples visible across a waveform.
    var window = 1_024

    /// Smoothing time constants, in seconds.
    var rise = 0.025
    var fall = 0.2

    var glow = 0.0
    var glowRadius = 4.0
    var trail = 0.0

    enum Limits {
        static let spacing = 4.0...60.0
        static let thickness = 0.15...1.0
        static let lineWidth = 0.5...5.0
        static let height = 0.2...1.0
        static let sensitivity = 0.2...3.0
        static let boost = 0.0...3.0
        static let gate = 0.0...0.4
        static let contrast = 0.3...2.0
        static let minFrequency = 20.0...1_000.0
        static let maxFrequency = 1_500.0...20_000.0
        static let rise = 0.001...0.25
        static let fall = 0.01...0.8
        static let glowRadius = 1.0...12.0
    }
}
