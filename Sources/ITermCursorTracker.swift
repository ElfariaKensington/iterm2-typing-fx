import Cocoa
import ApplicationServices

struct CursorSnapshot {
    let screen: NSScreen
    /// Point in the overlay window's flipped view coordinates (top-left origin).
    let localPoint: NSPoint
    let lineHeight: CGFloat
    /// Active iTerm2 window bounds in the overlay window's flipped view coordinates.
    let windowLocalRect: CGRect
}

/// Queries the frontmost iTerm2 session's cursor screen coordinates via macOS Accessibility.
final class ITermCursorTracker {
    static let itermBundleID = "com.googlecode.iterm2"

    private var cachedPid: pid_t = 0
    private var cachedFocusedElement: AXUIElement?
    private var lastValidRect: CGRect?

    var isITermFrontmost: Bool {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.itermBundleID
    }

    /// Returns the character immediately preceding the cursor (useful for Backspace explosions).
    func previousCharacter() -> String? {
        guard let element = focusedElement() else { return nil }
        var rangeVal: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeVal) == .success,
              let rv = rangeVal else { return nil }
        var range = CFRange()
        guard AXValueGetValue(rv as! AXValue, .cfRange, &range), range.location > 0 else { return nil }

        var prev = CFRange(location: range.location - 1, length: 1)
        guard let prevVal = AXValueCreate(.cfRange, &prev) else { return nil }
        var strObj: AnyObject?
        guard AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXStringForRangeParameterizedAttribute as CFString,
            prevVal,
            &strObj
        ) == .success, let s = strObj as? String else { return nil }
        return s
    }

    /// Queries current cursor rectangle in Quartz global coordinates and converts to AppKit screen-local coordinates.
    func currentCursor() -> CursorSnapshot? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == Self.itermBundleID else {
            return nil
        }

        let rect = queryCursorQuartzRect(pid: app.processIdentifier) ?? lastValidRect
        guard let quartzRect = rect else { return nil }
        lastValidRect = quartzRect

        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? NSScreen.main?.frame.maxY ?? 0
        let cocoaX = quartzRect.origin.x
        let cocoaBottomY = primaryHeight - quartzRect.origin.y - quartzRect.height
        let cocoaPoint = NSPoint(x: cocoaX, y: cocoaBottomY + quartzRect.height * 0.5)

        let screen = NSScreen.screens.first(where: { $0.frame.contains(cocoaPoint) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let targetScreen = screen else { return nil }

        // Overlay window matches targetScreen.frame and uses flipped view coordinates (origin top-left).
        let screenTopQuartz = primaryHeight - targetScreen.frame.maxY
        let localX = quartzRect.origin.x - targetScreen.frame.origin.x
        let localY = quartzRect.origin.y - screenTopQuartz
        let height = max(12, quartzRect.height)

        let winQuartz = focusedWindowQuartzRect(pid: app.processIdentifier)
        let winLocalRect: CGRect
        if let wq = winQuartz, wq.width > 0, wq.height > 0 {
            winLocalRect = CGRect(
                x: wq.origin.x - targetScreen.frame.origin.x,
                y: wq.origin.y - screenTopQuartz,
                width: wq.width,
                height: wq.height
            )
        } else {
            winLocalRect = CGRect(origin: .zero, size: targetScreen.frame.size)
        }

        return CursorSnapshot(
            screen: targetScreen,
            localPoint: NSPoint(x: localX, y: localY),
            lineHeight: height,
            windowLocalRect: winLocalRect
        )
    }

    private func focusedElement() -> AXUIElement? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == Self.itermBundleID else {
            return nil
        }
        let pid = app.processIdentifier
        if pid == cachedPid, let cached = cachedFocusedElement {
            return cached
        }
        let appEl = AXUIElementCreateApplication(pid)
        var focused: AnyObject?
        guard AXUIElementCopyAttributeValue(appEl, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let f = focused else {
            return nil
        }
        let el = f as! AXUIElement
        cachedPid = pid
        cachedFocusedElement = el
        return el
    }

    private func queryCursorQuartzRect(pid: pid_t) -> CGRect? {
        if let el = focusedElement(), let r = boundsForSelectedRange(el) {
            return r
        }
        // Invalidate cache once in case focus switched between panes/tabs.
        cachedFocusedElement = nil
        if let el = focusedElement(), let r = boundsForSelectedRange(el) {
            return r
        }
        return focusedWindowFallbackRect(pid: pid)
    }

    private func boundsForSelectedRange(_ element: AXUIElement) -> CGRect? {
        var rangeVal: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeVal) == .success,
              let rv = rangeVal else { return nil }

        var boundsVal: AnyObject?
        guard AXUIElementCopyParameterizedAttributeValue(
            element,
            kAXBoundsForRangeParameterizedAttribute as CFString,
            rv,
            &boundsVal
        ) == .success, let bv = boundsVal else { return nil }

        var rect = CGRect.zero
        guard AXValueGetValue(bv as! AXValue, .cgRect, &rect) else { return nil }
        if rect.height <= 0 || (rect.origin.x == 0 && rect.origin.y == 0) {
            return nil
        }
        return rect
    }

    private func focusedWindowQuartzRect(pid: pid_t) -> CGRect? {
        let appEl = AXUIElementCreateApplication(pid)
        var winObj: AnyObject?
        guard AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &winObj) == .success,
              let win = winObj else { return nil }
        let winEl = win as! AXUIElement
        var posObj: AnyObject?
        var sizeObj: AnyObject?
        guard AXUIElementCopyAttributeValue(winEl, kAXPositionAttribute as CFString, &posObj) == .success,
              AXUIElementCopyAttributeValue(winEl, kAXSizeAttribute as CFString, &sizeObj) == .success,
              let po = posObj, let so = sizeObj else { return nil }
        var pos = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(po as! AXValue, .cgPoint, &pos)
        AXValueGetValue(so as! AXValue, .cgSize, &size)
        return CGRect(origin: pos, size: size)
    }

    private func focusedWindowFallbackRect(pid: pid_t) -> CGRect? {
        guard let wr = focusedWindowQuartzRect(pid: pid) else { return nil }
        return CGRect(x: wr.midX, y: wr.midY, width: 10, height: 18)
    }
}
