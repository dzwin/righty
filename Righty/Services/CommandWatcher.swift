import Darwin
import Foundation

// 用后台专用串行队列上的 DispatchSource + DistributedNotificationCenter 监听 commands/ 目录变动，
// 确保主线程 UI 弹窗或交互永不阻塞访达右键命令调度
final class CommandWatcher {
    private let directoryURL: URL
    private let onEvent: () -> Void
    private let queue = DispatchQueue(label: "com.dzwin.righty.commandWatcher", qos: .userInitiated)
    private let queueKey = DispatchSpecificKey<UInt8>()
    private let notificationQueue: OperationQueue
    private var fileDescriptor: Int32 = -1
    private var source: DispatchSourceFileSystemObject?
    private var rearmWorkItem: DispatchWorkItem?
    private var distributedObserver: NSObjectProtocol?
    private var isRunning = false

    init(directoryURL: URL = ConfigStore.commandsDirectoryURL, onEvent: @escaping () -> Void) {
        self.directoryURL = directoryURL
        self.onEvent = onEvent
        let opQueue = OperationQueue()
        opQueue.name = "com.dzwin.righty.commandWatcher.notify"
        opQueue.maxConcurrentOperationCount = 1
        opQueue.underlyingQueue = queue
        self.notificationQueue = opQueue
        queue.setSpecific(key: queueKey, value: 1)
    }

    deinit {
        stop()
    }

    private func syncOnQueue(_ block: () -> Void) {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            block()
        } else {
            queue.sync(execute: block)
        }
    }

    func start() {
        syncOnQueue {
            startLocked()
        }
    }

    func stop() {
        syncOnQueue {
            stopLocked()
        }
    }

    private func startLocked() {
        stopLocked()
        isRunning = true
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        } catch {
            AppLog.writeAsync("CommandWatcher 创建目录失败: \(error.localizedDescription)")
            isRunning = false
            return
        }

        let fd = open(directoryURL.path, O_EVTONLY | O_CLOEXEC)
        guard fd >= 0 else {
            AppLog.writeAsync("CommandWatcher 打开目录监听失败: errno=\(errno)")
            isRunning = false
            return
        }
        fileDescriptor = fd

        if directoryURL.standardizedFileURL == ConfigStore.commandsDirectoryURL.standardizedFileURL {
            distributedObserver = DistributedNotificationCenter.default().addObserver(
                forName: .rightyCommand,
                object: nil,
                queue: notificationQueue
            ) { [weak self] _ in
                guard let self, self.isRunning else { return }
                self.onEvent()
            }
        }

        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename],
            queue: queue
        )
        src.setEventHandler { [weak self, weak src] in
            guard let self, self.isRunning, let src else { return }
            let flags = src.data
            if flags.contains(.delete) || flags.contains(.rename) {
                // 目录被删除或重命名时延迟重新挂载监听
                self.cancelCurrentSourceLocked()
                self.rearmWorkItem?.cancel()
                let item = DispatchWorkItem { [weak self] in
                    guard let self, self.isRunning else { return }
                    self.startLocked()
                    self.onEvent()
                }
                self.rearmWorkItem = item
                self.queue.asyncAfter(deadline: .now() + 0.2, execute: item)
                return
            }
            self.onEvent()
        }
        src.setCancelHandler { [fd] in
            close(fd)
        }
        source = src
        src.resume()
    }

    private func stopLocked() {
        isRunning = false
        rearmWorkItem?.cancel()
        rearmWorkItem = nil
        if let obs = distributedObserver {
            DistributedNotificationCenter.default().removeObserver(obs)
            distributedObserver = nil
        }
        cancelCurrentSourceLocked()
    }

    private func cancelCurrentSourceLocked() {
        if let src = source {
            src.cancel()
            source = nil
            fileDescriptor = -1
        } else if fileDescriptor >= 0 {
            close(fileDescriptor)
            fileDescriptor = -1
        }
    }
}
