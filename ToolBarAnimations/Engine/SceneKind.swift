import SwiftUI

/// A scene type with its settings type hidden, so the app can treat all animations alike.
@MainActor
struct SceneKind: Identifiable {
    let type: any ToolbarScene.Type
    let info: SceneInfo
    nonisolated var id: String { info.id }

    let defaults: any SceneSettings
    let themeNames: [String]
    let themeSettings: (Int) -> any SceneSettings
    let traits: (any SceneSettings) -> SceneTraits
    let make: (any SceneSettings, Layout) -> any ToolbarScene
    let decode: (Data) -> (any SceneSettings)?
    let isEqual: (any SceneSettings, any SceneSettings) -> Bool
    let customizePage: (SettingsStore, Engine) -> AnyView

    init<Scene: ToolbarScene>(_ scene: Scene.Type) {
        type = scene
        info = scene.info
        defaults = Scene.Settings()
        themeNames = scene.themes.map(\.name)
        themeSettings = { scene.themes[$0].settings }
        traits = { scene.traits(for: $0 as? Scene.Settings ?? .init()) }
        make = { Scene(settings: $0 as? Scene.Settings ?? .init(), layout: $1) }
        decode = { Scene.Settings.lenient(from: $0) }
        isEqual = { ($0 as? Scene.Settings) == ($1 as? Scene.Settings) }
        customizePage = { AnyView(CustomizePage<Scene>(store: $0, engine: $1)) }
    }
}

extension ToolbarScene {
    /// Used through `any ToolbarScene`, where the settings type is unknown.
    func applyAny(_ settings: any SceneSettings) -> Bool {
        guard let settings = settings as? Settings else { return false }
        return apply(settings)
    }
}

extension SceneSettings {
    /// Fills anything missing from older data with defaults, so adding a setting never loses the rest.
    static func lenient(from data: Data) -> Self? {
        if let settings = try? JSONDecoder().decode(Self.self, from: data) { return settings }
        guard let base = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(Self())) as? [String: Any],
              let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var result = base
        for (key, value) in saved where base[key] != nil {
            var candidate = result
            candidate[key] = value
            if let data = try? JSONSerialization.data(withJSONObject: candidate), (try? JSONDecoder().decode(Self.self, from: data)) != nil {
                result = candidate
            }
        }
        return (try? JSONSerialization.data(withJSONObject: result)).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }
}
