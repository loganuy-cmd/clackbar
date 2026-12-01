import Foundation
import SwiftUI

public enum SwitchCategory: String, Codable, CaseIterable, Identifiable {
    case tactile = "Tactile"
    case linear = "Linear"
    case clicky = "Clicky"
    case topre = "Topre"

    public var id: String { rawValue }

    public var subtitle: String {
        switch self {
        case .tactile:
            return "Noticeable tactile bump in the middle of each press"
        case .linear:
            return "Smooth, uninterrupted travel from creamy to deep thock"
        case .clicky:
            return "Crisp, audible mechanical snap on every actuation"
        case .topre:
            return "Refined Japanese electro-capacitive rubber-dome thock"
        }
    }

    public var symbolName: String {
        switch self {
        case .tactile:
            return "waveform.path.ecg"
        case .linear:
            return "water.waves"
        case .clicky:
            return "bolt.horizontal.fill"
        case .topre:
            return "drop.fill"
        }
    }
}

public enum KeySoundCategory: String, Codable, CaseIterable {
    case alpha
    case space
    case enter
    case backspace
    case modifier
}

public enum KeyStrokePhase: String, Codable {
    case down
    case up
}

public struct KeySampleGroup: Codable, Equatable {
    public let down: [String]
    public let up: [String]

    public init(down: [String], up: [String]) {
        self.down = down
        self.up = up
    }
}

public struct SwitchSampleMap: Codable, Equatable {
    public let alpha: KeySampleGroup
    public let space: KeySampleGroup
    public let enter: KeySampleGroup
    public let backspace: KeySampleGroup
    public let modifier: KeySampleGroup

    public func group(for category: KeySoundCategory) -> KeySampleGroup {
        switch category {
        case .alpha: return alpha
        case .space: return space
        case .enter: return enter
        case .backspace: return backspace
        case .modifier: return modifier
        }
    }
}

public struct SwitchPack: Codable, Identifiable, Equatable {
    public let id: String
    public let name: String
    public let brand: String
    public let category: SwitchCategory
    public let feelTags: [String]
    public let accentHex: String
    public let description: String
    public let author: String
    public let license: String
    public let samples: SwitchSampleMap

    public var accentColor: Color {
        Color(hex: accentHex) ?? .accentColor
    }
}

public extension Color {
    init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") {
            cleaned.removeFirst()
        }
        guard cleaned.count == 6, let rgb = UInt64(cleaned, radix: 16) else {
            return nil
        }
        let r = Double((rgb >> 16) & 0xFF) / 255.0
        let g = Double((rgb >> 8) & 0xFF) / 255.0
        let b = Double(rgb & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

public final class SoundPackManager {
    public static let shared = SoundPackManager()

    public private(set) var packs: [SwitchPack] = []
    private var packDirectories: [String: URL] = [:]

    public init() {
        reloadPacks()
    }

    public static func locateSoundPacksRoot() -> URL? {
        let fm = FileManager.default

        // 1. Check .app bundle Resources/SoundPacks
        if let appRes = Bundle.main.resourceURL?.appendingPathComponent("SoundPacks"),
           fm.fileExists(atPath: appRes.appendingPathComponent("catalog.json").path) {
            return appRes
        }

        // 2. Check SwiftPM Bundle.module resource bundle
        if let moduleRes = Bundle.module.url(forResource: "SoundPacks", withExtension: nil),
           fm.fileExists(atPath: moduleRes.appendingPathComponent("catalog.json").path) {
            return moduleRes
        }

        // 3. Check sibling ClackBar_ClackBarCore.bundle inside .app Resources
        if let appRes = Bundle.main.resourceURL {
            let candidates = [
                appRes.appendingPathComponent("ClackBar_ClackBarCore.bundle/SoundPacks"),
                appRes.appendingPathComponent("ClackBar_ClackBar.bundle/SoundPacks")
            ]
            for url in candidates where fm.fileExists(atPath: url.appendingPathComponent("catalog.json").path) {
                return url
            }
        }

        // 4. Development fallback relative to working directory
        let devFallback = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("Sources/ClackBar/Resources/SoundPacks")
        if fm.fileExists(atPath: devFallback.appendingPathComponent("catalog.json").path) {
            return devFallback
        }

        return nil
    }

    public func reloadPacks() {
        guard let root = Self.locateSoundPacksRoot() else {
            self.packs = []
            self.packDirectories = [:]
            return
        }

        let catalogURL = root.appendingPathComponent("catalog.json")
        let decoder = JSONDecoder()

        if let data = try? Data(contentsOf: catalogURL),
           let decoded = try? decoder.decode([SwitchPack].self, from: data) {
            var dirs: [String: URL] = [:]
            for pack in decoded {
                dirs[pack.id] = root.appendingPathComponent(pack.id, isDirectory: true)
            }
            self.packs = decoded
            self.packDirectories = dirs
            return
        }

        // Fallback directory scan if catalog.json is absent
        var loaded: [SwitchPack] = []
        var dirs: [String: URL] = [:]
        if let contents = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for folder in contents {
                let manifestURL = folder.appendingPathComponent("manifest.json")
                if let data = try? Data(contentsOf: manifestURL),
                   let pack = try? decoder.decode(SwitchPack.self, from: data) {
                    loaded.append(pack)
                    dirs[pack.id] = folder
                }
            }
        }
        self.packs = loaded.sorted { $0.name < $1.name }
        self.packDirectories = dirs
    }

    public func pack(withID id: String) -> SwitchPack? {
        packs.first(where: { $0.id == id }) ?? packs.first
    }

    public func directory(for packID: String) -> URL? {
        packDirectories[packID]
    }

    public func sampleURL(packID: String, fileName: String) -> URL? {
        guard let dir = packDirectories[packID] else { return nil }
        let url = dir.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    public func packs(in category: SwitchCategory) -> [SwitchPack] {
        packs.filter { $0.category == category }
    }
}
