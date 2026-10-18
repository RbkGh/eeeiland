import Foundation

public protocol Cancellable {
    func cancel()
}

@MainActor
public protocol Scheduler {
    func schedule(after delay: TimeInterval, _ work: @escaping @MainActor () -> Void) -> Cancellable
}

private struct WorkItemCancellable: Cancellable {
    let item: DispatchWorkItem
    func cancel() { item.cancel() }
}

@MainActor
public final class MainQueueScheduler: Scheduler {
    public init() {}

    public func schedule(after delay: TimeInterval, _ work: @escaping @MainActor () -> Void) -> Cancellable {
        let item = DispatchWorkItem {
            MainActor.assumeIsolated { work() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        return WorkItemCancellable(item: item)
    }
}
