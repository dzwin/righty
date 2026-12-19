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
    let allTargetsLocked: Bool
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
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let std = URL(fileURLWithPath: trimmed).standardizedFileURL.path
        // 用 realpath 逐级解析最近存在的祖先目录，避免 Foundation 对 /private/tmp 行为不一致
        var current = std
        var tailComponents: [String] = []
        while !current.isEmpty {
            if let resolvedPtr = realpath(current, nil) {
                defer { free(resolvedPtr) }
                var resolved = String(cString: resolvedPtr)
                for part in tailComponents.reversed() {
                    resolved = (resolved == "/" ? "/" : resolved + "/") + part
                }
                if resolved.count > 1 && resolved.hasSuffix("/") {
                    return String(resolved.dropLast())
                }
                return resolved
            }
            if current == "/" { break }
            let url = URL(fileURLWithPath: current)
            tailComponents.append(url.lastPathComponent)
            current = url.deletingLastPathComponent().path
        }
        if std.count > 1 && std.hasSuffix("/") {
            return String(std.dropLast())
        }
        return std
    }

    static func isBlacklisted(selectedPaths: [String], targetedPath: String?, blacklistedDirs: [String]) -> Bool {
        guard !blacklistedDirs.isEmpty else { return false }
        let normalizedRules = blacklistedDirs.map { normalizedPath($0).lowercased() }.filter { !$0.isEmpty }
        guard !normalizedRules.isEmpty else { return false }

        var checkPaths = selectedPaths.map { normalizedPath($0).lowercased() }.filter { !$0.isEmpty }
        if let targetedPath {
            let normTarget = normalizedPath(targetedPath).lowercased()
            if !normTarget.isEmpty {
                checkPaths.append(normTarget)
            }
        }
        return checkPaths.contains { path in
            normalizedRules.contains { blocked in
                if blocked == "/" { return true }
                return path == blocked || path.hasPrefix(blocked + "/")
            }
        }
    }

    static func dynamicTitle(
        for item: ToolboxItem,
        descriptor: ToolboxDescriptor,
        allTargetsLocked: Bool,
        singleSelectedName: String?
    ) -> String {
        if item.key == "toggleLock" && item.name == descriptor.name {
            return allTargetsLocked ? "取消锁定" : "锁定"
        }
        if let singleName = singleSelectedName, item.name == descriptor.name {
            switch item.key {
            case "compressZip": return "压缩为 \"\(singleName).zip\""
            case "compressZipDelete": return "压缩为 \"\(singleName).zip\" 并删除原文件"
            case "compress7z": return "压缩为 \"\(singleName).7z\""
            case "compress7zDelete": return "压缩为 \"\(singleName).7z\" 并删除原文件"
            case "compressTarGz": return "压缩为 \"\(singleName).tar.gz\""
            default: break
            }
        }
        return item.name
    }

    static func buildPlan(
        config: RightyConfig,
        isItemContext: Bool,
        selected: [URL],
        targeted: URL?,
        appURLResolver: (ToolboxDescriptor) -> URL?,
        customAppExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) -> BuiltMenuPlan {
        // 选中很多文件时只抽检前 200 项，防止主线程 stat 拖慢右键菜单弹出
        let sample = selected.prefix(200)
        let hasFolder = sample.contains { ToolboxCatalog.isDirectoryURL($0) }
        let hasImage = sample.contains { ToolboxCatalog.isImageURL($0) }
        let hasArchive = sample.contains { ToolboxCatalog.isArchiveURL($0) }

        var entries: [RightyMenuEntry] = []
        for entry in config.toolboxItems where entry.enabled {
            guard let descriptor = ToolboxCatalog.descriptor(for: entry.key) else { continue }
            if entry.key == "addCommonDir" && !config.showCommonDirectoryMenu { continue }
            if (entry.key == "compressSeparateZip" || entry.key == "compressSeparate7z") && selected.count < 2 {
                continue
            }
            if descriptor.appBundleID != nil || descriptor.appName != nil {
                if appURLResolver(descriptor) == nil { continue }
            }
            let matches: Bool
            switch descriptor.context {
            case .any: matches = true
            case .items: matches = isItemContext
            case .folders: matches = isItemContext && hasFolder
            case .images: matches = isItemContext && hasImage
            case .archives: matches = isItemContext && hasArchive
            }
            if matches {
                entries.append(.builtin(entry, descriptor))
            }
        }

        for customApp in config.customOpenApps where customApp.enabled {
            guard !customApp.appPath.isEmpty, customAppExists(customApp.appPath) else { continue }
            entries.append(.customApp(customApp))
        }

        var groupCounts: [ToolboxGroup: Int] = [:]
        for entry in entries {
            groupCounts[entry.group, default: 0] += 1
        }

        let lockTargets = isItemContext ? Array(sample) : (targeted.map { [$0] } ?? [])
        let allTargetsLocked = !lockTargets.isEmpty && lockTargets.allSatisfy {
            (try? $0.resourceValues(forKeys: [.isUserImmutableKey]).isUserImmutable) == true
        }
        let singleSelectedName = (isItemContext && selected.count == 1) ? selected[0].lastPathComponent : nil

        return BuiltMenuPlan(
            entries: entries,
            groupCounts: groupCounts,
            allTargetsLocked: allTargetsLocked,
            singleSelectedName: singleSelectedName
        )
    }
}
