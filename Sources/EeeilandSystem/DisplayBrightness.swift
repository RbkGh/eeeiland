import Foundation
import CoreGraphics
import os

public protocol BrightnessControlling: AnyObject {
    var isAvailable: Bool { get }
    func brightness() -> Double?
    @discardableResult func setBrightness(_ v: Double) -> Bool
}

public final class DisplayBrightness: BrightnessControlling {
    private typealias GetFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (UInt32, Float) -> Int32

    private let symbols: PrivateSymbols?
    private let getFn: GetFn?
    private let setFn: SetFn?
    private let log = Logger(subsystem: "com.eeeiland.app", category: "DisplayBrightness")

    public init() {
        let s = PrivateSymbols(path: "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices")
        symbols = s
        getFn = s?.function("DisplayServicesGetBrightness", as: GetFn.self)
        setFn = s?.function("DisplayServicesSetBrightness", as: SetFn.self)
        if getFn == nil || setFn == nil { log.error("DisplayServices symbols unavailable") }
    }

    private func builtInDisplay() -> UInt32? {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    public var isAvailable: Bool {
        getFn != nil && setFn != nil && builtInDisplay() != nil
    }

    public func brightness() -> Double? {
        guard let getFn, let id = builtInDisplay() else { return nil }
        var value: Float = 0
        guard getFn(id, &value) == 0 else {
            log.error("DisplayServicesGetBrightness failed")
            return nil
        }
        return Double(value)
    }

    @discardableResult
    public func setBrightness(_ v: Double) -> Bool {
        guard let setFn, let id = builtInDisplay() else { return false }
        let clamped = Float(min(1, max(0, v)))
        guard setFn(id, clamped) == 0 else {
            log.error("DisplayServicesSetBrightness failed")
            return false
        }
        return true
    }
}
