import AppKit
import Darwin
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
        let sep = L10n.t("：", ": ", lang: lang)

        do {
            var missingTemplatePath: String?
            var usedBuiltinFallback = false
            if let templateURL = resolveTemplateURL(templatePath) {
                let resolvedTemplate = templateURL.resolvingSymlinksInPath()
                if fileManager.fileExists(atPath: resolvedTemplate.path) {
                    try fileManager.copyItem(at: resolvedTemplate, to: destination)
                    normalizeCreatedFileMetadata(at: destination)
                } else {
                    missingTemplatePath = templateURL.path
                    if let builtinPath = NewFileType.builtinTemplatePath(forExt: cleanExt),
                       let builtinURL = resolveTemplateURL(builtinPath)?.resolvingSymlinksInPath(),
                       fileManager.fileExists(atPath: builtinURL.path) {
                        try fileManager.copyItem(at: builtinURL, to: destination)
                        normalizeCreatedFileMetadata(at: destination)
                        usedBuiltinFallback = true
                        AppLog.write("新建文件提示: 自定义模板不存在，已回退内置模板 template=\(templateURL.path)")
                    } else {
                        AppLog.write("新建文件提示: 模板不存在，改为创建空文件 template=\(templateURL.path)")
                        try Data().write(to: destination, options: .withoutOverwriting)
                    }
                }
            } else {
                try Data().write(to: destination, options: .withoutOverwriting)
            }
            AppLog.write("新建文件: \(destination.path)")
            playCompletionSoundIfEnabled(snapshot: snapshot)

            if let missingTemplatePath {
                if usedBuiltinFallback {
                    showHUD(
                        L10n.t(
                            "自定义模板缺失，已改用内置模板新建 \(destination.lastPathComponent)",
                            "Custom template missing; created \(destination.lastPathComponent) with built-in template",
                            lang: lang
                        ),
                        systemImage: "exclamationmark.triangle.fill",
                        style: .warning,
                        duration: 3.0,
                        snapshot: snapshot
                    )
                } else {
                    showErrorAlert(
                        title: L10n.t("模板文件不存在，已创建空文件", "Template Missing — Created Empty File", lang: lang),
                        message: L10n.t(
                            "已创建空文件「\(destination.lastPathComponent)」，但配置的模板文件不存在：\n\(missingTemplatePath)\n\n请在「小右键 → 新建文件」中重新指定或清除模板。",
                            "Created empty file \"\(destination.lastPathComponent)\", but the configured template was not found:\n\(missingTemplatePath)\n\nUpdate or clear the template in Righty → New File.",
                            lang: lang
                        )
                    )
                }
            } else {
                showHUD(L10n.t("已新建 \(destination.lastPathComponent)", "Created \(destination.lastPathComponent)", lang: lang), snapshot: snapshot)
            }

            if snapshot.autoOpenCreatedFile {
                DispatchQueue.main.async {
                    NSWorkspace.shared.open(destination)
                }
            } else if snapshot.autoRenameCreatedFile {
                selectAndBeginRenameInFinder(destination, snapshot: snapshot)
            } else {
                DispatchQueue.main.async {
                    NSWorkspace.shared.activateFileViewerSelecting([destination])
                }
            }
        } catch {
            AppLog.write("新建文件失败: \(destination.path) \(error.localizedDescription)")
            showErrorAlert(
                title: L10n.t("新建文件失败", "Failed to Create File", lang: lang),
                message: "\(destination.lastPathComponent)\(sep)\(error.localizedDescription)"
            )
        }
    }

    // 复制模板后剥离锁定/隐藏/隔离属性、补上写权限并重置时间戳
    private func normalizeCreatedFileMetadata(at url: URL) {
        let fm = FileManager.default
        let path = url.path

        // 先用 lchflags 清除 UF_IMMUTABLE / UF_HIDDEN（不跟随符号链接，先解锁以便后续权限与 xattr 操作生效）
        var st = stat()
        if lstat(path, &st) == 0 {
            let stripMask = UInt32(UF_IMMUTABLE | UF_HIDDEN)
            if (st.st_flags & stripMask) != 0 {
                _ = Darwin.lchflags(path, st.st_flags & ~stripMask)
            }
        }

        // 先补上拥有者写权限，避免 0444 只读模板调用 removexattr 触发 EACCES
        if let currentMode = (try? fm.attributesOfItem(atPath: path)[.posixPermissions] as? NSNumber)?.uint16Value,
           (currentMode & 0o200) == 0 {
            try? fm.setAttributes([.posixPermissions: NSNumber(value: currentMode | 0o200)], ofItemAtPath: path)
        }

        // 剥离从外部下载模板继承的 Gatekeeper 隔离扩展属性
        _ = removexattr(path, "com.apple.quarantine", XATTR_NOFOLLOW)

        let now = Date()
        try? fm.setAttributes([.modificationDate: now, .creationDate: now], ofItemAtPath: path)
    }

    // 在访达里选中新文件并确认选中项匹配后再按回车进入重命名，避免误改其他文件
    func selectAndBeginRenameInFinder(_ url: URL, snapshot: RightyConfig? = nil) {
        let cfg = snapshot ?? config
        let lang = cfg.language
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
            let trimmedOut = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            let lowerOut = trimmedOut.lowercased()
            DispatchQueue.main.async {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            AppLog.write("自动开始重命名提示: 需要辅助功能或自动化权限 out=\(trimmedOut)")
            if lowerOut.contains("(-1743)") || lowerOut.contains("not authorized to send apple events") {
                let targetApp = lowerOut.contains("system events")
                    ? L10n.t("系统事件", "System Events", lang: lang)
                    : nil
                showAutomationPermissionAlert(appName: targetApp, lang: lang)
            } else if !CloudMenuMonitor.isAccessibilityGranted
                || lowerOut.contains("1002")
                || lowerOut.contains("-1719")
                || lowerOut.contains("not allowed to send keystrokes")
                || lowerOut.contains("assistive") {
                showHUD(
                    L10n.t(
                        "已新建并选中文件；自动重命名需授予「辅助功能」权限",
                        "File selected; auto-rename requires Accessibility permission",
                        lang: lang
                    ),
                    systemImage: "exclamationmark.triangle.fill",
                    style: .warning,
                    duration: 3.0,
                    snapshot: cfg
                )
            }
        }
    }

    // 弹出系统存储面板新建文件
    func createFileViaPanel(in directory: URL, snapshot: RightyConfig) {
        let lang = snapshot.language
        let sep = L10n.t("：", ": ", lang: lang)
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
        // 优先匹配已启用且带模板的类型，避免被排在前面的已禁用内置类型遮蔽自定义模板
        let matched: NewFileType? = {
            guard !ext.isEmpty else { return nil }
            let sameExt = snapshot.newFileTypes.filter {
                $0.normalizedExt.caseInsensitiveCompare(ext) == .orderedSame
            }
            return sameExt.first(where: { $0.enabled && !($0.templatePath ?? "").isEmpty })
                ?? sameExt.first(where: { $0.enabled })
                ?? sameExt.first(where: { !($0.templatePath ?? "").isEmpty })
                ?? sameExt.first
        }()

        let fileManager = FileManager.default
        let tempURL = url.deletingLastPathComponent()
            .appendingPathComponent(".righty-new-\(UUID().uuidString)")
        do {
            var missingTemplatePath: String?
            var usedBuiltinFallback = false
            if let templateURL = resolveTemplateURL(matched?.templatePath) {
                let resolvedTemplate = templateURL.resolvingSymlinksInPath()
                if fileManager.fileExists(atPath: resolvedTemplate.path) {
                    try fileManager.copyItem(at: resolvedTemplate, to: tempURL)
                    normalizeCreatedFileMetadata(at: tempURL)
                } else {
                    missingTemplatePath = templateURL.path
                    if let builtinPath = NewFileType.builtinTemplatePath(forExt: ext),
                       let builtinURL = resolveTemplateURL(builtinPath)?.resolvingSymlinksInPath(),
                       fileManager.fileExists(atPath: builtinURL.path) {
                        try fileManager.copyItem(at: builtinURL, to: tempURL)
                        normalizeCreatedFileMetadata(at: tempURL)
                        usedBuiltinFallback = true
                        AppLog.writeAsync("窗口新建文件提示: 自定义模板不存在，已回退内置模板 template=\(templateURL.path)")
                    } else {
                        AppLog.writeAsync("窗口新建文件提示: 模板不存在，改为创建空文件 template=\(templateURL.path)")
                        try Data().write(to: tempURL, options: .atomic)
                    }
                }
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

            if let missingTemplatePath {
                if usedBuiltinFallback {
                    showHUD(
                        L10n.t(
                            "自定义模板缺失，已改用内置模板新建 \(url.lastPathComponent)",
                            "Custom template missing; created \(url.lastPathComponent) with built-in template",
                            lang: lang
                        ),
                        systemImage: "exclamationmark.triangle.fill",
                        style: .warning,
                        duration: 3.0,
                        snapshot: snapshot
                    )
                } else {
                    showErrorAlert(
                        title: L10n.t("模板文件不存在，已创建空文件", "Template Missing — Created Empty File", lang: lang),
                        message: L10n.t(
                            "已创建空文件「\(url.lastPathComponent)」，但配置的模板文件不存在：\n\(missingTemplatePath)\n\n请在「小右键 → 新建文件」中重新指定或清除模板。",
                            "Created empty file \"\(url.lastPathComponent)\", but the configured template was not found:\n\(missingTemplatePath)\n\nUpdate or clear the template in Righty → New File.",
                            lang: lang
                        )
                    )
                }
            } else {
                showHUD(L10n.t("已新建 \(url.lastPathComponent)", "Created \(url.lastPathComponent)", lang: lang), snapshot: snapshot)
            }

            if snapshot.autoOpenCreatedFile {
                NSWorkspace.shared.open(url)
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        } catch {
            try? fileManager.removeItem(at: tempURL)
            AppLog.writeAsync("新建文件失败: \(url.path) \(error.localizedDescription)")
            showErrorAlert(
                title: L10n.t("新建文件失败", "Failed to Create File", lang: lang),
                message: "\(url.lastPathComponent)\(sep)\(error.localizedDescription)"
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
