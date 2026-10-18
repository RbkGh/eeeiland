import Testing
import Foundation
@testable import EeeilandCore

struct BackoffTests {
    @Test func doublesToThirtyAndResets() {
        var b = Backoff(); #expect((0..<7).map { _ in b.next() } == [1, 2, 4, 8, 16, 30, 30])
        b.reset(); #expect(b.next() == 1)
    }
}
