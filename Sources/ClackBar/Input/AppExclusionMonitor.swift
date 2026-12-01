import AppKit
import Combine
import Foundation

public struct RunningAppCandidate: Identifiable, Equatable {
    public let bundleIdentifier: String
    public let displayName: String
    public let icon: NSImage?

    public var id: String { bundleIdentifier }
}

public final class AppExclusionMonitor: ObservableObject {
    @Published public private(set) var frontmostBundleID: String?
    @Published public private(set) var frontmostAppName: String?

    private var observer: NSObjectProtocol?

    public init() {
        updateFromCurrentFrontmost()
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self?.frontmostBundleID = app.bundleIdentifier
                self?.frontmostAppName = app.localizedName
            } else {
                self?.updateFromCurrentFrontmost()
            }
        }
    }

    deinit {
        if let obs = observer {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    private func updateFromCurrentFrontmost() {
        let app = NSWorkspace.shared.frontmostApplication
        frontmostBundleID = app?.bundleIdentifier
        frontmostAppName = app?.localizedName
    }

    public func discoverSelectableApps() -> [RunningAppCandidate] {
        var seen = Set<String>()
        var results: [RunningAppCandidate] = []
        let ownBundleID = Bundle.main.bundleIdentifier ?? "com.logan.clackbar"

        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let bundleID = app.bundleIdentifier,
                  bundleID != ownBundleID,
                  !seen.contains(bundleID),
                  let name = app.localizedName,
                  !name.isEmpty else {
                continue
            }
            seen.insert(bundleID)
            results.append(RunningAppCandidate(
                bundleIdentifier: bundleID,
                displayName: name,
                icon: app.icon
            ))
        }

        let appDirs = ["/Applications", "/System/Applications"]
        let fm = FileManager.default
        for dir in appDirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                let fullPath = (dir as NSString).appendingPathComponent(item)
                guard let bundle = Bundle(path: fullPath),
                      let bundleID = bundle.bundleIdentifier,
                      bundleID != ownBundleID,
                      !seen.contains(bundleID) else {
                    continue
                }
                let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? (item as NSString).deletingPathExtension
                seen.insert(bundleID)
                let icon = NSWorkspace.shared.icon(forFile: fullPath)
                results.append(RunningAppCandidate(
                    bundleIdentifier: bundleID,
                    displayName: displayName,
                    icon: icon
                ))
            }
        }

        return results.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }
}
