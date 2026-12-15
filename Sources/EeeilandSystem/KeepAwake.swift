import Foundation
import IOKit.pwr_mgt
import os

/// Prevents idle display sleep with a power-management assertion (the public API `caffeinate -d` uses).
public final class KeepAwake {
    private var assertion: IOPMAssertionID = 0
    private let log = Logger(subsystem: "com.eeeiland.app", category: "KeepAwake")

    public init() {}

    deinit { disable() }

    public var isActive: Bool { assertion != 0 }

    /// Returns false when the assertion could not be created.
    @discardableResult
    public func enable() -> Bool {
        guard assertion == 0 else { return true }
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 "Eeeiland keep awake" as CFString, &id)
        guard result == kIOReturnSuccess else {
            log.error("IOPMAssertionCreateWithName failed: \(result)")
            return false
        }
        assertion = id
        return true
    }

    public func disable() {
        guard assertion != 0 else { return }
        IOPMAssertionRelease(assertion)
        assertion = 0
    }
}
