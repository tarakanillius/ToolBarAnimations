import AudioToolbox
import CoreAudio
import Foundation
import os

/// Captures system output through a Core Audio process tap.
///
/// Audio hardware runs only while some app is playing. The rest of the time this
/// waits on a property listener, which costs nothing.
final class SystemAudioTap: @unchecked Sendable {
    enum State: Equatable, Sendable {
        case off
        case waiting
        case listening
        case failed(String)
    }

    private let ring: SampleRing
    private let onState: @MainActor (State) -> Void
    private let queue = DispatchQueue(label: "visualizer.audio-tap", qos: .userInitiated)
    private let log = Logger(subsystem: "ToolBarAnimations", category: "tap")

    // Everything below is confined to `queue`.
    private var enabled = false
    private var state = State.off
    /// Fresh sound is needed 30 times a second; smaller buffers would only wake the CPU more.
    private static let bufferFrames: UInt32 = 1_024
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var aggregate = AudioObjectID(kAudioObjectUnknown)
    private var ioProc: AudioDeviceIOProcID?
    private var isCapturing = false
    private var observedDevice = AudioObjectID(kAudioObjectUnknown)
    /// Processes whose playback is being watched while capture is stopped or running.
    private var observedProcesses = Set<AudioObjectID>()
    private var isObservingSystem = false
    private lazy var defaultDeviceChanged: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.rebuild() }
    private lazy var activityChanged: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.startIfPlaying() }
    private lazy var processesChanged: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        guard let self, enabled else { return }
        observeProcesses()
        startIfPlaying()
    }

    init(ring: SampleRing, onState: @escaping @MainActor (State) -> Void) {
        self.ring = ring
        self.onState = onState
    }

    // MARK: Control

    func setEnabled(_ value: Bool) {
        queue.async { [self] in
            guard value != enabled else { return }
            enabled = value
            if value {
                observeSystem()
                rebuild()
            } else {
                teardown()
                report(.off)
            }
        }
    }

    /// Recreates the tap, for example after the Mac wakes from sleep.
    func restart() {
        queue.async { [self] in rebuild() }
    }

    /// Stops the audio hardware when no app is playing. Reports whether something still is.
    func suspendIfUnused(_ completion: @escaping @MainActor (_ isPlaying: Bool) -> Void) {
        queue.async { [self] in
            let playing = Self.isAnotherProcessPlaying()
            if !playing, isCapturing {
                stopCapture()
                report(.waiting)
            }
            DispatchQueue.main.async { completion(playing) }
        }
    }

    func shutdown() {
        queue.sync {
            enabled = false
            teardown()
        }
    }

    // MARK: Lifecycle

    private func rebuild() {
        guard enabled else { return }
        teardown()
        observeActivity()
        report(.waiting)
        startIfPlaying()
    }

    private func startIfPlaying() {
        guard enabled, !isCapturing, Self.isAnotherProcessPlaying() else { return }
        do {
            if aggregate == kAudioObjectUnknown { try createTap() }
            try check(AudioDeviceStart(aggregate, ioProc), "start audio capture")
            isCapturing = true
            report(.listening)
        } catch {
            log.error("\(error.localizedDescription, privacy: .public)")
            teardown()
            // Keep listening so the next playback can retry.
            observeActivity()
            report(.failed(error.localizedDescription))
        }
    }

    private func createTap() throws {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.name = "ToolBar Animations"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try check(AudioHardwareCreateProcessTap(description, &tap), "create the system audio tap")

        var format = AudioStreamBasicDescription()
        try check(Self.read(tap, kAudioTapPropertyFormat, into: &format), "read the audio format")
        guard format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mBitsPerChannel == 32 else {
            throw TapError(message: "The system audio format is not supported.")
        }
        ring.setSampleRate(format.mSampleRate)

        // The aggregate holds only the tap, so the output device is never touched.
        let composition: [String: Any] = [
            kAudioAggregateDeviceNameKey: "ToolBar Animations",
            kAudioAggregateDeviceUIDKey: "ToolBarAnimations.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]],
        ]
        try check(AudioHardwareCreateAggregateDevice(composition as CFDictionary, &aggregate), "create the capture device")
        applyBufferFrames()

        // `ring` outlives the IO proc: it is destroyed in `teardown()` while `self` holds the ring.
        let context = Unmanaged.passUnretained(ring).toOpaque()
        try check(AudioDeviceCreateIOProcID(aggregate, captureCallback, context, &ioProc), "attach to the capture device")
    }

    private func applyBufferFrames() {
        guard aggregate != kAudioObjectUnknown else { return }
        var address = Self.address(kAudioDevicePropertyBufferFrameSize)
        var frames = Self.bufferFrames
        AudioObjectSetPropertyData(aggregate, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &frames)
    }

    private func stopCapture() {
        guard isCapturing else { return }
        AudioDeviceStop(aggregate, ioProc)
        isCapturing = false
    }

    private func teardown() {
        stopCapture()
        stopObservingActivity()
        if aggregate != kAudioObjectUnknown {
            if let ioProc { AudioDeviceDestroyIOProcID(aggregate, ioProc) }
            AudioHardwareDestroyAggregateDevice(aggregate)
        }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        ioProc = nil
        aggregate = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    private func report(_ newState: State) {
        guard newState != state else { return }
        state = newState
        DispatchQueue.main.async { [onState] in onState(newState) }
    }

    // MARK: Listeners

    private func observeSystem() {
        guard !isObservingSystem else { return }
        isObservingSystem = true
        let system = AudioObjectID(kAudioObjectSystemObject)
        // A restarted audio service forgets every tap, so it needs the same rebuild as a new device.
        for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyServiceRestarted] {
            var address = Self.address(selector)
            AudioObjectAddPropertyListenerBlock(system, &address, queue, defaultDeviceChanged)
        }
        var address = Self.address(kAudioHardwarePropertyProcessObjectList)
        AudioObjectAddPropertyListenerBlock(system, &address, queue, processesChanged)
    }

    /// The default device alone is not enough: an app can play to another device, or start while
    /// the default one is still running for someone else, and neither changes the device's state.
    private func observeProcesses() {
        let current = Set(Self.processes())
        var address = Self.address(kAudioProcessPropertyIsRunning)
        for process in observedProcesses.subtracting(current) {
            AudioObjectRemovePropertyListenerBlock(process, &address, queue, activityChanged)
        }
        for process in current.subtracting(observedProcesses) {
            AudioObjectAddPropertyListenerBlock(process, &address, queue, activityChanged)
        }
        observedProcesses = current
    }

    private func observeActivity() {
        observeProcesses()
        var device = AudioObjectID(kAudioObjectUnknown)
        guard observedDevice == kAudioObjectUnknown,
              Self.read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, into: &device) == noErr,
              device != kAudioObjectUnknown else { return }
        observedDevice = device
        var address = Self.address(kAudioDevicePropertyDeviceIsRunningSomewhere)
        AudioObjectAddPropertyListenerBlock(device, &address, queue, activityChanged)
    }

    private func stopObservingActivity() {
        var running = Self.address(kAudioProcessPropertyIsRunning)
        for process in observedProcesses {
            AudioObjectRemovePropertyListenerBlock(process, &running, queue, activityChanged)
        }
        observedProcesses = []
        guard observedDevice != kAudioObjectUnknown else { return }
        var address = Self.address(kAudioDevicePropertyDeviceIsRunningSomewhere)
        AudioObjectRemovePropertyListenerBlock(observedDevice, &address, queue, activityChanged)
        observedDevice = AudioObjectID(kAudioObjectUnknown)
    }

    // MARK: Core Audio helpers

    private static func processes() -> [AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.stride)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &processes) == noErr else { return [] }
        // The list can shrink between the two calls.
        return Array(processes.prefix(Int(size) / MemoryLayout<AudioObjectID>.stride))
    }

    private static func isAnotherProcessPlaying() -> Bool {
        let me = getpid()
        return processes().contains { process in
            var running: UInt32 = 0
            var pid: pid_t = 0
            return read(process, kAudioProcessPropertyIsRunningOutput, into: &running) == noErr && running != 0
                && read(process, kAudioProcessPropertyPID, into: &pid) == noErr && pid != me
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, into value: inout T) -> OSStatus {
        var address = address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value)
    }

    private func check(_ status: OSStatus, _ action: String) throws {
        guard status == noErr else { throw TapError(message: "Could not \(action) (error \(status)).") }
    }
}

private struct TapError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Runs on Core Audio's real-time thread.
private func captureCallback(
    _: AudioObjectID,
    _: UnsafePointer<AudioTimeStamp>,
    input: UnsafePointer<AudioBufferList>,
    _: UnsafePointer<AudioTimeStamp>,
    _: UnsafeMutablePointer<AudioBufferList>,
    _: UnsafePointer<AudioTimeStamp>,
    context: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let context else { return noErr }
    Unmanaged<SampleRing>.fromOpaque(context).takeUnretainedValue().write(input)
    return noErr
}
