import Testing
@testable import EeeilandCore

@MainActor struct TestSchedulerTests {
    @Test func runsWorkInDueOrder() {
        let s = TestScheduler(); var log: [String] = []
        _ = s.schedule(after: 2) { log.append("b") }
        _ = s.schedule(after: 1) { log.append("a") }
        s.advance(by: 1.5); #expect(log == ["a"])
        s.advance(by: 0.5); #expect(log == ["a", "b"])
    }
    @Test func cancelledWorkDoesNotRun() {
        let s = TestScheduler(); var ran = false
        let c = s.schedule(after: 1) { ran = true }
        c.cancel(); s.advance(by: 2); #expect(!ran)
    }
    @Test func workScheduledDuringAdvanceRunsIfDue() {
        let s = TestScheduler(); var log: [Int] = []
        _ = s.schedule(after: 1) { log.append(1); _ = s.schedule(after: 0.5) { log.append(2) } }
        s.advance(by: 2); #expect(log == [1, 2])
    }
}
