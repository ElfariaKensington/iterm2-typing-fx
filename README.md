# iTerm2 Typing FX

Lightweight native macOS menu bar overlay that animates typed characters in iTerm2:

- **Exploding & Falling Letters** — Typed characters burst upward in crisp white, scale with your typing speed, collide with each other in 2D, bounce along the bottom edge of the active iTerm2 window, rest briefly, and sink cleanly out of view.
- **Letters Only** — Ignores whitespace, control keys, arrow keys, and non-text shortcuts so only typed characters animate.
- **Zero idle CPU** — Uses macOS Accessibility cursor tracking and pauses its render loop whenever no letters are active.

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
