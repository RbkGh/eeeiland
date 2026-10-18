import Testing
import Foundation
@testable import EeeilandCore

struct SwipeAccumulatorTests {
    @Test func naturalAndTraditionalDown() {
        var a = SwipeAccumulator(); #expect(a.add(dx: 0, dy: 31, invertedFromDevice: true) == .down)
        var t = SwipeAccumulator(); #expect(t.add(dx: 0, dy: -31, invertedFromDevice: false) == .down)
    }
    @Test func accumulatesAcrossEvents() {
        var a = SwipeAccumulator()
        #expect(a.add(dx: 15, dy: 0, invertedFromDevice: true) == nil)
        #expect(a.add(dx: 16, dy: 0, invertedFromDevice: true) == .right)
    }
    @Test func dominantAxisWins() { var a = SwipeAccumulator(); #expect(a.add(dx: 10, dy: -31, invertedFromDevice: true) == .up) }
    @Test func locksUntilReset() {
        var a = SwipeAccumulator(); _ = a.add(dx: -31, dy: 0, invertedFromDevice: true)
        #expect(a.add(dx: -100, dy: 0, invertedFromDevice: true) == nil)
        a.reset(); #expect(a.add(dx: -31, dy: 0, invertedFromDevice: true) == .left)
    }
}
