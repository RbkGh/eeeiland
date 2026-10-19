import Testing
@testable import EeeilandCore

@MainActor struct DevicePresenterTests {
    let s: TestScheduler; let e: NotchEngine
    init() { s = TestScheduler(); e = NotchEngine(scheduler: s) }
    let pods = BluetoothDevice(address: "aa", name: "AirPods Pro", kind: .airpodsPro)
    let kb = BluetoothDevice(address: "kb", name: "Magic Keyboard", kind: .keyboard)
    func make(_ reader: @escaping (String) -> DeviceBattery? = { _ in nil }) -> DevicePresenter {
        DevicePresenter(engine: e, scheduler: s, batteryReader: reader)
    }
    @Test func seededDeviceConnectIsIgnored() {
        let p = make(); p.seed([pods]); p.connected(pods); s.advance(by: 3)
        #expect(e.presentation.content == .idle)
    }
    @Test func seededDeviceLaterDisconnectAndReconnectNotify() {
        let p = make(); p.seed([kb]); p.disconnected(kb); s.advance(by: 3)
        #expect(e.presentation.content == .notification(.deviceDisconnected(kb)))
        s.advance(by: 2); p.connected(kb)
        #expect(e.presentation.content == .notification(.deviceConnected(kb)))
    }
    @Test func nonAudioPresentsImmediatelyFor3s() {
        let p = make(); p.connected(kb)
        #expect(e.presentation.content == .notification(.deviceConnected(kb)))
        s.advance(by: 3); #expect(e.presentation.content == .idle)
    }
    @Test func audioWaitsForBattery() {
        var battery: DeviceBattery? = nil
        let p = make { _ in battery }; p.connected(pods)
        s.advance(by: 0.5); #expect(e.presentation.content == .idle)
        battery = DeviceBattery(left: 80, right: 75); s.advance(by: 0.5)
        var expected = pods; expected.battery = DeviceBattery(left: 80, right: 75)
        #expect(e.presentation.content == .notification(.deviceConnected(expected)))
    }
    @Test func batteryNeverAppearsPresentsWithoutBattery() {
        let p = make(); p.connected(pods); s.advance(by: 1.9); #expect(e.presentation.content == .idle)
        s.advance(by: 0.1); #expect(e.presentation.content == .notification(.deviceConnected(pods)))
    }
    @Test func flapWithinHoldIsSilent() {
        let p = make(); p.connected(kb); s.advance(by: 3)
        p.disconnected(kb); s.advance(by: 2); p.connected(kb); s.advance(by: 5)
        #expect(e.presentation.content == .idle)
    }
    @Test func disabledPresentsNothing() {
        let p = make(); p.isEnabled = false; p.connected(kb); #expect(e.presentation.content == .idle)
    }
    @Test func disconnectDuringBatteryWaitIsSilent() {
        let p = make(); p.connected(pods); s.advance(by: 0.5)
        p.disconnected(pods); s.advance(by: 3)
        #expect(e.presentation.content == .idle)
    }
    @Test func reconnectAfterSilentDisconnectWaitsForBatteryAgain() {
        let p = make { _ in DeviceBattery(left: 80, right: 75) }
        p.connected(pods); s.advance(by: 0.25); p.disconnected(pods); s.advance(by: 1)
        p.connected(pods); #expect(e.presentation.content == .idle)
        s.advance(by: 0.5)
        var expected = pods; expected.battery = DeviceBattery(left: 80, right: 75)
        #expect(e.presentation.content == .notification(.deviceConnected(expected)))
    }
}
