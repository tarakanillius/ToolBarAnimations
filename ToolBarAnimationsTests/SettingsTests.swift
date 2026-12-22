import XCTest
@testable import ToolBarAnimations

@MainActor
final class SettingsTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "ToolBarAnimationsTests"

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() async throws { defaults.removePersistentDomain(forName: suite) }

    func testSettingsSurviveRelaunch() {
        let store = SettingsStore(defaults: defaults)
        store.activeID = "snow"
        store.frameRate = .smooth
        store[SnowScene.self].amount = 0.9
        store.setOpacity(0.4, for: SnowScene.info)
        store.save()

        let reopened = SettingsStore(defaults: defaults)
        XCTAssertEqual(reopened.activeID, "snow")
        XCTAssertEqual(reopened.frameRate, .smooth)
        XCTAssertEqual(reopened[SnowScene.self].amount, 0.9)
        XCTAssertEqual(reopened.opacity(for: SnowScene.info), 0.4)
    }

    func testFirstLaunchRunsAt120() {
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.frameRate, .max)
        XCTAssertTrue(store.isRunning)
    }

    func testResetRestoresTheScene() {
        let store = SettingsStore(defaults: defaults)
        store[SnowScene.self].wind = 1
        store.setOpacity(0.2, for: SnowScene.info)
        store.reset(SnowScene.info)
        XCTAssertEqual(store[SnowScene.self], SnowSettings())
        XCTAssertEqual(store.opacity(for: SnowScene.info), SnowScene.info.opacity)
    }

    func testDamagedAndMissingValuesFallBackToDefaults() throws {
        let data = Data(#"{"amount": 0.8, "speed": "fast", "unknown": 3}"#.utf8)
        let settings = try XCTUnwrap(SnowSettings.lenient(from: data))
        XCTAssertEqual(settings.amount, 0.8)
        XCTAssertEqual(settings.speed, SnowSettings().speed)
        XCTAssertNil(SnowSettings.lenient(from: Data("nonsense".utf8)))
    }

    func testEverySceneStoresItsSettings() throws {
        for kind in Catalog.all {
            for i in kind.themeNames.indices {
                let settings = kind.themeSettings(i)
                let restored = try XCTUnwrap(kind.decode(JSONEncoder().encode(settings)))
                XCTAssertTrue(kind.isEqual(settings, restored), "\(kind.id) \(kind.themeNames[i])")
            }
        }
    }
}
