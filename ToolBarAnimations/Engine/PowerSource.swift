import Foundation
import IOKit.ps

/// Tells whether the Mac runs on battery, and when that changes.
@MainActor
final class PowerSource {
    static let shared = PowerSource()

    var onChange: () -> Void = {}
    private(set) var isOnBattery = false

    private init() {
        isOnBattery = Self.read()
        guard let source = IOPSNotificationCreateRunLoopSource({ _ in
            MainActor.assumeIsolated { PowerSource.shared.refresh() }
        }, nil)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    private func refresh() {
        let new = Self.read()
        guard new != isOnBattery else { return }
        isOnBattery = new
        onChange()
    }

    private static func read() -> Bool {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        return IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPMBatteryPowerKey
    }
}
