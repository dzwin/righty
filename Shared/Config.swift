import Foundation

struct CommonDir: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var path: String
}

struct NewFileType: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String
    var ext: String
    // 为空就建空文件，否则复制模板
    var templatePath: String?
    var enabled: Bool = true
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

    init(
        commonDirs: [CommonDir],
        newFileTypes: [NewFileType],
        toolboxItems: [ToolboxItem] = ToolboxCatalog.defaultItems,
        showMenuIcons: Bool = true,
        autoOpenCreatedFile: Bool = false,
        showCommonDirectoryMenu: Bool = true,
        confirmPermanentDelete: Bool = true,
        builtinTypesVersion: Int = RightyConfig.currentBuiltinTypesVersion
    ) {
        self.commonDirs = commonDirs
        self.newFileTypes = newFileTypes
        self.toolboxItems = toolboxItems
        self.showMenuIcons = showMenuIcons
        self.autoOpenCreatedFile = autoOpenCreatedFile
        self.showCommonDirectoryMenu = showCommonDirectoryMenu
        self.confirmPermanentDelete = confirmPermanentDelete
        self.builtinTypesVersion = builtinTypesVersion
    }

    // 旧版本的 config.json 里可能没有新字段，这边按默认值补上
    private enum CodingKeys: String, CodingKey {
        case commonDirs, newFileTypes, toolboxItems, showMenuIcons, autoOpenCreatedFile
        case showCommonDirectoryMenu, confirmPermanentDelete, builtinTypesVersion
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        commonDirs = try container.decodeIfPresent([CommonDir].self, forKey: .commonDirs) ?? RightyConfig.default.commonDirs
        newFileTypes = try container.decodeIfPresent([NewFileType].self, forKey: .newFileTypes) ?? RightyConfig.default.newFileTypes
        toolboxItems = try container.decodeIfPresent([ToolboxItem].self, forKey: .toolboxItems) ?? RightyConfig.default.toolboxItems
        showMenuIcons = try container.decodeIfPresent(Bool.self, forKey: .showMenuIcons) ?? true
        autoOpenCreatedFile = try container.decodeIfPresent(Bool.self, forKey: .autoOpenCreatedFile) ?? false
        showCommonDirectoryMenu = try container.decodeIfPresent(Bool.self, forKey: .showCommonDirectoryMenu) ?? true
        confirmPermanentDelete = try container.decodeIfPresent(Bool.self, forKey: .confirmPermanentDelete) ?? true
        builtinTypesVersion = try container.decodeIfPresent(Int.self, forKey: .builtinTypesVersion) ?? 1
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
    }

    // 升级内置类型：按新版默认值调整内置项的勾选，补上缺少的类型，再把内置项排到前面
    func mergingNewBuiltinTypes() -> RightyConfig {
        guard builtinTypesVersion < RightyConfig.currentBuiltinTypesVersion else { return self }
        var merged = self
        let defaults = RightyConfig.default.newFileTypes
        let defaultByExt = Dictionary(uniqueKeysWithValues: defaults.map { ($0.ext.lowercased(), $0) })

        for index in merged.newFileTypes.indices {
            if let type = defaultByExt[merged.newFileTypes[index].ext.lowercased()] {
                merged.newFileTypes[index].enabled = type.enabled
            }
        }

        var existing = Set(merged.newFileTypes.map { $0.ext.lowercased() })
        for type in defaults where !existing.contains(type.ext.lowercased()) {
            merged.newFileTypes.append(type)
            existing.insert(type.ext.lowercased())
        }

        let order = Dictionary(uniqueKeysWithValues: defaults.enumerated().map { ($1.ext.lowercased(), $0) })
        merged.newFileTypes = merged.newFileTypes.enumerated().sorted { lhs, rhs in
            let l = order[lhs.element.ext.lowercased()] ?? Int.max
            let r = order[rhs.element.ext.lowercased()] ?? Int.max
            return l == r ? lhs.offset < rhs.offset : l < r
        }.map(\.element)

        merged.builtinTypesVersion = RightyConfig.currentBuiltinTypesVersion
        return merged
    }

    static var `default`: RightyConfig {
        let home = NSHomeDirectory()
        return RightyConfig(
            commonDirs: [
                CommonDir(name: "桌面", path: home + "/Desktop"),
                CommonDir(name: "下载", path: home + "/Downloads"),
                CommonDir(name: "文稿", path: home + "/Documents"),
            ],
            newFileTypes: [
                // 默认只勾常用的几个
                NewFileType(name: "文本文件 (.txt)", ext: "txt"),
                NewFileType(name: "RTF 文档 (.rtf)", ext: "rtf"),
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
}

struct PendingCommand: Codable, Equatable {
    var action: CommandAction
    var path: String?
    var ext: String?
    var templatePath: String?
    var toolboxKey: String?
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
}

// 配置和动作队列都在 ~/Library/Application Support/Righty。
// 扩展跑在沙盒里，NSHomeDirectory() 拿到的是容器目录，所以用 getpwuid 取真实主目录。
enum ConfigStore {
    static let appFolderName = "Righty"

    static var realHomeDirectory: String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return String(cString: dir)
        }
        return NSHomeDirectory()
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

    static func load() -> RightyConfig {
        guard let data = try? Data(contentsOf: fileURL),
              let config = try? JSONDecoder().decode(RightyConfig.self, from: data) else {
            return .default
        }
        return config.mergingNewBuiltinTypes()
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

    static func enqueue(_ command: PendingCommand) {
        do {
            try FileManager.default.createDirectory(at: commandsDirectoryURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(command)
            let name = String(format: "%.6f-%@.json", command.createdAt, UUID().uuidString)
            try data.write(to: commandsDirectoryURL.appendingPathComponent(name), options: .atomic)
        } catch {
            NSLog("Righty: 写入动作队列失败: \(error)")
        }
    }

    // 按文件名（时间戳）顺序取走并删除队列里的动作
    static func drainCommands() -> [PendingCommand] {
        let fileManager = FileManager.default
        guard let names = try? fileManager.contentsOfDirectory(atPath: commandsDirectoryURL.path) else {
            return []
        }
        var commands: [PendingCommand] = []
        for name in names.sorted() where name.hasSuffix(".json") {
            let url = commandsDirectoryURL.appendingPathComponent(name)
            if let data = try? Data(contentsOf: url),
               let command = try? JSONDecoder().decode(PendingCommand.self, from: data) {
                commands.append(command)
            }
            try? fileManager.removeItem(at: url)
        }
        return commands
    }
}
