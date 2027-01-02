import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import UniformTypeIdentifiers

// 云盘目录（iCloud / OneDrive）的全局快捷右键菜单
// 仅在开启修饰键+右键或鼠标中键、且已授辅助功能权限时启动监听

final class CloudMenuMonitor: NSObject {
    private weak var model: AppModel?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var workspaceObserver: NSObjectProtocol?

    private var isFinderFrontmost: Bool = false
    private var finderPID: pid_t = 0
    private var activeConfig = CloudMenuConfig()
    private var isShowingMenu = false
    private var pendingCommands: [Int: PendingCommand] = [:]
    private var nextTag = 100

    private enum FinderContextResult {
        case resolved(selected: [URL], targeted: URL?)
        case permissionDenied
        case unavailable
    }

    init(model: AppModel) {
        self.model = model
        super.init()
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier == "com.apple.finder" {
            isFinderFrontmost = true
            finderPID = front.processIdentifier
        }
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self else { return }
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let isFinder = (app?.bundleIdentifier == "com.apple.finder")
            self.isFinderFrontmost = isFinder
            self.finderPID = isFinder ? (app?.processIdentifier ?? 0) : 0
            // 用户在系统设置刚授予辅助功能权限后直接切回访达，无需重新打开设置窗口即可自动拉起监听
            if isFinder, self.activeConfig.isAnyEnabled, self.eventTap == nil, Self.isAccessibilityGranted {
                self.start()
                if let model = self.model, !model.accessibilityGranted {
                    model.accessibilityGranted = true
                }
            }
        }
    }

    deinit {
        stop()
        if let obs = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPrompt() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    func update(config: CloudMenuConfig) {
        activeConfig = config
        if !config.isAnyEnabled {
            stop()
            return
        }
        guard Self.isAccessibilityGranted else {
            stop()
            return
        }
        if eventTap == nil {
            start()
        }
    }

    private func start() {
        let mask: CGEventMask =
            (1 << CGEventType.rightMouseDown.rawValue) |
            (1 << CGEventType.otherMouseDown.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<CloudMenuMonitor>.fromOpaque(userInfo).takeUnretainedValue()
                return monitor.handleEvent(type: type, event: event)
            },
            userInfo: refcon
        ) else {
            AppLog.write("云盘快捷菜单: CGEventTap 创建失败（请确认已授予辅助功能权限）")
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        runLoopSource = source
        AppLog.write("云盘快捷菜单: 全局监听已启动")
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            CFMachPortInvalidate(tap)
        }
        eventTap = nil
        runLoopSource = nil
    }

    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard isFinderFrontmost, !isShowingMenu else {
            return Unmanaged.passUnretained(event)
        }

        var matched = false
        if type == .rightMouseDown && activeConfig.enableModifierRightClick {
            let flags = event.flags
            let wanted: CGEventFlags
            switch activeConfig.modifier {
            case .shift: wanted = .maskShift
            case .option: wanted = .maskAlternate
            case .control: wanted = .maskControl
            }
            if flags.contains(wanted) {
                matched = true
            }
        } else if type == .otherMouseDown && activeConfig.enableMiddleClick {
            if event.getIntegerValueField(.mouseEventButtonNumber) == 2 {
                matched = true
            }
        }

        guard matched else {
            return Unmanaged.passUnretained(event)
        }

        // 在吞掉点击前用 AXUIElement 检查光标下控件，放行工具栏、侧边栏、表单、输入框、废纸篓与黑名单区域
        guard shouldInterceptClick(at: event) else {
            return Unmanaged.passUnretained(event)
        }

        let mousePoint = NSEvent.mouseLocation
        DispatchQueue.main.async { [weak self] in
            self?.presentFinderMenu(at: mousePoint)
        }
        return nil
    }

    private static let passthroughAXRoles: Set<String> = [
        kAXToolbarRole as String,
        kAXMenuBarRole as String,
        kAXMenuBarItemRole as String,
        kAXMenuRole as String,
        kAXMenuItemRole as String,
        kAXSheetRole as String,
        kAXDrawerRole as String,
        kAXPopoverRole as String,
        kAXTextAreaRole as String,
        kAXComboBoxRole as String,
        kAXButtonRole as String,
        kAXPopUpButtonRole as String,
        kAXMenuButtonRole as String,
        kAXScrollBarRole as String,
        kAXTabGroupRole as String,
        "AXSearchField",
        "AXCloseButton",
        "AXMinimizeButton",
        "AXFullScreenButton",
        "AXZoomButton",
        "AXTitleBar",
    ]

    private static let inspectedAXAttributes: CFArray = [
        kAXRoleAttribute as CFString,
        kAXSubroleAttribute as CFString,
        kAXFocusedAttribute as CFString,
        kAXIdentifierAttribute as CFString,
        kAXDescriptionAttribute as CFString,
        kAXURLAttribute as CFString,
        kAXDocumentAttribute as CFString,
        kAXParentAttribute as CFString,
    ] as CFArray

    private static func extractURL(from raw: AnyObject?) -> URL? {
        if let url = raw as? URL { return url }
        if let nsurl = raw as? NSURL { return nsurl as URL }
        if let str = raw as? String { return URL(string: str) }
        return nil
    }

    // 纯词法路径归一化（零磁盘 I/O，不调用 realpath/lstat，防止 CGEventTap 在慢速网络盘或休眠外置盘上超时失效）
    private static func lexicalNormalizedPath(_ raw: String) -> String {
        var path = MenuModelBuilder.expandTildePath(raw)
        guard !path.isEmpty else { return "" }
        while path.contains("//") {
            path = path.replacingOccurrences(of: "//", with: "/")
        }
        while path.count > 1 && path.hasSuffix("/") {
            path.removeLast()
        }
        var norm = path.precomposedStringWithCanonicalMapping.lowercased()
        for sysPrefix in ["/private/tmp", "/private/var", "/private/etc"] {
            if norm == sysPrefix || norm.hasPrefix(sysPrefix + "/") {
                norm = String(norm.dropFirst("/private".count))
                break
            }
        }
        return norm
    }

    private static func isLexicallyTrashPath(_ path: String) -> Bool {
        let norm = lexicalNormalizedPath(path)
        guard !norm.isEmpty else { return false }
        let userTrash = lexicalNormalizedPath(ConfigStore.realHomeDirectory + "/.Trash")
        if norm == userTrash || norm.hasPrefix(userTrash + "/") {
            return true
        }
        return norm == "/.trashes" || norm.hasPrefix("/.trashes/") || norm.contains("/.trashes/") || norm.hasSuffix("/.trashes")
    }

    private static func isLexicallyBlacklisted(path: String, blacklistedDirs: [String]) -> Bool {
        guard !blacklistedDirs.isEmpty else { return false }
        let target = lexicalNormalizedPath(path)
        guard !target.isEmpty else { return false }
        for rawDir in blacklistedDirs {
            let dir = lexicalNormalizedPath(rawDir)
            guard !dir.isEmpty else { continue }
            if target == dir { return true }
            let prefix = dir == "/" ? "/" : dir + "/"
            if target.hasPrefix(prefix) { return true }
        }
        return false
    }

    private func shouldInterceptClick(at event: CGEvent) -> Bool {
        let loc = event.location
        let systemWide = AXUIElementCreateSystemWide()
        var hitElement: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(loc.x), Float(loc.y), &hitElement) == .success,
              let startElement = hitElement else {
            return true
        }

        // 若光标下是其他 App 的悬浮窗口（如聚焦搜索/通知/快速查看），直接放行
        var pid: pid_t = 0
        if AXUIElementGetPid(startElement, &pid) == .success,
           finderPID > 0, pid != finderPID {
            return false
        }

        let blacklistedDirs = model?.config.blacklistedDirs ?? []
        var current: AXUIElement? = startElement
        var depth = 0
        while let el = current, depth < 12 {
            var valuesRef: CFArray?
            let status = AXUIElementCopyMultipleAttributeValues(
                el,
                Self.inspectedAXAttributes,
                AXCopyMultipleAttributeOptions(rawValue: 0),
                &valuesRef
            )
            guard status == .success,
                  let values = valuesRef as? [AnyObject],
                  values.count == 8 else {
                break
            }

            let role = values[0] as? String
            let subrole = values[1] as? String
            let isFocused = (values[2] as? Bool) ?? ((values[2] as? NSNumber)?.boolValue ?? false)

            if let role {
                if Self.passthroughAXRoles.contains(role) {
                    return false
                }
                // 访达列表/分栏视图的文件名单元格为 AXTextField，仅在聚焦编辑重命名或搜索框时放行
                if role == (kAXTextFieldRole as String), (isFocused || subrole == "AXSearchField") {
                    return false
                }
                // 跳过访达侧边栏（Sidebar）的点击
                if role == (kAXOutlineRole as String) || role == (kAXScrollAreaRole as String) {
                    let ident = (values[3] as? String ?? "").lowercased()
                    let desc = (values[4] as? String ?? "").lowercased()
                    if ident.contains("sidebar") || desc.contains("sidebar") || desc.contains("边栏") {
                        return false
                    }
                }
            }
            if let subrole {
                if subrole == "AXSearchField" || subrole == "AXCloseButton" || subrole == "AXZoomButton"
                    || subrole == "AXMinimizeButton" || subrole == "AXFullScreenButton" || subrole == "AXSheet" {
                    return false
                }
            }
            // 仅在事件钩子内做零磁盘 I/O 的词法快速过滤；完整 realpath/外置盘校验留给异步 buildMenu
            if let url = Self.extractURL(from: values[5]) ?? Self.extractURL(from: values[6]), url.isFileURL {
                if Self.isLexicallyTrashPath(url.path) {
                    return false
                }
                if Self.isLexicallyBlacklisted(path: url.path, blacklistedDirs: blacklistedDirs) {
                    return false
                }
            }
            if role == (kAXWindowRole as String) {
                break
            }
            let rawParent = values[7]
            guard CFGetTypeID(rawParent) == AXUIElementGetTypeID() else {
                break
            }
            current = (rawParent as! AXUIElement)
            depth += 1
        }
        return true
    }

    // MARK: - 采集访达当前上下文并弹出菜单

    private func presentFinderMenu(at screenLocation: NSPoint) {
        guard let model, !isShowingMenu else { return }
        isShowingMenu = true

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let contextResult = Self.queryFinderContext()
            DispatchQueue.main.async {
                guard let self else { return }
                defer { self.isShowingMenu = false }
                let lang = model.config.language
                switch contextResult {
                case .permissionDenied:
                    model.showAutomationPermissionAlert(appName: L10n.t("访达", "Finder", lang: lang), lang: lang)
                    return
                case .unavailable:
                    return
                case .resolved(let selected, let targeted):
                    guard let menu = self.buildMenu(model: model, selected: selected, targeted: targeted) else {
                        return
                    }
                    menu.popUp(positioning: nil, at: screenLocation, in: nil)
                }
            }
        }
    }

    private static func queryFinderContext() -> FinderContextResult {
        let script = """
        tell application "Finder"
            set selPaths to {}
            try
                set selItems to selection as alias list
                repeat with anItem in selItems
                    set end of selPaths to POSIX path of anItem
                end repeat
            on error
                try
                    set singleItem to (selection as alias)
                    set end of selPaths to POSIX path of singleItem
                end try
            end try

            set targetPath to ""
            if (count of Finder windows) is 0 then
                try
                    set targetPath to POSIX path of (path to desktop folder as alias)
                end try
            else
                try
                    set targetPath to POSIX path of (insertion location as alias)
                on error
                    try
                        set targetPath to POSIX path of (target of front Finder window as alias)
                    on error
                        set targetPath to ""
                    end try
                end try
            end if

            set AppleScript's text item delimiters to linefeed
            return targetPath & linefeed & "---SEL---" & linefeed & (selPaths as text)
        end tell
        """

        let result = AppleScriptRunner.run(script, timeout: 6)
        guard result.status == 0 else {
            let trimmedOut = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("云盘快捷菜单查询访达失败: status=\(result.status) out=\(trimmedOut)")
            let lower = trimmedOut.lowercased()
            if lower.contains("(-1743)") || lower.contains("not authorized to send apple events") || lower.contains("not authorized") {
                return .permissionDenied
            }
            return .unavailable
        }

        let parts = result.output.components(separatedBy: "\n---SEL---\n")
        let targetRaw = (parts.first ?? "").trimmingCharacters(in: .newlines)
        let targeted: URL? = (!targetRaw.isEmpty && FileManager.default.fileExists(atPath: targetRaw))
            ? URL(fileURLWithPath: targetRaw)
            : nil

        var selected: [URL] = []
        if parts.count > 1 {
            for line in parts[1].components(separatedBy: .newlines) {
                let path = line.trimmingCharacters(in: .newlines)
                if !path.isEmpty, ConfigStore.entryExists(atPath: path) {
                    selected.append(URL(fileURLWithPath: path))
                }
            }
        }
        if targeted == nil && selected.isEmpty {
            return .unavailable
        }
        return .resolved(selected: selected, targeted: targeted)
    }

    // MARK: - 构建菜单

    private func register(_ command: PendingCommand) -> Int {
        let tag = nextTag
        nextTag += 1
        pendingCommands[tag] = command
        return tag
    }

    private func baseCommand(action: CommandAction, selected: [URL], targeted: URL?) -> PendingCommand {
        var cmd = PendingCommand(action: action)
        cmd.selectedPaths = selected.map(\.path)
        cmd.targetedPath = targeted?.path
        cmd.isContainer = selected.isEmpty
        return cmd
    }

    private func sized16(_ image: NSImage?) -> NSImage? {
        guard let image else { return nil }
        let copy = image.copy() as? NSImage ?? image
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    private func menuIcon(_ name: String) -> NSImage? {
        sized16(UIAssetCache.shared.namedImage("ui_\(name)"))
    }

    private func toolIcon(_ descriptor: ToolboxDescriptor) -> NSImage? {
        if descriptor.appBundleID != nil || descriptor.appName != nil,
           let appURL = UIAssetCache.shared.appURL(for: descriptor) {
            return sized16(UIAssetCache.shared.icon(forFilePath: appURL.path))
        }
        if let custom = descriptor.customMenuIcon, let img = menuIcon(custom) {
            return img
        }
        if let img = menuIcon("tool_\(descriptor.key)") {
            return img
        }
        let symConfig = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        let img = NSImage(systemSymbolName: descriptor.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(symConfig)
        img?.isTemplate = true
        return img
    }

    private func buildMenu(model: AppModel, selected: [URL], targeted: URL?) -> NSMenu? {
        pendingCommands.removeAll()
        nextTag = 100

        let config = model.config
        let selectedPaths = selected.map(\.path)

        // 废纸篓不弹出菜单
        if MenuModelBuilder.isInTrash(selectedPaths: selectedPaths, targetedPath: targeted?.path) {
            return nil
        }

        // 仅系统盘模式下忽略外接磁盘
        if config.diskScope == .systemOnly {
            let checkURLs = selected.isEmpty ? (targeted.map { [$0] } ?? []) : Array(selected.prefix(8))
            if checkURLs.contains(where: { MenuModelBuilder.isOnExternalVolume($0) }) {
                return nil
            }
        }

        // 黑名单目录不弹出菜单
        if MenuModelBuilder.isBlacklisted(
            selectedPaths: selectedPaths,
            targetedPath: targeted?.path,
            blacklistedDirs: config.blacklistedDirs
        ) {
            return nil
        }

        let showIcons = config.showMenuIcons
        let lang = config.language
        let menu = NSMenu(title: L10n.appName(lang: lang))
        menu.autoenablesItems = false

        let isItemContext = !selected.isEmpty
        // 顶部只读目标提示行，避免用户误对先前的陈旧选中项执行操作
        let targetHeaderTitle: String?
        if isItemContext {
            if selected.count == 1 {
                let name = MenuModelBuilder.truncatedMenuDisplayName(selected[0].lastPathComponent)
                targetHeaderTitle = L10n.t("当前目标：\(name)", "Target: \(name)", lang: lang)
            } else {
                targetHeaderTitle = L10n.t("当前目标：已选 \(selected.count) 项", "Target: \(selected.count) items", lang: lang)
            }
        } else if let targeted {
            let rawName = targeted.lastPathComponent.isEmpty ? targeted.path : targeted.lastPathComponent
            let name = MenuModelBuilder.truncatedMenuDisplayName(rawName)
            targetHeaderTitle = L10n.t("当前目录：\(name)", "Folder: \(name)", lang: lang)
        } else {
            targetHeaderTitle = nil
        }
        if let targetHeaderTitle {
            let headerItem = NSMenuItem(title: targetHeaderTitle, action: nil, keyEquivalent: "")
            headerItem.isEnabled = false
            menu.addItem(headerItem)
            menu.addItem(.separator())
        }
        let headerItemCount = menu.items.count

        let plan = MenuModelBuilder.buildPlan(
            config: config,
            isItemContext: isItemContext,
            selected: selected,
            targeted: targeted,
            appURLResolver: { UIAssetCache.shared.appURL(for: $0) },
            customAppExists: { UIAssetCache.shared.fileExists(atPath: $0) },
            has7zTool: UIAssetCache.shared.has7zTool(),
            hasCWEBPTool: UIAssetCache.shared.hasCWEBPTool()
        )

        // 1. 新建文件（仅空白处）
        if plan.showNewFileMenu {
            let newFileTitle = L10n.t("新建文件", "New File", lang: lang)
            let newFileItem = NSMenuItem(title: newFileTitle, action: nil, keyEquivalent: "")
            newFileItem.image = showIcons ? menuIcon("new_file") : nil
            let newFileMenu = NSMenu(title: newFileTitle)
            newFileMenu.autoenablesItems = false

            let enabledTypes = config.newFileTypes.filter { $0.enabled && !$0.normalizedExt.isEmpty }
            for type in enabledTypes {
                let item = NSMenuItem(title: L10n.newFileName(for: type, lang: lang), action: #selector(triggerMenuAction(_:)), keyEquivalent: "")
                item.target = self
                if showIcons {
                    item.image = sized16(UIAssetCache.shared.icon(forExtension: type.normalizedExt))
                }
                var cmd = baseCommand(action: .createFile, selected: selected, targeted: targeted)
                cmd.ext = type.normalizedExt
                cmd.templatePath = type.templatePath
                item.tag = register(cmd)
                newFileMenu.addItem(item)
            }
            if enabledTypes.isEmpty {
                let empty = NSMenuItem(title: L10n.t("（没有可用的文件类型）", "(No file types enabled)", lang: lang), action: nil, keyEquivalent: "")
                empty.isEnabled = false
                newFileMenu.addItem(empty)
            }
            newFileMenu.addItem(.separator())
            let viaPanel = NSMenuItem(title: L10n.t("通过窗口创建新文件…", "New File via Save Panel…", lang: lang), action: #selector(triggerMenuAction(_:)), keyEquivalent: "")
            viaPanel.target = self
            viaPanel.tag = register(baseCommand(action: .createFileViaPanel, selected: selected, targeted: targeted))
            if showIcons {
                viaPanel.image = sized16(NSWorkspace.shared.icon(for: .data))
            }
            newFileMenu.addItem(viaPanel)
            newFileItem.submenu = newFileMenu
            menu.addItem(newFileItem)
        }

        // 2. 复制/移动文件到…
        if plan.showCopyToMenu {
            menu.addItem(buildSendToSubmenu(
                title: L10n.t("复制文件到…", "Copy to…", lang: lang),
                iconName: "send_to_copy",
                dirs: MenuModelBuilder.effectiveCopyToDirs(for: config),
                action: .copyToDirectory,
                selected: selected,
                targeted: targeted,
                showIcons: showIcons,
                lang: lang
            ))
        }
        if plan.showMoveToMenu {
            menu.addItem(buildSendToSubmenu(
                title: L10n.t("移动文件到…", "Move to…", lang: lang),
                iconName: "send_to_move",
                dirs: MenuModelBuilder.effectiveMoveToDirs(for: config),
                action: .moveToDirectory,
                selected: selected,
                targeted: targeted,
                showIcons: showIcons,
                lang: lang
            ))
        }

        // 3. 常用目录（仅空白处）
        if plan.showCommonDirectoryMenu {
            let commonTitle = L10n.t("常用目录", "Favorite Folders", lang: lang)
            let commonItem = NSMenuItem(title: commonTitle, action: nil, keyEquivalent: "")
            commonItem.image = showIcons ? menuIcon("common_dir") : nil
            let commonMenu = NSMenu(title: commonTitle)
            commonMenu.autoenablesItems = false
            for dir in config.commonDirs {
                let item = NSMenuItem(title: L10n.commonDirName(for: dir, lang: lang), action: #selector(triggerMenuAction(_:)), keyEquivalent: "")
                item.target = self
                if showIcons {
                    item.image = sized16(UIAssetCache.shared.icon(forFilePath: MenuModelBuilder.expandTildePath(dir.path)))
                }
                var cmd = baseCommand(action: .openDirectory, selected: selected, targeted: targeted)
                cmd.path = dir.path
                item.tag = register(cmd)
                commonMenu.addItem(item)
            }
            if config.commonDirs.isEmpty {
                let empty = NSMenuItem(title: L10n.t("（暂无常用目录）", "(No favorite folders)", lang: lang), action: nil, keyEquivalent: "")
                empty.isEnabled = false
                commonMenu.addItem(empty)
            }
            commonItem.submenu = commonMenu
            menu.addItem(commonItem)
        }

        // 4. 文件（夹）图标
        if plan.showFileIconMenu {
            let enabledIcons = config.folderIcons.filter(\.enabled)
            let iconTitle = L10n.t("文件（夹）图标", "Folder Icon", lang: lang)
            let iconItem = NSMenuItem(title: iconTitle, action: nil, keyEquivalent: "")
            iconItem.image = showIcons ? menuIcon("file_icon") : nil
            let iconMenu = NSMenu(title: iconTitle)
            iconMenu.autoenablesItems = false
            for folderIcon in enabledIcons {
                let item = NSMenuItem(title: L10n.folderIconName(for: folderIcon, lang: lang), action: #selector(triggerMenuAction(_:)), keyEquivalent: "")
                item.target = self
                if showIcons {
                    item.image = sized16(UIAssetCache.shared.folderIconPreview(for: folderIcon.imagePath))
                }
                var cmd = baseCommand(action: .setFileIcon, selected: selected, targeted: targeted)
                cmd.iconPath = folderIcon.imagePath
                item.tag = register(cmd)
                iconMenu.addItem(item)
            }
            if !enabledIcons.isEmpty { iconMenu.addItem(.separator()) }
            let clearItem = NSMenuItem(title: L10n.t("删除自定义图标", "Remove Custom Icon", lang: lang), action: #selector(triggerMenuAction(_:)), keyEquivalent: "")
            clearItem.target = self
            clearItem.image = showIcons ? menuIcon("clear_icon") : nil
            clearItem.tag = register(baseCommand(action: .clearFileIcon, selected: selected, targeted: targeted))
            iconMenu.addItem(clearItem)
            iconItem.submenu = iconMenu
            menu.addItem(iconItem)
        }

        // 5. 剪切粘贴（空白处或单选文件夹，禁止粘贴到被剪切文件夹自身或其子目录）
        let pasteTargetDir = isItemContext ? selected.first : targeted
        if plan.showPasteCutMenu,
           let cutState = CutClipboardStore.activeState(),
           MenuModelBuilder.canPasteCut(paths: cutState.paths, into: pasteTargetDir) {
            let pasteTitle = L10n.t("粘贴（移动 \(cutState.paths.count) 项）", "Paste (Move \(cutState.paths.count) item(s))", lang: lang)
            let pasteItem = NSMenuItem(title: pasteTitle, action: #selector(triggerMenuAction(_:)), keyEquivalent: "")
            pasteItem.target = self
            pasteItem.image = showIcons ? menuIcon("tool_pasteCut") : nil
            pasteItem.tag = register(baseCommand(action: .pasteCutFiles, selected: selected, targeted: targeted))
            menu.addItem(pasteItem)
        }

        // 6. 工具箱与自定义 App
        var submenus: [ToolboxGroup: NSMenu] = [:]
        for entry in plan.entries {
            let item: NSMenuItem
            let isDestructiveItem: Bool
            switch entry {
            case .builtin(let tb, let desc):
                let title = MenuModelBuilder.dynamicTitle(
                    for: tb,
                    descriptor: desc,
                    allTargetsLocked: plan.allTargetsLocked,
                    singleSelectedName: plan.singleSelectedName,
                    lang: lang,
                    allFileExtensionsHidden: plan.allFileExtensionsHidden
                )
                let mi = NSMenuItem(title: title, action: #selector(triggerMenuAction(_:)), keyEquivalent: "")
                mi.target = self
                if showIcons {
                    if tb.key == "toggleLock" {
                        mi.image = menuIcon(plan.allTargetsLocked ? "tool_unlockFile" : "tool_lockFile") ?? toolIcon(desc)
                    } else {
                        mi.image = toolIcon(desc)
                    }
                }
                var cmd = baseCommand(action: .toolbox, selected: selected, targeted: targeted)
                cmd.toolboxKey = tb.key
                if tb.key == "toggleLock" {
                    cmd.targetState = !plan.allTargetsLocked
                } else if tb.key == "toggleFileExtension" {
                    cmd.targetState = !plan.allFileExtensionsHidden
                }
                mi.tag = register(cmd)
                item = mi
                isDestructiveItem = MenuModelBuilder.destructiveToolboxKeys.contains(tb.key)
            case .customApp(let app):
                let mi = NSMenuItem(title: app.name, action: #selector(triggerMenuAction(_:)), keyEquivalent: "")
                mi.target = self
                if showIcons {
                    mi.image = sized16(UIAssetCache.shared.icon(forFilePath: app.appPath))
                }
                var cmd = baseCommand(action: .openCustomApp, selected: selected, targeted: targeted)
                cmd.path = app.appPath
                cmd.isTerminalApp = app.isTerminal
                mi.tag = register(cmd)
                item = mi
                isDestructiveItem = false
            }

            let group = entry.group
            if plan.shouldFold(group, grouping: config.menuGrouping) {
                if let sub = submenus[group] {
                    if isDestructiveItem && !sub.items.isEmpty && !(sub.items.last?.isSeparatorItem ?? false) {
                        sub.addItem(.separator())
                    }
                    sub.addItem(item)
                } else {
                    let groupTitle = L10n.groupTitle(group, lang: lang)
                    let parent = NSMenuItem(title: groupTitle, action: nil, keyEquivalent: "")
                    parent.image = showIcons ? menuIcon("group_\(group.rawValue)") : nil
                    let sub = NSMenu(title: groupTitle)
                    sub.autoenablesItems = false
                    sub.addItem(item)
                    parent.submenu = sub
                    submenus[group] = sub
                    menu.addItem(parent)
                }
            } else {
                if isDestructiveItem && menu.items.count > headerItemCount && !(menu.items.last?.isSeparatorItem ?? false) {
                    menu.addItem(.separator())
                }
                menu.addItem(item)
            }
        }

        return menu.items.count > headerItemCount ? menu : nil
    }

    private func buildSendToSubmenu(
        title: String,
        iconName: String,
        dirs: [CommonDir],
        action: CommandAction,
        selected: [URL],
        targeted: URL?,
        showIcons: Bool,
        lang: AppLanguage
    ) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        parent.image = showIcons ? menuIcon(iconName) : nil
        let sub = NSMenu(title: title)
        sub.autoenablesItems = false
        for dir in dirs {
            let item = NSMenuItem(title: L10n.commonDirName(for: dir, lang: lang), action: #selector(triggerMenuAction(_:)), keyEquivalent: "")
            item.target = self
            if showIcons {
                item.image = sized16(UIAssetCache.shared.icon(forFilePath: MenuModelBuilder.expandTildePath(dir.path)))
            }
            var cmd = baseCommand(action: action, selected: selected, targeted: targeted)
            cmd.path = dir.path
            item.tag = register(cmd)
            sub.addItem(item)
        }
        if !dirs.isEmpty { sub.addItem(.separator()) }
        let choose = NSMenuItem(title: L10n.t("选择文件夹…", "Choose Folder…", lang: lang), action: #selector(triggerMenuAction(_:)), keyEquivalent: "")
        choose.target = self
        choose.image = showIcons ? menuIcon("folder") : nil
        choose.tag = register(baseCommand(action: action, selected: selected, targeted: targeted))
        sub.addItem(choose)
        parent.submenu = sub
        return parent
    }

    @objc private func triggerMenuAction(_ sender: NSMenuItem) {
        guard let command = pendingCommands[sender.tag], let model else { return }
        model.executeCommandDirectly(command)
    }
}
