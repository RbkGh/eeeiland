import Foundation
@testable import EeeilandCore

@MainActor
final class TestScheduler: Scheduler {
    private final class Entry: Cancellable {
        let due: TimeInterval
        let seq: Int
        let work: @MainActor () -> Void
        var cancelled = false
        init(due: TimeInterval, seq: Int, work: @escaping @MainActor () -> Void) {
            self.due = due; self.seq = seq; self.work = work
        }
        func cancel() { cancelled = true }
    }

    private(set) var now: TimeInterval = 0
    private var entries: [Entry] = []
    private var nextSeq = 0

    func schedule(after delay: TimeInterval, _ work: @escaping @MainActor () -> Void) -> Cancellable {
        let entry = Entry(due: now + delay, seq: nextSeq, work: work)
        nextSeq += 1
        entries.append(entry)
        return entry
    }

    func advance(by interval: TimeInterval) {
        let target = now + interval
        while let next = entries
            .filter({ !$0.cancelled && $0.due <= target + 1e-9 })
            .min(by: { ($0.due, $0.seq) < ($1.due, $1.seq) }) {
            entries.removeAll { $0 === next }
            now = max(now, next.due)
            next.work()
        }
        entries.removeAll { $0.cancelled }
        now = target
    }
}
