import Darwin
import Foundation

// 用 DispatchSource 监听 commands/ 目录变动，替代定时轮询
final class CommandWatcher {
    private let directoryURL: URL
    private let onEvent: () -> Void
    private var fileDescriptor: Int32 = -1
    private var source: DispatchSourceFileSystemObject?
    private var rearmWorkItem: DispatchWorkItem?
    private var isRunning = false

    init(directoryURL: URL = ConfigStore.commandsDirectoryURL, onEvent: @escaping () -> Void) {
        self.directoryURL = directoryURL
        self.onEvent = onEvent
    }

    deinit {
        stop()
    }

    func start() {
        stop()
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

        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename],
            queue: .main
        )
        src.setEventHandler { [weak self, weak src] in
            guard let self, self.isRunning, let src else { return }
            let flags = src.data
            if flags.contains(.delete) || flags.contains(.rename) {
                // 目录被删除或重命名时延迟重新挂载监听
                self.cancelCurrentSource()
                self.rearmWorkItem?.cancel()
                let item = DispatchWorkItem { [weak self] in
                    guard let self, self.isRunning else { return }
                    self.start()
                    self.onEvent()
                }
                self.rearmWorkItem = item
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: item)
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

    func stop() {
        isRunning = false
        rearmWorkItem?.cancel()
        rearmWorkItem = nil
        cancelCurrentSource()
    }

    private func cancelCurrentSource() {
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
