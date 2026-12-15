import Foundation

/// A Focus change recognized in a `com.apple.donotdisturb` log message.
public enum FocusLogEvent: Equatable, Sendable {
    /// A mode became active. `identifier` is canonical (see `FocusLogParser.canonicalIdentifier`).
    case on(identifier: String, name: String?)
    /// A mode ended. `identifier` is nil when the message only says that nothing is active any more.
    case off(identifier: String?)
}

/// Display details of a mode as stored in `ModeConfigurations.json`.
public struct FocusModeInfo: Equatable, Sendable {
    public var name: String?
    public var symbol: String?

    public init(name: String? = nil, symbol: String? = nil) {
        self.name = name
        self.symbol = symbol
    }
}

/// Turns `eventMessage` strings of the `com.apple.donotdisturb` subsystem into Focus changes.
///
/// The log is not an API: message wording differs between OS versions, so the parser is deliberately liberal
/// about *how* an identifier is written and strict about *which* messages it listens to. Observed on macOS
/// 26 (Darwin 27): the daemon logs every available mode many times a minute ("Got available modes",
/// "Updated assertions for hearing test trigger: mode=<DNDMode …; modeIdentifier: …>", predicates listing
/// identifiers, …). Those describe configuration, not activation, and are ignored. Activation is read from
/// assertion updates ("Mode assertion update result: assertions=(…modeIdentifier: '…'…)"), explicit
/// `activeModeIdentifier` values, and the state snapshot ("activeAssertionUUIDs=( )" → nothing active).
public enum FocusLogParser {
    /// Messages that mention mode identifiers without anything having been switched on or off.
    private static let ignored: [String] = [
        "available modes", "app actions", "trigger", "configuration", "resolving behavior",
        "event was resolved", "resolved event behavior", "predicate=", "registering", "listener",
        "updated assertions for", "schedule",
    ]

    private static let activeModeIdentifier = regex(#"activeModeIdentifiers?\s*[:=]\s*[\(\s]*['"]?([\w.\-()]+)"#)
    private static let modeIdentifier = regex(
        #"(?:assertionDetailsModeIdentifier|modeIdentifier|mode\.identifier|mode_identifier)['"]?\s*[:=]\s*['"]?([\w.\-]+)"#)
    private static let modeName = regex(#"(?:^|[\s;<{,])(?:modeName|name)\s*[:=]\s*['"]?([^;'"\n>]+?)['"]?\s*(?:;|>|,|\n|$)"#)
    private static let emptyActiveAssertions = regex(#"activeAssertionUUIDs\s*[:=]\s*\(\s*\)"#)
    private static let noActiveMode = regex(
        #"(?i)no active (?:focus|mode|assertion)|active modes?\s*[:=]\s*(?:\(\s*\)|none|\(null\))|isActive\s*[:=]\s*(?:0|no|false)"#)

    public static func parse(_ message: String) -> FocusLogEvent? {
        let lower = message.lowercased()

        // Explicit active-mode values win over everything else, even in otherwise ignored messages.
        if let raw = firstMatch(activeModeIdentifier, in: message) {
            if isNull(raw) { return .off(identifier: nil) }
            return .on(identifier: canonicalIdentifier(raw), name: name(in: message))
        }

        if ignored.contains(where: { lower.contains($0) }) { return nil }

        if firstMatch(emptyActiveAssertions, in: message) != nil { return .off(identifier: nil) }
        if firstMatch(noActiveMode, in: message) != nil { return .off(identifier: nil) }

        guard lower.contains("assertion") || lower.contains("invalidat") || lower.contains("focus"),
              let raw = firstMatch(modeIdentifier, in: message), !isNull(raw) else { return nil }
        let id = canonicalIdentifier(raw)
        if lower.contains("invalidat") || lower.contains("ended") || lower.contains("deactivat")
            || lower.contains("removed") {
            return .off(identifier: id)
        }
        return .on(identifier: id, name: name(in: message))
    }

    /// Maps the identifiers macOS uses today (`com.apple.focus.work`, `com.apple.sleep.sleep-mode`, …) onto
    /// the `FocusMode.known` keys (`com.apple.donotdisturb.mode.work`, …). Custom modes (UUID-like or third
    /// party) pass through unchanged.
    public static func canonicalIdentifier(_ raw: String) -> String {
        let id = raw.trimmingCharacters(in: CharacterSet(charactersIn: "'\"() "))
        if FocusMode.known[id] != nil { return id }
        guard id.hasPrefix("com.apple.") else { return id }
        var last = id.split(separator: ".").last.map(String.init) ?? id
        if last.hasSuffix("-mode") { last.removeLast("-mode".count) }
        let aliases = ["personal-time": "personal", "fitness": "workout", "do-not-disturb": "default",
                       "donotdisturb": "default", "dnd": "default", "game": "gaming"]
        last = aliases[last] ?? last
        let candidate = "com.apple.donotdisturb.mode." + last
        return FocusMode.known[candidate] != nil ? candidate : id
    }

    /// The mode for a canonical identifier, with names and symbols from the mode configurations when known.
    public static func mode(identifier: String, name: String? = nil,
                            infos: [String: FocusModeInfo] = [:]) -> FocusMode {
        let info = infos[identifier]
        var mode = FocusMode.resolve(identifier: identifier, name: name ?? info?.name)
        if FocusMode.known[identifier] == nil, let symbol = info?.symbol, !symbol.isEmpty { mode.symbol = symbol }
        return mode
    }

    // MARK: Helpers

    private static func name(in message: String) -> String? {
        guard let n = firstMatch(modeName, in: message)?.trimmingCharacters(in: .whitespaces),
              !n.isEmpty, !isNull(n) else { return nil }
        return n
    }

    private static func isNull(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: CharacterSet(charactersIn: "()'\" \n")).lowercased()
        return ["null", "nil", "none", ""].contains(t)
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // Patterns are literals; a failure is a programming error caught by the tests.
        try! NSRegularExpression(pattern: pattern)
    }

    private static func firstMatch(_ re: NSRegularExpression, in s: String) -> String? {
        let range = NSRange(s.startIndex..., in: s)
        guard let m = re.firstMatch(in: s, range: range) else { return nil }
        if m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: s) { return String(s[r]) }
        if let r = Range(m.range, in: s) { return String(s[r]) }
        return nil
    }
}

/// Reads the Focus state persisted by `donotdisturbd` (`~/Library/DoNotDisturb/DB`). Readable only with Full
/// Disk Access. The JSON layout is undocumented and has changed between releases, so the walk looks for the
/// keys it needs anywhere in the tree instead of following fixed paths.
public enum FocusDatabaseParser {
    /// Canonical identifier → name/symbol from `ModeConfigurations.json`.
    public static func modeInfos(from data: Data) -> [String: FocusModeInfo] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return [:] }
        var infos: [String: FocusModeInfo] = [:]
        walk(root) { dict, _ in
            guard let mode = dict["mode"] as? [String: Any],
                  let id = (mode["modeIdentifier"] as? String) ?? (mode["identifier"] as? String) else { return }
            infos[FocusLogParser.canonicalIdentifier(id)] = FocusModeInfo(
                name: mode["name"] as? String, symbol: mode["symbolImageName"] as? String)
        }
        return infos
    }

    /// The identifier of the active assertion in `Assertions.json` (the most recent one when several are
    /// active), or nil when nothing is active. Invalidation records are skipped.
    public static func activeIdentifier(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return nil }
        var best: (id: String, start: Double)?
        walk(root) { dict, _ in
            guard let details = dict["assertionDetails"] as? [String: Any],
                  let id = details["assertionDetailsModeIdentifier"] as? String else { return }
            let start = (dict["assertionStartDateTimestamp"] as? NSNumber)?.doubleValue ?? 0
            if best == nil || start >= best!.start { best = (id, start) }
        }
        return best.map { FocusLogParser.canonicalIdentifier($0.id) }
    }

    /// The active mode from both files; nil when nothing is active.
    public static func activeMode(assertions: Data, configurations: Data?) -> FocusMode? {
        guard let id = activeIdentifier(from: assertions) else { return nil }
        return FocusLogParser.mode(identifier: id, infos: configurations.map(modeInfos(from:)) ?? [:])
    }

    /// Depth-first walk; subtrees under keys mentioning "invalidation" are not visited.
    private static func walk(_ node: Any, key: String? = nil, _ visit: ([String: Any], String?) -> Void) {
        if let key, key.lowercased().contains("invalidation") { return }
        if let dict = node as? [String: Any] {
            visit(dict, key)
            for (k, v) in dict { walk(v, key: k, visit) }
        } else if let list = node as? [Any] {
            for v in list { walk(v, key: key, visit) }
        }
    }
}

/// Current Focus as seen through log events; turns changes into notifications and drops repeats
/// (the daemon logs the same state several times per switch).
public struct FocusTracker: Equatable, Sendable {
    public private(set) var current: FocusMode?
    /// Names and symbols from the mode configurations, by canonical identifier.
    public var infos: [String: FocusModeInfo]

    public init(current: FocusMode? = nil, infos: [String: FocusModeInfo] = [:]) {
        self.current = current
        self.infos = infos
    }

    /// Sets the state without a notification (initial state read at start).
    public mutating func reset(to mode: FocusMode?) { current = mode }

    /// Applies an event; returns the notification to show, or nil when nothing changed.
    public mutating func apply(_ event: FocusLogEvent) -> NotificationKind? {
        switch event {
        case let .on(identifier, name):
            if current?.identifier == identifier { return nil }
            let mode = FocusLogParser.mode(identifier: identifier, name: name, infos: infos)
            current = mode
            return .focus(mode, on: true)
        case let .off(identifier):
            guard let old = current else { return nil }
            // Another (inactive) mode's assertion being invalidated says nothing about the current one.
            if let identifier, identifier != old.identifier { return nil }
            current = nil
            return .focus(old, on: false)
        }
    }
}
