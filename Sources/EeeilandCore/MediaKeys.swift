import Foundation

public enum MediaKey: Int, Sendable {
    case soundUp = 0
    case soundDown = 1
    case brightnessUp = 2
    case brightnessDown = 3
    case mute = 7
}

public struct MediaKeyEvent: Equatable, Sendable {
    public let key: MediaKey
    public let isDown: Bool
    public let isRepeat: Bool
    public let isFine: Bool

    public init(key: MediaKey, isDown: Bool, isRepeat: Bool, isFine: Bool) {
        self.key = key
        self.isDown = isDown
        self.isRepeat = isRepeat
        self.isFine = isFine
    }

    /// data1 of an NX_SYSDEFINED subtype-8 event; flags = CGEventFlags.rawValue
    public static func decode(data1: Int, flags: UInt64) -> MediaKeyEvent? {
        let keyCode = (data1 & 0xFFFF0000) >> 16
        let keyFlags = data1 & 0xFFFF
        guard let key = MediaKey(rawValue: keyCode) else { return nil }
        let isDown = ((keyFlags & 0xFF00) >> 8) == 0xA
        let isRepeat = (keyFlags & 0x1) == 1
        let isFine = (flags & 0x80000) != 0 && (flags & 0x20000) != 0
        return MediaKeyEvent(key: key, isDown: isDown, isRepeat: isRepeat, isFine: isFine)
    }
}

public enum MediaKeyPolicy {
    public static func shouldHandle(_ key: MediaKey, hudEnabled: Bool, brightnessAvailable: Bool) -> Bool {
        switch key {
        case .brightnessUp, .brightnessDown:
            return hudEnabled && brightnessAvailable
        case .soundUp, .soundDown, .mute:
            return hudEnabled
        }
    }
}
