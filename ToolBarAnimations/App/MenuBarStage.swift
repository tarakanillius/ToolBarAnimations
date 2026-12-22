import AppKit

/// Puts the active scene behind the menu bar of every screen.
@MainActor
final class MenuBarStage: NSObject {
    private let store: SettingsStore
    private let engine: Engine
    private var bars: [BarWindow] = []

    /// Follows the menu bar, which turns light or dark with the wallpaper.
    var appearance: NSAppearance? {
        didSet { if appearance?.isDark != oldValue?.isDark { refresh() } }
    }

    init(store: SettingsStore, engine: Engine) {
        self.store = store
        self.engine = engine
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(rebuild), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        engine.bars = { [weak self] in
            // Skip menu bars that are covered or belong to a full-screen space.
            self?.bars.filter { $0.occlusionState.contains(.visible) } ?? []
        }
        rebuild()
    }

    @objc private func rebuild() {
        for bar in bars { bar.close() }
        bars = NSScreen.screens.compactMap(BarWindow.init)
        refresh()
    }

    func refresh() {
        let kind = store.activeKind
        for bar in bars {
            bar.show(kind, store.settings(for: kind), opacity: store.opacity(for: kind.info), isDark: appearance?.isDark ?? true)
            if engine.isPlaying { bar.orderFrontRegardless() } else { bar.orderOut(nil) }
        }
        engine.settingsChanged()
    }
}

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]).map { $0 == .darkAqua || $0 == .vibrantDark } ?? true }
}

/// A transparent, click-through window exactly behind one menu bar's text and icons.
final class BarWindow: NSPanel, SceneHost {
    let player = ScenePlayer()
    private let mirror: MirrorView
    /// Camera housing in points from the left edge.
    private let notch: ClosedRange<CGFloat>?
    private var isMirrored = false

    init?(screen: NSScreen) {
        let height = screen.frame.maxY - screen.visibleFrame.maxY
        // No gap at the top means this screen has no menu bar, or hides it automatically.
        guard height > 10 else { return nil }
        let frame = CGRect(x: screen.frame.minX, y: screen.visibleFrame.maxY, width: screen.frame.width, height: height)
        mirror = MirrorView(frame: CGRect(origin: .zero, size: frame.size))
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea, left.maxX < right.minX {
            notch = (left.maxX - screen.frame.minX)...(right.minX - screen.frame.minX)
        } else {
            notch = nil
        }
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        level = .mainMenu
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        contentView = mirror
        mirror.layer?.addSublayer(player.layer)
        setFrame(frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // AppKit would otherwise push the window down, out of the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func show(_ kind: SceneKind, _ settings: any SceneSettings, opacity: Double, isDark: Bool) {
        isMirrored = notch != nil && kind.traits(settings).isMirrored
        var size = frame.size
        if isMirrored, let notch { size.width = notch.lowerBound }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mirror.isMirrored = isMirrored
        player.layer.opacity = Float(opacity)
        player.layer.frame = CGRect(origin: .zero, size: size)
        CATransaction.commit()
        player.configure(kind: kind, settings: settings, size: size, scale: backingScaleFactor, notch: isMirrored ? nil : notch, isDark: isDark)
    }

    /// The pointer in pixels, if it is in the menu bar or just below it.
    func scenePoint(_ point: CGPoint) -> SIMD2<Float>? {
        guard point.x >= frame.minX, point.x <= frame.maxX, point.y >= frame.minY - 30 else { return nil }
        var x = point.x - frame.minX
        if isMirrored, x > frame.width / 2 { x = frame.width - x }
        return SIMD2(Float(x * backingScaleFactor), Float((frame.maxY - point.y) * backingScaleFactor))
    }
}

/// Can repeat its content flipped around the vertical center line. The window server does the copying.
private final class MirrorView: NSView {
    var isMirrored = false {
        didSet { if isMirrored != oldValue { needsLayout = true } }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        guard let replicator = layer as? CAReplicatorLayer else { return }
        replicator.instanceCount = isMirrored ? 2 : 1
        // The flip happens around the anchor point, which AppKit puts in a corner.
        let shift = replicator.bounds.width * (1 - 2 * replicator.anchorPoint.x)
        replicator.instanceTransform = CATransform3DScale(CATransform3DMakeTranslation(shift, 0, 0), -1, 1, 1)
    }

    override func makeBackingLayer() -> CALayer { CAReplicatorLayer() }
}
