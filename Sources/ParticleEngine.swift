import Cocoa

enum FXIntensity: String, CaseIterable {
    case subtle
    case normal
    case party

    var boostScale: CGFloat {
        switch self {
        case .subtle: return 0.85
        case .normal: return 1.0
        case .party: return 1.25
        }
    }

    var label: String {
        switch self {
        case .subtle: return "Subtle"
        case .normal: return "Normal"
        case .party: return "Party"
        }
    }
}

enum LetterPhase {
    case airborne
    case resting
    case sinking
}

struct FallingLetter {
    var glyph: String
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var angle: CGFloat
    var spin: CGFloat
    var fontSize: CGFloat
    var age: CGFloat
    var phase: LetterPhase
    var phaseAge: CGFloat
    var bounces: Int
    var maxBounces: Int
    var restitution: CGFloat
    var restDuration: CGFloat
    var sinkDuration: CGFloat
    var windowBounds: CGRect
    var color: NSColor
}

/// Simulates and renders exploding, colliding, floor-resting white falling letters for typed characters.
final class ParticleEngine {
    private(set) var letters: [FallingLetter] = []

    var lettersEnabled = true
    var intensity: FXIntensity = .normal

    private let maxLetters = 140
    private var fontCache: [Int: NSFont] = [:]
    private var recentKeyTimes: [CFTimeInterval] = []
    private lazy var terminalFontConfig: (name: String, baseSize: CGFloat, baseLineHeight: CGFloat) = loadTerminalFontConfig()

    var isEmpty: Bool {
        letters.isEmpty
    }

    func emit(
        character: String?,
        at point: NSPoint,
        lineHeight: CGFloat,
        windowBounds: CGRect = CGRect(x: 0, y: 0, width: 1440, height: 900),
        now: CFTimeInterval = CACurrentMediaTime()
    ) {
        guard lettersEnabled,
              let ch = character,
              !ch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        let speedBoost = recordKeystrokeSpeed(at: now) * intensity.boostScale
        spawnExplodingLetter(
            ch,
            at: NSPoint(x: point.x, y: point.y + lineHeight * 0.5),
            lineHeight: lineHeight,
            windowBounds: windowBounds,
            speedBoost: speedBoost,
            color: .white
        )
    }

    private func recordKeystrokeSpeed(at now: CFTimeInterval) -> CGFloat {
        recentKeyTimes.append(now)
        let cutoff = now - 1.2
        recentKeyTimes.removeAll { $0 < cutoff }
        let cps = CGFloat(recentKeyTimes.count) / 1.2
        // Map 1.5..10 chars/sec smoothly into 1.0..1.75 launch & bounce boost.
        let t = min(1.0, max(0.0, (cps - 1.5) / 8.5))
        return 1.0 + t * 0.75
    }

    func step(dt: CGFloat) {
        let letterGravity: CGFloat = 760

        for i in stride(from: letters.count - 1, through: 0, by: -1) {
            letters[i].age += dt
            letters[i].phaseAge += dt
            let floorY = letters[i].windowBounds.maxY - max(8, letters[i].fontSize * 0.45)
            let minX = letters[i].windowBounds.minX + 8
            let maxX = letters[i].windowBounds.maxX - 8

            switch letters[i].phase {
            case .airborne:
                letters[i].vx *= pow(0.68, dt)
                letters[i].vy += letterGravity * dt
                letters[i].x += letters[i].vx * dt
                letters[i].y += letters[i].vy * dt
                letters[i].angle += letters[i].spin * dt

                if letters[i].x < minX {
                    letters[i].x = minX
                    letters[i].vx = abs(letters[i].vx) * 0.55
                } else if letters[i].x > maxX {
                    letters[i].x = maxX
                    letters[i].vx = -abs(letters[i].vx) * 0.55
                }

                if letters[i].y >= floorY && letters[i].vy > 0 {
                    letters[i].y = floorY
                    if letters[i].bounces < letters[i].maxBounces && letters[i].vy > 110 {
                        letters[i].vy = -letters[i].vy * letters[i].restitution
                        letters[i].vx *= 0.55
                        letters[i].spin *= 0.45
                        letters[i].bounces += 1
                    } else {
                        letters[i].vx = 0
                        letters[i].vy = 0
                        letters[i].spin = 0
                        letters[i].phase = .resting
                        letters[i].phaseAge = 0
                    }
                } else if letters[i].age > 4.5 {
                    letters.remove(at: i)
                }

            case .resting:
                if letters[i].phaseAge >= letters[i].restDuration {
                    letters[i].phase = .sinking
                    letters[i].phaseAge = 0
                }

            case .sinking:
                if letters[i].phaseAge >= letters[i].sinkDuration {
                    letters.remove(at: i)
                } else {
                    let p = letters[i].phaseAge / letters[i].sinkDuration
                    letters[i].y = floorY + p * (letters[i].fontSize * 1.2)
                }
            }
        }

        resolveLetterCollisions()
    }

    private func resolveLetterCollisions() {
        let count = letters.count
        guard count > 1 else { return }

        for i in 0..<(count - 1) {
            if letters[i].phase == .sinking { continue }
            for j in (i + 1)..<count {
                if letters[j].phase == .sinking { continue }

                let dx = letters[j].x - letters[i].x
                let dy = letters[j].y - letters[i].y
                let minDist = (letters[i].fontSize + letters[j].fontSize) * 0.42
                let distSq = dx * dx + dy * dy
                if distSq >= minDist * minDist { continue }

                let dist = sqrt(distSq)
                let nx: CGFloat
                let ny: CGFloat
                if dist > 0.001 {
                    nx = dx / dist
                    ny = dy / dist
                } else {
                    nx = (i % 2 == 0) ? 0.92 : -0.92
                    ny = -0.39
                }

                let overlap = minDist - dist
                let push = overlap * 0.5
                letters[i].x -= nx * push
                letters[j].x += nx * push
                letters[i].y -= ny * push
                letters[j].y += ny * push

                // Clamp back inside window bounds and above the floor.
                for idx in [i, j] {
                    let floorY = letters[idx].windowBounds.maxY - max(8, letters[idx].fontSize * 0.45)
                    let minX = letters[idx].windowBounds.minX + 8
                    let maxX = letters[idx].windowBounds.maxX - 8
                    letters[idx].x = min(maxX, max(minX, letters[idx].x))
                    if letters[idx].y > floorY { letters[idx].y = floorY }
                }

                let rvx = letters[j].vx - letters[i].vx
                let rvy = letters[j].vy - letters[i].vy
                let velAlongNormal = rvx * nx + rvy * ny
                if velAlongNormal < 0 {
                    let e: CGFloat = 0.68
                    let impulse = -(1 + e) * velAlongNormal * 0.5
                    let maxV: CGFloat = 620
                    letters[i].vx = min(maxV, max(-maxV, letters[i].vx - impulse * nx))
                    letters[i].vy = min(maxV, max(-maxV, letters[i].vy - impulse * ny))
                    letters[j].vx = min(maxV, max(-maxV, letters[j].vx + impulse * nx))
                    letters[j].vy = min(maxV, max(-maxV, letters[j].vy + impulse * ny))

                    // Transfer spin on collision and wake resting tiles if hit hard enough.
                    let spinKick = (nx * rvy - ny * rvx) * 0.015
                    letters[i].spin += spinKick
                    letters[j].spin -= spinKick

                    if abs(impulse) > 35 {
                        if letters[i].phase == .resting {
                            letters[i].phase = .airborne
                            letters[i].vy = min(letters[i].vy, -45)
                            letters[i].bounces = min(letters[i].bounces, max(0, letters[i].maxBounces - 1))
                        }
                        if letters[j].phase == .resting {
                            letters[j].phase = .airborne
                            letters[j].vy = min(letters[j].vy, -45)
                            letters[j].bounces = min(letters[j].bounces, max(0, letters[j].maxBounces - 1))
                        }
                    }
                }
            }
        }
    }

    func draw(in bounds: CGRect, context: CGContext) {
        for l in letters {
            let alpha: CGFloat
            switch l.phase {
            case .airborne, .resting:
                alpha = 1.0
            case .sinking:
                let p = min(1.0, l.phaseAge / l.sinkDuration)
                alpha = max(0, 1.0 - p)
            }
            let font = cachedFont(size: l.fontSize)

            context.saveGState()
            if l.phase == .sinking {
                // Clip at the iTerm2 window's bottom edge so the letter sinks cleanly below the floor.
                let clipRect = CGRect(x: l.windowBounds.minX, y: 0, width: l.windowBounds.width, height: l.windowBounds.maxY)
                context.clip(to: clipRect)
            }
            context.translateBy(x: l.x, y: l.y)
            context.rotate(by: l.angle)

            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.75 * alpha)
            shadow.shadowBlurRadius = 4
            shadow.shadowOffset = NSSize(width: 0, height: -1)

            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: l.color.withAlphaComponent(alpha),
                .shadow: shadow
            ]
            let attrStr = NSAttributedString(string: l.glyph, attributes: attrs)
            let size = attrStr.size()
            attrStr.draw(at: NSPoint(x: -size.width * 0.5, y: -size.height * 0.5))
            context.restoreGState()
        }
    }

    func clear() {
        letters.removeAll()
    }

    private func spawnExplodingLetter(_ glyph: String, at origin: NSPoint, lineHeight: CGFloat, windowBounds: CGRect, speedBoost: CGFloat, color: NSColor) {
        if letters.count >= maxLetters {
            letters.removeFirst()
        }
        let vx = CGFloat.random(in: -115...115) * (0.9 + 0.3 * (speedBoost - 1.0))
        let vy = CGFloat.random(in: -360...(-215)) * speedBoost
        let extraBounces = speedBoost > 1.35 ? 3 : (speedBoost > 1.15 ? 2 : 1)
        let restitution = min(0.48, 0.22 + (speedBoost - 1.0) * 0.34)
        letters.append(FallingLetter(
            glyph: glyph,
            x: origin.x,
            y: origin.y,
            vx: vx,
            vy: vy,
            angle: CGFloat.random(in: -0.25...0.25),
            spin: CGFloat.random(in: -6.0...6.0) * speedBoost,
            fontSize: resolveFontSize(forLineHeight: lineHeight),
            age: 0,
            phase: .airborne,
            phaseAge: 0,
            bounces: 0,
            maxBounces: extraBounces,
            restitution: restitution,
            restDuration: CGFloat.random(in: 1.5...2.2),
            sinkDuration: 0.45,
            windowBounds: windowBounds,
            color: color
        ))
    }

    private func loadTerminalFontConfig() -> (name: String, baseSize: CGFloat, baseLineHeight: CGFloat) {
        var fontName = "MesloLGLNFM-Regular"
        var fontSize: CGFloat = 12.0

        if let itermDefaults = UserDefaults(suiteName: "com.googlecode.iterm2"),
           let bookmarks = itermDefaults.array(forKey: "New Bookmarks") as? [[String: Any]] {
            let defaultGuid = itermDefaults.string(forKey: "Default Bookmark Guid")
            let profile = bookmarks.first(where: { ($0["Guid"] as? String) == defaultGuid }) ?? bookmarks.first
            if let rawFont = profile?["Normal Font"] as? String {
                let parts = rawFont.split(separator: " ")
                if parts.count >= 2, let parsedSize = Double(parts.last!) {
                    fontSize = CGFloat(parsedSize)
                    fontName = parts.dropLast().joined(separator: " ")
                }
            }
        }

        let probe = NSFont(name: fontName, size: fontSize)
            ?? NSFont(name: "Menlo-Regular", size: fontSize)
            ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        let lineH = max(1, (probe.ascender - probe.descender + probe.leading).rounded())
        return (fontName, fontSize, lineH)
    }

    private func resolveFontSize(forLineHeight lineHeight: CGFloat) -> CGFloat {
        let cfg = terminalFontConfig
        if abs(lineHeight - cfg.baseLineHeight) <= 1.5 {
            return cfg.baseSize
        }
        let scaled = cfg.baseSize * (lineHeight / cfg.baseLineHeight)
        return max(9, (scaled * 2).rounded() / 2)
    }

    private func cachedFont(size: CGFloat) -> NSFont {
        let key = Int((size * 2).rounded())
        if let f = fontCache[key] { return f }
        let pt = CGFloat(key) / 2.0
        let f = NSFont(name: terminalFontConfig.name, size: pt)
            ?? NSFont(name: "Menlo-Regular", size: pt)
            ?? NSFont.monospacedSystemFont(ofSize: pt, weight: .regular)
        fontCache[key] = f
        return f
    }
}
