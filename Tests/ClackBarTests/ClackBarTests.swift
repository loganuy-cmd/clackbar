import Carbon.HIToolbox
import ClackBarCore
import Foundation

#if canImport(XCTest)
import XCTest

final class ClackBarTests: XCTestCase {
    func testAllSwitchPacksLoadAndPreloadBuffers() {
        let manager = SoundPackManager()
        XCTAssertGreaterThanOrEqual(manager.packs.count, 12)

        let engine = SwitchAudioEngine(packManager: manager, startAudioHardware: false)
        for pack in manager.packs {
            XCTAssertTrue(engine.preloadPack(id: pack.id), "Failed to preload \(pack.id)")
            for category in KeySoundCategory.allCases {
                XCTAssertGreaterThan(engine.loadedBufferCount(for: pack.id, category: category, phase: .down), 0)
                XCTAssertGreaterThan(engine.loadedBufferCount(for: pack.id, category: category, phase: .up), 0)
            }
        }
    }

    func testKeyCodeMappingCategoriesAndDeterminism() {
        XCTAssertEqual(KeyCodeMapper.map(keyCode: UInt16(kVK_Space)).category, .space)
        XCTAssertEqual(KeyCodeMapper.map(keyCode: UInt16(kVK_Return)).category, .enter)
        XCTAssertEqual(KeyCodeMapper.map(keyCode: UInt16(kVK_Delete)).category, .backspace)
        XCTAssertEqual(KeyCodeMapper.map(keyCode: UInt16(kVK_Shift)).category, .modifier)
        XCTAssertEqual(KeyCodeMapper.map(keyCode: UInt16(kVK_ANSI_A)).category, .alpha)

        // Same key always gets identical deterministic acoustic mapping
        let firstA = KeyCodeMapper.map(keyCode: UInt16(kVK_ANSI_A))
        let secondA = KeyCodeMapper.map(keyCode: UInt16(kVK_ANSI_A))
        XCTAssertEqual(firstA, secondA)

        // Left key pans negative, right key pans positive
        XCTAssertLessThan(firstA.horizontalPosition, 0)
        XCTAssertGreaterThan(KeyCodeMapper.map(keyCode: UInt16(kVK_ANSI_P)).horizontalPosition, 0)
    }

    func testSettingsPersistenceAndExclusions() {
        let suiteName = "com.clackbar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SettingsStore(defaults: defaults)
        store.selectedSwitchID = "topre"
        store.masterVolume = 0.65
        store.toneShift = 0.92
        store.toggleExcludedApp(bundleIdentifier: "us.zoom.xos", displayName: "zoom.us")

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.selectedSwitchID, "topre")
        XCTAssertEqual(reloaded.masterVolume, 0.65, accuracy: 0.001)
        XCTAssertEqual(reloaded.toneShift, 0.92, accuracy: 0.001)
        XCTAssertTrue(reloaded.isAppExcluded(bundleIdentifier: "us.zoom.xos"))
    }
}
#endif
