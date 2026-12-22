import Foundation
import Observation

enum FrameRate: Int, Codable, CaseIterable, Identifiable, Sendable {
    case saver = 30
    case smooth = 60
    case max = 120

    var id: Self { self }
    var title: String { "\(rawValue) fps" }
}

/// Everything the user can change, saved shortly after each change.
@MainActor
@Observable
final class SettingsStore {
    var activeID: String { didSet { changed() } }
    var isRunning: Bool { didSet { changed() } }
    var frameRate: FrameRate { didSet { changed() } }
    var pausesOnBattery: Bool { didSet { changed() } }
    private var opacities: [String: Double]
    private var scenes: [String: any SceneSettings]

    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var saveTimer: Timer?
    private static let key = "Settings"

    private struct Saved: Codable {
        var active: String?
        var isRunning: Bool?
        var frameRate: FrameRate?
        var pausesOnBattery: Bool?
        var opacities: [String: Double]?
        var scenes: [String: Data]?
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
        activeID = Catalog.kind(saved.active ?? "garden").id
        isRunning = saved.isRunning ?? true
        frameRate = saved.frameRate ?? .max
        pausesOnBattery = saved.pausesOnBattery ?? false
        opacities = saved.opacities ?? [:]
        scenes = [:]
        for kind in Catalog.all {
            if let data = saved.scenes?[kind.id], let settings = kind.decode(data) { scenes[kind.id] = settings }
        }
    }

    var activeKind: SceneKind { Catalog.kind(activeID) }

    func settings(for kind: SceneKind) -> any SceneSettings { scenes[kind.id] ?? kind.defaults }

    func opacity(for info: SceneInfo) -> Double { opacities[info.id] ?? info.opacity }

    func setOpacity(_ value: Double, for info: SceneInfo) {
        opacities[info.id] = value
        changed()
    }

    subscript<Scene: ToolbarScene>(_ scene: Scene.Type) -> Scene.Settings {
        get { scenes[scene.info.id] as? Scene.Settings ?? .init() }
        set {
            scenes[scene.info.id] = newValue
            changed()
        }
    }

    func reset(_ info: SceneInfo) {
        scenes[info.id] = nil
        opacities[info.id] = nil
        changed()
    }

    private func changed() {
        onChange()
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.save() }
        }
    }

    func save() {
        saveTimer?.invalidate()
        saveTimer = nil
        let saved = Saved(active: activeID, isRunning: isRunning, frameRate: frameRate, pausesOnBattery: pausesOnBattery, opacities: opacities,
                          scenes: scenes.compactMapValues { try? JSONEncoder().encode($0) })
        if let data = try? JSONEncoder().encode(saved) { defaults.set(data, forKey: Self.key) }
    }
}
