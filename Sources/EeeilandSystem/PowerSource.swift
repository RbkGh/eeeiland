import Foundation
import IOKit.ps
import EeeilandCore
import os

public protocol PowerSourceMonitoring: AnyObject {
    func current() -> BatteryState
    var isLowPowerMode: Bool { get }
    var onChange: ((BatteryState) -> Void)? { get set }
    var onLowPowerModeChange: ((Bool) -> Void)? { get set }
    func start()
    func stop()
}

public final class PowerSource: PowerSourceMonitoring {
    public var onChange: ((BatteryState) -> Void)?
    public var onLowPowerModeChange: ((Bool) -> Void)?

    private var source: CFRunLoopSource?
    private var observer: NSObjectProtocol?
    private let log = Logger(subsystem: "com.eeeiland.app", category: "PowerSource")

    public init() {}

    deinit { stop() }

    public var isLowPowerMode: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled }

    public func current() -> BatteryState {
        let none = BatteryState(level: 0, isCharging: false, isPluggedIn: false, hasBattery: false)
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return none }
        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let cur = (desc[kIOPSCurrentCapacityKey] as? NSNumber)?.doubleValue ?? 0
            let max = (desc[kIOPSMaxCapacityKey] as? NSNumber)?.doubleValue ?? 0
            let level = max > 0 ? Swift.min(1, Swift.max(0, cur / max)) : 0
            let charging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            let plugged = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            return BatteryState(level: level, isCharging: charging, isPluggedIn: plugged, hasBattery: true)
        }
        return none
    }

    public func start() {
        guard source == nil else { return }
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            let me = Unmanaged<PowerSource>.fromOpaque(context).takeUnretainedValue()
            me.onChange?(me.current())
        }
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
            source = src
        } else {
            log.error("IOPSNotificationCreateRunLoopSource failed")
        }
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.onLowPowerModeChange?(self.isLowPowerMode)
        }
    }

    public func stop() {
        if let src = source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
            CFRunLoopSourceInvalidate(src)
        }
        source = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }
}
