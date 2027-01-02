import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import FinderSync
import ImageIO
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

enum FinderAutomationStatus: Equatable {
    case granted
    case notDetermined
    case denied
    case unknown
}

// 主程序状态和命令调度，具体功能实现在 Righty/Services/ 下

final class AppModel: ObservableObject {
    @Published var config: RightyConfig {
        didSet {
            configSnapshotLock.lock()
            latestConfigSnapshot = config
            configSnapshotLock.unlock()
            guard !isReloadingConfig, config != oldValue else { return }
            let notifyFinder = oldValue.diskScope != config.diskScope
                || oldValue.blacklistedDirs != config.blacklistedDirs
                || oldValue.language != config.language
                || oldValue.syncSendToWithCommonDirs != config.syncSendToWithCommonDirs
            scheduleConfigSave(config, notifyFinder: notifyFinder)
            if oldValue.cloudMenu != config.cloudMenu {
                refreshCloudMenuMonitor(promptIfNeeded: config.cloudMenu.isAnyEnabled)
            }
            if oldValue.language != config.language {
                refreshExtensionState()
            }
        }
    }
    @Published var extensionEnabled: Bool = true
    @Published var extensionNeedsRestart: Bool = false
    @Published var isExtensionBusy: Bool = false
    @Published var lastMessage: String = ""
    @Published var launchAtLogin: Bool = false
    @Published var accessibilityGranted: Bool = CloudMenuMonitor.isAccessibilityGranted
    @Published var fullDiskAccessGranted: Bool = false
    @Published var automationFinderStatus: FinderAutomationStatus = .unknown
    @Published var isDesktopOrDocumentsInICloud: Bool = false
    @Published var readinessBannerDismissed: Bool = UserDefaults.standard.bool(forKey: "readinessBannerDismissed")
    @Published private(set) var dismissedReadinessTipIDs: Set<String> = Set(
        UserDefaults.standard.stringArray(forKey: "dismissedReadinessTipIDs") ?? []
    )
    @Published var activeBackgroundTasks: [BackgroundTaskItem] = []
    @Published var updateStatus: UpdateCheckResult?
    @Published var isCheckingUpdate: Bool = false
    // 刷新外部工具、已装 App 和文件夹缓存的触发计数
    @Published var assetRefreshToken: Int = 0
    @Published var requestedSection: SidebarSection?
    private(set) var isPreparingForUninstall: Bool = false

    private var cloudMenuMonitor: CloudMenuMonitor?
    private var commandWatcher: CommandWatcher?
    private var cutPasteboardMonitorTimer: Timer?

    // 扩展启用状态优先以系统 FIFinderSyncController.isExtensionEnabled 为准，本地键仅记录用户主动操作意图与升级指纹
    private let extensionEnabledKey = "extensionEnabled"
    private let extensionNeedsRestartKey = "extensionNeedsRestart"
    private let extensionFingerprintKey = "lastRegisteredExtensionFingerprint"
    private let readinessBannerDismissedKey = "readinessBannerDismissed"
    private let dismissedReadinessTipsKey = "dismissedReadinessTipIDs"

    var extensionState: String {
        L10n.extensionStateLabel(
            enabled: extensionEnabled,
            needsRestart: extensionNeedsRestart,
            lang: config.language
        )
    }

    var isRunningFromTranslocatedOrDMG: Bool {
        let path = Bundle.main.bundlePath
        return path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/")
    }

    let extensionBundleID = ConfigStore.extensionBundleID
    let savePanelDelegate = SavePanelDelegate()
    // 轻量即时操作队列（新建、拷贝路径、剪切等状态性轻量动作），不被压缩/解压或阻塞子进程卡住
    let commandQueue = DispatchQueue(label: "com.dzwin.righty.commands", qos: .userInitiated)
    // 并行子进程/AppleScript 轻量队列（打开目录、打开终端/App、批量改隐藏/锁/图标），避免单个慢动作堵死全部右键
    private let subprocessCommandQueue = DispatchQueue(
        label: "com.dzwin.righty.subprocess",
        qos: .userInitiated,
        attributes: .concurrent
    )
    // 耗时后台队列（压缩、解压、图片转换、递归授权），最多并行 2 项，入队立即可见
    let taskQueue = BackgroundTaskQueue(maxConcurrent: 2)
    private let configSaveQueue = DispatchQueue(label: "com.dzwin.righty.configSave", qos: .utility)
    private let configSnapshotLock = NSLock()
    private var latestConfigSnapshot: RightyConfig = .default
    private var pendingConfigSaveWorkItem: DispatchWorkItem?
    private var pendingSaveConfig: RightyConfig?
    private var pendingSaveNotifyFinder = false
    private var inFlightConfigSaves = 0
    private var distributedObservers: [NSObjectProtocol] = []
    private var localObservers: [NSObjectProtocol] = []
    private var isReloadingConfig = false
    private var postingConfigChangedCount = 0
    private var pendingActiveRefreshWorkItem: DispatchWorkItem?
    private var lastDynamicAssetRefreshAt: Date = Date()
    private let stagingMonitorLock = NSLock()
    private var taskStagingDirs: [UUID: URL] = [:]
    private var isRefreshingStagingSizes = false
    private var lastStagingSizeRefreshAt: TimeInterval = 0

    init() {
        let loadedResult = ConfigStore.loadWithStatus()
        isReloadingConfig = true
        config = loadedResult.config
        isReloadingConfig = false
        configSnapshotLock.lock()
        latestConfigSnapshot = loadedResult.config
        configSnapshotLock.unlock()
        taskQueue.onChange = { [weak self] tasks in
            DispatchQueue.main.async {
                self?.activeBackgroundTasks = tasks
            }
        }
        taskQueue.onTaskFinished = { [weak self] id in
            self?.setBackgroundTaskStagingDir(id, url: nil)
        }
        // 仅在首次创建或迁移修改了配置时写盘，避免损坏配置被直接覆盖
        if loadedResult.needsSave {
            ConfigStore.save(loadedResult.config)
        }
        extensionNeedsRestart = UserDefaults.standard.bool(forKey: extensionNeedsRestartKey)
        refreshExtensionState()
        refreshLaunchAtLoginState()
        refreshAccessibilityState()
        refreshFullDiskAccessState()
        refreshAutomationFinderStatus()
        refreshICloudDesktopStatus()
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
        pendingActiveRefreshWorkItem?.cancel()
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
        guard !isPreparingForUninstall else { return }
        pendingSaveConfig = snapshot
        if notifyFinder {
            pendingSaveNotifyFinder = true
        }
        pendingConfigSaveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isPreparingForUninstall, let configToWrite = self.pendingSaveConfig else { return }
            let shouldNotify = self.pendingSaveNotifyFinder
            self.pendingSaveConfig = nil
            self.pendingSaveNotifyFinder = false
            self.pendingConfigSaveWorkItem = nil
            self.inFlightConfigSaves += 1
            self.configSaveQueue.async { [weak self] in
                ConfigStore.save(configToWrite)
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.inFlightConfigSaves = max(0, self.inFlightConfigSaves - 1)
                    if shouldNotify && !self.isPreparingForUninstall {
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
        guard !isPreparingForUninstall else { return }
        configSaveQueue.sync {
            if let pending {
                ConfigStore.save(pending)
            }
        }
    }

    private func discardPendingConfigSave() {
        pendingConfigSaveWorkItem?.cancel()
        pendingConfigSaveWorkItem = nil
        pendingSaveConfig = nil
        pendingSaveNotifyFinder = false
    }

    func notifyFinderCacheRefresh() {
        postConfigChangedNotification()
    }

    func refreshDetectedToolsNow() {
        lastDynamicAssetRefreshAt = Date()
        UIAssetCache.shared.clearDynamicCaches()
        notifyFinderCacheRefresh()
        prewarmAssetsAndNotify(config: config)
    }

    @discardableResult
    func enqueueHeavyTask(
        label: String,
        detail: String = "",
        systemImage: String = "archivebox.fill",
        work: @escaping (UUID) -> Void
    ) -> UUID {
        taskQueue.enqueue(label: label, detail: detail, systemImage: systemImage, work: work)
    }

    func setBackgroundTaskStagingDir(_ id: UUID?, url: URL?) {
        guard let id else { return }
        stagingMonitorLock.lock()
        if let url {
            taskStagingDirs[id] = url
        } else {
            taskStagingDirs.removeValue(forKey: id)
        }
        stagingMonitorLock.unlock()
    }

    func refreshBackgroundTaskWrittenBytes() {
        let now = Date().timeIntervalSinceReferenceDate
        stagingMonitorLock.lock()
        guard !isRefreshingStagingSizes, !taskStagingDirs.isEmpty, (now - lastStagingSizeRefreshAt) >= 1.4 else {
            stagingMonitorLock.unlock()
            return
        }
        lastStagingSizeRefreshAt = now
        isRefreshingStagingSizes = true
        let snapshot = taskStagingDirs
        stagingMonitorLock.unlock()

        DispatchQueue.global(qos: .utility).async { [weak self] in
            defer {
                if let self {
                    self.stagingMonitorLock.lock()
                    self.isRefreshingStagingSizes = false
                    self.stagingMonitorLock.unlock()
                }
            }
            var updates: [UUID: Int64] = [:]
            let fm = FileManager.default
            let maxEntriesPerDir = 4000
            for (id, dir) in snapshot {
                var total: Int64 = 0
                var visited = 0
                if let enumerator = fm.enumerator(
                    at: dir,
                    includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                    options: [],
                    errorHandler: { _, _ in true }
                ) {
                    for case let fileURL as URL in enumerator {
                        visited += 1
                        if visited > maxEntriesPerDir {
                            break
                        }
                        if let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                           vals.isRegularFile == true,
                           let sz = vals.fileSize {
                            total += Int64(sz)
                        }
                    }
                }
                updates[id] = total
            }
            self?.taskQueue.updateWrittenBytes(updates)
        }
    }

    func updateBackgroundTaskProgress(_ id: UUID, percent: Int) {
        taskQueue.updateProgress(id, percent: percent)
    }

    func cancelBackgroundTask(_ id: UUID) {
        let name = taskQueue.snapshot.first(where: { $0.id == id }).map { task in
            task.detail.isEmpty ? task.label : "\(task.label) \(task.detail)"
        } ?? ""
        let summary = taskQueue.cancel(id: id)
        guard summary.totalCancelled > 0 else { return }

        let lang = config.language
        let snapshot = config
        AppLog.writeAsync("取消后台任务: id=\(id.uuidString) name=\(name) running=\(summary.cancelledRunningCount) queued=\(summary.cancelledQueuedCount)")
        let message = summary.cancelledRunningCount > 0
            ? L10n.t("已取消并清理临时文件", "Cancelled & Cleaned Up", lang: lang)
            : L10n.t("已取消排队任务", "Queued Task Cancelled", lang: lang)
        showHUD(message, systemImage: "xmark.circle.fill", style: .warning, snapshot: snapshot)
    }

    func cancelAllBackgroundTasks() {
        let summary = taskQueue.cancelAll()
        guard summary.totalCancelled > 0 else { return }

        let lang = config.language
        let snapshot = config
        AppLog.writeAsync("取消全部后台任务: running=\(summary.cancelledRunningCount) queued=\(summary.cancelledQueuedCount)")
        let message = summary.cancelledRunningCount > 0
            ? L10n.t("已取消 \(summary.totalCancelled) 项任务并清理临时文件", "Cancelled \(summary.totalCancelled) Task(s) & Cleaned Up", lang: lang)
            : L10n.t("已取消 \(summary.totalCancelled) 项排队任务", "Cancelled \(summary.totalCancelled) Queued Task(s)", lang: lang)
        showHUD(message, systemImage: "xmark.circle.fill", style: .warning, snapshot: snapshot)
    }

    func cancelAllHeavyTasksOnQuit() {
        taskQueue.cancelAllForTermination()
    }

    func showHUD(
        _ message: String,
        systemImage: String = "checkmark.circle.fill",
        style: ActionHUDPresenter.Style = .success,
        duration: TimeInterval = 1.6,
        snapshot: RightyConfig? = nil
    ) {
        let cfg = snapshot ?? config
        ActionHUDPresenter.shared.show(
            message: message,
            systemImage: systemImage,
            style: style,
            duration: duration,
            appearance: cfg.appearance,
            enabled: cfg.showActionHUD
        )
    }

    func refreshFullDiskAccessState() {
        DispatchQueue.global(qos: .utility).async {
            let tccPath = "/Library/Application Support/com.apple.TCC/TCC.db"
            let safariDir = ConfigStore.realHomeDirectory + "/Library/Safari"
            let hasAccess = FileManager.default.isReadableFile(atPath: tccPath)
                || ((try? FileManager.default.contentsOfDirectory(atPath: safariDir)) != nil)
            DispatchQueue.main.async {
                if self.fullDiskAccessGranted != hasAccess {
                    self.fullDiskAccessGranted = hasAccess
                }
            }
        }
    }

    func refreshAutomationFinderStatus() {
        DispatchQueue.global(qos: .utility).async {
            let descriptor = NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder")
            let probed: FinderAutomationStatus = withExtendedLifetime(descriptor) {
                guard let aeDesc = descriptor.aeDesc else { return .unknown }
                var mutableDesc = aeDesc.pointee
                let status = AEDeterminePermissionToAutomateTarget(
                    &mutableDesc,
                    AEEventClass(typeWildCard),
                    AEEventID(typeWildCard),
                    false
                )
                switch status {
                case noErr:
                    return .granted
                case OSStatus(errAEEventWouldRequireUserConsent):
                    return .notDetermined
                case OSStatus(errAEEventNotPermitted):
                    return .denied
                default:
                    return .unknown
                }
            }
            DispatchQueue.main.async {
                if self.automationFinderStatus != probed {
                    self.automationFinderStatus = probed
                }
            }
        }
    }

    func refreshICloudDesktopStatus() {
        DispatchQueue.global(qos: .utility).async {
            let detected = Self.detectDesktopOrDocumentsInICloud()
            DispatchQueue.main.async {
                if self.isDesktopOrDocumentsInICloud != detected {
                    self.isDesktopOrDocumentsInICloud = detected
                }
            }
        }
    }

    private static func detectDesktopOrDocumentsInICloud() -> Bool {
        let home = ConfigStore.realHomeDirectory
        let cloudDocsRoot = home + "/Library/Mobile Documents/com~apple~CloudDocs"
        for folder in ["Desktop", "Documents"] {
            let localPath = home + "/" + folder
            let cloudPath = cloudDocsRoot + "/" + folder
            var stLocal = stat()
            var stCloud = stat()
            if stat(localPath, &stLocal) == 0 && stat(cloudPath, &stCloud) == 0,
               stLocal.st_dev == stCloud.st_dev && stLocal.st_ino == stCloud.st_ino {
                return true
            }
            let localURL = URL(fileURLWithPath: localPath)
            if (try? localURL.resourceValues(forKeys: [.isUbiquitousItemKey]).isUbiquitousItem) == true {
                return true
            }
        }
        return false
    }

    func dismissReadinessBanner() {
        readinessBannerDismissed = true
        UserDefaults.standard.set(true, forKey: readinessBannerDismissedKey)
    }

    func isReadinessTipDismissed(_ id: String) -> Bool {
        dismissedReadinessTipIDs.contains(id)
    }

    func dismissReadinessTip(_ id: String) {
        guard dismissedReadinessTipIDs.insert(id).inserted else { return }
        UserDefaults.standard.set(Array(dismissedReadinessTipIDs).sorted(), forKey: dismissedReadinessTipsKey)
    }

    func resetDismissedReadinessTips() {
        guard !dismissedReadinessTipIDs.isEmpty || readinessBannerDismissed else { return }
        dismissedReadinessTipIDs.removeAll()
        UserDefaults.standard.removeObject(forKey: dismissedReadinessTipsKey)
        readinessBannerDismissed = false
        UserDefaults.standard.set(false, forKey: readinessBannerDismissedKey)
    }

    var hasDismissedReadinessTips: Bool {
        !dismissedReadinessTipIDs.isEmpty
    }

    func setShowMenuBarIconWithConfirmation(_ visible: Bool) {
        if visible {
            config.showMenuBarIcon = true
            return
        }
        let lang = config.language
        let alert = NSAlert()
        applyAppearance(to: alert)
        alert.alertStyle = .informational
        alert.messageText = L10n.t("隐藏顶部菜单栏图标？", "Hide Menu Bar Icon?", lang: lang)
        alert.informativeText = L10n.t(
            "小右键不在程序坞（Dock）中显示。隐藏菜单栏图标后，关闭主窗口软件将继续在后台响应右键；如需重新打开设置窗口或退出，请前往「应用程序 → 小右键」打开。",
            "Righty does not appear in the Dock. After hiding the menu bar icon and closing this window, Righty will keep running in the background. Reopen it anytime from /Applications/Righty.app.",
            lang: lang
        )
        alert.addButton(withTitle: L10n.t("隐藏图标", "Hide Icon", lang: lang))
        alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
        if alert.runModal() == .alertFirstButtonReturn {
            config.showMenuBarIcon = false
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

    func openExtensionSettings() {
        FIFinderSyncController.showExtensionManagementInterface()
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    func showAutomationPermissionAlert(appName: String? = nil, lang: AppLanguage) {
        let targetName: String
        if let appName, !appName.isEmpty {
            targetName = appName
        } else {
            targetName = L10n.t("访达", "Finder", lang: lang)
        }
        let title = L10n.t(
            "需要「自动化」权限以控制 \(targetName)",
            "Automation Permission Required for \(targetName)",
            lang: lang
        )
        let message = L10n.t(
            "请在「系统设置 → 隐私与安全性 → 自动化」中允许小右键控制 \(targetName)，然后重试。",
            "Allow Righty to control \(targetName) in System Settings → Privacy & Security → Automation, then try again.",
            lang: lang
        )
        NonModalAlertPresenter.shared.show(
            title: title,
            message: message,
            primaryButton: (
                title: L10n.t("打开系统设置", "Open System Settings", lang: lang),
                action: { [weak self] in self?.openAutomationSettings() }
            ),
            dismissTitle: L10n.t("好", "OK", lang: lang),
            appearance: currentConfigSnapshot().appearance
        )
    }

    func prepareForUninstall(removeUserData: Bool) {
        guard !isExtensionBusy else { return }
        isExtensionBusy = true
        isPreparingForUninstall = true
        let appex = extensionBundlePath
        let bundleID = extensionBundleID
        let appSupportDir = ConfigStore.directoryURL
        let mainBundleID = Bundle.main.bundleIdentifier ?? ConfigStore.mainAppBundleID

        discardPendingConfigSave()
        cloudMenuMonitor?.stop()
        commandWatcher?.stop()
        stopCutHiddenMonitor()
        cancelAllHeavyTasksOnQuit()
        try? SMAppService.mainApp.unregister()

        DispatchQueue.global(qos: .userInitiated).async {
            Shell.terminateAllActiveProcesses()
            let hidden = CutClipboardStore.allHiddenCutPaths()
            if !hidden.isEmpty {
                _ = self.setHiddenFlag(false, paths: hidden)
                CutClipboardStore.clear()
            }
            _ = Shell.run("/usr/bin/pluginkit", ["-e", "ignore", "-i", bundleID], timeout: 15)
            _ = Shell.run("/usr/bin/pluginkit", ["-r", appex], timeout: 15)
            if removeUserData {
                // 等待已在途的后台配置写入与日志落盘完成并禁用新日志，防止删目录后又回写文件
                self.configSaveQueue.sync {}
                AppLog.disableAndDrain()
                try? FileManager.default.removeItem(at: appSupportDir)
                UserDefaults.standard.removePersistentDomain(forName: mainBundleID)
                UserDefaults.standard.synchronize()
            }
            _ = Shell.run("/usr/bin/killall", ["Finder"], timeout: 10)
            DispatchQueue.main.async {
                self.isExtensionBusy = false
                NSApp.terminate(nil)
            }
        }
    }

    func executeCommandDirectly(_ command: PendingCommand) {
        dispatchCommand(command, snapshot: config, onCommandQueue: false)
    }

    func refreshLaunchAtLoginState() {
        let enabled = SMAppService.mainApp.status == .enabled
        if launchAtLogin != enabled {
            launchAtLogin = enabled
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        let lang = config.language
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
            showErrorAlert(
                title: L10n.t("设置开机自动启动失败", "Failed to Update Login Item", lang: lang),
                message: L10n.t(
                    "请确保「Righty.app」位于 /Applications 目录后重试。\n\(error.localizedDescription)",
                    "Make sure Righty.app is placed in /Applications and try again.\n\(error.localizedDescription)",
                    lang: lang
                )
            )
        }
    }

    private func currentExtensionFingerprint() -> String {
        let appex = extensionBundlePath
        let shortVer = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? ""
        let buildVer = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? ""
        let binaryPath = URL(fileURLWithPath: appex)
            .appendingPathComponent("Contents/MacOS/RightyExt").path
        var st = stat()
        let mtimeAndSize: String
        if stat(binaryPath, &st) == 0 {
            mtimeAndSize = "\(st.st_mtimespec.tv_sec):\(st.st_size)"
        } else {
            mtimeAndSize = "missing"
        }
        return "v2|\(appex)|\(shortVer)|\(buildVer)|\(mtimeAndSize)"
    }

    private func autoEnableIfNeeded() {
        // 从挂载的 DMG 或 Gatekeeper App Translocation 临时路径运行时不注册临时 .appex，避免弹出镜像/重启后扩展失效
        if isRunningFromTranslocatedOrDMG {
            AppLog.writeAsync("跳过注册访达扩展：当前运行在临时或镜像路径 \(Bundle.main.bundlePath)")
            return
        }
        let currentAppex = extensionBundlePath
        let fingerprint = currentExtensionFingerprint()
        guard UserDefaults.standard.string(forKey: extensionFingerprintKey) != fingerprint else { return }
        let bundleID = extensionBundleID
        let wasExplicitlyDisabled = (UserDefaults.standard.object(forKey: extensionEnabledKey) as? Bool) == false
        // 首次安装或就地覆盖升级（ad-hoc 签名/CDHash 变化）时静默重注册，不主动 killall Finder 打断用户
        DispatchQueue.global(qos: .utility).async {
            let add = Shell.run("/usr/bin/pluginkit", ["-a", currentAppex], timeout: 15)
            var ok = add.status == 0
            if ok && !wasExplicitlyDisabled {
                _ = Shell.run("/usr/bin/pluginkit", ["-e", "ignore", "-i", bundleID], timeout: 15)
                let use = Shell.run("/usr/bin/pluginkit", ["-e", "use", "-i", bundleID], timeout: 15)
                ok = use.status == 0
                AppLog.write("静默重注册并启用扩展: fp=\(fingerprint) add=\(add.status) use=\(use.status)")
            } else {
                AppLog.write("静默重注册扩展: fp=\(fingerprint) add=\(add.status) skippedEnable=\(wasExplicitlyDisabled)")
            }
            if ok {
                DispatchQueue.main.async {
                    UserDefaults.standard.set(currentAppex, forKey: "lastRegisteredExtensionPath")
                    UserDefaults.standard.set(fingerprint, forKey: self.extensionFingerprintKey)
                    if !wasExplicitlyDisabled {
                        UserDefaults.standard.set(true, forKey: self.extensionEnabledKey)
                        UserDefaults.standard.set(true, forKey: self.extensionNeedsRestartKey)
                        self.extensionNeedsRestart = true
                    }
                    self.refreshExtensionState()
                }
            } else {
                DispatchQueue.main.async {
                    self.refreshExtensionState()
                }
            }
        }
    }

    // MARK: - 事件监听

    private func observeEvents() {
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
            self.pendingActiveRefreshWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.pendingActiveRefreshWorkItem = nil
                self.reloadConfigFromDisk()
                self.refreshExtensionState()
                self.refreshLaunchAtLoginState()
                self.refreshAccessibilityState()
                self.refreshFullDiskAccessState()
                self.refreshAutomationFinderStatus()
                self.refreshICloudDesktopStatus()
                self.reclaimAbandonedCutFilesIfNeeded()
                let now = Date()
                if now.timeIntervalSince(self.lastDynamicAssetRefreshAt) >= 30.0 {
                    self.lastDynamicAssetRefreshAt = now
                    UIAssetCache.shared.invalidateDynamicStatus()
                    self.prewarmAssetsAndNotify(config: self.config)
                }
            }
            self.pendingActiveRefreshWorkItem = work
            // 推迟到调度中心/取消最小化动画完成后再刷新状态，避免抢占主线程掉帧
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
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

    func applyAppearance(to alert: NSAlert, mode: AppAppearance? = nil) {
        RightyAppDelegate.applyAppearance(mode ?? config.appearance, to: alert)
    }

    func applyAppearance(to panel: NSPanel, mode: AppAppearance? = nil) {
        RightyAppDelegate.applyAppearance(mode ?? config.appearance, to: panel)
    }

    func currentConfigSnapshot() -> RightyConfig {
        configSnapshotLock.lock()
        defer { configSnapshotLock.unlock() }
        return latestConfigSnapshot
    }

    func showErrorAlert(title: String, message: String) {
        let snapshot = currentConfigSnapshot()
        NonModalAlertPresenter.shared.show(
            title: title,
            message: message,
            primaryButton: nil,
            dismissTitle: L10n.t("好", "OK", lang: snapshot.language),
            appearance: snapshot.appearance
        )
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

    func confirmReset(title: String? = nil, message: String? = nil, action: () -> Void) {
        let lang = config.language
        let alert = NSAlert()
        applyAppearance(to: alert)
        alert.alertStyle = .warning
        alert.messageText = title ?? L10n.t("确认重置", "Reset Settings", lang: lang)
        alert.informativeText = message ?? L10n.t("该页面内所有内容将会被重置为默认设置，确定继续吗？", "All settings on this page will be restored to defaults. Continue?", lang: lang)
        alert.addButton(withTitle: L10n.t("重置", "Reset", lang: lang))
        alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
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

    private func heavyTaskSpec(
        for command: PendingCommand,
        snapshot: RightyConfig
    ) -> (label: String, detail: String, systemImage: String, work: (UUID) -> Void)? {
        let lang = snapshot.language
        let selectedPaths = (command.isContainer == true) ? [] : (command.selectedPaths ?? [])
        let detailSummary: String = {
            if selectedPaths.count == 1 {
                return URL(fileURLWithPath: selectedPaths[0]).lastPathComponent
            }
            if selectedPaths.count > 1 {
                return L10n.t("\(selectedPaths.count) 项", "\(selectedPaths.count) items", lang: lang)
            }
            return ""
        }()

        func make(_ zh: String, _ en: String, _ icon: String, _ body: @escaping (AppModel, UUID) -> Void) -> (String, String, String, (UUID) -> Void) {
            (
                L10n.t(zh, en, lang: lang),
                detailSummary,
                icon,
                { [weak self] taskID in
                    guard let self else { return }
                    body(self, taskID)
                }
            )
        }

        if command.action == .copyToDirectory || command.action == .moveToDirectory,
           let destPath = command.path, !destPath.isEmpty {
            let isMove = (command.action == .moveToDirectory)
            let expanded = MenuModelBuilder.expandTildePath(destPath)
            let destURL = URL(fileURLWithPath: expanded, isDirectory: true)
            return make(
                isMove ? "正在移动文件…" : "正在复制文件…",
                isMove ? "Moving files…" : "Copying files…",
                isMove ? "arrow.right.doc.on.clipboard" : "doc.on.doc.fill"
            ) { model, taskID in
                let urls = model.selectedURLs(command)
                guard !urls.isEmpty else { return }
                _ = model.performTransfer(urls: urls, to: destURL, isMove: isMove, snapshot: snapshot, taskID: taskID)
            }
        }

        guard command.action == .toolbox, let key = command.toolboxKey else { return nil }

        switch key {
        case "grantWrite":
            return make("正在授予写入权限…", "Granting write permission…", "lock.open.fill") { model, taskID in
                model.grantWritePermission(command, snapshot: snapshot, taskID: taskID)
            }
        case "convertWebP":
            return make("正在转为 WebP…", "Converting to WebP…", "photo.on.rectangle.angled") { model, taskID in
                model.convertImages(to: "webp", command: command, snapshot: snapshot, taskID: taskID)
            }
        case "convertHEIC":
            return make("正在转为 HEIC…", "Converting to HEIC…", "photo.on.rectangle.angled") { model, taskID in
                model.convertImages(to: "heic", command: command, snapshot: snapshot, taskID: taskID)
            }
        case "convertJPG":
            return make("正在转为 JPG…", "Converting to JPG…", "photo.on.rectangle.angled") { model, taskID in
                model.convertImages(to: "jpg", command: command, snapshot: snapshot, taskID: taskID)
            }
        case "convertPNG":
            return make("正在转为 PNG…", "Converting to PNG…", "photo.on.rectangle.angled") { model, taskID in
                model.convertImages(to: "png", command: command, snapshot: snapshot, taskID: taskID)
            }
        case "convertICNS":
            return make("正在生成 ICNS…", "Generating ICNS…", "app.badge") { model, taskID in
                model.convertImages(to: "icns", command: command, snapshot: snapshot, taskID: taskID)
            }
        case "convertMacIconset":
            return make("正在生成 Mac 图标集…", "Generating Mac iconset…", "square.grid.2x2") { model, taskID in
                model.convertImages(to: "iconset", command: command, snapshot: snapshot, taskID: taskID)
            }
        case "convertIOSIconset":
            return make("正在生成 iOS 图标集…", "Generating iOS iconset…", "square.grid.3x3") { model, taskID in
                model.convertImages(to: "appiconset", command: command, snapshot: snapshot, taskID: taskID)
            }
        case "compressZip":
            return make("正在压缩为 ZIP…", "Compressing to ZIP…", "archivebox.fill") { model, taskID in
                model.compressToZip(command, deleteOriginal: false, snapshot: snapshot, taskID: taskID)
            }
        case "compressZipDelete":
            return make("正在压缩为 ZIP…", "Compressing to ZIP…", "archivebox.fill") { model, taskID in
                model.compressToZip(command, deleteOriginal: true, snapshot: snapshot, taskID: taskID)
            }
        case "compress7z":
            return make("正在压缩为 7z…", "Compressing to 7z…", "archivebox.fill") { model, taskID in
                model.compressTo7z(command, deleteOriginal: false, snapshot: snapshot, taskID: taskID)
            }
        case "compress7zDelete":
            return make("正在压缩为 7z…", "Compressing to 7z…", "archivebox.fill") { model, taskID in
                model.compressTo7z(command, deleteOriginal: true, snapshot: snapshot, taskID: taskID)
            }
        case "compressTarGz":
            return make("正在压缩为 tar.gz…", "Compressing to tar.gz…", "archivebox.fill") { model, taskID in
                model.compressToTarGz(command, snapshot: snapshot, taskID: taskID)
            }
        case "compressSeparateZip":
            return make("正在批量压缩为 ZIP…", "Compressing each to ZIP…", "archivebox.fill") { model, taskID in
                model.compressToSeparateZips(command, snapshot: snapshot, taskID: taskID)
            }
        case "compressSeparate7z":
            return make("正在批量压缩为 7z…", "Compressing each to 7z…", "archivebox.fill") { model, taskID in
                model.compressToSeparate7z(command, snapshot: snapshot, taskID: taskID)
            }
        case "decompressHere":
            return make("正在解压…", "Extracting…", "archivebox") { model, taskID in
                model.decompressArchives(command, forceSubfolder: false, deleteOriginal: false, snapshot: snapshot, taskID: taskID)
            }
        case "decompressToFolder":
            return make("正在解压…", "Extracting…", "archivebox") { model, taskID in
                model.decompressArchives(command, forceSubfolder: true, deleteOriginal: false, snapshot: snapshot, taskID: taskID)
            }
        case "decompressHereDelete":
            return make("正在解压…", "Extracting…", "archivebox") { model, taskID in
                model.decompressArchives(command, forceSubfolder: false, deleteOriginal: true, snapshot: snapshot, taskID: taskID)
            }
        case "decompressToFolderDelete":
            return make("正在解压…", "Extracting…", "archivebox") { model, taskID in
                model.decompressArchives(command, forceSubfolder: true, deleteOriginal: true, snapshot: snapshot, taskID: taskID)
            }
        default:
            return nil
        }
    }

    // 仅非修改类启动器（打开目录/终端/外部 App）走并发队列；图标、锁、扩展名、隐藏等状态变更走串行队列避免竞态
    private func shouldRunConcurrently(_ command: PendingCommand) -> Bool {
        switch command.action {
        case .openDirectory, .openCustomApp:
            return true
        case .toolbox:
            guard let key = command.toolboxKey else { return false }
            if key == "terminal" {
                return true
            }
            if let desc = ToolboxCatalog.descriptor(for: key),
               desc.appBundleID != nil || desc.appName != nil {
                return true
            }
            return false
        default:
            return false
        }
    }

    private func dispatchCommand(_ command: PendingCommand, snapshot: RightyConfig, onCommandQueue: Bool) {
        if let spec = heavyTaskSpec(for: command, snapshot: snapshot) {
            enqueueHeavyTask(label: spec.label, detail: spec.detail, systemImage: spec.systemImage, work: spec.work)
            return
        }
        if shouldRunConcurrently(command) {
            subprocessCommandQueue.async { [weak self] in
                self?.execute(command, snapshot: snapshot)
            }
            return
        }
        if onCommandQueue {
            execute(command, snapshot: snapshot)
        } else {
            commandQueue.async { [weak self] in
                self?.execute(command, snapshot: snapshot)
            }
        }
    }

    private func processPendingCommands() {
        let snapshot = currentConfigSnapshot()
        commandQueue.async { [weak self] in
            guard let self else { return }
            let commands = ConfigStore.drainCommands()
            guard !commands.isEmpty else { return }
            // 收到来自访达扩展的真实命令，说明扩展已在访达中正常生效
            DispatchQueue.main.async {
                if self.extensionNeedsRestart {
                    self.extensionNeedsRestart = false
                    UserDefaults.standard.set(false, forKey: self.extensionNeedsRestartKey)
                }
            }
            for command in commands {
                self.dispatchCommand(command, snapshot: snapshot, onCommandQueue: true)
            }
        }
    }

    private func execute(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        switch command.action {
        case .openDirectory:
            guard let rawPath = command.path, !rawPath.isEmpty else { return }
            let path = MenuModelBuilder.expandTildePath(rawPath)
            guard FileManager.default.fileExists(atPath: path) else {
                AppLog.write("打开目录失败: 目录不存在 path=\(path)")
                showErrorAlert(
                    title: L10n.t("无法打开目录", "Unable to Open Folder", lang: lang),
                    message: L10n.t("目标目录不存在或外置磁盘尚未挂载：\n\(path)", "Target folder does not exist or the external disk is not mounted:\n\(path)", lang: lang)
                )
                return
            }
            let result = Shell.run("/usr/bin/open", [path], timeout: 20, lang: lang)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("打开目录: path=\(path) status=\(result.status) out=\(output)")
            if result.status != 0 {
                showErrorAlert(
                    title: L10n.t("无法打开目录", "Unable to Open Folder", lang: lang),
                    message: output.isEmpty ? path : output
                )
            }

        case .createFile:
            guard let directory = resolveWorkDirectory(command) else {
                AppLog.write("新建文件失败: 无法确定目录 selected=\(AppLog.summarize(paths: command.selectedPaths ?? [])) targeted=\(command.targetedPath ?? "nil")")
                showAutomationPermissionAlert(appName: L10n.t("访达", "Finder", lang: lang), lang: lang)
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
                showAutomationPermissionAlert(appName: L10n.t("访达", "Finder", lang: lang), lang: lang)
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
        if let spec = heavyTaskSpec(for: command, snapshot: snapshot) {
            enqueueHeavyTask(label: spec.label, detail: spec.detail, systemImage: spec.systemImage, work: spec.work)
            return
        }
        switch key {
        case "fileInfo": showFileInfo(command, snapshot: snapshot)
        case "shortcutDesktop": makeDesktopShortcuts(command, snapshot: snapshot)
        case "airDrop": shareViaAirDrop(command, snapshot: snapshot)
        case "copyName": copyFileNames(command, snapshot: snapshot)
        case "newFolderByName": createFoldersByFileName(command, snapshot: snapshot)
        case "dissolveFolder": dissolveFolders(command, snapshot: snapshot)
        case "cut": cutFilesWithState(command, snapshot: snapshot)
        case "copyPath": copyPath(command, snapshot: snapshot)
        case "addCommonDir": addCommonDirectory(command, snapshot: snapshot)
        case "permanentDelete": confirmAndDelete(command, snapshot: snapshot)
        case "toggleLock": toggleLock(command, snapshot: snapshot)
        case "toggleFileExtension": toggleFileExtensions(command, snapshot: snapshot)
        case "hideAll": setAllHidden(true, command: command, snapshot: snapshot)
        case "unhideAll": setAllHidden(false, command: command, snapshot: snapshot)
        case "hideSelected": setSelectedHidden(true, command: command, snapshot: snapshot)
        case "unhideSelected": setSelectedHidden(false, command: command, snapshot: snapshot)
        case "setAsWallpaper": setAsWallpaper(command, snapshot: snapshot)
        case "printFiles": printSelectedFiles(command, snapshot: snapshot)
        case "fixGarbledFilename": fixGarbledFilenames(command, snapshot: snapshot)
        case "generateQRCode": showQRCode(command, snapshot: snapshot)
        case "terminal": openTerminal(command, snapshot: snapshot)
        case "compressEncrypted": compressEncrypted(command, snapshot: snapshot)
        default:
            AppLog.write("工具箱: 未实现的动作 \(key)")
        }
    }

    // MARK: - 路径与目录解析

    func selectedURLs(_ command: PendingCommand) -> [URL] {
        guard command.isContainer != true else { return [] }
        return (command.selectedPaths ?? [])
            .filter { ConfigStore.entryExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    func resolveContainingDirectory(_ command: PendingCommand) -> URL? {
        if let target = command.targetedPath, ConfigStore.entryExists(atPath: target) {
            let url = URL(fileURLWithPath: target)
            if let folder = MenuModelBuilder.resolvedFolderURL(for: url) {
                return folder
            }
            if ToolboxCatalog.isDirectoryURL(url) {
                return url
            }
        }
        if let first = command.selectedPaths?.first, ConfigStore.entryExists(atPath: first) {
            let url = URL(fileURLWithPath: first)
            if let folder = MenuModelBuilder.resolvedFolderURL(for: url) {
                return folder
            }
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
            // 普通文件夹及指向普通文件夹的符号链接/访达替身均解析到目标目录；.app/.pages 等包目录取其父目录避免破坏包签名
            if let folder = MenuModelBuilder.resolvedFolderURL(for: url) {
                return folder
            }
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
        let enabled = FIFinderSyncController.isExtensionEnabled
        let apply = {
            if self.extensionEnabled != enabled {
                self.extensionEnabled = enabled
            }
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    func enableExtension(restartFinder: Bool = true) {
        guard !isExtensionBusy else { return }
        isExtensionBusy = true
        let appex = extensionBundlePath
        let fingerprint = currentExtensionFingerprint()
        let bundleID = extensionBundleID
        let lang = config.language
        DispatchQueue.global().async {
            _ = Shell.run("/usr/bin/pluginkit", ["-a", appex], timeout: 15)
            let use = Shell.run("/usr/bin/pluginkit", ["-e", "use", "-i", bundleID], timeout: 15)
            let ok = use.status == 0
            AppLog.write("启用扩展: status=\(use.status) out=\(use.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            if ok && restartFinder {
                _ = Shell.run("/usr/bin/killall", ["Finder"], timeout: 10)
            }
            DispatchQueue.main.async {
                self.isExtensionBusy = false
                if ok {
                    UserDefaults.standard.set(appex, forKey: "lastRegisteredExtensionPath")
                    UserDefaults.standard.set(fingerprint, forKey: self.extensionFingerprintKey)
                    UserDefaults.standard.set(true, forKey: self.extensionEnabledKey)
                    if restartFinder {
                        UserDefaults.standard.set(false, forKey: self.extensionNeedsRestartKey)
                        self.extensionNeedsRestart = false
                    } else {
                        UserDefaults.standard.set(true, forKey: self.extensionNeedsRestartKey)
                        self.extensionNeedsRestart = true
                    }
                }
                self.refreshExtensionState()
                let output = use.output.trimmingCharacters(in: .whitespacesAndNewlines)
                self.lastMessage = ok
                    ? (output.isEmpty ? L10n.t("已启用访达扩展。", "Finder extension enabled.", lang: lang) : output)
                    : (output.isEmpty ? L10n.t("启用失败，请查看日志。", "Failed to enable extension. Check log.txt.", lang: lang) : output)
            }
        }
    }

    func disableExtension() {
        guard !isExtensionBusy else { return }
        isExtensionBusy = true
        let bundleID = extensionBundleID
        let lang = config.language
        DispatchQueue.global().async {
            let result = Shell.run("/usr/bin/pluginkit", ["-e", "ignore", "-i", bundleID], timeout: 15)
            let ok = result.status == 0
            AppLog.write("停用扩展: status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            DispatchQueue.main.async {
                self.isExtensionBusy = false
                if ok {
                    UserDefaults.standard.set(false, forKey: self.extensionEnabledKey)
                    UserDefaults.standard.set(true, forKey: self.extensionNeedsRestartKey)
                    self.extensionEnabled = false
                    self.extensionNeedsRestart = true
                    self.showHUD(
                        L10n.t("已停用访达扩展，重启访达后生效", "Extension disabled — restart Finder to apply", lang: lang),
                        systemImage: "pause.circle.fill",
                        style: .warning,
                        duration: 2.6,
                        snapshot: self.config
                    )
                } else {
                    self.refreshExtensionState()
                }
                let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                self.lastMessage = ok
                    ? (output.isEmpty ? L10n.t("已停用访达扩展，重启访达后完全生效。", "Extension disabled. Restart Finder to apply.", lang: lang) : output)
                    : (output.isEmpty ? L10n.t("停用失败，请查看日志。", "Failed to disable extension. Check log.txt.", lang: lang) : output)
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
                if self.extensionNeedsRestart {
                    self.extensionNeedsRestart = false
                    UserDefaults.standard.set(false, forKey: self.extensionNeedsRestartKey)
                }
                self.refreshExtensionState()
            }
        }
    }

    // MARK: - 设置页配置管理辅助

    func addBlacklistDirectoriesViaPanel() {
        let lang = config.language
        let panel = NSOpenPanel()
        applyAppearance(to: panel)
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.t("加入黑名单", "Ignore", lang: lang)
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
        let lang = config.language
        let panel = NSOpenPanel()
        applyAppearance(to: panel)
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.t("添加", "Add", lang: lang)
        guard panel.runModal() == .OK else { return }
        var next = config.commonDirs
        var existing = Set(next.map { MenuModelBuilder.normalizedPath($0.path).lowercased() })
        var changed = false
        for url in panel.urls {
            UIAssetCache.shared.evictFileExists(forPath: url.path)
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
        let lang = config.language
        let panel = NSOpenPanel()
        applyAppearance(to: panel)
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = L10n.t("添加", "Add", lang: lang)
        guard panel.runModal() == .OK else { return }
        var next = isMove ? config.moveToDirs : config.copyToDirs
        var existing = Set(next.map { MenuModelBuilder.normalizedPath($0.path).lowercased() })
        var changed = false
        for url in panel.urls {
            UIAssetCache.shared.evictFileExists(forPath: url.path)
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
        let lang = config.language
        let panel = NSOpenPanel()
        applyAppearance(to: panel)
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .icns]
        panel.prompt = L10n.t("导入图标", "Import", lang: lang)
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
                guard let pngData = self.renderSquareIconPNG(fromURL: url, size: 512) else {
                    failures.append(L10n.t("无法解析图片：\(url.lastPathComponent)", "Could not read image: \(url.lastPathComponent)", lang: lang))
                    continue
                }
                let key = "custom-\(UUID().uuidString)"
                let dest = dir.appendingPathComponent("\(key).png")
                do {
                    try pngData.write(to: dest, options: .atomic)
                    let name = url.deletingPathExtension().lastPathComponent
                    imported.append(FolderIconItem(
                        key: key,
                        name: name.isEmpty ? L10n.t("自定义图标", "Custom Icon", lang: lang) : name,
                        imagePath: dest.path,
                        enabled: true
                    ))
                } catch {
                    failures.append(L10n.t("保存 \(url.lastPathComponent) 失败：\(error.localizedDescription)", "Failed to save \(url.lastPathComponent): \(error.localizedDescription)", lang: lang))
                }
            }
            DispatchQueue.main.async {
                if !imported.isEmpty {
                    self.config.folderIcons.append(contentsOf: imported)
                    self.assetRefreshToken &+= 1
                }
                if !failures.isEmpty {
                    self.showErrorAlert(title: L10n.t("导入图标失败", "Failed to Import Icons", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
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
        let expanded = MenuModelBuilder.expandTildePath(imagePath)
        let resolved = URL(fileURLWithPath: expanded).resolvingSymlinksInPath().standardizedFileURL.path
        guard resolved.hasPrefix(rootPrefix) else { return }
        try? FileManager.default.removeItem(atPath: resolved)
    }

    func addCustomOpenAppViaPanel() {
        let lang = config.language
        let panel = NSOpenPanel()
        applyAppearance(to: panel)
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.applicationBundle]
        panel.prompt = L10n.t("添加应用", "Add App", lang: lang)
        guard panel.runModal() == .OK else { return }

        var next = config.customOpenApps
        var changed = false
        for url in panel.urls {
            UIAssetCache.shared.evictFileExists(forPath: url.path)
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
                name: L10n.t("进入 \(displayName)", "Open in \(displayName)", lang: lang),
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
    func addFileType(name: String? = nil, ext: String = "new", templatePath: String? = nil) -> UUID {
        let cleanExt = NewFileType.normalizeExt(ext)
        let finalExt = cleanExt.isEmpty ? "new" : cleanExt
        let finalName: String = {
            let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
            return L10n.t("自定义 (.\(finalExt))", "Custom (.\(finalExt))", lang: config.language)
        }()
        if let templatePath, !templatePath.isEmpty, !templatePath.hasPrefix("builtin:") {
            UIAssetCache.shared.evictFileExists(forPath: templatePath)
        }
        let item = NewFileType(name: finalName, ext: finalExt, templatePath: templatePath)
        config.newFileTypes.append(item)
        return item.id
    }

    func restoreBuiltinTemplate(for id: UUID, templatePath: String) {
        if let index = config.newFileTypes.firstIndex(where: { $0.id == id }) {
            config.newFileTypes[index].templatePath = templatePath
        }
    }

    func removeFileType(id: UUID) {
        config.newFileTypes.removeAll { $0.id == id }
    }

    func pickTemplate(for id: UUID) {
        let lang = config.language
        let panel = NSOpenPanel()
        applyAppearance(to: panel)
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = L10n.t("选择模板", "Choose Template", lang: lang)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        UIAssetCache.shared.evictFileExists(forPath: url.path)
        if let index = config.newFileTypes.firstIndex(where: { $0.id == id }) {
            config.newFileTypes[index].templatePath = url.path
        }
    }

    func clearTemplate(for id: UUID) {
        if let index = config.newFileTypes.firstIndex(where: { $0.id == id }) {
            config.newFileTypes[index].templatePath = nil
        }
    }

    func exportConfigViaPanel() {
        NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
        let lang = config.language
        let panel = NSSavePanel()
        applyAppearance(to: panel)
        panel.title = L10n.t("导出配置", "Export Configuration", lang: lang)
        panel.nameFieldStringValue = "righty-config.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(config)
            try data.write(to: url, options: .atomic)
            showHUD(L10n.t("已导出配置", "Configuration Exported", lang: lang))
        } catch {
            showErrorAlert(
                title: L10n.t("导出配置失败", "Export Failed", lang: lang),
                message: error.localizedDescription
            )
        }
    }

    func importConfigViaPanel() {
        NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
        let lang = config.language
        let panel = NSOpenPanel()
        applyAppearance(to: panel)
        panel.title = L10n.t("导入配置", "Import Configuration", lang: lang)
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let imported = try ConfigStore.validateAndDecode(data, lang: lang)
            let alert = NSAlert()
            applyAppearance(to: alert)
            alert.alertStyle = .warning
            alert.messageText = L10n.t("确认导入配置", "Replace Current Configuration?", lang: lang)
            alert.informativeText = L10n.t(
                "当前设置将被替换为「\(url.lastPathComponent)」中的配置，确定继续吗？",
                "Your current settings will be replaced with \"\(url.lastPathComponent)\". Continue?",
                lang: lang
            )
            alert.addButton(withTitle: L10n.t("导入", "Import", lang: lang))
            alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            if config != imported {
                config = imported
                flushPendingConfigSave()
            } else {
                ConfigStore.save(imported)
            }
            postConfigChangedNotification()
            UIAssetCache.shared.invalidateDynamicStatus()
            prewarmAssetsAndNotify(config: imported)
            let missingItems = Self.collectMissingImportedResources(in: imported)
            if missingItems.isEmpty {
                showHUD(L10n.t("已导入配置", "Configuration Imported", lang: imported.language))
            } else {
                let importLang = imported.language
                let infoAlert = NSAlert()
                applyAppearance(to: infoAlert, mode: imported.appearance)
                infoAlert.alertStyle = .informational
                infoAlert.messageText = L10n.t(
                    "已导入配置（部分本机路径不存在）",
                    "Configuration Imported (Some Paths Missing)",
                    lang: importLang
                )
                var lines = missingItems.prefix(6).map { "• \($0)" }
                if missingItems.count > 6 {
                    lines.append(L10n.t("…另有 \(missingItems.count - 6) 项", "…and \(missingItems.count - 6) more", lang: importLang))
                }
                infoAlert.informativeText = L10n.t(
                    "以下导入的目录、模板、自定义图标或应用在当前 Mac 上不存在，可在对应设置页重新指定或移除：\n\n\(lines.joined(separator: "\n"))",
                    "The following imported folders, templates, custom icons, or apps do not exist on this Mac. You can re-link or remove them in Settings:\n\n\(lines.joined(separator: "\n"))",
                    lang: importLang
                )
                infoAlert.addButton(withTitle: L10n.t("好", "OK", lang: importLang))
                NSApp.activate(ignoringOtherApps: true)
                infoAlert.runModal()
            }
        } catch {
            showErrorAlert(
                title: L10n.t("导入配置失败", "Import Failed", lang: lang),
                message: error.localizedDescription
            )
        }
    }

    private static func collectMissingImportedResources(in config: RightyConfig) -> [String] {
        let fm = FileManager.default
        var missing: [String] = []
        var seen = Set<String>()
        func recordIfMissing(_ rawPath: String) {
            let expanded = MenuModelBuilder.expandTildePath(rawPath)
            guard !expanded.isEmpty, !fm.fileExists(atPath: expanded) else { return }
            if seen.insert(expanded).inserted {
                missing.append(rawPath)
            }
        }
        for dir in config.commonDirs + config.copyToDirs + config.moveToDirs {
            recordIfMissing(dir.path)
        }
        for type in config.newFileTypes {
            if let tpl = type.templatePath, !tpl.isEmpty, !tpl.hasPrefix("builtin:") {
                recordIfMissing(tpl)
            }
        }
        for icon in config.folderIcons where !icon.isBuiltin {
            recordIfMissing(icon.imagePath)
        }
        for app in config.customOpenApps where !app.appPath.isEmpty {
            recordIfMissing(app.appPath)
        }
        return missing
    }

    func checkForUpdates(presentAlert: Bool = false) {
        guard !isCheckingUpdate else { return }
        let lang = config.language
        isCheckingUpdate = true
        updateStatus = nil
        UpdateChecker.checkLatest(currentVersion: rightyVersion, lang: lang) { [weak self] result in
            guard let self else { return }
            self.isCheckingUpdate = false
            self.updateStatus = result
            guard presentAlert else { return }
            let alert = NSAlert()
            self.applyAppearance(to: alert)
            switch result {
            case .upToDate(let ver):
                alert.alertStyle = .informational
                alert.messageText = L10n.t("已是最新版本", "You're Up to Date", lang: lang)
                alert.informativeText = L10n.t("当前小右键 v\(ver) 已是最新发布版本。", "Righty v\(ver) is the latest release.", lang: lang)
                alert.addButton(withTitle: L10n.t("好", "OK", lang: lang))
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
            case .updateAvailable(let ver, let urlStr):
                alert.alertStyle = .informational
                alert.messageText = L10n.t("发现新版本 \(ver)", "Update Available: \(ver)", lang: lang)
                alert.informativeText = L10n.t("当前版本为 v\(rightyVersion)，是否前往 GitHub Releases 下载更新？", "You are running v\(rightyVersion). Open GitHub Releases to download?", lang: lang)
                alert.addButton(withTitle: L10n.t("前往下载", "Open Releases", lang: lang))
                alert.addButton(withTitle: L10n.t("稍后", "Later", lang: lang))
                NSApp.activate(ignoringOtherApps: true)
                if alert.runModal() == .alertFirstButtonReturn {
                    openExternal(urlStr)
                }
            case .failed(let msg):
                self.showErrorAlert(title: L10n.t("检查更新失败", "Update Check Failed", lang: lang), message: msg)
            }
        }
    }

    // 限幅缩略图解码（兼容多帧 .icns 挑最大帧 + 修正 EXIF 方向 + 防止像素炸弹 OOM）
    private func renderSquareIconPNG(fromURL url: URL, size: Int) -> Data? {
        var decodedCG: CGImage?
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
            let count = CGImageSourceGetCount(src)
            var bestIndex = 0
            if count > 1 {
                var bestArea = 0
                for idx in 0..<count {
                    if let props = CGImageSourceCopyPropertiesAtIndex(src, idx, nil) as? [CFString: Any],
                       let w = props[kCGImagePropertyPixelWidth] as? Int,
                       let h = props[kCGImagePropertyPixelHeight] as? Int {
                        let area = w * h
                        if area > bestArea {
                            bestArea = area
                            bestIndex = idx
                        }
                    }
                }
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: size,
            ]
            decodedCG = CGImageSourceCreateThumbnailAtIndex(src, bestIndex, options as CFDictionary)
        }
        if decodedCG == nil, let image = NSImage(contentsOf: url) {
            var proposed = NSRect(x: 0, y: 0, width: size, height: size)
            decodedCG = image.cgImage(forProposedRect: &proposed, context: nil, hints: nil)
        }
        guard let cg = decodedCG, cg.width > 0, cg.height > 0 else {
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

// 非阻塞式错误/权限提示浮窗（永不阻塞主线程或 CommandWatcher，支持队列合并、Esc/Return 快捷键）
final class NonModalAlertPresenter: NSObject, NSWindowDelegate {
    static let shared = NonModalAlertPresenter()

    private struct AlertPayload {
        let title: String
        let message: String
        let primaryButton: (title: String, action: () -> Void)?
        let dismissTitle: String
        let appearance: AppAppearance
    }

    private var activePanel: NSPanel?
    private var currentKey: String?
    private var queue: [AlertPayload] = []
    private var currentAppearance: AppAppearance = .system
    private let maxQueuedAlerts = 6

    private override init() {
        super.init()
    }

    func applyAppearance(_ mode: AppAppearance) {
        DispatchQueue.main.async {
            self.currentAppearance = mode
            self.activePanel?.appearance = RightyAppDelegate.nsAppearance(for: mode)
        }
    }

    func show(
        title: String,
        message: String,
        primaryButton: (title: String, action: () -> Void)?,
        dismissTitle: String,
        appearance: AppAppearance
    ) {
        DispatchQueue.main.async {
            self.currentAppearance = appearance
            let key = "\(title)\u{0}\(message)"
            if self.currentKey == key || self.queue.contains(where: { "\($0.title)\u{0}\($0.message)" == key }) {
                self.activePanel?.orderFrontRegardless()
                return
            }
            let payload = AlertPayload(
                title: title,
                message: message,
                primaryButton: primaryButton,
                dismissTitle: dismissTitle,
                appearance: appearance
            )
            if self.activePanel == nil {
                self.present(payload)
            } else if self.queue.count < self.maxQueuedAlerts {
                self.queue.append(payload)
            }
        }
    }

    private func present(_ payload: AlertPayload) {
        currentKey = "\(payload.title)\u{0}\(payload.message)"
        let view = NonModalAlertView(
            title: payload.title,
            message: payload.message,
            primaryTitle: payload.primaryButton?.title,
            dismissTitle: payload.dismissTitle,
            onPrimary: { [weak self] in
                let action = payload.primaryButton?.action
                self?.dismissActive()
                action?()
            },
            onDismiss: { [weak self] in
                self?.dismissActive()
            }
        )
        let hosting = NSHostingController(rootView: view)
        let panel = NSPanel(contentViewController: hosting)
        panel.title = ""
        panel.styleMask = [.titled, .closable, .fullSizeContentView]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isOpaque = true
        panel.backgroundColor = .windowBackgroundColor
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.delegate = self
        panel.appearance = RightyAppDelegate.nsAppearance(for: currentAppearance)
        let fitting = hosting.view.fittingSize
        let width: CGFloat = 420
        let height = min(max(fitting.height, 176), 340)
        panel.setContentSize(NSSize(width: width, height: height))
        panel.center()
        panel.layoutIfNeeded()
        OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: panel.contentView)

        activePanel = panel
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func dismissActive() {
        guard let panel = activePanel else { return }
        panel.delegate = nil
        panel.orderOut(nil)
        panel.close()
        activePanel = nil
        currentKey = nil
        if !queue.isEmpty {
            let next = queue.removeFirst()
            present(next)
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let closed = notification.object as? NSPanel, closed === activePanel else { return }
        closed.delegate = nil
        activePanel = nil
        currentKey = nil
        if !queue.isEmpty {
            let next = queue.removeFirst()
            present(next)
        }
    }
}

private struct NonModalAlertView: View {
    let title: String
    let message: String
    let primaryTitle: String?
    let dismissTitle: String
    let onPrimary: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            LiquidGlassCanvasBackground()

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(UI.orange.opacity(0.16))
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(UI.orange)
                    }
                    .frame(width: 34, height: 34)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(title)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(UI.text)
                            .fixedSize(horizontal: false, vertical: true)

                        ScrollView(.vertical) {
                            Text(message)
                                .font(.system(size: 12.5))
                                .foregroundStyle(UI.secondary)
                                .lineSpacing(2.5)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxHeight: 170)
                    }
                }

                HStack(spacing: 8) {
                    Spacer()
                    if let primaryTitle {
                        GlassButton(title: dismissTitle, action: onDismiss)
                            .keyboardShortcut(.cancelAction)
                        GlassButton(title: primaryTitle, role: .primary, action: onPrimary)
                            .keyboardShortcut(.defaultAction)
                    } else {
                        GlassButton(title: dismissTitle, role: .primary, action: onDismiss)
                            .keyboardShortcut(.defaultAction)
                            .background(
                                Button("", action: onDismiss)
                                    .keyboardShortcut(.cancelAction)
                                    .frame(width: 0, height: 0)
                                    .opacity(0)
                                    .accessibilityHidden(true)
                            )
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 26)
            .padding(.bottom, 18)
        }
        .frame(width: 420)
    }
}
