import Foundation

public enum AppleScriptTrackParser {
    /// Parses `state|||title|||artist|||album|||duration|||position`; `stopped` or malformed output yields nil.
    public static func parse(_ output: String, bundleID: String, now: Date) -> Track? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "stopped" { return nil }
        let fields = trimmed.components(separatedBy: "|||")
        guard fields.count >= 6 else { return nil }
        let playing = fields[0] == "playing"
        return Track(
            title: fields[1], artist: fields[2], album: fields[3],
            duration: number(fields[4]), elapsed: number(fields[5]),
            timestamp: now, rate: playing ? 1 : 0, isPlaying: playing, bundleID: bundleID)
    }

    private static func number(_ s: String) -> TimeInterval {
        let value = Double(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) ?? 0
        return value.isFinite ? value : 0
    }
}
