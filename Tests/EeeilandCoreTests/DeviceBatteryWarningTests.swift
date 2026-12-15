import Testing
@testable import EeeilandCore

struct DeviceBatteryWarningTests {
    func buds(_ l: Int?, _ r: Int?, case c: Int? = nil, address: String = "a") -> BluetoothDevice {
        BluetoothDevice(address: address, name: "AirPods", kind: .airpods, battery: DeviceBattery(left: l, right: r, case: c))
    }

    @Test func firesOnceBelowThreshold() {
        var w = DeviceBatteryWarning()
        #expect(w.update(buds(40, 30)) == nil)
        let low = buds(40, 19)
        #expect(w.update(low) == .deviceLowBattery(low))
        #expect(w.update(buds(40, 15)) == nil)
        #expect(w.update(buds(40, 22)) == nil)
        #expect(w.update(buds(40, 18)) == nil)
    }

    @Test func rearmsAtTwentyFive() {
        var w = DeviceBatteryWarning()
        #expect(w.update(buds(19, 50)) != nil)
        #expect(w.update(buds(25, 50)) == nil)
        #expect(w.update(buds(19, 50)) != nil)
    }

    @Test func rearmsOnReconnect() {
        var w = DeviceBatteryWarning()
        #expect(w.update(buds(10, 50)) != nil)
        w.reset(address: "a")
        #expect(w.update(buds(10, 50)) != nil)
    }

    @Test func caseIsIgnoredAndSingleCounts() {
        var w = DeviceBatteryWarning()
        #expect(w.update(buds(80, 80, case: 5)) == nil)
        let headset = BluetoothDevice(address: "h", name: "Headset", kind: .headphones, battery: DeviceBattery(single: 12))
        #expect(w.update(headset) == .deviceLowBattery(headset))
        #expect(w.update(BluetoothDevice(address: "n", name: "X", kind: .headphones)) == nil)
    }

    @Test func devicesAreIndependent() {
        var w = DeviceBatteryWarning()
        #expect(w.update(buds(10, 50, address: "a")) != nil)
        #expect(w.update(buds(10, 50, address: "b")) != nil)
    }
}
