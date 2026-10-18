import Testing
import Foundation
@testable import EeeilandCore

struct BatteryMonitorTests {
    func st(_ l: Double, plugged: Bool = false) -> BatteryState { .init(level: l, isCharging: plugged, isPluggedIn: plugged, hasBattery: true) }
    @Test func firstUpdateEmitsNothing() { var m = BatteryMonitor(); #expect(m.update(st(0.1, plugged: true)) == nil) }
    @Test func plugInEmitsChargingOnce() {
        var m = BatteryMonitor(); _ = m.update(st(0.55))
        #expect(m.update(st(0.55, plugged: true)) == .charging(level: 0.55))
        #expect(m.update(st(0.56, plugged: true)) == nil)
    }
    @Test func lowBatteryOncePerCycle() {
        var m = BatteryMonitor(); _ = m.update(st(0.21))
        #expect(m.update(st(0.19)) == .lowBattery(level: 0.19))
        #expect(m.update(st(0.18)) == nil)
        _ = m.update(st(0.18, plugged: true)); _ = m.update(st(0.25, plugged: true))
        _ = m.update(st(0.25)); #expect(m.update(st(0.19)) == .lowBattery(level: 0.19))
    }
    @Test func noLowBatteryWhilePlugged() {
        var m = BatteryMonitor(); _ = m.update(st(0.21, plugged: true)); #expect(m.update(st(0.19, plugged: true)) == nil)
    }
    @Test func customThreshold() {
        var m = BatteryMonitor(threshold: 0.1); _ = m.update(st(0.15))
        #expect(m.update(st(0.12)) == nil); #expect(m.update(st(0.09)) == .lowBattery(level: 0.09))
    }
    @Test func noBatteryNeverEmits() {
        var m = BatteryMonitor(); let d = BatteryState(level: 0, isCharging: false, isPluggedIn: false, hasBattery: false)
        _ = m.update(d); #expect(m.update(.init(level: 0, isCharging: false, isPluggedIn: true, hasBattery: false)) == nil)
    }
    @Test func lowPowerModeOnTransitionOnly() {
        var m = BatteryMonitor()
        #expect(m.lowPowerModeChanged(true) == .lowPowerMode)
        #expect(m.lowPowerModeChanged(true) == nil)
        #expect(m.lowPowerModeChanged(false) == nil)
    }
}
