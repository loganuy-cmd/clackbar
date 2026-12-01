import Carbon.HIToolbox
import Combine
import Foundation

public enum StudioSection: String, CaseIterable, Identifiable {
    case switches = "Switches"
    case soundFeel = "Sound & Feel"
    case systemApps = "System & Apps"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .switches: return "keyboard"
        case .soundFeel: return "waveform.badge.magnifyingglass"
        case .systemApps: return "gearshape.2"
        }
    }
}

public final class TypingCoordinator: ObservableObject {
    public let packManager: SoundPackManager
    public let settings: SettingsStore
    public let audioEngine: SwitchAudioEngine
    public let keyMonitor: GlobalKeyMonitor
    public let appMonitor: AppExclusionMonitor

    @Published public var isRecordingShortcut: Bool = false
    @Published public private(set) var sessionKeystrokes: Int = 0
    @Published public private(set) var lastPressedKeyLabel: String = "—"

    // UI navigation & filter state (avoids SwiftUIMacros plugin dependency on CommandLineTools)
    @Published public var selectedSection: StudioSection = .switches
    @Published public var categoryFilter: SwitchCategory? = nil
    @Published public var switchSearchText: String = ""
    @Published public var playgroundText: String = ""
    @Published public var appCandidates: [RunningAppCandidate] = []
    @Published public var appSearchText: String = ""

    private var cancellables: Set<AnyCancellable> = []

    public var activeSwitch: SwitchPack? {
        packManager.pack(withID: settings.selectedSwitchID)
    }

    public var isPausedForExcludedApp: Bool {
        settings.isAppExcluded(bundleIdentifier: appMonitor.frontmostBundleID)
    }

    public init(
        packManager: SoundPackManager = .shared,
        settings: SettingsStore = SettingsStore(),
        startHardware: Bool = true
    ) {
        self.packManager = packManager
        self.settings = settings
        self.audioEngine = SwitchAudioEngine(packManager: packManager, startAudioHardware: startHardware)
        self.keyMonitor = GlobalKeyMonitor()
        self.appMonitor = AppExclusionMonitor()

        if packManager.pack(withID: settings.selectedSwitchID) == nil,
           let first = packManager.packs.first {
            settings.selectedSwitchID = first.id
        }

        _ = audioEngine.preloadPack(id: settings.selectedSwitchID)

        // Forward nested ObservableObject changes so views observing coordinator update seamlessly
        settings.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        keyMonitor.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        appMonitor.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        settings.onSwitchChanged = { [weak self] newPackID in
            _ = self?.audioEngine.preloadPack(id: newPackID)
        }

        keyMonitor.onKeyEvent = { [weak self] event in
            self?.handleRawKeyEvent(event)
        }

        if startHardware {
            keyMonitor.start(promptIfNeeded: false)
        }
    }

    public func refreshAppCandidates() {
        appCandidates = appMonitor.discoverSelectableApps()
    }

    public func selectSwitch(_ pack: SwitchPack, playSample: Bool = true) {
        settings.selectedSwitchID = pack.id
        _ = audioEngine.preloadPack(id: pack.id)
        if playSample {
            audioEngine.playKeyEvent(
                keyCode: UInt16(kVK_ANSI_F),
                phase: .down,
                settings: settings,
                overridePackID: pack.id
            )
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 55_000_000)
                guard let self else { return }
                self.audioEngine.playKeyEvent(
                    keyCode: UInt16(kVK_ANSI_F),
                    phase: .up,
                    settings: self.settings,
                    overridePackID: pack.id
                )
            }
        }
    }

    public func previewSwitch(_ pack: SwitchPack) {
        audioEngine.playPreviewSequence(packID: pack.id, settings: settings)
    }

    private func handleRawKeyEvent(_ event: RawKeyStrokeEvent) {
        if isRecordingShortcut && event.phase == .down && !KeyCodeMapper.isModifierKey(event.keyCode) {
            if event.keyCode == UInt16(kVK_Escape) {
                isRecordingShortcut = false
                return
            }
            let hasMod = event.flags.contains(.maskCommand)
                || event.flags.contains(.maskControl)
                || event.flags.contains(.maskAlternate)
            if hasMod {
                settings.muteShortcut = MuteShortcut(
                    keyCode: event.keyCode,
                    command: event.flags.contains(.maskCommand),
                    shift: event.flags.contains(.maskShift),
                    option: event.flags.contains(.maskAlternate),
                    control: event.flags.contains(.maskControl)
                )
                isRecordingShortcut = false
                return
            }
        }

        if settings.muteShortcutEnabled,
           event.phase == .down,
           !event.isAutoRepeat,
           settings.muteShortcut.matches(keyCode: event.keyCode, flags: event.flags) {
            settings.isEnabled.toggle()
            if settings.isEnabled {
                audioEngine.playKeyEvent(keyCode: event.keyCode, phase: .down, settings: settings)
            }
            return
        }

        guard settings.isEnabled, !isPausedForExcludedApp else { return }

        if event.isAutoRepeat && !settings.playKeyRepeat {
            return
        }

        if event.phase == .down {
            sessionKeystrokes += 1
            lastPressedKeyLabel = MuteShortcut.keyName(for: event.keyCode)
        }

        audioEngine.playKeyEvent(
            keyCode: event.keyCode,
            phase: event.phase,
            settings: settings
        )
    }
}
