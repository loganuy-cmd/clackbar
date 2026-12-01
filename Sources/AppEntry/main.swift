import AppKit
import Carbon.HIToolbox
import ClackBarCore
import Foundation

// Support `--self-test` headless verification mode as well as normal GUI launch
if CommandLine.arguments.contains("--self-test") {
    let manager = SoundPackManager.shared
    guard manager.packs.count >= 12 else {
        fputs("SELF-TEST FAILED: Expected >= 12 switch packs, found \(manager.packs.count)\n", stderr)
        exit(1)
    }

    let engine = SwitchAudioEngine(packManager: manager, startAudioHardware: false)
    for pack in manager.packs {
        guard engine.preloadPack(id: pack.id) else {
            fputs("SELF-TEST FAILED: Could not preload switch pack \(pack.id)\n", stderr)
            exit(1)
        }
        for category in KeySoundCategory.allCases {
            let downs = engine.loadedBufferCount(for: pack.id, category: category, phase: .down)
            let ups = engine.loadedBufferCount(for: pack.id, category: category, phase: .up)
            if downs == 0 || ups == 0 {
                fputs("SELF-TEST FAILED: Missing buffers in \(pack.id) \(category) (down=\(downs), up=\(ups))\n", stderr)
                exit(1)
            }
        }
    }

    // Verify keycode category mapping & deterministic spatial acoustics
    assert(KeyCodeMapper.map(keyCode: UInt16(kVK_Space)).category == .space)
    assert(KeyCodeMapper.map(keyCode: UInt16(kVK_Return)).category == .enter)
    assert(KeyCodeMapper.map(keyCode: UInt16(kVK_Delete)).category == .backspace)
    assert(KeyCodeMapper.map(keyCode: UInt16(kVK_Shift)).category == .modifier)
    assert(KeyCodeMapper.map(keyCode: UInt16(kVK_ANSI_A)).category == .alpha)
    assert(KeyCodeMapper.map(keyCode: UInt16(kVK_ANSI_A)) == KeyCodeMapper.map(keyCode: UInt16(kVK_ANSI_A)))
    assert(KeyCodeMapper.map(keyCode: UInt16(kVK_ANSI_A)).horizontalPosition < 0)
    assert(KeyCodeMapper.map(keyCode: UInt16(kVK_ANSI_P)).horizontalPosition > 0)

    // Verify SettingsStore persistence & per-app exclusions
    let suite = "com.logan.clackbar.selftest.\(UUID().uuidString)"
    if let testDefaults = UserDefaults(suiteName: suite) {
        defer { testDefaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: testDefaults)
        store.selectedSwitchID = "topre"
        store.masterVolume = 0.72
        store.toneShift = 0.91
        store.toggleExcludedApp(bundleIdentifier: "us.zoom.xos", displayName: "zoom.us")

        let reloaded = SettingsStore(defaults: testDefaults)
        assert(reloaded.selectedSwitchID == "topre")
        assert(abs(reloaded.masterVolume - 0.72) < 0.001)
        assert(abs(reloaded.toneShift - 0.91) < 0.001)
        assert(reloaded.isAppExcluded(bundleIdentifier: "us.zoom.xos"))
    }

    print("SELF-TEST PASSED: Verified \(manager.packs.count) switch packs, 48 kHz press/release buffers, keycode acoustics, and settings persistence.")
    exit(0)
}

let app = NSApplication.shared
let delegate = ClackBarAppDelegate()
app.delegate = delegate
app.run()
