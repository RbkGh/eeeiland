import Testing
import Foundation
@testable import EeeilandCore

struct SampleRingBufferTests {
    func write(_ b: SampleRingBuffer, _ values: [Float]) { values.withUnsafeBufferPointer { b.write($0) } }
    @Test func latestReturnsNewestOldestFirst() {
        let b = SampleRingBuffer(capacity: 8); write(b, (1...10).map(Float.init))
        var out = [Float](repeating: 0, count: 4)
        #expect(b.latest(4, into: &out)); #expect(out == [7, 8, 9, 10])
    }
    @Test func insufficientDataIsFalse() {
        let b = SampleRingBuffer(capacity: 8); write(b, [1, 2])
        var out = [Float](repeating: 0, count: 4); #expect(!b.latest(4, into: &out))
    }
    @Test func capacityRoundsUp() {
        let b = SampleRingBuffer(capacity: 5); write(b, (1...8).map(Float.init))
        var out = [Float](repeating: 0, count: 8); #expect(b.latest(8, into: &out)); #expect(out.first == 1)
    }
}
