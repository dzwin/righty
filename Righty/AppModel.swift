import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class AppModel: ObservableObject {
    @Published var config: RightyConfig {
        didSet { ConfigStore.save(config) }
    }
    @Published var extensionState: String = "检测中…"
    @Published var lastMessage: String = ""

    let extensionBundleID = "com.dzwin.righty.finder"
    private let savePanelDelegate = SavePanelDelegate()
    private var observers: [NSObjectProtocol] = []
    private var commandTimer: Timer?

    init() {
        let loaded = ConfigStore.load()
        config = loaded
        // 把迁移后的类型列表写回去
        ConfigStore.save(loaded)
        refreshExtensionState()
        autoEnableIfNeeded()
        observeEvents()
        processPendingCommands()
    }

    deinit {
        commandTimer?.invalidate()
        observers.forEach { DistributedNotificationCenter.default().removeObserver($0) }
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // 第一次启动时自动启用一次扩展
    private func autoEnableIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: "didAutoEnableExtension") else { return }
        UserDefaults.standard.set(true, forKey: "didAutoEnableExtension")
        enableExtension()
    }

    var extensionBundlePath: String {
        Bundle.main.bundleURL
            .appendingPathComponent("Contents/PlugIns/RightyExt.appex").path
    }

    // MARK: - 事件监听

    private func observeEvents() {
        // 扩展入队后发的通知
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: .rightyCommand,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.processPendingCommands()
        })
        // 扩展那边改了 config.json，重新读一下，不然这边保存时会把改动盖掉
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: .rightyConfigChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reloadConfigFromDisk()
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reloadConfigFromDisk()
        })
        // 通知万一丢了，靠轮询兜底
        commandTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.processPendingCommands()
        }
    }

    private func reloadConfigFromDisk() {
        let loaded = ConfigStore.load()
        if loaded != config {
            config = loaded
        }
    }

    // MARK: - 执行右键动作

    private func processPendingCommands() {
        let commands = ConfigStore.drainCommands()
        guard !commands.isEmpty else { return }
        let autoOpen = config.autoOpenCreatedFile
        DispatchQueue.global().async {
            for command in commands {
                self.execute(command, autoOpenCreatedFile: autoOpen)
            }
        }
    }

    private func execute(_ command: PendingCommand, autoOpenCreatedFile: Bool) {
        switch command.action {
        case .setHiddenFiles:
            let visible = command.visible ?? false
            _ = Shell.run("/usr/bin/defaults", [
                "write", "com.apple.finder", "AppleShowAllFiles", "-bool", visible ? "true" : "false",
            ])
            _ = Shell.run("/usr/bin/killall", ["Finder"])
            AppLog.write("隐藏文件: visible=\(visible)")

        case .openTerminal:
            guard let directory = resolveWorkDirectory(command) else {
                AppLog.write("进入终端失败: 无法确定目录 selected=\(command.selectedPaths ?? []) targeted=\(command.targetedPath ?? "nil")")
                return
            }
            let result = Shell.run("/usr/bin/open", ["-a", "Terminal", directory.path])
            AppLog.write("进入终端: path=\(directory.path) status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")

        case .openDirectory:
            guard let path = command.path, !path.isEmpty else { return }
            let result = Shell.run("/usr/bin/open", [path])
            AppLog.write("打开目录: path=\(path) status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")

        case .createFile:
            guard let directory = resolveWorkDirectory(command) else {
                AppLog.write("新建文件失败: 无法确定目录 selected=\(command.selectedPaths ?? []) targeted=\(command.targetedPath ?? "nil")")
                return
            }
            guard let ext = command.ext else {
                AppLog.write("新建文件失败: 缺少后缀")
                return
            }
            createFile(in: directory, ext: ext, templatePath: command.templatePath, autoOpen: autoOpenCreatedFile)

        case .createFileViaPanel:
            guard let directory = resolveWorkDirectory(command) else {
                AppLog.write("新建文件失败: 无法确定目录 selected=\(command.selectedPaths ?? []) targeted=\(command.targetedPath ?? "nil")")
                return
            }
            DispatchQueue.main.async {
                self.createFileViaPanel(in: directory, autoOpen: autoOpenCreatedFile)
            }

        case .copyPath:
            copyPath(command)

        case .addCommonDirectory:
            addCommonDirectory(command)
        }
    }

    // 选中文件夹就用它本身，选中文件就用所在目录；空白处右键先看 targetedURL，拿不到再问 Finder
    private func resolveWorkDirectory(_ command: PendingCommand) -> URL? {
        let fileManager = FileManager.default

        func asDirectory(_ path: String?) -> URL? {
            guard let path = path, !path.isEmpty else { return nil }
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory) else { return nil }
            let url = URL(fileURLWithPath: path)
            return isDirectory.boolValue ? url : url.deletingLastPathComponent()
        }

        let isContainer = command.isContainer ?? false
        if !isContainer {
            for path in command.selectedPaths ?? [] {
                if let directory = asDirectory(path) { return directory }
            }
        }
        if let directory = asDirectory(command.targetedPath) { return directory }
        if isContainer {
            for path in command.selectedPaths ?? [] {
                if let directory = asDirectory(path) { return directory }
            }
        }
        if let path = finderInsertionLocation(), let directory = asDirectory(path) {
            return directory
        }
        return nil
    }

    // 空白处右键 targetedURL 经常是 nil，用 AppleScript 取 Finder 当前窗口的目录
    private func finderInsertionLocation() -> String? {
        let result = Shell.run("/usr/bin/osascript", [
            "-e", "tell application \"Finder\" to get POSIX path of (insertion location as alias)",
        ])
        guard result.status == 0 else {
            AppLog.write("查询访达当前目录失败: status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            return nil
        }
        let path = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : path
    }

    private func createFile(in directory: URL, ext: String, templatePath: String?, autoOpen: Bool) {
        let fileManager = FileManager.default
        let suffix = ext.isEmpty ? "" : ".\(ext)"
        var name = "未命名\(suffix)"
        var counter = 2
        while fileManager.fileExists(atPath: directory.appendingPathComponent(name).path) {
            name = "未命名 \(counter)\(suffix)"
            counter += 1
        }
        let destination = directory.appendingPathComponent(name)

        do {
            if let templateURL = resolveTemplateURL(templatePath), fileManager.fileExists(atPath: templateURL.path) {
                try fileManager.copyItem(at: templateURL, to: destination)
            } else if !fileManager.createFile(atPath: destination.path, contents: Data(), attributes: nil) {
                AppLog.write("新建文件失败: 无法创建 \(destination.path)")
                return
            }
            AppLog.write("新建文件: \(destination.path)")
            if autoOpen {
                _ = Shell.run("/usr/bin/open", [destination.path])
            }
        } catch {
            AppLog.write("新建文件失败: \(destination.path) \(error.localizedDescription)")
        }
    }

    // 弹出系统存储面板，在当前目录新建文件
    private func createFileViaPanel(in directory: URL, autoOpen: Bool) {
        let panel = NSSavePanel()
        panel.title = "新建文件"
        panel.prompt = "存储"
        panel.directoryURL = directory
        panel.nameFieldStringValue = "未命名"
        panel.canCreateDirectories = true
        panel.delegate = savePanelDelegate
        if #available(macOS 15.0, *) {
            panel.showsContentTypes = true
        }

        var contentTypes: [UTType] = []
        var seen = Set<String>()
        for type in config.newFileTypes where type.enabled {
            let ext = type.ext.trimmingCharacters(in: .whitespaces)
            guard !ext.isEmpty, let ut = UTType(filenameExtension: ext), !seen.contains(ut.identifier) else { continue }
            seen.insert(ut.identifier)
            contentTypes.append(ut)
        }
        panel.allowedContentTypes = contentTypes.isEmpty ? [.plainText] : contentTypes

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else {
            AppLog.write("窗口新建文件: 取消")
            return
        }

        let matched = config.newFileTypes.first {
            $0.ext.caseInsensitiveCompare(url.pathExtension) == .orderedSame
        }
        let fileManager = FileManager.default
        do {
            if fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
            if let templateURL = resolveTemplateURL(matched?.templatePath), fileManager.fileExists(atPath: templateURL.path) {
                try fileManager.copyItem(at: templateURL, to: url)
            } else if !fileManager.createFile(atPath: url.path, contents: Data(), attributes: nil) {
                AppLog.write("新建文件失败: 无法创建 \(url.path)")
                return
            }
            AppLog.write("新建文件(窗口): \(url.path)")
            if autoOpen {
                _ = Shell.run("/usr/bin/open", [url.path])
            }
        } catch {
            AppLog.write("新建文件失败: \(url.path) \(error.localizedDescription)")
        }
    }

    // builtin:xxx 指向 App 包里自带的模板，其他按普通路径处理
    private func resolveTemplateURL(_ templatePath: String?) -> URL? {
        guard let raw = templatePath, !raw.isEmpty else { return nil }
        if raw.hasPrefix("builtin:") {
            let name = String(raw.dropFirst("builtin:".count))
            return Bundle.main.resourceURL?.appendingPathComponent(name)
        }
        return URL(fileURLWithPath: raw)
    }

    private func copyPath(_ command: PendingCommand) {
        var paths = (command.selectedPaths ?? []).filter { !$0.isEmpty }
        if paths.isEmpty, let directory = resolveWorkDirectory(command) {
            paths = [directory.path]
        }
        guard !paths.isEmpty else {
            AppLog.write("拷贝路径失败: 无目标")
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(paths.joined(separator: "\n"), forType: .string)
        AppLog.write("拷贝路径: \(paths.joined(separator: " | "))")
    }

    private func addCommonDirectory(_ command: PendingCommand) {
        guard let directory = resolveWorkDirectory(command) else {
            AppLog.write("添加到常用目录失败: 无法确定目录")
            return
        }
        let path = directory.path
        let name = directory.lastPathComponent
        DispatchQueue.main.async {
            if self.config.commonDirs.contains(where: { $0.path == path }) {
                AppLog.write("添加到常用目录: 已存在 \(path)")
                NSSound.beep()
                return
            }
            self.config.commonDirs.append(CommonDir(name: name.isEmpty ? path : name, path: path))
            AppLog.write("添加到常用目录: \(path)")
        }
    }

    // MARK: - 扩展状态与管理

    func refreshExtensionState() {
        let bundleID = extensionBundleID
        DispatchQueue.global().async {
            let running = Shell.run("/usr/bin/pgrep", ["-x", "FinderExt"])
                .output.trimmingCharacters(in: .whitespacesAndNewlines)
            let listed = Shell.run("/usr/bin/pluginkit", ["-m", "-i", bundleID])
                .output.trimmingCharacters(in: .whitespacesAndNewlines)
            let enabled = listed.split(separator: "\n").contains { $0.hasPrefix("+") }
            let state: String
            if enabled {
                state = "已启用"
            } else if !running.isEmpty {
                state = "运行中"
            } else {
                state = "未启用"
            }
            DispatchQueue.main.async { self.extensionState = state }
        }
    }

    func enableExtension() {
        let appex = extensionBundlePath
        let bundleID = extensionBundleID
        DispatchQueue.global().async {
            _ = Shell.run("/usr/bin/pluginkit", ["-a", appex])
            let use = Shell.run("/usr/bin/pluginkit", ["-e", "use", "-i", bundleID])
            let listed = Shell.run("/usr/bin/pluginkit", ["-m", "-i", bundleID])
            let enabled = listed.output.split(separator: "\n").contains { $0.hasPrefix("+") }
            AppLog.write("启用扩展: status=\(use.status) listed=\(listed.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            if enabled {
                // 重启 Finder 让扩展马上加载
                _ = Shell.run("/usr/bin/killall", ["Finder"])
            }
            DispatchQueue.main.async {
                let output = use.output.trimmingCharacters(in: .whitespacesAndNewlines)
                self.lastMessage = output.isEmpty ? "已请求启用扩展。" : output
                self.refreshExtensionState()
            }
        }
    }

    func disableExtension() {
        let bundleID = extensionBundleID
        DispatchQueue.global().async {
            let result = Shell.run("/usr/bin/pluginkit", ["-e", "ignore", "-i", bundleID])
            DispatchQueue.main.async {
                self.lastMessage = result.output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? "已发送停用请求。"
                    : result.output
                self.refreshExtensionState()
            }
        }
    }

    func restartFinder() {
        DispatchQueue.global().async {
            _ = Shell.run("/usr/bin/killall", ["Finder"])
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.refreshExtensionState() }
        }
    }

    func openSystemExtensionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - 常用目录

    func addCommonDirectoriesViaPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "添加"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls where !config.commonDirs.contains(where: { $0.path == url.path }) {
            config.commonDirs.append(CommonDir(name: url.lastPathComponent, path: url.path))
        }
    }

    func removeCommonDir(id: UUID) {
        config.commonDirs.removeAll { $0.id == id }
    }

    // MARK: - 新建文件类型

    func addFileType() {
        config.newFileTypes.append(NewFileType(name: "自定义 (.new)", ext: "new"))
    }

    func removeFileType(id: UUID) {
        config.newFileTypes.removeAll { $0.id == id }
    }

    func pickTemplate(for id: UUID) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "选择模板"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let index = config.newFileTypes.firstIndex(where: { $0.id == id }) {
            config.newFileTypes[index].templatePath = url.path
        }
    }

    func clearTemplate(for id: UUID) {
        if let index = config.newFileTypes.firstIndex(where: { $0.id == id }) {
            config.newFileTypes[index].templatePath = nil
        }
    }

    func resetDefaults() {
        config = .default
    }
}

// 格式下拉里直接显示后缀名
final class SavePanelDelegate: NSObject, NSOpenSavePanelDelegate {
    func panel(_ sender: Any, displayNameFor type: UTType) -> String? {
        type.preferredFilenameExtension
    }
}

struct ShellResult {
    let output: String
    let status: Int32
}

enum Shell {
    // 同步跑一个命令，stderr 一起收回来
    static func run(_ executable: String, _ arguments: [String]) -> ShellResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return ShellResult(output: "SHELL_ERROR(\(executable)): \(error.localizedDescription)", status: -1)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return ShellResult(output: String(data: data, encoding: .utf8) ?? "", status: process.terminationStatus)
    }
}
