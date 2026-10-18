import Testing
@testable import EeeilandCore

struct MediaKeyTests {
    @Test func decodesVolumeUpKeyDown() {
        #expect(MediaKeyEvent.decode(data1: (0 << 16) | 0x0A00, flags: 0)
                == MediaKeyEvent(key: .soundUp, isDown: true, isRepeat: false, isFine: false))
    }
    @Test func decodesKeyUpAndRepeat() {
        #expect(MediaKeyEvent.decode(data1: (7 << 16) | 0x0B00, flags: 0)?.isDown == false)
        #expect(MediaKeyEvent.decode(data1: (1 << 16) | 0x0A01, flags: 0)?.isRepeat == true)
    }
    @Test func optionShiftMeansFine() {
        #expect(MediaKeyEvent.decode(data1: (2 << 16) | 0x0A00, flags: 0xA0000)?.isFine == true)
        #expect(MediaKeyEvent.decode(data1: (2 << 16) | 0x0A00, flags: 0x80000)?.isFine == false)
    }
    @Test func unknownKeyIsNil() { #expect(MediaKeyEvent.decode(data1: (16 << 16) | 0x0A00, flags: 0) == nil) }
    @Test func policyPassesThroughWhenDisabledOrUnavailable() {
        #expect(MediaKeyPolicy.shouldHandle(.soundUp, hudEnabled: true, brightnessAvailable: false))
        #expect(!MediaKeyPolicy.shouldHandle(.soundUp, hudEnabled: false, brightnessAvailable: true))
        #expect(!MediaKeyPolicy.shouldHandle(.brightnessUp, hudEnabled: true, brightnessAvailable: false))
        #expect(MediaKeyPolicy.shouldHandle(.brightnessDown, hudEnabled: true, brightnessAvailable: true))
    }
}
