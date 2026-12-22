import AppKit
import Observation

/// A place in a menu bar where a scene plays.
@MainActor
protocol SceneHost: AnyObject {
    var player: ScenePlayer { get }
    /// Converts a screen position to pixels of the scene, if it is in or near the menu bar.
    func scenePoint(_ point: CGPoint) -> SIMD2<Float>?
}

/// Keeps every visible scene supplied with frames.
///
/// The app wakes a few times a second, prepares the frames until the next wake-up and sleeps
/// again. Waking costs more than drawing, so it does that rarely, and more often only while
/// something has to answer quickly: the pointer near the menu bar, an open panel, or music.
@MainActor
@Observable
final class Engine: NSObject {
    enum AudioStatus: Equatable {
        case off, waiting, live
        /// An app is playing but only silence arrives, which usually means missing permission.
        case unheard
        case failed(String)
    }

    private(set) var audioStatus = AudioStatus.off
    /// True while previews that follow sound run on the built-in demo loop.
    private(set) var isShowingDemo = false

    @ObservationIgnored private let store: SettingsStore
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private weak var linkView: NSView?
    @ObservationIgnored private var displayRate = 60
    @ObservationIgnored private var previews: [ObjectIdentifier: ScenePlayer] = [:]
    @ObservationIgnored private var isPanelOpen = false
    @ObservationIgnored private var isPointerNear = false
    @ObservationIgnored private var ticksPerSecond = 0
    /// Menu bars that can currently be seen.
    @ObservationIgnored var bars: () -> [any SceneHost] = { [] }

    @ObservationIgnored private let ring = SampleRing()
    @ObservationIgnored private let analyzer = SignalAnalyzer()
    @ObservationIgnored private lazy var demo = DemoSignal()
    @ObservationIgnored private var tap: SystemAudioTap?
    @ObservationIgnored private var tapState = SystemAudioTap.State.off
    @ObservationIgnored private var signalID = 0
    @ObservationIgnored private var quietTime = 0.0
    @ObservationIgnored private var releaseTimer: Timer?
    @ObservationIgnored private var hearsNothing = false
    @ObservationIgnored private var retries = 0
    /// Development aid: `--demo` replaces system sound with the demo loop.
    @ObservationIgnored private let forcesDemo = CommandLine.arguments.contains("--demo")

    init(store: SettingsStore) {
        self.store = store
        super.init()
    }

    // MARK: Lifecycle

    func start() {
        ring.onWake { [weak self] in self?.wake() }
        tap = SystemAudioTap(ring: ring) { [weak self] state in
            self?.tapState = state
            self?.refreshStatus()
        }
        PowerSource.shared.onChange = { [weak self] in self?.settingsChanged() }
        NotificationCenter.default.addObserver(self, selector: #selector(powerModeChanged), name: .NSProcessInfoPowerStateDidChange, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(systemDidWake), name: NSWorkspace.didWakeNotification, object: nil)
        settingsChanged()
    }

    func stop() {
        link?.invalidate()
        tap?.shutdown()
    }

    /// The view decides which display paces the animation.
    func attach(to view: NSView) {
        linkView = view
        link?.invalidate()
        displayRate = view.window?.screen?.maximumFramesPerSecond ?? 60
        link = view.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
        ticksPerSecond = 0
        applyTickRate()
        wake()
    }

    func setPanelOpen(_ isOpen: Bool) {
        isPanelOpen = isOpen
        if !isOpen { isShowingDemo = false }
        settingsChanged()
    }

    func addPreview(_ player: ScenePlayer) {
        previews[ObjectIdentifier(player)] = player
        applyTickRate()
        wake()
    }

    func removePreview(_ player: ScenePlayer) {
        previews[ObjectIdentifier(player)] = nil
        applyTickRate()
    }

    /// True if the menu bar should be animated right now.
    var isPlaying: Bool {
        store.isRunning && !(store.pausesOnBattery && PowerSource.shared.isOnBattery)
    }

    func settingsChanged() {
        tap?.setEnabled(isPlaying && usesAudio && !forcesDemo)
        applyTickRate()
        refreshStatus()
        wake()
    }

    private var usesAudio: Bool { store.activeKind.traits(store.settings(for: store.activeKind)).usesAudio }

    private var framesPerSecond: Int {
        ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : min(store.frameRate.rawValue, displayRate)
    }

    private var neededTicksPerSecond: Int {
        if usesAudio || (isPanelOpen && previewsUseAudio) { return 30 }
        return isPanelOpen || isPointerNear ? 15 : 5
    }

    private var previewsUseAudio: Bool { previews.values.contains { $0.kind.map { $0.traits($0.defaults).usesAudio } ?? false } }

    private func applyTickRate() {
        guard ticksPerSecond != neededTicksPerSecond, link != nil else { return }
        ticksPerSecond = neededTicksPerSecond
        let rate = Float(ticksPerSecond)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
    }

    @objc nonisolated private func powerModeChanged() {
        DispatchQueue.main.async { self.settingsChanged() }
    }

    @objc private func systemDidWake() {
        tap?.restart()
        wake()
    }

    // MARK: Animation

    func wake() {
        quietTime = 0
        link?.isPaused = false
    }

    private func sleep() {
        link?.isPaused = true
        ring.armWake()
    }

    /// Speeds up before the pointer arrives, so scenes answer it at once.
    private func followPointer(_ mouse: CGPoint) {
        let screen = NSScreen.screens.first { $0.frame.insetBy(dx: -1, dy: -1).contains(mouse) }
        isPointerNear = screen.map { mouse.y > $0.frame.maxY - 260 } ?? false
        applyTickRate()
    }

    @objc private func tick(_ link: CADisplayLink) {
        let mouse = NSEvent.mouseLocation
        followPointer(mouse)
        let interval = 1 / Double(ticksPerSecond)
        let listens = usesAudio, showsSound = listens || (isPanelOpen && previewsUseAudio)
        let isLive = isPlaying && listens && ring.isLoud(within: 0.2)
        quietTime = isLive ? 0 : quietTime + interval
        let useDemo = !isLive && showsSound && (forcesDemo || (isPanelOpen && quietTime > 0.5))
        if isLive {
            analyzer.capture(from: ring)
        } else if useDemo {
            demo.advance(by: interval)
            analyzer.capture(from: demo.ring)
        }
        signalID &+= 1
        if isShowingDemo != useDemo { isShowingDemo = useDemo }
        if isLive != (audioStatus == .live), isLive || quietTime > 0.5 { refreshStatus() }
        updateReleaseTimer(isLive: isLive)

        var input = SceneInput(pointer: nil, signal: isLive || useDemo ? analyzer : nil, signalID: signalID)
        // Sound should be shown at once; everything else gets a buffer against hiccups.
        let margin = listens ? 0.025 : ticksPerSecond > 5 ? 0.045 : 0.06
        // Start at the next refresh. The link's own target is a whole tick away, which would only add delay.
        let refresh = max(link.duration, 0.001), late = max(0, CACurrentMediaTime() - link.timestamp)
        let now = link.timestamp + (late / refresh).rounded(.up) * refresh
        let bars = isPlaying ? bars() : []
        if !bars.isEmpty || !previews.isEmpty {
            GPU.shared.batch { batch in
                for bar in bars {
                    input.pointer = bar.scenePoint(mouse)
                    bar.player.update(in: batch, now: now, horizon: now + interval + margin, fps: framesPerSecond, input: input)
                }
                input.pointer = nil
                for preview in previews.values {
                    preview.update(in: batch, now: now, horizon: now + interval + margin, fps: 30, input: input)
                }
            }
        }
        if !isPanelOpen, quietTime > 1, bars.allSatisfy({ $0.player.isAtRest }), bars.isEmpty || listens { sleep() }
    }

    // MARK: Audio hardware

    /// While capturing silence, checks whether the audio hardware can be let go.
    private func updateReleaseTimer(isLive: Bool) {
        guard !isLive, tapState == .listening else {
            releaseTimer?.invalidate()
            releaseTimer = nil
            return
        }
        guard releaseTimer == nil else { return }
        // Repeats now and then, because an app can hold its output open while silent.
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.releaseHardwareIfUnused() }
        }
        timer.tolerance = 2
        RunLoop.main.add(timer, forMode: .common)
        releaseTimer = timer
    }

    private func releaseHardwareIfUnused() {
        tap?.suspendIfUnused { [weak self] isPlaying in
            guard let self else { return }
            hearsNothing = isPlaying && !ring.hasHeardSound
            // A tap made before permission was granted can stay silent, so try a few new ones.
            if hearsNothing, retries < 5 {
                retries += 1
                tap?.restart()
            }
            if !isPlaying {
                releaseTimer?.invalidate()
                releaseTimer = nil
            }
            refreshStatus()
        }
    }

    private func refreshStatus() {
        let new: AudioStatus = switch tapState {
        case .off: .off
        case .failed(let message): .failed(message)
        case .waiting: .waiting
        case .listening: ring.isLoud(within: 0.2) ? .live : hearsNothing ? .unheard : .waiting
        }
        if new != audioStatus { audioStatus = new }
    }
}
