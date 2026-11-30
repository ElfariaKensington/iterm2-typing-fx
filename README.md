# iTerm2 Typing FX

Lightweight native macOS menu bar overlay that adds Hyper-style typing physics to iTerm2:

- **Exploding & Falling Letters** — Typed characters burst upward in crisp white, scale with your typing speed, collide with each other in 2D, bounce along the bottom edge of the active iTerm2 window, rest briefly, and sink cleanly out of view.
- **Confetti Burst (Optional)** — Toggleable Hyperpower-style confetti burst above the active line via the sparkles menu bar icon.
- **Zero idle CPU** — Uses macOS Accessibility cursor tracking and pauses its render loop whenever no particles are active.

## Build & Run

```bash
./build.sh
cp -R build/iTerm2TypingFX.app /Applications/iTerm2TypingFX.app
open /Applications/iTerm2TypingFX.app
```

Grant **Accessibility** and **Input Monitoring** under **System Settings > Privacy & Security** when prompted.

## Test

```bash
swiftc -O -parse-as-library \
  -framework Cocoa -framework ApplicationServices -framework QuartzCore \
  Sources/ParticleEngine.swift Tests/ParticleEngineTests.swift \
  -o build/ParticleEngineTests && ./build/ParticleEngineTests
```
