import Foundation

struct CommonDir: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var path: String
}

struct FolderIconItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var key: String
    var name: String
    // builtin:<key> 指向内置 512px PNG，其余为 CustomIcons/ 下的绝对路径
    var imagePath: String
    var enabled: Bool = true

    var isBuiltin: Bool {
        imagePath.hasPrefix("builtin:")
    }
}

enum TerminalOpenMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case newWindow
    case newTab

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newWindow: return "在新窗口里打开"
        case .newTab: return "在新标签页里打开"
        }
    }
}

struct CustomOpenApp: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var appPath: String
    var bundleID: String?
    var isTerminal: Bool = false
    var terminalOpenMode: TerminalOpenMode = .newTab
    var enabled: Bool = true

    init(
        id: UUID = UUID(),
        name: String,
        appPath: String,
        bundleID: String? = nil,
        isTerminal: Bool = false,
        terminalOpenMode: TerminalOpenMode = .newTab,
        enabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.appPath = appPath
        self.bundleID = bundleID
        self.isTerminal = isTerminal
        self.terminalOpenMode = terminalOpenMode
        self.enabled = enabled
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, appPath, bundleID, isTerminal, terminalOpenMode, enabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        appPath = try c.decode(String.self, forKey: .appPath)
        bundleID = try c.decodeIfPresent(String.self, forKey: .bundleID)
        isTerminal = try c.decodeIfPresent(Bool.self, forKey: .isTerminal) ?? false
        terminalOpenMode = try c.decodeIfPresent(TerminalOpenMode.self, forKey: .terminalOpenMode) ?? .newTab
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }
}

enum AppLanguage: String, Codable, CaseIterable, Identifiable, Hashable {
    case system
    case zhHans
    case en

    var id: String { rawValue }
}

enum AppAppearance: String, Codable, CaseIterable, Identifiable, Hashable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色玻璃"
        case .dark: return "深色玻璃"
        }
    }
}

enum DiskScope: String, Codable, CaseIterable, Identifiable {
    case systemOnly
    case systemAndExternal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .systemOnly: return "仅系统磁盘"
        case .systemAndExternal: return "系统磁盘 + 外接磁盘"
        }
    }
}

enum CloudTriggerModifier: String, Codable, CaseIterable, Identifiable, Hashable {
    case shift
    case option
    case control

    var id: String { rawValue }

    var title: String {
        switch self {
        case .shift: return "Shift (⇧)"
        case .option: return "Option (⌥)"
        case .control: return "Control (⌃)"
        }
    }
}

struct CloudMenuConfig: Codable, Equatable {
    var enableModifierRightClick: Bool = false
    var modifier: CloudTriggerModifier = .shift
    var enableMiddleClick: Bool = false

    var isAnyEnabled: Bool {
        enableModifierRightClick || enableMiddleClick
    }

    init(
        enableModifierRightClick: Bool = false,
        modifier: CloudTriggerModifier = .shift,
        enableMiddleClick: Bool = false
    ) {
        self.enableModifierRightClick = enableModifierRightClick
        self.modifier = modifier
        self.enableMiddleClick = enableMiddleClick
    }

    private enum CodingKeys: String, CodingKey {
        case enableModifierRightClick, modifier, enableMiddleClick
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enableModifierRightClick = try c.decodeIfPresent(Bool.self, forKey: .enableModifierRightClick) ?? false
        modifier = try c.decodeIfPresent(CloudTriggerModifier.self, forKey: .modifier) ?? .shift
        enableMiddleClick = try c.decodeIfPresent(Bool.self, forKey: .enableMiddleClick) ?? false
    }
}

struct MenuGroupingConfig: Codable, Equatable {
    // 全新安装默认全部折叠，保持右键菜单清爽；旧配置缺失字段时按原先值兼容解码
    var mergeFileOperations: Bool = true
    var mergeImageConversion: Bool = true
    var mergeOpenInApp: Bool = true
    var mergeArchive: Bool = true

    init(
        mergeFileOperations: Bool = true,
        mergeImageConversion: Bool = true,
        mergeOpenInApp: Bool = true,
        mergeArchive: Bool = true
    ) {
        self.mergeFileOperations = mergeFileOperations
        self.mergeImageConversion = mergeImageConversion
        self.mergeOpenInApp = mergeOpenInApp
        self.mergeArchive = mergeArchive
    }

    private enum CodingKeys: String, CodingKey {
        case mergeFileOperations, mergeImageConversion, mergeOpenInApp, mergeArchive
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mergeFileOperations = try container.decodeIfPresent(Bool.self, forKey: .mergeFileOperations) ?? false
        mergeImageConversion = try container.decodeIfPresent(Bool.self, forKey: .mergeImageConversion) ?? true
        mergeOpenInApp = try container.decodeIfPresent(Bool.self, forKey: .mergeOpenInApp) ?? true
        mergeArchive = try container.decodeIfPresent(Bool.self, forKey: .mergeArchive) ?? false
    }
}

enum BuiltinFolderIcons {
    static let all: [(key: String, name: String)] = [
        ("app", "应用"),
        ("apple", "Apple"),
        ("book", "书本"),
        ("calendar", "日历"),
        ("cloud", "云端"),
        ("code", "代码"),
        ("design", "设计"),
        ("document", "文档"),
        ("download", "下载"),
        ("favorite", "收藏"),
        ("mail", "邮件"),
        ("music", "音乐"),
        ("picture", "图片"),
        ("private", "私密"),
        ("video", "视频"),
        ("work", "工作"),
    ]

    static var defaultItems: [FolderIconItem] {
        all.map { FolderIconItem(key: $0.key, name: $0.name, imagePath: "builtin:\($0.key)") }
    }
}

struct NewFileType: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var ext: String
    // 为空就建空文件，否则复制模板
    var templatePath: String?
    var enabled: Bool = true

    // 去掉首尾空白和前导点号（如 " .md " -> "md"）
    var normalizedExt: String {
        Self.normalizeExt(ext)
    }

    static func builtinTemplatePath(forExt rawExt: String) -> String? {
        switch normalizeExt(rawExt).lowercased() {
        case "rtf": return "builtin:Blank.rtf"
        case "docx": return "builtin:Blank.docx"
        case "xlsx": return "builtin:Blank.xlsx"
        case "pptx": return "builtin:Blank.pptx"
        default: return nil
        }
    }

    var builtinTemplatePath: String? {
        Self.builtinTemplatePath(forExt: ext)
    }

    static func normalizeExt(_ raw: String) -> String {
        var cleaned = raw
            .replacingOccurrences(of: "/", with: "")
            .replacingOccurrences(of: "\\", with: "")
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "\0", with: "")
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
        while cleaned.hasPrefix(".") {
            cleaned.removeFirst()
        }
        while cleaned.contains("..") {
            cleaned = cleaned.replacingOccurrences(of: "..", with: ".")
        }
        while cleaned.hasPrefix(".") || cleaned.hasSuffix(".") {
            if cleaned.hasPrefix(".") { cleaned.removeFirst() }
            if cleaned.hasSuffix(".") { cleaned.removeLast() }
        }
        return cleaned
    }
}

struct RightyConfig: Codable, Equatable {
    // 内置类型列表的版本，升级时拿它判断要不要给旧配置补类型
    static let currentBuiltinTypesVersion = 3

    var commonDirs: [CommonDir]
    var newFileTypes: [NewFileType]
    var toolboxItems: [ToolboxItem]
    var showMenuIcons: Bool
    var autoOpenCreatedFile: Bool
    var showCommonDirectoryMenu: Bool
    var confirmPermanentDelete: Bool
    var builtinTypesVersion: Int
    // v1.1 新增：发送文件到、文件(夹)图标、自定义进入 App、右键菜单分组折叠、剪切隐藏选项
    var enableCopyToMenu: Bool
    var enableMoveToMenu: Bool
    var copyToDirs: [CommonDir]
    var moveToDirs: [CommonDir]
    var syncSendToWithCommonDirs: Bool
    var enableFileIconMenu: Bool
    var folderIcons: [FolderIconItem]
    var customOpenApps: [CustomOpenApp]
    var menuGrouping: MenuGroupingConfig
    var hideFilesWhenCutting: Bool
    var autoRenameCreatedFile: Bool
    var showMenuBarIcon: Bool
    var diskScope: DiskScope
    var blacklistedDirs: [String]
    var terminalOpenModes: [String: TerminalOpenMode]
    var copyRealPath: Bool
    var enableSoundFeedback: Bool
    var showActionHUD: Bool
    var cloudMenu: CloudMenuConfig
    var appearance: AppAppearance
    var language: AppLanguage

    static let defaultTerminalOpenModes: [String: TerminalOpenMode] = [
        "terminal": .newWindow,
        "openITerm2": .newTab,
        "openGhostty": .newTab,
        "openWarp": .newTab,
        "openTabby": .newTab,
        "openHyper": .newTab,
        "openKitty": .newTab,
        "openWezTerm": .newTab,
        "openAlacritty": .newTab,
    ]

    func terminalOpenMode(for key: String) -> TerminalOpenMode {
        terminalOpenModes[key] ?? Self.defaultTerminalOpenModes[key] ?? .newTab
    }

    init(
        commonDirs: [CommonDir],
        newFileTypes: [NewFileType],
        toolboxItems: [ToolboxItem] = ToolboxCatalog.defaultItems,
        showMenuIcons: Bool = true,
        autoOpenCreatedFile: Bool = false,
        showCommonDirectoryMenu: Bool = true,
        confirmPermanentDelete: Bool = true,
        builtinTypesVersion: Int = RightyConfig.currentBuiltinTypesVersion,
        enableCopyToMenu: Bool = true,
        enableMoveToMenu: Bool = true,
        copyToDirs: [CommonDir]? = nil,
        moveToDirs: [CommonDir]? = nil,
        syncSendToWithCommonDirs: Bool = false,
        enableFileIconMenu: Bool = true,
        folderIcons: [FolderIconItem] = BuiltinFolderIcons.defaultItems,
        customOpenApps: [CustomOpenApp] = [],
        menuGrouping: MenuGroupingConfig = MenuGroupingConfig(),
        hideFilesWhenCutting: Bool = false,
        autoRenameCreatedFile: Bool = false,
        showMenuBarIcon: Bool = true,
        diskScope: DiskScope = .systemAndExternal,
        blacklistedDirs: [String] = [],
        terminalOpenModes: [String: TerminalOpenMode] = RightyConfig.defaultTerminalOpenModes,
        copyRealPath: Bool = false,
        enableSoundFeedback: Bool = false,
        showActionHUD: Bool = true,
        cloudMenu: CloudMenuConfig = CloudMenuConfig(),
        appearance: AppAppearance = .system,
        language: AppLanguage = .system
    ) {
        self.commonDirs = commonDirs
        self.newFileTypes = newFileTypes
        self.toolboxItems = toolboxItems
        self.showMenuIcons = showMenuIcons
        self.autoOpenCreatedFile = autoOpenCreatedFile
        self.showCommonDirectoryMenu = showCommonDirectoryMenu
        self.confirmPermanentDelete = confirmPermanentDelete
        self.builtinTypesVersion = builtinTypesVersion
        self.enableCopyToMenu = enableCopyToMenu
        self.enableMoveToMenu = enableMoveToMenu
        self.copyToDirs = copyToDirs ?? Self.defaultSendToDirs()
        self.moveToDirs = moveToDirs ?? Self.defaultSendToDirs()
        self.syncSendToWithCommonDirs = syncSendToWithCommonDirs
        self.enableFileIconMenu = enableFileIconMenu
        self.folderIcons = folderIcons
        self.customOpenApps = customOpenApps
        self.menuGrouping = menuGrouping
        self.hideFilesWhenCutting = hideFilesWhenCutting
        self.autoRenameCreatedFile = autoRenameCreatedFile
        self.showMenuBarIcon = showMenuBarIcon
        self.diskScope = diskScope
        self.blacklistedDirs = blacklistedDirs
        self.terminalOpenModes = terminalOpenModes
        self.copyRealPath = copyRealPath
        self.enableSoundFeedback = enableSoundFeedback
        self.showActionHUD = showActionHUD
        self.cloudMenu = cloudMenu
        self.appearance = appearance
        self.language = language
    }

    static func defaultSendToDirs() -> [CommonDir] {
        [
            CommonDir(name: "桌面", path: "~/Desktop"),
            CommonDir(name: "下载", path: "~/Downloads"),
            CommonDir(name: "文稿", path: "~/Documents"),
        ]
    }

    // 旧版本的 config.json 里可能没有新字段，这边按默认值补上
    private enum CodingKeys: String, CodingKey {
        case commonDirs, newFileTypes, toolboxItems, showMenuIcons, autoOpenCreatedFile
        case showCommonDirectoryMenu, confirmPermanentDelete, builtinTypesVersion
        case enableCopyToMenu, enableMoveToMenu, copyToDirs, moveToDirs, syncSendToWithCommonDirs
        case enableFileIconMenu, folderIcons, customOpenApps, menuGrouping, hideFilesWhenCutting
        case autoRenameCreatedFile, showMenuBarIcon, diskScope, blacklistedDirs
        case terminalOpenModes, copyRealPath, enableSoundFeedback, showActionHUD, cloudMenu, appearance, language
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        commonDirs = (try? container.decodeIfPresent([CommonDir].self, forKey: .commonDirs)) ?? RightyConfig.default.commonDirs
        newFileTypes = (try? container.decodeIfPresent([NewFileType].self, forKey: .newFileTypes)) ?? RightyConfig.default.newFileTypes
        toolboxItems = (try? container.decodeIfPresent([ToolboxItem].self, forKey: .toolboxItems)) ?? RightyConfig.default.toolboxItems
        showMenuIcons = (try? container.decodeIfPresent(Bool.self, forKey: .showMenuIcons)) ?? true
        autoOpenCreatedFile = (try? container.decodeIfPresent(Bool.self, forKey: .autoOpenCreatedFile)) ?? false
        showCommonDirectoryMenu = (try? container.decodeIfPresent(Bool.self, forKey: .showCommonDirectoryMenu)) ?? true
        confirmPermanentDelete = (try? container.decodeIfPresent(Bool.self, forKey: .confirmPermanentDelete)) ?? true
        builtinTypesVersion = (try? container.decodeIfPresent(Int.self, forKey: .builtinTypesVersion)) ?? 1
        enableCopyToMenu = (try? container.decodeIfPresent(Bool.self, forKey: .enableCopyToMenu)) ?? true
        enableMoveToMenu = (try? container.decodeIfPresent(Bool.self, forKey: .enableMoveToMenu)) ?? true
        copyToDirs = (try? container.decodeIfPresent([CommonDir].self, forKey: .copyToDirs)) ?? Self.defaultSendToDirs()
        moveToDirs = (try? container.decodeIfPresent([CommonDir].self, forKey: .moveToDirs)) ?? Self.defaultSendToDirs()
        syncSendToWithCommonDirs = (try? container.decodeIfPresent(Bool.self, forKey: .syncSendToWithCommonDirs)) ?? false
        enableFileIconMenu = (try? container.decodeIfPresent(Bool.self, forKey: .enableFileIconMenu)) ?? true
        folderIcons = (try? container.decodeIfPresent([FolderIconItem].self, forKey: .folderIcons)) ?? BuiltinFolderIcons.defaultItems
        customOpenApps = (try? container.decodeIfPresent([CustomOpenApp].self, forKey: .customOpenApps)) ?? []
        menuGrouping = (try? container.decodeIfPresent(MenuGroupingConfig.self, forKey: .menuGrouping)) ?? MenuGroupingConfig(mergeFileOperations: false, mergeImageConversion: true, mergeOpenInApp: true, mergeArchive: false)
        hideFilesWhenCutting = (try? container.decodeIfPresent(Bool.self, forKey: .hideFilesWhenCutting)) ?? false
        autoRenameCreatedFile = (try? container.decodeIfPresent(Bool.self, forKey: .autoRenameCreatedFile)) ?? false
        showMenuBarIcon = (try? container.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon)) ?? true
        diskScope = (try? container.decodeIfPresent(DiskScope.self, forKey: .diskScope)) ?? .systemAndExternal
        blacklistedDirs = (try? container.decodeIfPresent([String].self, forKey: .blacklistedDirs)) ?? []
        terminalOpenModes = (try? container.decodeIfPresent([String: TerminalOpenMode].self, forKey: .terminalOpenModes)) ?? RightyConfig.defaultTerminalOpenModes
        copyRealPath = (try? container.decodeIfPresent(Bool.self, forKey: .copyRealPath)) ?? false
        enableSoundFeedback = (try? container.decodeIfPresent(Bool.self, forKey: .enableSoundFeedback)) ?? false
        showActionHUD = (try? container.decodeIfPresent(Bool.self, forKey: .showActionHUD)) ?? true
        cloudMenu = (try? container.decodeIfPresent(CloudMenuConfig.self, forKey: .cloudMenu)) ?? CloudMenuConfig()
        appearance = (try? container.decodeIfPresent(AppAppearance.self, forKey: .appearance)) ?? .system
        language = (try? container.decodeIfPresent(AppLanguage.self, forKey: .language)) ?? .system
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(commonDirs, forKey: .commonDirs)
        try container.encode(newFileTypes, forKey: .newFileTypes)
        try container.encode(toolboxItems, forKey: .toolboxItems)
        try container.encode(showMenuIcons, forKey: .showMenuIcons)
        try container.encode(autoOpenCreatedFile, forKey: .autoOpenCreatedFile)
        try container.encode(showCommonDirectoryMenu, forKey: .showCommonDirectoryMenu)
        try container.encode(confirmPermanentDelete, forKey: .confirmPermanentDelete)
        try container.encode(builtinTypesVersion, forKey: .builtinTypesVersion)
        try container.encode(enableCopyToMenu, forKey: .enableCopyToMenu)
        try container.encode(enableMoveToMenu, forKey: .enableMoveToMenu)
        try container.encode(copyToDirs, forKey: .copyToDirs)
        try container.encode(moveToDirs, forKey: .moveToDirs)
        try container.encode(syncSendToWithCommonDirs, forKey: .syncSendToWithCommonDirs)
        try container.encode(enableFileIconMenu, forKey: .enableFileIconMenu)
        try container.encode(folderIcons, forKey: .folderIcons)
        try container.encode(customOpenApps, forKey: .customOpenApps)
        try container.encode(menuGrouping, forKey: .menuGrouping)
        try container.encode(hideFilesWhenCutting, forKey: .hideFilesWhenCutting)
        try container.encode(autoRenameCreatedFile, forKey: .autoRenameCreatedFile)
        try container.encode(showMenuBarIcon, forKey: .showMenuBarIcon)
        try container.encode(diskScope, forKey: .diskScope)
        try container.encode(blacklistedDirs, forKey: .blacklistedDirs)
        try container.encode(terminalOpenModes, forKey: .terminalOpenModes)
        try container.encode(copyRealPath, forKey: .copyRealPath)
        try container.encode(enableSoundFeedback, forKey: .enableSoundFeedback)
        try container.encode(showActionHUD, forKey: .showActionHUD)
        try container.encode(cloudMenu, forKey: .cloudMenu)
        try container.encode(appearance, forKey: .appearance)
        try container.encode(language, forKey: .language)
    }

    // 版本升级时补齐新增的内置项，保留用户原来的开关和排序
    func mergingNewBuiltinTypes() -> RightyConfig {
        var merged = self

        if builtinTypesVersion < RightyConfig.currentBuiltinTypesVersion {
            let defaults = RightyConfig.default.newFileTypes
            var existing = Set(merged.newFileTypes.map { $0.normalizedExt.lowercased() })
            for type in defaults {
                let key = type.normalizedExt.lowercased()
                guard !key.isEmpty, !existing.contains(key) else { continue }
                merged.newFileTypes.append(type)
                existing.insert(key)
            }
            // 升级旧配置时给未绑模板的 RTF 项补上内置空白模板
            for idx in merged.newFileTypes.indices {
                if merged.newFileTypes[idx].normalizedExt.lowercased() == "rtf",
                   (merged.newFileTypes[idx].templatePath ?? "").isEmpty {
                    merged.newFileTypes[idx].templatePath = "builtin:Blank.rtf"
                }
            }
            merged.builtinTypesVersion = RightyConfig.currentBuiltinTypesVersion
        }

        merged.toolboxItems = Self.reconcileToolboxItems(merged.toolboxItems)
        merged.folderIcons = Self.reconcileFolderIcons(merged.folderIcons)
        merged.blacklistedDirs = Self.reconcileBlacklistedDirs(merged.blacklistedDirs)
        return merged
    }

    static func reconcileBlacklistedDirs(_ dirs: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in dirs {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = MenuModelBuilder.normalizedPath(trimmed).lowercased()
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(trimmed)
        }
        return result
    }

    static func reconcileFolderIcons(_ items: [FolderIconItem]) -> [FolderIconItem] {
        let validBuiltinKeys = Set(BuiltinFolderIcons.all.map(\.key))
        var seenBuiltin = Set<String>()
        var result: [FolderIconItem] = []

        for item in items {
            if item.isBuiltin {
                guard validBuiltinKeys.contains(item.key), !seenBuiltin.contains(item.key) else { continue }
                seenBuiltin.insert(item.key)
                result.append(item)
            } else {
                result.append(item)
            }
        }

        let defaults = BuiltinFolderIcons.defaultItems
        for defaultItem in defaults where !seenBuiltin.contains(defaultItem.key) {
            result.append(defaultItem)
            seenBuiltin.insert(defaultItem.key)
        }
        return result
    }

    static func reconcileToolboxItems(_ items: [ToolboxItem]) -> [ToolboxItem] {
        let validKeys = Set(ToolboxCatalog.descriptors.map(\.key))
        var seen = Set<String>()
        var result: [ToolboxItem] = []

        for item in items where validKeys.contains(item.key) && !seen.contains(item.key) {
            seen.insert(item.key)
            result.append(item)
        }

        // 将缺失的新增内置工具尽量插在默认前驱之后，保持合理分组位置
        let defaults = ToolboxCatalog.defaultItems
        for (defaultIndex, defaultItem) in defaults.enumerated() where !seen.contains(defaultItem.key) {
            var insertAt = result.endIndex
            if defaultIndex > 0 {
                for prevIndex in stride(from: defaultIndex - 1, through: 0, by: -1) {
                    let prevKey = defaults[prevIndex].key
                    if let existingIndex = result.firstIndex(where: { $0.key == prevKey }) {
                        insertAt = existingIndex + 1
                        break
                    }
                }
            }
            result.insert(defaultItem, at: insertAt)
            seen.insert(defaultItem.key)
        }

        return result
    }

    static var `default`: RightyConfig {
        RightyConfig(
            commonDirs: [
                CommonDir(name: "桌面", path: "~/Desktop"),
                CommonDir(name: "下载", path: "~/Downloads"),
                CommonDir(name: "文稿", path: "~/Documents"),
            ],
            newFileTypes: [
                // 默认只勾常用的几个
                NewFileType(name: "文本文件 (.txt)", ext: "txt"),
                NewFileType(name: "RTF 文档 (.rtf)", ext: "rtf", templatePath: "builtin:Blank.rtf"),
                NewFileType(name: "XML (.xml)", ext: "xml"),
                NewFileType(name: "Word 文档 (.docx)", ext: "docx", templatePath: "builtin:Blank.docx"),
                NewFileType(name: "Excel 表格 (.xlsx)", ext: "xlsx", templatePath: "builtin:Blank.xlsx"),
                NewFileType(name: "PPT 演示文稿 (.pptx)", ext: "pptx", templatePath: "builtin:Blank.pptx"),
                // 其余的在设置里自己勾
                NewFileType(name: "Markdown (.md)", ext: "md", enabled: false),
                NewFileType(name: "CSV 表格 (.csv)", ext: "csv", enabled: false),
                NewFileType(name: "JSON (.json)", ext: "json", enabled: false),
                NewFileType(name: "YAML (.yaml)", ext: "yaml", enabled: false),
                NewFileType(name: "HTML (.html)", ext: "html", enabled: false),
                NewFileType(name: "CSS 样式表 (.css)", ext: "css", enabled: false),
                NewFileType(name: "JavaScript (.js)", ext: "js", enabled: false),
                NewFileType(name: "TypeScript (.ts)", ext: "ts", enabled: false),
                NewFileType(name: "Shell 脚本 (.sh)", ext: "sh", enabled: false),
                NewFileType(name: "Python (.py)", ext: "py", enabled: false),
                NewFileType(name: "Java (.java)", ext: "java", enabled: false),
                NewFileType(name: "C 源文件 (.c)", ext: "c", enabled: false),
                NewFileType(name: "C++ 源文件 (.cpp)", ext: "cpp", enabled: false),
                NewFileType(name: "Swift (.swift)", ext: "swift", enabled: false),
                NewFileType(name: "Go (.go)", ext: "go", enabled: false),
                NewFileType(name: "SQL (.sql)", ext: "sql", enabled: false),
            ],
            toolboxItems: ToolboxCatalog.defaultItems
        )
    }
}

// 扩展只负责入队，这些动作由主程序执行
enum CommandAction: String, Codable {
    case openDirectory
    case createFile
    case createFileViaPanel
    case toolbox
    case copyToDirectory
    case moveToDirectory
    case pasteCutFiles
    case setFileIcon
    case clearFileIcon
    case openCustomApp
}

struct PendingCommand: Codable, Equatable {
    var action: CommandAction
    var path: String?
    var ext: String?
    var templatePath: String?
    var toolboxKey: String?
    var iconPath: String?
    var isTerminalApp: Bool?
    var targetState: Bool? = nil
    // 右键时的原始上下文，主程序靠这几个字段找目标目录
    var selectedPaths: [String]?
    var targetedPath: String?
    var isContainer: Bool?
    var createdAt: TimeInterval = Date().timeIntervalSince1970
}

extension Notification.Name {
    // 队列里有新动作
    static let rightyCommand = Notification.Name("com.dzwin.righty.command")
    // 扩展改了配置文件
    static let rightyConfigChanged = Notification.Name("com.dzwin.righty.configChanged")
    // 切换页面或关闭窗口前提交行内编辑
    static let rightyCommitInlineEdits = Notification.Name("com.dzwin.righty.commitInlineEdits")
    // 单实例保护：通知已在运行的实例唤起主设置窗口
    static let rightyReopenMainWindow = Notification.Name("com.dzwin.righty.reopenMainWindow")
}

// 配置和动作队列都在 ~/Library/Application Support/Righty。
// 扩展跑在沙盒里，NSHomeDirectory() 拿到的是容器目录，所以用 getpwuid 取真实主目录。
enum ConfigStore {
    static let appFolderName = "Righty"
    static let mainAppBundleID = "com.dzwin.righty"
    static let extensionBundleID = "com.dzwin.righty.finder"
    private static let drainLock = NSLock()

    // 用线程安全的 getpwuid_r 取一次真实主目录（扩展沙盒内 NSHomeDirectory() 指向容器）
    static let realHomeDirectory: String = {
        var pw = passwd()
        var result: UnsafeMutablePointer<passwd>?
        var bufLen = Int(sysconf(_SC_GETPW_R_SIZE_MAX))
        if bufLen <= 0 { bufLen = 16384 }
        let buf = UnsafeMutablePointer<CChar>.allocate(capacity: bufLen)
        defer { buf.deallocate() }
        if getpwuid_r(getuid(), &pw, buf, bufLen, &result) == 0,
           result != nil,
           let dir = pw.pw_dir {
            return String(cString: dir)
        }
        return NSHomeDirectory()
    }()

    // 用 lstat 判断路径项是否存在，悬空符号链接也能识别
    static func entryExists(atPath path: String) -> Bool {
        guard !path.isEmpty else { return false }
        var st = stat()
        return lstat(path, &st) == 0
    }

    static var directoryURL: URL {
        URL(fileURLWithPath: realHomeDirectory, isDirectory: true)
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent(appFolderName, isDirectory: true)
    }

    static var fileURL: URL {
        directoryURL.appendingPathComponent("config.json")
    }

    static var commandsDirectoryURL: URL {
        directoryURL.appendingPathComponent("commands", isDirectory: true)
    }

    static var customIconsDirectoryURL: URL {
        directoryURL.appendingPathComponent("CustomIcons", isDirectory: true)
    }

    static func load() -> RightyConfig {
        loadWithStatus().config
    }

    // 导入配置前做结构校验，防止误选非配置 JSON 覆盖现有设置
    static func validateAndDecode(_ data: Data, lang: AppLanguage = .system) throws -> RightyConfig {
        let raw = try JSONSerialization.jsonObject(with: data)
        guard let dict = raw as? [String: Any] else {
            throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: L10n.t("JSON 根节点必须是对象", "JSON root must be an object", lang: lang)])
        }
        let knownKeys: Set<String> = [
            "commonDirs", "newFileTypes", "toolboxItems", "showMenuIcons", "autoOpenCreatedFile",
            "showCommonDirectoryMenu", "confirmPermanentDelete", "builtinTypesVersion",
            "enableCopyToMenu", "enableMoveToMenu", "copyToDirs", "moveToDirs", "syncSendToWithCommonDirs",
            "enableFileIconMenu", "folderIcons", "customOpenApps", "menuGrouping", "hideFilesWhenCutting",
            "autoRenameCreatedFile", "showMenuBarIcon", "diskScope", "blacklistedDirs",
            "terminalOpenModes", "copyRealPath", "enableSoundFeedback", "showActionHUD",
            "cloudMenu", "appearance", "language",
        ]
        guard !knownKeys.intersection(dict.keys).isEmpty else {
            throw NSError(domain: "Righty", code: 2, userInfo: [NSLocalizedDescriptionKey: L10n.t("未识别到 Righty 配置字段", "No recognized Righty configuration fields found", lang: lang)])
        }
        let decoded = try JSONDecoder().decode(RightyConfig.self, from: data)
        return decoded.mergingNewBuiltinTypes()
    }

    // 读取配置；JSON 损坏时先备份再回退默认配置，避免直接覆写丢失
    static func loadWithStatus() -> (config: RightyConfig, needsSave: Bool, didDecode: Bool) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else {
            return (.default, true, true)
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try JSONDecoder().decode(RightyConfig.self, from: data)
            let merged = decoded.mergingNewBuiltinTypes()
            return (merged, merged != decoded, true)
        } catch {
            // 备份损坏的 config.json，防止启动自动保存永久擦除用户数据
            let ts = Int(Date().timeIntervalSince1970)
            let backupURL = directoryURL.appendingPathComponent("config.json.corrupt-\(ts)")
            if !fm.fileExists(atPath: backupURL.path) {
                try? fm.copyItem(at: fileURL, to: backupURL)
            }
            AppLog.write("配置解码失败，已备份至 \(backupURL.lastPathComponent) 并回退默认配置: \(error.localizedDescription)")
            return (.default, false, false)
        }
    }

    static func save(_ config: RightyConfig) {
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(config)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("Righty: 保存配置失败: \(error)")
        }
    }

    // MARK: - 动作队列

    static let commandExpirationSeconds: TimeInterval = 60

    @discardableResult
    static func enqueue(_ command: PendingCommand, in directoryURL: URL = commandsDirectoryURL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(command)
            let name = String(format: "%.6f-%@.json", command.createdAt, UUID().uuidString)
            try data.write(to: directoryURL.appendingPathComponent(name), options: .atomic)
            return true
        } catch {
            NSLog("Righty: 写入动作队列失败: \(error)")
            AppLog.writeAsync("写入动作队列失败: \(error.localizedDescription)")
            return false
        }
    }

    // 按文件名（时间戳）顺序取走并删除队列里的动作（加锁并先原子改名认领，避免并发重复消费；过期超过 60s 的陈旧命令自动丢弃）
    static func drainCommands(
        maxAge: TimeInterval = commandExpirationSeconds,
        in directoryURL: URL = commandsDirectoryURL
    ) -> [PendingCommand] {
        drainLock.lock()
        defer { drainLock.unlock() }

        let fileManager = FileManager.default
        guard let names = try? fileManager.contentsOfDirectory(atPath: directoryURL.path) else {
            return []
        }
        var commands: [PendingCommand] = []
        var droppedExpiredCount = 0
        let now = Date()
        let nowEpoch = now.timeIntervalSince1970
        for name in names.sorted() {
            // 清理超过 2 分钟未删掉的残留临时队列文件
            if name.contains(".processing-") {
                let staleURL = directoryURL.appendingPathComponent(name)
                if let mtime = (try? fileManager.attributesOfItem(atPath: staleURL.path)[.modificationDate]) as? Date,
                   now.timeIntervalSince(mtime) > 120 {
                    try? fileManager.removeItem(at: staleURL)
                }
                continue
            }
            guard name.hasSuffix(".json") else { continue }
            let sourceURL = directoryURL.appendingPathComponent(name)
            let claimedURL = directoryURL.appendingPathComponent("\(name).processing-\(UUID().uuidString)")
            do {
                try fileManager.moveItem(at: sourceURL, to: claimedURL)
            } catch {
                continue
            }
            do {
                let data = try Data(contentsOf: claimedURL)
                let command = try JSONDecoder().decode(PendingCommand.self, from: data)
                if maxAge > 0, command.createdAt > 0, (nowEpoch - command.createdAt) > maxAge {
                    droppedExpiredCount += 1
                } else {
                    commands.append(command)
                }
            } catch {
                AppLog.write("动作队列解码失败，已丢弃 \(name): \(error.localizedDescription)")
            }
            try? fileManager.removeItem(at: claimedURL)
        }
        if droppedExpiredCount > 0 {
            AppLog.writeAsync("动作队列已丢弃 \(droppedExpiredCount) 条过期命令（>\(Int(maxAge))s）")
        }
        return commands
    }
}
