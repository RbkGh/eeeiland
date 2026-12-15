import Foundation
import os

/// A private WindowServer Space at a very high absolute level, so windows moved into it draw above the lock
/// screen (and above fullscreen apps).
///
/// PRIVATE API. SkyLight is resolved at runtime with `dlopen`/`dlsym` (never linked), the same way
/// open-source lock-screen widget projects do it. The functions are undocumented, their signatures are
/// community reverse-engineered, and they can change or disappear with any macOS update. Every missing
/// symbol makes `isAvailable` false and every method a no-op; nothing here may crash the app.
public final class LockSpace {
    private typealias MainConnectionID = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int32, UnsafeRawPointer?) -> UInt64
    private typealias SpaceSetAbsoluteLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias ShowHideSpaces = @convention(c) (Int32, CFArray) -> Int32
    private typealias SpaceAddWindowsAndRemoveFromSpaces = @convention(c) (Int32, UInt64, CFArray, Int32) -> Int32
    private typealias RemoveWindowsFromSpaces = @convention(c) (Int32, CFArray, CFArray) -> Int32
    private typealias AddWindowsToSpaces = @convention(c) (Int32, CFArray, CFArray) -> Int32
    private typealias GetActiveSpace = @convention(c) (Int32) -> UInt64
    private typealias SpaceDestroy = @convention(c) (Int32, UInt64) -> Int32

    private struct API {
        let mainConnectionID: MainConnectionID
        let spaceCreate: SpaceCreate
        let setAbsoluteLevel: SpaceSetAbsoluteLevel
        let showSpaces: ShowHideSpaces
        let hideSpaces: ShowHideSpaces
        let addWindows: SpaceAddWindowsAndRemoveFromSpaces
        let spaceDestroy: SpaceDestroy
        // Optional: used to hand windows back to the current Space on removal.
        let removeWindows: RemoveWindowsFromSpaces?
        let addWindowsToSpaces: AddWindowsToSpaces?
        let activeSpace: GetActiveSpace?
    }

    /// Above the lock screen / login window shield. Lock-screen widget projects use values in the
    /// hundreds; 400 sits above the system's own lock-screen layers on macOS 14–26.
    public static let defaultLevel: Int32 = 400

    private static let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
    private let symbols: PrivateSymbols?
    private let api: API?
    private let level: Int32
    private var connection: Int32 = 0
    private var space: UInt64 = 0
    private var windows: Set<Int> = []
    private let log = Logger(subsystem: "com.eeeiland.app", category: "LockSpace")

    public init(level: Int32 = LockSpace.defaultLevel) {
        self.level = level
        let s = PrivateSymbols(path: Self.path)
        symbols = s
        if let s,
           let main = s.function("SLSMainConnectionID", as: MainConnectionID.self),
           let create = s.function("SLSSpaceCreate", as: SpaceCreate.self),
           let setLevel = s.function("SLSSpaceSetAbsoluteLevel", as: SpaceSetAbsoluteLevel.self),
           let show = s.function("SLSShowSpaces", as: ShowHideSpaces.self),
           let hide = s.function("SLSHideSpaces", as: ShowHideSpaces.self),
           let add = s.function("SLSSpaceAddWindowsAndRemoveFromSpaces", as: SpaceAddWindowsAndRemoveFromSpaces.self),
           let destroy = s.function("SLSSpaceDestroy", as: SpaceDestroy.self) {
            api = API(mainConnectionID: main, spaceCreate: create, setAbsoluteLevel: setLevel, showSpaces: show,
                      hideSpaces: hide, addWindows: add, spaceDestroy: destroy,
                      removeWindows: s.function("SLSRemoveWindowsFromSpaces", as: RemoveWindowsFromSpaces.self),
                      addWindowsToSpaces: s.function("SLSAddWindowsToSpaces", as: AddWindowsToSpaces.self),
                      activeSpace: s.function("SLSGetActiveSpace", as: GetActiveSpace.self))
        } else {
            api = nil
            log.error("SkyLight space symbols unavailable; lock-screen windows disabled")
        }
    }

    deinit { destroy() }

    /// All required SkyLight symbols resolved.
    public var isAvailable: Bool { api != nil }

    /// Creates the space on first use. Returns false when unavailable or creation failed.
    private func ensureSpace() -> Bool {
        guard let api else { return false }
        if space != 0 { return true }
        connection = api.mainConnectionID()
        let id = api.spaceCreate(connection, 1, nil)
        guard id != 0 else {
            log.error("SLSSpaceCreate returned 0")
            return false
        }
        _ = api.setAbsoluteLevel(connection, id, level)
        space = id
        return true
    }

    /// Moves a window (by `NSWindow.windowNumber`) into the space.
    public func add(windowNumber: Int) {
        guard windowNumber > 0, ensureSpace(), let api else { return }
        // 7: remove from all of the window's current spaces (flags as used by lock-screen widget projects).
        let r = api.addWindows(connection, space, [NSNumber(value: windowNumber)] as CFArray, 7)
        if r != 0 { log.error("SLSSpaceAddWindowsAndRemoveFromSpaces failed: \(r)") }
        windows.insert(windowNumber)
    }

    /// Takes a window out of the space and puts it back on the active Space. Callers should re-order the
    /// window afterwards so the WindowServer re-applies its collection behavior.
    public func remove(windowNumber: Int) {
        guard let api, space != 0, windows.remove(windowNumber) != nil else { return }
        let list = [NSNumber(value: windowNumber)] as CFArray
        _ = api.removeWindows?(connection, list, [NSNumber(value: space)] as CFArray)
        if let active = api.activeSpace?(connection), active != 0 {
            _ = api.addWindowsToSpaces?(connection, list, [NSNumber(value: active)] as CFArray)
        }
    }

    public func show() {
        guard ensureSpace(), let api else { return }
        _ = api.showSpaces(connection, [NSNumber(value: space)] as CFArray)
    }

    public func hide() {
        guard let api, space != 0 else { return }
        _ = api.hideSpaces(connection, [NSNumber(value: space)] as CFArray)
    }

    /// Returns every window and destroys the space.
    public func destroy() {
        guard let api, space != 0 else { return }
        for w in windows { remove(windowNumber: w) }
        _ = api.hideSpaces(connection, [NSNumber(value: space)] as CFArray)
        _ = api.spaceDestroy(connection, space)
        space = 0
    }
}
