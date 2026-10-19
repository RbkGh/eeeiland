import Foundation

public enum DeviceKind: String, Sendable, CaseIterable {
    case airpods, airpodsPro, airpodsMax, beats, headphones, speaker, keyboard, mouse, trackpad, gamepad, other

    public var symbolName: String {
        switch self {
        case .airpods: "airpods"
        case .airpodsPro: "airpodspro"
        case .airpodsMax: "airpodsmax"
        case .beats: "beats.headphones"
        case .headphones: "headphones"
        case .speaker: "hifispeaker"
        case .keyboard: "keyboard"
        case .mouse: "magicmouse"
        case .trackpad: "rectangle.and.hand.point.up.left"
        case .gamepad: "gamecontroller"
        case .other: "dot.radiowaves.left.and.right"
        }
    }

    public var isAudio: Bool {
        switch self {
        case .airpods, .airpodsPro, .airpodsMax, .beats, .headphones, .speaker: true
        default: false
        }
    }
}

public struct DeviceBattery: Equatable, Sendable {
    public var left: Int?, right: Int?, `case`: Int?, single: Int?

    public init(left: Int? = nil, right: Int? = nil, case: Int? = nil, single: Int? = nil) {
        self.left = left; self.right = right; self.case = `case`; self.single = single
    }

    public var isEmpty: Bool { left == nil && right == nil && `case` == nil && single == nil }

    /// Text for the notification; the case battery is intentionally never shown.
    public var displayText: String? {
        if let l = left, let r = right { return "L \(l)%  R \(r)%" }
        if let bud = left ?? right { return "\(bud)%" }
        if let s = single { return "\(s)%" }
        return nil
    }
}

public struct BluetoothDevice: Equatable, Sendable {
    public var address: String
    public var name: String
    public var kind: DeviceKind
    public var battery: DeviceBattery?

    public init(address: String, name: String, kind: DeviceKind, battery: DeviceBattery? = nil) {
        self.address = address; self.name = name; self.kind = kind; self.battery = battery
    }
}

public enum DeviceClassifier {
    // Apple Bluetooth product IDs, as documented by the community (Apple Continuity / AirPods
    // model-ID lists, e.g. the OpenPods and "Apple Bluetooth Proximity Pairing" reverse-engineering notes).
    private static let appleProducts: [Int: DeviceKind] = [
        0x2002: .airpods, 0x200F: .airpods, 0x2013: .airpods, 0x2019: .airpods, 0x201B: .airpods,
        0x200E: .airpodsPro, 0x2014: .airpodsPro, 0x2024: .airpodsPro,
        0x200A: .airpodsMax, 0x201F: .airpodsMax,
        0x200B: .beats, 0x2006: .beats, 0x2011: .beats, 0x2012: .beats, 0x2017: .beats,
    ]

    public static func kind(name: String, majorClass: UInt32, minorClass: UInt32, productID: Int?) -> DeviceKind {
        if let id = productID, let k = appleProducts[id] { return k }

        let lower = name.replacingOccurrences(of: "\u{00A0}", with: " ").lowercased()
        if lower.contains("airpods pro") { return .airpodsPro }
        if lower.contains("airpods max") { return .airpodsMax }
        if lower.contains("airpods") { return .airpods }
        if lower.contains("beats") { return .beats }

        switch majorClass {
        case 0x04:
            switch minorClass {
            case 0x05: return .speaker
            case 0x01, 0x02, 0x06: return .headphones
            default: break
            }
        case 0x05:
            if minorClass & 0x30 == 0x10 { return .keyboard }
            if minorClass & 0x20 != 0 { return lower.contains("trackpad") ? .trackpad : .mouse }
            if minorClass & 0x0F == 0x02 || minorClass & 0x0F == 0x01 { return .gamepad }
        default: break
        }
        return .other
    }
}
