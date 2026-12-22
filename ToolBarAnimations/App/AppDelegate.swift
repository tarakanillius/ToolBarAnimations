import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var store: SettingsStore?
    private var engine: Engine?
    private var statusItem: StatusItemController?
    private var stage: MenuBarStage?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Unit tests are hosted by the app but must not touch audio, settings or the menu bar.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }

        let store = SettingsStore()
        // Development aid: `--scene snow` starts with that animation.
        if let i = CommandLine.arguments.firstIndex(of: "--scene"), i + 1 < CommandLine.arguments.count {
            store.activeID = Catalog.kind(CommandLine.arguments[i + 1]).id
        }
        let engine = Engine(store: store)
        let stage = MenuBarStage(store: store, engine: engine)
        let statusItem = StatusItemController(store: store, engine: engine)
        statusItem.onAppearanceChange = { stage.appearance = $0 }
        store.onChange = { stage.refresh() }
        self.store = store
        self.engine = engine
        self.stage = stage
        self.statusItem = statusItem
        engine.start()

        if CommandLine.arguments.contains("--open-panel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { statusItem.showPanel(pinned: true) }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store?.save()
        engine?.stop()
    }
}
