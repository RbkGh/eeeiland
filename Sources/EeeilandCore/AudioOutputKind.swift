import Foundation

/// What kind of device the default audio output is, for the volume HUD glyph.
public enum AudioOutputKind: String, Sendable, CaseIterable {
    case builtInSpeakers, headphones, airpods, airpodsPro, airpodsMax, beats, bluetoothSpeaker, display, airplay, other

    // CoreAudio kAudioDeviceTransportType* FourCCs.
    public static let transportBuiltIn: UInt32 = 0x626C_746E   // 'bltn'
    public static let transportBluetooth: UInt32 = 0x626C_7565 // 'blue'
    public static let transportBluetoothLE: UInt32 = 0x626C_6561 // 'blea'
    public static let transportHDMI: UInt32 = 0x6864_6D69      // 'hdmi'
    public static let transportDisplayPort: UInt32 = 0x6470_7274 // 'dprt'
    public static let transportAirPlay: UInt32 = 0x6169_7270   // 'airp'
    public static let transportUSB: UInt32 = 0x7573_6220       // 'usb '
    public static let transportThunderbolt: UInt32 = 0x7468_756E // 'thun'

    public static func classify(transport: UInt32, name: String) -> AudioOutputKind {
        let lower = name.replacingOccurrences(of: "\u{00A0}", with: " ").lowercased()
        switch transport {
        case transportAirPlay:
            return .airplay
        case transportHDMI, transportDisplayPort:
            return .display
        case transportBluetooth, transportBluetoothLE:
            if lower.contains("airpods pro") { return .airpodsPro }
            if lower.contains("airpods max") { return .airpodsMax }
            if lower.contains("airpods") { return .airpods }
            if lower.contains("beats") { return .beats }
            if lower.contains("speaker") || lower.contains("homepod") || lower.contains("soundbar") {
                return .bluetoothSpeaker
            }
            return .headphones
        case transportBuiltIn:
            return lower.contains("headphone") ? .headphones : .builtInSpeakers
        default:
            if lower.contains("headphone") || lower.contains("headset") { return .headphones }
            if lower.contains("display") { return .display }
            return .other
        }
    }

    /// Glyph shown instead of the speaker, or nil to keep the speaker glyph.
    public var symbolName: String? {
        switch self {
        case .builtInSpeakers, .other: nil
        case .headphones: "headphones"
        case .airpods: "airpods"
        case .airpodsPro: "airpodspro"
        case .airpodsMax: "airpodsmax"
        case .beats: "beats.headphones"
        case .bluetoothSpeaker: "hifispeaker.fill"
        case .display: "display"
        case .airplay: "airplayaudio"
        }
    }
}
