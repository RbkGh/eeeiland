import Synchronization

/// Single-producer ring of the most recent audio samples. `write` never allocates or locks,
/// so it is safe to call from a realtime IO thread; `latest` is called from one reader.
public final class SampleRingBuffer: @unchecked Sendable {
    private let capacity: Int
    private let mask: Int
    private let storage: UnsafeMutablePointer<Float>
    private let written = Atomic<Int>(0)

    public init(capacity: Int) {
        var size = 1
        while size < max(capacity, 1) { size <<= 1 }
        self.capacity = size
        mask = size - 1
        storage = .allocate(capacity: size)
        storage.initialize(repeating: 0, count: size)
    }

    deinit { storage.deallocate() }

    /// Single producer (IO thread).
    public func write(_ samples: UnsafeBufferPointer<Float>) {
        var position = written.load(ordering: .relaxed)
        for s in samples {
            storage[position & mask] = s
            position &+= 1
        }
        written.store(position, ordering: .releasing)
    }

    /// Copies the newest `count` samples, oldest first; false if fewer than `count` were
    /// written so far (or `count` exceeds the capacity).
    public func latest(_ count: Int, into destination: inout [Float]) -> Bool {
        let total = written.load(ordering: .acquiring)
        guard count > 0, count <= capacity, total >= count else { return false }
        if destination.count != count {
            destination = [Float](repeating: 0, count: count)
        }
        let start = total - count
        for i in 0..<count { destination[i] = storage[(start + i) & mask] }
        return true
    }
}
