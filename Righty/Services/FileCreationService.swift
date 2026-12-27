import AppKit
import Foundation
import UniformTypeIdentifiers

// MARK: - 新建文件与模板服务

extension AppModel {
    func createFile(in directory: URL, ext: String, templatePath: String?, snapshot: RightyConfig) {
        let lang = snapshot.language
        let fileManager = FileManager.default
        let cleanExt = NewFileType.normalizeExt(ext)
        let suffix = cleanExt.isEmpty ? "" : ".\(cleanExt)"
        let baseName = L10n.t("未命名", "Untitled", lang: lang)
        var name = "\(baseName)\(suffix)"
        var counter = 2
        while ConfigStore.entryExists(atPath: directory.appendingPathComponent(name).path) {
            name = "\(baseName) \(counter)\(suffix)"
            counter += 1
        }
        let destination = directory.appendingPathComponent(name)

        do {
            if let templateURL = resolveTemplateURL(templatePath) {
                if fileManager.fileExists(atPath: templateURL.path) {
                    try fileManager.copyItem(at: templateURL, to: destination)
                    normalizeCreatedFileMetadata(at: destination)
                } else {
                    AppLog.write("新建文件提示: 模板不存在，改为创建空文件 template=\(templateURL.path)")
                    try Data().write(to: destination, options: .withoutOverwriting)
                }
            } else {
                try Data().write(to: destination, options: .withoutOverwriting)
            }
            AppLog.write("新建文件: \(destination.path)")
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已新建 \(destination.lastPathComponent)", "Created \(destination.lastPathComponent)", lang: snapshot.language), snapshot: snapshot)
            if snapshot.autoOpenCreatedFile {
                DispatchQueue.main.async {
                    NSWorkspace.shared.open(destination)
                }
            } else if snapshot.autoRenameCreatedFile {
                selectAndBeginRenameInFinder(destination)
            }
        } catch {
            AppLog.write("新建文件失败: \(destination.path) \(error.localizedDescription)")
            showErrorAlert(
                title: L10n.t("新建文件失败", "Failed to Create File", lang: lang),
                message: "\(destination.lastPathComponent)：\(error.localizedDescription)"
            )
        }
    }

    // 复制模板后重置时间戳并补上写权限
    private func normalizeCreatedFileMetadata(at url: URL) {
        let fm = FileManager.default
        let now = Date()
        var attrs: [FileAttributeKey: Any] = [.modificationDate: now, .creationDate: now]
        if let currentMode = (try? fm.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.uint16Value,
           (currentMode & 0o200) == 0 {
            attrs[.posixPermissions] = NSNumber(value: currentMode | 0o200)
        }
        try? fm.setAttributes(attrs, ofItemAtPath: url.path)
    }

    // 在访达里选中新文件并确认选中项匹配后再按回车进入重命名，避免误改其他文件
    func selectAndBeginRenameInFinder(_ url: URL) {
        let renameScript = """
        on run argv
            set targetPath to item 1 of argv
            tell application "Finder"
                activate
                set targetAlias to (POSIX file targetPath as alias)
                set expectedPath to POSIX path of targetAlias
                select targetAlias
            end tell
            set matched to false
            repeat 6 times
                delay 0.08
                tell application "Finder"
                    try
                        set curSel to selection
                        if (count of curSel) is 1 then
                            set selPath to POSIX path of (item 1 of curSel as alias)
                            if selPath is expectedPath then
                                set matched to true
                            end if
                        end if
                    end try
                end tell
                if matched then exit repeat
            end repeat
            if matched then
                tell application "System Events"
                    tell process "Finder"
                        key code 36
                    end tell
                end tell
                return "renamed"
            end if
            return "selected_only"
        end run
        """
        let res = AppleScriptRunner.run(renameScript, arguments: [url.path])
        if res.status != 0 {
            let selectOnlyScript = """
            on run argv
                set targetPath to item 1 of argv
                tell application "Finder"
                    select (POSIX file targetPath as alias)
                end tell
            end run
            """
            _ = AppleScriptRunner.run(selectOnlyScript, arguments: [url.path])
            AppLog.write("自动开始重命名提示: 需要辅助功能权限或被拦截 out=\(res.output.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }

    // 弹出系统存储面板新建文件
    func createFileViaPanel(in directory: URL, snapshot: RightyConfig) {
        let lang = snapshot.language
        let panel = NSSavePanel()
        applyAppearance(to: panel, mode: snapshot.appearance)
        panel.title = L10n.t("新建文件", "New File", lang: lang)
        panel.prompt = L10n.t("存储", "Save", lang: lang)
        panel.directoryURL = directory
        panel.nameFieldStringValue = L10n.t("未命名", "Untitled", lang: lang)
        panel.canCreateDirectories = true
        panel.allowsOtherFileTypes = true
        panel.delegate = savePanelDelegate
        if #available(macOS 15.0, *) {
            panel.showsContentTypes = true
        }

        var contentTypes: [UTType] = []
        var seen = Set<String>()
        for type in snapshot.newFileTypes where type.enabled {
            let ext = type.normalizedExt
            guard !ext.isEmpty, let ut = UTType(filenameExtension: ext), !seen.contains(ut.identifier) else { continue }
            seen.insert(ut.identifier)
            contentTypes.append(ut)
        }
        panel.allowedContentTypes = contentTypes.isEmpty ? [.plainText] : contentTypes

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else {
            AppLog.writeAsync("窗口新建文件: 取消")
            return
        }

        let ext = url.pathExtension
        let matched = ext.isEmpty ? nil : snapshot.newFileTypes.first {
            $0.normalizedExt.caseInsensitiveCompare(ext) == .orderedSame
        }
        let fileManager = FileManager.default
        let tempURL = url.deletingLastPathComponent()
            .appendingPathComponent(".righty-new-\(UUID().uuidString)")
        do {
            if let templateURL = resolveTemplateURL(matched?.templatePath), fileManager.fileExists(atPath: templateURL.path) {
                try fileManager.copyItem(at: templateURL, to: tempURL)
                normalizeCreatedFileMetadata(at: tempURL)
            } else {
                try Data().write(to: tempURL, options: .atomic)
            }

            if ConfigStore.entryExists(atPath: url.path) {
                _ = try fileManager.replaceItemAt(url, withItemAt: tempURL)
            } else {
                try fileManager.moveItem(at: tempURL, to: url)
            }
            AppLog.writeAsync("新建文件(窗口): \(url.path)")
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已新建 \(url.lastPathComponent)", "Created \(url.lastPathComponent)", lang: snapshot.language), snapshot: snapshot)
            if snapshot.autoOpenCreatedFile {
                NSWorkspace.shared.open(url)
            }
        } catch {
            try? fileManager.removeItem(at: tempURL)
            AppLog.writeAsync("新建文件失败: \(url.path) \(error.localizedDescription)")
            showErrorAlert(
                title: L10n.t("新建文件失败", "Failed to Create File", lang: lang),
                message: "\(url.lastPathComponent)：\(error.localizedDescription)"
            )
        }
    }

    // builtin:xxx 指向 App 包里自带的模板，其他按普通路径处理
    func resolveTemplateURL(_ templatePath: String?) -> URL? {
        guard let raw = templatePath, !raw.isEmpty else { return nil }
        if raw.hasPrefix("builtin:") {
            let name = String(raw.dropFirst("builtin:".count))
            return Bundle.main.resourceURL?.appendingPathComponent(name)
        }
        return URL(fileURLWithPath: MenuModelBuilder.expandTildePath(raw))
    }
}
