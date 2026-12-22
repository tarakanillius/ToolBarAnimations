import SwiftUI

struct PanelView: View {
    static let size = CGSize(width: 388, height: 620)

    @Bindable var store: SettingsStore
    let engine: Engine
    @State private var page = Self.initialPage

    enum Page: Equatable { case gallery, customize, settings }

    /// Development aid: `--open-panel customize` starts on that page.
    private static var initialPage: Page {
        switch CommandLine.arguments.last {
        case "customize": .customize
        case "settings": .settings
        default: .gallery
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
            switch page {
            case .gallery: GalleryPage(store: store, engine: engine) { go(.customize) }
            case .customize: store.activeKind.customizePage(store, engine)
            case .settings: SettingsPage(store: store, engine: engine)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
    }

    private var header: some View {
        HStack(spacing: 8) {
            if page == .gallery {
                VStack(alignment: .leading, spacing: 2) {
                    Text("ToolBar Animations").font(.title3.weight(.semibold))
                    Text(store.isRunning ? "\(store.activeKind.info.title) is playing" : "Off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                roundButton("Settings", icon: "gearshape") { go(.settings) }
            } else {
                roundButton("Back", icon: "chevron.left") { go(.gallery) }.keyboardShortcut(.cancelAction)
                Text(page == .settings ? "Settings" : store.activeKind.info.title).font(.title3.weight(.semibold))
                Spacer()
            }
            Toggle("Animate menu bar", isOn: $store.isRunning)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .frame(height: 38)
    }

    private func roundButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body.weight(.medium))
                .frame(width: 28, height: 28)
                .background(.quaternary.opacity(0.7), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private func go(_ next: Page) { withAnimation(.snappy(duration: 0.2)) { page = next } }
}
