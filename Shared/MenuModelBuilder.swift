import Darwin
import Foundation

// 访达扩展与云盘菜单共用的菜单组装逻辑

enum RightyMenuEntry {
    case builtin(ToolboxItem, ToolboxDescriptor)
    case customApp(CustomOpenApp)

    var group: ToolboxGroup {
        switch self {
        case .builtin(_, let desc): return desc.group
        case .customApp: return .openInApp
        }
    }
}

struct BuiltMenuPlan {
    let entries: [RightyMenuEntry]
    let groupCounts: [ToolboxGroup: Int]
    let showNewFileMenu: Bool
    let showCopyToMenu: Bool
    let showMoveToMenu: Bool
    let showCommonDirectoryMenu: Bool
    let showFileIconMenu: Bool
    let showPasteCutMenu: Bool
    let allTargetsLocked: Bool
    let allFileExtensionsHidden: Bool
    let singleSelectedName: String?

    func shouldFold(_ group: ToolboxGroup, grouping: MenuGroupingConfig) -> Bool {
        guard (groupCounts[group] ?? 0) >= 2 else { return false }
        switch group {
        case .fileOps: return grouping.mergeFileOperations
        case .imageConvert: return grouping.mergeImageConversion
        case .openInApp: return grouping.mergeOpenInApp
        case .archive: return grouping.mergeArchive
        case .standalone: return false
        }
    }
}

enum MenuModelBuilder {
    static func normalizedPath(_ raw: String) -> String {
        let trimmed = expandTildePath(raw)
        guard !trimmed.isEmpty else { return "" }

        if let resolvedPtr = realpath(trimmed, nil) {
            defer { free(resolvedPtr) }
            let resolved = String(cString: resolvedPtr)
            return (resolved.count > 1 && resolved.hasSuffix("/")) ? String(resolved.dropLast()) : resolved
        }

        // 先按原始路径段逐级回退找最近存在的祖先做 realpath，避免 standardizedFileURL 提前词法折叠「符号链接/..」
        let absPath = trimmed.hasPrefix("/") ? trimmed : URL(fileURLWithPath: trimmed).path
        var prefixComponents = absPath.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        var tailComponents: [String] = []
        var baseResolved = "/"

        while !prefixComponents.isEmpty {
            tailComponents.append(prefixComponents.removeLast())
            let candidate = prefixComponents.isEmpty ? "/" : "/" + prefixComponents.joined(separator: "/")
            if let resolvedPtr = realpath(candidate, nil) {
                defer { free(resolvedPtr) }
                baseResolved = String(cString: resolvedPtr)
                break
            }
        }

        var resultComponents = baseResolved.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        for part in tailComponents.reversed() {
            if part == "." || part.isEmpty {
                continue
            } else if part == ".." {
                if !resultComponents.isEmpty {
                    resultComponents.removeLast()
                }
            } else {
                resultComponents.append(part)
            }
        }
        return resultComponents.isEmpty ? "/" : "/" + resultComponents.joined(separator: "/")
    }

    static let packageDirectoryExtensions: Set<String> = [
        "app", "iconset", "appiconset", "pages", "numbers", "key", "rtfd",
        "xcodeproj", "xcworkspace", "framework", "bundle", "plugin", "appex",
        "pkg", "playground", "photoslibrary", "fcpbundle", "logicx",
    ]

    static func expandTildePath(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "~" {
            return ConfigStore.realHomeDirectory
        }
        if trimmed.hasPrefix("~/") {
            return ConfigStore.realHomeDirectory + String(trimmed.dropFirst())
        }
        return trimmed
    }

    // 判断目标是否在外接磁盘上
    static func isOnExternalVolume(_ url: URL) -> Bool {
        if let rv = try? url.resourceValues(forKeys: [.volumeIsRootFileSystemKey, .volumeIsInternalKey]) {
            if rv.volumeIsRootFileSystem == true { return false }
            if rv.volumeIsInternal == false { return true }
        }
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL.path
        return resolved.hasPrefix("/Volumes/")
    }

    // 生成不重名的目标路径，保留 .tar.gz 等复合后缀和 .app/.iconset 等包后缀
    static func uniqueURL(
        in directory: URL,
        name: String,
        isDirectory: Bool,
        preservePackageExtension: Bool = false
    ) -> URL {
        let lower = name.lowercased()
        let ext: String
        let stem: String

        if !isDirectory, let compound = ToolboxCatalog.compoundArchiveSuffixes.first(where: { lower.hasSuffix($0) }) {
            let rawStem = String(name.dropLast(compound.count))
            if !rawStem.isEmpty {
                stem = rawStem
                ext = String(compound.dropFirst())
            } else {
                stem = name
                ext = ""
            }
        } else {
            let pathExt = (name as NSString).pathExtension
            let shouldKeepExt: Bool
            if !isDirectory {
                // 隐藏文件如 `.env` 整个作为 stem，`.bashrc.bak` 保留 `.bak`
                shouldKeepExt = !pathExt.isEmpty && (!name.hasPrefix(".") || name.dropFirst().contains("."))
            } else {
                shouldKeepExt = !pathExt.isEmpty && (preservePackageExtension || packageDirectoryExtensions.contains(pathExt.lowercased()))
            }

            if shouldKeepExt {
                ext = pathExt
                stem = (name as NSString).deletingPathExtension
            } else {
                ext = ""
                stem = name
            }
        }

        var candidate = directory.appendingPathComponent(name)
        var index = 2
        while ConfigStore.entryExists(atPath: candidate.path) {
            let suffix = ext.isEmpty ? " \(index)" : " \(index).\(ext)"
            candidate = directory.appendingPathComponent(stem + suffix)
            index += 1
        }
        return candidate
    }

    // 从文件名推导同名文件夹名，保留复合后缀主干并去除前导点避免生成隐藏目录
    static func folderNameFromFileName(_ fileName: String, lang: AppLanguage = .system) -> String {
        let lower = fileName.lowercased()
        var derived: String
        if let compound = ToolboxCatalog.compoundArchiveSuffixes.first(where: { lower.hasSuffix($0) }) {
            let stem = String(fileName.dropLast(compound.count))
            derived = stem.isEmpty ? (fileName as NSString).deletingPathExtension : stem
        } else {
            let pathExt = (fileName as NSString).pathExtension
            let isPureDotfile = fileName.hasPrefix(".") && !fileName.dropFirst().contains(".")
            if !pathExt.isEmpty && !isPureDotfile {
                derived = (fileName as NSString).deletingPathExtension
            } else {
                derived = fileName
            }
        }
        while derived.hasPrefix(".") {
            derived.removeFirst()
        }
        derived = derived.trimmingCharacters(in: .whitespacesAndNewlines)
        return derived.isEmpty ? L10n.t("新建文件夹", "New Folder", lang: lang) : derived
    }

    // 用 lstat 读取 UF_IMMUTABLE 标记，不跟随符号链接，与 chflags -h 保持一致
    static func isLockedEntry(atPath path: String) -> Bool {
        guard !path.isEmpty else { return false }
        var normalized = path
        while normalized.count > 1 && normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        var st = stat()
        guard lstat(normalized, &st) == 0 else { return false }
        return (st.st_flags & UInt32(UF_IMMUTABLE)) != 0
    }

    // 用 lstat 读取 UF_HIDDEN 标记，不跟随符号链接，与 chflags -h hidden / nohidden 一致
    static func isHiddenEntry(atPath path: String) -> Bool {
        guard !path.isEmpty else { return false }
        var normalized = path
        while normalized.count > 1 && normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        var st = stat()
        guard lstat(normalized, &st) == 0 else { return false }
        return (st.st_flags & UInt32(UF_HIDDEN)) != 0
    }

    // 可打印的普通文件（排除普通文件夹和 .app/.pages 等包目录）
    static func isPrintableFileEntry(_ url: URL) -> Bool {
        if let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]) {
            return values.isDirectory != true && values.isPackage != true
        }
        return !url.hasDirectoryPath && !packageDirectoryExtensions.contains(url.pathExtension.lowercased())
    }

    // 带实际扩展名的非目录文件（排除纯点文件如 .env）
    static func isFileWithExtensionEntry(_ url: URL) -> Bool {
        guard !ToolboxCatalog.isDirectoryURL(url) else { return false }
        let name = url.lastPathComponent
        guard !url.pathExtension.isEmpty else { return false }
        return !name.hasPrefix(".") || name.dropFirst().contains(".")
    }

    // 用 lstat 判断路径项本身是否为符号链接（去除尾部斜杠避免 POSIX 跟随链接）
    static func isSymbolicLinkEntry(atPath path: String) -> Bool {
        guard !path.isEmpty else { return false }
        var normalized = path
        while normalized.count > 1 && normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        var st = stat()
        return lstat(normalized, &st) == 0 && (st.st_mode & S_IFMT) == S_IFLNK
    }

    static let protectedSystemPaths: Set<String> = [
        "/", "/system", "/library", "/applications", "/users", "/volumes",
    ]

    // 判断路径本身是否为受保护的系统关键目录、卷宗或用户主目录。
    // 符号链接本身（如「发送快捷方式到桌面」创建的链接）执行 removeItem 仅解除链接而不影响指向目标，因此放行。
    static func isProtectedCriticalPath(_ url: URL) -> Bool {
        let rawPath = url.path
        guard !rawPath.isEmpty else { return false }
        if isSymbolicLinkEntry(atPath: rawPath) {
            return false
        }
        let resolved = normalizedPath(rawPath)
        let resolvedLower = resolved.lowercased()
        let realHomeLower = normalizedPath(ConfigStore.realHomeDirectory).lowercased()
        let resolvedURL = URL(fileURLWithPath: resolved)
        let isVolume = (try? resolvedURL.resourceValues(forKeys: [.isVolumeKey]).isVolume) == true
        return isVolume || resolvedLower == realHomeLower || protectedSystemPaths.contains(resolvedLower)
    }

    static func partitionProtectedPaths(_ urls: [URL]) -> (allowed: [URL], protected: [URL]) {
        var allowed: [URL] = []
        var protected: [URL] = []
        for url in urls {
            if isProtectedCriticalPath(url) {
                protected.append(url)
            } else {
                allowed.append(url)
            }
        }
        return (allowed, protected)
    }

    // 判断将 source 移动/复制到 destination 是否会落入自身或自身子目录（符号链接只搬运链接本身，不会递归）
    static func wouldTransferIntoSelf(source: URL, destination: URL) -> Bool {
        guard !isSymbolicLinkEntry(atPath: source.path) else { return false }
        let srcLower = normalizedPath(source.path).lowercased()
        let destLower = normalizedPath(destination.path).lowercased()
        guard !srcLower.isEmpty, !destLower.isEmpty else { return false }
        if srcLower == "/" { return true }
        return destLower == srcLower || destLower.hasPrefix(srcLower + "/")
    }

    // 仅普通真实文件夹（排除包目录和符号链接），用于「解散文件夹」等目录结构操作
    static func isPlainFolderEntry(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isPackageKey]) else {
            return false
        }
        return values.isSymbolicLink != true && values.isDirectory == true && values.isPackage != true
    }

    static func isBlacklisted(selectedPaths: [String], targetedPath: String?, blacklistedDirs: [String]) -> Bool {
        guard !blacklistedDirs.isEmpty else { return false }
        let normalizedRules = blacklistedDirs.map { normalizedPath($0).lowercased() }.filter { !$0.isEmpty }
        guard !normalizedRules.isEmpty else { return false }
        if normalizedRules.contains("/") { return true }

        func matchesAnyRule(_ normalizedLower: String) -> Bool {
            guard !normalizedLower.isEmpty else { return false }
            return normalizedRules.contains { blocked in
                normalizedLower == blocked || normalizedLower.hasPrefix(blocked + "/")
            }
        }

        // 先检查目标目录，命中则立刻返回
        if let targetedPath {
            let normTarget = normalizedPath(targetedPath).lowercased()
            if matchesAnyRule(normTarget) {
                return true
            }
        }

        // 批量选中时复用父目录的 realpath 结果，避免对同目录下数千项重复做 realpath
        var resolvedParentCache: [String: String] = [:]
        for raw in selectedPaths {
            var trimmed = expandTildePath(raw)
            guard !trimmed.isEmpty else { continue }
            while trimmed.count > 1 && trimmed.hasSuffix("/") {
                trimmed.removeLast()
            }
            var st = stat()
            let canUseParentCache = trimmed != "/"
                && !trimmed.contains("/..")
                && !trimmed.hasSuffix("/.")
                && lstat(trimmed, &st) == 0
                && (st.st_mode & S_IFMT) != S_IFLNK
            if canUseParentCache {
                let url = URL(fileURLWithPath: trimmed).standardizedFileURL
                let parentRaw = url.deletingLastPathComponent().path
                let parentResolved: String
                if let cached = resolvedParentCache[parentRaw] {
                    parentResolved = cached
                } else {
                    let resolved = normalizedPath(parentRaw).lowercased()
                    resolvedParentCache[parentRaw] = resolved
                    parentResolved = resolved
                }
                if matchesAnyRule(parentResolved) {
                    return true
                }
                let childName = url.lastPathComponent.lowercased()
                let fullLower = (parentResolved == "/" ? "/" : parentResolved + "/") + childName
                if matchesAnyRule(fullLower) {
                    return true
                }
            } else {
                let norm = normalizedPath(trimmed).lowercased()
                if matchesAnyRule(norm) {
                    return true
                }
            }
        }
        return false
    }

    static func dynamicTitle(
        for item: ToolboxItem,
        descriptor: ToolboxDescriptor,
        allTargetsLocked: Bool,
        singleSelectedName: String?,
        lang: AppLanguage = .zhHans,
        allFileExtensionsHidden: Bool = false
    ) -> String {
        let english = L10n.isEnglish(lang)
        if item.key == "toggleLock" && item.name == descriptor.name {
            if english {
                return allTargetsLocked ? "Unlock" : "Lock"
            }
            return allTargetsLocked ? "取消锁定" : "锁定"
        }
        if item.key == "toggleFileExtension" && item.name == descriptor.name {
            if english {
                return allFileExtensionsHidden ? "Show Extension" : "Hide Extension"
            }
            return allFileExtensionsHidden ? "显示文件扩展名" : "隐藏文件扩展名"
        }
        if let singleName = singleSelectedName, item.name == descriptor.name {
            if english {
                switch item.key {
                case "compressZip": return "Compress to \"\(singleName).zip\""
                case "compressZipDelete": return "Compress to \"\(singleName).zip\" & Delete"
                case "compress7z": return "Compress to \"\(singleName).7z\""
                case "compress7zDelete": return "Compress to \"\(singleName).7z\" & Delete"
                case "compressTarGz": return "Compress to \"\(singleName).tar.gz\""
                default: break
                }
            } else {
                switch item.key {
                case "compressZip": return "压缩为 \"\(singleName).zip\""
                case "compressZipDelete": return "压缩为 \"\(singleName).zip\" 并删除原文件"
                case "compress7z": return "压缩为 \"\(singleName).7z\""
                case "compress7zDelete": return "压缩为 \"\(singleName).7z\" 并删除原文件"
                case "compressTarGz": return "压缩为 \"\(singleName).tar.gz\""
                default: break
                }
            }
        }
        return L10n.toolboxName(for: item, descriptor: descriptor, lang: lang)
    }

    static func prioritizeInstalledApps(
        _ items: [ToolboxItem],
        isOpenInApp: (ToolboxItem) -> Bool,
        isInstalled: (ToolboxItem) -> Bool
    ) -> [ToolboxItem] {
        var result: [ToolboxItem] = []
        result.reserveCapacity(items.count)
        var idx = 0
        while idx < items.count {
            if isOpenInApp(items[idx]) {
                var installed: [ToolboxItem] = []
                var missing: [ToolboxItem] = []
                while idx < items.count && isOpenInApp(items[idx]) {
                    if isInstalled(items[idx]) {
                        installed.append(items[idx])
                    } else {
                        missing.append(items[idx])
                    }
                    idx += 1
                }
                result.append(contentsOf: installed)
                result.append(contentsOf: missing)
            } else {
                result.append(items[idx])
                idx += 1
            }
        }
        return result
    }

    static func effectiveCopyToDirs(for config: RightyConfig) -> [CommonDir] {
        config.syncSendToWithCommonDirs ? config.commonDirs : config.copyToDirs
    }

    static func effectiveMoveToDirs(for config: RightyConfig) -> [CommonDir] {
        config.syncSendToWithCommonDirs ? config.commonDirs : config.moveToDirs
    }

    static func buildPlan(
        config: RightyConfig,
        isItemContext: Bool,
        selected: [URL],
        targeted: URL?,
        appURLResolver: (ToolboxDescriptor) -> URL?,
        customAppExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
        has7zTool: Bool = true,
        hasCWEBPTool: Bool = true
    ) -> BuiltMenuPlan {
        // 选中很多文件时只抽检前 200 项，防止主线程 stat 拖慢右键菜单弹出
        let sample = selected.prefix(200)
        var hasFolder = false
        var hasNonFolder = false
        var hasPrintableFile = false
        var filesWithExtension: [URL] = []
        var hasImage = false
        var hasArchive = false
        var hasHiddenSelected = false
        var hasVisibleSelected = false
        var hasGarbledName = false

        for url in sample {
            if !hasFolder && isPlainFolderEntry(url) {
                hasFolder = true
            }
            if !hasNonFolder && !ToolboxCatalog.isDirectoryURL(url) {
                hasNonFolder = true
            }
            if !hasPrintableFile && isPrintableFileEntry(url) {
                hasPrintableFile = true
            }
            if isFileWithExtensionEntry(url) {
                filesWithExtension.append(url)
            }
            if !hasImage && ToolboxCatalog.isImageURL(url) {
                hasImage = true
            }
            if !hasArchive && ToolboxCatalog.isArchiveURL(url) {
                hasArchive = true
            }
            if !(hasHiddenSelected && hasVisibleSelected) {
                if isHiddenEntry(atPath: url.path) {
                    hasHiddenSelected = true
                } else {
                    hasVisibleSelected = true
                }
            }
            if !hasGarbledName && GarbledNameFixer.repairFilename(url.lastPathComponent) != nil {
                hasGarbledName = true
            }
        }
        let hasFileWithExtension = !filesWithExtension.isEmpty
        let isSingleArchive = isItemContext && selected.count == 1 && hasArchive
        let redundantSingleArchiveKeys: Set<String> = [
            "compressZip", "compressZipDelete", "compress7z", "compress7zDelete", "compressTarGz",
        ]

        var entries: [RightyMenuEntry] = []
        for entry in config.toolboxItems where entry.enabled {
            guard let descriptor = ToolboxCatalog.descriptor(for: entry.key) else { continue }
            if entry.key == "addCommonDir" && !config.showCommonDirectoryMenu { continue }
            if !has7zTool && ToolboxCatalog.keysRequiring7z.contains(entry.key) { continue }
            if !hasCWEBPTool && ToolboxCatalog.keysRequiringCWEBP.contains(entry.key) { continue }
            if (entry.key == "compressSeparateZip" || entry.key == "compressSeparate7z") && selected.count < 2 {
                continue
            }
            if isSingleArchive && redundantSingleArchiveKeys.contains(entry.key) {
                continue
            }
            if descriptor.appBundleID != nil || descriptor.appName != nil {
                if appURLResolver(descriptor) == nil { continue }
            }
            let matches: Bool
            switch descriptor.context {
            case .any: matches = true
            case .container: matches = !isItemContext
            case .containerOrFolders: matches = !isItemContext || hasFolder
            case .items: matches = isItemContext
            case .files: matches = isItemContext && hasNonFolder
            case .printableFiles: matches = isItemContext && hasPrintableFile
            case .filesWithExtension: matches = isItemContext && hasFileWithExtension
            case .folders: matches = isItemContext && hasFolder
            case .images: matches = isItemContext && hasImage
            case .archives: matches = isItemContext && hasArchive
            case .hiddenItems: matches = isItemContext && hasHiddenSelected
            case .visibleItems: matches = isItemContext && hasVisibleSelected
            case .garbledItems: matches = isItemContext && hasGarbledName
            }
            if matches {
                entries.append(.builtin(entry, descriptor))
            }
        }

        for customApp in config.customOpenApps where customApp.enabled {
            guard !customApp.appPath.isEmpty, customAppExists(customApp.appPath) else { continue }
            if customApp.isTerminal && isItemContext && !hasFolder { continue }
            entries.append(.customApp(customApp))
        }

        var groupCounts: [ToolboxGroup: Int] = [:]
        var hasToggleLock = false
        var hasToggleExt = false
        for entry in entries {
            groupCounts[entry.group, default: 0] += 1
            if case .builtin(let item, _) = entry {
                if item.key == "toggleLock" { hasToggleLock = true }
                if item.key == "toggleFileExtension" { hasToggleExt = true }
            }
        }

        let lockTargets = hasToggleLock ? (isItemContext ? Array(sample) : (targeted.map { [$0] } ?? [])) : []
        let allTargetsLocked = !lockTargets.isEmpty && lockTargets.allSatisfy {
            isLockedEntry(atPath: $0.path)
        }
        let allFileExtensionsHidden = hasToggleExt && !filesWithExtension.isEmpty && filesWithExtension.allSatisfy {
            (try? $0.resourceValues(forKeys: [.hasHiddenExtensionKey]).hasHiddenExtension) == true
        }
        let singleSelectedName = (isItemContext && selected.count == 1) ? selected[0].lastPathComponent : nil

        return BuiltMenuPlan(
            entries: entries,
            groupCounts: groupCounts,
            showNewFileMenu: !isItemContext,
            showCopyToMenu: isItemContext && config.enableCopyToMenu,
            showMoveToMenu: isItemContext && config.enableMoveToMenu,
            showCommonDirectoryMenu: !isItemContext && config.showCommonDirectoryMenu,
            showFileIconMenu: isItemContext && config.enableFileIconMenu,
            showPasteCutMenu: !isItemContext || (selected.count == 1 && hasFolder),
            allTargetsLocked: allTargetsLocked,
            allFileExtensionsHidden: allFileExtensionsHidden,
            singleSelectedName: singleSelectedName
        )
    }
}
