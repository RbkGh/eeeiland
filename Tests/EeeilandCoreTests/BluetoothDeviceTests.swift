import Testing
@testable import EeeilandCore

struct BluetoothDeviceTests {
    @Test func productIDWins() {
        #expect(DeviceClassifier.kind(name: "Bob's Buds", majorClass: 0x04, minorClass: 0x06, productID: 0x200E) == .airpodsPro)
        #expect(DeviceClassifier.kind(name: "x", majorClass: 0, minorClass: 0, productID: 0x200A) == .airpodsMax)
        #expect(DeviceClassifier.kind(name: "x", majorClass: 0, minorClass: 0, productID: 0x200F) == .airpods)
        #expect(DeviceClassifier.kind(name: "x", majorClass: 0, minorClass: 0, productID: 0x200B) == .beats)
    }
    @Test func nameFallback() {
        #expect(DeviceClassifier.kind(name: "Ann’s AirPods Pro", majorClass: 0, minorClass: 0, productID: nil) == .airpodsPro)
        #expect(DeviceClassifier.kind(name: "AIRPODS", majorClass: 0, minorClass: 0, productID: nil) == .airpods)
    }
    @Test func classFallback() {
        #expect(DeviceClassifier.kind(name: "WH-1000XM5", majorClass: 0x04, minorClass: 0x06, productID: nil) == .headphones)
        #expect(DeviceClassifier.kind(name: "Boom", majorClass: 0x04, minorClass: 0x05, productID: nil) == .speaker)
        #expect(DeviceClassifier.kind(name: "Magic Keyboard", majorClass: 0x05, minorClass: 0x10, productID: nil) == .keyboard)
        #expect(DeviceClassifier.kind(name: "Magic Trackpad", majorClass: 0x05, minorClass: 0x20, productID: nil) == .trackpad)
        #expect(DeviceClassifier.kind(name: "MX Master", majorClass: 0x05, minorClass: 0x20, productID: nil) == .mouse)
        #expect(DeviceClassifier.kind(name: "Pad", majorClass: 0x05, minorClass: 0x02, productID: nil) == .gamepad)
        #expect(DeviceClassifier.kind(name: "Thing", majorClass: 0x1F, minorClass: 0, productID: nil) == .other)
    }
    @Test func batteryText() {
        #expect(DeviceBattery(left: 80, right: 75, case: 50).displayText == "L 80%  R 75%")
        #expect(DeviceBattery(right: 60).displayText == "60%")
        #expect(DeviceBattery(single: 90).displayText == "90%")
        #expect(DeviceBattery(case: 40).displayText == nil)
        #expect(DeviceBattery().isEmpty)
    }
    @Test func symbols() {
        #expect(DeviceKind.airpodsPro.symbolName == "airpodspro")
        #expect(DeviceKind.other.symbolName == "dot.radiowaves.left.and.right")
        #expect(DeviceKind.keyboard.isAudio == false && DeviceKind.headphones.isAudio)
    }
}
