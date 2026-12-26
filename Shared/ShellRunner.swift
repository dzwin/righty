import Darwin
import Foundation

struct ShellResult: Equatable {
    let output: String
    let status: Int32
    let timedOut: Bool

    init(output: String, status: Int32, timedOut: Bool = false) {
        self.output = output
        self.status = status
        self.timedOut = timedOut
    }
}

// 带超时和异步管道读取的外部命令封装
enum Shell {
    private static let readQueue = DispatchQueue(
        label: "com.dzwin.righty.shell.reader",
        qos: .userInitiated,
        attributes: .concurrent
    )

    private static let maxCapturedBytes = 4 * 1024 * 1024

    // 分块读完管道至 EOF，超出上限后继续排空防止子进程写满缓冲区卡住，且不触发 ObjC NSException
    static func drainPipe(_ handle: FileHandle, maxBytes: Int = maxCapturedBytes) -> Data {
        var collected = Data()
        while true {
            guard let chunk = try? handle.read(upToCount: 65536), !chunk.isEmpty else {
                break
            }
            if collected.count < maxBytes {
                let remain = maxBytes - collected.count
                if chunk.count <= remain {
                    collected.append(chunk)
                } else {
                    collected.append(chunk.prefix(remain))
                }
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
        lang: AppLanguage = .system
    ) -> ShellResult {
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

        // 关闭父进程输出写端并先启动异步读取，避免大 stdin 或大输出互相卡住
        try? pipe.fileHandleForWriting.close()
        let readGroup = DispatchGroup()
        let dataLock = NSLock()
        var collectedData = Data()
        readGroup.enter()
        readQueue.async {
            let chunk = Self.drainPipe(pipe.fileHandleForReading)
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
        lang: AppLanguage = .system
    ) -> ShellResult {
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
