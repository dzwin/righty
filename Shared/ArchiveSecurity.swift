import Foundation

// 解压产物路径边界检查，防止 Zip Slip 和越界符号链接

enum ArchiveSecurity {
    private static let maxSymlinkHops = 40

    private static func securityError(_ message: String) -> NSError {
        NSError(domain: "Righty.Security", code: 403, userInfo: [NSLocalizedDescriptionKey: message])
    }

    // 检查暂存目录内的所有文件和符号链接是否都留在 stagingDir 里
    static func validateExtractedDirectory(_ stagingDir: URL, lang: AppLanguage = .system) throws {
        let fm = FileManager.default
        // 统一使用 POSIX realpath 归一化，避免 Foundation resolvingSymlinksInPath() 对 /private/var 前缀剥离不一致
        let canonicalRoot = MenuModelBuilder.normalizedPath(stagingDir.path)
        let canonicalRootURL = URL(fileURLWithPath: canonicalRoot, isDirectory: true)
        let rootPrefix = canonicalRoot.hasSuffix("/") ? canonicalRoot : canonicalRoot + "/"

        func isInsideRoot(_ path: String) -> Bool {
            path == canonicalRoot || path.hasPrefix(rootPrefix)
        }

        var enumError: Error?
        guard let enumerator = fm.enumerator(
            at: canonicalRootURL,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: [],
            errorHandler: { url, error in
                enumError = securityError(L10n.t(
                    "无法审计解压产物「\(url.lastPathComponent)」：\(error.localizedDescription)",
                    "Could not inspect extracted entry \"\(url.lastPathComponent)\": \(error.localizedDescription)",
                    lang: lang
                ))
                return false
            }
        ) else {
            throw securityError(L10n.t(
                "无法遍历解压暂存目录进行安全校验。",
                "Could not scan extraction staging directory for security checks.",
                lang: lang
            ))
        }

        for case let itemURL as URL in enumerator {
            if let enumError { throw enumError }

            let parentResolved = MenuModelBuilder.normalizedPath(itemURL.deletingLastPathComponent().path)
            guard isInsideRoot(parentResolved) else {
                throw securityError(L10n.t(
                    "检测到越界路径（\(itemURL.lastPathComponent)），已中止解压以保护系统安全。",
                    "Blocked out-of-bounds path (\(itemURL.lastPathComponent)) during extraction.",
                    lang: lang
                ))
            }

            let values: URLResourceValues
            do {
                values = try itemURL.resourceValues(forKeys: [.isSymbolicLinkKey])
            } catch {
                throw securityError(L10n.t(
                    "无法读取解压项属性（\(itemURL.lastPathComponent)），已中止解压。",
                    "Could not read attributes for extracted item (\(itemURL.lastPathComponent)). Extraction aborted.",
                    lang: lang
                ))
            }

            if values.isSymbolicLink == true {
                let rawDest: String
                do {
                    rawDest = try fm.destinationOfSymbolicLink(atPath: itemURL.path)
                } catch {
                    throw securityError(L10n.t(
                        "无法读取符号链接目标（\(itemURL.lastPathComponent)），已中止解压。",
                        "Could not read symlink target (\(itemURL.lastPathComponent)). Extraction aborted.",
                        lang: lang
                    ))
                }
                guard !rawDest.isEmpty else {
                    throw securityError(L10n.t(
                        "检测到非法空符号链接（\(itemURL.lastPathComponent)），已中止解压。",
                        "Blocked empty symlink (\(itemURL.lastPathComponent)). Extraction aborted.",
                        lang: lang
                    ))
                }

                let finalTarget = try resolveWithinBoundary(
                    rawDestination: rawDest,
                    startingDirectory: parentResolved,
                    canonicalRoot: canonicalRoot,
                    rootPrefix: rootPrefix,
                    linkName: itemURL.lastPathComponent,
                    lang: lang
                )
                guard isInsideRoot(finalTarget) else {
                    throw securityError(L10n.t(
                        "压缩包包含指向目录外部的符号链接（\(itemURL.lastPathComponent) → \(rawDest)），已中止解压以保护系统安全。",
                        "Blocked symlink escaping the destination folder (\(itemURL.lastPathComponent) → \(rawDest)).",
                        lang: lang
                    ))
                }

                let sysResolved = MenuModelBuilder.normalizedPath(itemURL.path)
                guard isInsideRoot(sysResolved) else {
                    throw securityError(L10n.t(
                        "压缩包包含越界符号链接（\(itemURL.lastPathComponent) → \(rawDest)），已中止解压以保护系统安全。",
                        "Blocked out-of-bounds symlink (\(itemURL.lastPathComponent) → \(rawDest)).",
                        lang: lang
                    ))
                }
            } else {
                let name = itemURL.lastPathComponent
                let canonicalItem = (parentResolved == "/" ? "/" : parentResolved + "/") + name
                if name == ".." || !isInsideRoot(canonicalItem) {
                    throw securityError(L10n.t(
                        "检测到非法路径越界（\(itemURL.lastPathComponent)），已中止解压。",
                        "Blocked illegal path traversal (\(itemURL.lastPathComponent)). Extraction aborted.",
                        lang: lang
                    ))
                }
            }
        }
        if let enumError { throw enumError }
    }

    // 单顶层条目防套娃移出前的二次边界校验：
    // 1. 禁止顶层单符号链接直接提级（如 link -> . 移出后将指向外部目标父目录）
    // 2. 单顶层目录/包目录在移出后成为新根，必须以自身为边界重新校验内部符号链接，防止 ../ 逃逸
    static func validateSingleRootForUnwrap(_ singleEntry: URL, lang: AppLanguage = .system) throws {
        if MenuModelBuilder.isSymbolicLinkEntry(atPath: singleEntry.path) {
            throw securityError(L10n.t(
                "压缩包顶层包含符号链接（\(singleEntry.lastPathComponent)），已中止解压以保护系统安全。",
                "Blocked top-level symlink (\(singleEntry.lastPathComponent)) during extraction.",
                lang: lang
            ))
        }
        let rv = try? singleEntry.resourceValues(forKeys: [.isDirectoryKey])
        if rv?.isDirectory == true {
            try validateExtractedDirectory(singleEntry, lang: lang)
        }
    }

    // 按路径段逐级展开中间符号链接，悬空目标也能算准最终位置
    private static func resolveWithinBoundary(
        rawDestination: String,
        startingDirectory: String,
        canonicalRoot: String,
        rootPrefix: String,
        linkName: String,
        lang: AppLanguage
    ) throws -> String {
        let fm = FileManager.default

        func isInsideRoot(_ path: String) -> Bool {
            path == canonicalRoot || path.hasPrefix(rootPrefix)
        }

        func parentDirectory(of path: String) -> String {
            var comps = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
            if !comps.isEmpty {
                comps.removeLast()
            }
            return comps.isEmpty ? "/" : "/" + comps.joined(separator: "/")
        }

        var currentPath: String
        var remaining: [String]
        if rawDestination.hasPrefix("/") {
            currentPath = "/"
            remaining = rawDestination.split(separator: "/").map(String.init)
            let lexicalAbs = MenuModelBuilder.normalizedPath(rawDestination)
            if !isInsideRoot(lexicalAbs) {
                throw securityError(L10n.t(
                    "压缩包包含指向绝对外部路径的符号链接（\(linkName) → \(rawDestination)），已中止解压以保护系统安全。",
                    "Blocked symlink targeting an external absolute path (\(linkName) → \(rawDestination)).",
                    lang: lang
                ))
            }
        } else {
            currentPath = startingDirectory
            remaining = rawDestination.split(separator: "/").map(String.init)
        }

        var hops = 0
        while !remaining.isEmpty {
            let component = remaining.removeFirst()
            if component.isEmpty || component == "." {
                continue
            }
            if component == ".." {
                currentPath = parentDirectory(of: currentPath)
                if !isInsideRoot(currentPath) {
                    throw securityError(L10n.t(
                        "压缩包包含越界父级遍历符号链接（\(linkName) → \(rawDestination)），已中止解压以保护系统安全。",
                        "Blocked symlink traversing above the destination folder (\(linkName) → \(rawDestination)).",
                        lang: lang
                    ))
                }
                continue
            }

            let nextPath = (currentPath == "/" ? "/" : currentPath + "/") + component
            // 若当前段指向已存在的符号链接，展开它并把目标段压回队首继续追踪
            if let dest = try? fm.destinationOfSymbolicLink(atPath: nextPath) {
                hops += 1
                if hops > maxSymlinkHops {
                    throw securityError(L10n.t(
                        "压缩包包含循环或过深嵌套符号链接（\(linkName)），已中止解压。",
                        "Blocked cyclic or deeply nested symlink (\(linkName)). Extraction aborted.",
                        lang: lang
                    ))
                }
                if dest.hasPrefix("/") {
                    let lexicalAbs = MenuModelBuilder.normalizedPath(dest)
                    if !isInsideRoot(lexicalAbs) {
                        throw securityError(L10n.t(
                            "压缩包包含链式越界符号链接（\(linkName) → \(dest)），已中止解压以保护系统安全。",
                            "Blocked chained symlink escaping the destination folder (\(linkName) → \(dest)).",
                            lang: lang
                        ))
                    }
                    currentPath = "/"
                    remaining = dest.split(separator: "/").map(String.init) + remaining
                } else {
                    remaining = dest.split(separator: "/").map(String.init) + remaining
                }
            } else {
                currentPath = nextPath
            }
        }
        return currentPath
    }
}
