import Cocoa
import ApplicationServices

final class MenuBarController: NSObject {
    private enum PrefKey {
        static let confetti = "confettiEnabled"
        static let letters = "lettersEnabled"
        static let intensity = "intensity"
    }

    private let overlay: OverlayWindowController
    private let tracker: ITermCursorTracker
    private let statusItem: NSStatusItem

    private var confettiItem: NSMenuItem!
    private var lettersItem: NSMenuItem!
    private var permissionItem: NSMenuItem!
    private var inputMonitoringItem: NSMenuItem!
    private var intensityItems: [FXIntensity: NSMenuItem] = [:]

    init(overlay: OverlayWindowController, tracker: ITermCursorTracker) {
        self.overlay = overlay
        self.tracker = tracker
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        loadPreferences()
        buildMenu()
    }

    func refreshPermissionStatus() {
        let axTrusted = AXIsProcessTrusted()
        permissionItem.title = axTrusted
            ? "Accessibility: Granted"
            : "Grant Accessibility Permission…"
        permissionItem.isEnabled = !axTrusted

        let listenTrusted = CGPreflightListenEventAccess()
        inputMonitoringItem.title = listenTrusted
            ? "Input Monitoring: Granted"
            : "Grant Input Monitoring Permission…"
        inputMonitoringItem.isEnabled = !listenTrusted
    }

    private func loadPreferences() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: PrefKey.confetti) != nil {
            overlay.engine.confettiEnabled = defaults.bool(forKey: PrefKey.confetti)
        }
        if defaults.object(forKey: PrefKey.letters) != nil {
            overlay.engine.lettersEnabled = defaults.bool(forKey: PrefKey.letters)
        }
        if let raw = defaults.string(forKey: PrefKey.intensity),
           let level = FXIntensity(rawValue: raw) {
            overlay.engine.intensity = level
        }
    }

    private func buildMenu() {
        if let btn = statusItem.button {
            if let img = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "iTerm2 Typing FX") {
                img.isTemplate = true
                btn.image = img
            } else {
                btn.title = "✦"
            }
            btn.toolTip = "iTerm2 Typing FX"
        }

        let menu = NSMenu()

        confettiItem = NSMenuItem(title: "Confetti (Hyperpower)", action: #selector(toggleConfetti), keyEquivalent: "")
        confettiItem.target = self
        confettiItem.state = overlay.engine.confettiEnabled ? .on : .off
        menu.addItem(confettiItem)

        lettersItem = NSMenuItem(title: "Exploding Letters (Hyper-Letters)", action: #selector(toggleLetters), keyEquivalent: "")
        lettersItem.target = self
        lettersItem.state = overlay.engine.lettersEnabled ? .on : .off
        menu.addItem(lettersItem)

        menu.addItem(.separator())

        let intensityMenu = NSMenu()
        for level in FXIntensity.allCases {
            let item = NSMenuItem(title: level.label, action: #selector(selectIntensity(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = level.rawValue
            item.state = (overlay.engine.intensity == level) ? .on : .off
            intensityMenu.addItem(item)
            intensityItems[level] = item
        }
        let intensityRoot = NSMenuItem(title: "Intensity", action: nil, keyEquivalent: "")
        intensityRoot.submenu = intensityMenu
        menu.addItem(intensityRoot)

        let testItem = NSMenuItem(title: "Test Burst", action: #selector(triggerTestBurst), keyEquivalent: "")
        testItem.target = self
        menu.addItem(testItem)

        menu.addItem(.separator())

        permissionItem = NSMenuItem(title: "Accessibility: Checking…", action: #selector(requestAccessibility), keyEquivalent: "")
        permissionItem.target = self
        menu.addItem(permissionItem)

        inputMonitoringItem = NSMenuItem(title: "Input Monitoring: Checking…", action: #selector(requestInputMonitoring), keyEquivalent: "")
        inputMonitoringItem.target = self
        menu.addItem(inputMonitoringItem)
        refreshPermissionStatus()

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit iTerm2 Typing FX", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func toggleConfetti() {
        overlay.engine.confettiEnabled.toggle()
        confettiItem.state = overlay.engine.confettiEnabled ? .on : .off
        UserDefaults.standard.set(overlay.engine.confettiEnabled, forKey: PrefKey.confetti)
    }

    @objc private func toggleLetters() {
        overlay.engine.lettersEnabled.toggle()
        lettersItem.state = overlay.engine.lettersEnabled ? .on : .off
        UserDefaults.standard.set(overlay.engine.lettersEnabled, forKey: PrefKey.letters)
    }

    @objc private func selectIntensity(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let level = FXIntensity(rawValue: raw) else { return }
        overlay.engine.intensity = level
        for (k, item) in intensityItems {
            item.state = (k == level) ? .on : .off
        }
        UserDefaults.standard.set(level.rawValue, forKey: PrefKey.intensity)
    }

    @objc private func triggerTestBurst() {
        if let cursor = tracker.currentCursor() {
            overlay.emit(character: "✦", at: cursor)
            return
        }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let center = CursorSnapshot(
            screen: screen,
            localPoint: NSPoint(x: screen.frame.width * 0.5, y: screen.frame.height * 0.5),
            lineHeight: 20,
            windowLocalRect: CGRect(origin: .zero, size: screen.frame.size)
        )
        overlay.emit(character: "A", at: center)
    }

    @objc private func requestAccessibility() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        refreshPermissionStatus()
    }

    @objc private func requestInputMonitoring() {
        _ = CGRequestListenEventAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
        refreshPermissionStatus()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
