import AppKit
import UniformTypeIdentifiers

struct ToolboxItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var key: String
    var name: String
    var enabled: Bool = true
}

enum ToolboxContext {
    case any
    case items
    case images
    case archives
}

struct ToolboxDescriptor {
    let key: String
    let name: String
    let symbol: String
    let enabledByDefault: Bool
    let context: ToolboxContext
    let hint: String
    let appBundleID: String?
    let appName: String?
    let isTerminalApp: Bool
    let customMenuIcon: String?

    init(
        key: String,
        name: String,
        symbol: String,
        enabledByDefault: Bool = true,
        context: ToolboxContext = .any,
        hint: String = "",
        appBundleID: String? = nil,
        appName: String? = nil,
        isTerminalApp: Bool = false,
        customMenuIcon: String? = nil
    ) {
        self.key = key
        self.name = name
        self.symbol = symbol
        self.enabledByDefault = enabledByDefault
        self.context = context
        self.hint = hint
        self.appBundleID = appBundleID
        self.appName = appName
        self.isTerminalApp = isTerminalApp
        self.customMenuIcon = customMenuIcon
    }
}

enum ToolboxCatalog {
    static let descriptors: [ToolboxDescriptor] = {
        var list: [ToolboxDescriptor] = [
            ToolboxDescriptor(key: "fileInfo", name: "文件信息", symbol: "info.circle", context: .items, hint: "显示类型、大小、时间、路径"),
            ToolboxDescriptor(key: "shortcutDesktop", name: "发送快捷方式到桌面", symbol: "arrow.up.forward.app", context: .items, hint: "在桌面创建符号链接"),
            ToolboxDescriptor(key: "airDrop", name: "隔空投送", symbol: "dot.radiowaves.left.and.right", context: .items, hint: "通过隔空投送发送"),
            ToolboxDescriptor(key: "copyName", name: "拷贝文件(夹)名称", symbol: "doc.on.doc", context: .items, hint: "只复制名称，不带路径"),
            ToolboxDescriptor(key: "newFolderByName", name: "根据文件名新建文件夹", symbol: "folder.badge.plus", context: .items, hint: "新建同名文件夹并移入文件"),
            ToolboxDescriptor(key: "cut", name: "剪切", symbol: "scissors", context: .items, hint: "到目标位置按 ⌥⌘V 移动"),
            ToolboxDescriptor(key: "copyPath", name: "拷贝路径", symbol: "link", context: .any, hint: "选中项或当前目录的完整路径", customMenuIcon: "copy_path"),
            ToolboxDescriptor(key: "addCommonDir", name: "添加到常用目录", symbol: "star", context: .any, hint: "把当前目录加入常用目录", customMenuIcon: "add_common"),
            ToolboxDescriptor(key: "permanentDelete", name: "彻底删除", symbol: "trash", context: .items, hint: "删除后不进废纸篓"),
            ToolboxDescriptor(key: "grantWrite", name: "授予选择的文件写入权限", symbol: "lock.open", context: .items, hint: "给选中项加上拥有者写权限"),
            ToolboxDescriptor(key: "unhideAll", name: "取消隐藏所有文件", symbol: "eye", context: .any, hint: "取消当前目录下所有隐藏标记", customMenuIcon: "show_hidden"),
            ToolboxDescriptor(key: "hideAll", name: "隐藏所有文件", symbol: "eye.slash", context: .any, hint: "隐藏当前目录下所有目录和文件", customMenuIcon: "hide_hidden"),
            ToolboxDescriptor(key: "unhideSelected", name: "取消隐藏已选文件", symbol: "eye", context: .items, hint: "只取消选中项的隐藏", customMenuIcon: "show_hidden"),
            ToolboxDescriptor(key: "hideSelected", name: "隐藏已选文件", symbol: "eye.slash", context: .items, hint: "只隐藏选中的项目", customMenuIcon: "hide_hidden"),
            ToolboxDescriptor(key: "convertWebP", name: "转为 webp 格式图片", symbol: "photo.on.rectangle.angled", context: .images, hint: "仅对图片生效，输出到原目录"),
            ToolboxDescriptor(key: "convertHEIC", name: "转为 heic 格式图片", symbol: "photo.on.rectangle.angled", context: .images, hint: "仅对图片生效，输出到原目录"),
            ToolboxDescriptor(key: "convertJPG", name: "转为 jpg 格式图片", symbol: "photo.on.rectangle.angled", context: .images, hint: "仅对图片生效，输出到原目录"),
            ToolboxDescriptor(key: "convertPNG", name: "转为 png 格式图片", symbol: "photo.on.rectangle.angled", context: .images, hint: "仅对图片生效，输出到原目录"),
            ToolboxDescriptor(key: "convertICNS", name: "转为 ICNS 格式", symbol: "app.badge", context: .images, hint: "仅对图片生效，生成 .icns"),
            ToolboxDescriptor(key: "convertMacIconset", name: "转为 Mac 的图标集", symbol: "square.grid.2x2", context: .images, hint: "仅对图片生效，生成 .iconset 文件夹"),
            ToolboxDescriptor(key: "convertIOSIconset", name: "转为 iOS 的图标集", symbol: "square.grid.3x3", context: .images, hint: "仅对图片生效，生成 .appiconset 文件夹"),
            ToolboxDescriptor(key: "terminal", name: "进入终端", symbol: "terminal", context: .any, hint: "在访达目录打开系统终端", customMenuIcon: "terminal"),
        ]

        let editors: [(String, String, String, String, Bool)] = [
            ("openITerm2", "进入 iTerm2", "com.googlecode.iterm2", "iTerm", true),
            ("openVSCode", "进入 VSCode", "com.microsoft.VSCode", "Visual Studio Code", false),
            ("openSublimeText", "进入 Sublime Text", "com.sublimetext.4", "Sublime Text", false),
            ("openSublimeMerge", "进入 Sublime Merge", "com.sublimemerge", "Sublime Merge", false),
            ("openWarp", "进入 Warp", "dev.warp.Warp-Stable", "Warp", true),
            ("openMarkText", "进入 MarkText", "com.github.marktext.marktext", "MarkText", false),
            ("openObsidian", "进入 Obsidian", "md.obsidian", "Obsidian", false),
            ("openTabby", "进入 Tabby", "org.tabby", "Tabby", true),
            ("openVisualStudio", "进入 Visual Studio", "com.microsoft.visual-studio", "Visual Studio", false),
            ("openHyper", "进入 Hyper", "co.zeit.hyper", "Hyper", true),
            ("openEmacs", "进入 Emacs", "org.gnu.Emacs", "Emacs", false),
            ("openCLion", "进入 CLion", "com.jetbrains.CLion", "CLion", false),
            ("openCotEditor", "进入 CotEditor", "com.coteditor.CotEditor", "CotEditor", false),
            ("openHBuilderX", "进入 HBuilderX", "io.dcloud.HBuilderX", "HBuilderX", false),
            ("openPhpStorm", "进入 PhpStorm", "com.jetbrains.PhpStorm", "PhpStorm", false),
            ("openPyCharm", "进入 PyCharm", "com.jetbrains.PyCharm", "PyCharm", false),
            ("openTypora", "进入 Typora", "abnerworks.Typora", "Typora", false),
            ("openWebStorm", "进入 WebStorm", "com.jetbrains.WebStorm", "WebStorm", false),
            ("openIDEA", "进入 IDEA", "com.jetbrains.intellij", "IntelliJ IDEA", false),
            ("openAndroidStudio", "进入 Android Studio", "com.google.android.studio", "Android Studio", false),
            ("openAppCode", "进入 AppCode", "com.jetbrains.AppCode", "AppCode", false),
            ("openDataGrip", "进入 DataGrip", "com.jetbrains.DataGrip", "DataGrip", false),
            ("openGoLand", "进入 GoLand", "com.jetbrains.GoLand", "GoLand", false),
            ("openRider", "进入 Rider", "com.jetbrains.Rider", "Rider", false),
            ("openRubyMine", "进入 RubyMine", "com.jetbrains.RubyMine", "RubyMine", false),
        ]
        for editor in editors {
            list.append(ToolboxDescriptor(
                key: editor.0,
                name: editor.1,
                symbol: "chevron.left.forwardslash.chevron.right",
                enabledByDefault: false,
                context: .items,
                hint: "用指定 App 打开选中项",
                appBundleID: editor.2,
                appName: editor.3,
                isTerminalApp: editor.4
            ))
        }

        list.append(contentsOf: [
            ToolboxDescriptor(key: "compressZip", name: "压缩为 zip", symbol: "doc.zipper", context: .items, hint: "在选中项所在目录生成 zip"),
            ToolboxDescriptor(key: "decompressHere", name: "解压到当前文件夹", symbol: "archivebox", context: .archives, hint: "仅对 zip 压缩包生效"),
        ])
        return list
    }()

    static let byKey: [String: ToolboxDescriptor] = {
        Dictionary(uniqueKeysWithValues: descriptors.map { ($0.key, $0) })
    }()

    static var defaultItems: [ToolboxItem] {
        descriptors.map { ToolboxItem(key: $0.key, name: $0.name, enabled: $0.enabledByDefault) }
    }

    static func descriptor(for key: String) -> ToolboxDescriptor? {
        byKey[key]
    }

    static func isImageURL(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if ext == "icns" { return true }
        guard let type = UTType(filenameExtension: ext) else { return false }
        return type.conforms(to: .image)
    }

    static func isArchiveURL(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "zip"
    }

    static func appURL(for descriptor: ToolboxDescriptor) -> URL? {
        if let bundleID = descriptor.appBundleID,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return url
        }
        guard let name = descriptor.appName, !name.isEmpty else { return nil }
        let fm = FileManager.default
        let home = ConfigStore.realHomeDirectory
        let candidates = [
            "/Applications/\(name).app",
            "/System/Applications/\(name).app",
            "/System/Applications/Utilities/\(name).app",
            "\(home)/Applications/\(name).app",
        ]
        for path in candidates where fm.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }
}
