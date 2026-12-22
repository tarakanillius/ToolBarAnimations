import SwiftUI

/// Settings of one animation. Give every property a default; `init()` is the first-launch look.
protocol SceneSettings: Codable, Equatable, Sendable {
    init()
}

/// One animation that fills the menu bar.
///
/// The engine calls `step` and then `draw` once per frame, 120 times a second. The CPU only
/// moves things and describes them; the GPU does all the painting. Frames are prepared in
/// batches, so never read the clock or the pointer directly: use what `step` gets.
/// Do expensive work (sprite sheets, buffers, tables) in `init`.
@MainActor
protocol ToolbarScene: AnyObject, SendableMetatype {
    associatedtype Settings: SceneSettings

    static var info: SceneInfo { get }
    /// Ready-made settings; the first one should equal `Settings()`.
    static var themes: [Theme<Settings>] { get }
    static var controls: [ControlGroup<Settings>] { get }
    /// How the engine should run the scene. Most scenes keep the default.
    static func traits(for settings: Settings) -> SceneTraits

    /// Start in a steady state, as if the animation had been running for a while.
    init(settings: Settings, layout: Layout)
    func step(_ dt: Float, _ input: SceneInput)
    func draw(in frame: Frame)

    /// Takes over new settings without restarting. Return false to be rebuilt instead.
    func apply(_ settings: Settings) -> Bool
    /// True while nothing moves, which lets the engine sleep.
    var isAtRest: Bool { get }
}

extension ToolbarScene {
    static func traits(for settings: Settings) -> SceneTraits { SceneTraits() }
    func apply(_ settings: Settings) -> Bool { false }
    var isAtRest: Bool { false }
}

struct SceneInfo: Sendable {
    /// Stable name used to store settings.
    let id: String
    let title: String
    /// SF Symbol.
    let symbol: String
    let summary: String
    /// Opacity on first use. Lower it for scenes that cover the whole menu bar.
    var opacity = 1.0
}

struct SceneTraits: Equatable, Sendable {
    /// Draw only the left half (up to the notch) and mirror it to the right.
    var isMirrored = false
    var usesAudio = false
}

struct SceneInput {
    /// Pointer position in pixels while it is in or near the menu bar.
    var pointer: SIMD2<Float>?
    /// Current system sound; only set for scenes that use audio, nil in silence.
    var signal: SignalAnalyzer?
    /// Counts sound snapshots, so scenes can tell when `signal` holds something new.
    var signalID = 0
    /// Time covered by the current snapshot.
    var signalSpan: Float = 0
}

/// The area a scene draws in. All coordinates are pixels, with y pointing down.
struct Layout: Equatable, Sendable {
    var width: Float
    var height: Float
    /// Pixels per point.
    var scale: Float
    /// Pixels hidden behind the camera housing.
    var notch: ClosedRange<Float>?
    /// Whether the menu bar text is white.
    var isDark = true
    /// True for the small pictures in the panel.
    var isPreview = false

    /// Width in points, for amounts such as "flakes per 100 points".
    var points: Float { width / scale }

    func isHidden(_ x: Float, margin: Float = 0) -> Bool {
        guard let notch else { return false }
        return x - margin > notch.lowerBound && x + margin < notch.upperBound
    }
}

struct Theme<Settings: SceneSettings>: Identifiable {
    let name: String
    let settings: Settings
    var id: String { name }

    init(_ name: String, _ configure: (inout Settings) -> Void = { _ in }) {
        self.name = name
        var settings = Settings()
        configure(&settings)
        self.settings = settings
    }
}

/// A titled set of controls in the customization page.
struct ControlGroup<Settings: SceneSettings> {
    let title: String
    let controls: [Control<Settings>]

    init(_ title: String, _ controls: [Control<Settings>]) {
        self.title = title
        self.controls = controls
    }
}

/// Describes one setting; the panel builds the matching row.
struct Control<Settings: SceneSettings> {
    enum Kind {
        case slider(WritableKeyPath<Settings, Double>, ClosedRange<Double>, ValueFormat, curve: Double)
        case toggle(WritableKeyPath<Settings, Bool>)
        case color(WritableKeyPath<Settings, RGBA>)
        case choice(options: [String], get: (Settings) -> Int, set: (inout Settings, Int) -> Void)
    }

    let title: String
    let kind: Kind
    var isVisible: (Settings) -> Bool = { _ in true }

    /// `curve` above 1 gives small values more of the slider's travel.
    static func slider(_ title: String, _ path: WritableKeyPath<Settings, Double>, _ range: ClosedRange<Double>, _ format: ValueFormat = .percent, curve: Double = 1) -> Self {
        Self(title: title, kind: .slider(path, range, format, curve: curve))
    }

    static func toggle(_ title: String, _ path: WritableKeyPath<Settings, Bool>) -> Self {
        Self(title: title, kind: .toggle(path))
    }

    static func color(_ title: String, _ path: WritableKeyPath<Settings, RGBA>) -> Self {
        Self(title: title, kind: .color(path))
    }

    /// Options are named after the enum's raw values.
    static func choice<Value: CaseIterable & Equatable & RawRepresentable>(_ title: String, _ path: WritableKeyPath<Settings, Value>) -> Self where Value.RawValue == String {
        let all = Array(Value.allCases)
        return Self(title: title, kind: .choice(
            options: all.map { $0.rawValue.prefix(1).uppercased() + $0.rawValue.dropFirst() },
            get: { all.firstIndex(of: $0[keyPath: path]) ?? 0 },
            set: { $0[keyPath: path] = all[$1] }
        ))
    }

    func when(_ condition: @escaping (Settings) -> Bool) -> Self {
        var copy = self
        copy.isVisible = condition
        return copy
    }
}
