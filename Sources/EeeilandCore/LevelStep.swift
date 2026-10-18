import Foundation

public enum LevelStep {
    /// 1/16 of the range, or 1/64 when fine.
    public static func step(fine: Bool) -> Double {
        fine ? 1.0 / 64 : 1.0 / 16
    }

    /// Moves to the next grid point above or below `value`, clamped to 0...1.
    public static func stepped(_ value: Double, up: Bool, fine: Bool) -> Double {
        let s = step(fine: fine)
        let next: Double
        if up {
            next = (floor(value / s + 1e-6) + 1) * s
        } else {
            next = (ceil(value / s - 1e-6) - 1) * s
        }
        return min(max(next, 0), 1)
    }

    public static func applyVolumeKey(_ key: MediaKey, level: Double, muted: Bool, fine: Bool) -> (level: Double, muted: Bool) {
        switch key {
        case .mute:
            return (level, !muted)
        case .soundUp:
            return (stepped(level, up: true, fine: fine), false)
        case .soundDown:
            return (stepped(level, up: false, fine: fine), false)
        case .brightnessUp, .brightnessDown:
            return (level, muted)
        }
    }
}

public enum HUDGlyph {
    public static func volume(level: Double, muted: Bool) -> String {
        if muted || level == 0 { return "speaker.slash.fill" }
        if level < 0.34 { return "speaker.wave.1.fill" }
        if level < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    public static func brightness(level: Double) -> String {
        level < 0.5 ? "sun.min.fill" : "sun.max.fill"
    }
}
