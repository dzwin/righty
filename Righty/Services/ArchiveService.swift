import AppKit
import Foundation

extension AppModel {

    // MARK: - 压缩引擎工具查找

    static func find7zTool() -> String? {
        var candidates: [String] = []
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("bin/7zz").path {
            candidates.append(bundled)
        }
        candidates += [
            "/opt/homebrew/bin/7zz",
            "/opt/homebrew/bin/7z",
            "/usr/local/bin/7zz",
            "/usr/local/bin/7z",
            "/opt/homebrew/bin/7za",
            "/usr/local/bin/7za",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func findXZTool() -> String? {
        let candidates = [
            "/opt/homebrew/bin/xz",
            "/usr/local/bin/xz",
            "/usr/bin/xz",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private static let archiveCommandTimeout: TimeInterval = 300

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
        let fm = FileManager.default
        do {
            try fm.removeItem(at: dir)
        } catch {
            // 压缩包内可能包含 0555/0444 只读目录导致首次删除失败，补写权限后二次清理
            _ = Shell.run("/bin/chmod", ["-R", "u+rwx", "--", dir.path], timeout: 15)
            try? fm.removeItem(at: dir)
        }
    }

    // 单个项目打包为 zip：符号链接改用 zip -y 保留链接本身，避免 ditto 解引用或在悬空链接上失败
    private static func compressSingleItemToZip(source: URL, dest: URL, parent: URL) -> ShellResult {
        if MenuModelBuilder.isSymbolicLinkEntry(atPath: source.path) {
            return Shell.run("/usr/bin/zip", ["-r", "-y", "-q", dest.path, "--", source.lastPathComponent], workingDirectory: parent, timeout: archiveCommandTimeout)
        }
        var isDir: ObjCBool = false
        FileManager.default.fileExists(atPath: source.path, isDirectory: &isDir)
        var args = ["-c", "-k", "--sequesterRsrc"]
        if isDir.boolValue { args.append("--keepParent") }
        args += [source.path, dest.path]
        return Shell.run("/usr/bin/ditto", args, timeout: archiveCommandTimeout)
    }

    private static func clearDirectoryContents(_ dir: URL) {
        if let partial = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for item in partial {
                removeDirectoryForcefully(item)
            }
        }
    }

    // MARK: - 压缩入口

    func compressToZip(_ command: PendingCommand, deleteOriginal: Bool, snapshot: RightyConfig) {
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        let fm = FileManager.default
        let groups = groupURLsByParent(all)
        var failures: [String] = []

        for (parent, urls) in groups {
            let dest: URL
            let result: ShellResult
            if urls.count == 1 {
                let source = urls[0]
                dest = uniqueURL(in: parent, name: source.lastPathComponent + ".zip", isDirectory: false)
                result = Self.compressSingleItemToZip(source: source, dest: dest, parent: parent)
            } else {
                dest = uniqueURL(in: parent, name: "归档.zip", isDirectory: false)
                let names = urls.map(\.lastPathComponent)
                // 始终传 -y 保留符号链接，避免解引用损坏 .app/.framework 或在环状链接处死循环
                result = Shell.run("/usr/bin/zip", ["-r", "-y", "-q", dest.path, "--"] + names, workingDirectory: parent, timeout: Self.archiveCommandTimeout)
            }
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("压缩为 zip: \(dest.path) delete=\(deleteOriginal) status=\(result.status) out=\(output)")
            if result.status == 0 {
                if deleteOriginal {
                    for u in urls {
                        if MenuModelBuilder.isProtectedCriticalPath(u) {
                            failures.append("已生成压缩包，但「\(u.lastPathComponent)」属于受保护目录，已保留原目录")
                            continue
                        }
                        do {
                            try fm.removeItem(at: u)
                        } catch {
                            failures.append("已生成压缩包，但删除原文件「\(u.lastPathComponent)」失败：\(error.localizedDescription)")
                        }
                    }
                }
            } else {
                try? fm.removeItem(at: dest)
                failures.append("\(dest.lastPathComponent)：\(output.isEmpty ? "压缩失败" : output)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("压缩为 zip 失败", "ZIP Compression Failed", lang: snapshot.language), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已压缩为 ZIP", "ZIP Archive Created", lang: snapshot.language), systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    func compressToSeparateZips(_ command: PendingCommand, snapshot: RightyConfig) {
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        let fm = FileManager.default
        var failures: [String] = []
        for source in all {
            let parent = source.deletingLastPathComponent()
            let dest = uniqueURL(in: parent, name: source.lastPathComponent + ".zip", isDirectory: false)
            let result = Self.compressSingleItemToZip(source: source, dest: dest, parent: parent)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("压缩到单独 zip: \(dest.path) status=\(result.status)")
            if result.status != 0 {
                try? fm.removeItem(at: dest)
                failures.append("\(source.lastPathComponent)：\(output.isEmpty ? "压缩失败" : output)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("压缩到单独的 zip 失败", "ZIP Compression Failed", lang: snapshot.language), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已生成 \(all.count) 个 ZIP 包", "Created \(all.count) ZIP Archive(s)", lang: snapshot.language), systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    func compressToSeparate7z(_ command: PendingCommand, snapshot: RightyConfig) {
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        guard let tool = Self.find7zTool() else {
            AppLog.write("压缩到单独 7z 失败: 未安装 7zz")
            showErrorAlert(
                title: "未检测到 7-Zip（7zz）",
                message: "压缩为 7z 格式需要 7-Zip 命令行工具，请在终端执行：\nbrew install sevenzip\n安装后即可使用。"
            )
            return
        }
        let fm = FileManager.default
        var failures: [String] = []
        for source in all {
            let parent = source.deletingLastPathComponent()
            let dest = uniqueURL(in: parent, name: source.lastPathComponent + ".7z", isDirectory: false)
            let args = ["a", "-t7z", "-y", "-spd", "-snl", dest.path, "--", source.lastPathComponent]
            let result = Shell.run(tool, args, workingDirectory: parent, timeout: Self.archiveCommandTimeout)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("压缩到单独 7z: \(dest.path) status=\(result.status)")
            if result.status != 0 {
                try? fm.removeItem(at: dest)
                failures.append("\(source.lastPathComponent)：\(output.isEmpty ? "压缩失败" : output)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("压缩到单独的 7z 失败", "7z Compression Failed", lang: snapshot.language), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已生成 \(all.count) 个 7z 包", "Created \(all.count) 7z Archive(s)", lang: snapshot.language), systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    func compressTo7z(_ command: PendingCommand, password: String? = nil, deleteOriginal: Bool = false, snapshot: RightyConfig) {
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        guard let tool = Self.find7zTool() else {
            AppLog.write("压缩为 7z 失败: 未安装 7zz")
            showErrorAlert(
                title: "未检测到 7-Zip（7zz）",
                message: "压缩为 7z 格式需要 7-Zip 命令行工具，请在终端执行：\nbrew install sevenzip\n安装后即可使用。"
            )
            return
        }

        let fm = FileManager.default
        let groups = groupURLsByParent(all)
        var failures: [String] = []

        for (parent, urls) in groups {
            let baseName = urls.count == 1 ? urls[0].lastPathComponent : "归档"
            let dest = uniqueURL(in: parent, name: baseName + ".7z", isDirectory: false)
            var args = ["a", "-t7z", "-y", "-spd", "-snl"]
            if let password, !password.isEmpty {
                args.append("-p\(password)")
                args.append("-mhe=on")
            }
            args.append(dest.path)
            args.append("--")
            args.append(contentsOf: urls.map(\.lastPathComponent))

            let result = Shell.run(tool, args, workingDirectory: parent, timeout: Self.archiveCommandTimeout)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("压缩为 7z: \(dest.path) encrypted=\(password != nil) delete=\(deleteOriginal) status=\(result.status)")
            if result.status == 0 {
                if deleteOriginal {
                    for u in urls {
                        if MenuModelBuilder.isProtectedCriticalPath(u) {
                            failures.append("已生成 7z，但「\(u.lastPathComponent)」属于受保护目录，已保留原目录")
                            continue
                        }
                        do {
                            try fm.removeItem(at: u)
                        } catch {
                            failures.append("已生成 7z，但删除原文件「\(u.lastPathComponent)」失败：\(error.localizedDescription)")
                        }
                    }
                }
            } else {
                try? fm.removeItem(at: dest)
                failures.append("\(dest.lastPathComponent)：\(output.isEmpty ? "7z 压缩失败" : output)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("压缩为 7z 失败", "7z Compression Failed", lang: snapshot.language), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已压缩为 7z", "7z Archive Created", lang: snapshot.language), systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    func compressToTarGz(_ command: PendingCommand, snapshot: RightyConfig) {
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        let fm = FileManager.default
        let groups = groupURLsByParent(all)
        var failures: [String] = []

        for (parent, urls) in groups {
            let baseName = urls.count == 1 ? urls[0].lastPathComponent : "归档"
            let dest = uniqueURL(in: parent, name: baseName + ".tar.gz", isDirectory: false)
            // bsdtar 会把以 @ 开头的操作数当成归档合并指令（即使在 -- 之后），前缀 ./ 可安全按普通文件打包
            let names = urls.map { url -> String in
                let name = url.lastPathComponent
                return name.hasPrefix("@") ? "./\(name)" : name
            }
            let args = ["-czf", dest.path, "-C", parent.path, "--"] + names
            let result = Shell.run("/usr/bin/bsdtar", args, timeout: Self.archiveCommandTimeout)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("压缩为 tar.gz: \(dest.path) status=\(result.status)")
            if result.status != 0 {
                try? fm.removeItem(at: dest)
                failures.append("\(dest.lastPathComponent)：\(output.isEmpty ? "tar.gz 压缩失败" : output)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("压缩为 tar.gz 失败", "tar.gz Compression Failed", lang: snapshot.language), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已压缩为 tar.gz", "tar.gz Archive Created", lang: snapshot.language), systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    func compressEncrypted(_ command: PendingCommand, snapshot: RightyConfig) {
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        let has7z = Self.find7zTool() != nil

        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = "加密压缩"
            alert.informativeText = "设置压缩格式与密码（已选 \(all.count) 项）："

            let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 122))

            let formatLabel = NSTextField(labelWithString: "格式：")
            formatLabel.frame = NSRect(x: 0, y: 94, width: 52, height: 22)
            let formatPopup = NSPopUpButton(frame: NSRect(x: 56, y: 90, width: 264, height: 26), pullsDown: false)
            formatPopup.addItems(withTitles: has7z ? ["ZIP（系统原生兼容）", "7z（高压缩率 + 文件名加密）"] : ["ZIP（系统原生兼容）"])

            let passLabel = NSTextField(labelWithString: "密码：")
            passLabel.frame = NSRect(x: 0, y: 60, width: 52, height: 22)
            let passField = NSSecureTextField(frame: NSRect(x: 56, y: 58, width: 264, height: 24))
            passField.placeholderString = "输入加密密码"

            let confirmLabel = NSTextField(labelWithString: "确认：")
            confirmLabel.frame = NSRect(x: 0, y: 28, width: 52, height: 22)
            let confirmField = NSSecureTextField(frame: NSRect(x: 56, y: 26, width: 264, height: 24))
            confirmField.placeholderString = "再次输入密码"

            let deleteCheck = NSButton(checkboxWithTitle: "压缩成功后删除原文件", target: nil, action: nil)
            deleteCheck.frame = NSRect(x: 56, y: 0, width: 264, height: 20)

            accessory.addSubview(formatLabel)
            accessory.addSubview(formatPopup)
            accessory.addSubview(passLabel)
            accessory.addSubview(passField)
            accessory.addSubview(confirmLabel)
            accessory.addSubview(confirmField)
            accessory.addSubview(deleteCheck)
            alert.accessoryView = accessory

            alert.addButton(withTitle: "开始加密压缩")
            alert.addButton(withTitle: "取消")
            NSApp.activate(ignoringOtherApps: true)
            alert.window.initialFirstResponder = passField

            guard alert.runModal() == .alertFirstButtonReturn else { return }
            let password = passField.stringValue
            let confirm = confirmField.stringValue
            guard !password.isEmpty else {
                self.showErrorAlert(title: "密码不能为空", message: "请输入加密密码后再试。")
                return
            }
            guard password == confirm else {
                self.showErrorAlert(title: "两次密码不一致", message: "请确认两次输入的密码相同。")
                return
            }

            let use7z = formatPopup.indexOfSelectedItem == 1 && has7z
            let deleteOriginal = deleteCheck.state == .on

            self.heavyCommandQueue.addOperation {
                let label = L10n.t("正在加密压缩…", "Creating encrypted archive…", lang: snapshot.language)
                let token = self.beginBackgroundTask(label)
                self.showHUD(label, systemImage: "lock.doc.fill", style: .progress, duration: 2.0, snapshot: snapshot)
                defer { self.endBackgroundTask(token) }
                if use7z {
                    self.compressTo7z(command, password: password, deleteOriginal: deleteOriginal, snapshot: snapshot)
                } else {
                    self.compressEncryptedZip(all: all, password: password, deleteOriginal: deleteOriginal, snapshot: snapshot)
                }
            }
        }
    }

    private func compressEncryptedZip(all: [URL], password: String, deleteOriginal: Bool, snapshot: RightyConfig) {
        let fm = FileManager.default
        let groups = groupURLsByParent(all)
        var failures: [String] = []
        for (parent, urls) in groups {
            let baseName = urls.count == 1 ? urls[0].lastPathComponent : "归档"
            let dest = uniqueURL(in: parent, name: baseName + ".zip", isDirectory: false)
            let names = urls.map(\.lastPathComponent)
            let result = Shell.run("/usr/bin/zip", ["-r", "-y", "-q", "-P", password, dest.path, "--"] + names, workingDirectory: parent, timeout: Self.archiveCommandTimeout)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("加密压缩 zip: \(dest.path) delete=\(deleteOriginal) status=\(result.status)")
            if result.status == 0 {
                if deleteOriginal {
                    for u in urls {
                        if MenuModelBuilder.isProtectedCriticalPath(u) {
                            failures.append("已生成加密 zip，但「\(u.lastPathComponent)」属于受保护目录，已保留原目录")
                            continue
                        }
                        do {
                            try fm.removeItem(at: u)
                        } catch {
                            failures.append("已生成加密 zip，但删除原文件「\(u.lastPathComponent)」失败：\(error.localizedDescription)")
                        }
                    }
                }
            } else {
                try? fm.removeItem(at: dest)
                failures.append("\(dest.lastPathComponent)：\(output.isEmpty ? "加密压缩失败" : output)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("加密压缩失败", "Encrypted Compression Failed", lang: snapshot.language), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已生成加密 ZIP", "Encrypted ZIP Created", lang: snapshot.language), systemImage: "lock.doc.fill", snapshot: snapshot)
        }
    }

    // MARK: - 解压

    func decompressArchives(_ command: PendingCommand, forceSubfolder: Bool, deleteOriginal: Bool, snapshot: RightyConfig) {
        let archives = selectedURLs(command).filter { ToolboxCatalog.isArchiveURL($0) }
        guard !archives.isEmpty else {
            AppLog.write("解压: 没有选中的压缩包")
            return
        }
        let fm = FileManager.default
        var failures: [String] = []

        for archive in archives {
            // 始终解压到压缩包自身所在目录（避免访达列表展开子目录或搜索结果视图里解错目录）
            let destination = archive.deletingLastPathComponent()
            do {
                let extracted = try extractAnyArchiveSafely(archive, into: destination, forceSubfolder: forceSubfolder)
                AppLog.write("解压: \(archive.path) -> \(extracted.path)")
                if deleteOriginal {
                    do {
                        try fm.removeItem(at: archive)
                    } catch {
                        failures.append("已解压「\(archive.lastPathComponent)」，但删除原压缩包失败：\(error.localizedDescription)")
                    }
                }
            } catch {
                if (error as NSError).code == 999 {
                    AppLog.write("解压: 用户取消密码输入 \(archive.lastPathComponent)")
                    continue
                }
                AppLog.write("解压失败: \(archive.path) \(error.localizedDescription)")
                failures.append("\(archive.lastPathComponent)：\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("解压失败", "Extraction Failed", lang: snapshot.language), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("解压完成（\(archives.count) 项）", "Extracted \(archives.count) archive(s)", lang: snapshot.language), systemImage: "archivebox.fill", snapshot: snapshot)
        }
    }

    private static let archiveWrongPasswordCode = 401

    private func isPasswordError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.code == Self.archiveWrongPasswordCode {
            return true
        }
        let msg = error.localizedDescription.lowercased()
        return msg.contains("password")
            || msg.contains("encrypted")
            || msg.contains("incorrect password")
            || msg.contains("wrong password")
            || msg.contains("密码错误")
    }

    private func extractAnyArchiveSafely(_ archive: URL, into destination: URL, forceSubfolder: Bool) throws -> URL {
        let fm = FileManager.default
        let stagingDir = destination.appendingPathComponent(".righty-extract-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: false)
        defer { Self.removeDirectoryForcefully(stagingDir) }

        do {
            try runExtractEngine(archive: archive, into: stagingDir, password: nil)
        } catch {
            if isPasswordError(error) {
                var lastError: Error = error
                var succeeded = false
                for attempt in 1...3 {
                    let promptHint = attempt == 1
                        ? "「\(archive.lastPathComponent)」已加密，请输入密码继续解压："
                        : "密码错误，请重新输入「\(archive.lastPathComponent)」的解压密码（第 \(attempt)/3 次）："
                    guard let password = promptArchivePassword(message: promptHint) else {
                        throw NSError(domain: "Righty", code: 999, userInfo: [NSLocalizedDescriptionKey: "已取消"])
                    }
                    Self.clearDirectoryContents(stagingDir)
                    do {
                        try runExtractEngine(archive: archive, into: stagingDir, password: password)
                        succeeded = true
                        break
                    } catch {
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
        try ArchiveSecurity.validateExtractedDirectory(stagingDir)

        let allEntries = try fm.contentsOfDirectory(at: stagingDir, includingPropertiesForKeys: nil)
        let realEntries = allEntries.filter { entry in
            let name = entry.lastPathComponent
            return name != "__MACOSX" && name != ".DS_Store"
        }
        guard !realEntries.isEmpty else {
            throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: "压缩包内没有可解压的文件"])
        }

        if !forceSubfolder && realEntries.count == 1 {
            let single = realEntries[0]
            let directTarget = destination.appendingPathComponent(single.lastPathComponent)
            if !ConfigStore.entryExists(atPath: directTarget.path) {
                try fm.moveItem(at: single, to: directTarget)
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
            try fm.moveItem(at: single, to: uniqueTarget)
            return uniqueTarget
        }

        let folderName = ToolboxCatalog.archiveBaseName(for: archive)
        let targetFolder = uniqueURL(in: destination, name: folderName, isDirectory: true)
        try fm.createDirectory(at: targetFolder, withIntermediateDirectories: false)
        do {
            for entry in realEntries {
                try fm.moveItem(at: entry, to: targetFolder.appendingPathComponent(entry.lastPathComponent))
            }
            return targetFolder
        } catch {
            Self.removeDirectoryForcefully(targetFolder)
            throw error
        }
    }

    private func runExtractEngine(archive: URL, into stagingDir: URL, password: String?) throws {
        let lowerName = archive.lastPathComponent.lowercased()
        let ext = archive.pathExtension.lowercased()
        let sevenZip = Self.find7zTool()
        let timeout = Self.archiveCommandTimeout

        func fail(_ fallback: String, _ result: ShellResult) throws {
            let out = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: out.isEmpty ? fallback : out])
        }

        // 1. 明确有密码时：优先 7zz，其次 unzip（zip）
        if let password {
            if let sevenZip {
                let res = Shell.run(sevenZip, ["x", "-y", "-spd", "-p\(password)", "-o\(stagingDir.path)", archive.path], timeout: timeout)
                if res.status == 0 { return }
                try fail("密码错误或解压失败", res)
            }
            if ext == "zip" {
                let safePath = Self.escapeInfoZipWildcards(archive.path)
                let res = Shell.run("/usr/bin/unzip", ["-P", password, "-o", "-q", safePath, "-d", stagingDir.path], timeout: timeout)
                if res.status == 0 { return }
                // Info-ZIP 静默模式（-q）下密码错误返回退出码 82 且无文本输出
                if res.status == 82 {
                    throw NSError(domain: "Righty", code: Self.archiveWrongPasswordCode, userInfo: [NSLocalizedDescriptionKey: "密码错误"])
                }
                try fail("密码错误或 zip 解压失败", res)
            }
            throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: "解压加密 \(ext) 需要 7zz，请执行 brew install sevenzip"])
        }

        // 2. 复合 tar 包 (.tar.gz / .tar.bz2 / .tar.xz / .tgz / .tbz2 / .txz / .tar / .cpio / .xar / .iso)
        let isTarLike = ToolboxCatalog.compoundArchiveSuffixes.contains(where: { lowerName.hasSuffix($0) })
            || ["tar", "tgz", "tbz", "tbz2", "txz", "cpio", "xar", "iso"].contains(ext)
        if isTarLike {
            let res = Shell.run("/usr/bin/bsdtar", ["--no-same-owner", "-xf", archive.path, "-C", stagingDir.path], timeout: timeout)
            if res.status == 0 { return }
            if let sevenZip {
                Self.clearDirectoryContents(stagingDir)
                let res7 = Shell.run(sevenZip, ["x", "-y", "-spd", "-p", "-o\(stagingDir.path)", archive.path], timeout: timeout)
                if res7.status == 0 { return }
            }
            try fail("bsdtar 解压失败", res)
        }

        // 3. 7z / rar：优先 7zz（传入 -p 避免加密包挂起等待终端输入），无 7zz 时 7z 可回退 bsdtar
        if ext == "7z" || ext == "rar" {
            if let sevenZip {
                let res = Shell.run(sevenZip, ["x", "-y", "-spd", "-p", "-o\(stagingDir.path)", archive.path], timeout: timeout)
                if res.status == 0 { return }
                try fail("\(ext) 解压失败", res)
            }
            if ext == "7z" {
                let res = Shell.run("/usr/bin/bsdtar", ["--no-same-owner", "-xf", archive.path, "-C", stagingDir.path], timeout: timeout)
                if res.status == 0 { return }
                try fail("7z 解压失败（如需加密/高级 7z 支持请执行 brew install sevenzip）", res)
            }
            throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: "解压 .rar 需要安装 7zz，请在终端执行：brew install sevenzip"])
        }

        // 4. 单文件流压缩 (.gz / .bz2 / .xz)：直接写目标 FileHandle，避免整文件读入内存
        if ext == "gz" || ext == "bz2" || ext == "xz" {
            if let sevenZip {
                let res = Shell.run(sevenZip, ["x", "-y", "-spd", "-p", "-o\(stagingDir.path)", archive.path], timeout: timeout)
                if res.status == 0 { return }
                Self.clearDirectoryContents(stagingDir)
                if ext == "xz" && Self.findXZTool() == nil {
                    try fail("xz 解压失败", res)
                }
            }
            try streamDecompressSingleFile(archive: archive, ext: ext, into: stagingDir, timeout: timeout)
            return
        }

        // 5. ZIP：先用 ditto（保留 macOS 中文文件名与资源叉）；失败时用 7zz / zipinfo 精确探测是否加密
        if ext == "zip" {
            if let sevenZip {
                let dittoRes = Shell.run("/usr/bin/ditto", ["-x", "-k", archive.path, stagingDir.path], timeout: timeout)
                if dittoRes.status == 0 { return }
                Self.clearDirectoryContents(stagingDir)
                let res7 = Shell.run(sevenZip, ["x", "-y", "-spd", "-p", "-o\(stagingDir.path)", archive.path], timeout: timeout)
                if res7.status == 0 { return }
                try fail("zip 解压失败", res7)
            } else {
                let dittoRes = Shell.run("/usr/bin/ditto", ["-x", "-k", archive.path, stagingDir.path], timeout: timeout)
                if dittoRes.status == 0 { return }
                let safePath = Self.escapeInfoZipWildcards(archive.path)
                let info = Shell.run("/usr/bin/zipinfo", ["-v", safePath], timeout: 30).output.lowercased()
                let isEncrypted = info.split(separator: "\n").contains { line in
                    line.contains("file security status:") && line.contains("encrypted") && !line.contains("not encrypted")
                }
                if isEncrypted {
                    throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: "encrypted zip archive requires password"])
                }
                try fail("zip 解压失败", dittoRes)
            }
        }

        // 兜底 bsdtar
        let fallback = Shell.run("/usr/bin/bsdtar", ["--no-same-owner", "-xf", archive.path, "-C", stagingDir.path], timeout: timeout)
        if fallback.status != 0 {
            try fail("不支持的压缩格式或文件已损坏", fallback)
        }
    }

    // 流式解压 .gz / .bz2 / .xz，stdout 直接落盘
    private func streamDecompressSingleFile(archive: URL, ext: String, into stagingDir: URL, timeout: TimeInterval) throws {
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
                    userInfo: [NSLocalizedDescriptionKey: "解压 .xz 需要安装 7zz 或 xz，请在终端执行：brew install sevenzip"]
                )
            }
            tool = xzPath
            args = ["-dc", "--", archive.path]
        default:
            throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: "不支持的流压缩格式：\(ext)"])
        }

        let res = Shell.runToFile(tool, args, outputFile: outFile, timeout: timeout)
        if res.timedOut {
            throw NSError(domain: "Righty", code: 124, userInfo: [NSLocalizedDescriptionKey: "\(ext) 解压超时（超过 \(Int(timeout)) 秒）"])
        }
        if res.status == 0 {
            return
        }
        let errText = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        throw NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: errText.isEmpty ? "\(ext) 解压失败" : errText])
    }

    private func promptArchivePassword(message: String) -> String? {
        var entered: String?
        DispatchQueue.main.sync {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = "输入解压密码"
            alert.informativeText = message
            let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
            field.placeholderString = "压缩包密码"
            alert.accessoryView = field
            alert.addButton(withTitle: "解压")
            alert.addButton(withTitle: "取消")
            NSApp.activate(ignoringOtherApps: true)
            alert.window.initialFirstResponder = field
            if alert.runModal() == .alertFirstButtonReturn {
                entered = field.stringValue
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
