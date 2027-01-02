import AppKit
import Foundation

extension AppModel {

    // MARK: - 压缩引擎工具查找

    static func find7zTool() -> String? {
        ToolboxCatalog.find7zTool()
    }

    static func findXZTool() -> String? {
        ToolboxCatalog.findXZTool()
    }

    private static let archiveCommandTimeout: TimeInterval = 3600
    private static let archiveWrongPasswordCode = 401
    private static let archiveUnsupportedEncryptionCode = 415

    private func makeArchiveStagingDir(in parent: URL, taskID: UUID?) throws -> URL {
        let dir = parent.appendingPathComponent(".righty-archive-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        Shell.registerStagingURL(dir, for: taskID)
        setBackgroundTaskStagingDir(taskID, url: dir)
        return dir
    }

    private func finishArchiveStagingDir(_ dir: URL, taskID: UUID?) {
        setBackgroundTaskStagingDir(taskID, url: nil)
        Shell.unregisterStagingURL(dir, for: taskID)
        Shell.removePathForcefully(dir)
    }

    private static func cancelledError(lang: AppLanguage) -> NSError {
        NSError(domain: "Righty", code: 999, userInfo: [NSLocalizedDescriptionKey: L10n.t("已取消", "Cancelled", lang: lang)])
    }

    private static func wrongPasswordError(lang: AppLanguage) -> NSError {
        NSError(domain: "Righty", code: archiveWrongPasswordCode, userInfo: [NSLocalizedDescriptionKey: L10n.t("密码错误", "Wrong password", lang: lang)])
    }

    private static func unsupportedEncryptionError(_ message: String) -> NSError {
        NSError(domain: "Righty", code: archiveUnsupportedEncryptionCode, userInfo: [NSLocalizedDescriptionKey: message])
    }

    private static func localizedSeparator(lang: AppLanguage) -> String {
        L10n.t("：", ": ", lang: lang)
    }

    /// 清理 7zz 原始 CLI 输出中的退格符 (\u{08})、版权横幅、进度残留与内部临时目录路径，仅保留可读错误摘要
    private static func sanitize7zOutput(_ raw: String, fallback: String) -> String {
        var cleanedScalars: [UnicodeScalar] = []
        cleanedScalars.reserveCapacity(raw.unicodeScalars.count)
        for scalar in raw.unicodeScalars {
            if scalar.value == 0x08 {
                if let last = cleanedScalars.last, last != "\n" {
                    cleanedScalars.removeLast()
                }
            } else if scalar.value == 0x0D {
                cleanedScalars.append("\n")
            } else if scalar.value >= 0x20 || scalar.value == 0x0A || scalar.value == 0x09 {
                cleanedScalars.append(scalar)
            }
        }
        var text = String(String.UnicodeScalarView(cleanedScalars))
        // 脱敏隐藏暂存目录名（.righty-extract-<UUID> / .righty-archive-<UUID>）
        if let regex = try? NSRegularExpression(pattern: #"\.righty-(extract|archive)-[0-9A-Fa-f-]+"#) {
            let range = NSRange(text.startIndex..., in: text)
            text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: "<temp>")
        }

        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { line in
                guard !line.isEmpty else { return false }
                let lower = line.lowercased()
                if lower.hasPrefix("7-zip") || lower.contains("igor pavlov") || lower.hasPrefix("copyright") { return false }
                if lower.hasPrefix("scanning the drive") || lower.hasPrefix("extracting archive:") || lower.hasPrefix("creating archive:") { return false }
                if lower == "--" || lower.hasPrefix("path =") || lower.hasPrefix("type =") || lower.hasPrefix("physical size =") { return false }
                if lower.hasPrefix("archives with errors:") || lower.hasPrefix("sub items errors:") || lower.hasPrefix("open errors:") { return false }
                if lower == "errors:" || lower.hasPrefix("files read from disk:") || lower.hasPrefix("archive size:") { return false }
                if lower.hasSuffix("%") && lower.dropLast().allSatisfy({ $0.isNumber || $0 == " " }) { return false }
                return true
            }

        let errorLines = lines.filter { line in
            let lower = line.lowercased()
            return lower.hasPrefix("error:") || lower.contains("wrong password") || lower.contains("headers error")
                || lower.contains("data error") || lower.contains("cannot open") || lower.contains("can not open") || lower.contains("crc failed")
        }
        let chosen = errorLines.isEmpty ? Array(lines.suffix(3)) : Array(errorLines.prefix(3))
        let joined = chosen.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? fallback : joined
    }

    private func progressCallback(for taskID: UUID?, itemIndex: Int = 0, totalItems: Int = 1) -> ((Data) -> Void)? {
        guard let taskID else { return nil }
        return { [weak self] data in
            guard let pct = Shell.parseLastPercentage(in: data) else { return }
            let overall: Int
            if totalItems > 1 {
                overall = Int((Double(itemIndex) + Double(pct) / 100.0) / Double(totalItems) * 100.0)
            } else {
                overall = pct
            }
            self?.updateBackgroundTaskProgress(taskID, percent: overall)
        }
    }

    /// 转义 Info-ZIP (`unzip` / `zipinfo`) 通配符 `[` `*` `?`，避免 `[2025] report.zip` 这类文件名匹配失败
    private static func escapeInfoZipWildcards(_ path: String) -> String {
        var out = ""
        out.reserveCapacity(path.count + 8)
        for ch in path {
            switch ch {
            case "[", "*", "?":
                out.append("[\(ch)]")
            default:
                out.append(ch)
            }
        }
        return out
    }

    private static func removeDirectoryForcefully(_ dir: URL) {
        Shell.removePathForcefully(dir)
    }

    // 单个项目打包为 zip：符号链接改用 zip -y 保留链接本身，避免 ditto 解引用或在悬空链接上失败
    private static func compressSingleItemToZip(source: URL, dest: URL, parent: URL, stagingDir: URL, lang: AppLanguage, taskID: UUID? = nil) -> ShellResult {
        if MenuModelBuilder.isSymbolicLinkEntry(atPath: source.path) {
            return Shell.run("/usr/bin/zip", ["-r", "-y", "-q", "-b", stagingDir.path, dest.path, "--", source.lastPathComponent], workingDirectory: parent, timeout: archiveCommandTimeout, lang: lang, taskID: taskID)
        }
        var isDir: ObjCBool = false
        FileManager.default.fileExists(atPath: source.path, isDirectory: &isDir)
        var args = ["-c", "-k", "--sequesterRsrc"]
        if isDir.boolValue { args.append("--keepParent") }
        args += [source.path, dest.path]
        return Shell.run("/usr/bin/ditto", args, timeout: archiveCommandTimeout, lang: lang, taskID: taskID)
    }

    private static func clearDirectoryContents(_ dir: URL) {
        if let partial = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for item in partial {
                removeDirectoryForcefully(item)
            }
        }
    }

    // MARK: - 压缩入口

    func compressToZip(_ command: PendingCommand, deleteOriginal: Bool, snapshot: RightyConfig, taskID: UUID? = nil) {
        let lang = snapshot.language
        let sep = Self.localizedSeparator(lang: lang)
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        let fm = FileManager.default
        let groups = groupURLsByParent(all)
        var failures: [String] = []
        var createdCount = 0

        for (groupIdx, (parent, urls)) in groups.enumerated() {
            if Shell.isCancelled(taskID: taskID) { return }
            let desiredName = urls.count == 1
                ? urls[0].lastPathComponent + ".zip"
                : "\(L10n.t("归档", "Archive", lang: lang)).zip"
            let stagingDir: URL
            do {
                stagingDir = try makeArchiveStagingDir(in: parent, taskID: taskID)
            } catch {
                failures.append("\(desiredName)\(sep)\(error.localizedDescription)")
                continue
            }
            defer { finishArchiveStagingDir(stagingDir, taskID: taskID) }
            let tempDest = stagingDir.appendingPathComponent("archive.zip")
            let result: ShellResult
            if urls.count == 1 {
                result = Self.compressSingleItemToZip(source: urls[0], dest: tempDest, parent: parent, stagingDir: stagingDir, lang: lang, taskID: taskID)
            } else {
                let names = urls.map(\.lastPathComponent)
                // 始终传 -y 保留符号链接，-b 将 zip 临时文件限制在 stagingDir 内便于取消时彻底清理
                result = Shell.run("/usr/bin/zip", ["-r", "-y", "-q", "-b", stagingDir.path, tempDest.path, "--"] + names, workingDirectory: parent, timeout: Self.archiveCommandTimeout, lang: lang, taskID: taskID)
            }
            if result.cancelled || Shell.isCancelled(taskID: taskID) {
                AppLog.write("压缩为 zip 已取消: \(desiredName)")
                return
            }
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            if result.status == 0 {
                let dest = uniqueURL(in: parent, name: desiredName, isDirectory: false)
                do {
                    try fm.moveItem(at: tempDest, to: dest)
                    createdCount += 1
                    AppLog.write("压缩为 zip: \(dest.path) delete=\(deleteOriginal) status=0 out=\(output)")
                    if Shell.isCancelled(taskID: taskID) { return }
                    if deleteOriginal {
                        for u in urls {
                            if MenuModelBuilder.isProtectedCriticalPath(u) {
                                failures.append(L10n.t(
                                    "已生成压缩包，但「\(u.lastPathComponent)」属于受保护目录，已保留原目录",
                                    "Archive created, but \"\(u.lastPathComponent)\" is a protected folder and was kept",
                                    lang: lang
                                ))
                                continue
                            }
                            do {
                                try fm.removeItem(at: u)
                            } catch {
                                failures.append(L10n.t(
                                    "已生成压缩包，但删除原文件「\(u.lastPathComponent)」失败：\(error.localizedDescription)",
                                    "Archive created, but failed to delete \"\(u.lastPathComponent)\": \(error.localizedDescription)",
                                    lang: lang
                                ))
                            }
                        }
                    }
                } catch {
                    AppLog.write("压缩为 zip 落盘失败: \(dest.path) \(error.localizedDescription)")
                    failures.append("\(desiredName)\(sep)\(error.localizedDescription)")
                }
            } else {
                AppLog.write("压缩为 zip 失败: \(desiredName) status=\(result.status) out=\(output)")
                failures.append("\(desiredName)\(sep)\(output.isEmpty ? L10n.t("压缩失败", "Compression failed", lang: lang) : output)")
            }
            if let taskID, groups.count > 1 {
                updateBackgroundTaskProgress(taskID, percent: Int(Double(groupIdx + 1) / Double(groups.count) * 100))
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("压缩为 zip 失败", "ZIP Compression Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            let hudText = groups.count > 1
                ? L10n.t("已在 \(createdCount) 个目录生成 ZIP", "Created ZIP in \(createdCount) folders", lang: lang)
                : L10n.t("已压缩为 ZIP", "ZIP Archive Created", lang: lang)
            showHUD(hudText, systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    func compressToSeparateZips(_ command: PendingCommand, snapshot: RightyConfig, taskID: UUID? = nil) {
        let lang = snapshot.language
        let sep = Self.localizedSeparator(lang: lang)
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        let fm = FileManager.default
        var failures: [String] = []
        for (idx, source) in all.enumerated() {
            if Shell.isCancelled(taskID: taskID) { return }
            let parent = source.deletingLastPathComponent()
            let desiredName = source.lastPathComponent + ".zip"
            let stagingDir: URL
            do {
                stagingDir = try makeArchiveStagingDir(in: parent, taskID: taskID)
            } catch {
                failures.append("\(source.lastPathComponent)\(sep)\(error.localizedDescription)")
                continue
            }
            let tempDest = stagingDir.appendingPathComponent("archive.zip")
            let result = Self.compressSingleItemToZip(source: source, dest: tempDest, parent: parent, stagingDir: stagingDir, lang: lang, taskID: taskID)
            if result.cancelled || Shell.isCancelled(taskID: taskID) {
                finishArchiveStagingDir(stagingDir, taskID: taskID)
                AppLog.write("压缩到单独 zip 已取消: \(source.lastPathComponent)")
                return
            }
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            if result.status == 0 {
                let dest = uniqueURL(in: parent, name: desiredName, isDirectory: false)
                do {
                    try fm.moveItem(at: tempDest, to: dest)
                    AppLog.write("压缩到单独 zip: \(dest.path) status=0")
                } catch {
                    failures.append("\(source.lastPathComponent)\(sep)\(error.localizedDescription)")
                }
            } else {
                AppLog.write("压缩到单独 zip 失败: \(desiredName) status=\(result.status)")
                failures.append("\(source.lastPathComponent)\(sep)\(output.isEmpty ? L10n.t("压缩失败", "Compression failed", lang: lang) : output)")
            }
            finishArchiveStagingDir(stagingDir, taskID: taskID)
            if let taskID, all.count > 1 {
                updateBackgroundTaskProgress(taskID, percent: Int(Double(idx + 1) / Double(all.count) * 100))
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("压缩到单独的 zip 失败", "ZIP Compression Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已生成 \(all.count) 个 ZIP 包", "Created \(all.count) ZIP Archive(s)", lang: lang), systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    func compressToSeparate7z(_ command: PendingCommand, snapshot: RightyConfig, taskID: UUID? = nil) {
        let lang = snapshot.language
        let sep = Self.localizedSeparator(lang: lang)
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        guard let tool = Self.find7zTool() else {
            AppLog.write("压缩到单独 7z 失败: 未安装 7zz")
            showErrorAlert(
                title: L10n.t("未检测到 7-Zip（7zz）", "7-Zip (7zz) Not Found", lang: lang),
                message: L10n.t(
                    "压缩为 7z 格式需要 7-Zip 命令行工具，请在终端执行：\nbrew install sevenzip\n安装后即可使用。",
                    "Creating 7z archives requires 7-Zip (7zz). Run in Terminal:\nbrew install sevenzip",
                    lang: lang
                )
            )
            return
        }
        let fm = FileManager.default
        var failures: [String] = []
        for (idx, source) in all.enumerated() {
            if Shell.isCancelled(taskID: taskID) { return }
            let onChunk = progressCallback(for: taskID, itemIndex: idx, totalItems: all.count)
            let parent = source.deletingLastPathComponent()
            let desiredName = source.lastPathComponent + ".7z"
            let stagingDir: URL
            do {
                stagingDir = try makeArchiveStagingDir(in: parent, taskID: taskID)
            } catch {
                failures.append("\(source.lastPathComponent)\(sep)\(error.localizedDescription)")
                continue
            }
            let tempDest = stagingDir.appendingPathComponent("archive.7z")
            let safeName = ToolboxCatalog.safeArchiveOperandName(source.lastPathComponent)
            let args = ["a", "-t7z", "-mx=3", "-mmt=on", "-bsp1", "-y", "-spd", "-snl", "-w\(stagingDir.path)", tempDest.path, "--", safeName]
            let result = Shell.run(tool, args, workingDirectory: parent, timeout: Self.archiveCommandTimeout, lang: lang, taskID: taskID, onOutputChunk: onChunk)
            if result.cancelled || Shell.isCancelled(taskID: taskID) {
                finishArchiveStagingDir(stagingDir, taskID: taskID)
                AppLog.write("压缩到单独 7z 已取消: \(source.lastPathComponent)")
                return
            }
            if result.status == 0 {
                let dest = uniqueURL(in: parent, name: desiredName, isDirectory: false)
                do {
                    try fm.moveItem(at: tempDest, to: dest)
                    AppLog.write("压缩到单独 7z: \(dest.path) status=0")
                } catch {
                    failures.append("\(source.lastPathComponent)\(sep)\(error.localizedDescription)")
                }
            } else {
                AppLog.write("压缩到单独 7z 失败: \(desiredName) status=\(result.status)")
                let cleanMsg = Self.sanitize7zOutput(result.output, fallback: L10n.t("压缩失败", "Compression failed", lang: lang))
                failures.append("\(source.lastPathComponent)\(sep)\(cleanMsg)")
            }
            finishArchiveStagingDir(stagingDir, taskID: taskID)
            if let taskID, all.count > 1 {
                updateBackgroundTaskProgress(taskID, percent: Int(Double(idx + 1) / Double(all.count) * 100))
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("压缩到单独的 7z 失败", "7z Compression Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已生成 \(all.count) 个 7z 包", "Created \(all.count) 7z Archive(s)", lang: lang), systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    func compressTo7z(_ command: PendingCommand, password: String? = nil, deleteOriginal: Bool = false, snapshot: RightyConfig, taskID: UUID? = nil) {
        let lang = snapshot.language
        let sep = Self.localizedSeparator(lang: lang)
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        guard let tool = Self.find7zTool() else {
            AppLog.write("压缩为 7z 失败: 未安装 7zz")
            showErrorAlert(
                title: L10n.t("未检测到 7-Zip（7zz）", "7-Zip (7zz) Not Found", lang: lang),
                message: L10n.t(
                    "压缩为 7z 格式需要 7-Zip 命令行工具，请在终端执行：\nbrew install sevenzip\n安装后即可使用。",
                    "Creating 7z archives requires 7-Zip (7zz). Run in Terminal:\nbrew install sevenzip",
                    lang: lang
                )
            )
            return
        }

        let fm = FileManager.default
        let groups = groupURLsByParent(all)
        var failures: [String] = []
        var createdCount = 0

        for (groupIdx, (parent, urls)) in groups.enumerated() {
            if Shell.isCancelled(taskID: taskID) { return }
            let onChunk = progressCallback(for: taskID, itemIndex: groupIdx, totalItems: groups.count)
            let baseName = urls.count == 1 ? urls[0].lastPathComponent : L10n.t("归档", "Archive", lang: lang)
            let desiredName = baseName + ".7z"
            let stagingDir: URL
            do {
                stagingDir = try makeArchiveStagingDir(in: parent, taskID: taskID)
            } catch {
                failures.append("\(desiredName)\(sep)\(error.localizedDescription)")
                continue
            }
            defer { finishArchiveStagingDir(stagingDir, taskID: taskID) }
            let tempDest = stagingDir.appendingPathComponent("archive.7z")
            var args = ["a", "-t7z", "-mx=3", "-mmt=on", "-bsp1", "-y", "-spd", "-snl", "-w\(stagingDir.path)"]
            if let password, !password.isEmpty {
                args.append("-p\(password)")
                args.append("-mhe=on")
            }
            args.append(tempDest.path)
            args.append("--")
            args.append(contentsOf: urls.map { ToolboxCatalog.safeArchiveOperandName($0.lastPathComponent) })

            let result = Shell.run(tool, args, workingDirectory: parent, timeout: Self.archiveCommandTimeout, lang: lang, taskID: taskID, onOutputChunk: onChunk)
            if result.cancelled || Shell.isCancelled(taskID: taskID) {
                AppLog.write("压缩为 7z 已取消: \(desiredName)")
                return
            }
            if result.status == 0 {
                let dest = uniqueURL(in: parent, name: desiredName, isDirectory: false)
                do {
                    try fm.moveItem(at: tempDest, to: dest)
                    createdCount += 1
                    AppLog.write("压缩为 7z: \(dest.path) encrypted=\(password != nil) delete=\(deleteOriginal) status=0")
                    if Shell.isCancelled(taskID: taskID) { return }
                    if deleteOriginal {
                        for u in urls {
                            if MenuModelBuilder.isProtectedCriticalPath(u) {
                                failures.append(L10n.t(
                                    "已生成 7z，但「\(u.lastPathComponent)」属于受保护目录，已保留原目录",
                                    "7z archive created, but \"\(u.lastPathComponent)\" is a protected folder and was kept",
                                    lang: lang
                                ))
                                continue
                            }
                            do {
                                try fm.removeItem(at: u)
                            } catch {
                                failures.append(L10n.t(
                                    "已生成 7z，但删除原文件「\(u.lastPathComponent)」失败：\(error.localizedDescription)",
                                    "7z archive created, but failed to delete \"\(u.lastPathComponent)\": \(error.localizedDescription)",
                                    lang: lang
                                ))
                            }
                        }
                    }
                } catch {
                    AppLog.write("压缩为 7z 落盘失败: \(dest.path) \(error.localizedDescription)")
                    failures.append("\(desiredName)\(sep)\(error.localizedDescription)")
                }
            } else {
                AppLog.write("压缩为 7z 失败: \(desiredName) status=\(result.status)")
                let cleanMsg = Self.sanitize7zOutput(result.output, fallback: L10n.t("7z 压缩失败", "7z compression failed", lang: lang))
                failures.append("\(desiredName)\(sep)\(cleanMsg)")
            }
            if let taskID, groups.count > 1 {
                updateBackgroundTaskProgress(taskID, percent: Int(Double(groupIdx + 1) / Double(groups.count) * 100))
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("压缩为 7z 失败", "7z Compression Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            let hudText = groups.count > 1
                ? L10n.t("已在 \(createdCount) 个目录生成 7z", "Created 7z in \(createdCount) folders", lang: lang)
                : L10n.t("已压缩为 7z", "7z Archive Created", lang: lang)
            showHUD(hudText, systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    func compressToTarGz(_ command: PendingCommand, snapshot: RightyConfig, taskID: UUID? = nil) {
        let lang = snapshot.language
        let sep = Self.localizedSeparator(lang: lang)
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        let fm = FileManager.default
        let groups = groupURLsByParent(all)
        var failures: [String] = []
        var createdCount = 0

        for (groupIdx, (parent, urls)) in groups.enumerated() {
            if Shell.isCancelled(taskID: taskID) { return }
            let baseName = urls.count == 1 ? urls[0].lastPathComponent : L10n.t("归档", "Archive", lang: lang)
            let desiredName = baseName + ".tar.gz"
            let stagingDir: URL
            do {
                stagingDir = try makeArchiveStagingDir(in: parent, taskID: taskID)
            } catch {
                failures.append("\(desiredName)\(sep)\(error.localizedDescription)")
                continue
            }
            defer { finishArchiveStagingDir(stagingDir, taskID: taskID) }
            let tempDest = stagingDir.appendingPathComponent("archive.tar.gz")
            // 使用 --null -T - 通过 stdin 传入 NUL 分隔的原始文件名，避开 bsdtar 的 @archive 合并语法与 - 选项解析，同时不留下多余的 ./ 前缀
            let stdinPayload = Data((urls.map(\.lastPathComponent).joined(separator: "\0") + "\0").utf8)
            let args = ["-czf", tempDest.path, "-C", parent.path, "--null", "-T", "-"]
            let result = Shell.run("/usr/bin/bsdtar", args, timeout: Self.archiveCommandTimeout, stdinData: stdinPayload, lang: lang, taskID: taskID)
            if result.cancelled || Shell.isCancelled(taskID: taskID) {
                AppLog.write("压缩为 tar.gz 已取消: \(desiredName)")
                return
            }
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            if result.status == 0 {
                let dest = uniqueURL(in: parent, name: desiredName, isDirectory: false)
                do {
                    try fm.moveItem(at: tempDest, to: dest)
                    createdCount += 1
                    AppLog.write("压缩为 tar.gz: \(dest.path) status=0")
                } catch {
                    failures.append("\(desiredName)\(sep)\(error.localizedDescription)")
                }
            } else {
                AppLog.write("压缩为 tar.gz 失败: \(desiredName) status=\(result.status)")
                failures.append("\(desiredName)\(sep)\(output.isEmpty ? L10n.t("tar.gz 压缩失败", "tar.gz compression failed", lang: lang) : output)")
            }
            if let taskID, groups.count > 1 {
                updateBackgroundTaskProgress(taskID, percent: Int(Double(groupIdx + 1) / Double(groups.count) * 100))
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("压缩为 tar.gz 失败", "tar.gz Compression Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            let hudText = groups.count > 1
                ? L10n.t("已在 \(createdCount) 个目录生成 tar.gz", "Created tar.gz in \(createdCount) folders", lang: lang)
                : L10n.t("已压缩为 tar.gz", "tar.gz Archive Created", lang: lang)
            showHUD(hudText, systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    func compressEncrypted(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        let has7z = Self.find7zTool() != nil

        DispatchQueue.main.async {
            var selectedFormatIndex = 0
            var deleteOriginal = false
            var validationError = ""

            var finalPassword: String?
            while true {
                let alert = NSAlert()
                self.applyAppearance(to: alert, mode: snapshot.appearance)
                alert.alertStyle = .informational
                alert.messageText = L10n.t("加密压缩", "Encrypted Archive", lang: lang)
                alert.informativeText = L10n.t(
                    "设置压缩格式与密码（已选 \(all.count) 项）：",
                    "Choose format and password (\(all.count) selected):",
                    lang: lang
                )

                let hasError = !validationError.isEmpty
                let accessoryHeight: CGFloat = hasError ? 148 : 122
                let yOffset: CGFloat = hasError ? 26 : 0
                let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: accessoryHeight))

                let formatLabel = NSTextField(labelWithString: L10n.t("格式：", "Format:", lang: lang))
                formatLabel.frame = NSRect(x: 0, y: 94 + yOffset, width: 72, height: 22)
                let formatPopup = NSPopUpButton(frame: NSRect(x: 76, y: 90 + yOffset, width: 284, height: 26), pullsDown: false)
                formatPopup.autoenablesItems = false
                let zipChoice = L10n.t("ZIP（系统原生兼容）", "ZIP (built-in compatibility)", lang: lang)
                let sevenZChoice = has7z
                    ? L10n.t("7z（高压缩率 + 文件名加密）", "7z (high ratio + encrypted names)", lang: lang)
                    : L10n.t("7z（需安装 7zz：brew install sevenzip）", "7z (Requires 7zz: brew install sevenzip)", lang: lang)
                formatPopup.addItems(withTitles: [zipChoice, sevenZChoice])
                if !has7z {
                    formatPopup.item(at: 1)?.isEnabled = false
                }
                formatPopup.selectItem(at: has7z ? min(selectedFormatIndex, 1) : 0)

                let passLabel = NSTextField(labelWithString: L10n.t("密码：", "Password:", lang: lang))
                passLabel.frame = NSRect(x: 0, y: 60 + yOffset, width: 72, height: 22)
                let passField = NSSecureTextField(frame: NSRect(x: 76, y: 58 + yOffset, width: 284, height: 24))
                passField.placeholderString = L10n.t("输入加密密码", "Enter password", lang: lang)

                let confirmLabel = NSTextField(labelWithString: L10n.t("确认：", "Confirm:", lang: lang))
                confirmLabel.frame = NSRect(x: 0, y: 28 + yOffset, width: 72, height: 22)
                let confirmField = NSSecureTextField(frame: NSRect(x: 76, y: 26 + yOffset, width: 284, height: 24))
                confirmField.placeholderString = L10n.t("再次输入密码", "Re-enter password", lang: lang)

                let deleteCheck = NSButton(checkboxWithTitle: L10n.t("压缩成功后删除原文件", "Delete originals after archiving", lang: lang), target: nil, action: nil)
                deleteCheck.frame = NSRect(x: 76, y: yOffset, width: 284, height: 20)
                deleteCheck.state = deleteOriginal ? .on : .off

                accessory.addSubview(formatLabel)
                accessory.addSubview(formatPopup)
                accessory.addSubview(passLabel)
                accessory.addSubview(passField)
                accessory.addSubview(confirmLabel)
                accessory.addSubview(confirmField)
                accessory.addSubview(deleteCheck)

                if hasError {
                    let errorLabel = NSTextField(labelWithString: validationError)
                    errorLabel.frame = NSRect(x: 76, y: 2, width: 284, height: 18)
                    errorLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
                    errorLabel.textColor = .systemRed
                    accessory.addSubview(errorLabel)
                }

                alert.accessoryView = accessory
                alert.addButton(withTitle: L10n.t("开始加密压缩", "Create Archive", lang: lang))
                alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
                NSApp.activate(ignoringOtherApps: true)
                alert.window.initialFirstResponder = passField

                guard alert.runModal() == .alertFirstButtonReturn else { return }

                selectedFormatIndex = formatPopup.indexOfSelectedItem
                deleteOriginal = deleteCheck.state == .on
                let password = passField.stringValue
                let confirm = confirmField.stringValue

                if password.isEmpty {
                    NSSound.beep()
                    validationError = L10n.t("密码不能为空，请输入加密密码。", "Password cannot be empty.", lang: lang)
                    continue
                }
                if password != confirm {
                    NSSound.beep()
                    validationError = L10n.t("两次输入的密码不一致，请重新输入。", "Passwords do not match. Please try again.", lang: lang)
                    continue
                }
                finalPassword = password
                break
            }

            guard let password = finalPassword else { return }
            let use7z = selectedFormatIndex == 1 && has7z
            let shouldDelete = deleteOriginal

            let label = L10n.t("正在加密压缩…", "Creating encrypted archive…", lang: lang)
            let detail = all.count == 1 ? all[0].lastPathComponent : L10n.t("\(all.count) 项", "\(all.count) items", lang: lang)
            self.enqueueHeavyTask(label: label, detail: detail, systemImage: "lock.doc.fill") { token in
                if use7z {
                    self.compressTo7z(command, password: password, deleteOriginal: shouldDelete, snapshot: snapshot, taskID: token)
                } else {
                    self.compressEncryptedZip(all: all, password: password, deleteOriginal: shouldDelete, snapshot: snapshot, taskID: token)
                }
            }
        }
    }

    private func compressEncryptedZip(all: [URL], password: String, deleteOriginal: Bool, snapshot: RightyConfig, taskID: UUID? = nil) {
        let lang = snapshot.language
        let sep = Self.localizedSeparator(lang: lang)
        let fm = FileManager.default
        let groups = groupURLsByParent(all)
        var failures: [String] = []
        var createdCount = 0

        for (groupIdx, (parent, urls)) in groups.enumerated() {
            if Shell.isCancelled(taskID: taskID) { return }
            let baseName = urls.count == 1 ? urls[0].lastPathComponent : L10n.t("归档", "Archive", lang: lang)
            let desiredName = baseName + ".zip"
            let stagingDir: URL
            do {
                stagingDir = try makeArchiveStagingDir(in: parent, taskID: taskID)
            } catch {
                failures.append("\(desiredName)\(sep)\(error.localizedDescription)")
                continue
            }
            defer { finishArchiveStagingDir(stagingDir, taskID: taskID) }
            let tempDest = stagingDir.appendingPathComponent("archive.zip")
            let names = urls.map(\.lastPathComponent)
            let result = Shell.run("/usr/bin/zip", ["-r", "-y", "-q", "-b", stagingDir.path, "-P\(password)", tempDest.path, "--"] + names, workingDirectory: parent, timeout: Self.archiveCommandTimeout, lang: lang, taskID: taskID)
            if result.cancelled || Shell.isCancelled(taskID: taskID) {
                AppLog.write("加密压缩 zip 已取消: \(desiredName)")
                return
            }
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            if result.status == 0 {
                let dest = uniqueURL(in: parent, name: desiredName, isDirectory: false)
                do {
                    try fm.moveItem(at: tempDest, to: dest)
                    createdCount += 1
                    AppLog.write("加密压缩 zip: \(dest.path) delete=\(deleteOriginal) status=0")
                    if Shell.isCancelled(taskID: taskID) { return }
                    if deleteOriginal {
                        for u in urls {
                            if MenuModelBuilder.isProtectedCriticalPath(u) {
                                failures.append(L10n.t(
                                    "已生成加密 zip，但「\(u.lastPathComponent)」属于受保护目录，已保留原目录",
                                    "Encrypted ZIP created, but \"\(u.lastPathComponent)\" is a protected folder and was kept",
                                    lang: lang
                                ))
                                continue
                            }
                            do {
                                try fm.removeItem(at: u)
                            } catch {
                                failures.append(L10n.t(
                                    "已生成加密 zip，但删除原文件「\(u.lastPathComponent)」失败：\(error.localizedDescription)",
                                    "Encrypted ZIP created, but failed to delete \"\(u.lastPathComponent)\": \(error.localizedDescription)",
                                    lang: lang
                                ))
                            }
                        }
                    }
                } catch {
                    failures.append("\(desiredName)\(sep)\(error.localizedDescription)")
                }
            } else {
                AppLog.write("加密压缩 zip 失败: \(desiredName) status=\(result.status)")
                failures.append("\(desiredName)\(sep)\(output.isEmpty ? L10n.t("加密压缩失败", "Encrypted compression failed", lang: lang) : output)")
            }
            if let taskID, groups.count > 1 {
                updateBackgroundTaskProgress(taskID, percent: Int(Double(groupIdx + 1) / Double(groups.count) * 100))
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("加密压缩失败", "Encrypted Compression Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            let hudText = groups.count > 1
                ? L10n.t("已在 \(createdCount) 个目录生成加密 ZIP", "Created encrypted ZIP in \(createdCount) folders", lang: lang)
                : L10n.t("已生成加密 ZIP", "Encrypted ZIP Created", lang: lang)
            showHUD(hudText, systemImage: "lock.doc.fill", snapshot: snapshot)
        }
    }

    // MARK: - 解压

    func decompressArchives(_ command: PendingCommand, forceSubfolder: Bool, deleteOriginal: Bool, snapshot: RightyConfig, taskID: UUID? = nil) {
        let lang = snapshot.language
        let sep = Self.localizedSeparator(lang: lang)
        let archives = selectedURLs(command).filter { ToolboxCatalog.isArchiveURL($0) }
        guard !archives.isEmpty else {
            AppLog.write("解压: 没有选中的压缩包")
            return
        }
        let fm = FileManager.default
        var failures: [String] = []
        var extractedCount = 0

        for (idx, archive) in archives.enumerated() {
            if Shell.isCancelled(taskID: taskID) {
                AppLog.write("解压已取消")
                return
            }
            // 始终解压到压缩包自身所在目录（避免访达列表展开子目录或搜索结果视图里解错目录）
            let destination = archive.deletingLastPathComponent()
            do {
                let extracted = try extractAnyArchiveSafely(
                    archive,
                    into: destination,
                    forceSubfolder: forceSubfolder,
                    lang: lang,
                    taskID: taskID,
                    itemIndex: idx,
                    totalItems: archives.count
                )
                extractedCount += 1
                AppLog.write("解压: \(archive.path) -> \(extracted.path)")
                if Shell.isCancelled(taskID: taskID) { return }
                if deleteOriginal {
                    do {
                        try fm.removeItem(at: archive)
                    } catch {
                        failures.append(L10n.t(
                            "已解压「\(archive.lastPathComponent)」，但删除原压缩包失败：\(error.localizedDescription)",
                            "Extracted \"\(archive.lastPathComponent)\", but failed to delete original archive: \(error.localizedDescription)",
                            lang: lang
                        ))
                    }
                }
                if let taskID, archives.count > 1 {
                    updateBackgroundTaskProgress(taskID, percent: Int(Double(idx + 1) / Double(archives.count) * 100))
                }
            } catch {
                if (error as NSError).code == 999 || Shell.isCancelled(taskID: taskID) {
                    AppLog.write("解压已取消: \(archive.lastPathComponent)")
                    if Shell.isCancelled(taskID: taskID) { return }
                    continue
                }
                AppLog.write("解压失败: \(archive.path) \(error.localizedDescription)")
                failures.append("\(archive.lastPathComponent)\(sep)\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("解压失败", "Extraction Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else if extractedCount > 0 {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("解压完成（\(extractedCount) 项）", "Extracted \(extractedCount) archive(s)", lang: lang), systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    private func isPasswordError(_ error: Error) -> Bool {
        let nsError = error as NSError
        // 不支持的加密方式（缺少 7zz 或 AES-256 ZIP）绝不能触发重试密码弹窗
        if nsError.code == Self.archiveUnsupportedEncryptionCode {
            return false
        }
        if nsError.code == Self.archiveWrongPasswordCode {
            return true
        }
        let msg = error.localizedDescription.lowercased()
        if msg.contains("requires 7zz") || msg.contains("not supported") || msg.contains("unsupported") || msg.contains("需要安装 7zz") || msg.contains("需要 7zz") {
            return false
        }
        return msg.contains("incorrect password")
            || msg.contains("wrong password")
            || msg.contains("cannot open encrypted archive")
            || msg.contains("can not open encrypted archive")
            || msg.contains("requires password")
            || msg.contains("密码错误")
    }

    private func extractAnyArchiveSafely(
        _ archive: URL,
        into destination: URL,
        forceSubfolder: Bool,
        lang: AppLanguage,
        taskID: UUID? = nil,
        itemIndex: Int = 0,
        totalItems: Int = 1
    ) throws -> URL {
        let fm = FileManager.default
        let stagingDir = destination.appendingPathComponent(".righty-extract-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: false)
        Shell.registerStagingURL(stagingDir, for: taskID)
        setBackgroundTaskStagingDir(taskID, url: stagingDir)
        defer {
            setBackgroundTaskStagingDir(taskID, url: nil)
            Shell.unregisterStagingURL(stagingDir, for: taskID)
            Self.removeDirectoryForcefully(stagingDir)
        }

        do {
            try runExtractEngine(archive: archive, into: stagingDir, password: nil, lang: lang, taskID: taskID, itemIndex: itemIndex, totalItems: totalItems)
        } catch {
            if (error as NSError).code == 999 || Shell.isCancelled(taskID: taskID) {
                throw Self.cancelledError(lang: lang)
            }
            if isPasswordError(error) {
                var lastError: Error = error
                var succeeded = false
                for attempt in 1...3 {
                    if Shell.isCancelled(taskID: taskID) {
                        throw Self.cancelledError(lang: lang)
                    }
                    let promptHint = attempt == 1
                        ? L10n.t("「\(archive.lastPathComponent)」已加密，请输入密码继续解压：", "\"\(archive.lastPathComponent)\" is encrypted. Enter password to extract:", lang: lang)
                        : L10n.t("密码错误，请重新输入「\(archive.lastPathComponent)」的解压密码（第 \(attempt)/3 次）：", "Wrong password. Re-enter password for \"\(archive.lastPathComponent)\" (attempt \(attempt)/3):", lang: lang)
                    guard let password = promptArchivePassword(message: promptHint, lang: lang, taskID: taskID) else {
                        throw Self.cancelledError(lang: lang)
                    }
                    if Shell.isCancelled(taskID: taskID) {
                        throw Self.cancelledError(lang: lang)
                    }
                    Self.clearDirectoryContents(stagingDir)
                    do {
                        try runExtractEngine(archive: archive, into: stagingDir, password: password, lang: lang, taskID: taskID, itemIndex: itemIndex, totalItems: totalItems)
                        succeeded = true
                        break
                    } catch {
                        if (error as NSError).code == 999 || Shell.isCancelled(taskID: taskID) {
                            throw Self.cancelledError(lang: lang)
                        }
                        lastError = error
                        if !isPasswordError(error) {
                            throw error
                        }
                    }
                }
                if !succeeded {
                    throw lastError
                }
            } else {
                throw error
            }
        }

        // 移出暂存目录前检查解压产物路径边界，防止越界符号链接
        try ArchiveSecurity.validateExtractedDirectory(stagingDir, lang: lang)
        if Shell.isCancelled(taskID: taskID) {
            throw Self.cancelledError(lang: lang)
        }

        let allEntries = try fm.contentsOfDirectory(at: stagingDir, includingPropertiesForKeys: nil)
        let realEntries = allEntries.filter { entry in
            let name = entry.lastPathComponent
            return name != "__MACOSX" && name != ".DS_Store"
        }
        guard !realEntries.isEmpty else {
            throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: L10n.t("压缩包内没有可解压的文件", "No extractable files found in archive", lang: lang)])
        }

        if !forceSubfolder && realEntries.count == 1 {
            let single = realEntries[0]
            try ArchiveSecurity.validateSingleRootForUnwrap(single, lang: lang)
            let directTarget = destination.appendingPathComponent(single.lastPathComponent)
            if !ConfigStore.entryExists(atPath: directTarget.path) {
                try Shell.moveItemPreservingPermissionsAndLock(from: single, to: directTarget)
                return directTarget
            }
            // 单个顶层条目撞名时直接顺延编号移出（如 photos 2/ 或 report 2.txt），避免套娃目录
            let rv = try? single.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isPackageKey])
            let isSymlink = rv?.isSymbolicLink == true
            let isDir = !isSymlink && rv?.isDirectory == true
            let isPkg = !isSymlink && rv?.isPackage == true
            let uniqueTarget = uniqueURL(
                in: destination,
                name: single.lastPathComponent,
                isDirectory: isDir,
                preservePackageExtension: isPkg
            )
            try Shell.moveItemPreservingPermissionsAndLock(from: single, to: uniqueTarget)
            return uniqueTarget
        }

        let folderName = ToolboxCatalog.archiveBaseName(for: archive, lang: lang)
        let targetFolder = uniqueURL(in: destination, name: folderName, isDirectory: true)
        try fm.createDirectory(at: targetFolder, withIntermediateDirectories: false)
        do {
            for entry in realEntries {
                try Shell.moveItemPreservingPermissionsAndLock(from: entry, to: targetFolder.appendingPathComponent(entry.lastPathComponent))
            }
            return targetFolder
        } catch {
            Self.removeDirectoryForcefully(targetFolder)
            throw error
        }
    }

    private func runExtractEngine(
        archive: URL,
        into stagingDir: URL,
        password: String?,
        lang: AppLanguage,
        taskID: UUID? = nil,
        itemIndex: Int = 0,
        totalItems: Int = 1
    ) throws {
        let lowerName = archive.lastPathComponent.lowercased()
        let ext = archive.pathExtension.lowercased()
        let sevenZip = Self.find7zTool()
        let timeout = Self.archiveCommandTimeout
        let onChunk = progressCallback(for: taskID, itemIndex: itemIndex, totalItems: totalItems)

        func fail(_ fallback: String, _ result: ShellResult, is7z: Bool = false) throws {
            if result.cancelled || Shell.isCancelled(taskID: taskID) {
                throw Self.cancelledError(lang: lang)
            }
            let out = is7z
                ? Self.sanitize7zOutput(result.output, fallback: fallback)
                : result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: out.isEmpty ? fallback : out])
        }

        func check7zPasswordFailure(_ result: ShellResult) throws {
            let lower = result.output.lowercased()
            if lower.contains("wrong password")
                || lower.contains("cannot open encrypted archive")
                || lower.contains("can not open encrypted archive") {
                throw Self.wrongPasswordError(lang: lang)
            }
        }

        // 1. 明确有密码时：优先 7zz，其次 unzip（zip）
        if let password {
            if let sevenZip {
                let res = Shell.run(sevenZip, ["x", "-bsp1", "-y", "-spd", "-p\(password)", "-o\(stagingDir.path)", archive.path], timeout: timeout, lang: lang, taskID: taskID, onOutputChunk: onChunk)
                if res.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                if res.status == 0 { return }
                try check7zPasswordFailure(res)
                try fail(L10n.t("解压失败", "Extraction failed", lang: lang), res, is7z: true)
            }
            if ext == "zip" {
                let safePath = Self.escapeInfoZipWildcards(archive.path)
                // 将 -P 与密码拼为单个参数，避免以 - 开头的密码（如 -secret）被 unzip 误判为非法选项；不加 -q 保留诊断信息
                let res = Shell.run("/usr/bin/unzip", ["-P\(password)", "-o", safePath, "-d", stagingDir.path], timeout: timeout, lang: lang, taskID: taskID)
                if res.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                if res.status == 0 { return }
                let lowerOut = res.output.lowercased()
                if res.status == 81 || lowerOut.contains("need pk compat") || lowerOut.contains("unsupported compression") {
                    throw Self.unsupportedEncryptionError(L10n.t(
                        "此 ZIP 使用了系统 unzip 不支持的加密或压缩方式（如 AES-256），请安装 7zz 后重试：\nbrew install sevenzip",
                        "This ZIP uses encryption or compression unsupported by macOS unzip (e.g., AES-256). Install 7zz and retry:\nbrew install sevenzip",
                        lang: lang
                    ))
                }
                if res.status == 82 || lowerOut.contains("incorrect password") {
                    throw Self.wrongPasswordError(lang: lang)
                }
                try fail(L10n.t("ZIP 解压失败", "ZIP extraction failed", lang: lang), res)
            }
            throw Self.unsupportedEncryptionError(L10n.t(
                "解压加密 .\(ext) 需要安装 7zz，请在终端执行：\nbrew install sevenzip",
                "Extracting encrypted .\(ext) requires 7zz. Run in Terminal:\nbrew install sevenzip",
                lang: lang
            ))
        }

        // 2. 复合 tar 包 (.tar.gz / .tar.bz2 / .tar.xz / .tgz / .tbz2 / .txz / .tar / .cpio / .xar / .iso)
        let isCompressedTar = ToolboxCatalog.compoundArchiveSuffixes.contains(where: { lowerName.hasSuffix($0) })
            || ["tgz", "tbz", "tbz2", "txz"].contains(ext)
        let isTarLike = isCompressedTar
            || ["tar", "cpio", "xar", "iso"].contains(ext)
        if isTarLike {
            let res = Shell.run("/usr/bin/bsdtar", ["--no-same-owner", "-xf", archive.path, "-C", stagingDir.path], timeout: timeout, lang: lang, taskID: taskID)
            if res.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
            if res.status == 0 { return }
            let lowerBsdtarOut = res.output.lowercased()
            let blockedBySecurityOrPerm = lowerBsdtarOut.contains("path contains '..'")
                || lowerBsdtarOut.contains("cannot extract through symlink")
                || lowerBsdtarOut.contains("member name contains")
                || lowerBsdtarOut.contains("insecure")
                || lowerBsdtarOut.contains("not permitted")
                || lowerBsdtarOut.contains("permission denied")
                || lowerBsdtarOut.contains("symlink")
            if !blockedBySecurityOrPerm, let sevenZip {
                Self.clearDirectoryContents(stagingDir)
                let res7 = Shell.run(sevenZip, ["x", "-bsp1", "-y", "-spd", "-p", "-o\(stagingDir.path)", archive.path], timeout: timeout, lang: lang, taskID: taskID, onOutputChunk: onChunk)
                if res7.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                if res7.status == 0 {
                    if !isCompressedTar {
                        return
                    }
                    // 对复合压缩 tar 包（如 .tar.zst/.tar.lzma），7zz x 仅解开外层压缩流得到单个 .tar，必须二次解开内层 tar，绝不能把未解包的 .tar 当成成功结果
                    let fm = FileManager.default
                    let extractedEntries = (try? fm.contentsOfDirectory(
                        at: stagingDir,
                        includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]
                    )) ?? []
                    if extractedEntries.count == 1 {
                        let candidate = extractedEntries[0]
                        let rv = try? candidate.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                        if rv?.isRegularFile == true && rv?.isSymbolicLink != true {
                            let innerTar = stagingDir.appendingPathComponent(".righty-inner-\(UUID().uuidString).tar")
                            do {
                                try fm.moveItem(at: candidate, to: innerTar)
                            } catch {
                                Self.clearDirectoryContents(stagingDir)
                                throw error
                            }
                            defer { try? fm.removeItem(at: innerTar) }
                            let innerRes = Shell.run("/usr/bin/bsdtar", ["--no-same-owner", "-xf", innerTar.path, "-C", stagingDir.path], timeout: timeout, lang: lang, taskID: taskID)
                            if innerRes.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                            if innerRes.status == 0 {
                                try? fm.removeItem(at: innerTar)
                                return
                            }
                            Self.clearDirectoryContents(stagingDir)
                            try fail(L10n.t("bsdtar 解压失败", "bsdtar extraction failed", lang: lang), innerRes)
                        }
                    }
                    Self.clearDirectoryContents(stagingDir)
                    try fail(L10n.t("bsdtar 解压失败", "bsdtar extraction failed", lang: lang), res)
                }
                try check7zPasswordFailure(res7)
            }
            try fail(L10n.t("bsdtar 解压失败", "bsdtar extraction failed", lang: lang), res)
        }

        // 3. 7z / rar：优先 7zz（传入 -p 避免加密包挂起等待终端输入），无 7zz 时 7z 可回退 bsdtar
        if ext == "7z" || ext == "rar" {
            if let sevenZip {
                let res = Shell.run(sevenZip, ["x", "-bsp1", "-y", "-spd", "-p", "-o\(stagingDir.path)", archive.path], timeout: timeout, lang: lang, taskID: taskID, onOutputChunk: onChunk)
                if res.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                if res.status == 0 { return }
                try check7zPasswordFailure(res)
                try fail(L10n.t("\(ext) 解压失败", "\(ext) extraction failed", lang: lang), res, is7z: true)
            }
            if ext == "7z" {
                let res = Shell.run("/usr/bin/bsdtar", ["--no-same-owner", "-xf", archive.path, "-C", stagingDir.path], timeout: timeout, lang: lang, taskID: taskID)
                if res.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                if res.status == 0 { return }
                let lowerOut = res.output.lowercased()
                if lowerOut.contains("encrypted") {
                    throw Self.unsupportedEncryptionError(L10n.t(
                        "此 7z 压缩包已加密，解压需要安装 7zz，请在终端执行：\nbrew install sevenzip",
                        "This 7z archive is encrypted. Extracting encrypted .7z requires 7zz. Run in Terminal:\nbrew install sevenzip",
                        lang: lang
                    ))
                }
                try fail(L10n.t("7z 解压失败（如需加密/高级 7z 支持请执行 brew install sevenzip）", "7z extraction failed (for encrypted/advanced 7z support, run: brew install sevenzip)", lang: lang), res)
            }
            throw Self.unsupportedEncryptionError(L10n.t(
                "解压 .rar 需要安装 7zz，请在终端执行：\nbrew install sevenzip",
                "Extracting .rar requires 7zz. Run in Terminal:\nbrew install sevenzip",
                lang: lang
            ))
        }

        // 4. 单文件流压缩 (.gz / .bz2 / .xz)：直接写目标 FileHandle，避免整文件读入内存
        if ext == "gz" || ext == "bz2" || ext == "xz" {
            if let sevenZip {
                let res = Shell.run(sevenZip, ["x", "-bsp1", "-y", "-spd", "-p", "-o\(stagingDir.path)", archive.path], timeout: timeout, lang: lang, taskID: taskID, onOutputChunk: onChunk)
                if res.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                if res.status == 0 { return }
                Self.clearDirectoryContents(stagingDir)
                if ext == "xz" && Self.findXZTool() == nil {
                    try fail(L10n.t("xz 解压失败", "xz extraction failed", lang: lang), res, is7z: true)
                }
            }
            try streamDecompressSingleFile(archive: archive, ext: ext, into: stagingDir, timeout: timeout, lang: lang, taskID: taskID)
            return
        }

        // 5. ZIP：先用 ditto（保留 macOS 中文文件名与资源叉）；失败时用 7zz / zipinfo 精确探测是否加密
        if ext == "zip" {
            if let sevenZip {
                let dittoRes = Shell.run("/usr/bin/ditto", ["-x", "-k", archive.path, stagingDir.path], timeout: timeout, lang: lang, taskID: taskID)
                if dittoRes.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                if dittoRes.status == 0 { return }
                Self.clearDirectoryContents(stagingDir)
                let res7 = Shell.run(sevenZip, ["x", "-bsp1", "-y", "-spd", "-p", "-o\(stagingDir.path)", archive.path], timeout: timeout, lang: lang, taskID: taskID, onOutputChunk: onChunk)
                if res7.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                if res7.status == 0 { return }
                try check7zPasswordFailure(res7)
                try fail(L10n.t("zip 解压失败", "ZIP extraction failed", lang: lang), res7, is7z: true)
            } else {
                let dittoRes = Shell.run("/usr/bin/ditto", ["-x", "-k", archive.path, stagingDir.path], timeout: timeout, lang: lang, taskID: taskID)
                if dittoRes.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                if dittoRes.status == 0 { return }
                let safePath = Self.escapeInfoZipWildcards(archive.path)
                let info = Shell.run("/usr/bin/zipinfo", ["-v", safePath], timeout: 30, lang: lang, taskID: taskID).output.lowercased()
                if Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
                let isEncrypted = info.split(separator: "\n").contains { line in
                    line.contains("file security status:") && line.contains("encrypted") && !line.contains("not encrypted")
                }
                if isEncrypted {
                    let isAES = info.contains("compression method:") && (info.contains("aes") || info.contains("unknown (99)"))
                    if isAES {
                        throw Self.unsupportedEncryptionError(L10n.t(
                            "此 ZIP 使用了 AES 加密，系统自带 unzip 不支持，请安装 7zz 后重试：\nbrew install sevenzip",
                            "This ZIP uses AES encryption, which macOS unzip does not support. Install 7zz and retry:\nbrew install sevenzip",
                            lang: lang
                        ))
                    }
                    throw Self.wrongPasswordError(lang: lang)
                }
                try fail(L10n.t("zip 解压失败", "ZIP extraction failed", lang: lang), dittoRes)
            }
        }

        // 兜底 bsdtar
        let fallback = Shell.run("/usr/bin/bsdtar", ["--no-same-owner", "-xf", archive.path, "-C", stagingDir.path], timeout: timeout, lang: lang, taskID: taskID)
        if fallback.cancelled || Shell.isCancelled(taskID: taskID) { throw Self.cancelledError(lang: lang) }
        if fallback.status != 0 {
            if fallback.output.lowercased().contains("encrypted") && sevenZip == nil {
                throw Self.unsupportedEncryptionError(L10n.t(
                    "解压加密压缩包需要安装 7zz，请在终端执行：\nbrew install sevenzip",
                    "Extracting this encrypted archive requires 7zz. Run in Terminal:\nbrew install sevenzip",
                    lang: lang
                ))
            }
            try fail(L10n.t("不支持的压缩格式或文件已损坏", "Unsupported archive format or corrupted file", lang: lang), fallback)
        }
    }

    // 流式解压 .gz / .bz2 / .xz，stdout 直接落盘
    private func streamDecompressSingleFile(archive: URL, ext: String, into stagingDir: URL, timeout: TimeInterval, lang: AppLanguage, taskID: UUID? = nil) throws {
        let outName = archive.deletingPathExtension().lastPathComponent
        let safeOutName = (outName.isEmpty || outName == "." || outName == "..") ? "extracted" : outName
        let outFile = stagingDir.appendingPathComponent(safeOutName)
        let tool: String
        let args: [String]
        switch ext {
        case "gz":
            tool = "/usr/bin/gunzip"
            args = ["-c", "--", archive.path]
        case "bz2":
            tool = "/usr/bin/bunzip2"
            args = ["-c", "--", archive.path]
        case "xz":
            guard let xzPath = Self.findXZTool() else {
                throw NSError(
                    domain: "Righty",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: L10n.t("解压 .xz 需要安装 7zz 或 xz，请在终端执行：brew install sevenzip", "Extracting .xz requires 7zz or xz. Run in Terminal: brew install sevenzip", lang: lang)]
                )
            }
            tool = xzPath
            args = ["-dc", "--", archive.path]
        default:
            throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: L10n.t("不支持的流压缩格式：\(ext)", "Unsupported stream format: \(ext)", lang: lang)])
        }

        let res = Shell.runToFile(tool, args, outputFile: outFile, timeout: timeout, lang: lang, taskID: taskID)
        if res.cancelled || Shell.isCancelled(taskID: taskID) {
            throw Self.cancelledError(lang: lang)
        }
        if res.timedOut {
            throw NSError(domain: "Righty", code: 124, userInfo: [NSLocalizedDescriptionKey: L10n.t("\(ext) 解压超时（超过 \(Int(timeout)) 秒）", "\(ext) extraction timed out (>\(Int(timeout))s)", lang: lang)])
        }
        if res.status == 0 {
            return
        }
        let errText = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: errText.isEmpty ? L10n.t("\(ext) 解压失败", "\(ext) extraction failed", lang: lang) : errText])
    }

    private func promptArchivePassword(message: String, lang: AppLanguage, taskID: UUID? = nil) -> String? {
        var entered: String?
        DispatchQueue.main.sync {
            var currentMessage = message
            while true {
                guard !Shell.isCancelled(taskID: taskID) else { return }
                let alert = NSAlert()
                self.applyAppearance(to: alert)
                alert.alertStyle = .informational
                alert.messageText = L10n.t("输入解压密码", "Enter Archive Password", lang: lang)
                alert.informativeText = currentMessage
                let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
                field.placeholderString = L10n.t("压缩包密码", "Password", lang: lang)
                alert.accessoryView = field
                alert.addButton(withTitle: L10n.t("解压", "Extract", lang: lang))
                alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
                NSApp.activate(ignoringOtherApps: true)
                alert.window.initialFirstResponder = field
                guard alert.runModal() == .alertFirstButtonReturn else {
                    return
                }
                let value = field.stringValue
                if value.isEmpty {
                    NSSound.beep()
                    currentMessage = L10n.t("密码不能为空，请输入解压密码：", "Password cannot be empty. Enter archive password:", lang: lang)
                    continue
                }
                entered = value
                return
            }
        }
        return entered
    }

    private func groupURLsByParent(_ all: [URL]) -> [(URL, [URL])] {
        var order: [URL] = []
        var map: [URL: [URL]] = [:]
        for url in all {
            let parent = url.deletingLastPathComponent()
            if map[parent] == nil {
                order.append(parent)
                map[parent] = []
            }
            map[parent]?.append(url)
        }
        return order.compactMap { parent in
            guard let list = map[parent], !list.isEmpty else { return nil }
            return (parent, list)
        }
    }
}
