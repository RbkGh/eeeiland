import Foundation
import CoreGraphics
import os

public protocol LockMonitoring: AnyObject {
    /// Called on the main queue when the screen locks (`true`) or unlocks (`false`); never twice in a row
    /// with the same value.
    var onChange: ((Bool) -> Void)? { get set }
    /// Registers for notifications and returns whether the screen is locked right now.
    func start() -> Bool
    func stop()
}

/// Screen lock state from the distributed notifications loginwindow and the screen saver post.
/// A screen saver starting does not mean the screen is locked (that depends on the "require password"
/// setting), so screen saver events only trigger a re-read of the session dictionary.
public final class LockMonitor: LockMonitoring {
    public var onChange: ((Bool) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var isLocked = false
    private let log = Logger(subsystem: "com.eeeiland.app", category: "LockMonitor")

    public init() {}

    deinit { stop() }

    public static var isSessionLocked: Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (dict["CGSSessionScreenIsLocked"] as? Bool) ?? ((dict["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue ?? false)
    }

    public func start() -> Bool {
        stop()
        let center = DistributedNotificationCenter.default()
        let add: (String, @escaping () -> Void) -> Void = { name, handler in
            self.observers.append(center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { _ in
                handler()
            })
        }
        add("com.apple.screenIsLocked") { [weak self] in self?.report(true) }
        add("com.apple.screenIsUnlocked") { [weak self] in self?.report(false) }
        // The session flag can lag the screen saver notification slightly; re-check shortly after.
        let recheck: () -> Void = { [weak self] in
            self?.report(Self.isSessionLocked)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.report(Self.isSessionLocked) }
        }
        add("com.apple.screensaver.didstart", recheck)
        add("com.apple.screensaver.didstop", recheck)
        isLocked = Self.isSessionLocked
        return isLocked
    }

    public func stop() {
        let center = DistributedNotificationCenter.default()
        for o in observers { center.removeObserver(o) }
        observers.removeAll()
    }

    private func report(_ locked: Bool) {
        guard locked != isLocked else { return }
        isLocked = locked
        log.info("screen \(locked ? "locked" : "unlocked", privacy: .public)")
        onChange?(locked)
    }
}
