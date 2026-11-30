import Cocoa

final class OverlayView: NSView {
    private let engine: ParticleEngine

    init(frame: NSRect, engine: ParticleEngine) {
        self.engine = engine
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(dirtyRect)
        engine.draw(in: bounds, context: ctx)
    }
}

/// Manages a transparent, click-through overlay window positioned over the active screen.
final class OverlayWindowController {
    let engine = ParticleEngine()
    private let window: NSWindow
    private let overlayView: OverlayView
    private var timer: Timer?
    private var lastFrameTime: CFTimeInterval = 0
    private var currentScreenFrame: NSRect

    init() {
        let initialFrame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        self.currentScreenFrame = initialFrame
        self.overlayView = OverlayView(frame: NSRect(origin: .zero, size: initialFrame.size), engine: engine)
        self.window = NSWindow(
            contentRect: initialFrame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.contentView = overlayView
    }

    func emit(character: String?, at cursor: CursorSnapshot) {
        if cursor.screen.frame != currentScreenFrame {
            currentScreenFrame = cursor.screen.frame
            window.setFrame(currentScreenFrame, display: false)
            overlayView.frame = NSRect(origin: .zero, size: currentScreenFrame.size)
        }
        if !window.isVisible {
            window.orderFrontRegardless()
        }
        engine.emit(character: character, at: cursor.localPoint, lineHeight: cursor.lineHeight, windowBounds: cursor.windowLocalRect)
        ensureAnimating()
    }

    func hideAndClear() {
        stopTimer()
        engine.clear()
        overlayView.needsDisplay = true
        window.orderOut(nil)
    }

    private func ensureAnimating() {
        guard timer == nil else { return }
        lastFrameTime = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(0.05, max(0.001, CGFloat(now - lastFrameTime)))
        lastFrameTime = now

        engine.step(dt: dt)
        overlayView.needsDisplay = true

        if engine.isEmpty {
            stopTimer()
            window.orderOut(nil)
        }
    }
}
