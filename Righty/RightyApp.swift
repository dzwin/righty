import AppKit
import Carbon
import Combine
import Darwin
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

    // MARK: - App 生命周期

    func applicationDidFinishLaunching(_ notification: Notification) {
        model = AppModel()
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

        model.$config
            .map(\.glassOpacity)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { value in
                FileInfoWindowPresenter.shared.applyGlassOpacity(value)
                QRCodeWindowPresenter.shared.applyGlassOpacity(value)
            }
            .store(in: &cancellables)

        model.$config
            .map(\.glassBackdropBlur)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { enabled in
                FileInfoWindowPresenter.shared.applyGlassBackdropBlur(enabled)
                QRCodeWindowPresenter.shared.applyGlassBackdropBlur(enabled)
            }
            .store(in: &cancellables)

        model.$activeBackgroundTasks
            .receive(on: RunLoop.main)
            .sink { [weak self] tasks in
                self?.updateStatusItemAppearance(activeTasks: tasks)
            }
            .store(in: &cancellables)

        // 登录项自启或由访达扩展拉起（--background）时只驻留菜单栏，不弹设置窗口
        if !shouldLaunchSilently() {
            showMainWindow()
        }
    }

    private func shouldLaunchSilently() -> Bool {
        if ProcessInfo.processInfo.arguments.contains("--background") {
            return true
        }
        // 检测 macOS 登录项静默启动标志（keyAELaunchedAsLogInItem）
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventID == AEEventID(kAEOpenApplication),
           let prop = event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData)),
           prop.enumCodeValue == DescType(keyAELaunchedAsLogInItem) {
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

    // 退出前提交行内编辑、落盘未写完的配置并恢复剪切时隐藏的文件
    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
        model?.flushPendingConfigSave()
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

    // 外观设置只作用于主窗口、二维码弹窗和文件信息窗口，菜单栏和右键菜单跟随系统
    private func applyAppearance(_ mode: AppAppearance) {
        currentAppearanceMode = mode
        let target = Self.nsAppearance(for: mode)
        NSApp.appearance = nil
        mainWindow?.appearance = target
        QRCodeWindowPresenter.shared.applyAppearance(mode)
        FileInfoWindowPresenter.shared.applyAppearance(mode)
    }

    private func applyLanguage(_ lang: AppLanguage) {
        mainWindow?.title = L10n.appName(lang: lang)
        setupMainMenu()
        rebuildStatusMenu()
        updateStatusItemAppearance(activeTasks: model.activeBackgroundTasks)
        FileInfoWindowPresenter.shared.applyLanguage(lang)
        QRCodeWindowPresenter.shared.applyLanguage(lang)
    }

    private func updateStatusItemAppearance(activeTasks: [(id: UUID, label: String)]) {
        guard let button = statusItem?.button else { return }
        let lang = model.config.language
        if activeTasks.isEmpty {
            let image = NSImage(systemSymbolName: "cursorarrow.click.2", accessibilityDescription: L10n.appName(lang: lang))
            image?.isTemplate = true
            button.image = image
            button.toolTip = L10n.appName(lang: lang)
        } else {
            let image = NSImage(systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: L10n.appName(lang: lang))
            image?.isTemplate = true
            button.image = image
            button.toolTip = L10n.t(
                "正在执行 \(activeTasks.count) 项任务：\(activeTasks.map(\.label).joined(separator: "、"))",
                "Running \(activeTasks.count) task(s): \(activeTasks.map(\.label).joined(separator: ", "))",
                lang: lang
            )
        }
    }

    // MARK: - 主窗口管理

    private func ensureMainWindow() -> NSWindow {
        if let existing = mainWindow {
            return existing
        }

        let hostingController = NSHostingController(
            rootView: ContentView().environmentObject(model)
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
        window.isOpaque = false
        window.backgroundColor = .clear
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
        let window = ensureMainWindow()
        window.layoutIfNeeded()
        OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: window.contentView)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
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
            model.refreshExtensionState()
            rebuildStatusMenu()
        }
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
            let busyItem = NSMenuItem(
                title: L10n.t(
                    "后台进行中（\(model.activeBackgroundTasks.count)）：\(model.activeBackgroundTasks[0].label)",
                    "Running (\(model.activeBackgroundTasks.count)): \(model.activeBackgroundTasks[0].label)",
                    lang: lang
                ),
                action: nil,
                keyEquivalent: ""
            )
            busyItem.isEnabled = false
            menu.addItem(busyItem)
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
            let enableItem = NSMenuItem(title: L10n.t("启用访达扩展", "Enable Finder Extension", lang: lang), action: #selector(enableExtensionAction), keyEquivalent: "")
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
        let glassOpacity = model.config.glassOpacity
        let glassBackdropBlur = model.config.glassBackdropBlur
        DispatchQueue.main.async {
            QRCodeWindowPresenter.shared.show(
                initialText: text,
                alternateContent: nil,
                title: L10n.t("选中文本", "Selected Text", lang: lang),
                appearance: appearance,
                language: lang,
                glassOpacity: glassOpacity,
                glassBackdropBlur: glassBackdropBlur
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
