import ServiceManagement
import SwiftUI

struct SettingsPage: View {
    @Bindable var store: SettingsStore
    let engine: Engine
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Card("General") {
                    ToggleRow("Open at login", loginBinding)
                    if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
                }
                Card("Performance") {
                    PickerRow("Frame rate", $store.frameRate, FrameRate.allCases, \.title)
                    note("120 fps needs a ProMotion display. Low Power Mode always uses 30 fps.")
                    ToggleRow("Pause on battery", $store.pausesOnBattery)
                }
                Card("Privacy") {
                    note("Only the Sound animation listens to what your Mac plays. Sound is analyzed in memory and never recorded. The microphone is not used.")
                    Button("Audio Permission…") { SystemSettings.openAudioPrivacy() }
                }
                HStack {
                    Spacer()
                    Button("Quit ToolBar Animations") { NSApp.terminate(nil) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private var loginBinding: Binding<Bool> {
        Binding(get: { opensAtLogin }, set: { enable in
            do {
                try enable ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                loginError = nil
            } catch {
                loginError = error.localizedDescription
            }
            opensAtLogin = SMAppService.mainApp.status == .enabled
        })
    }
}
