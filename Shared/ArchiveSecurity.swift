import Foundation

// 解压产物路径边界检查，防止 Zip Slip 和越界符号链接

enum ArchiveSecurity {
    private static let maxSymlinkHops = 40

    private static func securityError(_ message: String) -> NSError {
        NSError(domain: "Righty.Security", code: 403, userInfo: [NSLocalizedDescriptionKey: message])
    }

    // 检查暂存目录内的所有文件和符号链接是否都留在 stagingDir 里
    static func validateExtractedDirectory(_ stagingDir: URL) throws {
        let fm = FileManager.default
        let canonicalRoot = stagingDir.resolvingSymlinksInPath().standardizedFileURL.path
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
                enumError = securityError("无法审计解压产物「\(url.lastPathComponent)」：\(error.localizedDescription)")
                return false
            }
        ) else {
            throw securityError("无法遍历解压暂存目录进行安全校验。")
        }

        for case let itemURL as URL in enumerator {
            if let enumError { throw enumError }

            let parentResolved = itemURL.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
            guard isInsideRoot(parentResolved) else {
                throw securityError("检测到越界路径（\(itemURL.lastPathComponent)），已中止解压以保护系统安全。")
            }

            let values: URLResourceValues
            do {
                values = try itemURL.resourceValues(forKeys: [.isSymbolicLinkKey])
            } catch {
                throw securityError("无法读取解压项属性（\(itemURL.lastPathComponent)），已中止解压。")
            }

            if values.isSymbolicLink == true {
                let rawDest: String
                do {
                    rawDest = try fm.destinationOfSymbolicLink(atPath: itemURL.path)
                } catch {
                    throw securityError("无法读取符号链接目标（\(itemURL.lastPathComponent)），已中止解压。")
                }
                guard !rawDest.isEmpty else {
                    throw securityError("检测到非法空符号链接（\(itemURL.lastPathComponent)），已中止解压。")
                }

                let finalTarget = try resolveWithinBoundary(
                    rawDestination: rawDest,
                    startingDirectory: parentResolved,
                    canonicalRoot: canonicalRoot,
                    rootPrefix: rootPrefix,
                    linkName: itemURL.lastPathComponent
                )
                guard isInsideRoot(finalTarget) else {
                    throw securityError("压缩包包含指向目录外部的符号链接（\(itemURL.lastPathComponent) → \(rawDest)），已中止解压以保护系统安全。")
                }

                let sysResolved = itemURL.resolvingSymlinksInPath().standardizedFileURL.path
                guard isInsideRoot(sysResolved) else {
                    throw securityError("压缩包包含越界符号链接（\(itemURL.lastPathComponent) → \(rawDest)），已中止解压以保护系统安全。")
                }
            } else {
                let canonicalItem = URL(fileURLWithPath: parentResolved)
                    .appendingPathComponent(itemURL.lastPathComponent)
                    .standardizedFileURL.path
                if !isInsideRoot(canonicalItem) {
                    throw securityError("检测到非法路径越界（\(itemURL.lastPathComponent)），已中止解压。")
                }
            }
        }
        if let enumError { throw enumError }
    }

    // 按路径段逐级展开中间符号链接，悬空目标也能算准最终位置
    private static func resolveWithinBoundary(
        rawDestination: String,
        startingDirectory: String,
        canonicalRoot: String,
        rootPrefix: String,
        linkName: String
    ) throws -> String {
        let fm = FileManager.default

        func isInsideRoot(_ path: String) -> Bool {
            path == canonicalRoot || path.hasPrefix(rootPrefix)
        }

        var currentPath: String
        var remaining: [String]
        if rawDestination.hasPrefix("/") {
            currentPath = "/"
            remaining = rawDestination.split(separator: "/").map(String.init)
            let lexicalAbs = URL(fileURLWithPath: rawDestination).standardizedFileURL.path
            if !isInsideRoot(lexicalAbs) {
                throw securityError("压缩包包含指向绝对外部路径的符号链接（\(linkName) → \(rawDestination)），已中止解压以保护系统安全。")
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
                currentPath = URL(fileURLWithPath: currentPath).deletingLastPathComponent().standardizedFileURL.path
                if !isInsideRoot(currentPath) {
                    throw securityError("压缩包包含越界父级遍历符号链接（\(linkName) → \(rawDestination)），已中止解压以保护系统安全。")
                }
                continue
            }

            let nextPath = (currentPath == "/" ? "/" : currentPath + "/") + component
            // 若当前段指向已存在的符号链接，展开它并把目标段压回队首继续追踪
            if let dest = try? fm.destinationOfSymbolicLink(atPath: nextPath) {
                hops += 1
                if hops > maxSymlinkHops {
                    throw securityError("压缩包包含循环或过深嵌套符号链接（\(linkName)），已中止解压。")
                }
                if dest.hasPrefix("/") {
                    let lexicalAbs = URL(fileURLWithPath: dest).standardizedFileURL.path
                    if !isInsideRoot(lexicalAbs) {
                        throw securityError("压缩包包含链式越界符号链接（\(linkName) → \(dest)），已中止解压以保护系统安全。")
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
        return URL(fileURLWithPath: currentPath).standardizedFileURL.path
    }
}
