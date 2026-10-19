import Testing
import CoreGraphics
import Foundation
@testable import EeeilandCore

struct NotchLayoutTests {
    @Test func notchFromAuxiliaryAreas() {
        let r = NotchLayout.notchRect(screenFrame: .init(x: 0, y: 0, width: 1512, height: 982),
            leftArea: .init(x: 0, y: 950, width: 662, height: 32), rightArea: .init(x: 850, y: 950, width: 662, height: 32), topInset: 32)
        #expect(r == CGRect(x: 662, y: 950, width: 188, height: 32))
    }
    @Test func pillWithoutNotch() {
        #expect(NotchLayout.notchRect(screenFrame: .init(x: 0, y: 0, width: 1920, height: 1080), leftArea: nil, rightArea: nil, topInset: 0)
                == CGRect(x: 867.5, y: 1048, width: 185, height: 32))
    }
    @Test func pillOnOffsetScreen() {
        #expect(NotchLayout.notchRect(screenFrame: .init(x: 1512, y: -98, width: 1920, height: 1080), leftArea: nil, rightArea: nil, topInset: 0)
                == CGRect(x: 2379.5, y: 950, width: 185, height: 32))
    }
    @Test func deviceNotificationsUseNotificationWidth() {
        let n = CGSize(width: 188, height: 32)
        let d = BluetoothDevice(address: "a", name: "n", kind: .airpods)
        #expect(NotchLayout.shapeSize(for: .init(content: .notification(.deviceConnected(d)), isExpanded: false), notch: n).width == n.width + 220)
        #expect(NotchLayout.shapeSize(for: .init(content: .notification(.deviceDisconnected(d)), isExpanded: false), notch: n).width == n.width + 220)
    }
    @Test func shapeSizes() {
        let n = CGSize(width: 188, height: 32)
        #expect(NotchLayout.shapeSize(for: .init(content: .idle, isExpanded: false), notch: n) == n)
        #expect(NotchLayout.shapeSize(for: .init(content: .notification(.lowPowerMode), isExpanded: false), notch: n) == CGSize(width: 408, height: 32))
        #expect(NotchLayout.shapeSize(for: .init(content: .quickPeek(.playing), isExpanded: false), notch: n) == CGSize(width: 408, height: 32))
        #expect(NotchLayout.shapeSize(for: .init(content: .live(.playing), isExpanded: false), notch: n) == CGSize(width: 268, height: 32))
        #expect(NotchLayout.shapeSize(for: .init(content: .live(.playing), isExpanded: true), notch: n) == CGSize(width: 520, height: 180))
    }
}
struct DisplaySelectorTests {
    let b = ScreenInfo(id: 1, isBuiltIn: true, isMain: false), m = ScreenInfo(id: 2, isBuiltIn: false, isMain: true), x = ScreenInfo(id: 3, isBuiltIn: false, isMain: false)
    @Test func builtInPreferred() { #expect(DisplaySelector.select(.builtIn, from: [m, b, x]) == [1]) }
    @Test func clamshellFallsBackToMain() { #expect(DisplaySelector.select(.builtIn, from: [m, x]) == [2]) }
    @Test func mainAndAll() { #expect(DisplaySelector.select(.main, from: [b, m]) == [2]); #expect(DisplaySelector.select(.all, from: [b, m, x]) == [1, 2, 3]) }
    @Test func noScreens() { #expect(DisplaySelector.select(.builtIn, from: []) == []) }
}
