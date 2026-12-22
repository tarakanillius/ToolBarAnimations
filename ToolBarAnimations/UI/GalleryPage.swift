import SwiftUI

/// All animations as live pictures. One click turns one on.
struct GalleryPage: View {
    let store: SettingsStore
    let engine: Engine
    let customize: () -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 2)

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(Catalog.all) { kind in
                    SceneCard(title: kind.info.title, kind: kind, settings: store.settings(for: kind), isSelected: store.activeID == kind.id, engine: engine) {
                        store.activeID = kind.id
                        store.isRunning = true
                    } customize: {
                        store.activeID = kind.id
                        customize()
                    }
                    .help(kind.info.summary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
        .scrollIndicators(.never)

        Button(action: customize) {
            Label("Customize \(store.activeKind.info.title)", systemImage: "slider.horizontal.3")
                .font(.callout.weight(.medium))
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(.quaternary.opacity(0.7), in: .rect(cornerRadius: 10, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(alignment: .top) { Divider().opacity(0.6) }
    }
}

struct SceneCard: View {
    let title: String
    let kind: SceneKind
    let settings: any SceneSettings
    let isSelected: Bool
    let engine: Engine
    var height: CGFloat = 46
    let action: () -> Void
    var customize: (() -> Void)?

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ScenePreview(kind: kind, settings: settings, engine: engine)
                    .frame(height: height)
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(.white.opacity(isHovering ? 0.25 : 0.08)) }
                    .overlay { shape.strokeBorder(.tint, lineWidth: isSelected ? 2 : 0) }
                Label(title, systemImage: kind.info.symbol)
                    .labelStyle(CompactLabel(showsIcon: customize != nil))
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if let customize, isHovering {
                Button("Customize \(title)", systemImage: "slider.horizontal.3", action: customize)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.white)
                    .padding(5)
                    .background(.black.opacity(0.55), in: .circle)
                    .padding(5)
            }
        }
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 11, style: .continuous) }
}

private struct CompactLabel: LabelStyle {
    let showsIcon: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            if showsIcon { configuration.icon.imageScale(.small) }
            configuration.title
        }
    }
}

/// A live picture of a scene on a dark background, like a menu bar.
struct ScenePreview: View {
    let kind: SceneKind
    let settings: any SceneSettings
    let engine: Engine

    var body: some View {
        PlayerView(kind: kind, settings: settings, engine: engine).background(Color(white: 0.06))
    }
}

private struct PlayerView: NSViewRepresentable {
    let kind: SceneKind
    let settings: any SceneSettings
    let engine: Engine

    func makeNSView(context: Context) -> PreviewHost { PreviewHost(engine: engine) }
    func updateNSView(_ view: PreviewHost, context: Context) { view.show(kind, settings) }
}

private final class PreviewHost: NSView {
    private let player = ScenePlayer(isPreview: true)
    private let engine: Engine
    private var content: (SceneKind, any SceneSettings)?

    init(engine: Engine) {
        self.engine = engine
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(player.layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refresh()
        if window == nil { engine.removePreview(player) } else { engine.addPreview(player) }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        refresh()
    }

    func show(_ kind: SceneKind, _ settings: any SceneSettings) {
        content = (kind, settings)
        refresh()
    }

    private func refresh() {
        guard let window, let (kind, settings) = content, bounds.width > 10 else { return }
        player.layer.frame = bounds
        player.configure(kind: kind, settings: settings, size: bounds.size, scale: window.backingScaleFactor)
        engine.wake()
    }
}
