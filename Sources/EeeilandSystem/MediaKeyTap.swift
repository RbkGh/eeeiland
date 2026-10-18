import Foundation
import AppKit
import CoreGraphics
import EeeilandCore
import os

public protocol MediaKeyTapping: AnyObject {
    /// Return true to swallow the event.
    var handler: ((MediaKeyEvent) -> Bool)? { get set }
    @discardableResult func start() -> Bool
    func stop()
    var isRunning: Bool { get }
}

public final class MediaKeyTap: MediaKeyTapping {
    public var handler: ((MediaKeyEvent) -> Bool)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private let log = Logger(subsystem: "com.eeeiland.app", category: "MediaKeyTap")

    public init() {}

    deinit { stop() }

    public var isRunning: Bool { tap != nil }

    @discardableResult
    public func start() -> Bool {
        if tap != nil { return true }
        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<MediaKeyTap>.fromOpaque(userInfo).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                           options: .defaultTap, eventsOfInterest: CGEventMask(1 << 14),
                                           callback: callback, userInfo: userInfo) else {
            log.error("tapCreate failed (Accessibility permission missing?)")
            return false
        }
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        guard let src else {
            CFMachPortInvalidate(port)
            return false
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        tap = port
        source = src
        return true
    }

    public func stop() {
        if let src = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes) }
        if let port = tap {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        source = nil
        tap = nil
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let passThrough = Unmanaged.passUnretained(event)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return passThrough
        }
        guard let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8,
              let decoded = MediaKeyEvent.decode(data1: ns.data1, flags: event.flags.rawValue),
              let handler else { return passThrough }
        return handler(decoded) ? nil : passThrough
    }
}
