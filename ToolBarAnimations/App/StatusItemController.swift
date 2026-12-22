import AppKit
import SwiftUI

/// The menu bar icon: left click opens the panel, right click a short menu.
@MainActor
final class StatusItemController: NSObject, NSPopoverDelegate {
    private let store: SettingsStore
    private let engine: Engine
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var closedAt = 0.0

    /// Reports whether the menu bar is currently light or dark.
    var onAppearanceChange: ((NSAppearance) -> Void)? {
        didSet { if let button = item.button { onAppearanceChange?(button.effectiveAppearance) } }
    }

    init(store: SettingsStore, engine: Engine) {
        self.store = store
        self.engine = engine
        super.init()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self

        guard let button = item.button else { return }
        button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "ToolBar Animations")
        button.toolTip = "ToolBar Animations"
        button.target = self
        button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        let probe = ProbeView(frame: button.bounds)
        probe.autoresizingMask = [.width, .height]
        probe.onEnterWindow = { [engine] in engine.attach(to: $0) }
        probe.onAppearanceChange = { [weak self] in self?.onAppearanceChange?($0) }
        button.addSubview(probe)
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else if popover.isShown {
            popover.close()
        } else if CACurrentMediaTime() - closedAt > 0.2 {
            // Clicking the item also dismisses the popover; don't reopen it straight away.
            showPanel()
        }
    }

    /// A pinned panel ignores outside clicks; used by the `--open-panel` development aid.
    func showPanel(pinned: Bool = false) {
        guard let button = item.button else { return }
        let panel = NSHostingController(rootView: PanelView(store: store, engine: engine))
        // The size is fixed; letting SwiftUI report it late would misplace the popover.
        panel.sizingOptions = []
        popover.contentViewController = panel
        popover.contentSize = PanelView.size
        popover.behavior = pinned ? .applicationDefined : .transient
        engine.setPanelOpen(true)
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        // Picking a color happens in a separate window.
        !(NSColorPanel.sharedColorPanelExists && NSColorPanel.shared.isVisible)
    }

    func popoverDidClose(_ notification: Notification) {
        closedAt = CACurrentMediaTime()
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.orderOut(nil) }
        popover.contentViewController = nil
        engine.setPanelOpen(false)
    }

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Animate Menu Bar", action: #selector(toggleRunning), keyEquivalent: "").state = store.isRunning ? .on : .off
        menu.addItem(.separator())
        for kind in Catalog.all {
            let entry = menu.addItem(withTitle: kind.info.title, action: #selector(choose), keyEquivalent: "")
            entry.image = NSImage(systemSymbolName: kind.info.symbol, accessibilityDescription: nil)
            entry.representedObject = kind.id
            entry.state = kind.id == store.activeID ? .on : .off
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit ToolBar Animations", action: #selector(quit), keyEquivalent: "q")
        for entry in menu.items where entry.action != nil { entry.target = self }
        // Attaching the menu only for this click keeps left click free for the panel.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func toggleRunning() { store.isRunning.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func choose(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        store.activeID = id
        store.isRunning = true
    }
}

/// An invisible view that notices when its window and appearance change.
private final class ProbeView: NSView {
    var onEnterWindow: ((NSView) -> Void)?
    var onAppearanceChange: ((NSAppearance) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { onEnterWindow?(self) }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onAppearanceChange?(effectiveAppearance)
    }
}
