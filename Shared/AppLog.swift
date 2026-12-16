import Foundation

// 主程序和扩展共用的日志，写到配置目录下的 log.txt
enum AppLog {
    private static let maxBytes = 512 * 1024

    static func write(_ text: String) {
        let url = ConfigStore.directoryURL.appendingPathComponent("log.txt")
        let formatter = ISO8601DateFormatter()
        let tag: String
        #if DEBUG
        tag = "debug"
        #else
        tag = "release"
        #endif
        let line = "[\(formatter.string(from: Date()))][\(tag)] \(text)\n"
        do {
            try FileManager.default.createDirectory(at: ConfigStore.directoryURL, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: url.path) {
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
                if size > maxBytes {
                    try? FileManager.default.removeItem(at: url)
                }
            }
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                try handle.seekToEnd()
                handle.write(Data(line.utf8))
                try handle.close()
            } else {
                try Data(line.utf8).write(to: url)
            }
        } catch {
            NSLog("Righty: 写日志失败: \(error)")
        }
    }
}
