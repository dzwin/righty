import AppKit
import Foundation

struct CutClipboardState: Codable, Equatable {
    var paths: [String]
    var pasteboardChangeCount: Int
    var hiddenByCut: Bool
    var hiddenPaths: [String]? = nil
    var createdAt: TimeInterval = Date().timeIntervalSince1970

    var effectiveHiddenPaths: [String] {
        hiddenPaths ?? (hiddenByCut ? paths : [])
    }

    init(
        paths: [String],
        pasteboardChangeCount: Int,
        hiddenByCut: Bool,
        hiddenPaths: [String]? = nil,
        createdAt: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.paths = paths
        self.pasteboardChangeCount = pasteboardChangeCount
        self.hiddenByCut = hiddenByCut
        self.hiddenPaths = hiddenPaths
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case paths, pasteboardChangeCount, hiddenByCut, hiddenPaths, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        paths = try c.decode([String].self, forKey: .paths)
        pasteboardChangeCount = try c.decode(Int.self, forKey: .pasteboardChangeCount)
        hiddenByCut = try c.decodeIfPresent(Bool.self, forKey: .hiddenByCut) ?? false
        hiddenPaths = try c.decodeIfPresent([String].self, forKey: .hiddenPaths)
        createdAt = try c.decodeIfPresent(TimeInterval.self, forKey: .createdAt) ?? Date().timeIntervalSince1970
    }
}

// 跨进程共享的剪切板状态（主程序写入、访达扩展读取以决定是否展示「粘贴」）
enum CutClipboardStore {
    private static let lock = NSLock()

    static var stateFileURL: URL {
        ConfigStore.directoryURL.appendingPathComponent("cut_state.json")
    }

    static func save(paths: [String], pasteboardChangeCount: Int, hiddenByCut: Bool, hiddenPaths: [String]? = nil) {
        lock.lock()
        defer { lock.unlock() }
        let state = CutClipboardState(
            paths: paths,
            pasteboardChangeCount: pasteboardChangeCount,
            hiddenByCut: hiddenByCut,
            hiddenPaths: hiddenPaths
        )
        do {
            try FileManager.default.createDirectory(at: ConfigStore.directoryURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(state)
            try data.write(to: stateFileURL, options: .atomic)
        } catch {
            NSLog("Righty: 保存剪切状态失败: \(error)")
        }
    }

    static func load() -> CutClipboardState? {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: stateFileURL),
              let state = try? JSONDecoder().decode(CutClipboardState.self, from: data) else {
            return nil
        }
        return state
    }

    static func clear() {
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: stateFileURL)
    }

    // 仅当磁盘上的剪切状态仍属于指定 changeCount 时才清空，避免异步清理误删新一次剪切
    static func clearIfMatching(pasteboardChangeCount expectedChangeCount: Int) {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: stateFileURL),
              let state = try? JSONDecoder().decode(CutClipboardState.self, from: data),
              state.pasteboardChangeCount == expectedChangeCount else {
            return
        }
        try? FileManager.default.removeItem(at: stateFileURL)
    }

    // 仅当磁盘上的剪切状态仍属于指定 changeCount 时才原子更新，避免后台粘贴失败覆盖用户新发起的剪切
    @discardableResult
    static func updateIfMatching(
        pasteboardChangeCount expectedChangeCount: Int,
        paths: [String],
        hiddenByCut: Bool,
        hiddenPaths: [String]? = nil
    ) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: stateFileURL),
              let current = try? JSONDecoder().decode(CutClipboardState.self, from: data),
              current.pasteboardChangeCount == expectedChangeCount else {
            return false
        }
        if paths.isEmpty {
            try? FileManager.default.removeItem(at: stateFileURL)
            return true
        }
        let updated = CutClipboardState(
            paths: paths,
            pasteboardChangeCount: expectedChangeCount,
            hiddenByCut: hiddenByCut,
            hiddenPaths: hiddenPaths
        )
        do {
            try FileManager.default.createDirectory(at: ConfigStore.directoryURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let encoded = try encoder.encode(updated)
            try encoded.write(to: stateFileURL, options: .atomic)
            return true
        } catch {
            NSLog("Righty: 更新剪切状态失败: \(error)")
            return false
        }
    }

    // 剪贴板还没被覆盖、且源文件仍在时返回当前剪切状态
    static func activeState(currentPasteboardChangeCount: Int? = nil) -> CutClipboardState? {
        guard access(stateFileURL.path, F_OK) == 0 else { return nil }
        guard var state = load() else { return nil }
        let changeCount = currentPasteboardChangeCount ?? NSPasteboard.general.changeCount
        guard state.pasteboardChangeCount == changeCount else {
            // 未隐藏原文件的过期状态顺手清理，避免后续每次右键重复读取解码
            if !state.hiddenByCut {
                clearIfMatching(pasteboardChangeCount: state.pasteboardChangeCount)
            }
            return nil
        }
        state.paths = state.paths.filter { ConfigStore.entryExists(atPath: $0) }
        if state.paths.isEmpty {
            clearIfMatching(pasteboardChangeCount: state.pasteboardChangeCount)
            return nil
        }
        return state
    }

    // 返回当前因剪切被隐藏的路径，退出 App 前用来恢复可见
    static func allHiddenCutPaths() -> [String] {
        guard access(stateFileURL.path, F_OK) == 0 else { return [] }
        guard let state = load() else { return [] }
        return state.effectiveHiddenPaths.filter { ConfigStore.entryExists(atPath: $0) }
    }

    // 返回已失效剪切状态对应的原 changeCount 与待恢复的隐藏路径
    static func abandonedHiddenState(
        currentPasteboardChangeCount: Int? = nil
    ) -> (stateChangeCount: Int, paths: [String])? {
        guard access(stateFileURL.path, F_OK) == 0 else { return nil }
        guard let state = load() else { return nil }
        let changeCount = currentPasteboardChangeCount ?? NSPasteboard.general.changeCount
        guard state.pasteboardChangeCount != changeCount else {
            return nil
        }
        let candidates = state.effectiveHiddenPaths
        if candidates.isEmpty {
            clearIfMatching(pasteboardChangeCount: state.pasteboardChangeCount)
            return nil
        }
        let existing = candidates.filter { ConfigStore.entryExists(atPath: $0) }
        if existing.isEmpty {
            clearIfMatching(pasteboardChangeCount: state.pasteboardChangeCount)
            return nil
        }
        return (state.pasteboardChangeCount, existing)
    }

    // 剪贴板被别的内容覆盖后，把之前剪切时隐藏的文件找出来恢复可见
    static func reclaimAbandonedHiddenPaths(
        currentPasteboardChangeCount: Int? = nil,
        clearStateImmediately: Bool = true
    ) -> [String] {
        guard let abandoned = abandonedHiddenState(currentPasteboardChangeCount: currentPasteboardChangeCount) else {
            return []
        }
        if clearStateImmediately {
            clearIfMatching(pasteboardChangeCount: abandoned.stateChangeCount)
        }
        return abandoned.paths
    }
}
