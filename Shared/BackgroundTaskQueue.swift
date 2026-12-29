import Foundation

enum BackgroundTaskState: Equatable {
    case queued
    case running
    case cancelling
}

struct BackgroundTaskItem: Identifiable, Equatable {
    let id: UUID
    let label: String
    let detail: String
    let systemImage: String
    let createdAt: Date
    var startedAt: Date?
    var state: BackgroundTaskState = .queued
    var progressPercent: Int?
    var writtenBytes: Int64 = 0

    var isQueued: Bool { state == .queued }
    var isCancelling: Bool { state == .cancelling }
}

struct BackgroundTaskCancelSummary: Equatable {
    let cancelledRunningCount: Int
    let cancelledQueuedCount: Int
    var totalCancelled: Int { cancelledRunningCount + cancelledQueuedCount }
}

// 后台耗时任务队列：任务入队即对 UI 可见，支持同时取消运行中与排队中任务
final class BackgroundTaskQueue {
    private enum Lifecycle {
        case queued
        case running
    }

    private let operationQueue: OperationQueue
    private let lock = NSLock()
    private var items: [BackgroundTaskItem] = []
    private var operations: [UUID: Operation] = [:]
    private var lifecycles: [UUID: Lifecycle] = [:]

    var onChange: (([BackgroundTaskItem]) -> Void)?
    var onTaskFinished: ((UUID) -> Void)?

    init(maxConcurrent: Int = 2) {
        let queue = OperationQueue()
        queue.name = "com.dzwin.righty.heavyCommands"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = max(1, maxConcurrent)
        self.operationQueue = queue
    }

    var snapshot: [BackgroundTaskItem] {
        lock.lock()
        let copy = items
        lock.unlock()
        return copy
    }

    @discardableResult
    func enqueue(
        label: String,
        detail: String = "",
        systemImage: String = "archivebox.fill",
        work: @escaping (UUID) -> Void
    ) -> UUID {
        let id = UUID()
        let item = BackgroundTaskItem(
            id: id,
            label: label,
            detail: detail,
            systemImage: systemImage,
            createdAt: Date(),
            startedAt: nil,
            state: .queued
        )
        let op = BlockOperation()
        op.addExecutionBlock { [weak self, weak op] in
            guard let self else { return }
            self.lock.lock()
            let eligible = self.lifecycles[id] == .queued
                && op?.isCancelled != true
                && !Shell.isCancelled(taskID: id)
            if !eligible {
                self.lifecycles.removeValue(forKey: id)
                self.operations.removeValue(forKey: id)
                self.items.removeAll { $0.id == id }
                let snap = self.items
                let finishedHandler = self.onTaskFinished
                let changeHandler = self.onChange
                self.lock.unlock()

                finishedHandler?(id)
                Shell.cleanupStagingURLs(for: id)
                Shell.clearCancellation(taskID: id)
                changeHandler?(snap)
                return
            }

            self.lifecycles[id] = .running
            if let idx = self.items.firstIndex(where: { $0.id == id }) {
                self.items[idx].state = .running
                self.items[idx].startedAt = Date()
            }
            let snap = self.items
            let changeHandler = self.onChange
            self.lock.unlock()

            changeHandler?(snap)
            defer { self.finish(id) }
            work(id)
        }

        lock.lock()
        items.append(item)
        operations[id] = op
        lifecycles[id] = .queued
        let snap = items
        let changeHandler = onChange
        lock.unlock()

        changeHandler?(snap)
        operationQueue.addOperation(op)
        return id
    }

    func updateProgress(_ id: UUID, percent: Int) {
        let clamped = max(0, min(100, percent))
        lock.lock()
        guard let idx = items.firstIndex(where: { $0.id == id }),
              items[idx].state == .running,
              items[idx].progressPercent != clamped else {
            lock.unlock()
            return
        }
        items[idx].progressPercent = clamped
        let snap = items
        let changeHandler = onChange
        lock.unlock()

        changeHandler?(snap)
    }

    func updateWrittenBytes(_ updates: [UUID: Int64]) {
        guard !updates.isEmpty else { return }
        lock.lock()
        var changed = false
        for idx in items.indices {
            if let bytes = updates[items[idx].id], items[idx].writtenBytes != bytes {
                items[idx].writtenBytes = bytes
                changed = true
            }
        }
        guard changed else {
            lock.unlock()
            return
        }
        let snap = items
        let changeHandler = onChange
        lock.unlock()

        changeHandler?(snap)
    }

    @discardableResult
    func cancel(id: UUID) -> BackgroundTaskCancelSummary {
        lock.lock()
        guard let idx = items.firstIndex(where: { $0.id == id }),
              items[idx].state != .cancelling,
              let lifecycle = lifecycles[id] else {
            lock.unlock()
            return BackgroundTaskCancelSummary(cancelledRunningCount: 0, cancelledQueuedCount: 0)
        }

        let op = operations[id]
        if lifecycle == .queued {
            lifecycles.removeValue(forKey: id)
            operations.removeValue(forKey: id)
            items.remove(at: idx)
            let snap = items
            let finishedHandler = onTaskFinished
            let changeHandler = onChange
            lock.unlock()

            Shell.cancel(taskID: id)
            op?.cancel()
            finishedHandler?(id)
            Shell.cleanupStagingURLs(for: id)
            Shell.clearCancellation(taskID: id)
            changeHandler?(snap)
            return BackgroundTaskCancelSummary(cancelledRunningCount: 0, cancelledQueuedCount: 1)
        } else {
            items[idx].state = .cancelling
            let snap = items
            let changeHandler = onChange
            lock.unlock()

            Shell.cancel(taskID: id)
            op?.cancel()
            changeHandler?(snap)
            return BackgroundTaskCancelSummary(cancelledRunningCount: 1, cancelledQueuedCount: 0)
        }
    }

    @discardableResult
    func cancelAll() -> BackgroundTaskCancelSummary {
        lock.lock()
        var queuedIDs: [UUID] = []
        var queuedOps: [Operation] = []
        var runningIDs: [UUID] = []
        var runningOps: [Operation] = []
        var remaining: [BackgroundTaskItem] = []

        for var item in items {
            let id = item.id
            guard let lifecycle = lifecycles[id] else { continue }
            if lifecycle == .queued {
                queuedIDs.append(id)
                lifecycles.removeValue(forKey: id)
                if let op = operations.removeValue(forKey: id) {
                    queuedOps.append(op)
                }
            } else {
                if item.state != .cancelling {
                    item.state = .cancelling
                    runningIDs.append(id)
                    if let op = operations[id] {
                        runningOps.append(op)
                    }
                }
                remaining.append(item)
            }
        }

        // 兜底清理任何已登记但尚未同步到 items 的异常键
        let knownIDs = Set(remaining.map(\.id))
        for (id, lifecycle) in lifecycles where !knownIDs.contains(id) {
            if lifecycle == .queued {
                queuedIDs.append(id)
                lifecycles.removeValue(forKey: id)
                if let op = operations.removeValue(forKey: id) {
                    queuedOps.append(op)
                }
            }
        }

        let changed = !queuedIDs.isEmpty || !runningIDs.isEmpty
        if changed {
            items = remaining
        }
        let snap = items
        let finishedHandler = onTaskFinished
        let changeHandler = onChange
        lock.unlock()

        for id in queuedIDs {
            Shell.cancel(taskID: id)
        }
        for op in queuedOps {
            op.cancel()
        }
        for id in queuedIDs {
            finishedHandler?(id)
            Shell.cleanupStagingURLs(for: id)
            Shell.clearCancellation(taskID: id)
        }
        for id in runningIDs {
            Shell.cancel(taskID: id)
        }
        for op in runningOps {
            op.cancel()
        }
        if changed {
            changeHandler?(snap)
        }
        return BackgroundTaskCancelSummary(
            cancelledRunningCount: runningIDs.count,
            cancelledQueuedCount: queuedIDs.count
        )
    }

    func cancelAllForTermination() {
        _ = cancelAll()
        operationQueue.cancelAllOperations()
    }

    private func finish(_ id: UUID) {
        // 先在锁内原子摘除运行态记录，再清理暂存与取消表，避免并发 cancel(id:) 重新插入残留的取消标志或误弹取消提示
        lock.lock()
        let finishedHandler = onTaskFinished
        let removedLifecycle = lifecycles.removeValue(forKey: id) != nil
        let removedOp = operations.removeValue(forKey: id) != nil
        let before = items.count
        items.removeAll { $0.id == id }
        let changed = removedLifecycle || removedOp || items.count != before
        let snap = items
        let changeHandler = onChange
        lock.unlock()

        finishedHandler?(id)
        Shell.cleanupStagingURLs(for: id)
        Shell.clearCancellation(taskID: id)

        if changed {
            changeHandler?(snap)
        }
    }
}
