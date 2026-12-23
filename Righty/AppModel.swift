import AppKit
import CoreGraphics
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

// 主程序状态和命令调度，具体功能实现在 Righty/Services/ 下

final class AppModel: ObservableObject {
    @Published var config: RightyConfig {
        didSet {
            guard !isReloadingConfig, config != oldValue else { return }
            let notifyFinder = oldValue.diskScope != config.diskScope || oldValue.blacklistedDirs != config.blacklistedDirs
            scheduleConfigSave(config, notifyFinder: notifyFinder)
            if oldValue.cloudMenu != config.cloudMenu {
                refreshCloudMenuMonitor(promptIfNeeded: config.cloudMenu.isAnyEnabled)
            }
        }
    }
    @Published var extensionState: String = "已启用"
    @Published var isExtensionBusy: Bool = false
    @Published var lastMessage: String = ""
    @Published var launchAtLogin: Bool = false
    @Published var accessibilityGranted: Bool = CloudMenuMonitor.isAccessibilityGranted
    // 刷新外部工具、已装 App 和文件夹缓存的触发计数
    @Published var assetRefreshToken: Int = 0

    private var cloudMenuMonitor: CloudMenuMonitor?
    private var commandWatcher: CommandWatcher?
    private var cutPasteboardMonitorTimer: Timer?

    // 扩展的启用状态由 App 自己记住。macOS 15 上 pluginkit -m 会被系统拒绝，
    // 扩展进程又由访达按需加载，靠 pgrep 猜会出现停用后仍显示“运行中”的情况。
    private let extensionEnabledKey = "extensionEnabled"

    var extensionEnabled: Bool {
        extensionState == "已启用"
    }

    let extensionBundleID = ConfigStore.extensionBundleID
    let savePanelDelegate = SavePanelDelegate()
    let commandQueue = DispatchQueue(label: "com.dzwin.righty.commands", qos: .userInitiated)
    private let configSaveQueue = DispatchQueue(label: "com.dzwin.righty.configSave", qos: .utility)
    private var pendingConfigSaveWorkItem: DispatchWorkItem?
    private var pendingSaveConfig: RightyConfig?
    private var pendingSaveNotifyFinder = false
    private var inFlightConfigSaves = 0
    private var distributedObservers: [NSObjectProtocol] = []
    private var localObservers: [NSObjectProtocol] = []
    private var isReloadingConfig = false
    private var postingConfigChangedCount = 0

    init() {
        let loadedResult = ConfigStore.loadWithStatus()
        isReloadingConfig = true
        config = loadedResult.config
        isReloadingConfig = false
        // 仅在首次创建或迁移修改了配置时写盘，避免损坏配置被直接覆盖
        if loadedResult.needsSave {
            ConfigStore.save(loadedResult.config)
        }
        refreshExtensionState()
        refreshLaunchAtLoginState()
        refreshAccessibilityState()
        cloudMenuMonitor = CloudMenuMonitor(model: self)
        cloudMenuMonitor?.update(config: loadedResult.config.cloudMenu)
        prewarmAssetsAndNotify(config: loadedResult.config)
        autoEnableIfNeeded()
        observeEvents()
        reclaimAbandonedCutFilesIfNeeded()
        if CutClipboardStore.allHiddenCutPaths().isEmpty == false {
            startCutHiddenMonitorIfNeeded()
        }
        processPendingCommands()
    }

    deinit {
        stopCutHiddenMonitor()
        commandWatcher?.stop()
        distributedObservers.forEach { DistributedNotificationCenter.default().removeObserver($0) }
        localObservers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    var extensionBundlePath: String {
        Bundle.main.bundleURL
            .appendingPathComponent("Contents/PlugIns/RightyExt.appex").path
    }

    func prewarmAssetsAndNotify(config: RightyConfig) {
        UIAssetCache.shared.prewarmInBackground(config: config) { [weak self] in
            DispatchQueue.main.async {
                self?.assetRefreshToken &+= 1
            }
        }
    }

    private func scheduleConfigSave(_ snapshot: RightyConfig, notifyFinder: Bool) {
        pendingSaveConfig = snapshot
        if notifyFinder {
            pendingSaveNotifyFinder = true
        }
        pendingConfigSaveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let configToWrite = self.pendingSaveConfig else { return }
            let shouldNotify = self.pendingSaveNotifyFinder
            self.pendingSaveConfig = nil
            self.pendingSaveNotifyFinder = false
            self.pendingConfigSaveWorkItem = nil
            self.inFlightConfigSaves += 1
            self.configSaveQueue.async { [weak self] in
                ConfigStore.save(configToWrite)
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.inFlightConfigSaves = max(0, self.inFlightConfigSaves - 1)
                    if shouldNotify {
                        self.postConfigChangedNotification()
                    }
                }
            }
        }
        pendingConfigSaveWorkItem = work
        // 短暂合并连续拖拽排序等高频修改，单次操作约 80ms 内落盘
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    func flushPendingConfigSave() {
        pendingConfigSaveWorkItem?.cancel()
        pendingConfigSaveWorkItem = nil
        let pending = pendingSaveConfig
        pendingSaveConfig = nil
        pendingSaveNotifyFinder = false
        configSaveQueue.sync {
            if let pending {
                ConfigStore.save(pending)
            }
        }
    }

    private func postConfigChangedNotification() {
        postingConfigChangedCount += 1
        DistributedNotificationCenter.default().postNotificationName(
            .rightyConfigChanged,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self else { return }
            self.postingConfigChangedCount = max(0, self.postingConfigChangedCount - 1)
        }
    }

    // MARK: - 剪切隐藏文件监听

    func startCutHiddenMonitorIfNeeded() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.cutPasteboardMonitorTimer == nil else { return }
            self.cutPasteboardMonitorTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                guard let self else { return }
                let changeCount = NSPasteboard.general.changeCount
                if let abandoned = CutClipboardStore.abandonedHiddenState(currentPasteboardChangeCount: changeCount) {
                    self.stopCutHiddenMonitor()
                    self.commandQueue.async { [weak self] in
                        guard let self else { return }
                        let errors = self.setHiddenFlag(false, paths: abandoned.paths)
                        if errors.isEmpty {
                            CutClipboardStore.clearIfMatching(pasteboardChangeCount: abandoned.stateChangeCount)
                        }
                        AppLog.write("检测到系统剪贴板已被覆盖，已自动恢复剪切隐藏文件可见: \(AppLog.summarize(paths: abandoned.paths)) errors=\(errors.count)")
                    }
                } else if CutClipboardStore.allHiddenCutPaths().isEmpty {
                    self.stopCutHiddenMonitor()
                }
            }
        }
    }

    func stopCutHiddenMonitor() {
        DispatchQueue.main.async { [weak self] in
            self?.cutPasteboardMonitorTimer?.invalidate()
            self?.cutPasteboardMonitorTimer = nil
        }
    }

    // 退出前恢复仍处于剪切隐藏状态的文件
    func reclaimAllCutHiddenFilesSynchronouslyOnQuit() {
        cutPasteboardMonitorTimer?.invalidate()
        cutPasteboardMonitorTimer = nil
        let hidden = CutClipboardStore.allHiddenCutPaths()
        guard !hidden.isEmpty else { return }
        _ = setHiddenFlag(false, paths: hidden)
        CutClipboardStore.clear()
        AppLog.write("应用退出前已同步还原剪切隐藏文件: \(AppLog.summarize(paths: hidden))")
    }

    // MARK: - 权限与开机自启

    func refreshAccessibilityState() {
        let granted = CloudMenuMonitor.isAccessibilityGranted
        if accessibilityGranted != granted {
            accessibilityGranted = granted
        }
        cloudMenuMonitor?.update(config: config.cloudMenu)
    }

    func refreshCloudMenuMonitor(promptIfNeeded: Bool) {
        let granted = CloudMenuMonitor.isAccessibilityGranted
        accessibilityGranted = granted
        if promptIfNeeded && !granted {
            CloudMenuMonitor.requestAccessibilityPrompt()
        }
        cloudMenuMonitor?.update(config: config.cloudMenu)
    }

    func openAccessibilitySettings() {
        CloudMenuMonitor.requestAccessibilityPrompt()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func executeCommandDirectly(_ command: PendingCommand) {
        let snapshot = config
        commandQueue.async { [weak self] in
            self?.execute(command, snapshot: snapshot)
        }
    }

    func refreshLaunchAtLoginState() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLaunchAtLoginState()
            AppLog.writeAsync("开机自动启动: enabled=\(enabled) status=\(SMAppService.mainApp.status.rawValue)")
        } catch {
            refreshLaunchAtLoginState()
            AppLog.writeAsync("设置开机自动启动失败: \(error.localizedDescription)")
            showErrorAlert(title: "设置开机自动启动失败", message: "请确保「小右键.app」位于 /Applications 目录后重试。\n\(error.localizedDescription)")
        }
    }

    private func autoEnableIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: "didAutoEnableExtension") else { return }
        UserDefaults.standard.set(true, forKey: "didAutoEnableExtension")
        enableExtension()
    }

    // MARK: - 事件监听

    private func observeEvents() {
        distributedObservers.append(DistributedNotificationCenter.default().addObserver(
            forName: .rightyCommand,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.processPendingCommands()
        })

        distributedObservers.append(DistributedNotificationCenter.default().addObserver(
            forName: .rightyConfigChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self, self.postingConfigChangedCount == 0 else { return }
            self.reloadConfigFromDisk()
        })

        localObservers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.reloadConfigFromDisk()
            self.refreshExtensionState()
            self.refreshLaunchAtLoginState()
            self.refreshAccessibilityState()
            self.reclaimAbandonedCutFilesIfNeeded()
            UIAssetCache.shared.invalidateDynamicStatus()
            self.prewarmAssetsAndNotify(config: self.config)
        })

        let watcher = CommandWatcher(directoryURL: ConfigStore.commandsDirectoryURL) { [weak self] in
            self?.processPendingCommands()
        }
        watcher.start()
        commandWatcher = watcher
    }

    private func reloadConfigFromDisk() {
        // 若内存中有待落盘或正在后台落盘的本地编辑，优先以当前内存状态为准，避免旧盘面覆盖新修改
        guard pendingSaveConfig == nil, inFlightConfigSaves == 0 else { return }
        let result = ConfigStore.loadWithStatus()
        guard result.didDecode else { return }
        if result.config != config {
            isReloadingConfig = true
            config = result.config
            isReloadingConfig = false
        }
    }

    // MARK: - 主线程交互辅助

    func showErrorAlert(title: String, message: String) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = title
            alert.informativeText = message
            alert.addButton(withTitle: "好")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    func beep() {
        DispatchQueue.main.async {
            NSSound.beep()
        }
    }

    func playCompletionSoundIfEnabled(snapshot: RightyConfig) {
        guard snapshot.enableSoundFeedback else { return }
        DispatchQueue.main.async {
            NSSound(named: NSSound.Name("Pop"))?.play()
        }
    }

    func confirmReset(title: String = "确认重置", message: String = "该页面内所有内容将会被重置为默认设置，确定继续吗？", action: () -> Void) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "重置")
        alert.addButton(withTitle: "取消")
        if let first = alert.buttons.first {
            first.hasDestructiveAction = true
        }
        if alert.runModal() == .alertFirstButtonReturn {
            action()
        }
    }

    func writePasteboardString(_ text: String) {
        DispatchQueue.main.async {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
        }
    }

    // MARK: - 命令派发

    private func processPendingCommands() {
        let snapshot = config
        commandQueue.async { [weak self] in
            guard let self else { return }
            let commands = ConfigStore.drainCommands()
            guard !commands.isEmpty else { return }
            for command in commands {
                self.execute(command, snapshot: snapshot)
            }
        }
    }

    private func execute(_ command: PendingCommand, snapshot: RightyConfig) {
        switch command.action {
        case .openDirectory:
            guard let rawPath = command.path, !rawPath.isEmpty else { return }
            let path = MenuModelBuilder.expandTildePath(rawPath)
            guard FileManager.default.fileExists(atPath: path) else {
                AppLog.write("打开目录失败: 目录不存在 path=\(path)")
                showErrorAlert(title: "无法打开目录", message: "目标目录不存在或外置磁盘尚未挂载：\n\(path)")
                return
            }
            let result = Shell.run("/usr/bin/open", [path], timeout: 20)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("打开目录: path=\(path) status=\(result.status) out=\(output)")
            if result.status != 0 {
                showErrorAlert(title: "无法打开目录", message: output.isEmpty ? path : output)
            }

        case .createFile:
            guard let directory = resolveWorkDirectory(command) else {
                AppLog.write("新建文件失败: 无法确定目录 selected=\(AppLog.summarize(paths: command.selectedPaths ?? [])) targeted=\(command.targetedPath ?? "nil")")
                showErrorAlert(title: "新建文件失败", message: "无法确定当前访达目录。若在窗口空白处右键，请在「系统设置 → 隐私与安全性 → 自动化」中允许小右键控制访达。")
                return
            }
            guard let ext = command.ext else {
                AppLog.write("新建文件失败: 缺少后缀")
                return
            }
            createFile(in: directory, ext: ext, templatePath: command.templatePath, snapshot: snapshot)

        case .createFileViaPanel:
            guard let directory = resolveWorkDirectory(command) else {
                AppLog.write("新建文件失败: 无法确定目录 selected=\(AppLog.summarize(paths: command.selectedPaths ?? [])) targeted=\(command.targetedPath ?? "nil")")
                showErrorAlert(title: "新建文件失败", message: "无法确定当前访达目录。若在窗口空白处右键，请在「系统设置 → 隐私与安全性 → 自动化」中允许小右键控制访达。")
                return
            }
            DispatchQueue.main.async {
                self.createFileViaPanel(in: directory, snapshot: snapshot)
            }

        case .toolbox:
            guard let key = command.toolboxKey else { return }
            executeToolbox(key, command: command, snapshot: snapshot)

        case .copyToDirectory:
            transferFiles(isMove: false, destinationPath: command.path, command: command, snapshot: snapshot)

        case .moveToDirectory:
            transferFiles(isMove: true, destinationPath: command.path, command: command, snapshot: snapshot)

        case .pasteCutFiles:
            pasteCutFiles(command, snapshot: snapshot)

        case .setFileIcon:
            guard let iconPath = command.iconPath, !iconPath.isEmpty else { return }
            applyFolderIcon(iconPath: iconPath, command: command, snapshot: snapshot)

        case .clearFileIcon:
            clearFolderIcon(command, snapshot: snapshot)

        case .openCustomApp:
            guard let appPath = command.path, !appPath.isEmpty else { return }
            openCustomApp(appPath: appPath, isTerminal: command.isTerminalApp ?? false, command: command, snapshot: snapshot)
        }
    }

    private func executeToolbox(_ key: String, command: PendingCommand, snapshot: RightyConfig) {
        if let descriptor = ToolboxCatalog.descriptor(for: key), descriptor.appBundleID != nil || descriptor.appName != nil {
            openInApp(descriptor, command: command, snapshot: snapshot)
            return
        }
        switch key {
        case "fileInfo": showFileInfo(command, snapshot: snapshot)
        case "shortcutDesktop": makeDesktopShortcuts(command, snapshot: snapshot)
        case "airDrop": shareViaAirDrop(command)
        case "copyName": copyFileNames(command, snapshot: snapshot)
        case "newFolderByName": createFoldersByFileName(command, snapshot: snapshot)
        case "dissolveFolder": dissolveFolders(command, snapshot: snapshot)
        case "cut": cutFilesWithState(command, snapshot: snapshot)
        case "copyPath": copyPath(command, snapshot: snapshot)
        case "addCommonDir": addCommonDirectory(command, snapshot: snapshot)
        case "permanentDelete": confirmAndDelete(command, snapshot: snapshot)
        case "grantWrite": grantWritePermission(command, snapshot: snapshot)
        case "toggleLock": toggleLock(command, snapshot: snapshot)
        case "toggleFileExtension": toggleFileExtensions(command, snapshot: snapshot)
        case "hideAll": setAllHidden(true, command: command, snapshot: snapshot)
        case "unhideAll": setAllHidden(false, command: command, snapshot: snapshot)
        case "hideSelected": setSelectedHidden(true, command: command, snapshot: snapshot)
        case "unhideSelected": setSelectedHidden(false, command: command, snapshot: snapshot)
        case "setAsWallpaper": setAsWallpaper(command, snapshot: snapshot)
        case "printFiles": printSelectedFiles(command)
        case "fixGarbledFilename": fixGarbledFilenames(command, snapshot: snapshot)
        case "generateQRCode": showQRCode(command, snapshot: snapshot)
        case "convertWebP": convertImages(to: "webp", command: command, snapshot: snapshot)
        case "convertHEIC": convertImages(to: "heic", command: command, snapshot: snapshot)
        case "convertJPG": convertImages(to: "jpg", command: command, snapshot: snapshot)
        case "convertPNG": convertImages(to: "png", command: command, snapshot: snapshot)
        case "convertICNS": convertImages(to: "icns", command: command, snapshot: snapshot)
        case "convertMacIconset": convertImages(to: "iconset", command: command, snapshot: snapshot)
        case "convertIOSIconset": convertImages(to: "appiconset", command: command, snapshot: snapshot)
        case "terminal": openTerminal(command, snapshot: snapshot)
        case "compressZip": compressToZip(command, deleteOriginal: false, snapshot: snapshot)
        case "compressZipDelete": compressToZip(command, deleteOriginal: true, snapshot: snapshot)
        case "compress7z": compressTo7z(command, deleteOriginal: false, snapshot: snapshot)
        case "compress7zDelete": compressTo7z(command, deleteOriginal: true, snapshot: snapshot)
        case "compressTarGz": compressToTarGz(command, snapshot: snapshot)
        case "compressEncrypted": compressEncrypted(command, snapshot: snapshot)
        case "compressSeparateZip": compressToSeparateZips(command, snapshot: snapshot)
        case "compressSeparate7z": compressToSeparate7z(command, snapshot: snapshot)
        case "decompressHere": decompressArchives(command, forceSubfolder: false, deleteOriginal: false, snapshot: snapshot)
        case "decompressToFolder": decompressArchives(command, forceSubfolder: true, deleteOriginal: false, snapshot: snapshot)
        case "decompressHereDelete": decompressArchives(command, forceSubfolder: false, deleteOriginal: true, snapshot: snapshot)
        case "decompressToFolderDelete": decompressArchives(command, forceSubfolder: true, deleteOriginal: true, snapshot: snapshot)
        default:
            AppLog.write("工具箱: 未实现的动作 \(key)")
        }
    }

    // MARK: - 路径与目录解析

    func selectedURLs(_ command: PendingCommand) -> [URL] {
        (command.selectedPaths ?? [])
            .filter { ConfigStore.entryExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    func resolveContainingDirectory(_ command: PendingCommand) -> URL? {
        if let target = command.targetedPath, ConfigStore.entryExists(atPath: target) {
            let url = URL(fileURLWithPath: target)
            if ToolboxCatalog.isDirectoryURL(url) {
                return url
            }
        }
        if let first = command.selectedPaths?.first, ConfigStore.entryExists(atPath: first) {
            let url = URL(fileURLWithPath: first)
            return ToolboxCatalog.isDirectoryURL(url) ? url : url.deletingLastPathComponent()
        }
        return resolveWorkDirectory(command)
    }

    // 生成不重名的目标路径，保留 .tar.gz 等复合后缀和 .app/.iconset 等包后缀
    func uniqueURL(in directory: URL, name: String, isDirectory: Bool, preservePackageExtension: Bool = false) -> URL {
        MenuModelBuilder.uniqueURL(
            in: directory,
            name: name,
            isDirectory: isDirectory,
            preservePackageExtension: preservePackageExtension
        )
    }

    func resolveWorkDirectory(_ command: PendingCommand) -> URL? {
        func asPlainDirectory(_ path: String?) -> URL? {
            guard let path, ConfigStore.entryExists(atPath: path) else { return nil }
            let url = URL(fileURLWithPath: path)
            // .app / .pages / .xcodeproj 等包目录视为文件，取其所在父目录，避免破坏包签名
            return ToolboxCatalog.isDirectoryURL(url) ? url : url.deletingLastPathComponent()
        }

        let isContainer = command.isContainer ?? false
        if !isContainer {
            for path in command.selectedPaths ?? [] {
                if let directory = asPlainDirectory(path) { return directory }
            }
        }
        if let directory = asPlainDirectory(command.targetedPath) { return directory }
        if isContainer {
            for path in command.selectedPaths ?? [] {
                if let directory = asPlainDirectory(path) { return directory }
            }
        }
        if let path = finderInsertionLocation(), let directory = asPlainDirectory(path) {
            return directory
        }
        return nil
    }

    private func finderInsertionLocation() -> String? {
        let result = AppleScriptRunner.run(
            "tell application \"Finder\" to get POSIX path of (insertion location as alias)",
            timeout: 8
        )
        guard result.status == 0 else {
            AppLog.write("查询访达当前目录失败: status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            return nil
        }
        let path = result.output.trimmingCharacters(in: .newlines)
        return path.isEmpty ? nil : path
    }

    // MARK: - 扩展状态与管理

    func refreshExtensionState() {
        let bundleID = extensionBundleID
        DispatchQueue.global().async {
            let listed = Shell.run("/usr/bin/pluginkit", ["-m", "-i", bundleID], timeout: 10).output
            var detected: Bool?
            for line in listed.split(separator: "\n") {
                let text = line.trimmingCharacters(in: .whitespaces)
                guard text.contains(bundleID) else { continue }
                if text.hasPrefix("+") { detected = true; break }
                if text.hasPrefix("-") { detected = false; break }
            }
            let remembered = UserDefaults.standard.object(forKey: self.extensionEnabledKey) as? Bool ?? true
            let enabled = detected ?? remembered
            DispatchQueue.main.async { self.extensionState = enabled ? "已启用" : "未启用" }
        }
    }

    func enableExtension() {
        guard !isExtensionBusy else { return }
        isExtensionBusy = true
        let appex = extensionBundlePath
        let bundleID = extensionBundleID
        DispatchQueue.global().async {
            _ = Shell.run("/usr/bin/pluginkit", ["-a", appex], timeout: 15)
            let use = Shell.run("/usr/bin/pluginkit", ["-e", "use", "-i", bundleID], timeout: 15)
            let ok = use.status == 0
            AppLog.write("启用扩展: status=\(use.status) out=\(use.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            if ok {
                _ = Shell.run("/usr/bin/killall", ["Finder"], timeout: 10)
            }
            DispatchQueue.main.async {
                self.isExtensionBusy = false
                if ok {
                    UserDefaults.standard.set(true, forKey: self.extensionEnabledKey)
                    self.extensionState = "已启用"
                }
                let output = use.output.trimmingCharacters(in: .whitespacesAndNewlines)
                self.lastMessage = ok
                    ? (output.isEmpty ? "已启用访达扩展。" : output)
                    : (output.isEmpty ? "启用失败，请查看日志。" : output)
            }
        }
    }

    func disableExtension() {
        guard !isExtensionBusy else { return }
        isExtensionBusy = true
        let bundleID = extensionBundleID
        DispatchQueue.global().async {
            let result = Shell.run("/usr/bin/pluginkit", ["-e", "ignore", "-i", bundleID], timeout: 15)
            let ok = result.status == 0
            AppLog.write("停用扩展: status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            DispatchQueue.main.async {
                self.isExtensionBusy = false
                if ok {
                    UserDefaults.standard.set(false, forKey: self.extensionEnabledKey)
                    self.extensionState = "未启用"
                }
                let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                self.lastMessage = ok
                    ? (output.isEmpty ? "已停用访达扩展，重启访达后完全生效。" : output)
                    : (output.isEmpty ? "停用失败，请查看日志。" : output)
            }
        }
    }

    func restartFinder() {
        guard !isExtensionBusy else { return }
        isExtensionBusy = true
        DispatchQueue.global().async {
            _ = Shell.run("/usr/bin/killall", ["Finder"], timeout: 10)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.isExtensionBusy = false
                self.refreshExtensionState()
            }
        }
    }

    // MARK: - 设置页配置管理辅助

    func addBlacklistDirectoriesViaPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "加入黑名单"
        guard panel.runModal() == .OK else { return }
        var next = config.blacklistedDirs
        var existing = Set(next.map { MenuModelBuilder.normalizedPath($0).lowercased() })
        var changed = false
        for url in panel.urls {
            let key = MenuModelBuilder.normalizedPath(url.path).lowercased()
            guard !key.isEmpty, !existing.contains(key) else { continue }
            next.append(url.path)
            existing.insert(key)
            changed = true
        }
        if changed {
            config.blacklistedDirs = next
        }
    }

    func removeBlacklistDir(_ path: String) {
        config.blacklistedDirs.removeAll { $0 == path }
    }

    func addCommonDirectoriesViaPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "添加"
        guard panel.runModal() == .OK else { return }
        var next = config.commonDirs
        var existing = Set(next.map { MenuModelBuilder.normalizedPath($0.path).lowercased() })
        var changed = false
        for url in panel.urls {
            let key = MenuModelBuilder.normalizedPath(url.path).lowercased()
            guard !key.isEmpty, !existing.contains(key) else { continue }
            let name = url.lastPathComponent
            next.append(CommonDir(name: name.isEmpty ? url.path : name, path: url.path))
            existing.insert(key)
            changed = true
        }
        if changed {
            config.commonDirs = next
        }
    }

    func removeCommonDir(id: UUID) {
        config.commonDirs.removeAll { $0.id == id }
    }

    func addSendToDirectoriesViaPanel(isMove: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "添加"
        guard panel.runModal() == .OK else { return }
        var next = isMove ? config.moveToDirs : config.copyToDirs
        var existing = Set(next.map { MenuModelBuilder.normalizedPath($0.path).lowercased() })
        var changed = false
        for url in panel.urls {
            let key = MenuModelBuilder.normalizedPath(url.path).lowercased()
            guard !key.isEmpty, !existing.contains(key) else { continue }
            let name = url.lastPathComponent
            next.append(CommonDir(name: name.isEmpty ? url.path : name, path: url.path))
            existing.insert(key)
            changed = true
        }
        if changed {
            if isMove {
                config.moveToDirs = next
            } else {
                config.copyToDirs = next
            }
        }
    }

    func removeSendToDir(id: UUID, isMove: Bool) {
        if isMove {
            config.moveToDirs.removeAll { $0.id == id }
        } else {
            config.copyToDirs.removeAll { $0.id == id }
        }
    }

    func importCustomFolderIconViaPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .icns]
        panel.prompt = "导入图标"
        guard panel.runModal() == .OK else { return }

        let urls = panel.urls
        let dir = ConfigStore.customIconsDirectoryURL
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let fm = FileManager.default
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            var imported: [FolderIconItem] = []
            var failures: [String] = []
            for url in urls {
                guard let image = NSImage(contentsOf: url),
                      let pngData = self.renderSquareIconPNG(from: image, size: 512) else {
                    failures.append("无法解析图片：\(url.lastPathComponent)")
                    continue
                }
                let key = "custom-\(UUID().uuidString)"
                let dest = dir.appendingPathComponent("\(key).png")
                do {
                    try pngData.write(to: dest, options: .atomic)
                    let name = url.deletingPathExtension().lastPathComponent
                    imported.append(FolderIconItem(
                        key: key,
                        name: name.isEmpty ? "自定义图标" : name,
                        imagePath: dest.path,
                        enabled: true
                    ))
                } catch {
                    failures.append("保存 \(url.lastPathComponent) 失败：\(error.localizedDescription)")
                }
            }
            DispatchQueue.main.async {
                if !imported.isEmpty {
                    self.config.folderIcons.append(contentsOf: imported)
                    self.assetRefreshToken &+= 1
                }
                if !failures.isEmpty {
                    self.showErrorAlert(title: "导入图标失败", message: failures.prefix(5).joined(separator: "\n"))
                }
            }
        }
    }

    func removeFolderIcon(id: UUID) {
        guard let item = config.folderIcons.first(where: { $0.id == id }) else { return }
        if !item.isBuiltin {
            removeCustomIconFileIfOwned(item.imagePath)
            UIAssetCache.shared.evictFolderIconPreview(for: item.imagePath)
        }
        config.folderIcons.removeAll { $0.id == id }
        assetRefreshToken &+= 1
    }

    // 恢复默认文件夹图标并清理 CustomIcons 目录里已导入的 PNG
    func resetFolderIconsToDefault() {
        for item in config.folderIcons where !item.isBuiltin {
            removeCustomIconFileIfOwned(item.imagePath)
            UIAssetCache.shared.evictFolderIconPreview(for: item.imagePath)
        }
        config.folderIcons = BuiltinFolderIcons.defaultItems
        assetRefreshToken &+= 1
    }

    private func removeCustomIconFileIfOwned(_ imagePath: String) {
        let customRoot = ConfigStore.customIconsDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        let rootPrefix = customRoot.hasSuffix("/") ? customRoot : customRoot + "/"
        let resolved = URL(fileURLWithPath: imagePath).resolvingSymlinksInPath().standardizedFileURL.path
        guard resolved.hasPrefix(rootPrefix) else { return }
        try? FileManager.default.removeItem(atPath: resolved)
    }

    func addCustomOpenAppViaPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.applicationBundle]
        panel.prompt = "添加应用"
        guard panel.runModal() == .OK else { return }

        var next = config.customOpenApps
        var changed = false
        for url in panel.urls {
            guard !next.contains(where: { $0.appPath == url.path }) else { continue }
            let bundle = Bundle(url: url)
            let displayName = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            let bundleID = bundle?.bundleIdentifier
            let lowerName = displayName.lowercased()
            let looksTerminal = lowerName.contains("terminal") || lowerName.contains("iterm")
                || lowerName.contains("kitty") || lowerName.contains("wezterm")
                || lowerName.contains("alacritty") || lowerName.contains("ghostty")
                || lowerName.contains("warp")
            next.append(CustomOpenApp(
                name: "进入 \(displayName)",
                appPath: url.path,
                bundleID: bundleID,
                isTerminal: looksTerminal,
                enabled: true
            ))
            changed = true
        }
        if changed {
            config.customOpenApps = next
        }
    }

    func removeCustomOpenApp(id: UUID) {
        config.customOpenApps.removeAll { $0.id == id }
    }

    @discardableResult
    func addFileType() -> UUID {
        let item = NewFileType(name: "自定义 (.new)", ext: "new")
        config.newFileTypes.append(item)
        return item.id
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
        resetFolderIconsToDefault()
        config = .default
    }

    private func renderSquareIconPNG(from image: NSImage, size: Int) -> Data? {
        // 显式请求 512x512 尺寸，避免多分辨率 .icns 误取 16x16 低清图
        var proposed = NSRect(x: 0, y: 0, width: size, height: size)
        guard let cg = image.cgImage(forProposedRect: &proposed, context: nil, hints: nil),
              cg.width > 0, cg.height > 0 else {
            return nil
        }
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: size,
                  height: size,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        ctx.interpolationQuality = .high
        let scale = CGFloat(size) * 0.92 / CGFloat(max(cg.width, cg.height))
        let w = CGFloat(cg.width) * scale
        let h = CGFloat(cg.height) * scale
        ctx.draw(cg, in: CGRect(x: (CGFloat(size) - w) / 2, y: (CGFloat(size) - h) / 2, width: w, height: h))
        guard let out = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:])
    }
}

// 格式下拉里直接显示后缀名
final class SavePanelDelegate: NSObject, NSOpenSavePanelDelegate {
    func panel(_ sender: Any, displayNameFor type: UTType) -> String? {
        type.preferredFilenameExtension
    }
}
