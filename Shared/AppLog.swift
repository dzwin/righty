import Darwin
import Foundation

// 跨进程共用日志，写到 ~/Library/Application Support/Righty/log.txt
enum AppLog {
    private static let maxBytes: Int64 = 512 * 1024
    private static let lock = NSLock()
    private static let asyncQueue = DispatchQueue(label: "com.dzwin.righty.applog", qos: .utility)
    private static let formatter = ISO8601DateFormatter()
    private static var disabled = false

    static func disableAndDrain() {
        lock.lock()
        disabled = true
        lock.unlock()
        asyncQueue.sync {}
    }

    static func summarize(paths: [String], maxVisible: Int = 5) -> String {
        guard !paths.isEmpty else { return "[]" }
        if paths.count <= maxVisible {
            return "[\(paths.joined(separator: ", "))]"
        }
        let head = paths.prefix(maxVisible).joined(separator: ", ")
        return "[\(head), …共 \(paths.count) 项]"
    }

    static func writeAsync(_ text: String) {
        lock.lock()
        let isDisabled = disabled
        lock.unlock()
        guard !isDisabled else { return }
        asyncQueue.async {
            write(text)
        }
    }

    static func write(_ text: String) {
        lock.lock()
        defer { lock.unlock() }
        guard !disabled else { return }

        let dirURL = ConfigStore.directoryURL
        let logURL = dirURL.appendingPathComponent("log.txt")
        let backupURL = dirURL.appendingPathComponent("log.txt.1")
        let lockURL = dirURL.appendingPathComponent("log.lock")

        let tag: String
        #if DEBUG
        tag = "debug"
        #else
        tag = "release"
        #endif
        let line = "[\(formatter.string(from: Date()))][\(tag)] \(text)\n"

        do {
            try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            let lockFD = open(lockURL.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
            if lockFD >= 0 {
                while flock(lockFD, LOCK_EX) < 0 && errno == EINTR {}
            }
            defer {
                if lockFD >= 0 {
                    _ = flock(lockFD, LOCK_UN)
                    close(lockFD)
                }
            }

            if FileManager.default.fileExists(atPath: logURL.path) {
                let size = (try? FileManager.default.attributesOfItem(atPath: logURL.path)[.size] as? NSNumber)?.int64Value ?? 0
                if size > maxBytes {
                    try? FileManager.default.removeItem(at: backupURL)
                    try? FileManager.default.moveItem(at: logURL, to: backupURL)
                }
            }

            let fd = open(logURL.path, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0o644)
            guard fd >= 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
            defer { close(fd) }

            let data = Data(line.utf8)
            data.withUnsafeBytes { rawBuffer in
                guard var ptr = rawBuffer.baseAddress else { return }
                var remaining = rawBuffer.count
                while remaining > 0 {
                    let written = Darwin.write(fd, ptr, remaining)
                    if written < 0 {
                        if errno == EINTR { continue }
                        break
                    }
                    if written == 0 { break }
                    ptr = ptr.advanced(by: written)
                    remaining -= written
                }
            }
        } catch {
            NSLog("Righty: 写日志失败: \(error)")
        }
    }
}
