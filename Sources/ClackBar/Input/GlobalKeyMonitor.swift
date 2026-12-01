import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine
import CoreGraphics
import Foundation

public struct RawKeyStrokeEvent {
    public let keyCode: UInt16
    public let phase: KeyStrokePhase
    public let isAutoRepeat: Bool
    public let flags: CGEventFlags
}

public final class GlobalKeyMonitor: ObservableObject {
    @Published public private(set) var isAccessibilityTrusted: Bool = false
    @Published public private(set) var isGlobalTapActive: Bool = false

    public var onKeyEvent: ((RawKeyStrokeEvent) -> Void)?

    fileprivate var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var globalNSEventMonitor: Any?
    private var localMonitor: Any?
    private var permissionPollTimer: Timer?
    private var pressedModifiers: Set<UInt16> = []

    public init() {}

    deinit {
        stop()
    }

    public func start(promptIfNeeded: Bool = false) {
        installLocalFallbackMonitor()
        _ = refreshTrustStatus(prompt: promptIfNeeded)
        startPermissionPolling()
    }

    public func stop() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
        teardownGlobalEventTap()
        if let local = localMonitor {
            NSEvent.removeMonitor(local)
            localMonitor = nil
        }
    }

    @discardableResult
    public func refreshTrustStatus(prompt: Bool = false) -> Bool {
        let axTrusted: Bool
        if prompt {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            let options = [key: true] as CFDictionary
            axTrusted = AXIsProcessTrustedWithOptions(options)
        } else {
            axTrusted = AXIsProcessTrusted()
        }

        let listenTrusted = CGPreflightListenEventAccess()
        let trusted = axTrusted || listenTrusted

        if isAccessibilityTrusted != trusted {
            isAccessibilityTrusted = trusted
        }

        if trusted && !isGlobalTapActive {
            installGlobalEventTap(preferAccessibilityTap: axTrusted)
        } else if !trusted && isGlobalTapActive {
            teardownGlobalEventTap()
        }
        return trusted
    }

    public func requestAccessibilityPermission() {
        let axNow = AXIsProcessTrusted()
        let listenNow = CGPreflightListenEventAccess()
        if axNow || listenNow {
            if isGlobalTapActive {
                teardownGlobalEventTap()
            }
            installGlobalEventTap(preferAccessibilityTap: axNow)
            isAccessibilityTrusted = true
            return
        }

        // Clear any stale ad-hoc CDHash entry from an earlier build so macOS registers this exact binary
        let bundleID = Bundle.main.bundleIdentifier ?? "com.logan.clackbar"
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        proc.arguments = ["reset", "Accessibility", bundleID]
        try? proc.run()
        proc.waitUntilExit()

        // Trigger macOS Accessibility prompt so this exact binary's CDHash is registered
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        openSystemAccessibilitySettings()
    }

    public func resetAndPromptPermission() {
        teardownGlobalEventTap()
        isAccessibilityTrusted = false

        let bundleID = Bundle.main.bundleIdentifier ?? "com.logan.clackbar"
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        proc.arguments = ["reset", "Accessibility", bundleID]
        try? proc.run()
        proc.waitUntilExit()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.requestAccessibilityPermission()
        }
    }

    public func openSystemAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func startPermissionPolling() {
        permissionPollTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            _ = self.refreshTrustStatus(prompt: false)
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionPollTimer = timer
    }

    private func installGlobalEventTap(preferAccessibilityTap: Bool) {
        guard eventTap == nil && globalNSEventMonitor == nil else { return }

        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()

        // IMPORTANT:
        // - `.defaultTap` checks `kTCCServiceAccessibility` (System Settings > Accessibility).
        //   Our callback returns `Unmanaged.passUnretained(event)` immediately so events are never altered.
        // - `.listenOnly` checks `kTCCServiceListenEvent` (System Settings > Input Monitoring).
        let primaryOption: CGEventTapOptions = preferAccessibilityTap ? .defaultTap : .listenOnly
        let fallbackOption: CGEventTapOptions = preferAccessibilityTap ? .listenOnly : .defaultTap

        if let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: primaryOption,
            eventsOfInterest: mask,
            callback: globalKeyTapCallback,
            userInfo: refcon
        ) ?? CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: fallbackOption,
            eventsOfInterest: mask,
            callback: globalKeyTapCallback,
            userInfo: refcon
        ) {
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)

            self.eventTap = tap
            self.runLoopSource = source
            self.isGlobalTapActive = true
            return
        }

        // Fallback via NSEvent global monitor
        globalNSEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] nsEvent in
            guard let self, let cgEvent = nsEvent.cgEvent else { return }
            self.handleCGEvent(type: cgEvent.type, event: cgEvent)
        }
        self.isGlobalTapActive = (globalNSEventMonitor != nil)
    }

    private func teardownGlobalEventTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        if let globalMon = globalNSEventMonitor {
            NSEvent.removeMonitor(globalMon)
            globalNSEventMonitor = nil
        }
        eventTap = nil
        runLoopSource = nil
        isGlobalTapActive = false
    }

    private func installLocalFallbackMonitor() {
        guard localMonitor == nil else { return }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] nsEvent in
            guard let self else { return nsEvent }
            guard !self.isGlobalTapActive else { return nsEvent }
            if let cgEvent = nsEvent.cgEvent {
                self.handleCGEvent(type: cgEvent.type, event: cgEvent)
            }
            return nsEvent
        }
    }

    fileprivate func handleCGEvent(type: CGEventType, event: CGEvent) {
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags

        switch type {
        case .keyDown:
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            onKeyEvent?(RawKeyStrokeEvent(
                keyCode: keyCode,
                phase: .down,
                isAutoRepeat: isRepeat,
                flags: flags
            ))

        case .keyUp:
            onKeyEvent?(RawKeyStrokeEvent(
                keyCode: keyCode,
                phase: .up,
                isAutoRepeat: false,
                flags: flags
            ))

        case .flagsChanged:
            let phase = resolveModifierPhase(keyCode: keyCode, flags: flags)
            onKeyEvent?(RawKeyStrokeEvent(
                keyCode: keyCode,
                phase: phase,
                isAutoRepeat: false,
                flags: flags
            ))

        default:
            break
        }
    }

    private func resolveModifierPhase(keyCode: UInt16, flags: CGEventFlags) -> KeyStrokePhase {
        let relevantFlags: CGEventFlags = [
            .maskShift, .maskCommand, .maskAlternate, .maskControl, .maskAlphaShift, .maskSecondaryFn
        ]
        if flags.intersection(relevantFlags).isEmpty {
            pressedModifiers.removeAll()
            return .up
        }

        if pressedModifiers.contains(keyCode) {
            pressedModifiers.remove(keyCode)
            return .up
        } else {
            pressedModifiers.insert(keyCode)
            return .down
        }
    }
}

private func globalKeyTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else {
        return Unmanaged.passUnretained(event)
    }
    let monitor = Unmanaged<GlobalKeyMonitor>.fromOpaque(userInfo).takeUnretainedValue()

    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap = monitor.eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }

    monitor.handleCGEvent(type: type, event: event)
    return Unmanaged.passUnretained(event)
}
