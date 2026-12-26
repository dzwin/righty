import Darwin
import Foundation

struct ShellResult: Equatable {
    let output: String
    let status: Int32
    let timedOut: Bool
    let cancelled: Bool

    init(output: String, status: Int32, timedOut: Bool = false, cancelled: Bool = false) {
        self.output = output
        self.status = status
        self.timedOut = timedOut
        self.cancelled = cancelled
    }
}

// 带超时、任务取消和异步管道读取的外部命令封装
enum Shell {
    private static let readQueue = DispatchQueue(
        label: "com.dzwin.righty.shell.reader",
        qos: .userInitiated,
        attributes: .concurrent
    )

    private static let maxCapturedBytes = 4 * 1024 * 1024
    private static let registryLock = NSLock()
    private static var activeProcesses: [UUID: [Process]] = [:]
    private static var activeStagingURLs: [UUID: [URL]] = [:]
    private static var cancelledTaskIDs: Set<UUID> = []

    static func registerStagingURL(_ url: URL, for taskID: UUID?) {
        guard let taskID else { return }
        registryLock.lock()
        var list = activeStagingURLs[taskID] ?? []
        if !list.contains(url) {
            list.append(url)
            activeStagingURLs[taskID] = list
        }
        registryLock.unlock()
    }

    static func unregisterStagingURL(_ url: URL, for taskID: UUID?) {
        guard let taskID else { return }
        registryLock.lock()
        if var list = activeStagingURLs[taskID] {
            list.removeAll { $0 == url }
            if list.isEmpty {
                activeStagingURLs.removeValue(forKey: taskID)
            } else {
                activeStagingURLs[taskID] = list
            }
        }
        registryLock.unlock()
    }

    static func removePathForcefully(_ url: URL) {
        let fm = FileManager.default
        guard ConfigStore.entryExists(atPath: url.path) else { return }
        do {
            try fm.removeItem(at: url)
        } catch {
            // 压缩包内可能包含 0555/0444 只读目录导致首次删除失败，补写权限后二次清理
            _ = Shell.run("/bin/chmod", ["-R", "u+rwx", "--", url.path], timeout: 15)
            try? fm.removeItem(at: url)
        }
    }

    static func cleanupStagingURLs(for taskID: UUID) {
        registryLock.lock()
        let urls = activeStagingURLs.removeValue(forKey: taskID) ?? []
        registryLock.unlock()
        for url in urls {
            removePathForcefully(url)
        }
    }

    static func isCancelled(taskID: UUID?) -> Bool {
        guard let taskID else { return false }
        registryLock.lock()
        let cancelled = cancelledTaskIDs.contains(taskID)
        registryLock.unlock()
        return cancelled
    }

    static func cancel(taskID: UUID) {
        registryLock.lock()
        cancelledTaskIDs.insert(taskID)
        let targets = activeProcesses[taskID] ?? []
        registryLock.unlock()
        terminateProcesses(targets)
    }

    static func clearCancellation(taskID: UUID) {
        registryLock.lock()
        cancelledTaskIDs.remove(taskID)
        registryLock.unlock()
    }

    // 退出前清理全部仍在运行的子进程与临时目录，避免留下孤儿进程和半成品废料
    static func terminateAllActiveProcesses() {
        registryLock.lock()
        let targets = activeProcesses.values.flatMap { $0 }
        for key in activeProcesses.keys {
            cancelledTaskIDs.insert(key)
        }
        for key in activeStagingURLs.keys {
            cancelledTaskIDs.insert(key)
        }
        let stagingToClean = activeStagingURLs.values.flatMap { $0 }
        activeStagingURLs.removeAll()
        registryLock.unlock()
        if !targets.isEmpty {
            for proc in targets where proc.isRunning {
                proc.terminate()
            }
            let deadline = Date().addingTimeInterval(0.25)
            while Date() < deadline {
                if targets.allSatisfy({ !$0.isRunning }) {
                    break
                }
                usleep(20_000)
            }
            for proc in targets where proc.isRunning {
                let pid = proc.processIdentifier
                if pid > 0 {
                    kill(pid, SIGKILL)
                }
            }
        }
        for url in stagingToClean {
            removePathForcefully(url)
        }
    }

    private static func terminateProcesses(_ targets: [Process]) {
        guard !targets.isEmpty else { return }
        for proc in targets where proc.isRunning {
            proc.terminate()
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.3) {
            for proc in targets where proc.isRunning {
                let pid = proc.processIdentifier
                if pid > 0 {
                    kill(pid, SIGKILL)
                }
            }
        }
    }

    private static func registerProcess(_ process: Process, for key: UUID) {
        registryLock.lock()
        activeProcesses[key, default: []].append(process)
        let alreadyCancelled = cancelledTaskIDs.contains(key)
        registryLock.unlock()
        if alreadyCancelled && process.isRunning {
            terminateProcesses([process])
        }
    }

    private static func unregisterProcess(_ process: Process, for key: UUID) {
        registryLock.lock()
        if var list = activeProcesses[key] {
            list.removeAll { $0 === process }
            if list.isEmpty {
                activeProcesses.removeValue(forKey: key)
            } else {
                activeProcesses[key] = list
            }
        }
        registryLock.unlock()
    }

    // 解析 7zz -bsp1 等命令输出块中的最后一个百分比（0...100）
    static func parseLastPercentage(in data: Data) -> Int? {
        let bytes = [UInt8](data)
        var i = bytes.count - 1
        while i >= 0 {
            if bytes[i] == 0x25 { // '%'
                var start = i
                var digits = 0
                while start > 0 && digits < 3 {
                    let b = bytes[start - 1]
                    if b >= 0x30 && b <= 0x39 {
                        start -= 1
                        digits += 1
                    } else {
                        break
                    }
                }
                if digits > 0 {
                    let precededByDigit = start > 0 && bytes[start - 1] >= 0x30 && bytes[start - 1] <= 0x39
                    var probe = start - 1
                    while probe >= 0 && bytes[probe] == 0x20 {
                        probe -= 1
                    }
                    // 跳过 7zz 收尾行里形如 ": 0% :" 的临时文件改名子百分比，避免进度倒退回 0%
                    let precededByColon = probe >= 0 && bytes[probe] == 0x3A
                    if !precededByDigit && !precededByColon {
                        var value = 0
                        for idx in start..<i {
                            value = value * 10 + Int(bytes[idx] - 0x30)
                        }
                        if value >= 0 && value <= 100 {
                            return value
                        }
                    }
                }
            }
            i -= 1
        }
        return nil
    }

    // 用 POSIX read 实时读取管道字节流，避免 FileHandle.read(upToCount:) 攒满 64KB 才回调导致进度卡住
    static func drainPipe(_ handle: FileHandle, maxBytes: Int = maxCapturedBytes, onChunk: ((Data) -> Void)? = nil) -> Data {
        var collected = Data()
        let fd = handle.fileDescriptor
        guard fd >= 0 else { return collected }
        let bufferSize = 16384
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: bufferSize, alignment: 1)
        defer { buffer.deallocate() }
        while true {
            let n = Darwin.read(fd, buffer, bufferSize)
            if n > 0 {
                let chunk = Data(bytes: buffer, count: n)
                onChunk?(chunk)
                if collected.count < maxBytes {
                    let remain = maxBytes - collected.count
                    if chunk.count <= remain {
                        collected.append(chunk)
                    } else {
                        collected.append(chunk.prefix(remain))
                    }
                }
            } else if n == 0 {
                break
            } else if errno == EINTR {
                continue
            } else {
                break
            }
        }
        return collected
    }

    static func run(
        _ executable: String,
        _ arguments: [String],
        workingDirectory: URL? = nil,
        timeout: TimeInterval = 30,
        stdinData: Data? = nil,
        lang: AppLanguage = .system,
        taskID: UUID? = nil,
        onOutputChunk: ((Data) -> Void)? = nil
    ) -> ShellResult {
        if isCancelled(taskID: taskID) {
            return ShellResult(output: "", status: -3, timedOut: false, cancelled: true)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let workingDirectory {
            process.currentDirectoryURL = workingDirectory
        }

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        var inPipe: Pipe?
        if stdinData != nil {
            let p = Pipe()
            process.standardInput = p
            inPipe = p
        } else {
            // 绑定 /dev/null，避免子进程等 stdin 阻塞
            process.standardInput = FileHandle.nullDevice
        }

        let exitSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            exitSemaphore.signal()
        }

        do {
            try process.run()
        } catch {
            try? pipe.fileHandleForReading.close()
            try? pipe.fileHandleForWriting.close()
            if let inPipe {
                try? inPipe.fileHandleForReading.close()
                try? inPipe.fileHandleForWriting.close()
            }
            return ShellResult(output: "SHELL_ERROR(\(executable)): \(error.localizedDescription)", status: -1)
        }

        let registryKey = taskID ?? UUID()
        registerProcess(process, for: registryKey)
        defer { unregisterProcess(process, for: registryKey) }

        // 关闭父进程输出写端并先启动异步读取，避免大 stdin 或大输出互相卡住
        try? pipe.fileHandleForWriting.close()
        let readGroup = DispatchGroup()
        let dataLock = NSLock()
        var collectedData = Data()
        readGroup.enter()
        readQueue.async {
            let chunk = Self.drainPipe(pipe.fileHandleForReading, onChunk: onOutputChunk)
            dataLock.lock()
            collectedData = chunk
            dataLock.unlock()
            readGroup.leave()
        }

        if let data = stdinData, let inPipe {
            try? inPipe.fileHandleForReading.close()
            readQueue.async {
                if !data.isEmpty {
                    try? inPipe.fileHandleForWriting.write(contentsOf: data)
                }
                try? inPipe.fileHandleForWriting.close()
            }
        }

        func snapshotOutput() -> String {
            dataLock.lock()
            let copy = collectedData
            dataLock.unlock()
            return String(decoding: copy, as: UTF8.self)
        }

        let waitResult: DispatchTimeoutResult
        if timeout > 0 {
            waitResult = exitSemaphore.wait(timeout: .now() + timeout)
        } else {
            exitSemaphore.wait()
            waitResult = .success
        }

        if isCancelled(taskID: taskID) {
            if process.isRunning {
                let pid = process.processIdentifier
                process.terminate()
                if exitSemaphore.wait(timeout: .now() + 0.5) == .timedOut && pid > 0 {
                    kill(pid, SIGKILL)
                    _ = exitSemaphore.wait(timeout: .now() + 0.5)
                }
            }
            _ = readGroup.wait(timeout: .now() + 1.0)
            try? pipe.fileHandleForReading.close()
            return ShellResult(output: snapshotOutput(), status: -3, timedOut: false, cancelled: true)
        }

        if waitResult == .timedOut {
            let pid = process.processIdentifier
            process.terminate()
            if exitSemaphore.wait(timeout: .now() + 0.5) == .timedOut && pid > 0 {
                kill(pid, SIGKILL)
                _ = exitSemaphore.wait(timeout: .now() + 0.5)
            }
            if readGroup.wait(timeout: .now() + 1.0) == .timedOut {
                try? pipe.fileHandleForReading.close()
            } else {
                try? pipe.fileHandleForReading.close()
            }
            let partial = snapshotOutput()
            return ShellResult(
                output: partial.isEmpty
                    ? L10n.t("命令执行超时（>\(Int(timeout))s）：\(executable)", "Command timed out (>\(Int(timeout))s): \(executable)", lang: lang)
                    : partial,
                status: -2,
                timedOut: true
            )
        }

        _ = readGroup.wait(timeout: .now() + 2.0)
        try? pipe.fileHandleForReading.close()
        if isCancelled(taskID: taskID) {
            return ShellResult(output: snapshotOutput(), status: -3, timedOut: false, cancelled: true)
        }
        return ShellResult(
            output: snapshotOutput(),
            status: process.terminationStatus,
            timedOut: false
        )
    }

    // 流式执行外部命令，将 stdout 直接写入目标文件（仅异步收集 stderr，避免大文件占内存）
    static func runToFile(
        _ executable: String,
        _ arguments: [String],
        outputFile: URL,
        timeout: TimeInterval = 300,
        lang: AppLanguage = .system,
        taskID: UUID? = nil
    ) -> ShellResult {
        if isCancelled(taskID: taskID) {
            return ShellResult(output: "", status: -3, timedOut: false, cancelled: true)
        }

        let fm = FileManager.default
        guard fm.createFile(atPath: outputFile.path, contents: nil) else {
            return ShellResult(
                output: L10n.t("无法创建输出文件：\(outputFile.lastPathComponent)", "Could not create output file: \(outputFile.lastPathComponent)", lang: lang),
                status: -1
            )
        }
        let outHandle: FileHandle
        do {
            outHandle = try FileHandle(forWritingTo: outputFile)
        } catch {
            try? fm.removeItem(at: outputFile)
            return ShellResult(
                output: L10n.t("无法写入输出文件：\(error.localizedDescription)", "Could not write output file: \(error.localizedDescription)", lang: lang),
                status: -1
            )
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = outHandle
        let errPipe = Pipe()
        process.standardError = errPipe

        let exitSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            exitSemaphore.signal()
        }

        do {
            try process.run()
        } catch {
            try? outHandle.close()
            try? errPipe.fileHandleForReading.close()
            try? errPipe.fileHandleForWriting.close()
            try? fm.removeItem(at: outputFile)
            return ShellResult(output: "SHELL_ERROR(\(executable)): \(error.localizedDescription)", status: -1)
        }

        let registryKey = taskID ?? UUID()
        registerProcess(process, for: registryKey)
        defer { unregisterProcess(process, for: registryKey) }

        // 子进程已继承 fd，立即关闭父进程侧写端
        try? outHandle.close()
        try? errPipe.fileHandleForWriting.close()

        let errLock = NSLock()
        var errData = Data()
        let readGroup = DispatchGroup()
        readGroup.enter()
        readQueue.async {
            let chunk = Self.drainPipe(errPipe.fileHandleForReading)
            errLock.lock()
            errData = chunk
            errLock.unlock()
            readGroup.leave()
        }

        func snapshotError() -> String {
            errLock.lock()
            let copy = errData
            errLock.unlock()
            return String(decoding: copy, as: UTF8.self)
        }

        let waitResult: DispatchTimeoutResult
        if timeout > 0 {
            waitResult = exitSemaphore.wait(timeout: .now() + timeout)
        } else {
            exitSemaphore.wait()
            waitResult = .success
        }

        if isCancelled(taskID: taskID) {
            if process.isRunning {
                let pid = process.processIdentifier
                process.terminate()
                if exitSemaphore.wait(timeout: .now() + 0.5) == .timedOut && pid > 0 {
                    kill(pid, SIGKILL)
                    _ = exitSemaphore.wait(timeout: .now() + 0.5)
                }
            }
            _ = readGroup.wait(timeout: .now() + 1.0)
            try? errPipe.fileHandleForReading.close()
            try? fm.removeItem(at: outputFile)
            return ShellResult(output: snapshotError(), status: -3, timedOut: false, cancelled: true)
        }

        if waitResult == .timedOut {
            let pid = process.processIdentifier
            process.terminate()
            if exitSemaphore.wait(timeout: .now() + 1.5) == .timedOut && pid > 0 {
                kill(pid, SIGKILL)
                _ = exitSemaphore.wait(timeout: .now() + 1.0)
            }
            _ = readGroup.wait(timeout: .now() + 1.0)
            try? errPipe.fileHandleForReading.close()
            try? fm.removeItem(at: outputFile)
            let partial = snapshotError()
            return ShellResult(
                output: partial.isEmpty
                    ? L10n.t("命令执行超时（>\(Int(timeout))s）：\(executable)", "Command timed out (>\(Int(timeout))s): \(executable)", lang: lang)
                    : partial,
                status: -2,
                timedOut: true
            )
        }

        _ = readGroup.wait(timeout: .now() + 2.0)
        try? errPipe.fileHandleForReading.close()
        if isCancelled(taskID: taskID) {
            try? fm.removeItem(at: outputFile)
            return ShellResult(output: snapshotError(), status: -3, timedOut: false, cancelled: true)
        }
        if process.terminationStatus != 0 {
            try? fm.removeItem(at: outputFile)
        }
        return ShellResult(
            output: snapshotError(),
            status: process.terminationStatus,
            timedOut: false
        )
    }
}

// 通过 `on run argv` 传参执行 AppleScript，避免拼接路径字符串带来的转义问题
enum AppleScriptRunner {
    static func run(_ script: String, arguments: [String] = [], timeout: TimeInterval = 15) -> ShellResult {
        var args = ["-e", script]
        if !arguments.isEmpty {
            args.append("--")
            args.append(contentsOf: arguments)
        }
        return Shell.run("/usr/bin/osascript", args, timeout: timeout)
    }
}
