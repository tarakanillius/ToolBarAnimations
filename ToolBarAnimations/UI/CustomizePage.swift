import SwiftUI

/// Themes and controls of one animation, built from what the scene describes.
struct CustomizePage<Scene: ToolbarScene>: View {
    @Bindable var store: SettingsStore
    let engine: Engine

    private let kind = SceneKind(Scene.self)
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
    private var settings: Scene.Settings { store[Scene.self] }

    var body: some View {
        ScenePreview(kind: kind, settings: settings, engine: engine)
            .frame(height: 52)
            .clipShape(.rect(cornerRadius: 14, style: .continuous))
            .opacity(store.opacity(for: Scene.info))
            .background(Color(white: 0.06), in: .rect(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(Scene.info.summary).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if Scene.traits(for: settings).usesAudio { AudioStatusRow(engine: engine) }
                if Scene.themes.count > 1 {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle("Themes")
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(Scene.themes) { theme in
                                SceneCard(title: theme.name, kind: kind, settings: theme.settings, isSelected: theme.settings == settings, engine: engine, height: 34) {
                                    store[Scene.self] = theme.settings
                                }
                            }
                        }
                    }
                }
                ForEach(Array(Scene.controls.enumerated()), id: \.offset) { _, group in
                    let visible = group.controls.enumerated().filter { $0.element.isVisible(settings) }
                    if !visible.isEmpty {
                        Card(group.title) {
                            ForEach(visible, id: \.offset) { ControlRow(control: $0.element, settings: Binding { store[Scene.self] } set: { store[Scene.self] = $0 }) }
                        }
                    }
                }
                Card("Menu bar") {
                    SliderRow("Opacity", Binding { store.opacity(for: Scene.info) } set: { store.setOpacity($0, for: Scene.info) }, in: 0.1...1, format: .percent)
                }
                Button("Reset \(Scene.info.title)") { store.reset(Scene.info) }.controlSize(.small)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 18)
        }
        .scrollIndicators(.never)
    }
}

private struct ControlRow<Settings: SceneSettings>: View {
    let control: Control<Settings>
    @Binding var settings: Settings

    var body: some View {
        switch control.kind {
        case let .slider(path, range, format, curve):
            SliderRow(control.title, $settings[dynamicMember: path], in: range, format: format, curve: curve)
        case let .toggle(path):
            ToggleRow(control.title, $settings[dynamicMember: path])
        case let .color(path):
            ColorPicker(control.title, selection: $settings[dynamicMember: path].swiftUI, supportsOpacity: false).font(.callout)
        case let .choice(options, get, set):
            ChoiceRow(title: control.title, options: options, selection: Binding { get(settings) } set: { set(&settings, $0) })
        }
    }
}

private struct AudioStatusRow: View {
    let engine: Engine

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(text)
            if needsHelp { Button("Fix…") { SystemSettings.openAudioPrivacy() }.buttonStyle(.link) }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var needsHelp: Bool {
        switch engine.audioStatus {
        case .unheard, .failed: true
        default: false
        }
    }

    private var text: String {
        switch engine.audioStatus {
        case .off: engine.isShowingDemo ? "Showing a demo" : "Off"
        case .waiting: engine.isShowingDemo ? "Nothing playing, showing a demo" : "Waiting for sound"
        case .live: "Listening"
        case .unheard: "No sound received. Check permission."
        case .failed(let message): message
        }
    }

    private var tint: Color {
        switch engine.audioStatus {
        case .off, .waiting: .secondary
        case .live: .green
        case .unheard, .failed: .orange
        }
    }
}

enum SystemSettings {
    @MainActor static func openAudioPrivacy() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
