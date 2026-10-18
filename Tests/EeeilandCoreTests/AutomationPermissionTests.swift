import Testing
@testable import EeeilandCore

struct AutomationPermissionTests {
    @Test func mapsStatusCodes() {
        #expect(AutomationPermission(status: 0) == .granted)
        #expect(AutomationPermission(status: -1743) == .denied)
        #expect(AutomationPermission(status: -1744) == .notDetermined)
        #expect(AutomationPermission(status: -600) == .appNotRunning)
        #expect(AutomationPermission(status: -50) == .unknown(-50))
    }

    @Test func labels() {
        #expect(AutomationPermission.granted.label == "Granted")
        #expect(AutomationPermission.denied.label == "Denied")
        #expect(AutomationPermission.notDetermined.label == "Not yet asked")
        #expect(AutomationPermission.appNotRunning.label == "Unknown (app not running)")
    }
}
