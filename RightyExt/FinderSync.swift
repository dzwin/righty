import Cocoa
import FinderSync
import UniformTypeIdentifiers

// 访达右键扩展。只负责生成菜单和入队，真正的动作由主程序执行。
final class FinderSync: FIFinderSync {

    // 点击菜单项时用 tag 回来查参数。Finder 转发菜单时 representedObject 会丢，但 tag 还在。
    private struct ActionPayload {
        var context: [String: Any]
        var path: String?
        var ext: String?
        var templatePath: String?
        var toolboxKey: String?
    }

    private var payloads: [Int: ActionPayload] = [:]
    private var nextTag = 1

    private func register(
        context: [String: Any],
        path: String? = nil,
        ext: String? = nil,
        templatePath: String? = nil,
        toolboxKey: String? = nil
    ) -> Int {
        let tag = nextTag
        nextTag += 1
        payloads[tag] = ActionPayload(context: context, path: path, ext: ext, templatePath: templatePath, toolboxKey: toolboxKey)
        return tag
    }

    override init() {
        super.init()
        // 系统盘和外置卷都挂上
        var urls: Set<URL> = [URL(fileURLWithPath: "/")]
        if let volumes = try? FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: "/Volumes"),
            includingPropertiesForKeys: nil
        ) {
            urls.formUnion(volumes)
        }
        FIFinderSyncController.default().directoryURLs = urls
    }

    // MARK: - Menu

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForItems || menuKind == .contextualMenuForContainer else {
            return nil
        }

        payloads.removeAll(keepingCapacity: true)
        nextTag = 1

        let menu = NSMenu(title: "")
        menu.autoenablesItems = false

        let config = ConfigStore.load()
        let showIcons = config.showMenuIcons
        func icon(_ name: String) -> NSImage? {
            showIcons ? menuIcon(name) : nil
        }
        let controller = FIFinderSyncController.default()
        let selected = controller.selectedItemURLs() ?? []
        let targeted = controller.targetedURL()

        // 原样交给主程序，目录在哪边判断更准
        let context: [String: Any] = [
            "selected": selected.map(\.path),
            "targeted": targeted?.path ?? "",
            "isContainer": menuKind == .contextualMenuForContainer,
        ]
        AppLog.write("右键菜单: container=\(menuKind == .contextualMenuForContainer) selected=\(selected.map(\.path)) targeted=\(targeted?.path ?? "nil")")

        // 新建文件
        let newFileItem = NSMenuItem(title: "新建文件", action: nil, keyEquivalent: "")
        newFileItem.image = icon("new_file")
        let newFileMenu = NSMenu(title: "新建文件")
        newFileMenu.autoenablesItems = false
        let viaPanelItem = NSMenuItem(title: "通过窗口创建新文件", action: #selector(createNewFileViaPanel(_:)), keyEquivalent: "")
        viaPanelItem.target = self
        viaPanelItem.image = showIcons ? genericDocumentIcon() : nil
        viaPanelItem.tag = register(context: context)
        newFileMenu.addItem(viaPanelItem)

        let enabledTypes = config.newFileTypes.filter {
            $0.enabled && !$0.ext.trimmingCharacters(in: .whitespaces).isEmpty
        }
        for type in enabledTypes {
            let item = NSMenuItem(title: type.name, action: #selector(createNewFile(_:)), keyEquivalent: "")
            item.target = self
            // 和超级右键一样，用系统给这个后缀分配的默认图标
            item.image = showIcons ? systemFileIcon(forExtension: type.ext) : nil
            item.tag = register(context: context, ext: type.ext, templatePath: type.templatePath)
            newFileMenu.addItem(item)
        }
        if enabledTypes.isEmpty {
            let empty = NSMenuItem(title: "（没有可用的文件类型）", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            newFileMenu.addItem(empty)
        }
        newFileItem.submenu = newFileMenu
        menu.addItem(newFileItem)

        // 常用目录
        if config.showCommonDirectoryMenu {
            let commonItem = NSMenuItem(title: "常用目录", action: nil, keyEquivalent: "")
            commonItem.image = icon("common_dir")
            let commonMenu = NSMenu(title: "常用目录")
            commonMenu.autoenablesItems = false
            for dir in config.commonDirs {
                let item = NSMenuItem(title: dir.name, action: #selector(openCommonDirectory(_:)), keyEquivalent: "")
                item.target = self
                item.image = showIcons ? finderFolderIcon(path: dir.path) : nil
                item.tag = register(context: context, path: dir.path)
                commonMenu.addItem(item)
            }
            if config.commonDirs.isEmpty {
                let empty = NSMenuItem(title: "（暂无常用目录）", action: nil, keyEquivalent: "")
                empty.isEnabled = false
                commonMenu.addItem(empty)
            }
            commonItem.submenu = commonMenu
            menu.addItem(commonItem)
        }

        // 工具箱项目，按选中内容决定哪些出现
        let isItemContext = menuKind == .contextualMenuForItems && !selected.isEmpty
        let hasImage = selected.contains { ToolboxCatalog.isImageURL($0) }
        let hasArchive = selected.contains { ToolboxCatalog.isArchiveURL($0) }
        for entry in config.toolboxItems where entry.enabled {
            guard let descriptor = ToolboxCatalog.descriptor(for: entry.key) else { continue }
            if entry.key == "addCommonDir" && !config.showCommonDirectoryMenu { continue }
            if !isToolboxAvailable(descriptor, isItemContext: isItemContext, hasImage: hasImage, hasArchive: hasArchive) { continue }
            let item = NSMenuItem(title: entry.name, action: #selector(runToolboxAction(_:)), keyEquivalent: "")
            item.target = self
            item.image = showIcons ? toolboxMenuIcon(descriptor) : nil
            item.tag = register(context: context, toolboxKey: entry.key)
            menu.addItem(item)
        }

        return menu
    }

    // MARK: - Actions

    @objc private func createNewFileViaPanel(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag] else {
            AppLog.write("窗口新建文件: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        send(makeCommand(.createFileViaPanel, payload: payload.context))
    }

    @objc private func createNewFile(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag], let ext = payload.ext else {
            AppLog.write("新建文件: 菜单参数丢失 tag=\(sender.tag)")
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
            AppLog.write("打开目录: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        var command = PendingCommand(action: .openDirectory)
        command.path = path
        send(command)
    }

    @objc private func runToolboxAction(_ sender: NSMenuItem) {
        guard let payload = payloads[sender.tag], let key = payload.toolboxKey else {
            AppLog.write("工具箱: 菜单参数丢失 tag=\(sender.tag)")
            NSSound.beep()
            return
        }
        var command = makeCommand(.toolbox, payload: payload.context)
        command.toolboxKey = key
        send(command)
    }

    // MARK: - Helpers

    private func isToolboxAvailable(_ descriptor: ToolboxDescriptor, isItemContext: Bool, hasImage: Bool, hasArchive: Bool) -> Bool {
        if descriptor.appBundleID != nil || descriptor.appName != nil {
            if ToolboxCatalog.appURL(for: descriptor) == nil { return false }
        }
        switch descriptor.context {
        case .any: return true
        case .items: return isItemContext
        case .images: return isItemContext && hasImage
        case .archives: return isItemContext && hasArchive
        }
    }

    private func toolboxMenuIcon(_ descriptor: ToolboxDescriptor) -> NSImage? {
        if let custom = descriptor.customMenuIcon {
            return menuIcon(custom)
        }
        if let appURL = ToolboxCatalog.appURL(for: descriptor) {
            let image = NSWorkspace.shared.icon(forFile: appURL.path)
            image.size = NSSize(width: 16, height: 16)
            return image
        }
        if let bundled = menuIcon("tool_\(descriptor.key)") {
            return bundled
        }
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        guard let image = NSImage(systemSymbolName: descriptor.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else {
            return genericDocumentIcon()
        }
        image.isTemplate = true
        return image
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
        ConfigStore.enqueue(command)
        AppLog.write("右键动作: \(command.action.rawValue) selected=\(command.selectedPaths ?? []) targeted=\(command.targetedPath ?? "nil") container=\(command.isContainer.map(String.init) ?? "-")")
        DistributedNotificationCenter.default().postNotificationName(
            .rightyCommand,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
        ensureMainAppRunning()
    }

    private func ensureMainAppRunning() {
        let appBundleID = "com.dzwin.righty"
        if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == appBundleID }) {
            return
        }
        // RightyExt.appex -> PlugIns -> Contents -> 小右键.app
        let appURL = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { _, error in
            if let error = error {
                AppLog.write("拉起主 App 失败: \(error.localizedDescription)")
            } else {
                AppLog.write("已拉起主 App")
            }
        }
    }

    // 目录在访达里显示的图标
    private func finderFolderIcon(path: String) -> NSImage? {
        guard !path.isEmpty else { return menuIcon("folder") }
        let image = NSWorkspace.shared.icon(forFile: path)
        image.size = NSSize(width: 16, height: 16)
        return image
    }

    // 空白文档的通用图标
    private func genericDocumentIcon() -> NSImage? {
        let image = NSWorkspace.shared.icon(for: .data)
        image.size = NSSize(width: 16, height: 16)
        return image
    }

    // 后缀对应的系统默认文稿图标
    private func systemFileIcon(forExtension ext: String) -> NSImage? {
        let trimmed = ext.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let type = UTType(filenameExtension: trimmed) ?? .data
        let image = NSWorkspace.shared.icon(for: type)
        image.size = NSSize(width: 16, height: 16)
        return image
    }

    // 从包里读 16pt 和 @2x 两个尺寸的 PNG，合并成一个 NSImage
    private func menuIcon(_ name: String) -> NSImage? {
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
        guard loaded else { return nil }
        image.isTemplate = false
        return image
    }
}
