import Cocoa
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let tracker = ITermCursorTracker()
    private let overlay = OverlayWindowController()
    private var menuBar: MenuBarController!
    private var keyMonitor: Any?
    private var workspaceObserver: NSObjectProtocol?
    private var sigusrSource: DispatchSourceSignal?
    private var permPollTimer: Timer?

    private func logLine(_ msg: String) {
        let line = "[\(ISO8601DateFormatter().string(from: Date()))] \(msg)\n"
        if let data = line.data(using: .utf8) {
            FileHandle.standardOutput.write(data)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBarController(overlay: overlay, tracker: tracker)

        let axBefore = AXIsProcessTrusted()
        let listenBefore = CGPreflightListenEventAccess()
        logLine("Launched pid=\(ProcessInfo.processInfo.processIdentifier) axTrusted=\(axBefore) listenEvent=\(listenBefore)")

        if !axBefore {
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            let prompted = AXIsProcessTrustedWithOptions(opts)
            logLine("Prompted AX trust, immediate result=\(prompted)")
        }
        if !listenBefore {
            let reqListen = CGRequestListenEventAccess()
            logLine("Requested ListenEvent access, immediate result=\(reqListen)")
        }
        menuBar.refreshPermissionStatus()
        installKeyMonitor()
        startPermissionWatcherIfNeeded()

        signal(SIGUSR1, SIG_IGN)
        let src = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        src.setEventHandler { [weak self] in
            guard let self else { return }
            let cursor = self.tracker.currentCursor()
            self.logLine("SIGUSR1 test burst cursor=\(String(describing: cursor?.localPoint))")
            if let cursor {
                self.overlay.emit(character: "X", at: cursor)
            } else if let screen = NSScreen.main ?? NSScreen.screens.first {
                let fallback = CursorSnapshot(
                    screen: screen,
                    localPoint: NSPoint(x: screen.frame.width * 0.5, y: screen.frame.height * 0.5),
                    lineHeight: 20,
                    windowLocalRect: CGRect(origin: .zero, size: screen.frame.size)
                )
                self.overlay.emit(character: "X", at: fallback)
            }
        }
        src.resume()
        sigusrSource = src

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self else { return }
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.bundleIdentifier != ITermCursorTracker.itermBundleID {
                self.overlay.hideAndClear()
            }
            self.menuBar.refreshPermissionStatus()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        permPollTimer?.invalidate()
        sigusrSource?.cancel()
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let obs = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    private func installKeyMonitor() {
        if let existing = keyMonitor {
            NSEvent.removeMonitor(existing)
        }
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyDown(event)
        }
        logLine("Global keyDown monitor installed=\(keyMonitor != nil)")
    }

    private func startPermissionWatcherIfNeeded() {
        let initialAx = AXIsProcessTrusted()
        let initialListen = CGPreflightListenEventAccess()
        guard !initialAx || !initialListen else { return }
        permPollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let ax = AXIsProcessTrusted()
            let listen = CGPreflightListenEventAccess()
            self.menuBar.refreshPermissionStatus()
            if ax && listen {
                self.logLine("Permissions granted (axTrusted=true, listenEvent=true); re-arming monitor")
                self.installKeyMonitor()
                timer.invalidate()
                self.permPollTimer = nil
            } else if !initialAx && ax {
                // Restart once so macOS refreshes cached ListenEvent TCC state in a fresh process.
                self.logLine("Accessibility newly granted; restarting to refresh Input Monitoring state")
                timer.invalidate()
                NSApp.terminate(nil)
            }
        }
    }

    private static let nonTextKeyCodes: Set<UInt16> = [
        36,  // Return
        48,  // Tab
        49,  // Space
        51,  // Delete / Backspace
        53,  // Escape
        76,  // Numpad Enter
        115, // Home
        116, // Page Up
        117, // Forward Delete
        119, // End
        121, // Page Down
        123, // Left Arrow
        124, // Right Arrow
        125, // Down Arrow
        126  // Up Arrow
    ]

    private func handleKeyDown(_ event: NSEvent) {
        guard tracker.isITermFrontmost else { return }
        let mods = event.modifierFlags.intersection([.command, .control, .function])
        if !mods.isEmpty { return }
        if Self.nonTextKeyCodes.contains(event.keyCode) { return }

        guard let chars = event.characters, !chars.isEmpty else { return }
        let first = String(chars.prefix(1))
        guard let scalar = first.unicodeScalars.first else { return }

        // Only animate visible typed characters; ignore control, whitespace, and Apple PUA function-key codes.
        let v = scalar.value
        let isPrivateUse = (0xE000...0xF8FF).contains(v) || (0xF0000...0x10FFFF).contains(v)
        if isPrivateUse
            || CharacterSet.controlCharacters.contains(scalar)
            || CharacterSet.whitespacesAndNewlines.contains(scalar) {
            return
        }

        guard let cursor = tracker.currentCursor() else {
            logLine("keyDown skipped: cursor nil (axTrusted=\(AXIsProcessTrusted()))")
            return
        }

        overlay.emit(character: first, at: cursor)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
