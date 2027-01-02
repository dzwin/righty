import Cocoa
import Darwin
import FinderSync
import UniformTypeIdentifiers

// 访达右键扩展。只负责生成菜单和入队，真正的动作由主程序执行。
final class FinderSync: FIFinderSync {

    // 点击菜单项时用单调递增的 tag 回来查参数。Finder 转发菜单时 representedObject 会丢，但 tag 还在。
    private struct ActionPayload {
        var context: [String: Any]
        var path: String?
        var ext: String?
        var templatePath: String?
        var toolboxKey: String?
        var iconPath: String?
        var isTerminalApp: Bool?
        var targetState: Bool?
    }

    private struct ConfigFileStamp: Equatable {
        let ino: UInt64
        let sec: Int
        let nsec: Int
        let size: Int64
    }

    // 单调递增 tag，按窗口淘汰旧项，避免多次右键时旧菜单 tag 串到新菜单上
    private var payloads: [Int: ActionPayload] = [:]
    private var payloadTagOrder: [Int] = []
    private var nextTag = 1
    private let maxRetainedPayloads = 600

    private var volumeObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []

    // 内存缓存，尽量让 menu(for:) 快速返回
    private let cacheLock = NSLock()
    private var cachedConfig: RightyConfig?
    private var cachedConfigStamp: ConfigFileStamp?
    private var menuIconCache: [String: NSImage] = [:]
    private var missingMenuIcons: Set<String> = []
    private var systemFileIconCache: [String: NSImage] = [:]
    private var genericDocIconCache: NSImage?
    private var symbolIconCache: [String: NSImage] = [:]
    private var folderIconCache: [String: (image: NSImage, ts: TimeInterval)] = [:]
    private var folderIconRefreshing: Set<String> = []
    private let folderIconRefreshQueue = DispatchQueue(label: "com.dzwin.righty.finder.folderIcon", qos: .utility)
    private var appURLCache: [String: (url: URL?, ts: TimeInterval)] = [:]
    private var appIconCache: [String: NSImage] = [:]
    private var customAppExistsCache: [String: (exists: Bool, ts: TimeInterval)] = [:]
    private var has7zCache: (available: Bool, ts: TimeInterval)?
    private var hasCWEBPCache: (available: Bool, ts: TimeInterval)?
    private let dynamicCacheTTL: TimeInterval = 30
    private let maxCacheEntries = 256

    private func logAsync(_ text: String) {
        AppLog.writeAsync(text)
    }

    private func register(
        context: [String: Any],
        path: String? = nil,
        ext: String? = nil,
        templatePath: String? = nil,
        toolboxKey: String? = nil,
        iconPath: String? = nil,
        isTerminalApp: Bool? = nil,
        targetState: Bool? = nil
    ) -> Int {
        let tag = nextTag
        nextTag = nextTag >= 1_000_000_000 ? 1 : nextTag + 1
        payloads[tag] = ActionPayload(
            context: context,
            path: path,
            ext: ext,
            templatePath: templatePath,
            toolboxKey: toolboxKey,
            iconPath: iconPath,
            isTerminalApp: isTerminalApp,
            targetState: targetState
        )
        payloadTagOrder.append(tag)
        if payloadTagOrder.count > maxRetainedPayloads {
            let overflow = payloadTagOrder.count - maxRetainedPayloads
            for oldTag in payloadTagOrder.prefix(overflow) {
                payloads.removeValue(forKey: oldTag)
            }
            payloadTagOrder.removeFirst(overflow)
        }
        return tag
    }

    override init() {
        super.init()
        refreshObservedDirectories()
        observeVolumeChanges()
        prewarmDiskIconsInBackground()
    }

    // 后台预热磁盘 PNG、应用路径缓存及常用 16pt@2x 栅格化系统图标
    private func prewarmDiskIconsInBackground() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let config = self.loadConfigCached()
            let baseIcons = [
                "new_file", "common_dir", "send_to_copy", "send_to_move",
                "file_icon", "clear_icon", "folder", "copy_path", "add_common",
                "show_hidden", "hide_hidden", "terminal", "tool_pasteCut",
                "tool_lockFile", "tool_unlockFile",
                "group_fileOps", "group_imageConvert", "group_openInApp", "group_archive",
            ]
            for name in baseIcons {
                _ = self.menuIcon(name)
            }
            for iconItem in config.folderIcons where iconItem.enabled {
                if iconItem.isBuiltin {
                    _ = self.menuIcon("folder_\(iconItem.key)")
                } else {
                    _ = self.folderIconMenuImage(iconItem)
                }
            }
            var appPaths: [String] = []
            var seenAppPaths = Set<String>()
            for entry in config.toolboxItems where entry.enabled {
                guard let desc = ToolboxCatalog.descriptor(for: entry.key) else { continue }
                if let custom = desc.customMenuIcon {
                    _ = self.menuIcon(custom)
                } else if desc.appBundleID != nil || desc.appName != nil {
                    if let url = self.cachedAppURL(for: desc), seenAppPaths.insert(url.path).inserted {
                        appPaths.append(url.path)
                    }
                } else {
                    _ = self.menuIcon("tool_\(desc.key)")
                }
            }
            for customApp in config.customOpenApps where customApp.enabled && !customApp.appPath.isEmpty {
                if self.cachedCustomAppExists(atPath: customApp.appPath),
                   seenAppPaths.insert(customApp.appPath).inserted {
                    appPaths.append(customApp.appPath)
                }
            }
            let extensions = Array(Set(
                config.newFileTypes
                    .filter { $0.enabled && !$0.normalizedExt.isEmpty }
                    .map { $0.normalizedExt.lowercased() }
            ))
            var folderPaths: [String] = []
            var seenFolderPaths = Set<String>()
            let sendDirs = MenuModelBuilder.effectiveCopyToDirs(for: config) + MenuModelBuilder.effectiveMoveToDirs(for: config)
            for dir in config.commonDirs + sendDirs {
                let expanded = MenuModelBuilder.expandTildePath(dir.path)
                if !expanded.isEmpty && seenFolderPaths.insert(expanded).inserted {
                    folderPaths.append(expanded)
                }
            }
            _ = self.cachedHas7zTool()
            _ = self.cachedHasCWEBPTool()
            for path in folderPaths {
                self.refreshFolderIconSync(forExpandedPath: path)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                _ = self.genericDocumentIcon()
                for ext in extensions {
                    _ = self.systemFileIcon(forExtension: ext)
                }
                for path in appPaths {
                    _ = self.cachedAppIcon(forPath: path)
                }
            }
        }
    }

    private func currentConfigStamp() -> ConfigFileStamp? {
        var st = stat()
        guard stat(ConfigStore.fileURL.path, &st) == 0 else { return nil }
        return ConfigFileStamp(
            ino: UInt64(st.st_ino),
            sec: st.st_mtimespec.tv_sec,
            nsec: st.st_mtimespec.tv_nsec,
            size: Int64(st.st_size)
        )
    }

    private func invalidateConfigCache() {
        cacheLock.lock()
        cachedConfig = nil
        cachedConfigStamp = nil
        appURLCache.removeAll()
        customAppExistsCache.removeAll()
        appIconCache.removeAll()
        folderIconCache.removeAll()
        has7zCache = nil
        hasCWEBPCache = nil
        cacheLock.unlock()
    }

    private func loadConfigCached() -> RightyConfig {
        let stamp = currentConfigStamp()
        cacheLock.lock()
        if let cached = cachedConfig, cachedConfigStamp == stamp {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let result = ConfigStore.loadWithStatus()
        // 解码失败时不把 .default 绑定到有效文件戳上，避免缓存中毒
        if result.didDecode {
            let postStamp = currentConfigStamp()
            cacheLock.lock()
            cachedConfig = result.config
            cachedConfigStamp = postStamp
            cacheLock.unlock()
        }
        return result.config
    }

    private func cachedAppURL(for descriptor: ToolboxDescriptor) -> URL? {
        let now = Date().timeIntervalSinceReferenceDate
        cacheLock.lock()
        if let entry = appURLCache[descriptor.key], now - entry.ts < dynamicCacheTTL {
            cacheLock.unlock()
            return entry.url
        }
        cacheLock.unlock()

        let resolved = ToolboxCatalog.appURL(for: descriptor)
        cacheLock.lock()
        if appURLCache.count >= maxCacheEntries {
            appURLCache = appURLCache.filter { now - $0.value.ts < dynamicCacheTTL }
            if appURLCache.count >= maxCacheEntries { appURLCache.removeAll(keepingCapacity: true) }
        }
        appURLCache[descriptor.key] = (resolved, now)
        cacheLock.unlock()
        return resolved
    }

    private func cachedCustomAppExists(atPath path: String) -> Bool {
        let now = Date().timeIntervalSinceReferenceDate
        cacheLock.lock()
        if let entry = customAppExistsCache[path], now - entry.ts < dynamicCacheTTL {
            cacheLock.unlock()
            return entry.exists
        }
        cacheLock.unlock()

        let exists = FileManager.default.fileExists(atPath: path)
        cacheLock.lock()
        if customAppExistsCache.count >= maxCacheEntries {
            customAppExistsCache.removeAll(keepingCapacity: true)
        }
        customAppExistsCache[path] = (exists, now)
        cacheLock.unlock()
        return exists
    }

    private func cachedHas7zTool() -> Bool {
        let now = Date().timeIntervalSinceReferenceDate
        cacheLock.lock()
        if let entry = has7zCache, now - entry.ts < dynamicCacheTTL {
            cacheLock.unlock()
            return entry.available
        }
        cacheLock.unlock()

        let available = ToolboxCatalog.find7zTool() != nil
        cacheLock.lock()
        has7zCache = (available, now)
        cacheLock.unlock()
        return available
    }

    private func cachedHasCWEBPTool() -> Bool {
        let now = Date().timeIntervalSinceReferenceDate
        cacheLock.lock()
        if let entry = hasCWEBPCache, now - entry.ts < dynamicCacheTTL {
            cacheLock.unlock()
            return entry.available
        }
        cacheLock.unlock()

        let available = ToolboxCatalog.findCWEBPTool() != nil
        cacheLock.lock()
        hasCWEBPCache = (available, now)
        cacheLock.unlock()
        return available
    }

    private func menuCopy(_ image: NSImage?) -> NSImage? {
        guard let image else { return nil }
        let copy = image.copy() as? NSImage ?? image
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    // 将多变体系统图标或大图栅格化为单帧 32×32px (16pt @2x) sRGB 位图，避免跨 XPC 序列化数十 MB
    private func rasterizeMenuIcon(_ source: NSImage) -> NSImage {
        let px = 32
        let ptSize = NSSize(width: 16, height: 16)
        var proposed = NSRect(x: 0, y: 0, width: px, height: px)
        guard let cg = source.cgImage(forProposedRect: &proposed, context: nil, hints: nil),
              cg.width > 0, cg.height > 0,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: px,
                  height: px,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            source.size = ptSize
            return source
        }
        ctx.interpolationQuality = .high
        let scale = CGFloat(px) / CGFloat(max(cg.width, cg.height))
        let drawW = CGFloat(cg.width) * scale
        let drawH = CGFloat(cg.height) * scale
        ctx.draw(cg, in: CGRect(x: (CGFloat(px) - drawW) / 2, y: (CGFloat(px) - drawH) / 2, width: drawW, height: drawH))
        guard let outCG = ctx.makeImage() else {
            source.size = ptSize
            return source
        }
        let rep = NSBitmapImageRep(cgImage: outCG)
        rep.size = ptSize
        let out = NSImage(size: ptSize)
        out.addRepresentation(rep)
        return out
    }

    private func cachedAppIcon(forPath path: String) -> NSImage? {
        cacheLock.lock()
        if let cached = appIconCache[path] {
            cacheLock.unlock()
            return menuCopy(cached)
        }
        cacheLock.unlock()

        let image = rasterizeMenuIcon(NSWorkspace.shared.icon(forFile: path))
        cacheLock.lock()
        if appIconCache.count >= maxCacheEntries {
            appIconCache.removeAll(keepingCapacity: true)
        }
        appIconCache[path] = image
        cacheLock.unlock()
        return menuCopy(image)
    }

    deinit {
        let center = NSWorkspace.shared.notificationCenter
        volumeObservers.forEach { center.removeObserver($0) }
        distributedObservers.forEach { DistributedNotificationCenter.default().removeObserver($0) }
    }

    private func refreshObservedDirectories() {
        let scope = loadConfigCached().diskScope
        var urls: Set<URL> = [URL(fileURLWithPath: "/")]
        if let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: [.volumeIsInternalKey, .volumeIsRootFileSystemKey],
            options: [.skipHiddenVolumes]
        ) {
            for volume in volumes {
                if scope == .systemAndExternal {
                    urls.insert(volume)
                } else {
                    let rv = try? volume.resourceValues(forKeys: [.volumeIsInternalKey, .volumeIsRootFileSystemKey])
                    if rv?.volumeIsInternal == true || rv?.volumeIsRootFileSystem == true {
                        urls.insert(volume)
                    }
                }
            }
        }
        FIFinderSyncController.default().directoryURLs = urls
    }

    private func observeVolumeChanges() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didMountNotification,
            NSWorkspace.didUnmountNotification,
            NSWorkspace.didRenameVolumeNotification,
        ]
        for name in names {
            volumeObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refreshObservedDirectories()
            })
        }
        distributedObservers.append(DistributedNotificationCenter.default().addObserver(
            forName: .rightyConfigChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.invalidateConfigCache()
            self?.refreshObservedDirectories()
            self?.prewarmDiskIconsInBackground()
        })
    }

    // MARK: - Menu

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForItems || menuKind == .contextualMenuForContainer else {
            return nil
        }

        let menu = NSMenu(title: "")
        menu.autoenablesItems = false

        let config = loadConfigCached()
        let lang = config.language
        let showIcons = config.showMenuIcons
        func icon(_ name: String) -> NSImage? {
            showIcons ? menuCopy(menuIcon(name)) : nil
        }
        let controller = FIFinderSyncController.default()
        let isContainer = (menuKind == .contextualMenuForContainer)
        // 分栏视图空白处右键时 Finder 仍可能返回父目录作为 selectedItemURLs，容器菜单只认 targetedURL
        let selected = isContainer ? [] : (controller.selectedItemURLs() ?? [])
        let targeted = controller.targetedURL()

        // 仅系统盘模式下忽略外接磁盘
        if config.diskScope == .systemOnly {
            let checkURLs = selected.isEmpty ? (targeted.map { [$0] } ?? []) : Array(selected.prefix(8))
            if checkURLs.contains(where: { MenuModelBuilder.isOnExternalVolume($0) }) {
                return nil
            }
        }

        // 废纸篓目录不展示小右键菜单
        let selectedPaths = selected.map(\.path)
        if MenuModelBuilder.isInTrash(selectedPaths: selectedPaths, targetedPath: targeted?.path) {
            return nil
        }

        // 黑名单目录检查：位于黑名单或其子目录内时不展示小右键菜单
        if MenuModelBuilder.isBlacklisted(
            selectedPaths: selectedPaths,
            targetedPath: targeted?.path,
            blacklistedDirs: config.blacklistedDirs
        ) {
            return nil
        }

        // 原样交给主程序，目录在哪边判断更准
        let context: [String: Any] = [
            "selected": selectedPaths,
            "targeted": targeted?.path ?? "",
            "isContainer": isContainer,
        ]
        logAsync("右键菜单: container=\(isContainer) selected=\(AppLog.summarize(paths: selectedPaths)) targeted=\(targeted?.path ?? "nil")")

        let isItemContext = !isContainer && !selected.isEmpty
        let plan = MenuModelBuilder.buildPlan(
            config: config,
            isItemContext: isItemContext,
            selected: selected,
            targeted: targeted,
            appURLResolver: { self.cachedAppURL(for: $0) },
            customAppExists: { self.cachedCustomAppExists(atPath: $0) },
            has7zTool: cachedHas7zTool(),
            hasCWEBPTool: cachedHasCWEBPTool()
        )

        // 新建文件（仅空白处）
        if plan.showNewFileMenu {
            let newFileTitle = L10n.t("新建文件", "New File", lang: lang)
            let newFileItem = NSMenuItem(title: newFileTitle, action: nil, keyEquivalent: "")
            newFileItem.image = icon("new_file")
            let newFileMenu = NSMenu(title: newFileTitle)
            newFileMenu.autoenablesItems = false

            let enabledTypes = config.newFileTypes.filter {
                $0.enabled && !$0.normalizedExt.isEmpty
            }
            for type in enabledTypes {
                let ext = type.normalizedExt
                let item = NSMenuItem(title: L10n.newFileName(for: type, lang: lang), action: #selector(createNewFile(_:)), keyEquivalent: "")
                item.target = self
                item.image = showIcons ? systemFileIcon(forExtension: ext) : nil
                item.tag = register(context: context, ext: ext, templatePath: type.templatePath)
                newFileMenu.addItem(item)
            }
            if enabledTypes.isEmpty {
                let empty = NSMenuItem(title: L10n.t("（没有可用的文件类型）", "(No file types enabled)", lang: lang), action: nil, keyEquivalent: "")
                empty.isEnabled = false
                newFileMenu.addItem(empty)
            }
            newFileMenu.addItem(.separator())
            let viaPanelItem = NSMenuItem(title: L10n.t("通过窗口创建新文件…", "New File via Save Panel…", lang: lang), action: #selector(createNewFileViaPanel(_:)), keyEquivalent: "")
            viaPanelItem.target = self
            viaPanelItem.image = showIcons ? genericDocumentIcon() : nil
            viaPanelItem.tag = register(context: context)
            newFileMenu.addItem(viaPanelItem)
            newFileItem.submenu = newFileMenu
            menu.addItem(newFileItem)
        }

        // 复制文件到… / 移动文件到…
        if plan.showCopyToMenu {
            let copyTitle = L10n.t("复制文件到…", "Copy to…", lang: lang)
            let copyToItem = NSMenuItem(title: copyTitle, action: nil, keyEquivalent: "")
            copyToItem.image = icon("send_to_copy")
            let copyMenu = NSMenu(title: copyTitle)
            copyMenu.autoenablesItems = false
            let copyDirs = MenuModelBuilder.effectiveCopyToDirs(for: config)
            for dir in copyDirs {
                let item = NSMenuItem(title: L10n.commonDirName(for: dir, lang: lang), action: #selector(copyToDirectory(_:)), keyEquivalent: "")
                item.target = self
                item.image = showIcons ? finderFolderIcon(path: dir.path) : nil
                item.tag = register(context: context, path: dir.path)
                copyMenu.addItem(item)
            }
            if !copyDirs.isEmpty {
                copyMenu.addItem(.separator())
            }
            let chooseCopy = NSMenuItem(title: L10n.t("选择文件夹…", "Choose Folder…", lang: lang), action: #selector(copyToDirectory(_:)), keyEquivalent: "")
            chooseCopy.target = self
            chooseCopy.image = icon("folder")
            chooseCopy.tag = register(context: context, path: nil)
            copyMenu.addItem(chooseCopy)
            copyToItem.submenu = copyMenu
            menu.addItem(copyToItem)
        }

        if plan.showMoveToMenu {
            let moveTitle = L10n.t("移动文件到…", "Move to…", lang: lang)
            let moveToItem = NSMenuItem(title: moveTitle, action: nil, keyEquivalent: "")
            moveToItem.image = icon("send_to_move")
            let moveMenu = NSMenu(title: moveTitle)
            moveMenu.autoenablesItems = false
            let moveDirs = MenuModelBuilder.effectiveMoveToDirs(for: config)
            for dir in moveDirs {
                let item = NSMenuItem(title: L10n.commonDirName(for: dir, lang: lang), action: #selector(moveToDirectory(_:)), keyEquivalent: "")
                item.target = self
                item.image = showIcons ? finderFolderIcon(path: dir.path) : nil
                item.tag = register(context: context, path: dir.path)
                moveMenu.addItem(item)
            }
            if !moveDirs.isEmpty {
                moveMenu.addItem(.separator())
            }
            let chooseMove = NSMenuItem(title: L10n.t("选择文件夹…", "Choose Folder…", lang: lang), action: #selector(moveToDirectory(_:)), keyEquivalent: "")
            chooseMove.target = self
            chooseMove.image = icon("folder")
            chooseMove.tag = register(context: context, path: nil)
            moveMenu.addItem(chooseMove)
            moveToItem.submenu = moveMenu
            menu.addItem(moveToItem)
        }

        // 常用目录（仅空白处）
        if plan.showCommonDirectoryMenu {
            let commonTitle = L10n.t("常用目录", "Favorite Folders", lang: lang)
            let commonItem = NSMenuItem(title: commonTitle, action: nil, keyEquivalent: "")
            commonItem.image = icon("common_dir")
            let commonMenu = NSMenu(title: commonTitle)
            commonMenu.autoenablesItems = false
            for dir in config.commonDirs {
                let item = NSMenuItem(title: L10n.commonDirName(for: dir, lang: lang), action: #selector(openCommonDirectory(_:)), keyEquivalent: "")
                item.target = self
                item.image = showIcons ? finderFolderIcon(path: dir.path) : nil
                item.tag = register(context: context, path: dir.path)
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

        // 文件（夹）图标
        if plan.showFileIconMenu {
            let iconTitle = L10n.t("文件（夹）图标", "Folder Icon", lang: lang)
            let iconRoot = NSMenuItem(title: iconTitle, action: nil, keyEquivalent: "")
            iconRoot.image = icon("file_icon")
            let iconSubmenu = NSMenu(title: iconTitle)
            iconSubmenu.autoenablesItems = false
            let enabledIcons = config.folderIcons.filter(\.enabled)
            for folderIcon in enabledIcons {
                let item = NSMenuItem(title: L10n.folderIconName(for: folderIcon, lang: lang), action: #selector(setFileIcon(_:)), keyEquivalent: "")
                item.target = self
                item.image = showIcons ? folderIconMenuImage(folderIcon) : nil
                item.tag = register(context: context, iconPath: folderIcon.imagePath)
                iconSubmenu.addItem(item)
            }
            if !enabledIcons.isEmpty {
                iconSubmenu.addItem(.separator())
            }
            let clearItem = NSMenuItem(title: L10n.t("删除自定义图标", "Remove Custom Icon", lang: lang), action: #selector(clearFileIcon(_:)), keyEquivalent: "")
            clearItem.target = self
            clearItem.image = showIcons ? (icon("clear_icon") ?? symbolMenuIcon("arrow.counterclockwise")) : nil
            clearItem.tag = register(context: context)
            iconSubmenu.addItem(clearItem)
            iconRoot.submenu = iconSubmenu
            menu.addItem(iconRoot)
        }

        // 剪切后的动态「粘贴（移动 N 项）」入口（空白处或单选文件夹，禁止粘贴到被剪切文件夹自身或其子目录）
        let pasteTargetDir = isItemContext ? selected.first : targeted
        if plan.showPasteCutMenu,
           let cutState = CutClipboardStore.activeState(),
           MenuModelBuilder.canPasteCut(paths: cutState.paths, into: pasteTargetDir) {
            let pasteTitle = L10n.t("粘贴（移动 \(cutState.paths.count) 项）", "Paste (Move \(cutState.paths.count) item(s))", lang: lang)
            let pasteItem = NSMenuItem(title: pasteTitle, action: #selector(pasteCutFiles(_:)), keyEquivalent: "")
            pasteItem.target = self
            pasteItem.image = showIcons ? (icon("tool_pasteCut") ?? symbolMenuIcon("doc.on.clipboard")) : nil
            pasteItem.tag = register(context: context)
            menu.addItem(pasteItem)
        }

        var groupSubmenus: [ToolboxGroup: NSMenu] = [:]
        for entry in plan.entries {
            let menuItem: NSMenuItem
            let isDestructiveItem: Bool
            switch entry {
            case .builtin(let item, let descriptor):
                let displayTitle = MenuModelBuilder.dynamicTitle(
                    for: item,
                    descriptor: descriptor,
                    allTargetsLocked: plan.allTargetsLocked,
                    singleSelectedName: plan.singleSelectedName,
                    lang: lang,
                    allFileExtensionsHidden: plan.allFileExtensionsHidden
                )
                let mi = NSMenuItem(title: displayTitle, action: #selector(runToolboxAction(_:)), keyEquivalent: "")
                mi.target = self
                if showIcons {
                    if item.key == "toggleLock" {
                        mi.image = icon(plan.allTargetsLocked ? "tool_unlockFile" : "tool_lockFile") ?? toolboxMenuIcon(descriptor)
                    } else {
                        mi.image = toolboxMenuIcon(descriptor)
                    }
                }
                let resolvedTargetState: Bool?
                if item.key == "toggleLock" {
                    resolvedTargetState = !plan.allTargetsLocked
                } else if item.key == "toggleFileExtension" {
                    resolvedTargetState = !plan.allFileExtensionsHidden
                } else {
                    resolvedTargetState = nil
                }
                mi.tag = register(context: context, toolboxKey: item.key, targetState: resolvedTargetState)
                menuItem = mi
                isDestructiveItem = MenuModelBuilder.destructiveToolboxKeys.contains(item.key)
            case .customApp(let app):
                let mi = NSMenuItem(title: app.name, action: #selector(openCustomApp(_:)), keyEquivalent: "")
                mi.target = self
                if showIcons {
                    mi.image = cachedAppIcon(forPath: app.appPath)
                }
                mi.tag = register(context: context, path: app.appPath, isTerminalApp: app.isTerminal)
                menuItem = mi
                isDestructiveItem = false
            }

            let group = entry.group
            if plan.shouldFold(group, grouping: config.menuGrouping) {
                if let submenu = groupSubmenus[group] {
                    if isDestructiveItem && !submenu.items.isEmpty && !(submenu.items.last?.isSeparatorItem ?? false) {
                        submenu.addItem(.separator())
                    }
                    submenu.addItem(menuItem)
                } else {
                    let groupTitle = L10n.groupTitle(group, lang: lang)
                    let parent = NSMenuItem(title: groupTitle, action: nil, keyEquivalent: "")
                    parent.image = showIcons ? (icon("group_\(group.rawValue)") ?? symbolMenuIcon(group.menuSymbol)) : nil
                    let submenu = NSMenu(title: groupTitle)
                    submenu.autoenablesItems = false
                    submenu.addItem(menuItem)
                    parent.submenu = submenu
                    groupSubmenus[group] = submenu
                    menu.addItem(parent)
                }
            } else {
                if isDestructiveItem && !menu.items.isEmpty && !(menu.items.last?.isSeparatorItem ?? false) {
                    menu.addItem(.separator())
                }
                menu.addItem(menuItem)
            }
        }

        return menu.items.isEmpty ? nil : menu
    }

    // MARK: - Actions

    @objc private func createNewFileViaPanel(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag] else {
            logAsync("窗口新建文件: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        send(makeCommand(.createFileViaPanel, payload: payload.context))
    }

    @objc private func createNewFile(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag], let ext = payload.ext else {
            logAsync("新建文件: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        var command = makeCommand(.createFile, payload: payload.context)
        command.ext = ext
        if let template = payload.templatePath, !template.isEmpty {
            command.templatePath = template
        }
        send(command)
    }

    @objc private func openCommonDirectory(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag], let path = payload.path, !path.isEmpty else {
            logAsync("打开目录: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        var command = PendingCommand(action: .openDirectory)
        command.path = path
        send(command)
    }

    @objc private func runToolboxAction(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag], let key = payload.toolboxKey else {
            logAsync("工具箱: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        var command = makeCommand(.toolbox, payload: payload.context)
        command.toolboxKey = key
        command.targetState = payload.targetState
        send(command)
    }

    @objc private func copyToDirectory(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag] else {
            logAsync("复制文件到: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        var command = makeCommand(.copyToDirectory, payload: payload.context)
        command.path = payload.path
        send(command)
    }

    @objc private func moveToDirectory(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag] else {
            logAsync("移动文件到: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        var command = makeCommand(.moveToDirectory, payload: payload.context)
        command.path = payload.path
        send(command)
    }

    @objc private func pasteCutFiles(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag] else {
            logAsync("粘贴剪切项: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        send(makeCommand(.pasteCutFiles, payload: payload.context))
    }

    @objc private func setFileIcon(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag], let iconPath = payload.iconPath else {
            logAsync("设置图标: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        var command = makeCommand(.setFileIcon, payload: payload.context)
        command.iconPath = iconPath
        send(command)
    }

    @objc private func clearFileIcon(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag] else {
            logAsync("删除自定义图标: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        send(makeCommand(.clearFileIcon, payload: payload.context))
    }

    @objc private func openCustomApp(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag], let appPath = payload.path, !appPath.isEmpty else {
            logAsync("自定义 App: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        var command = makeCommand(.openCustomApp, payload: payload.context)
        command.path = appPath
        command.isTerminalApp = payload.isTerminalApp
        send(command)
    }

    // MARK: - Helpers

    private func symbolMenuIcon(_ symbol: String) -> NSImage? {
        cacheLock.lock()
        if let cached = symbolIconCache[symbol] {
            cacheLock.unlock()
            return cached.copy() as? NSImage ?? cached
        }
        cacheLock.unlock()

        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else {
            return nil
        }
        image.isTemplate = true
        cacheLock.lock()
        if symbolIconCache.count >= maxCacheEntries {
            symbolIconCache.removeAll(keepingCapacity: true)
        }
        symbolIconCache[symbol] = image
        cacheLock.unlock()
        return image.copy() as? NSImage ?? image
    }

    private func folderIconMenuImage(_ item: FolderIconItem) -> NSImage? {
        if item.isBuiltin {
            return menuCopy(menuIcon("folder_\(item.key)") ?? menuIcon("folder"))
        }
        let now = Date().timeIntervalSinceReferenceDate
        let expandedPath = MenuModelBuilder.expandTildePath(item.imagePath)
        let cacheKey = "custom:\(expandedPath)"
        cacheLock.lock()
        if let entry = folderIconCache[cacheKey], now - entry.ts < dynamicCacheTTL {
            cacheLock.unlock()
            return menuCopy(entry.image)
        }
        cacheLock.unlock()

        guard !expandedPath.isEmpty,
              FileManager.default.fileExists(atPath: expandedPath),
              let rawImage = NSImage(contentsOfFile: expandedPath) else {
            return menuCopy(menuIcon("folder"))
        }
        let image = rasterizeMenuIcon(rawImage)
        cacheLock.lock()
        if folderIconCache.count >= maxCacheEntries {
            folderIconCache = folderIconCache.filter { now - $0.value.ts < dynamicCacheTTL }
            if folderIconCache.count >= maxCacheEntries { folderIconCache.removeAll(keepingCapacity: true) }
        }
        folderIconCache[cacheKey] = (image, now)
        cacheLock.unlock()
        return menuCopy(image)
    }

    private func toolboxMenuIcon(_ descriptor: ToolboxDescriptor) -> NSImage? {
        if let custom = descriptor.customMenuIcon {
            return menuCopy(menuIcon(custom))
        }
        if let appURL = cachedAppURL(for: descriptor) {
            return cachedAppIcon(forPath: appURL.path)
        }
        if let bundled = menuIcon("tool_\(descriptor.key)") {
            return menuCopy(bundled)
        }
        return symbolMenuIcon(descriptor.symbol) ?? genericDocumentIcon()
    }

    private func makeCommand(_ action: CommandAction, payload: [String: Any]) -> PendingCommand {
        var command = PendingCommand(action: action)
        command.selectedPaths = payload["selected"] as? [String] ?? []
        if let targeted = payload["targeted"] as? String, !targeted.isEmpty {
            command.targetedPath = targeted
        }
        command.isContainer = payload["isContainer"] as? Bool
        return command
    }

    // 入队、通知主程序，没运行时把它拉起来
    private func send(_ command: PendingCommand) {
        guard ConfigStore.enqueue(command) else {
            logAsync("右键动作入队失败: \(command.action.rawValue)")
            NSSound.beep()
            return
        }
        logAsync("右键动作: \(command.action.rawValue) selected=\(AppLog.summarize(paths: command.selectedPaths ?? [])) targeted=\(command.targetedPath ?? "nil") container=\(command.isContainer.map(String.init) ?? "-")")
        DistributedNotificationCenter.default().postNotificationName(
            .rightyCommand,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
        ensureMainAppRunning()
    }

    private func ensureMainAppRunning() {
        let appBundleID = ConfigStore.mainAppBundleID
        if NSWorkspace.shared.runningApplications.contains(where: {
            $0.bundleIdentifier == appBundleID && !$0.isTerminated
        }) {
            return
        }
        // RightyExt.appex -> PlugIns -> Contents -> Righty.app
        let appURL = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        configuration.createsNewApplicationInstance = false
        configuration.arguments = ["--background"]
        NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { [weak self] _, error in
            if let error {
                self?.logAsync("拉起主 App (--background) 失败，尝试无参数重试: \(error.localizedDescription)")
                let fallback = NSWorkspace.OpenConfiguration()
                fallback.activates = false
                fallback.addsToRecentItems = false
                fallback.createsNewApplicationInstance = false
                NSWorkspace.shared.openApplication(at: appURL, configuration: fallback) { [weak self] _, retryError in
                    if let retryError {
                        self?.logAsync("拉起主 App 重试仍失败: \(retryError.localizedDescription)")
                        DispatchQueue.main.async { NSSound.beep() }
                    } else {
                        self?.logAsync("已无参数拉起主 App")
                    }
                }
            } else {
                self?.logAsync("已拉起主 App")
            }
        }
    }

    // 目录在访达里显示的图标（stale-while-revalidate：永不在 menu(for:) 主线程阻塞等待未挂载盘或 SMB 共享）
    private func finderFolderIcon(path: String) -> NSImage? {
        let trimmed = MenuModelBuilder.expandTildePath(path)
        guard !trimmed.isEmpty else { return menuCopy(menuIcon("folder")) }
        let now = Date().timeIntervalSinceReferenceDate
        cacheLock.lock()
        let cachedEntry = folderIconCache[trimmed]
        let isFresh = cachedEntry.map { now - $0.ts < dynamicCacheTTL } ?? false
        let shouldScheduleRefresh = !isFresh && folderIconRefreshing.insert(trimmed).inserted
        cacheLock.unlock()

        if shouldScheduleRefresh {
            folderIconRefreshQueue.async { [weak self] in
                guard let self else { return }
                self.refreshFolderIconSync(forExpandedPath: trimmed)
                self.cacheLock.lock()
                self.folderIconRefreshing.remove(trimmed)
                self.cacheLock.unlock()
            }
        }
        return menuCopy(cachedEntry?.image ?? menuIcon("folder"))
    }

    private func refreshFolderIconSync(forExpandedPath trimmed: String) {
        let now = Date().timeIntervalSinceReferenceDate
        let image: NSImage
        if FileManager.default.fileExists(atPath: trimmed) {
            image = rasterizeMenuIcon(NSWorkspace.shared.icon(forFile: trimmed))
        } else if let fallback = menuIcon("folder") {
            image = fallback
        } else {
            return
        }
        cacheLock.lock()
        if folderIconCache.count >= maxCacheEntries {
            folderIconCache = folderIconCache.filter { now - $0.value.ts < dynamicCacheTTL }
            if folderIconCache.count >= maxCacheEntries { folderIconCache.removeAll(keepingCapacity: true) }
        }
        folderIconCache[trimmed] = (image, now)
        cacheLock.unlock()
    }

    private func genericDocumentIcon() -> NSImage? {
        cacheLock.lock()
        if let cached = genericDocIconCache {
            cacheLock.unlock()
            return menuCopy(cached)
        }
        cacheLock.unlock()

        let image = rasterizeMenuIcon(NSWorkspace.shared.icon(for: .data))
        cacheLock.lock()
        genericDocIconCache = image
        cacheLock.unlock()
        return menuCopy(image)
    }

    private func systemFileIcon(forExtension ext: String) -> NSImage? {
        let trimmed = NewFileType.normalizeExt(ext).lowercased()
        guard !trimmed.isEmpty else { return nil }
        cacheLock.lock()
        if let cached = systemFileIconCache[trimmed] {
            cacheLock.unlock()
            return menuCopy(cached)
        }
        cacheLock.unlock()

        let type = UTType(filenameExtension: trimmed) ?? .data
        let image = rasterizeMenuIcon(NSWorkspace.shared.icon(for: type))
        cacheLock.lock()
        if systemFileIconCache.count >= maxCacheEntries {
            systemFileIconCache.removeAll(keepingCapacity: true)
        }
        systemFileIconCache[trimmed] = image
        cacheLock.unlock()
        return menuCopy(image)
    }

    // 从包里读 16pt 和 @2x 两个尺寸的 PNG，合并成一个 NSImage 并内存缓存
    private func menuIcon(_ name: String) -> NSImage? {
        cacheLock.lock()
        if let cached = menuIconCache[name] {
            cacheLock.unlock()
            return cached
        }
        if missingMenuIcons.contains(name) {
            cacheLock.unlock()
            return nil
        }
        cacheLock.unlock()

        guard let directory = Bundle.main.resourceURL?.appendingPathComponent("MenuIcons", isDirectory: true) else {
            return nil
        }
        let image = NSImage(size: NSSize(width: 16, height: 16))
        var loaded = false
        for file in ["\(name).png", "\(name)@2x.png"] {
            if let data = try? Data(contentsOf: directory.appendingPathComponent(file)),
               let rep = NSBitmapImageRep(data: data) {
                rep.size = NSSize(width: 16, height: 16)
                image.addRepresentation(rep)
                loaded = true
            }
        }
        guard loaded else {
            cacheLock.lock()
            missingMenuIcons.insert(name)
            cacheLock.unlock()
            return nil
        }
        image.isTemplate = false
        cacheLock.lock()
        menuIconCache[name] = image
        cacheLock.unlock()
        return image
    }
}
