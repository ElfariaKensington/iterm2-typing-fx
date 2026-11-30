import Cocoa
import Foundation

@main
struct ParticleEngineTestRunner {
    static func assertTrue(_ cond: Bool, _ msg: String) {
        if !cond {
            fputs("FAIL: \(msg)\n", stderr)
            exit(1)
        }
    }

    static func main() {
        let engine = ParticleEngine()
        assertTrue(engine.isEmpty, "Engine starts empty")

        // 1. Default mode emits white exploding letter only (confetti off by default)
        let winBounds = CGRect(x: 100, y: 100, width: 800, height: 500)
        engine.intensity = .normal
        engine.emit(character: "k", at: NSPoint(x: 200, y: 300), lineHeight: 19, windowBounds: winBounds)
        assertTrue(engine.confetti.isEmpty, "Confetti is disabled by default")
        assertTrue(engine.letters.count == 1 && engine.letters[0].glyph == "k", "Expected falling letter 'k'")
        assertTrue(engine.letters[0].color == .white, "Expected white letter color")

        // 2. Enabling confetti emits above-line confetti independently
        engine.clear()
        engine.confettiEnabled = true
        engine.emit(character: "z", at: NSPoint(x: 200, y: 300), lineHeight: 19, windowBounds: winBounds)
        assertTrue(engine.confetti.count == FXIntensity.normal.confettiCount,
                   "Expected confetti count when enabled")
        assertTrue(engine.confetti.allSatisfy { $0.y < 300 }, "Confetti spawns above the active line")
        assertTrue(engine.letters.count == 1, "Letter effect remains active")
        engine.clear()
        engine.confettiEnabled = false

        // 3. Letter launches, lands on window floor, rests, then sinks and disappears
        engine.emit(character: "k", at: NSPoint(x: 200, y: 500), lineHeight: 19, windowBounds: winBounds)
        for _ in 0..<120 {
            engine.step(dt: 1.0 / 60.0)
        }
        assertTrue(!engine.letters.isEmpty, "Letter should still be resting on window floor at 2.0s")
        assertTrue(engine.letters[0].phase == .resting || engine.letters[0].phase == .sinking,
                   "Letter should have landed at bottom of window")

        for _ in 0..<260 {
            engine.step(dt: 1.0 / 60.0)
        }
        assertTrue(engine.isEmpty, "Engine returns to empty after resting and sinking finish")

        // 4b. Fast typing boosts launch velocity/bounces, and colliding letters separate cleanly
        engine.clear()
        var slowSum: CGFloat = 0
        for k in 0..<8 {
            engine.emit(character: "s", at: NSPoint(x: 200, y: 300), lineHeight: 19, windowBounds: winBounds, now: 100.0 + Double(k) * 2.0)
            slowSum += engine.letters.last!.vy
        }
        let slowAvg = slowSum / 8.0
        engine.clear()
        var fastSum: CGFloat = 0
        for k in 0..<12 {
            engine.emit(character: "f", at: NSPoint(x: 200, y: 300), lineHeight: 19, windowBounds: winBounds, now: 200.0 + Double(k) * 0.06)
            if k >= 4 { fastSum += engine.letters.last!.vy }
        }
        let fastAvg = fastSum / 8.0
        let fastLetter = engine.letters.last!
        assertTrue(fastAvg < slowAvg * 1.25, "Fast typing boosts average upward velocity")
        assertTrue(fastLetter.maxBounces >= 2, "Fast typing grants extra floor bounces")
        for _ in 0..<10 {
            engine.step(dt: 1.0 / 60.0)
        }
        let minSep = (engine.letters[0].fontSize + engine.letters[1].fontSize) * 0.40
        let dx = engine.letters[1].x - engine.letters[0].x
        let dy = engine.letters[1].y - engine.letters[0].y
        assertTrue(sqrt(dx * dx + dy * dy) >= minSep * 0.8, "Collisions separate overlapping letters")
        engine.clear()

        // 5. Space emits no letter glyph (and emits confetti only when enabled)
        engine.confettiEnabled = true
        engine.emit(character: " ", at: NSPoint(x: 200, y: 300), lineHeight: 19)
        assertTrue(engine.confetti.count == FXIntensity.normal.confettiCount, "Space spawns confetti only when enabled")
        assertTrue(engine.letters.isEmpty, "Space does not spawn a falling letter")
        engine.confettiEnabled = false

        // 5. Render into an offscreen bitmap CGContext without crashing
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 400,
            pixelsHigh: 400,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        engine.emit(character: "X", at: NSPoint(x: 200, y: 200), lineHeight: 19)
        engine.draw(in: CGRect(x: 0, y: 0, width: 400, height: 400), context: ctx.cgContext)
        NSGraphicsContext.restoreGraphicsState()

        print("ALL_PARTICLE_TESTS_PASSED")
    }
}
