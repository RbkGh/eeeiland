import Foundation

/// A Focus mode as shown in the notch: its system identifier, display name and SF Symbol.
public struct FocusMode: Equatable, Hashable, Sendable {
    public var identifier: String
    public var name: String
    public var symbol: String

    public init(identifier: String, name: String, symbol: String) {
        self.identifier = identifier
        self.name = name
        self.symbol = symbol
    }

    public var isSleep: Bool { identifier.hasSuffix(".sleep") || identifier.hasSuffix(".sleep-mode") }

    /// Built-in modes. Custom modes have UUID-like identifiers and fall back to a generic symbol.
    public static let known: [String: FocusMode] = {
        let p = "com.apple.donotdisturb.mode."
        let list: [(String, String, String)] = [
            ("default", "Do Not Disturb", "moon.fill"),
            ("sleep", "Sleep", "bed.double.fill"),
            ("driving", "Driving", "car.fill"),
            ("workout", "Fitness", "figure.run"),
            ("mindfulness", "Mindfulness", "brain.head.profile"),
            ("reading", "Reading", "book.fill"),
            ("personal", "Personal", "person.fill"),
            ("work", "Work", "briefcase.fill"),
            ("gaming", "Gaming", "gamecontroller.fill"),
            ("reduce-interruptions", "Reduce Interruptions", "apple.intelligence"),
        ]
        var map: [String: FocusMode] = [:]
        for (suffix, name, symbol) in list {
            map[p + suffix] = FocusMode(identifier: p + suffix, name: name, symbol: symbol)
        }
        return map
    }()

    public static let doNotDisturb = known["com.apple.donotdisturb.mode.default"]!

    /// The known mode for `identifier`, or a generic mode named `name` (or "Focus").
    public static func resolve(identifier: String, name: String? = nil) -> FocusMode {
        if var mode = known[identifier] {
            if let name, !name.isEmpty { mode.name = name }
            return mode
        }
        return FocusMode(identifier: identifier, name: (name?.isEmpty == false ? name! : "Focus"),
                         symbol: "circle.dashed")
    }
}
