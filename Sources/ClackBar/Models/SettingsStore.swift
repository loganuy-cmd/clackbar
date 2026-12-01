import AppKit
import Carbon.HIToolbox
import Combine
import Foundation
import ServiceManagement

public struct MuteShortcut: Codable, Equatable {
    public var keyCode: UInt16
    public var command: Bool
    public var shift: Bool
    public var option: Bool
    public var control: Bool

    public static let defaultShortcut = MuteShortcut(
        keyCode: UInt16(kVK_ANSI_M),
        command: true,
        shift: true,
        option: false,
        control: false
    )

    public init(keyCode: UInt16, command: Bool, shift: Bool, option: Bool, control: Bool) {
        self.keyCode = keyCode
        self.command = command
        self.shift = shift
        self.option = option
        self.control = control
    }

    public var displayString: String {
        var parts: [String] = []
        if control { parts.append("⌃") }
        if option { parts.append("⌥") }
        if shift { parts.append("⇧") }
        if command { parts.append("⌘") }
        parts.append(Self.keyName(for: keyCode))
        return parts.joined()
    }

    public func matches(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        guard self.keyCode == keyCode else { return false }
        let hasCmd = flags.contains(.maskCommand)
        let hasShift = flags.contains(.maskShift)
        let hasOpt = flags.contains(.maskAlternate)
        let hasCtrl = flags.contains(.maskControl)
        return hasCmd == command && hasShift == shift && hasOpt == option && hasCtrl == control
    }

    public static func keyName(for keyCode: UInt16) -> String {
        let map: [Int: String] = [
            kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D",
            kVK_ANSI_E: "E", kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H",
            kVK_ANSI_I: "I", kVK_ANSI_J: "J", kVK_ANSI_K: "K", kVK_ANSI_L: "L",
            kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O", kVK_ANSI_P: "P",
            kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
            kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X",
            kVK_ANSI_Y: "Y", kVK_ANSI_Z: "Z",
            kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3",
            kVK_ANSI_4: "4", kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7",
            kVK_ANSI_8: "8", kVK_ANSI_9: "9",
            kVK_Space: "Space", kVK_Return: "↩", kVK_Delete: "⌫", kVK_Escape: "⎋",
            kVK_Tab: "⇥", kVK_Shift: "⇧", kVK_RightShift: "⇧",
            kVK_Command: "⌘", kVK_RightCommand: "⌘",
            kVK_Option: "⌥", kVK_RightOption: "⌥",
            kVK_Control: "⌃", kVK_RightControl: "⌃", kVK_CapsLock: "⇪",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4",
            kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
            kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
            kVK_ANSI_Backslash: "\\", kVK_ANSI_Slash: "/", kVK_ANSI_Period: ".",
            kVK_ANSI_Comma: ",", kVK_ANSI_Semicolon: ";", kVK_ANSI_Grave: "`"
        ]
        return map[Int(keyCode)] ?? "Key\(keyCode)"
    }
}

public struct ExcludedAppEntry: Codable, Identifiable, Equatable {
    public var bundleIdentifier: String
    public var displayName: String

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, displayName: String) {
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
    }
}

public final class SettingsStore: ObservableObject {
    private let defaults: UserDefaults

    private enum Keys {
        static let isEnabled = "clackbar.isEnabled"
        static let selectedSwitchID = "clackbar.selectedSwitchID"
        static let masterVolume = "clackbar.masterVolume"
        static let playKeyRelease = "clackbar.playKeyRelease"
        static let releaseVolumeMultiplier = "clackbar.releaseVolumeMultiplier"
        static let playModifierKeys = "clackbar.playModifierKeys"
        static let playKeyRepeat = "clackbar.playKeyRepeat"
        static let toneShift = "clackbar.toneShift"
        static let pitchVariation = "clackbar.pitchVariation"
        static let stereoWidth = "clackbar.stereoWidth"
        static let muteShortcutEnabled = "clackbar.muteShortcutEnabled"
        static let muteShortcut = "clackbar.muteShortcut"
        static let excludedApps = "clackbar.excludedApps"
        static let launchAtLogin = "clackbar.launchAtLogin"
    }

    @Published public var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: Keys.isEnabled) }
    }

    @Published public var selectedSwitchID: String {
        didSet {
            defaults.set(selectedSwitchID, forKey: Keys.selectedSwitchID)
            onSwitchChanged?(selectedSwitchID)
        }
    }

    /// Overall loudness (0.0 ... 1.25)
    @Published public var masterVolume: Double {
        didSet { defaults.set(masterVolume, forKey: Keys.masterVolume) }
    }

    /// Whether releasing a key plays the switch return sound
    @Published public var playKeyRelease: Bool {
        didSet { defaults.set(playKeyRelease, forKey: Keys.playKeyRelease) }
    }

    /// Relative loudness of key-up return sounds compared to key-down (0.1 ... 1.0)
    @Published public var releaseVolumeMultiplier: Double {
        didSet { defaults.set(releaseVolumeMultiplier, forKey: Keys.releaseVolumeMultiplier) }
    }

    /// Whether Shift, Command, Option, Control, Caps Lock click on press/release
    @Published public var playModifierKeys: Bool {
        didSet { defaults.set(playModifierKeys, forKey: Keys.playModifierKeys) }
    }

    /// Whether holding down a key plays repeated clicks
    @Published public var playKeyRepeat: Bool {
        didSet { defaults.set(playKeyRepeat, forKey: Keys.playKeyRepeat) }
    }

    /// Base playback rate / pitch shift: 0.80 (deeper Thock) ... 1.00 (natural) ... 1.20 (brighter Clack)
    @Published public var toneShift: Double {
        didSet { defaults.set(toneShift, forKey: Keys.toneShift) }
    }

    /// Per-keypress subtle random pitch variation: 0.00 ... 0.08 (0% - 8%)
    @Published public var pitchVariation: Double {
        didSet { defaults.set(pitchVariation, forKey: Keys.pitchVariation) }
    }

    /// Subtle keyboard position stereo panning: 0.0 ... 1.0
    @Published public var spatialPanning: Double {
        didSet { defaults.set(spatialPanning, forKey: Keys.stereoWidth) }
    }

    @Published public var muteShortcutEnabled: Bool {
        didSet { defaults.set(muteShortcutEnabled, forKey: Keys.muteShortcutEnabled) }
    }

    @Published public var muteShortcut: MuteShortcut {
        didSet {
            if let encoded = try? JSONEncoder().encode(muteShortcut) {
                defaults.set(encoded, forKey: Keys.muteShortcut)
            }
        }
    }

    @Published public var excludedApps: [ExcludedAppEntry] {
        didSet {
            if let encoded = try? JSONEncoder().encode(excludedApps) {
                defaults.set(encoded, forKey: Keys.excludedApps)
            }
        }
    }

    @Published public var launchAtLogin: Bool {
        didSet {
            defaults.set(launchAtLogin, forKey: Keys.launchAtLogin)
            applyLaunchAtLogin(launchAtLogin)
        }
    }

    public var onSwitchChanged: ((String) -> Void)?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        self.isEnabled = defaults.object(forKey: Keys.isEnabled) as? Bool ?? true
        self.selectedSwitchID = defaults.string(forKey: Keys.selectedSwitchID) ?? "holy-panda"
        self.masterVolume = defaults.object(forKey: Keys.masterVolume) as? Double ?? 0.85
        self.playKeyRelease = defaults.object(forKey: Keys.playKeyRelease) as? Bool ?? true
        self.releaseVolumeMultiplier = defaults.object(forKey: Keys.releaseVolumeMultiplier) as? Double ?? 0.75
        self.playModifierKeys = defaults.object(forKey: Keys.playModifierKeys) as? Bool ?? true
        self.playKeyRepeat = defaults.object(forKey: Keys.playKeyRepeat) as? Bool ?? false
        self.toneShift = defaults.object(forKey: Keys.toneShift) as? Double ?? 1.0
        self.pitchVariation = defaults.object(forKey: Keys.pitchVariation) as? Double ?? 0.025
        self.spatialPanning = defaults.object(forKey: Keys.stereoWidth) as? Double ?? 0.35
        self.muteShortcutEnabled = defaults.object(forKey: Keys.muteShortcutEnabled) as? Bool ?? true

        if let shortcutData = defaults.data(forKey: Keys.muteShortcut),
           let decoded = try? JSONDecoder().decode(MuteShortcut.self, from: shortcutData) {
            self.muteShortcut = decoded
        } else {
            self.muteShortcut = .defaultShortcut
        }

        if let excludedData = defaults.data(forKey: Keys.excludedApps),
           let decoded = try? JSONDecoder().decode([ExcludedAppEntry].self, from: excludedData) {
            self.excludedApps = decoded
        } else {
            self.excludedApps = []
        }

        self.launchAtLogin = defaults.object(forKey: Keys.launchAtLogin) as? Bool ?? false
    }

    public func isAppExcluded(bundleIdentifier: String?) -> Bool {
        guard let id = bundleIdentifier, !id.isEmpty else { return false }
        return excludedApps.contains(where: { $0.bundleIdentifier == id })
    }

    public func toggleExcludedApp(bundleIdentifier: String, displayName: String) {
        if let idx = excludedApps.firstIndex(where: { $0.bundleIdentifier == bundleIdentifier }) {
            excludedApps.remove(at: idx)
        } else {
            excludedApps.append(ExcludedAppEntry(bundleIdentifier: bundleIdentifier, displayName: displayName))
            excludedApps.sort { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        }
    }

    public func resetSoundTuningToDefaults() {
        masterVolume = 0.85
        playKeyRelease = true
        releaseVolumeMultiplier = 0.75
        playModifierKeys = true
        playKeyRepeat = false
        toneShift = 1.0
        pitchVariation = 0.025
        spatialPanning = 0.35
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Non-fatal when running unpackaged CLI builds
        }
    }
}
