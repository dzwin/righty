import Foundation

// 界面与右键菜单多语言文案（跟随系统 / 简体中文 / English）
enum L10n {
    static func isEnglish(_ language: AppLanguage) -> Bool {
        switch language {
        case .en: return true
        case .zhHans: return false
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return !preferred.hasPrefix("zh")
        }
    }

    static func t(_ zh: String, _ en: String, lang: AppLanguage) -> String {
        isEnglish(lang) ? en : zh
    }

    // MARK: - 枚举显示文本

    static func appName(lang: AppLanguage) -> String {
        isEnglish(lang) ? "Righty" : "小右键"
    }

    static func languageTitle(_ mode: AppLanguage, lang: AppLanguage) -> String {
        switch mode {
        case .system: return t("跟随系统", "System", lang: lang)
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }

    static func appearanceTitle(_ mode: AppAppearance, lang: AppLanguage) -> String {
        switch mode {
        case .system: return t("跟随系统", "System", lang: lang)
        case .light: return t("浅色玻璃", "Light", lang: lang)
        case .dark: return t("深色玻璃", "Dark", lang: lang)
        }
    }

    static func diskScopeTitle(_ scope: DiskScope, lang: AppLanguage) -> String {
        switch scope {
        case .systemOnly: return t("仅系统磁盘", "System Disk Only", lang: lang)
        case .systemAndExternal: return t("系统磁盘 + 外接磁盘", "System & External", lang: lang)
        }
    }

    static func terminalOpenModeTitle(_ mode: TerminalOpenMode, lang: AppLanguage) -> String {
        switch mode {
        case .newWindow: return t("在新窗口里打开", "Open in New Window", lang: lang)
        case .newTab: return t("在新标签页里打开", "Open in New Tab", lang: lang)
        }
    }

    static func cloudModifierTitle(_ mod: CloudTriggerModifier, lang: AppLanguage) -> String {
        switch mod {
        case .shift: return "Shift (⇧)"
        case .option: return "Option (⌥)"
        case .control: return "Control (⌃)"
        }
    }

    static func groupTitle(_ group: ToolboxGroup, lang: AppLanguage) -> String {
        switch group {
        case .fileOps: return t("文件（夹）操作", "File Actions", lang: lang)
        case .imageConvert: return t("图片转换", "Convert Image", lang: lang)
        case .openInApp: return t("进入 App", "Open With", lang: lang)
        case .archive: return t("压缩与解压", "Archive", lang: lang)
        case .standalone: return ""
        }
    }

    // MARK: - 内置工具箱名称与说明

    private static let toolboxEnglishNames: [String: String] = [
        "fileInfo": "File Info",
        "shortcutDesktop": "Send Shortcut to Desktop",
        "airDrop": "AirDrop",
        "copyName": "Copy Name",
        "newFolderByName": "New Folder per File",
        "dissolveFolder": "Dissolve Folder",
        "cut": "Cut",
        "copyPath": "Copy Path",
        "addCommonDir": "Add to Favorite Folders",
        "permanentDelete": "Delete Permanently",
        "grantWrite": "Grant Write Permission",
        "toggleLock": "Lock / Unlock",
        "toggleFileExtension": "Show / Hide Extension",
        "unhideAll": "Unhide All Files",
        "hideAll": "Hide All Files",
        "unhideSelected": "Unhide Selected",
        "hideSelected": "Hide Selected",
        "setAsWallpaper": "Set as Wallpaper",
        "printFiles": "Print Selected Files",
        "fixGarbledFilename": "Fix Garbled Filenames",
        "generateQRCode": "Generate QR Code",
        "convertWebP": "Convert to WebP",
        "convertHEIC": "Convert to HEIC",
        "convertJPG": "Convert to JPG",
        "convertPNG": "Convert to PNG",
        "convertICNS": "Convert to ICNS",
        "convertMacIconset": "Convert to Mac Iconset",
        "convertIOSIconset": "Convert to iOS Iconset",
        "terminal": "Open in Terminal",
        "openITerm2": "Open in iTerm2",
        "openGhostty": "Open in Ghostty",
        "openWarp": "Open in Warp",
        "openTabby": "Open in Tabby",
        "openHyper": "Open in Hyper",
        "openKitty": "Open in Kitty",
        "openWezTerm": "Open in WezTerm",
        "openAlacritty": "Open in Alacritty",
        "openXcode": "Open in Xcode",
        "openVSCode": "Open in VS Code",
        "openCursor": "Open in Cursor",
        "openWindsurf": "Open in Windsurf",
        "openZed": "Open in Zed",
        "openAntigravity": "Open in Antigravity",
        "openFleet": "Open in Fleet",
        "openSublimeText": "Open in Sublime Text",
        "openSublimeMerge": "Open in Sublime Merge",
        "openMarkText": "Open in MarkText",
        "openObsidian": "Open in Obsidian",
        "openVisualStudio": "Open in Visual Studio",
        "openEmacs": "Open in Emacs",
        "openCLion": "Open in CLion",
        "openCotEditor": "Open in CotEditor",
        "openHBuilderX": "Open in HBuilderX",
        "openPhpStorm": "Open in PhpStorm",
        "openPyCharm": "Open in PyCharm",
        "openTypora": "Open in Typora",
        "openWebStorm": "Open in WebStorm",
        "openIDEA": "Open in IntelliJ IDEA",
        "openAndroidStudio": "Open in Android Studio",
        "openAppCode": "Open in AppCode",
        "openDataGrip": "Open in DataGrip",
        "openGoLand": "Open in GoLand",
        "openRider": "Open in Rider",
        "openRubyMine": "Open in RubyMine",
        "compressZip": "Compress to ZIP",
        "compress7z": "Compress to 7z",
        "compressTarGz": "Compress to tar.gz",
        "compressEncrypted": "Encrypted Archive…",
        "compressZipDelete": "Compress to ZIP & Delete",
        "compress7zDelete": "Compress to 7z & Delete",
        "compressSeparateZip": "Compress Each to ZIP",
        "compressSeparate7z": "Compress Each to 7z",
        "decompressHere": "Extract Here",
        "decompressToFolder": "Extract to Folder",
        "decompressHereDelete": "Extract Here & Delete",
        "decompressToFolderDelete": "Extract to Folder & Delete",
    ]

    private static let toolboxEnglishHints: [String: String] = [
        "fileInfo": "Inspect type, size, dates, path, and SHA-256 / MD5",
        "shortcutDesktop": "Create a Finder alias on Desktop (survives move/rename)",
        "airDrop": "Share selected items via AirDrop",
        "copyName": "Copy file or folder names only",
        "newFolderByName": "Create a matching folder and move the file inside",
        "dissolveFolder": "Move contents up to parent and remove empty folder",
        "cut": "Cut & paste to move (use Righty Paste when hiding)",
        "copyPath": "Copy full path of selected items or current folder",
        "addCommonDir": "Add current folder to Favorite Folders",
        "permanentDelete": "Delete immediately without moving to Trash",
        "grantWrite": "Add owner write permission recursively",
        "toggleLock": "Shown on selected items; auto-toggles Lock / Unlock",
        "toggleFileExtension": "Shown on files with extensions; toggles Show / Hide",
        "unhideAll": "Blank space only; clear hidden flag in current folder",
        "hideAll": "Blank space only; hide all items in current folder (asks confirmation)",
        "unhideSelected": "Shown when hidden items are selected; unhide them",
        "hideSelected": "Shown when visible items are selected; hide them",
        "setAsWallpaper": "Set selected image as desktop wallpaper",
        "printFiles": "Shown on regular files; send to the default printer",
        "fixGarbledFilename": "Shown when fixable GBK/Latin-1 mojibake names are detected",
        "generateQRCode": "Open QR code window for path or text content",
        "convertWebP": "Convert raster images to WebP (requires cwebp)",
        "convertHEIC": "Convert raster images to HEIC",
        "convertJPG": "Convert raster images to JPG",
        "convertPNG": "Convert raster images to PNG",
        "convertICNS": "Convert image to macOS .icns with aspect-fit padding",
        "convertMacIconset": "Generate .iconset folder with aspect-fit padding",
        "convertIOSIconset": "Generate .appiconset folder with Contents.json",
        "terminal": "Open Terminal at current folder",
        "compressZip": "Create a ZIP archive in the same folder",
        "compress7z": "Create a 7z archive (requires 7zz: brew install sevenzip)",
        "compressTarGz": "Create a .tar.gz archive with bsdtar",
        "compressEncrypted": "Prompt for password and create encrypted ZIP / 7z",
        "compressZipDelete": "Create ZIP archive and remove originals on success",
        "compress7zDelete": "Create 7z archive and remove originals on success",
        "compressSeparateZip": "Create a separate ZIP for each selected item",
        "compressSeparate7z": "Create a separate 7z for each selected item",
        "decompressHere": "Extract zip/7z/rar/tar/gz/bz2/xz safely with password support",
        "decompressToFolder": "Always extract into a dedicated subfolder",
        "decompressHereDelete": "Extract here and remove original archive on success",
        "decompressToFolderDelete": "Extract to subfolder and remove original archive on success",
    ]

    static func toolboxName(for item: ToolboxItem, descriptor: ToolboxDescriptor, lang: AppLanguage) -> String {
        guard isEnglish(lang), item.name == descriptor.name else {
            return item.name
        }
        return toolboxEnglishNames[item.key] ?? item.name
    }

    static func toolboxHint(for descriptor: ToolboxDescriptor, lang: AppLanguage) -> String {
        guard isEnglish(lang) else {
            if descriptor.key == "cut" {
                return "剪切后右键「粘贴」移动（隐藏模式请用小右键粘贴）"
            }
            return descriptor.hint
        }
        if let hint = toolboxEnglishHints[descriptor.key] {
            return hint
        }
        if descriptor.isTerminalApp {
            return "Open in selected or current folder"
        }
        return "Open selected items or current folder"
    }

    // MARK: - 新建文件类型、文件夹图标、默认目录

    private static let newFileEnglishNames: [String: String] = [
        "文本文件 (.txt)": "Plain Text (.txt)",
        "RTF 文档 (.rtf)": "RTF Document (.rtf)",
        "XML (.xml)": "XML (.xml)",
        "Word 文档 (.docx)": "Word Document (.docx)",
        "Excel 表格 (.xlsx)": "Excel Workbook (.xlsx)",
        "PPT 演示文稿 (.pptx)": "PowerPoint Presentation (.pptx)",
        "Markdown (.md)": "Markdown (.md)",
        "CSV 表格 (.csv)": "CSV Spreadsheet (.csv)",
        "JSON (.json)": "JSON (.json)",
        "YAML (.yaml)": "YAML (.yaml)",
        "HTML (.html)": "HTML (.html)",
        "CSS 样式表 (.css)": "CSS Stylesheet (.css)",
        "JavaScript (.js)": "JavaScript (.js)",
        "TypeScript (.ts)": "TypeScript (.ts)",
        "Shell 脚本 (.sh)": "Shell Script (.sh)",
        "Python (.py)": "Python (.py)",
        "Java (.java)": "Java (.java)",
        "C 源文件 (.c)": "C Source (.c)",
        "C++ 源文件 (.cpp)": "C++ Source (.cpp)",
        "Swift (.swift)": "Swift (.swift)",
        "Go (.go)": "Go (.go)",
        "SQL (.sql)": "SQL (.sql)",
    ]

    static func newFileName(for type: NewFileType, lang: AppLanguage) -> String {
        guard isEnglish(lang) else { return type.name }
        return newFileEnglishNames[type.name] ?? type.name
    }

    private static let folderIconEnglishNames: [String: String] = [
        "应用": "Apps",
        "Apple": "Apple",
        "书本": "Books",
        "日历": "Calendar",
        "云端": "Cloud",
        "代码": "Code",
        "设计": "Design",
        "文档": "Documents",
        "下载": "Downloads",
        "收藏": "Favorites",
        "邮件": "Mail",
        "音乐": "Music",
        "图片": "Pictures",
        "私密": "Private",
        "视频": "Videos",
        "工作": "Work",
    ]

    static func folderIconName(for item: FolderIconItem, lang: AppLanguage) -> String {
        guard isEnglish(lang), item.isBuiltin else { return item.name }
        return folderIconEnglishNames[item.name] ?? item.name
    }

    private static func normalizedDirComparisonPath(_ raw: String) -> String {
        var expanded = MenuModelBuilder.expandTildePath(raw)
        while expanded.count > 1 && expanded.hasSuffix("/") {
            expanded.removeLast()
        }
        return expanded
    }

    static func commonDirName(for dir: CommonDir, lang: AppLanguage) -> String {
        guard isEnglish(lang) else { return dir.name }
        let expanded = normalizedDirComparisonPath(dir.path)
        let home = normalizedDirComparisonPath(ConfigStore.realHomeDirectory)
        if dir.name == "桌面" && expanded == home + "/Desktop" { return "Desktop" }
        if dir.name == "下载" && expanded == home + "/Downloads" { return "Downloads" }
        if dir.name == "文稿" && expanded == home + "/Documents" { return "Documents" }
        return dir.name
    }

    static func canonicalBuiltinName(edited: String, canonicalKey: String, defaultEnglish: String) -> String {
        let trimmed = edited.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty
            || trimmed == canonicalKey
            || (!defaultEnglish.isEmpty && trimmed.caseInsensitiveCompare(defaultEnglish) == .orderedSame) {
            return canonicalKey
        }
        return trimmed
    }

    static func canonicalToolboxName(edited: String, descriptor: ToolboxDescriptor) -> String {
        let defaultEnglish = toolboxEnglishNames[descriptor.key] ?? descriptor.name
        return canonicalBuiltinName(edited: edited, canonicalKey: descriptor.name, defaultEnglish: defaultEnglish)
    }

    static func canonicalNewFileName(edited: String, type: NewFileType) -> String {
        let trimmed = edited.trimmingCharacters(in: .whitespacesAndNewlines)
        let canonicalKey: String? = {
            if newFileEnglishNames[type.name] != nil {
                return type.name
            }
            let normalized = type.normalizedExt
            guard !normalized.isEmpty else { return nil }
            return RightyConfig.default.newFileTypes.first {
                $0.normalizedExt.caseInsensitiveCompare(normalized) == .orderedSame
            }?.name
        }()
        guard let canonicalKey else {
            return trimmed.isEmpty ? type.name : trimmed
        }
        let defaultEnglish = newFileEnglishNames[canonicalKey] ?? canonicalKey
        return canonicalBuiltinName(edited: edited, canonicalKey: canonicalKey, defaultEnglish: defaultEnglish)
    }

    static func canonicalFolderIconName(edited: String, item: FolderIconItem) -> String {
        let trimmed = edited.trimmingCharacters(in: .whitespacesAndNewlines)
        guard item.isBuiltin else {
            return trimmed.isEmpty ? item.name : trimmed
        }
        let canonicalKey = BuiltinFolderIcons.all.first(where: { $0.key == item.key })?.name ?? item.name
        let defaultEnglish = folderIconEnglishNames[canonicalKey] ?? canonicalKey
        return canonicalBuiltinName(edited: edited, canonicalKey: canonicalKey, defaultEnglish: defaultEnglish)
    }

    static func canonicalCommonDirName(edited: String, dir: CommonDir) -> String {
        let trimmed = edited.trimmingCharacters(in: .whitespacesAndNewlines)
        let expanded = normalizedDirComparisonPath(dir.path)
        let home = normalizedDirComparisonPath(ConfigStore.realHomeDirectory)
        if expanded == home + "/Desktop" {
            return canonicalBuiltinName(edited: edited, canonicalKey: "桌面", defaultEnglish: "Desktop")
        }
        if expanded == home + "/Downloads" {
            return canonicalBuiltinName(edited: edited, canonicalKey: "下载", defaultEnglish: "Downloads")
        }
        if expanded == home + "/Documents" {
            return canonicalBuiltinName(edited: edited, canonicalKey: "文稿", defaultEnglish: "Documents")
        }
        return trimmed.isEmpty ? dir.name : trimmed
    }

    // MARK: - 扩展状态文本

    static func extensionStateLabel(enabled: Bool, needsRestart: Bool = false, lang: AppLanguage) -> String {
        if !enabled {
            return t("未启用", "Disabled", lang: lang)
        }
        if needsRestart {
            return t("需重启访达", "Restart Finder", lang: lang)
        }
        return t("已启用", "Enabled", lang: lang)
    }
}
