import AppKit
import Darwin
import ImageIO
import UniformTypeIdentifiers

struct ToolboxItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var key: String
    var name: String
    var enabled: Bool = true
}

enum ToolboxContext {
    case any
    case container
    case containerOrFolders
    case items
    case files
    case printableFiles
    case filesWithExtension
    case folders
    case images
    case archives
    case hiddenItems
    case visibleItems
    case garbledItems
}

enum ToolboxGroup: String {
    case fileOps
    case imageConvert
    case openInApp
    case archive
    case standalone

    var menuSymbol: String {
        switch self {
        case .fileOps: return "folder.badge.gearshape"
        case .imageConvert: return "photo.on.rectangle.angled"
        case .openInApp: return "macwindow.badge.plus"
        case .archive: return "doc.zipper"
        case .standalone: return "wrench"
        }
    }
}

struct ToolboxDescriptor {
    let key: String
    let name: String
    let symbol: String
    let enabledByDefault: Bool
    let context: ToolboxContext
    let group: ToolboxGroup
    let hint: String
    let appBundleID: String?
    let alternateBundleIDs: [String]
    let appName: String?
    let isTerminalApp: Bool
    let customMenuIcon: String?

    init(
        key: String,
        name: String,
        symbol: String,
        enabledByDefault: Bool = true,
        context: ToolboxContext = .any,
        group: ToolboxGroup = .fileOps,
        hint: String = "",
        appBundleID: String? = nil,
        alternateBundleIDs: [String] = [],
        appName: String? = nil,
        isTerminalApp: Bool = false,
        customMenuIcon: String? = nil
    ) {
        self.key = key
        self.name = name
        self.symbol = symbol
        self.enabledByDefault = enabledByDefault
        self.context = context
        self.group = group
        self.hint = hint
        self.appBundleID = appBundleID
        self.alternateBundleIDs = alternateBundleIDs
        self.appName = appName
        self.isTerminalApp = isTerminalApp
        self.customMenuIcon = customMenuIcon
    }
}

enum ToolboxCatalog {
    static let descriptors: [ToolboxDescriptor] = {
        var list: [ToolboxDescriptor] = [
            ToolboxDescriptor(key: "fileInfo", name: "文件信息", symbol: "info.circle", context: .items, group: .fileOps, hint: "显示类型、大小、时间、路径、SHA-256 / MD5"),
            ToolboxDescriptor(key: "shortcutDesktop", name: "发送快捷方式到桌面", symbol: "arrow.up.forward.app", context: .items, group: .fileOps, hint: "在桌面创建访达替身（原文件移动仍有效）"),
            ToolboxDescriptor(key: "airDrop", name: "隔空投送", symbol: "dot.radiowaves.left.and.right", context: .items, group: .fileOps, hint: "通过隔空投送发送"),
            ToolboxDescriptor(key: "copyName", name: "拷贝文件(夹)名称", symbol: "doc.on.doc", context: .items, group: .fileOps, hint: "只复制名称，不带路径"),
            ToolboxDescriptor(key: "newFolderByName", name: "根据文件名新建文件夹", symbol: "folder.badge.plus", context: .files, group: .fileOps, hint: "新建同名文件夹并移入文件"),
            ToolboxDescriptor(key: "dissolveFolder", name: "解散文件夹", symbol: "folder.badge.minus", context: .folders, group: .fileOps, hint: "将文件夹内容提到上级并移除空文件夹"),
            ToolboxDescriptor(key: "cut", name: "剪切", symbol: "scissors", context: .items, group: .fileOps, hint: "剪切后在目标处右键「粘贴」移动（未开启隐藏原文件时也支持 ⌥⌘V）"),
            ToolboxDescriptor(key: "copyPath", name: "拷贝路径", symbol: "link", context: .any, group: .fileOps, hint: "选中项或当前目录的完整路径", customMenuIcon: "copy_path"),
            ToolboxDescriptor(key: "addCommonDir", name: "添加到常用目录", symbol: "star", context: .containerOrFolders, group: .standalone, hint: "把当前目录加入常用目录", customMenuIcon: "add_common"),
            ToolboxDescriptor(key: "permanentDelete", name: "彻底删除", symbol: "trash", context: .items, group: .fileOps, hint: "删除后不进废纸篓"),
            ToolboxDescriptor(key: "grantWrite", name: "授予选择的文件写入权限", symbol: "lock.open", context: .items, group: .fileOps, hint: "给选中项加上拥有者写权限"),
            ToolboxDescriptor(key: "toggleLock", name: "锁定 / 取消锁定", symbol: "lock.fill", context: .items, group: .fileOps, hint: "仅在选中文件/文件夹时显示，自动切换锁定或取消锁定", customMenuIcon: "tool_lockFile"),
            ToolboxDescriptor(key: "toggleFileExtension", name: "隐藏/显示文件扩展名", symbol: "doc.badge.ellipsis", context: .filesWithExtension, group: .fileOps, hint: "仅对带扩展名的文件显示，自动切换显示或隐藏", customMenuIcon: nil),
            ToolboxDescriptor(key: "unhideAll", name: "取消隐藏所有文件", symbol: "eye", context: .container, group: .fileOps, hint: "仅在空白处右键显示，取消当前目录下所有隐藏标记", customMenuIcon: "show_hidden"),
            ToolboxDescriptor(key: "hideAll", name: "隐藏所有文件", symbol: "eye.slash", context: .container, group: .fileOps, hint: "仅在空白处右键显示，隐藏当前目录下所有目录和文件", customMenuIcon: "hide_hidden"),
            ToolboxDescriptor(key: "unhideSelected", name: "取消隐藏已选文件", symbol: "eye", context: .hiddenItems, group: .fileOps, hint: "仅在选中隐藏项时显示，取消所选项的隐藏标记", customMenuIcon: "show_hidden"),
            ToolboxDescriptor(key: "hideSelected", name: "隐藏已选文件", symbol: "eye.slash", context: .visibleItems, group: .fileOps, hint: "仅在选中可见项时显示，隐藏所选项目", customMenuIcon: "hide_hidden"),
            ToolboxDescriptor(key: "setAsWallpaper", name: "设置为墙纸", symbol: "photo.tv", context: .images, group: .fileOps, hint: "仅对图片生效，设为桌面壁纸"),
            ToolboxDescriptor(key: "printFiles", name: "打印选择的文件", symbol: "printer", context: .printableFiles, group: .fileOps, hint: "仅对普通文件显示，发送到系统默认打印机"),
            ToolboxDescriptor(key: "fixGarbledFilename", name: "修复乱码文件名", symbol: "character.book.closed", context: .garbledItems, group: .fileOps, hint: "仅在检测到可修复乱码文件名时显示并预览修复"),
            ToolboxDescriptor(key: "generateQRCode", name: "转换成二维码", symbol: "qrcode", context: .any, group: .fileOps, hint: "将路径或文本内容生成二维码弹窗"),
            ToolboxDescriptor(key: "convertWebP", name: "转为 webp 格式图片", symbol: "photo.on.rectangle.angled", context: .images, group: .imageConvert, hint: "仅对图片生效，输出到原目录"),
            ToolboxDescriptor(key: "convertHEIC", name: "转为 heic 格式图片", symbol: "photo.on.rectangle.angled", context: .images, group: .imageConvert, hint: "仅对图片生效，输出到原目录"),
            ToolboxDescriptor(key: "convertJPG", name: "转为 jpg 格式图片", symbol: "photo.on.rectangle.angled", context: .images, group: .imageConvert, hint: "仅对图片生效，输出到原目录"),
            ToolboxDescriptor(key: "convertPNG", name: "转为 png 格式图片", symbol: "photo.on.rectangle.angled", context: .images, group: .imageConvert, hint: "仅对图片生效，输出到原目录"),
            ToolboxDescriptor(key: "convertICNS", name: "转为 ICNS 格式", symbol: "app.badge", context: .images, group: .imageConvert, hint: "仅对图片生效，生成 .icns"),
            ToolboxDescriptor(key: "convertMacIconset", name: "转为 Mac 的图标集", symbol: "square.grid.2x2", context: .images, group: .imageConvert, hint: "仅对图片生效，生成 .iconset 文件夹"),
            ToolboxDescriptor(key: "convertIOSIconset", name: "转为 iOS 的图标集", symbol: "square.grid.3x3", context: .images, group: .imageConvert, hint: "仅对图片生效，生成 .appiconset 文件夹"),
            ToolboxDescriptor(key: "terminal", name: "进入终端", symbol: "terminal", context: .containerOrFolders, group: .openInApp, hint: "在访达目录打开系统终端", isTerminalApp: true, customMenuIcon: "terminal"),
        ]

        let editors: [(key: String, name: String, bundleID: String, altBundleIDs: [String], appName: String, isTerminal: Bool)] = [
            ("openITerm2", "进入 iTerm2", "com.googlecode.iterm2", [], "iTerm", true),
            ("openGhostty", "进入 Ghostty", "com.mitchellh.ghostty", [], "Ghostty", true),
            ("openWarp", "进入 Warp", "dev.warp.Warp-Stable", ["dev.warp.Warp-Preview"], "Warp", true),
            ("openTabby", "进入 Tabby", "org.tabby", [], "Tabby", true),
            ("openHyper", "进入 Hyper", "co.zeit.hyper", [], "Hyper", true),
            ("openKitty", "进入 Kitty", "net.kovidgoyal.kitty", [], "kitty", true),
            ("openWezTerm", "进入 WezTerm", "com.github.wez.wezterm", [], "WezTerm", true),
            ("openAlacritty", "进入 Alacritty", "org.alacritty", [], "Alacritty", true),
            ("openXcode", "进入 Xcode", "com.apple.dt.Xcode", ["com.apple.dt.Xcode-beta"], "Xcode", false),
            ("openVSCode", "进入 VSCode", "com.microsoft.VSCode", ["com.microsoft.VSCodeInsiders"], "Visual Studio Code", false),
            ("openCursor", "进入 Cursor", "com.todesktop.230313mzl4w4u92", [], "Cursor", false),
            ("openWindsurf", "进入 Windsurf", "com.exafunction.windsurf", [], "Windsurf", false),
            ("openZed", "进入 Zed", "dev.zed.Zed", ["dev.zed.Zed-Preview"], "Zed", false),
            ("openAntigravity", "进入 Antigravity", "com.google.antigravity", [], "Antigravity", false),
            ("openFleet", "进入 Fleet", "Fleet.app", ["com.jetbrains.fleet"], "Fleet", false),
            ("openSublimeText", "进入 Sublime Text", "com.sublimetext.4", ["com.sublimetext.3"], "Sublime Text", false),
            ("openSublimeMerge", "进入 Sublime Merge", "com.sublimemerge", [], "Sublime Merge", false),
            ("openMarkText", "进入 MarkText", "com.github.marktext.marktext", [], "MarkText", false),
            ("openObsidian", "进入 Obsidian", "md.obsidian", [], "Obsidian", false),
            ("openVisualStudio", "进入 Visual Studio", "com.microsoft.visual-studio", [], "Visual Studio", false),
            ("openEmacs", "进入 Emacs", "org.gnu.Emacs", [], "Emacs", false),
            ("openCLion", "进入 CLion", "com.jetbrains.CLion", [], "CLion", false),
            ("openCotEditor", "进入 CotEditor", "com.coteditor.CotEditor", [], "CotEditor", false),
            ("openHBuilderX", "进入 HBuilderX", "io.dcloud.HBuilderX", [], "HBuilderX", false),
            ("openPhpStorm", "进入 PhpStorm", "com.jetbrains.PhpStorm", [], "PhpStorm", false),
            ("openPyCharm", "进入 PyCharm", "com.jetbrains.PyCharm", ["com.jetbrains.pycharm.ce"], "PyCharm", false),
            ("openTypora", "进入 Typora", "abnerworks.Typora", [], "Typora", false),
            ("openWebStorm", "进入 WebStorm", "com.jetbrains.WebStorm", [], "WebStorm", false),
            ("openIDEA", "进入 IDEA", "com.jetbrains.intellij", ["com.jetbrains.intellij.ce"], "IntelliJ IDEA", false),
            ("openAndroidStudio", "进入 Android Studio", "com.google.android.studio", [], "Android Studio", false),
            ("openAppCode", "进入 AppCode", "com.jetbrains.AppCode", [], "AppCode", false),
            ("openDataGrip", "进入 DataGrip", "com.jetbrains.DataGrip", [], "DataGrip", false),
            ("openGoLand", "进入 GoLand", "com.jetbrains.GoLand", [], "GoLand", false),
            ("openRider", "进入 Rider", "com.jetbrains.Rider", [], "Rider", false),
            ("openRubyMine", "进入 RubyMine", "com.jetbrains.RubyMine", [], "RubyMine", false),
        ]
        for editor in editors {
            list.append(ToolboxDescriptor(
                key: editor.key,
                name: editor.name,
                symbol: editor.isTerminal ? "terminal" : "chevron.left.forwardslash.chevron.right",
                enabledByDefault: false,
                context: (editor.isTerminal || editor.key == "openSublimeMerge") ? .containerOrFolders : .any,
                group: .openInApp,
                hint: editor.isTerminal ? "在选中目录或当前目录打开" : "用指定 App 打开选中项或当前目录",
                appBundleID: editor.bundleID,
                alternateBundleIDs: editor.altBundleIDs,
                appName: editor.appName,
                isTerminalApp: editor.isTerminal
            ))
        }

        list.append(contentsOf: [
            ToolboxDescriptor(key: "compressZip", name: "压缩为 zip", symbol: "doc.zipper", context: .items, group: .archive, hint: "单选时动态显示文件名，在原目录生成 zip"),
            ToolboxDescriptor(key: "compress7z", name: "压缩为 7z", symbol: "doc.zipper", context: .items, group: .archive, hint: "高压缩率 7z 格式（需 7zz，brew install sevenzip）"),
            ToolboxDescriptor(key: "compressTarGz", name: "压缩为 tar.gz", symbol: "doc.zipper", enabledByDefault: false, context: .items, group: .archive, hint: "系统原生打包为 .tar.gz"),
            ToolboxDescriptor(key: "compressEncrypted", name: "加密压缩…", symbol: "lock.doc", context: .items, group: .archive, hint: "弹窗设置密码，支持 zip / 7z 加密压缩"),
            ToolboxDescriptor(key: "compressZipDelete", name: "压缩为 zip 并删除原文件", symbol: "doc.zipper", enabledByDefault: false, context: .items, group: .archive, hint: "压缩成功后移除原文件"),
            ToolboxDescriptor(key: "compress7zDelete", name: "压缩为 7z 并删除原文件", symbol: "doc.zipper", enabledByDefault: false, context: .items, group: .archive, hint: "7z 压缩成功后移除原文件"),
            ToolboxDescriptor(key: "compressSeparateZip", name: "压缩到单独的 zip", symbol: "doc.zipper", enabledByDefault: false, context: .items, group: .archive, hint: "多选时将每个选中项分别打包为独立 zip"),
            ToolboxDescriptor(key: "compressSeparate7z", name: "压缩到单独的 7z", symbol: "doc.zipper", enabledByDefault: false, context: .items, group: .archive, hint: "多选时将每个选中项分别打包为独立 7z"),
            ToolboxDescriptor(key: "decompressHere", name: "解压到当前文件夹", symbol: "archivebox", context: .archives, group: .archive, hint: "支持 zip/7z/rar/tar/gz/bz2/xz，智能防覆盖并支持密码弹窗"),
            ToolboxDescriptor(key: "decompressToFolder", name: "解压到单独文件夹", symbol: "archivebox", context: .archives, group: .archive, hint: "始终新建同名子文件夹解压，支持全部常见格式"),
            ToolboxDescriptor(key: "decompressHereDelete", name: "解压到当前文件夹并删除原包", symbol: "archivebox", enabledByDefault: false, context: .archives, group: .archive, hint: "全部解压成功后移除原压缩包"),
            ToolboxDescriptor(key: "decompressToFolderDelete", name: "解压到单独文件夹并删除原包", symbol: "archivebox", enabledByDefault: false, context: .archives, group: .archive, hint: "新建同名子文件夹解压成功后移除原压缩包"),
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

    static func isDirectoryURL(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]) else {
            return false
        }
        // 排除 .app/.pages 等包目录（避免「解散文件夹」或「新建文件」拆坏应用程序包）
        return values.isDirectory == true && values.isPackage != true
    }

    private static let supportedRasterUTIs: Set<String> = {
        let identifiers = (CGImageSourceCopyTypeIdentifiers() as? [String]) ?? []
        return Set(identifiers)
    }()

    static func isImageURL(_ url: URL) -> Bool {
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return false
        }
        let ext = url.pathExtension.lowercased()
        guard !ext.isEmpty else { return false }
        // SVG 属于矢量图形，macOS sips / ImageIO 无法按位图可靠转换
        if ext == "svg" || ext == "svgz" { return false }
        if ext == "icns" { return true }
        guard let type = UTType(filenameExtension: ext), type.conforms(to: .image) else { return false }
        if supportedRasterUTIs.contains(type.identifier) { return true }
        return supportedRasterUTIs.contains { rawUTI in
            guard let supported = UTType(rawUTI) else { return false }
            return type.conforms(to: supported)
        }
    }

    static let supportedArchiveExtensions: Set<String> = [
        "zip", "7z", "rar", "tar", "tgz", "tbz", "tbz2", "txz", "gz", "bz2", "xz", "cpio", "xar", "iso",
    ]

    static let compoundArchiveSuffixes: [String] = [
        ".tar.gz", ".tar.bz2", ".tar.xz", ".tar.zst", ".tar.lz", ".tar.lzma",
    ]

    static func isArchiveURL(_ url: URL) -> Bool {
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return false
        }
        let lowerName = url.lastPathComponent.lowercased()
        if compoundArchiveSuffixes.contains(where: { lowerName.hasSuffix($0) }) {
            return true
        }
        return supportedArchiveExtensions.contains(url.pathExtension.lowercased())
    }

    static func archiveBaseName(for url: URL, lang: AppLanguage = .system) -> String {
        let fallback = L10n.t("解压内容", "Extracted", lang: lang)
        let name = url.lastPathComponent
        let lower = name.lowercased()
        for suffix in compoundArchiveSuffixes where lower.hasSuffix(suffix) {
            let trimmed = String(name.dropLast(suffix.count))
            return trimmed.isEmpty ? fallback : trimmed
        }
        let stem = url.deletingPathExtension().lastPathComponent
        return stem.isEmpty ? fallback : stem
    }

    static func appURL(for descriptor: ToolboxDescriptor) -> URL? {
        let bundleIDs = [descriptor.appBundleID].compactMap { $0 } + descriptor.alternateBundleIDs
        for bundleID in bundleIDs {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                return url
            }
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

    // MARK: - 外部 CLI 引擎检测（使用 stat 检查常规文件与可执行位，在沙盒访达扩展内也可准确生效）

    private static func isExecutableBinary(atPath path: String) -> Bool {
        var st = stat()
        guard stat(path, &st) == 0 else { return false }
        return (st.st_mode & S_IFMT) == S_IFREG && (st.st_mode & 0o111) != 0
    }

    private static func searchToolInStandardAndUserPaths(names: [String], extraLeading: [String] = []) -> String? {
        let home = ConfigStore.realHomeDirectory
        var searchDirs = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/opt/local/bin",
            "/run/current-system/sw/bin",
            "\(home)/.nix-profile/bin",
            "/usr/bin",
        ]
        if let envPath = ProcessInfo.processInfo.environment["PATH"], !envPath.isEmpty {
            for raw in envPath.split(separator: ":") {
                let dir = String(raw).trimmingCharacters(in: .whitespacesAndNewlines)
                if !dir.isEmpty && !searchDirs.contains(dir) {
                    searchDirs.append(dir)
                }
            }
        }
        var candidates = extraLeading
        for dir in searchDirs {
            for name in names {
                let path = dir.hasSuffix("/") ? "\(dir)\(name)" : "\(dir)/\(name)"
                if !candidates.contains(path) {
                    candidates.append(path)
                }
            }
        }
        return candidates.first { isExecutableBinary(atPath: $0) }
    }

    static func find7zTool() -> String? {
        var leading: [String] = []
        if Bundle.main.bundleURL.pathExtension.lowercased() == "appex" {
            // RightyExt.appex -> PlugIns -> Contents -> Resources/bin/7zz
            let hostBundled = Bundle.main.bundleURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/bin/7zz").path
            leading.append(hostBundled)
        }
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("bin/7zz").path {
            leading.append(bundled)
        }
        return searchToolInStandardAndUserPaths(names: ["7zz", "7z", "7za"], extraLeading: leading)
    }

    static func findCWEBPTool() -> String? {
        searchToolInStandardAndUserPaths(names: ["cwebp"])
    }

    static func findXZTool() -> String? {
        searchToolInStandardAndUserPaths(names: ["xz"])
    }

    static let keysRequiring7z: Set<String> = [
        "compress7z", "compress7zDelete", "compressSeparate7z",
    ]

    static let keysRequiringCWEBP: Set<String> = [
        "convertWebP",
    ]

    // 实际支持区分新窗口 / 新标签页模式的终端列表（Ghostty / Kitty / Alacritty / Tabby / Hyper 无法区分模式）
    private static let terminalKeysSupportingOpenMode: Set<String> = [
        "terminal", "openITerm2", "openWarp", "openWezTerm",
    ]

    static func supportsTerminalOpenMode(for key: String) -> Bool {
        terminalKeysSupportingOpenMode.contains(key)
    }

    // CUPS /usr/bin/lpr 无法直接排版渲染的富文本/办公套件格式
    static let nonDirectLprExtensions: Set<String> = [
        "doc", "docx", "xls", "xlsx", "ppt", "pptx",
        "odt", "ods", "odp", "pages", "numbers", "key",
        "rtf", "rtfd", "epub", "mobi", "html", "htm", "xhtml", "mhtml", "webarchive",
    ]

    // CUPS /usr/bin/lpr 原生支持直接打印的白名单扩展名（PDF / PostScript / 常见位图 / 纯文本与源码）
    private static let directLprSafeExtensions: Set<String> = [
        "pdf", "ps", "eps",
        "png", "jpg", "jpeg", "gif", "tif", "tiff", "bmp",
        "txt", "text", "md", "markdown", "log", "csv", "tsv",
        "json", "yaml", "yml", "toml", "ini", "cfg", "conf", "xml",
        "swift", "c", "h", "m", "mm", "cpp", "cc", "cxx", "hpp",
        "py", "rb", "js", "mjs", "cjs", "ts", "tsx", "jsx",
        "go", "rs", "java", "kt", "kts", "sh", "zsh", "bash", "fish",
        "sql", "css", "scss", "less", "env", "gitignore", "dockerfile", "makefile",
    ]

    static func isUnsupportedDirectLprFile(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if nonDirectLprExtensions.contains(ext) {
            return true
        }
        if directLprSafeExtensions.contains(ext) {
            return false
        }
        if ext.isEmpty {
            // 无后缀文件：若存在磁盘上，采样前 4KB 排除含 NUL 字节的二进制可执行文件
            if let handle = try? FileHandle(forReadingFrom: url) {
                defer { try? handle.close() }
                if let head = try? handle.read(upToCount: 4096), head.contains(0) {
                    return true
                }
            }
            return false
        }
        if let ut = UTType(filenameExtension: ext), ut.conforms(to: .plainText) {
            return false
        }
        return true
    }

    /// 避免 bsdtar（@archive 合并）与 p7zip 17.05（@listfile，即使在 `--` 后仍会解析）把以 `@` 开头的文件名误判为控制指令
    static func safeArchiveOperandName(_ name: String) -> String {
        name.hasPrefix("@") ? "./\(name)" : name
    }
}
