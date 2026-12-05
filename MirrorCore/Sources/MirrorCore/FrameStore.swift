import Foundation

public struct FrameSnapshot: Sendable {
    public let jpeg: Data
    public let sequence: UInt64
    public let width: Int
    public let height: Int

    public init(jpeg: Data, sequence: UInt64, width: Int, height: Int) {
        self.jpeg = jpeg
        self.sequence = sequence
        self.width = width
        self.height = height
    }
}

public final class FrameStore: @unchecked Sendable {
    private let lock = NSLock()
    private let condition = NSCondition()
    private var latest: FrameSnapshot?
    private var sequenceCounter: UInt64 = 0
    private var _source: String = "demo"

    public init(source: String = "demo") {
        self._source = source
    }

    public func setSource(_ source: String) {
        lock.lock()
        _source = source
        lock.unlock()
    }

    public func source() -> String {
        lock.lock()
        let value = _source
        lock.unlock()
        return value
    }

    /// Stores a new frame and wakes all waiters. Keeps only the latest frame.
    @discardableResult
    public func update(jpeg: Data, width: Int, height: Int) -> FrameSnapshot {
        lock.lock()
        sequenceCounter &+= 1
        let snap = FrameSnapshot(jpeg: jpeg, sequence: sequenceCounter, width: width, height: height)
        latest = snap
        lock.unlock()

        condition.lock()
        condition.broadcast()
        condition.unlock()
        return snap
    }

    public func latestSnapshot() -> FrameSnapshot? {
        lock.lock()
        let snap = latest
        lock.unlock()
        return snap
    }

    public func latestSequence() -> UInt64 {
        lock.lock()
        let seq = sequenceCounter
        lock.unlock()
        return seq
    }

    /// Waits until a frame newer than `afterSequence` is available or timeout expires.
    /// Returns the new snapshot, or nil on timeout.
    public func waitForNext(after afterSequence: UInt64, timeout: TimeInterval) -> FrameSnapshot? {
        // Fast path: already newer.
        if let snap = latestSnapshot(), snap.sequence > afterSequence {
            return snap
        }

        let deadline = Date().addingTimeInterval(timeout)
        condition.lock()
        defer { condition.unlock() }

        while true {
            if let snap = latestSnapshotLocked(), snap.sequence > afterSequence {
                return snap
            }
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 {
                return nil
            }
            // NSCondition waits in seconds.
            condition.wait(until: Date().addingTimeInterval(min(remaining, 0.5)))
        }
    }

    // Must be called without `lock` held; reads under lock.
    private func latestSnapshotLocked() -> FrameSnapshot? {
        lock.lock()
        let snap = latest
        lock.unlock()
        return snap
    }
}
