import AppKit
import Carbon
import Combine
import Darwin
import ServiceManagement
import SwiftUI

@main
enum RightyMain {
    static func main() {
        // 忽略 SIGPIPE，防止子进程提前退出导致写管道时终止主程序
        signal(SIGPIPE, SIG_IGN)
        let app = NSApplication.shared
        let delegate = RightyAppDelegate()
        app.delegate = delegate
        app.run()
    }
}

final class RightyAppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var model: AppModel!
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var mainWindow: NSWindow?
    private var cancellables: Set<AnyCancellable> = []
    private var currentAppearanceMode: AppAppearance = .system
    private var isStatusMenuOpen = false
    private var lastStatusIconBusy: Bool?
    private var reopenObserver: NSObjectProtocol?
    private var powerOffObserver: NSObjectProtocol?
    private var isTerminatingDueToPowerOff = false
    private var isDuplicateInstance = false
    private var singleInstanceLockFD: Int32 = -1

    private let hasCompletedInitialLaunchKey = "hasCompletedInitialLaunch"
    private let didQuitIntentionallyKey = "didQuitIntentionally"

    deinit {
        releaseSingleInstanceLock()
        if let obs = reopenObserver {
            DistributedNotificationCenter.default().removeObserver(obs)
        }
        if let obs = powerOffObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    private func acquireSingleInstanceLock() -> Bool {
        let dirURL = ConfigStore.directoryURL
        try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        let lockPath = dirURL.appendingPathComponent(".righty.lock").path
        let fd = open(lockPath, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        if fd >= 0 {
            if flock(fd, LOCK_EX | LOCK_NB) == 0 {
                singleInstanceLockFD = fd
                return true
            }
            let err = errno
            close(fd)
            if err == EWOULDBLOCK || err == EAGAIN {
                return false
            }
        }
        // 极端情况下锁文件不可用，退回确定性最小 PID 仲裁，避免并发双启互杀
        let myPID = ProcessInfo.processInfo.processIdentifier
        let bundleID = Bundle.main.bundleIdentifier ?? ConfigStore.mainAppBundleID
        let olderRunning = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .contains { $0.processIdentifier != myPID && !$0.isTerminated && $0.processIdentifier < myPID }
        return !olderRunning
    }

    private func releaseSingleInstanceLock() {
        if singleInstanceLockFD >= 0 {
            _ = flock(singleInstanceLockFD, LOCK_UN)
            close(singleInstanceLockFD)
            singleInstanceLockFD = -1
        }
    }

    // MARK: - App 生命周期

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 单实例保护：通过内核 flock 原子仲裁（避免并发双启互杀），重复进程转发 --section 并唤起现有实例后退出
        if !acquireSingleInstanceLock() {
            isDuplicateInstance = true
            let myPID = ProcessInfo.processInfo.processIdentifier
            let bundleID = Bundle.main.bundleIdentifier ?? ConfigStore.mainAppBundleID
            let existing = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .first { $0.processIdentifier != myPID && !$0.isTerminated }
            if !ProcessInfo.processInfo.arguments.contains("--background") {
                existing?.activate(options: [.activateAllWindows])
                DistributedNotificationCenter.default().postNotificationName(
                    .rightyReopenMainWindow,
                    object: requestedSectionFromArguments()?.rawValue,
                    userInfo: nil,
                    deliverImmediately: true
                )
            }
            NSApp.terminate(nil)
            return
        }

        powerOffObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isTerminatingDueToPowerOff = true
        }

        model = AppModel()

        reopenObserver = DistributedNotificationCenter.default().addObserver(
            forName: .rightyReopenMainWindow,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self, self.model != nil else { return }
            if let raw = note.object as? String,
               let target = SidebarSection(rawValue: raw) {
                self.model.requestedSection = target
            }
            self.showMainWindow()
        }

        NSApp.servicesProvider = self
        setupMainMenu()
        setupStatusItem()

        // 监听「显示菜单栏图标」与「外观模式」设置
        model.$config
            .map(\.showMenuBarIcon)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] visible in
                self?.statusItem?.isVisible = visible
            }
            .store(in: &cancellables)

        model.$config
            .map(\.appearance)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] appearance in
                self?.applyAppearance(appearance)
            }
            .store(in: &cancellables)
        applyAppearance(model.config.appearance)

        model.$config
            .map(\.language)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] lang in
                self?.applyLanguage(lang)
            }
            .store(in: &cancellables)

        model.$extensionEnabled
            .combineLatest(model.$extensionNeedsRestart)
            .removeDuplicates { $0 == $1 }
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, !self.isStatusMenuOpen else { return }
                self.rebuildStatusMenu()
            }
            .store(in: &cancellables)

        model.$activeBackgroundTasks
            .receive(on: RunLoop.main)
            .sink { [weak self] tasks in
                guard let self else { return }
                self.updateStatusItemAppearance(activeTasks: tasks)
                TaskProgressWindowPresenter.shared.update(
                    tasks: tasks,
                    appearance: self.currentAppearanceMode,
                    language: self.model.config.language,
                    onCancel: { [weak self] id in self?.model.cancelBackgroundTask(id) },
                    onCancelAll: { [weak self] in self?.model.cancelAllBackgroundTasks() },
                    onRefreshStagingSizes: { [weak self] in self?.model.refreshBackgroundTaskWrittenBytes() }
                )
                if !self.isStatusMenuOpen {
                    self.rebuildStatusMenu()
                }
            }
            .store(in: &cancellables)

        // 登录项自启或由访达扩展拉起（--background）时只驻留菜单栏，不弹设置窗口
        let isBackgroundLaunch = ProcessInfo.processInfo.arguments.contains("--background")
        let launchSilently = shouldLaunchSilently()
        if !isBackgroundLaunch {
            UserDefaults.standard.set(false, forKey: didQuitIntentionallyKey)
        }
        if !launchSilently {
            UserDefaults.standard.set(true, forKey: hasCompletedInitialLaunchKey)
            showMainWindow()
        }
        if model.isRunningFromTranslocatedOrDMG && !isBackgroundLaunch {
            DispatchQueue.main.async { [weak self] in
                self?.presentMoveToApplicationsPrompt()
            }
        }
    }

    private func presentMoveToApplicationsPrompt() {
        let lang = model.config.language
        let alert = NSAlert()
        Self.applyAppearance(currentAppearanceMode, to: alert)
        alert.alertStyle = .warning
        alert.messageText = L10n.t(
            "请将小右键移至「应用程序」文件夹",
            "Move Righty to the Applications Folder",
            lang: lang
        )
        alert.informativeText = L10n.t(
            "当前正从磁盘镜像（DMG）或系统临时隔离目录运行。直接在此位置运行会导致访达扩展与开机自启在重启或推出镜像后失效。\n\n请退出后将 Righty.app 拖入「/Applications（应用程序）」再打开。",
            "Righty is currently running from a disk image (DMG) or App Translocation temporary folder. Running from here prevents the Finder extension and Launch at Login from persisting.\n\nPlease move Righty.app into /Applications and launch it from there.",
            lang: lang
        )
        alert.addButton(withTitle: L10n.t("打开「应用程序」", "Open Applications", lang: lang))
        alert.addButton(withTitle: L10n.t("稍后", "Later", lang: lang))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications", isDirectory: true))
        }
    }

    private func shouldLaunchSilently() -> Bool {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--background") {
            return true
        }
        if args.contains("--section") {
            return false
        }
        // 从挂载 DMG 或 App Translocation 临时路径运行时务必展示窗口与迁移提示，避免静默卡死
        if model.isRunningFromTranslocatedOrDMG {
            return false
        }
        // 首次启动务必弹出主窗口完成初始引导
        let completedInitial = UserDefaults.standard.bool(forKey: hasCompletedInitialLaunchKey)
        if !completedInitial {
            return false
        }
        // 检测 macOS 登录项静默启动标志（keyAELaunchedAsLogInItem）
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == AEEventID(kAEOpenApplication),
           let prop = event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData)),
           prop.enumCodeValue == DescType(keyAELaunchedAsLogInItem) {
            return true
        }
        // macOS 13+ SMAppService.mainApp 登录自启经常不附带 keyAELaunchedAsLogInItem：
        // 仅在刚开机不久（uptime < 180s）、已开启开机自启、非用户手动退出且菜单栏图标可见时静默驻留，
        // 避免崩溃、killall 或升级覆盖安装后手动点击 Righty.app 打不开设置窗口
        let didQuitIntentionally = UserDefaults.standard.bool(forKey: didQuitIntentionallyKey)
        if SMAppService.mainApp.status == .enabled,
           !didQuitIntentionally,
           model.config.showMenuBarIcon,
           ProcessInfo.processInfo.systemUptime < 180 {
            return true
        }
        return false
    }

    // 关掉主窗口后留在顶部菜单栏，继续响应访达右键
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // 即使隐藏了菜单栏图标或关闭了窗口，再次打开 Righty.app 也能直接唤起主设置窗口
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return true
    }

    // 有在途后台任务时退出前确认，防止误按 ⌘Q 强杀大文件移动/压缩解压
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isDuplicateInstance,
              !isTerminatingDueToPowerOff,
              let model,
              !model.isPreparingForUninstall,
              !model.activeBackgroundTasks.isEmpty else {
            return .terminateNow
        }
        let lang = model.config.language
        let count = model.activeBackgroundTasks.count
        let alert = NSAlert()
        Self.applyAppearance(currentAppearanceMode, to: alert)
        alert.alertStyle = .warning
        alert.messageText = L10n.t(
            "仍有 \(count) 项后台任务正在运行，确定退出？",
            "\(count) background task(s) still running. Quit anyway?",
            lang: lang
        )
        alert.informativeText = L10n.t(
            "退出小右键将立即中止当前正在进行的文件移动、复制或压缩解压任务，并清理未完成的临时文件。",
            "Quitting Righty will immediately cancel active file transfers or archive tasks and clean up incomplete temporary files.",
            lang: lang
        )
        let keepBtn = alert.addButton(withTitle: L10n.t("继续运行", "Keep Running", lang: lang))
        keepBtn.keyEquivalent = "\u{1b}"
        let quitBtn = alert.addButton(withTitle: L10n.t("中止任务并退出", "Cancel Tasks & Quit", lang: lang))
        quitBtn.keyEquivalent = ""
        quitBtn.hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }

    // 退出前提交行内编辑、落盘未写完的配置、终止后台子进程并恢复剪切时隐藏的文件
    func applicationWillTerminate(_ notification: Notification) {
        guard !isDuplicateInstance else { return }
        defer { releaseSingleInstanceLock() }
        let preparingUninstall = model?.isPreparingForUninstall ?? false
        if !isTerminatingDueToPowerOff && !preparingUninstall {
            UserDefaults.standard.set(true, forKey: didQuitIntentionallyKey)
        }
        NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
        guard !preparingUninstall else { return }
        model?.flushPendingConfigSave()
        model?.cancelAllHeavyTasksOnQuit()
        Shell.terminateAllActiveProcesses()
        model?.reclaimAllCutHiddenFilesSynchronouslyOnQuit()
    }

    func windowWillClose(_ notification: Notification) {
        if let closed = notification.object as? NSWindow, closed === mainWindow {
            NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
        }
    }

    static func nsAppearance(for mode: AppAppearance) -> NSAppearance? {
        switch mode {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    static func applyAppearance(_ mode: AppAppearance, to alert: NSAlert) {
        alert.window.appearance = nsAppearance(for: mode)
    }

    static func applyAppearance(_ mode: AppAppearance, to panel: NSPanel) {
        panel.appearance = nsAppearance(for: mode)
    }

    // 外观设置只作用于主窗口、二维码弹窗和文件信息窗口，菜单栏和右键菜单跟随系统
    private func applyAppearance(_ mode: AppAppearance) {
        currentAppearanceMode = mode
        let target = Self.nsAppearance(for: mode)
        NSApp.appearance = nil
        mainWindow?.appearance = target
        QRCodeWindowPresenter.shared.applyAppearance(mode)
        FileInfoWindowPresenter.shared.applyAppearance(mode)
        TaskProgressWindowPresenter.shared.applyAppearance(mode)
        NonModalAlertPresenter.shared.applyAppearance(mode)
    }

    private func applyLanguage(_ lang: AppLanguage) {
        mainWindow?.title = L10n.appName(lang: lang)
        setupMainMenu()
        rebuildStatusMenu()
        lastStatusIconBusy = nil
        updateStatusItemAppearance(activeTasks: model.activeBackgroundTasks)
        FileInfoWindowPresenter.shared.applyLanguage(lang)
        QRCodeWindowPresenter.shared.applyLanguage(lang)
        TaskProgressWindowPresenter.shared.applyLanguage(lang)
    }

    private func updateStatusItemAppearance(activeTasks: [BackgroundTaskItem]) {
        guard let button = statusItem?.button else { return }
        let lang = model.config.language
        let isBusy = !activeTasks.isEmpty
        if lastStatusIconBusy != isBusy {
            lastStatusIconBusy = isBusy
            let symbolName = isBusy ? "arrow.triangle.2.circlepath" : "cursorarrow.click.2"
            let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: L10n.appName(lang: lang))
            image?.isTemplate = true
            button.image = image
        }
        if !isBusy {
            button.toolTip = L10n.appName(lang: lang)
        } else {
            let summary = activeTasks.map { task in
                if task.isQueued {
                    return L10n.t("\(task.label)（排队中）", "\(task.label) (queued)", lang: lang)
                }
                if task.isCancelling {
                    return L10n.t("\(task.label)（正在清理）", "\(task.label) (cleaning up)", lang: lang)
                }
                if let pct = task.progressPercent {
                    return "\(task.label) \(pct)%"
                }
                return task.label
            }.joined(separator: L10n.t("、", ", ", lang: lang))
            button.toolTip = L10n.t(
                "正在处理 \(activeTasks.count) 项任务：\(summary)",
                "Processing \(activeTasks.count) task(s): \(summary)",
                lang: lang
            )
        }
    }

    // MARK: - 主窗口管理

    private func requestedSectionFromArguments() -> SidebarSection? {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "--section"),
           idx + 1 < args.count,
           let parsed = SidebarSection(rawValue: args[idx + 1]) {
            return parsed
        }
        return nil
    }

    private func initialSectionFromArguments() -> SidebarSection {
        requestedSectionFromArguments() ?? .general
    }

    private func ensureMainWindow() -> NSWindow {
        if let existing = mainWindow {
            return existing
        }

        let initialSection = model.requestedSection ?? initialSectionFromArguments()
        model.requestedSection = nil
        let hostingController = NSHostingController(
            rootView: ContentView(initialSection: initialSection).environmentObject(model)
        )
        hostingController.sizingOptions = []

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.appName(lang: model.config.language)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isOpaque = true
        window.backgroundColor = .windowBackgroundColor
        window.appearance = Self.nsAppearance(for: currentAppearanceMode)
        window.contentViewController = hostingController
        window.minSize = NSSize(width: 980, height: 640)
        window.isReleasedWhenClosed = false
        window.delegate = self

        if !window.setFrameUsingName("RightyLiquidGlassWindow") {
            window.setContentSize(NSSize(width: 1080, height: 720))
            window.center()
        }
        window.setFrameAutosaveName("RightyLiquidGlassWindow")
        window.layoutIfNeeded()
        OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: window.contentView)

        mainWindow = window
        return window
    }

    @objc func showMainWindow() {
        let isNew = (mainWindow == nil)
        let wasVisible = mainWindow?.isVisible == true && mainWindow?.isMiniaturized == false
        let window = ensureMainWindow()
        if isNew {
            window.layoutIfNeeded()
            OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: window.contentView)
        }
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        } else {
            window.makeKeyAndOrderFront(nil)
        }
        // 仅在窗口新建或从隐藏态唤起时清除 AppKit 自动落在首个 .focusable() 控件上的蓝框，不打断已打开窗口内的输入焦点
        if isNew || !wasVisible {
            DispatchQueue.main.async { [weak window] in
                window?.makeFirstResponder(nil)
            }
        }
    }

    // MARK: - 顶部菜单栏图标

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let appName = L10n.appName(lang: model.config.language)
            let image = NSImage(systemSymbolName: "cursorarrow.click.2", accessibilityDescription: appName)
            image?.isTemplate = true
            button.image = image
            button.toolTip = appName
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        item.isVisible = model.config.showMenuBarIcon

        statusItem = item
        statusMenu = menu
        rebuildStatusMenu()
    }

    func menuWillOpen(_ menu: NSMenu) {
        if menu === statusMenu {
            isStatusMenuOpen = true
            model.refreshExtensionState()
            rebuildStatusMenu()
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        if menu === statusMenu {
            isStatusMenuOpen = false
            rebuildStatusMenu()
        }
    }

    private func formattedElapsed(since start: Date) -> String {
        let secs = max(0, Int(Date().timeIntervalSince(start)))
        return String(format: "%02d:%02d", secs / 60, secs % 60)
    }

    private func rebuildStatusMenu() {
        guard let menu = statusMenu else { return }
        let lang = model.config.language
        menu.removeAllItems()

        let openItem = NSMenuItem(title: L10n.t("打开小右键", "Open Righty", lang: lang), action: #selector(showMainWindow), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(.separator())

        if !model.activeBackgroundTasks.isEmpty {
            for task in model.activeBackgroundTasks {
                let detailSuffix = task.detail.isEmpty ? "" : L10n.t("（\(task.detail)）", " (\(task.detail))", lang: lang)
                let statusTitle: String
                if task.isQueued {
                    statusTitle = L10n.t(
                        "排队中：\(task.label)\(detailSuffix)",
                        "Queued: \(task.label)\(detailSuffix)",
                        lang: lang
                    )
                } else {
                    let progressSuffix: String
                    if task.isCancelling {
                        progressSuffix = L10n.t(" · 正在清理…", " · Cleaning up…", lang: lang)
                    } else if let pct = task.progressPercent {
                        let sizeSuffix = task.writtenBytes > 0 ? " · \(ByteCountFormatter.string(fromByteCount: task.writtenBytes, countStyle: .file))" : ""
                        progressSuffix = " · \(pct)%\(sizeSuffix)"
                    } else if task.writtenBytes > 0 {
                        progressSuffix = " · \(ByteCountFormatter.string(fromByteCount: task.writtenBytes, countStyle: .file)) · \(formattedElapsed(since: task.startedAt ?? task.createdAt))"
                    } else {
                        progressSuffix = " · \(formattedElapsed(since: task.startedAt ?? task.createdAt))"
                    }
                    statusTitle = L10n.t(
                        "进行中：\(task.label)\(detailSuffix)\(progressSuffix)",
                        "Running: \(task.label)\(detailSuffix)\(progressSuffix)",
                        lang: lang
                    )
                }
                let busyItem = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
                busyItem.isEnabled = false
                menu.addItem(busyItem)

                let cancelTitle = task.detail.isEmpty
                    ? L10n.t("取消「\(task.label)」", "Cancel \"\(task.label)\"", lang: lang)
                    : L10n.t("取消「\(task.label)（\(task.detail)）」", "Cancel \"\(task.label) (\(task.detail))\"", lang: lang)
                let cancelItem = NSMenuItem(title: cancelTitle, action: #selector(cancelSingleTaskAction(_:)), keyEquivalent: "")
                cancelItem.target = self
                cancelItem.representedObject = task.id
                cancelItem.isEnabled = !task.isCancelling
                menu.addItem(cancelItem)
            }
            if model.activeBackgroundTasks.count >= 2 {
                let cancelAllItem = NSMenuItem(
                    title: L10n.t("取消全部后台任务", "Cancel All Background Tasks", lang: lang),
                    action: #selector(cancelAllTasksAction),
                    keyEquivalent: ""
                )
                cancelAllItem.target = self
                cancelAllItem.isEnabled = !model.activeBackgroundTasks.allSatisfy(\.isCancelling)
                menu.addItem(cancelAllItem)
            }
            menu.addItem(.separator())
        }

        let stateItem = NSMenuItem(
            title: L10n.t("访达扩展：\(model.extensionState)", "Finder Extension: \(model.extensionState)", lang: lang),
            action: nil,
            keyEquivalent: ""
        )
        stateItem.isEnabled = false
        menu.addItem(stateItem)

        if model.extensionEnabled {
            let disableItem = NSMenuItem(title: L10n.t("停用访达扩展", "Disable Finder Extension", lang: lang), action: #selector(disableExtensionAction), keyEquivalent: "")
            disableItem.target = self
            menu.addItem(disableItem)
        } else {
            let enableItem = NSMenuItem(title: L10n.t("启用并重启访达", "Enable & Restart Finder", lang: lang), action: #selector(enableExtensionAction), keyEquivalent: "")
            enableItem.target = self
            menu.addItem(enableItem)
        }

        let restartItem = NSMenuItem(title: L10n.t("重启访达", "Restart Finder", lang: lang), action: #selector(restartFinderAction), keyEquivalent: "")
        restartItem.target = self
        menu.addItem(restartItem)

        let updateItem = NSMenuItem(title: L10n.t("检查更新…", "Check for Updates…", lang: lang), action: #selector(checkUpdatesAction), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: L10n.t("退出小右键", "Quit Righty", lang: lang), action: #selector(quitAppAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func cancelSingleTaskAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        model.cancelBackgroundTask(id)
    }

    @objc private func cancelAllTasksAction() {
        model.cancelAllBackgroundTasks()
    }

    @objc private func checkUpdatesAction() {
        model.checkForUpdates(presentAlert: true)
    }

    @objc private func enableExtensionAction() {
        model.enableExtension()
    }

    @objc private func disableExtensionAction() {
        model.disableExtension()
    }

    @objc private func restartFinderAction() {
        model.restartFinder()
    }

    @objc private func quitAppAction() {
        NSApp.terminate(nil)
    }

    // MARK: - 全局服务（选中文本生成二维码）

    @objc func generateQRCodeService(
        _ pboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>?
    ) {
        let raw = pboard.string(forType: .string)
            ?? pboard.string(forType: NSPasteboard.PasteboardType("public.utf8-plain-text"))
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            return
        }
        let appearance = currentAppearanceMode
        let lang = model.config.language
        DispatchQueue.main.async {
            QRCodeWindowPresenter.shared.show(
                initialText: text,
                alternateContent: nil,
                title: L10n.t("选中文本", "Selected Text", lang: lang),
                appearance: appearance,
                language: lang
            )
        }
    }

    // MARK: - 主菜单

    private func setupMainMenu() {
        let lang = model.config.language
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: L10n.appName(lang: lang))
        appMenu.addItem(withTitle: L10n.t("打开小右键", "Open Righty", lang: lang), action: #selector(showMainWindow), keyEquivalent: ",")
        appMenu.items.last?.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L10n.t("退出小右键", "Quit Righty", lang: lang), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: L10n.t("编辑", "Edit", lang: lang))
        editMenu.addItem(withTitle: L10n.t("撤销", "Undo", lang: lang), action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: L10n.t("重做", "Redo", lang: lang), action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L10n.t("剪切", "Cut", lang: lang), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: L10n.t("拷贝", "Copy", lang: lang), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L10n.t("粘贴", "Paste", lang: lang), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: L10n.t("全选", "Select All", lang: lang), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: L10n.t("窗口", "Window", lang: lang))
        windowMenu.addItem(withTitle: L10n.t("关闭窗口", "Close Window", lang: lang), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: L10n.t("最小化", "Minimize", lang: lang), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }
}
