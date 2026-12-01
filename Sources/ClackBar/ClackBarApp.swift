import AppKit
import SwiftUI

public final class ClackBarWindowController: NSObject, NSWindowDelegate {
    public static let shared = ClackBarWindowController()

    private var window: NSWindow?

    public func showStudioWindow(coordinator: TypingCoordinator) {
        NSApp.setActivationPolicy(.regular)

        if let existing = window {
            existing.deminiaturize(nil)
            existing.makeKeyAndOrderFront(nil)
            existing.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let contentView = SettingsWindowView(coordinator: coordinator)
        let hostingController = NSHostingController(rootView: contentView)

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "ClackBar — Mechanical Switch Studio"
        win.contentViewController = hostingController
        win.center()
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.setFrameAutosaveName("ClackBarStudioWindow")

        self.window = win
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
    }

    public func windowWillClose(_ notification: Notification) {
        // Keep running quietly in the top-right menu bar when the Studio window is closed
        NSApp.setActivationPolicy(.accessory)
    }
}

public final class ClackBarAppDelegate: NSObject, NSApplicationDelegate {
    public let coordinator = TypingCoordinator()

    private var statusItem: NSStatusItem?
    private let popover = NSPopover()

    public func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        setupStatusBarItem()
        ClackBarWindowController.shared.showStudioWindow(coordinator: coordinator)
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        ClackBarWindowController.shared.showStudioWindow(coordinator: coordinator)
        return true
    }

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let img = NSImage(systemSymbolName: "keyboard.fill", accessibilityDescription: "ClackBar")
            img?.isTemplate = true
            button.image = img
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        self.statusItem = item

        popover.behavior = .transient
        popover.contentSize = NSSize(width: 330, height: 420)
        popover.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(coordinator: coordinator) { [weak self] in
                guard let self else { return }
                self.popover.performClose(nil)
                ClackBarWindowController.shared.showStudioWindow(coordinator: self.coordinator)
            }
        )
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenuItem.submenu = appMenu
        appMenu.addItem(withTitle: "Open Switch Studio", action: #selector(openStudioFromMenu), keyEquivalent: ",")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit ClackBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "Edit")
        editMenuItem.submenu = editMenu
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenuItem.submenu = windowMenu
        windowMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")

        NSApp.mainMenu = mainMenu
    }

    @objc private func openStudioFromMenu() {
        ClackBarWindowController.shared.showStudioWindow(coordinator: coordinator)
    }
}
