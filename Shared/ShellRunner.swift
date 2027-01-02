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

    private final class StopFlag {
        private let lock = NSLock()
        private var stopped = false

        var isStopped: Bool {
            lock.lock()
            let v = stopped
            lock.unlock()
            return v
        }

        func set() {
            lock.lock()
            stopped = true
            lock.unlock()
        }
    }

    // 用独立锁同步子进程退出状态，避免并发访问非线程安全的 Process.isRunning 以及退出后 PID 复用误杀
    private final class ManagedProcess {
        let process: Process
        private let lock = NSLock()
        private var exited = false

        init(_ process: Process) {
            self.process = process
        }

        var isExited: Bool {
            lock.lock()
            let v = exited
            lock.unlock()
            return v
        }

        func markExited() {
            lock.lock()
            exited = true
            lock.unlock()
        }

        func sendSignalIfRunning(_ signalNumber: Int32) {
            lock.lock()
            defer { lock.unlock() }
            guard !exited else { return }
            let pid = process.processIdentifier
            if pid > 0 {
                kill(pid, signalNumber)
            }
        }
    }

    private static let maxCapturedBytes = 4 * 1024 * 1024
    private static let registryLock = NSLock()
    private static var activeProcesses: [UUID: [ManagedProcess]] = [:]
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
            // 先递归解除 UF_IMMUTABLE（BSD chflags 禁止 -R 与 -h 同用，-R -P 可递归清除且不跟随符号链接），再补写权限清理只读目录
            _ = Shell.run("/usr/bin/chflags", ["-R", "-P", "--", "nouchg", url.path], timeout: 15)
            _ = Shell.run("/bin/chmod", ["-R", "--", "u+rwx", url.path], timeout: 15)
            try? fm.removeItem(at: url)
        }
    }

    // 跨父目录 moveItem 时，UF_IMMUTABLE 会触发 EPERM，且 macOS 对缺少拥有者写权限（如 0555）的目录执行 rename(2) 会触发 EACCES（无法更新 .. 条目）；
    // 移动前按需临时解锁与补上 0o200 写权限，落盘后按「先恢复 mode、再恢复 UF_IMMUTABLE」的顺序还原；失败则在原路径还原后再抛出。
    static func moveItemPreservingPermissionsAndLock(from source: URL, to destination: URL) throws {
        var srcPath = source.path
        while srcPath.count > 1 && srcPath.hasSuffix("/") {
            srcPath.removeLast()
        }
        var dstPath = destination.path
        while dstPath.count > 1 && dstPath.hasSuffix("/") {
            dstPath.removeLast()
        }

        var st = stat()
        let hasStat = (lstat(srcPath, &st) == 0)
        let originalFlags = st.st_flags
        let originalMode = mode_t(st.st_mode & 0o7777)
        let isDir = hasStat && (st.st_mode & S_IFMT) == S_IFDIR
        let wasLocked = hasStat && (originalFlags & UInt32(UF_IMMUTABLE)) != 0
        let needsOwnerWrite = isDir && (originalMode & 0o200) == 0

        var clearedLock = false
        var addedOwnerWrite = false

        if wasLocked {
            if Darwin.lchflags(srcPath, originalFlags & ~UInt32(UF_IMMUTABLE)) == 0 {
                clearedLock = true
            }
        }
        if needsOwnerWrite {
            if Darwin.chmod(srcPath, originalMode | 0o200) == 0 {
                addedOwnerWrite = true
            }
        }

        do {
            try FileManager.default.moveItem(at: source, to: destination)
        } catch {
            if addedOwnerWrite {
                _ = Darwin.chmod(srcPath, originalMode)
            }
            if clearedLock {
                var curSt = stat()
                let baseFlags = (lstat(srcPath, &curSt) == 0) ? curSt.st_flags : originalFlags
                _ = Darwin.lchflags(srcPath, baseFlags | UInt32(UF_IMMUTABLE))
            }
            throw error
        }

        if addedOwnerWrite {
            _ = Darwin.chmod(dstPath, originalMode)
        }
        if clearedLock {
            var dstSt = stat()
            let baseFlags = (lstat(dstPath, &dstSt) == 0) ? dstSt.st_flags : originalFlags
            _ = Darwin.lchflags(dstPath, baseFlags | UInt32(UF_IMMUTABLE))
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
            for proc in targets {
                proc.sendSignalIfRunning(SIGTERM)
            }
            let deadline = Date().addingTimeInterval(0.25)
            while Date() < deadline {
                if targets.allSatisfy({ $0.isExited }) {
                    break
                }
                usleep(20_000)
            }
            for proc in targets {
                proc.sendSignalIfRunning(SIGKILL)
            }
        }
        for url in stagingToClean {
            removePathForcefully(url)
        }
    }

    private static func terminateProcesses(_ targets: [ManagedProcess]) {
        guard !targets.isEmpty else { return }
        for proc in targets {
            proc.sendSignalIfRunning(SIGTERM)
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.3) {
            for proc in targets {
                proc.sendSignalIfRunning(SIGKILL)
            }
        }
    }

    private static func registerProcess(_ managed: ManagedProcess, for key: UUID) {
        registryLock.lock()
        activeProcesses[key, default: []].append(managed)
        let alreadyCancelled = cancelledTaskIDs.contains(key)
        registryLock.unlock()
        if alreadyCancelled {
            terminateProcesses([managed])
        }
    }

    private static func unregisterProcess(_ managed: ManagedProcess, for key: UUID) {
        registryLock.lock()
        if var list = activeProcesses[key] {
            list.removeAll { $0 === managed }
            if list.isEmpty {
                activeProcesses.removeValue(forKey: key)
            } else {
                activeProcesses[key] = list
            }
        }
        registryLock.unlock()
    }

    // 解析 7zz -bsp1 等命令输出块中的最后一个有效进度百分比（0...100）
    // 按 \r / \n / \u{08} 切分进度段，仅读取每段开头连续的前导百分比令牌，
    // 彻底避免文件名中含 %（如 Sale_50%_off.pdf）或 7zz 收尾行 ": 0% :" 导致进度乱跳
    static func parseLastPercentage(in data: Data) -> Int? {
        let bytes = [UInt8](data)
        guard !bytes.isEmpty else { return nil }

        func isSegmentSeparator(_ b: UInt8) -> Bool {
            b == 0x08 || b == 0x0A || b == 0x0D
        }

        func isHorizontalSpace(_ b: UInt8) -> Bool {
            b == 0x20 || b == 0x09
        }

        func is7zActionOrSeparatorByte(_ b: UInt8) -> Bool {
            switch b {
            case 0x2B, 0x2D, 0x2E, 0x3A, 0x3D, // + - . : =
                 0x41, 0x44, 0x4D, 0x52, 0x54, 0x55: // A D M R T U
                return true
            default:
                return false
            }
        }

        func isValidProgressContinuation(from pos: Int, end: Int) -> Bool {
            var p = pos
            while p < end && isHorizontalSpace(bytes[p]) {
                p += 1
            }
            if p >= end { return true }
            let tokenStart = p
            while p < end && !isHorizontalSpace(bytes[p]) {
                p += 1
            }
            let tokenLen = p - tokenStart
            if tokenLen == 1 && is7zActionOrSeparatorByte(bytes[tokenStart]) {
                return true
            }
            // 纯数字文件计数（如 "100% 3  : 0%" / "23% 4 - foo"）或紧跟另一个百分比令牌（如 "12% 34% 56%"）
            var allDigits = true
            for idx in tokenStart..<p {
                if bytes[idx] < 0x30 || bytes[idx] > 0x39 {
                    allDigits = false
                    break
                }
            }
            if allDigits { return true }
            if tokenLen >= 2 && tokenLen <= 4 && bytes[p - 1] == 0x25 {
                var pctDigits = true
                for idx in tokenStart..<(p - 1) {
                    if bytes[idx] < 0x30 || bytes[idx] > 0x39 {
                        pctDigits = false
                        break
                    }
                }
                if pctDigits { return true }
            }
            return false
        }

        func parseLeadingPercentage(in range: Range<Int>) -> Int? {
            var pos = range.lowerBound
            let end = range.upperBound
            var lastValid: Int?
            while pos < end {
                while pos < end && isHorizontalSpace(bytes[pos]) {
                    pos += 1
                }
                guard pos < end else { break }
                let digitStart = pos
                var digits = 0
                while pos < end && digits < 3 && bytes[pos] >= 0x30 && bytes[pos] <= 0x39 {
                    pos += 1
                    digits += 1
                }
                guard digits > 0, pos < end, bytes[pos] == 0x25 else { break }
                let afterPercent = pos + 1
                if afterPercent < end && !isHorizontalSpace(bytes[afterPercent]) {
                    break
                }
                var value = 0
                for idx in digitStart..<pos {
                    value = value * 10 + Int(bytes[idx] - 0x30)
                }
                guard value >= 0 && value <= 100 else { break }
                guard isValidProgressContinuation(from: afterPercent, end: end) else { break }
                lastValid = value
                pos = afterPercent
            }
            return lastValid
        }

        var segEnd = bytes.count
        var i = bytes.count
        while i > 0 {
            i -= 1
            if isSegmentSeparator(bytes[i]) {
                let segStart = i + 1
                if segStart < segEnd, let pct = parseLeadingPercentage(in: segStart..<segEnd) {
                    return pct
                }
                segEnd = i
            }
        }
        if 0 < segEnd {
            return parseLeadingPercentage(in: 0..<segEnd)
        }
        return nil
    }

    // 用 POSIX poll + read 实时读取管道字节流并由读线程唯一负责关闭 fd，彻底避免跨线程 close-while-read 引发的 FD 复用竞态
    static func drainPipe(
        _ handle: FileHandle,
        maxBytes: Int = maxCapturedBytes,
        shouldStop: (() -> Bool)? = nil,
        closeOnExit: Bool = false,
        onChunk: ((Data) -> Void)? = nil
    ) -> Data {
        defer {
            if closeOnExit {
                try? handle.close()
            }
        }
        var collected = Data()
        let fd = handle.fileDescriptor
        guard fd >= 0 else { return collected }
        let bufferSize = 16384
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: bufferSize, alignment: 1)
        defer { buffer.deallocate() }
        while true {
            if let shouldStop {
                if shouldStop() { break }
                var pfd = pollfd(fd: fd, events: Int16(POLLIN | POLLHUP), revents: 0)
                let ready = Darwin.poll(&pfd, 1, 150)
                if ready == 0 { continue }
                if ready < 0 {
                    if errno == EINTR { continue }
                    break
                }
                if (pfd.revents & Int16(POLLNVAL | POLLERR)) != 0 {
                    break
                }
            }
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

        let managed = ManagedProcess(process)
        let exitSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            managed.markExited()
            exitSemaphore.signal()
        }

        do {
            try process.run()
        } catch {
            managed.markExited()
            try? pipe.fileHandleForReading.close()
            try? pipe.fileHandleForWriting.close()
            if let inPipe {
                try? inPipe.fileHandleForReading.close()
                try? inPipe.fileHandleForWriting.close()
            }
            return ShellResult(output: "SHELL_ERROR(\(executable)): \(error.localizedDescription)", status: -1)
        }

        let registryKey = taskID ?? UUID()
        registerProcess(managed, for: registryKey)
        defer { unregisterProcess(managed, for: registryKey) }

        // 关闭父进程输出写端并先启动异步读取（读端 fd 唯一由读线程持有并关闭）
        try? pipe.fileHandleForWriting.close()
        let readGroup = DispatchGroup()
        let stopReading = StopFlag()
        let dataLock = NSLock()
        var collectedData = Data()
        let readHandle = pipe.fileHandleForReading
        readGroup.enter()
        readQueue.async {
            let chunk = Self.drainPipe(
                readHandle,
                shouldStop: { stopReading.isStopped },
                closeOnExit: true,
                onChunk: onOutputChunk
            )
            dataLock.lock()
            collectedData = chunk
            dataLock.unlock()
            readGroup.leave()
        }

        if let data = stdinData, let inPipe {
            try? inPipe.fileHandleForReading.close()
            let writeFD = inPipe.fileHandleForWriting.fileDescriptor
            if writeFD >= 0 {
                _ = fcntl(writeFD, F_SETNOSIGPIPE, 1)
            }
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

        func finishReading(graceSeconds: TimeInterval) {
            if readGroup.wait(timeout: .now() + graceSeconds) == .timedOut {
                stopReading.set()
                _ = readGroup.wait(timeout: .now() + 0.6)
            }
        }

        let waitResult: DispatchTimeoutResult
        if timeout > 0 {
            waitResult = exitSemaphore.wait(timeout: .now() + timeout)
        } else {
            exitSemaphore.wait()
            waitResult = .success
        }

        if isCancelled(taskID: taskID) {
            if !managed.isExited {
                managed.sendSignalIfRunning(SIGTERM)
                if exitSemaphore.wait(timeout: .now() + 0.5) == .timedOut {
                    managed.sendSignalIfRunning(SIGKILL)
                    _ = exitSemaphore.wait(timeout: .now() + 0.5)
                }
            }
            finishReading(graceSeconds: 0.5)
            return ShellResult(output: snapshotOutput(), status: -3, timedOut: false, cancelled: true)
        }

        if waitResult == .timedOut {
            managed.sendSignalIfRunning(SIGTERM)
            if exitSemaphore.wait(timeout: .now() + 0.5) == .timedOut {
                managed.sendSignalIfRunning(SIGKILL)
                _ = exitSemaphore.wait(timeout: .now() + 0.5)
            }
            finishReading(graceSeconds: 0.5)
            let partial = snapshotOutput()
            return ShellResult(
                output: partial.isEmpty
                    ? L10n.t("命令执行超时（>\(Int(timeout))s）：\(executable)", "Command timed out (>\(Int(timeout))s): \(executable)", lang: lang)
                    : partial,
                status: -2,
                timedOut: true
            )
        }

        finishReading(graceSeconds: 2.0)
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

        let managed = ManagedProcess(process)
        let exitSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            managed.markExited()
            exitSemaphore.signal()
        }

        do {
            try process.run()
        } catch {
            managed.markExited()
            try? outHandle.close()
            try? errPipe.fileHandleForReading.close()
            try? errPipe.fileHandleForWriting.close()
            try? fm.removeItem(at: outputFile)
            return ShellResult(output: "SHELL_ERROR(\(executable)): \(error.localizedDescription)", status: -1)
        }

        let registryKey = taskID ?? UUID()
        registerProcess(managed, for: registryKey)
        defer { unregisterProcess(managed, for: registryKey) }

        // 子进程已继承 fd，立即关闭父进程侧写端（stderr 读端唯一由读线程持有并关闭）
        try? outHandle.close()
        try? errPipe.fileHandleForWriting.close()

        let errLock = NSLock()
        var errData = Data()
        let readGroup = DispatchGroup()
        let stopReading = StopFlag()
        let errReadHandle = errPipe.fileHandleForReading
        readGroup.enter()
        readQueue.async {
            let chunk = Self.drainPipe(
                errReadHandle,
                shouldStop: { stopReading.isStopped },
                closeOnExit: true
            )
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

        func finishReading(graceSeconds: TimeInterval) {
            if readGroup.wait(timeout: .now() + graceSeconds) == .timedOut {
                stopReading.set()
                _ = readGroup.wait(timeout: .now() + 0.6)
            }
        }

        let waitResult: DispatchTimeoutResult
        if timeout > 0 {
            waitResult = exitSemaphore.wait(timeout: .now() + timeout)
        } else {
            exitSemaphore.wait()
            waitResult = .success
        }

        if isCancelled(taskID: taskID) {
            if !managed.isExited {
                managed.sendSignalIfRunning(SIGTERM)
                if exitSemaphore.wait(timeout: .now() + 0.5) == .timedOut {
                    managed.sendSignalIfRunning(SIGKILL)
                    _ = exitSemaphore.wait(timeout: .now() + 0.5)
                }
            }
            finishReading(graceSeconds: 0.5)
            try? fm.removeItem(at: outputFile)
            return ShellResult(output: snapshotError(), status: -3, timedOut: false, cancelled: true)
        }

        if waitResult == .timedOut {
            managed.sendSignalIfRunning(SIGTERM)
            if exitSemaphore.wait(timeout: .now() + 1.5) == .timedOut {
                managed.sendSignalIfRunning(SIGKILL)
                _ = exitSemaphore.wait(timeout: .now() + 1.0)
            }
            finishReading(graceSeconds: 0.5)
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

        finishReading(graceSeconds: 2.0)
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
