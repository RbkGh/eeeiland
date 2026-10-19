import Testing
import Foundation
@testable import EeeilandCore

struct SilenceDetectorTests {
    @Test func reportsSilenceOnlyAfterThreshold() {
        var d = SilenceDetector(threshold: 3)
        #expect(d.update(isSilent: true, now: 10) == false)
        #expect(d.update(isSilent: true, now: 12.9) == false)
        #expect(d.update(isSilent: true, now: 13) == true)
        #expect(d.update(isSilent: true, now: 20) == true)
    }

    @Test func oneNonSilentFrameResets() {
        var d = SilenceDetector(threshold: 3)
        _ = d.update(isSilent: true, now: 0)
        #expect(d.update(isSilent: true, now: 3) == true)
        #expect(d.update(isSilent: false, now: 3.1) == false)
        #expect(d.update(isSilent: true, now: 3.2) == false)
        #expect(d.update(isSilent: true, now: 6.1) == false)
        #expect(d.update(isSilent: true, now: 6.2) == true)
    }

    @Test func resetForgetsSilenceSoFar() {
        var d = SilenceDetector(threshold: 3)
        _ = d.update(isSilent: true, now: 0)
        d.reset()
        #expect(d.update(isSilent: true, now: 3) == false)
        #expect(d.update(isSilent: true, now: 6) == true)
    }

    @Test func neverSilentWhileSoundArrives() {
        var d = SilenceDetector(threshold: 3)
        for t in stride(from: 0.0, through: 10, by: 0.5) {
            #expect(d.update(isSilent: false, now: t) == false)
        }
    }
}
