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

    // 判断目标是否在外接磁盘上（内置第二 APFS 分区 volumeIsInternal == true 不视为外接磁盘）
    static func isOnExternalVolume(_ url: URL) -> Bool {
        if let rv = try? url.resourceValues(forKeys: [.volumeIsRootFileSystemKey, .volumeIsInternalKey]) {
            if rv.volumeIsRootFileSystem == true { return false }
            if rv.volumeIsInternal == true { return false }
            if rv.volumeIsInternal == false { return true }
        }
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL.path
        return resolved.hasPrefix("/Volumes/")
    }

    private static func matchesTrashPath(_ normLower: String, userTrashLower: String) -> Bool {
        guard !normLower.isEmpty else { return false }
        if normLower == userTrashLower || normLower.hasPrefix(userTrashLower + "/") {
            return true
        }
        if normLower == "/.trashes" || normLower.hasPrefix("/.trashes/") || normLower.contains("/.trashes/") || normLower.hasSuffix("/.trashes") {
            return true
        }
        return false
    }

    // 废纸篓目录检查（~/.Trash 以及外置卷 /.Trashes）
    static func isTrashPath(_ rawPath: String) -> Bool {
        guard !rawPath.isEmpty else { return false }
        let userTrash = normalizedPath(ConfigStore.realHomeDirectory + "/.Trash").lowercased()
        return matchesTrashPath(normalizedPath(rawPath).lowercased(), userTrashLower: userTrash)
    }

    static func isInTrash(selectedPaths: [String], targetedPath: String?) -> Bool {
        let userTrash = normalizedPath(ConfigStore.realHomeDirectory + "/.Trash").lowercased()
        if let targetedPath, !targetedPath.isEmpty {
            if matchesTrashPath(normalizedPath(targetedPath).lowercased(), userTrashLower: userTrash) {
                return true
            }
        }
        guard !selectedPaths.isEmpty else { return false }
        var resolvedParentCache: [String: String] = [:]
        for raw in selectedPaths {
            var trimmed = raw.hasPrefix("~") ? expandTildePath(raw) : raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            while trimmed.count > 1 && trimmed.hasSuffix("/") {
                trimmed.removeLast()
            }
            // 快速词法检查，覆盖所有选中项且无截断盲区
            let fastLower = trimmed.lowercased()
            if matchesTrashPath(fastLower, userTrashLower: userTrash) {
                return true
            }
            var st = stat()
            let lstatOK = (lstat(trimmed, &st) == 0)
            let isSymlink = lstatOK && (st.st_mode & S_IFMT) == S_IFLNK
            if trimmed != "/",
               !trimmed.contains("/.."),
               !trimmed.contains("/./"),
               !trimmed.hasSuffix("/."),
               !isSymlink,
               let slash = trimmed.lastIndex(of: "/") {
                let parentRaw = slash == trimmed.startIndex ? "/" : String(trimmed[..<slash])
                let parentResolved: String
                if let cached = resolvedParentCache[parentRaw] {
                    parentResolved = cached
                } else {
                    let resolved = normalizedPath(parentRaw).lowercased()
                    resolvedParentCache[parentRaw] = resolved
                    parentResolved = resolved
                }
                if matchesTrashPath(parentResolved, userTrashLower: userTrash) {
                    return true
                }
                let childName = trimmed[trimmed.index(after: slash)...].lowercased()
                let fullLower = (parentResolved == "/" ? "/" : parentResolved + "/") + childName
                if matchesTrashPath(fullLower, userTrashLower: userTrash) {
                    return true
                }
            } else {
                if matchesTrashPath(normalizedPath(trimmed).lowercased(), userTrashLower: userTrash) {
                    return true
                }
            }
        }
        return false
    }

    // 仅当目录真实存在且位于只读卷或当前用户无写权限时返回 false；
    // 磁盘上已存在的非目录项（普通文件、.app 包目录、悬空/循环符号链接、失效访达替身）一律返回 false；
    // 不存在的合成测试路径默认放行；自动解析符号链接与访达替身指向的实际目录
    static func isDirectoryWritable(_ url: URL?) -> Bool {
        guard let url else { return false }
        var rawPath = url.path
        guard !rawPath.isEmpty else { return false }
        if let resolved = resolvedFolderURL(for: url) {
            let path = resolved.path
            var st = stat()
            guard stat(path, &st) == 0 else { return true }
            guard (st.st_mode & S_IFMT) == S_IFDIR else { return false }
            if let rv = try? resolved.resourceValues(forKeys: [.volumeIsReadOnlyKey]), rv.volumeIsReadOnly == true {
                return false
            }
            return access(path, W_OK) == 0
        }
        while rawPath.count > 1 && rawPath.hasSuffix("/") {
            rawPath.removeLast()
        }
        var lst = stat()
        if lstat(rawPath, &lst) == 0 {
            // 已存在但 resolvedFolderURL == nil：普通文件、包目录、悬空/循环符号链接或失效替身，均不是可写普通目录
            return false
        }
        // 不存在的合成测试路径默认放行
        return true
    }

    // 剪贴板粘贴目标检查：禁止粘贴到只读目录或被剪切文件夹自身/子目录内（支持解析目录替身与符号链接）
    static func canPasteCut(paths cutPaths: [String], into targetDirectory: URL?) -> Bool {
        guard let targetDirectory, !cutPaths.isEmpty else { return false }
        let effectiveTarget = resolvedFolderURL(for: targetDirectory) ?? targetDirectory
        guard isDirectoryWritable(effectiveTarget) else { return false }
        for raw in cutPaths {
            if wouldTransferIntoSelf(source: URL(fileURLWithPath: raw), destination: effectiveTarget) {
                return false
            }
        }
        return true
    }

    // 右键菜单长文件名中间省略，避免超长文件名把整个右键菜单拉满屏幕
    static func truncatedMenuDisplayName(_ name: String, maxLength: Int = 28) -> String {
        guard maxLength >= 8, name.count > maxLength else { return name }
        let keepHead = (maxLength - 1) / 2
        let keepTail = maxLength - 1 - keepHead
        return String(name.prefix(keepHead)) + "…" + String(name.suffix(keepTail))
    }

    // 在只读卷/无写权限目录中依然可安全执行的只读工具箱动作
    static let readOnlyAllowedToolboxKeys: Set<String> = [
        "fileInfo",
        "shortcutDesktop",
        "airDrop",
        "copyName",
        "copyPath",
        "addCommonDir",
        "setAsWallpaper",
        "printFiles",
        "generateQRCode",
        "terminal",
    ]

    // 破坏性或全局隐藏操作：在菜单中于其上方插入分隔线以防误触
    static let destructiveToolboxKeys: Set<String> = [
        "permanentDelete",
        "hideAll",
    ]

    static func isAllowedInReadOnlyContext(_ descriptor: ToolboxDescriptor) -> Bool {
        if descriptor.appBundleID != nil || descriptor.appName != nil {
            return true
        }
        return readOnlyAllowedToolboxKeys.contains(descriptor.key)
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

    // 可打印的普通文件（排除普通文件夹、指向文件夹/包/替身的符号链接、悬空或循环符号链接、访达替身和 .app/.pages 等包目录；保留指向真实普通文件的符号链接）
    static func isPrintableFileEntry(_ url: URL) -> Bool {
        if isFolderLikeEntry(url) { return false }
        let isSymlink = isSymbolicLinkEntry(atPath: url.path)
        if isSymlink {
            guard let resolvedPtr = realpath(url.path, nil) else { return false }
            defer { free(resolvedPtr) }
            let resolved = URL(fileURLWithPath: String(cString: resolvedPtr))
            guard let rv = try? resolved.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isPackageKey, .isAliasFileKey, .isSymbolicLinkKey]) else {
                return false
            }
            let isNonSymlinkAlias = (rv.isAliasFile == true) && (rv.isSymbolicLink != true)
            return rv.isRegularFile == true && rv.isDirectory != true && rv.isPackage != true && !isNonSymlinkAlias
        }
        if let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .isAliasFileKey]) {
            let isNonSymlinkAlias = (values.isAliasFile == true) && (values.isSymbolicLink != true)
            return values.isDirectory != true && values.isPackage != true && !isNonSymlinkAlias
        }
        return !url.hasDirectoryPath && !packageDirectoryExtensions.contains(url.pathExtension.lowercased())
    }

    // 带实际扩展名的非目录文件（排除纯点文件如 .env 以及指向目录的符号链接）
    static func isFileWithExtensionEntry(_ url: URL) -> Bool {
        guard !ToolboxCatalog.isDirectoryURL(url), !isFolderLikeEntry(url) else { return false }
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

    // 解析普通文件夹、指向普通文件夹的符号链接或访达替身（排除 .app/.pages 等包目录）
    // 使用 POSIX realpath 替代 resolvingSymlinksInPath()，避免 Foundation 剥离 /private 前缀导致 /tmp -> /tmp 误判为未解析
    static func resolvedFolderURL(for url: URL) -> URL? {
        if isPlainFolderEntry(url) { return url }
        let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isAliasFileKey])
        let isSymlink = (values?.isSymbolicLink == true) || isSymbolicLinkEntry(atPath: url.path)
        if isSymlink {
            guard let resolvedPtr = realpath(url.path, nil) else { return nil }
            defer { free(resolvedPtr) }
            let resolved = URL(fileURLWithPath: String(cString: resolvedPtr))
            return isPlainFolderEntry(resolved) ? resolved : nil
        }
        if values?.isAliasFile == true,
           let resolved = try? URL(resolvingAliasFileAt: url, options: [.withoutUI, .withoutMounting]) {
            return isPlainFolderEntry(resolved) ? resolved : nil
        }
        return nil
    }

    // 普通文件夹或指向普通文件夹的符号链接/访达替身（排除包目录），用于终端、常用目录、粘贴与文件夹图标
    static func isFolderLikeEntry(_ url: URL) -> Bool {
        resolvedFolderURL(for: url) != nil
    }

    private static func resolveAliasTargetLowerIfNeeded(_ path: String, mode: mode_t) -> String? {
        guard (mode & S_IFMT) == S_IFREG else { return nil }
        let url = URL(fileURLWithPath: path)
        guard let values = try? url.resourceValues(forKeys: [.isAliasFileKey, .isSymbolicLinkKey]),
              values.isAliasFile == true,
              values.isSymbolicLink != true,
              let resolved = try? URL(resolvingAliasFileAt: url, options: [.withoutUI, .withoutMounting]) else {
            return nil
        }
        return normalizedPath(resolved.path).lowercased()
    }

    static func isBlacklisted(selectedPaths: [String], targetedPath: String?, blacklistedDirs: [String]) -> Bool {
        guard !blacklistedDirs.isEmpty else { return false }
        let normalizedRules = blacklistedDirs.map { normalizedPath($0).lowercased() }.filter { !$0.isEmpty }
        guard !normalizedRules.isEmpty else { return false }
        if normalizedRules.contains("/") { return true }

        // 同时保留展开后的词法规则，用于 O(N) 零分配预检（零系统调用即可秒杀全部非符号链接命中）
        let lexicalRules = Array(Set(normalizedRules + blacklistedDirs.compactMap { raw -> String? in
            var p = expandTildePath(raw)
            while p.count > 1 && p.hasSuffix("/") { p.removeLast() }
            return p.isEmpty ? nil : p.lowercased()
        }))

        func matchesAnyRule(_ normalizedLower: String) -> Bool {
            guard !normalizedLower.isEmpty else { return false }
            return normalizedRules.contains { blocked in
                normalizedLower == blocked || normalizedLower.hasPrefix(blocked + "/")
            }
        }

        func matchesAnyLexicalRule(_ lower: String) -> Bool {
            guard !lower.isEmpty else { return false }
            return lexicalRules.contains { blocked in
                lower == blocked || lower.hasPrefix(blocked + "/")
            }
        }

        // 先检查目标目录（含访达替身指向黑名单目录的情况），命中则立刻返回
        if let targetedPath, !targetedPath.isEmpty {
            var trimmedTarget = targetedPath.hasPrefix("~")
                ? expandTildePath(targetedPath)
                : targetedPath.trimmingCharacters(in: .whitespacesAndNewlines)
            while trimmedTarget.count > 1 && trimmedTarget.hasSuffix("/") {
                trimmedTarget.removeLast()
            }
            if matchesAnyRule(normalizedPath(trimmedTarget).lowercased()) {
                return true
            }
            var tst = stat()
            if lstat(trimmedTarget, &tst) == 0,
               let aliasTarget = resolveAliasTargetLowerIfNeeded(trimmedTarget, mode: tst.st_mode),
               matchesAnyRule(aliasTarget) {
                return true
            }
        }

        guard !selectedPaths.isEmpty else { return false }

        // 单遍全量检查：先词法快判，再复用去重后的父目录 realpath（含已存在非链接项与不存在路径），
        // 仅对真实符号链接或含 /.. /./ 的路径做单独 realpath；小选集（<= 64 项）同时解析访达替身目标
        let checkAliases = selectedPaths.count <= 64
        var resolvedParentCache: [String: String] = [:]
        for raw in selectedPaths {
            var trimmed: String
            if raw.hasPrefix("/"), let last = raw.last, last != " ", last != "\n", last != "\t", last != "\r" {
                trimmed = raw
            } else if raw.hasPrefix("~") {
                trimmed = expandTildePath(raw)
            } else {
                trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard !trimmed.isEmpty else { continue }
            while trimmed.count > 1 && trimmed.hasSuffix("/") {
                trimmed.removeLast()
            }
            let hasDotSegments = trimmed.contains("/..") || trimmed.contains("/./") || trimmed.hasSuffix("/.")
            if !hasDotSegments && matchesAnyLexicalRule(trimmed.lowercased()) {
                return true
            }
            var st = stat()
            let lstatOK = (lstat(trimmed, &st) == 0)
            let isSymlink = lstatOK && (st.st_mode & S_IFMT) == S_IFLNK
            if trimmed != "/", !hasDotSegments, !isSymlink, let slash = trimmed.lastIndex(of: "/") {
                let parentRaw = slash == trimmed.startIndex ? "/" : String(trimmed[..<slash])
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
                let childName = trimmed[trimmed.index(after: slash)...].lowercased()
                let fullLower = (parentResolved == "/" ? "/" : parentResolved + "/") + childName
                if matchesAnyRule(fullLower) {
                    return true
                }
                if checkAliases, lstatOK,
                   let aliasTarget = resolveAliasTargetLowerIfNeeded(trimmed, mode: st.st_mode),
                   matchesAnyRule(aliasTarget) {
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
            let displaySingleName = truncatedMenuDisplayName(singleName)
            if english {
                switch item.key {
                case "compressZip": return "Compress to \"\(displaySingleName).zip\""
                case "compressZipDelete": return "Compress to \"\(displaySingleName).zip\" & Delete"
                case "compress7z": return "Compress to \"\(displaySingleName).7z\""
                case "compress7zDelete": return "Compress to \"\(displaySingleName).7z\" & Delete"
                case "compressTarGz": return "Compress to \"\(displaySingleName).tar.gz\""
                default: break
                }
            } else {
                switch item.key {
                case "compressZip": return "压缩为 \"\(displaySingleName).zip\""
                case "compressZipDelete": return "压缩为 \"\(displaySingleName).zip\" 并删除原文件"
                case "compress7z": return "压缩为 \"\(displaySingleName).7z\""
                case "compress7zDelete": return "压缩为 \"\(displaySingleName).7z\" 并删除原文件"
                case "compressTarGz": return "压缩为 \"\(displaySingleName).tar.gz\""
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
        hasCWEBPTool: Bool = true,
        isWritable: Bool? = nil
    ) -> BuiltMenuPlan {
        // 虚拟容器（如最近使用/搜索结果/网络的空白处，targeted == nil）无真实目录，隐藏目录绑定操作
        let hasContainerDirectory = !isItemContext && (targeted != nil)
        let effectiveWritable: Bool = {
            if let isWritable { return isWritable }
            if isItemContext {
                let dirToCheck = targeted ?? selected.first?.deletingLastPathComponent()
                return isDirectoryWritable(dirToCheck)
            }
            return targeted.map { isDirectoryWritable($0) } ?? false
        }()

        // 选中很多文件时只抽检前 200 项，防止主线程 stat 拖慢右键菜单弹出
        let sample = selected.prefix(200)
        var hasPlainFolder = false
        var hasFolderLike = false
        var hasNonFolder = false
        var hasPrintableFile = false
        var filesWithExtension: [URL] = []
        var hasImage = false
        var hasArchive = false
        var hasHiddenSelected = false
        var hasVisibleSelected = false
        var hasGarbledName = false

        for url in sample {
            if !hasPlainFolder && isPlainFolderEntry(url) {
                hasPlainFolder = true
            }
            let folderLike = isFolderLikeEntry(url)
            if !hasFolderLike && folderLike {
                hasFolderLike = true
            }
            if !hasNonFolder && !ToolboxCatalog.isDirectoryURL(url) && !folderLike {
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
        if isItemContext || hasContainerDirectory {
            for entry in config.toolboxItems where entry.enabled {
                guard let descriptor = ToolboxCatalog.descriptor(for: entry.key) else { continue }
                if !effectiveWritable && !isAllowedInReadOnlyContext(descriptor) { continue }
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
                case .containerOrFolders: matches = !isItemContext || hasFolderLike
                case .items: matches = isItemContext
                case .files: matches = isItemContext && hasNonFolder
                case .printableFiles: matches = isItemContext && hasPrintableFile
                case .filesWithExtension: matches = isItemContext && hasFileWithExtension
                case .folders: matches = isItemContext && hasPlainFolder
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
                if customApp.isTerminal && isItemContext && !hasFolderLike { continue }
                entries.append(.customApp(customApp))
            }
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
        let resolvedPasteTarget = selected.count == 1 ? selected.first.flatMap { resolvedFolderURL(for: $0) } : nil
        let canPasteIntoFolder = resolvedPasteTarget != nil && isDirectoryWritable(resolvedPasteTarget)

        return BuiltMenuPlan(
            entries: entries,
            groupCounts: groupCounts,
            showNewFileMenu: hasContainerDirectory && effectiveWritable,
            showCopyToMenu: isItemContext && config.enableCopyToMenu,
            showMoveToMenu: isItemContext && config.enableMoveToMenu && effectiveWritable,
            showCommonDirectoryMenu: !isItemContext && config.showCommonDirectoryMenu,
            showFileIconMenu: isItemContext && config.enableFileIconMenu && hasFolderLike && effectiveWritable,
            showPasteCutMenu: (hasContainerDirectory && effectiveWritable) || canPasteIntoFolder,
            allTargetsLocked: allTargetsLocked,
            allFileExtensionsHidden: allFileExtensionsHidden,
            singleSelectedName: singleSelectedName
        )
    }
}
