import AppKit
import CoreGraphics
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 乱码文件名预览与实时切换编码控制器
private final class GarbledPreviewAccessoryController: NSObject {
    let urls: [URL]
    let lang: AppLanguage
    let containerView: NSView
    let encodingPopup: NSPopUpButton
    let previewTextView: NSTextView
    weak var confirmButton: NSButton?
    private(set) var selectedEncoding: GarbledTargetEncoding = .auto
    private(set) var currentProposals: [GarbledRenameProposal]

    init(urls: [URL], initialProposals: [GarbledRenameProposal], lang: AppLanguage) {
        self.urls = urls
        self.lang = lang
        self.currentProposals = initialProposals

        let width: CGFloat = 440
        let height: CGFloat = 210
        let view = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))

        let encLabel = NSTextField(labelWithString: L10n.t("目标编码：", "Encoding:", lang: lang))
        encLabel.frame = NSRect(x: 0, y: height - 26, width: 76, height: 22)

        let popup = NSPopUpButton(frame: NSRect(x: 78, y: height - 29, width: width - 78, height: 26), pullsDown: false)
        for enc in GarbledTargetEncoding.allCases {
            popup.addItem(withTitle: enc.displayTitle(lang: lang))
        }
        popup.selectItem(at: 0)

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: width, height: height - 38))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.drawsBackground = true

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: width - 16, height: height - 42))
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        textView.textContainerInset = NSSize(width: 6, height: 6)
        textView.autoresizingMask = [.width]
        scroll.documentView = textView

        view.addSubview(encLabel)
        view.addSubview(popup)
        view.addSubview(scroll)

        self.containerView = view
        self.encodingPopup = popup
        self.previewTextView = textView
        super.init()

        popup.target = self
        popup.action = #selector(encodingChanged(_:))
        refreshPreview()
    }

    @objc private func encodingChanged(_ sender: NSPopUpButton) {
        let idx = sender.indexOfSelectedItem
        let all = GarbledTargetEncoding.allCases
        selectedEncoding = (idx >= 0 && idx < all.count) ? all[idx] : .auto
        currentProposals = GarbledNameFixer.propose(for: urls, preferredEncoding: selectedEncoding)
        refreshPreview()
    }

    func refreshPreview() {
        if currentProposals.isEmpty {
            previewTextView.string = L10n.t(
                "当前编码下未检测到可修复的文件名，可尝试切换其他编码。",
                "No fixable filenames detected under this encoding. Try another encoding.",
                lang: lang
            )
            confirmButton?.isEnabled = false
            return
        }
        var lines = currentProposals.prefix(20).map { item in
            let suffix = L10n.t("（\(item.detectedEncoding)）", " (\(item.detectedEncoding))", lang: lang)
            return "\(item.originalName)  →  \(item.proposedName)\(suffix)"
        }
        if currentProposals.count > 20 {
            lines.append(L10n.t("…另有 \(currentProposals.count - 20) 项", "…and \(currentProposals.count - 20) more", lang: lang))
        }
        previewTextView.string = lines.joined(separator: "\n")
        confirmButton?.isEnabled = true
    }
}

// 文件操作与系统交互

extension AppModel {

    // 用 stat (st_dev + st_ino) 判断是否为同一目录，兼容大小写敏感与不敏感卷
    private static func isSameDirectory(_ a: URL, _ b: URL) -> Bool {
        var stA = stat()
        var stB = stat()
        if stat(a.path, &stA) == 0 && stat(b.path, &stB) == 0 {
            return stA.st_dev == stB.st_dev && stA.st_ino == stB.st_ino
        }
        return MenuModelBuilder.normalizedPath(a.path) == MenuModelBuilder.normalizedPath(b.path)
    }

    private static func isSameVolume(source: URL, destination: URL) -> Bool {
        var stSrc = stat()
        var stDst = stat()
        let srcParent = source.deletingLastPathComponent().path
        return stat(srcParent, &stSrc) == 0
            && stat(destination.path, &stDst) == 0
            && stSrc.st_dev == stDst.st_dev
    }

    private static func localizedErrorSeparator(lang: AppLanguage) -> String {
        L10n.t("：", ": ", lang: lang)
    }

    // 配置破坏性确认弹窗：禁止将回车 (\r) 绑定到危险按钮，并将 Esc (\u{1b}) 显式绑定到取消按钮（中英文均可用 Esc 取消）
    private static func configureDestructiveAlertButtons(
        alert: NSAlert,
        destructiveTitle: String,
        cancelTitle: String
    ) {
        let destructiveBtn = alert.addButton(withTitle: destructiveTitle)
        let cancelBtn = alert.addButton(withTitle: cancelTitle)
        destructiveBtn.hasDestructiveAction = true
        destructiveBtn.keyEquivalent = ""
        cancelBtn.keyEquivalent = "\u{1b}"
    }

    // 检测目录子树中是否包含已锁定（UF_IMMUTABLE）的子项，扫描设上限避免深目录卡顿
    private static func containsLockedEntry(under url: URL, limit: Int = 2000) -> Bool {
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: nil,
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return false
        }
        var visited = 0
        for case let child as URL in enumerator {
            visited += 1
            if MenuModelBuilder.isLockedEntry(atPath: child.path) {
                return true
            }
            if visited >= limit {
                break
            }
        }
        return false
    }

    // MARK: - 文件信息

    func showFileInfo(_ command: PendingCommand, snapshot: RightyConfig) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else {
            AppLog.write("文件信息: 没有选中项")
            return
        }
        AppLog.write("文件信息: \(AppLog.summarize(paths: urls.map(\.path)))")
        FileInfoWindowPresenter.shared.show(
            urls: urls,
            appearance: snapshot.appearance,
            language: snapshot.language
        ) { [weak self] toast in
            self?.showHUD(toast, snapshot: snapshot)
        }
    }

    // MARK: - 快捷方式 / 隔空投送 / 拷贝名称与路径 / 常用目录

    func makeDesktopShortcuts(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let sep = Self.localizedErrorSeparator(lang: lang)
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        let desktop = URL(fileURLWithPath: ConfigStore.realHomeDirectory).appendingPathComponent("Desktop", isDirectory: true)
        let fm = FileManager.default
        var failures: [String] = []
        var createdCount = 0
        var skippedOnDesktopCount = 0

        for source in urls {
            if Self.isSameDirectory(source.deletingLastPathComponent(), desktop) {
                skippedOnDesktopCount += 1
                continue
            }
            let isSymlink = MenuModelBuilder.isSymbolicLinkEntry(atPath: source.path)
            let rv = isSymlink ? nil : (try? source.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]))
            let isDir = !isSymlink && rv?.isDirectory == true
            let isPkg = !isSymlink && rv?.isPackage == true
            let rawName = source.lastPathComponent
            let linkName = (rawName.isEmpty || rawName == "/") ? L10n.t("根目录", "Root", lang: lang) : rawName
            let dest = uniqueURL(
                in: desktop,
                name: linkName,
                isDirectory: isDir,
                preservePackageExtension: isPkg
            )
            do {
                // 优先创建 macOS 原生替身（Finder Alias），支持源文件移动/改名及 iCloud 桌面；失败时回退符号链接
                do {
                    let bookmark = try source.bookmarkData(
                        options: [.suitableForBookmarkFile],
                        includingResourceValuesForKeys: nil,
                        relativeTo: nil
                    )
                    try URL.writeBookmarkData(bookmark, to: dest)
                    AppLog.write("发送快捷方式到桌面(Alias): \(dest.path) -> \(source.path)")
                } catch {
                    try fm.createSymbolicLink(at: dest, withDestinationURL: source)
                    AppLog.write("发送快捷方式到桌面(Symlink): \(dest.path) -> \(source.path)")
                }
                createdCount += 1
            } catch {
                AppLog.write("发送快捷方式失败: \(source.path) \(error.localizedDescription)")
                failures.append("\(source.lastPathComponent)\(sep)\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("发送快捷方式到桌面失败", "Failed to Create Shortcut", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else if createdCount == 0 && skippedOnDesktopCount > 0 {
            showHUD(
                L10n.t("选中项已在桌面", "Selected item(s) already on Desktop", lang: lang),
                systemImage: "desktopcomputer",
                style: .warning,
                snapshot: snapshot
            )
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            let msg = skippedOnDesktopCount > 0
                ? L10n.t("已发送 \(createdCount) 项快捷方式到桌面（跳过 \(skippedOnDesktopCount) 项桌面文件）", "Created \(createdCount) shortcut(s) on Desktop (skipped \(skippedOnDesktopCount) already there)", lang: lang)
                : L10n.t("已发送快捷方式到桌面", "Shortcut Created on Desktop", lang: lang)
            showHUD(msg, systemImage: "arrow.up.forward.app.fill", snapshot: snapshot)
        }
    }

    func shareViaAirDrop(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        DispatchQueue.main.async {
            guard let service = NSSharingService(named: .sendViaAirDrop),
                  service.canPerform(withItems: urls) else {
                AppLog.writeAsync("隔空投送: 服务不可用或当前选中项不支持")
                self.showErrorAlert(
                    title: L10n.t("隔空投送不可用", "AirDrop Unavailable", lang: lang),
                    message: L10n.t("当前系统未启用隔空投送服务或不支持发送所选项目，请检查蓝牙与 Wi-Fi 状态。", "AirDrop is unavailable or cannot share the selected items. Check Bluetooth and Wi-Fi settings.", lang: lang)
                )
                return
            }
            AppLog.writeAsync("隔空投送: \(AppLog.summarize(paths: urls.map(\.path)))")
            NSApp.activate(ignoringOtherApps: true)
            service.perform(withItems: urls)
        }
    }

    func copyFileNames(_ command: PendingCommand, snapshot: RightyConfig) {
        let names = selectedURLs(command).map(\.lastPathComponent)
        guard !names.isEmpty else { return }
        writePasteboardString(names.joined(separator: "\n"))
        playCompletionSoundIfEnabled(snapshot: snapshot)
        let msg = names.count == 1
            ? L10n.t("已拷贝名称", "Name Copied", lang: snapshot.language)
            : L10n.t("已拷贝 \(names.count) 项名称", "Copied \(names.count) Names", lang: snapshot.language)
        showHUD(msg, systemImage: "doc.on.doc.fill", snapshot: snapshot)
        AppLog.write("拷贝名称: \(AppLog.summarize(paths: names))")
    }

    func copyPath(_ command: PendingCommand, snapshot: RightyConfig) {
        var paths = (command.isContainer == true) ? [] : (command.selectedPaths ?? []).filter { !$0.isEmpty }
        if paths.isEmpty, let directory = resolveWorkDirectory(command) {
            paths = [directory.path]
        }
        guard !paths.isEmpty else {
            AppLog.write("拷贝路径失败: 无目标")
            showAutomationPermissionAlert(appName: nil, lang: snapshot.language)
            return
        }
        if snapshot.copyRealPath {
            paths = paths.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
        }
        writePasteboardString(paths.joined(separator: "\n"))
        playCompletionSoundIfEnabled(snapshot: snapshot)
        let msg = paths.count == 1
            ? L10n.t("已拷贝路径", "Path Copied", lang: snapshot.language)
            : L10n.t("已拷贝 \(paths.count) 项路径", "Copied \(paths.count) Paths", lang: snapshot.language)
        showHUD(msg, systemImage: "link", snapshot: snapshot)
        AppLog.write("拷贝路径(real=\(snapshot.copyRealPath)): \(AppLog.summarize(paths: paths))")
    }

    func addCommonDirectory(_ command: PendingCommand, snapshot: RightyConfig) {
        let selectedFolders = selectedURLs(command).compactMap { MenuModelBuilder.resolvedFolderURL(for: $0) }
        let targets: [URL]
        if !selectedFolders.isEmpty {
            targets = selectedFolders
        } else if let directory = resolveWorkDirectory(command) {
            targets = [directory]
        } else {
            AppLog.write("添加到常用目录失败: 无法确定目录")
            showAutomationPermissionAlert(appName: nil, lang: snapshot.language)
            return
        }
        DispatchQueue.main.async {
            var existingKeys = Set(self.config.commonDirs.map { MenuModelBuilder.normalizedPath($0.path).lowercased() })
            var added: [CommonDir] = []
            for directory in targets {
                let path = directory.path
                let key = MenuModelBuilder.normalizedPath(path).lowercased()
                guard !key.isEmpty, existingKeys.insert(key).inserted else { continue }
                let name = directory.lastPathComponent
                added.append(CommonDir(name: name.isEmpty ? path : name, path: path))
            }
            guard !added.isEmpty else {
                AppLog.writeAsync("添加到常用目录: 已存在 \(AppLog.summarize(paths: targets.map(\.path)))")
                self.beep()
                self.showHUD(L10n.t("已在常用目录中", "Already in Favorites", lang: snapshot.language), systemImage: "star.fill", style: .warning, snapshot: snapshot)
                return
            }
            self.config.commonDirs.append(contentsOf: added)
            self.playCompletionSoundIfEnabled(snapshot: snapshot)
            let msg = added.count == 1
                ? L10n.t("已添加到常用目录", "Added to Favorites", lang: snapshot.language)
                : L10n.t("已添加 \(added.count) 个常用目录", "Added \(added.count) Favorites", lang: snapshot.language)
            self.showHUD(msg, systemImage: "star.fill", snapshot: snapshot)
            AppLog.writeAsync("添加到常用目录: \(AppLog.summarize(paths: added.map(\.path)))")
        }
    }

    // MARK: - 文件夹整理

    func createFoldersByFileName(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let sep = Self.localizedErrorSeparator(lang: lang)
        let fm = FileManager.default
        var failures: [String] = []
        var createdCount = 0
        for url in selectedURLs(command) {
            if ToolboxCatalog.isDirectoryURL(url) || MenuModelBuilder.isFolderLikeEntry(url) { continue }
            let parent = url.deletingLastPathComponent()
            let name = MenuModelBuilder.folderNameFromFileName(url.lastPathComponent, lang: lang)
            // 无后缀文件（如 Makefile）同名目录会先与文件自身冲突，先建临时目录移入后再精确改名
            let exactFolder = parent.appendingPathComponent(name)
            let collidesWithSelf = exactFolder.standardizedFileURL.path == url.standardizedFileURL.path
            let workFolder = collidesWithSelf
                ? parent.appendingPathComponent(".righty-mkdir-\(UUID().uuidString)", isDirectory: true)
                : uniqueURL(in: parent, name: name, isDirectory: true)
            var createdFolder = false
            var movedIntoFolder = false
            let movedDestination = workFolder.appendingPathComponent(url.lastPathComponent)
            do {
                try fm.createDirectory(at: workFolder, withIntermediateDirectories: false)
                createdFolder = true
                try fm.moveItem(at: url, to: movedDestination)
                movedIntoFolder = true
                if collidesWithSelf {
                    try fm.moveItem(at: workFolder, to: exactFolder)
                }
                createdCount += 1
                AppLog.write("根据文件名新建文件夹: \(collidesWithSelf ? exactFolder.path : workFolder.path)")
            } catch {
                // 文件已移入临时目录后改名失败时，优先把文件移回原处，绝不递归删除含用户文件的目录
                if movedIntoFolder && ConfigStore.entryExists(atPath: movedDestination.path) {
                    try? fm.moveItem(at: movedDestination, to: url)
                }
                if createdFolder {
                    _ = Darwin.rmdir(workFolder.path)
                }
                AppLog.write("根据文件名新建文件夹失败: \(url.path) \(error.localizedDescription)")
                failures.append("\(url.lastPathComponent)\(sep)\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("根据文件名新建文件夹失败", "Failed to Create Folder", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else if createdCount > 0 {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已整理 \(createdCount) 个文件夹", "Created \(createdCount) Folder(s)", lang: lang), systemImage: "folder.fill.badge.plus", snapshot: snapshot)
        }
    }

    func dissolveFolders(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let folders = selectedURLs(command).filter { MenuModelBuilder.isPlainFolderEntry($0) }
        guard !folders.isEmpty else {
            AppLog.write("解散文件夹: 没有选中普通文件夹")
            return
        }

        // 统计所有非受保护文件夹内的真实子项数量，非空时先弹确认框（默认取消，避免误散落数百文件）
        let fm = FileManager.default
        var totalItemCount = 0
        for folder in folders where !MenuModelBuilder.isProtectedCriticalPath(folder) {
            if let names = try? fm.contentsOfDirectory(atPath: folder.path) {
                totalItemCount += names.filter { $0 != ".DS_Store" && $0 != "Icon\r" }.count
            }
        }

        if totalItemCount > 0 {
            DispatchQueue.main.async {
                let alert = NSAlert()
                self.applyAppearance(to: alert, mode: snapshot.appearance)
                alert.alertStyle = .warning
                alert.messageText = L10n.t(
                    "确定解散 \(folders.count) 个文件夹（共 \(totalItemCount) 项内容）？",
                    "Dissolve \(folders.count) folder(s) (\(totalItemCount) item(s))?",
                    lang: lang
                )
                var listText = folders.prefix(5).map(\.lastPathComponent).joined(separator: "\n")
                if folders.count > 5 { listText += "\n…" }
                alert.informativeText = listText + L10n.t(
                    "\n\n其中的 \(totalItemCount) 项内容（含隐藏文件）将被提到上级目录，同名项会自动顺延编号，原空文件夹将被移除。此操作无法通过 ⌘Z 撤销。",
                    "\n\nAll \(totalItemCount) item(s) (including hidden files) will be moved up to the parent folder, colliding names will be auto-renamed, and the empty folder(s) will be removed. This cannot be undone via ⌘Z.",
                    lang: lang
                )
                Self.configureDestructiveAlertButtons(
                    alert: alert,
                    destructiveTitle: L10n.t("解散文件夹", "Dissolve Folder", lang: lang),
                    cancelTitle: L10n.t("取消", "Cancel", lang: lang)
                )
                NSApp.activate(ignoringOtherApps: true)
                guard alert.runModal() == .alertFirstButtonReturn else {
                    AppLog.writeAsync("解散文件夹: 用户取消")
                    return
                }
                self.commandQueue.async {
                    self.performDissolveFolders(folders, snapshot: snapshot)
                }
            }
            return
        }

        performDissolveFolders(folders, snapshot: snapshot)
    }

    private func performDissolveFolders(_ folders: [URL], snapshot: RightyConfig) {
        let lang = snapshot.language
        let sep = Self.localizedErrorSeparator(lang: lang)
        let fm = FileManager.default
        var failures: [String] = []
        for folder in folders {
            if MenuModelBuilder.isProtectedCriticalPath(folder) {
                failures.append(L10n.t(
                    "\(folder.lastPathComponent)：系统目录、卷宗或用户主目录不允许解散",
                    "\(folder.lastPathComponent): Protected system, volume, or home folder cannot be dissolved",
                    lang: lang
                ))
                continue
            }
            let parent = folder.deletingLastPathComponent()
            do {
                let children = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey])
                var allMoved = true
                var deferredRename: (movedURL: URL, desiredURL: URL)?
                for child in children {
                    let childName = child.lastPathComponent
                    if childName == ".DS_Store" || childName == "Icon\r" { continue }
                    let childIsSymlink = MenuModelBuilder.isSymbolicLinkEntry(atPath: child.path)
                    let rv = childIsSymlink ? nil : (try? child.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]))
                    let childIsDir = !childIsSymlink && rv?.isDirectory == true
                    let childIsPkg = !childIsSymlink && rv?.isPackage == true
                    let target = uniqueURL(
                        in: parent,
                        name: childName,
                        isDirectory: childIsDir,
                        preservePackageExtension: childIsPkg
                    )
                    do {
                        try fm.moveItem(at: child, to: target)
                        if childName.caseInsensitiveCompare(folder.lastPathComponent) == .orderedSame,
                           target.lastPathComponent != childName {
                            deferredRename = (target, parent.appendingPathComponent(childName))
                        }
                    } catch {
                        allMoved = false
                        failures.append("\(childName)\(sep)\(error.localizedDescription)")
                    }
                }
                if allMoved {
                    for meta in [".DS_Store", "Icon\r"] {
                        let metaURL = folder.appendingPathComponent(meta)
                        if ConfigStore.entryExists(atPath: metaURL.path) {
                            try? fm.removeItem(at: metaURL)
                        }
                    }
                    // 用 rmdir 只删空目录，避免误删并发写入的新文件
                    if Darwin.rmdir(folder.path) != 0 {
                        let code = errno
                        throw NSError(domain: NSPOSIXErrorDomain, code: Int(code), userInfo: [
                            NSLocalizedDescriptionKey: String(cString: strerror(code)),
                        ])
                    }
                    // 若子项因与被解散目录自身同名被临时顺延编号，空目录移除后恢复原名
                    if let deferredRename, !ConfigStore.entryExists(atPath: deferredRename.desiredURL.path) {
                        try? fm.moveItem(at: deferredRename.movedURL, to: deferredRename.desiredURL)
                    }
                    AppLog.write("解散文件夹: \(folder.path) -> \(parent.path)")
                } else {
                    AppLog.write("解散文件夹未完全清空，已保留原目录: \(folder.path)")
                }
            } catch {
                AppLog.write("解散文件夹失败: \(folder.path) \(error.localizedDescription)")
                failures.append("\(folder.lastPathComponent)\(sep)\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("解散文件夹失败", "Failed to Dissolve Folder", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已解散 \(folders.count) 个文件夹", "Dissolved \(folders.count) Folder(s)", lang: lang), systemImage: "folder.badge.minus", snapshot: snapshot)
        }
    }

    func transferFiles(isMove: Bool, destinationPath: String?, command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }

        if let destinationPath, !destinationPath.isEmpty {
            let expanded = MenuModelBuilder.expandTildePath(destinationPath)
            _ = performTransfer(urls: urls, to: URL(fileURLWithPath: expanded, isDirectory: true), isMove: isMove, snapshot: snapshot, taskID: nil)
            return
        }

        let detail = urls.count == 1 ? urls[0].lastPathComponent : L10n.t("\(urls.count) 项", "\(urls.count) items", lang: lang)
        let defaultDir = urls.first?.deletingLastPathComponent()
        DispatchQueue.main.async {
            let panel = NSOpenPanel()
            self.applyAppearance(to: panel, mode: snapshot.appearance)
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.canCreateDirectories = true
            panel.directoryURL = defaultDir
            panel.title = isMove ? L10n.t("移动文件到", "Move to", lang: lang) : L10n.t("复制文件到", "Copy to", lang: lang)
            panel.prompt = isMove ? L10n.t("移动到此处", "Move Here", lang: lang) : L10n.t("复制到此处", "Copy Here", lang: lang)
            NSApp.activate(ignoringOtherApps: true)
            guard panel.runModal() == .OK, let destDir = panel.url else {
                AppLog.write("\(isMove ? "移动" : "复制")文件到: 已取消")
                return
            }
            self.enqueueHeavyTask(
                label: isMove ? L10n.t("正在移动文件…", "Moving files…", lang: lang) : L10n.t("正在复制文件…", "Copying files…", lang: lang),
                detail: detail,
                systemImage: isMove ? "arrow.right.doc.on.clipboard" : "doc.on.doc.fill"
            ) { taskID in
                _ = self.performTransfer(urls: urls, to: destDir, isMove: isMove, snapshot: snapshot, taskID: taskID)
            }
        }
    }

    @discardableResult
    func performTransfer(urls: [URL], to destination: URL, isMove: Bool, snapshot: RightyConfig, taskID: UUID? = nil) -> Bool {
        let lang = snapshot.language
        let sep = Self.localizedErrorSeparator(lang: lang)
        let actionLabel = isMove ? "移动文件到" : "复制文件到"
        let localizedActionTitle = isMove
            ? L10n.t("移动文件到失败", "Move Failed", lang: lang)
            : L10n.t("复制文件到失败", "Copy Failed", lang: lang)
        let fm = FileManager.default
        var isDestDir: ObjCBool = false
        guard fm.fileExists(atPath: destination.path, isDirectory: &isDestDir), isDestDir.boolValue else {
            AppLog.write("\(actionLabel)失败: 目标目录不存在 \(destination.path)")
            showErrorAlert(
                title: localizedActionTitle,
                message: L10n.t("目标目录不存在或外置磁盘尚未挂载：\n\(destination.path)", "Destination folder does not exist or external disk is not mounted:\n\(destination.path)", lang: lang)
            )
            return false
        }

        var failures: [String] = []
        var transferredCount = 0
        var renamedTargets: [String] = []

        for (idx, source) in urls.enumerated() {
            if Shell.isCancelled(taskID: taskID) { return false }
            if MenuModelBuilder.wouldTransferIntoSelf(source: source, destination: destination) {
                failures.append(L10n.t(
                    "\(source.lastPathComponent)：不能\(isMove ? "移动" : "复制")到自身或其子目录内",
                    "\(source.lastPathComponent): Cannot \(isMove ? "move" : "copy") into itself or a subfolder",
                    lang: lang
                ))
                continue
            }
            if isMove && Self.isSameDirectory(source.deletingLastPathComponent(), destination) {
                if let taskID, urls.count > 1 {
                    updateBackgroundTaskProgress(taskID, percent: Int(Double(idx + 1) / Double(urls.count) * 100))
                }
                continue
            }
            let srcIsSymlink = MenuModelBuilder.isSymbolicLinkEntry(atPath: source.path)
            let rv = srcIsSymlink ? nil : (try? source.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]))
            let srcIsDir = !srcIsSymlink && rv?.isDirectory == true
            let srcIsPkg = !srcIsSymlink && rv?.isPackage == true
            let target = uniqueURL(
                in: destination,
                name: source.lastPathComponent,
                isDirectory: srcIsDir,
                preservePackageExtension: srcIsPkg
            )
            let wasAutoRenamed = target.lastPathComponent != source.lastPathComponent
            let sameVol = Self.isSameVolume(source: source, destination: destination)

            // 跨卷搬运以及同卷复制均改用可中断 ditto 写入隐藏暂存目录后再原子落盘，支持随时取消并杜绝半成品残留
            let useStagedDitto = !srcIsSymlink && (!sameVol || !isMove)
            if useStagedDitto {
                let stagingDir = destination.appendingPathComponent(".righty-transfer-\(UUID().uuidString)", isDirectory: true)
                do {
                    try fm.createDirectory(at: stagingDir, withIntermediateDirectories: false)
                } catch {
                    failures.append("\(source.lastPathComponent)\(sep)\(error.localizedDescription)")
                    continue
                }
                Shell.registerStagingURL(stagingDir, for: taskID)
                setBackgroundTaskStagingDir(taskID, url: stagingDir)
                defer {
                    setBackgroundTaskStagingDir(taskID, url: nil)
                    Shell.unregisterStagingURL(stagingDir, for: taskID)
                    Shell.removePathForcefully(stagingDir)
                }
                let stagedTarget = stagingDir.appendingPathComponent(source.lastPathComponent)
                let res = Shell.run("/usr/bin/ditto", [source.path, stagedTarget.path], timeout: 3600, lang: lang, taskID: taskID)
                if res.cancelled || Shell.isCancelled(taskID: taskID) {
                    AppLog.write("\(actionLabel)已取消: \(source.path)")
                    return false
                }
                guard res.status == 0 else {
                    let output = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
                    AppLog.write("\(actionLabel)失败(ditto): \(source.path) status=\(res.status) out=\(output)")
                    failures.append("\(source.lastPathComponent)\(sep)\(output.isEmpty ? L10n.t("复制失败", "Copy failed", lang: lang) : output)")
                    continue
                }
                if Shell.isCancelled(taskID: taskID) { return false }
                do {
                    // ditto 会保留源文件的 UF_IMMUTABLE 锁定标记，导致 moveItem 落盘时报 EPERM；落盘前临时解锁，移入目标后恢复锁定
                    let stagedWasLocked = MenuModelBuilder.isLockedEntry(atPath: stagedTarget.path)
                    if stagedWasLocked {
                        var st = stat()
                        if lstat(stagedTarget.path, &st) == 0 {
                            _ = Darwin.lchflags(stagedTarget.path, st.st_flags & ~UInt32(UF_IMMUTABLE))
                        }
                    }
                    try fm.moveItem(at: stagedTarget, to: target)
                    if stagedWasLocked {
                        var dstSt = stat()
                        if lstat(target.path, &dstSt) == 0 {
                            _ = Darwin.lchflags(target.path, dstSt.st_flags | UInt32(UF_IMMUTABLE))
                        }
                    }
                    transferredCount += 1
                    if wasAutoRenamed {
                        renamedTargets.append(target.lastPathComponent)
                    }
                    AppLog.write("\(actionLabel)(\(sameVol ? "同卷ditto" : "跨卷")): \(source.path) -> \(target.path)")
                    if isMove {
                        if MenuModelBuilder.isProtectedCriticalPath(source) {
                            failures.append(L10n.t(
                                "已复制到目标目录，但「\(source.lastPathComponent)」属于受保护目录，已保留原目录",
                                "Copied to destination, but \"\(source.lastPathComponent)\" is a protected folder and was kept",
                                lang: lang
                            ))
                        } else {
                            do {
                                try fm.removeItem(at: source)
                            } catch {
                                AppLog.write("\(actionLabel)删除源文件失败: \(source.path) \(error.localizedDescription)")
                                failures.append(L10n.t(
                                    "已复制到目标目录，但删除原文件「\(source.lastPathComponent)」失败：\(error.localizedDescription)",
                                    "Copied to destination, but failed to delete \"\(source.lastPathComponent)\": \(error.localizedDescription)",
                                    lang: lang
                                ))
                            }
                        }
                    }
                } catch {
                    AppLog.write("\(actionLabel)落盘失败: \(source.path) \(error.localizedDescription)")
                    failures.append("\(source.lastPathComponent)\(sep)\(error.localizedDescription)")
                }
            } else {
                do {
                    if isMove {
                        try fm.moveItem(at: source, to: target)
                    } else {
                        try fm.copyItem(at: source, to: target)
                    }
                    transferredCount += 1
                    if wasAutoRenamed {
                        renamedTargets.append(target.lastPathComponent)
                    }
                    AppLog.write("\(actionLabel): \(source.path) -> \(target.path)")
                } catch {
                    AppLog.write("\(actionLabel)失败: \(source.path) \(error.localizedDescription)")
                    failures.append("\(source.lastPathComponent)\(sep)\(error.localizedDescription)")
                }
            }
            if let taskID, urls.count > 1 {
                updateBackgroundTaskProgress(taskID, percent: Int(Double(idx + 1) / Double(urls.count) * 100))
            }
        }
        if Shell.isCancelled(taskID: taskID) { return false }
        if !failures.isEmpty {
            showErrorAlert(title: localizedActionTitle, message: failures.prefix(5).joined(separator: "\n"))
            return false
        }
        if transferredCount == 0 {
            showHUD(
                L10n.t("文件已在目标目录", "Item(s) already in destination", lang: lang),
                systemImage: "checkmark.circle",
                style: .warning,
                snapshot: snapshot
            )
            return true
        }
        playCompletionSoundIfEnabled(snapshot: snapshot)
        let msg: String
        if transferredCount == 1, let renamed = renamedTargets.first {
            msg = isMove
                ? L10n.t("已移动并重命名为 \(renamed)", "Moved & renamed to \(renamed)", lang: lang)
                : L10n.t("已复制并重命名为 \(renamed)", "Copied & renamed to \(renamed)", lang: lang)
        } else if !renamedTargets.isEmpty {
            msg = isMove
                ? L10n.t("已移动 \(transferredCount) 项（\(renamedTargets.count) 项重名已顺延）", "Moved \(transferredCount) item(s) (\(renamedTargets.count) renamed)", lang: lang)
                : L10n.t("已复制 \(transferredCount) 项（\(renamedTargets.count) 项重名已顺延）", "Copied \(transferredCount) item(s) (\(renamedTargets.count) renamed)", lang: lang)
        } else {
            msg = isMove
                ? L10n.t("已移动 \(transferredCount) 项", "Moved \(transferredCount) item(s)", lang: lang)
                : L10n.t("已复制 \(transferredCount) 项", "Copied \(transferredCount) item(s)", lang: lang)
        }
        showHUD(msg, systemImage: isMove ? "arrow.right.doc.on.clipboard" : "doc.on.doc.fill", snapshot: snapshot)
        return true
    }

    // MARK: - 剪切与粘贴

    func reclaimAbandonedCutFilesIfNeeded() {
        let changeCount = NSPasteboard.general.changeCount
        guard let abandoned = CutClipboardStore.abandonedHiddenState(currentPasteboardChangeCount: changeCount) else {
            return
        }
        stopCutHiddenMonitor()
        commandQueue.async { [weak self] in
            guard let self else { return }
            let errors = self.setHiddenFlag(false, paths: abandoned.paths)
            if errors.isEmpty {
                CutClipboardStore.clearIfMatching(pasteboardChangeCount: abandoned.stateChangeCount)
            }
            AppLog.write("剪切状态已失效，已自动恢复原被隐藏文件可见: \(AppLog.summarize(paths: abandoned.paths)) errors=\(errors.count)")
        }
    }

    func cutFilesWithState(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }

        // 先还原上一次未粘贴就被新剪切覆盖的隐藏文件（仅还原由小右键隐藏的子集）
        if let prev = CutClipboardStore.load() {
            let prevHidden = prev.effectiveHiddenPaths.filter { ConfigStore.entryExists(atPath: $0) }
            if !prevHidden.isEmpty {
                let restoreErrors = setHiddenFlag(false, paths: prevHidden, lang: lang)
                if !restoreErrors.isEmpty {
                    AppLog.write("剪切覆盖前恢复旧隐藏文件失败: \(restoreErrors.joined(separator: "; "))")
                }
            }
        }

        let paths = urls.map(\.path)
        let shouldHide = snapshot.hideFilesWhenCutting
        let pathsToHide = shouldHide ? paths.filter { !MenuModelBuilder.isHiddenEntry(atPath: $0) } : []
        var hideErrors: [String] = []
        var actuallyHiddenPaths: [String] = []
        if !pathsToHide.isEmpty {
            hideErrors = setHiddenFlag(true, paths: pathsToHide, lang: lang)
            actuallyHiddenPaths = pathsToHide.filter { MenuModelBuilder.isHiddenEntry(atPath: $0) }
            if !hideErrors.isEmpty {
                AppLog.write("剪切隐藏部分项目失败: \(hideErrors.joined(separator: "; "))")
            }
        }

        let didHideAny = !actuallyHiddenPaths.isEmpty
        let changeCount: Int = DispatchQueue.main.sync {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            // 开启剪切隐藏时绝不写入文件 NSURL，防止用户按 ⌥⌘V / ⌘V 把带 UF_HIDDEN 标记的文件移到新位置后永久消失
            if !shouldHide {
                pasteboard.writeObjects(urls.map { $0 as NSURL })
            }
            pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType("com.dzwin.righty.cut"))
            return pasteboard.changeCount
        }
        CutClipboardStore.save(
            paths: paths,
            pasteboardChangeCount: changeCount,
            hiddenByCut: didHideAny,
            hiddenPaths: actuallyHiddenPaths
        )
        if didHideAny {
            startCutHiddenMonitorIfNeeded()
        } else {
            stopCutHiddenMonitor()
        }
        let hudMessage: String
        if !hideErrors.isEmpty {
            hudMessage = L10n.t(
                "已剪切 \(paths.count) 项（部分项目无法隐藏）",
                "Cut \(paths.count) item(s) (some could not be hidden)",
                lang: lang
            )
        } else if shouldHide {
            hudMessage = L10n.t(
                "已剪切 \(paths.count) 项（在目标目录右键「粘贴」移动）",
                "Cut \(paths.count) item(s) (use Righty Paste in target)",
                lang: lang
            )
        } else {
            hudMessage = L10n.t("已剪切 \(paths.count) 项", "Cut \(paths.count) item(s)", lang: lang)
        }
        showHUD(
            hudMessage,
            systemImage: "scissors",
            style: hideErrors.isEmpty ? .success : .warning,
            snapshot: snapshot
        )
        AppLog.write("剪切: \(AppLog.summarize(paths: paths)) hide=\(didHideAny) hiddenCount=\(actuallyHiddenPaths.count) hideErrors=\(hideErrors.count) changeCount=\(changeCount)")
    }

    func pasteCutFiles(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let changeCount: Int = DispatchQueue.main.sync { NSPasteboard.general.changeCount }
        guard let state = CutClipboardStore.activeState(currentPasteboardChangeCount: changeCount) else {
            if let abandoned = CutClipboardStore.abandonedHiddenState(currentPasteboardChangeCount: changeCount) {
                let errors = setHiddenFlag(false, paths: abandoned.paths, lang: lang)
                if errors.isEmpty {
                    CutClipboardStore.clearIfMatching(pasteboardChangeCount: abandoned.stateChangeCount)
                }
            }
            stopCutHiddenMonitor()
            AppLog.write("粘贴剪切项: 无有效剪切状态")
            showErrorAlert(
                title: L10n.t("无法粘贴", "Unable to Paste", lang: lang),
                message: L10n.t("当前没有待移动的剪切项目（可能已被新复制的内容覆盖或原文件已移除）。", "No cut items waiting to be moved (clipboard may have changed or originals were removed).", lang: lang)
            )
            return
        }
        guard let destination = resolveWorkDirectory(command) else {
            AppLog.write("粘贴剪切项失败: 无法确定目标目录")
            showAutomationPermissionAlert(appName: nil, lang: lang)
            return
        }

        let urls = state.paths.map { URL(fileURLWithPath: $0) }
        let allInSameDir = urls.allSatisfy {
            Self.isSameDirectory($0.deletingLastPathComponent(), destination)
        }
        let hiddenToRestore = state.effectiveHiddenPaths
        if allInSameDir {
            if !hiddenToRestore.isEmpty {
                _ = setHiddenFlag(false, paths: hiddenToRestore, lang: lang)
            }
            CutClipboardStore.clear()
            stopCutHiddenMonitor()
            DispatchQueue.main.async {
                if NSPasteboard.general.changeCount == changeCount {
                    NSPasteboard.general.clearContents()
                }
            }
            showHUD(
                L10n.t("文件已在当前目录", "Items already in this folder", lang: lang),
                systemImage: "checkmark.circle",
                snapshot: snapshot
            )
            return
        }

        let detail = urls.count == 1 ? urls[0].lastPathComponent : L10n.t("\(urls.count) 项", "\(urls.count) items", lang: lang)
        enqueueHeavyTask(
            label: L10n.t("正在移动剪切项…", "Moving cut items…", lang: lang),
            detail: detail,
            systemImage: "scissors"
        ) { [weak self] taskID in
            guard let self else { return }
            if !hiddenToRestore.isEmpty {
                let restoreErrs = self.setHiddenFlag(false, paths: hiddenToRestore, lang: lang)
                if !restoreErrs.isEmpty {
                    AppLog.write("粘贴前恢复隐藏文件失败: \(restoreErrs.joined(separator: "; "))")
                }
            }
            let succeeded = self.performTransfer(urls: urls, to: destination, isMove: true, snapshot: snapshot, taskID: taskID)
            if succeeded {
                CutClipboardStore.clearIfMatching(pasteboardChangeCount: changeCount)
                if CutClipboardStore.allHiddenCutPaths().isEmpty {
                    self.stopCutHiddenMonitor()
                }
                DispatchQueue.main.async {
                    if NSPasteboard.general.changeCount == changeCount {
                        NSPasteboard.general.clearContents()
                    }
                }
            } else {
                // 移动失败或中途取消时，仅当剪贴板状态仍属本次剪切才回写，绝不覆盖用户并发发起的新剪切
                let remaining = state.paths.filter { ConfigStore.entryExists(atPath: $0) }
                CutClipboardStore.updateIfMatching(
                    pasteboardChangeCount: changeCount,
                    paths: remaining,
                    hiddenByCut: false,
                    hiddenPaths: []
                )
                if CutClipboardStore.allHiddenCutPaths().isEmpty {
                    self.stopCutHiddenMonitor()
                }
            }
        }
    }

    // MARK: - 删除 / 权限 / 隐藏 / 锁定 / 扩展名

    func confirmAndDelete(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let sep = Self.localizedErrorSeparator(lang: lang)
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        let (urls, blocked) = MenuModelBuilder.partitionProtectedPaths(all)
        let blockedSummary: String = {
            let names = blocked.prefix(3).map { $0.lastPathComponent.isEmpty ? $0.path : $0.lastPathComponent }.joined(separator: L10n.t("、", ", ", lang: lang))
            return blocked.count > 3 ? L10n.t("\(names) 等 \(blocked.count) 项", "\(names) and \(blocked.count - 3) more", lang: lang) : names
        }()
        if !blocked.isEmpty {
            AppLog.write("彻底删除已拦截受保护目录: \(AppLog.summarize(paths: blocked.map(\.path)))")
            if urls.isEmpty {
                showErrorAlert(
                    title: L10n.t("无法彻底删除", "Cannot Delete Permanently", lang: lang),
                    message: L10n.t(
                        "系统根目录、卷宗、系统关键目录或用户主目录不允许彻底删除：\n\(blockedSummary)",
                        "Root, volumes, critical system folders, and your home folder cannot be deleted:\n\(blockedSummary)",
                        lang: lang
                    )
                )
                return
            }
        }
        DispatchQueue.main.async {
            if snapshot.confirmPermanentDelete {
                let alert = NSAlert()
                self.applyAppearance(to: alert, mode: snapshot.appearance)
                alert.alertStyle = .warning
                alert.messageText = L10n.t("彻底删除 \(urls.count) 项？", "Permanently delete \(urls.count) item(s)?", lang: lang)
                var text = urls.prefix(5).map(\.lastPathComponent).joined(separator: "\n")
                if urls.count > 5 { text += "\n…" }
                if !blocked.isEmpty {
                    text += L10n.t(
                        "\n\n已自动跳过受保护目录（系统关键目录/卷宗/主目录）：\n\(blockedSummary)",
                        "\n\nSkipped protected folder(s):\n\(blockedSummary)",
                        lang: lang
                    )
                }
                alert.informativeText = text + L10n.t("\n\n删除后不进入废纸篓，无法恢复。", "\n\nItems will be removed immediately without moving to Trash. This cannot be undone.", lang: lang)
                Self.configureDestructiveAlertButtons(
                    alert: alert,
                    destructiveTitle: L10n.t("彻底删除", "Delete Permanently", lang: lang),
                    cancelTitle: L10n.t("取消", "Cancel", lang: lang)
                )
                NSApp.activate(ignoringOtherApps: true)
                guard alert.runModal() == .alertFirstButtonReturn else {
                    AppLog.writeAsync("彻底删除: 已取消")
                    return
                }
            }
            let detail = urls.count == 1 ? urls[0].lastPathComponent : L10n.t("\(urls.count) 项", "\(urls.count) items", lang: lang)
            self.enqueueHeavyTask(
                label: L10n.t("正在彻底删除…", "Deleting permanently…", lang: lang),
                detail: detail,
                systemImage: "trash.fill"
            ) { taskID in
                let fm = FileManager.default
                var failures: [String] = []
                for (idx, url) in urls.enumerated() {
                    if Shell.isCancelled(taskID: taskID) { return }
                    let isSymlink = MenuModelBuilder.isSymbolicLinkEntry(atPath: url.path)
                    let isDir = !isSymlink && ((try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true)
                    if isDir {
                        // 目录删除改用可中断 /bin/rm -rf --，用户点击取消时能真正中止而非在后台继续删完
                        let res = Shell.run("/bin/rm", ["-rf", "--", url.path], timeout: 3600, lang: lang, taskID: taskID)
                        if res.cancelled || Shell.isCancelled(taskID: taskID) {
                            AppLog.write("彻底删除已取消: \(url.path)")
                            return
                        }
                        if res.status != 0 {
                            let output = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
                            AppLog.write("彻底删除目录失败: \(url.path) status=\(res.status) out=\(output)")
                            failures.append("\(url.lastPathComponent)\(sep)\(output.isEmpty ? L10n.t("删除失败", "Deletion failed", lang: lang) : output)")
                        } else {
                            AppLog.write("彻底删除目录: \(url.path)")
                        }
                    } else {
                        do {
                            try fm.removeItem(at: url)
                            AppLog.write("彻底删除: \(url.path)")
                        } catch {
                            AppLog.write("彻底删除失败: \(url.path) \(error.localizedDescription)")
                            failures.append("\(url.lastPathComponent)\(sep)\(error.localizedDescription)")
                        }
                    }
                    if urls.count > 1 {
                        self.updateBackgroundTaskProgress(taskID, percent: Int(Double(idx + 1) / Double(urls.count) * 100))
                    }
                }
                if Shell.isCancelled(taskID: taskID) { return }
                if !failures.isEmpty {
                    var message = failures.prefix(5).joined(separator: "\n")
                    if !blocked.isEmpty && !snapshot.confirmPermanentDelete {
                        message += L10n.t("\n\n另已自动跳过受保护目录：\(blockedSummary)", "\n\nSkipped protected folder(s): \(blockedSummary)", lang: lang)
                    }
                    self.showErrorAlert(title: L10n.t("部分项目彻底删除失败", "Some Items Could Not Be Deleted", lang: lang), message: message)
                } else if !blocked.isEmpty && !snapshot.confirmPermanentDelete {
                    self.showErrorAlert(
                        title: L10n.t("已跳过受保护目录", "Skipped Protected Folders", lang: lang),
                        message: L10n.t(
                            "已彻底删除其余 \(urls.count) 项。\n以下系统关键目录、卷宗或用户主目录不允许彻底删除，已自动跳过：\n\(blockedSummary)",
                            "Deleted \(urls.count) item(s). Protected folder(s) were skipped:\n\(blockedSummary)",
                            lang: lang
                        )
                    )
                } else {
                    self.playCompletionSoundIfEnabled(snapshot: snapshot)
                    self.showHUD(
                        L10n.t("已彻底删除 \(urls.count) 项", "Deleted \(urls.count) item(s)", lang: lang),
                        systemImage: "trash.fill",
                        snapshot: snapshot
                    )
                }
            }
        }
    }

    func grantWritePermission(_ command: PendingCommand, snapshot: RightyConfig, taskID: UUID? = nil) {
        let lang = snapshot.language
        let sep = Self.localizedErrorSeparator(lang: lang)
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        var failures: [String] = []
        for (idx, url) in urls.enumerated() {
            if Shell.isCancelled(taskID: taskID) { return }
            // BSD chmod 要求 -- 放在 mode (u+w) 之前，否则会把 -- 当作文件名报错
            let result = Shell.run("/bin/chmod", ["-R", "--", "u+w", url.path], timeout: 300, lang: lang, taskID: taskID)
            if result.cancelled || Shell.isCancelled(taskID: taskID) { return }
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("授予写权限: \(url.path) status=\(result.status) out=\(output)")
            if result.status != 0 {
                let isLocked = MenuModelBuilder.isLockedEntry(atPath: url.path)
                let lowerOut = output.lowercased()
                let isPermDenied = lowerOut.contains("operation not permitted") || lowerOut.contains("eperm")
                let hasLockedChild = !isLocked && isPermDenied && Self.containsLockedEntry(under: url)
                let baseMsg = output.isEmpty ? L10n.t("权限不足", "Permission denied", lang: lang) : output
                let lockHint: String
                if isLocked {
                    lockHint = L10n.t("（该项目已锁定，请先右键「取消锁定」）", " (item is locked — unlock it first)", lang: lang)
                } else if hasLockedChild {
                    lockHint = L10n.t("（目录内包含已锁定的子项，请先取消锁定后重试）", " (contains locked item(s) — unlock them first)", lang: lang)
                } else if isPermDenied {
                    lockHint = L10n.t("（可能包含已锁定或受系统保护的项目）", " (may contain locked or system-protected items)", lang: lang)
                } else {
                    lockHint = ""
                }
                failures.append("\(url.lastPathComponent)\(sep)\(baseMsg)\(lockHint)")
            }
            if let taskID, urls.count > 1 {
                updateBackgroundTaskProgress(taskID, percent: Int(Double(idx + 1) / Double(urls.count) * 100))
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("授予写入权限失败", "Grant Write Permission Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已授予写入权限", "Write Permission Granted", lang: lang), systemImage: "lock.open.fill", snapshot: snapshot)
        }
    }

    func setSelectedHidden(_ hidden: Bool, command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        let errors = setHiddenFlag(hidden, paths: urls.map(\.path), lang: lang)
        AppLog.write("\(hidden ? "隐藏" : "取消隐藏")已选文件: \(AppLog.summarize(paths: urls.map(\.path)))")
        if !errors.isEmpty {
            showErrorAlert(
                title: L10n.t("\(hidden ? "隐藏" : "取消隐藏")失败", hidden ? "Hide Failed" : "Unhide Failed", lang: lang),
                message: errors.prefix(3).joined(separator: "\n")
            )
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            let msg = hidden
                ? L10n.t("已隐藏 \(urls.count) 项", "Hidden \(urls.count) item(s)", lang: lang)
                : L10n.t("已取消隐藏 \(urls.count) 项", "Unhidden \(urls.count) item(s)", lang: lang)
            showHUD(msg, systemImage: hidden ? "eye.slash.fill" : "eye.fill", snapshot: snapshot)
        }
    }

    private static let systemMetadataFileNames: Set<String> = [
        "Icon\r", ".DS_Store", ".localized", ".Spotlight-V100",
        ".fseventsd", ".Trashes", ".DocumentRevisions-V100",
    ]

    func setAllHidden(_ hidden: Bool, command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        guard let directory = resolveContainingDirectory(command) else {
            AppLog.write("\(hidden ? "隐藏" : "取消隐藏")所有文件失败: 无法确定目录")
            showAutomationPermissionAlert(appName: nil, lang: lang)
            return
        }
        // 隐藏所有文件时禁止作用于系统根目录/系统关键目录，并对普通目录二次确认防止误操作
        if hidden {
            let resolvedLower = MenuModelBuilder.normalizedPath(directory.path).lowercased()
            let isHardProtected = MenuModelBuilder.protectedSystemPaths.contains(resolvedLower)
            if isHardProtected {
                showErrorAlert(
                    title: L10n.t("无法隐藏系统目录内容", "Cannot Hide System Directory Contents", lang: lang),
                    message: L10n.t("系统关键目录不允许批量隐藏。", "Batch hiding is blocked for critical system directories.", lang: lang)
                )
                return
            }
        }
        do {
            let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            // 跳过 Icon\r 等系统隐藏文件，避免取消隐藏后在访达里冒出 Icon?
            var paths = names
                .filter { !Self.systemMetadataFileNames.contains($0) }
                .map { directory.appendingPathComponent($0).path }
            if !hidden {
                // 仅处理真正带有 UF_HIDDEN 标记的项，避免对普通可见文件和点开头文件（.env/.git）误报数量
                paths = paths.filter { MenuModelBuilder.isHiddenEntry(atPath: $0) }
                if paths.isEmpty {
                    showHUD(
                        L10n.t("没有带隐藏标记的项目（点开头文件请按 ⇧⌘. 查看）", "No hidden-flag items found (press ⇧⌘. for dotfiles)", lang: lang),
                        systemImage: "eye",
                        style: .warning,
                        duration: 2.6,
                        snapshot: snapshot
                    )
                    return
                }
            } else if paths.isEmpty {
                showHUD(
                    L10n.t("当前目录为空", "Folder is Empty", lang: lang),
                    systemImage: "folder",
                    style: .warning,
                    snapshot: snapshot
                )
                return
            }
            if hidden {
                // 异步弹窗确认，避免在串行 commandQueue 上调用 main.sync 阻塞全部轻量右键操作
                DispatchQueue.main.async {
                    let alert = NSAlert()
                    self.applyAppearance(to: alert, mode: snapshot.appearance)
                    alert.alertStyle = .warning
                    alert.messageText = L10n.t(
                        "确定隐藏「\(directory.lastPathComponent)」中的全部 \(paths.count) 项吗？",
                        "Hide all \(paths.count) items in \"\(directory.lastPathComponent)\"?",
                        lang: lang
                    )
                    alert.informativeText = L10n.t(
                        "隐藏后可随时右键「取消隐藏所有文件」或按 ⇧⌘. 查看。",
                        "You can restore them via \"Unhide All Files\" or press ⇧⌘. in Finder.",
                        lang: lang
                    )
                    Self.configureDestructiveAlertButtons(
                        alert: alert,
                        destructiveTitle: L10n.t("隐藏全部", "Hide All", lang: lang),
                        cancelTitle: L10n.t("取消", "Cancel", lang: lang)
                    )
                    NSApp.activate(ignoringOtherApps: true)
                    guard alert.runModal() == .alertFirstButtonReturn else { return }
                    self.commandQueue.async {
                        self.applySetAllHidden(true, paths: paths, directory: directory, snapshot: snapshot)
                    }
                }
                return
            }
            applySetAllHidden(false, paths: paths, directory: directory, snapshot: snapshot)
        } catch {
            AppLog.write("\(hidden ? "隐藏" : "取消隐藏")所有文件失败: \(directory.path) \(error.localizedDescription)")
            showErrorAlert(title: L10n.t("\(hidden ? "隐藏" : "取消隐藏")失败", hidden ? "Hide Failed" : "Unhide Failed", lang: lang), message: error.localizedDescription)
        }
    }

    private func applySetAllHidden(_ hidden: Bool, paths: [String], directory: URL, snapshot: RightyConfig) {
        let lang = snapshot.language
        let errors = setHiddenFlag(hidden, paths: paths, lang: lang)
        AppLog.write("\(hidden ? "隐藏" : "取消隐藏")所有文件: dir=\(directory.path) count=\(paths.count)")
        if !errors.isEmpty {
            showErrorAlert(title: L10n.t("\(hidden ? "隐藏" : "取消隐藏")部分项目失败", "Some Items Failed", lang: lang), message: errors.prefix(3).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            let msg = hidden
                ? L10n.t("已隐藏目录中 \(paths.count) 项", "Hidden \(paths.count) item(s)", lang: lang)
                : L10n.t("已取消隐藏 \(paths.count) 项", "Unhidden \(paths.count) item(s)", lang: lang)
            showHUD(msg, systemImage: hidden ? "eye.slash.fill" : "eye.fill", snapshot: snapshot)
        }
    }

    func setHiddenFlag(_ hidden: Bool, paths: [String], lang: AppLanguage = .system) -> [String] {
        guard !paths.isEmpty else { return [] }
        let flag = hidden ? "hidden" : "nohidden"
        var errors: [String] = []
        var index = 0
        while index < paths.count {
            let end = min(index + 100, paths.count)
            let chunk = Array(paths[index..<end])
            // BSD chflags 要求 -- 在 flag 之前，-h 表示不跟随符号链接
            let result = Shell.run("/usr/bin/chflags", ["-h", "--", flag] + chunk, timeout: 30, lang: lang)
            if result.status != 0 {
                let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                errors.append(output.isEmpty ? L10n.t("chflags \(flag) 失败（错误码 \(result.status)）", "chflags \(flag) failed (exit \(result.status))", lang: lang) : output)
            }
            index = end
        }
        return errors
    }

    func toggleLock(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        var targets = selectedURLs(command)
        if targets.isEmpty, let dir = resolveWorkDirectory(command) {
            targets = [dir]
        }
        guard !targets.isEmpty else {
            AppLog.write("锁定/取消锁定失败: 无目标路径")
            showAutomationPermissionAlert(appName: nil, lang: lang)
            return
        }
        let targetLocked: Bool
        if let explicit = command.targetState {
            targetLocked = explicit
        } else {
            let allLocked = targets.allSatisfy {
                MenuModelBuilder.isLockedEntry(atPath: $0.path)
            }
            targetLocked = !allLocked
        }
        setLocked(targetLocked, targets: targets, snapshot: snapshot)
    }

    func setLocked(_ locked: Bool, targets: [URL], snapshot: RightyConfig) {
        let lang = snapshot.language
        guard !targets.isEmpty else { return }
        let flag = locked ? "uchg" : "nouchg"
        let paths = targets.map(\.path)
        var errors: [String] = []
        var index = 0
        while index < paths.count {
            let end = min(index + 100, paths.count)
            let chunk = Array(paths[index..<end])
            let result = Shell.run("/usr/bin/chflags", ["-h", "--", flag] + chunk, timeout: 30, lang: lang)
            if result.status != 0 {
                let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                errors.append(output.isEmpty ? L10n.t("chflags \(flag) 失败（错误码 \(result.status)）", "chflags \(flag) failed (exit \(result.status))", lang: lang) : output)
            }
            index = end
        }
        AppLog.write("\(locked ? "锁定" : "取消锁定"): \(AppLog.summarize(paths: paths)) errors=\(errors.count)")
        if !errors.isEmpty {
            showErrorAlert(title: L10n.t("\(locked ? "锁定" : "取消锁定")失败", locked ? "Lock Failed" : "Unlock Failed", lang: lang), message: errors.prefix(3).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(
                locked
                    ? L10n.t("已锁定 \(targets.count) 项", "Locked \(targets.count) item(s)", lang: lang)
                    : L10n.t("已取消锁定 \(targets.count) 项", "Unlocked \(targets.count) item(s)", lang: lang),
                systemImage: locked ? "lock.fill" : "lock.open.fill",
                snapshot: snapshot
            )
        }
    }

    func toggleFileExtensions(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let sep = Self.localizedErrorSeparator(lang: lang)
        let urls = selectedURLs(command).filter { MenuModelBuilder.isFileWithExtensionEntry($0) }
        guard !urls.isEmpty else {
            AppLog.write("隐藏/显示扩展名: 没有选中文件")
            return
        }
        let targetHidden: Bool
        if let explicit = command.targetState {
            targetHidden = explicit
        } else {
            let allHidden = urls.allSatisfy {
                (try? $0.resourceValues(forKeys: [.hasHiddenExtensionKey]).hasHiddenExtension) == true
            }
            targetHidden = !allHidden
        }
        var failures: [String] = []
        for var url in urls {
            do {
                var values = URLResourceValues()
                values.hasHiddenExtension = targetHidden
                try url.setResourceValues(values)
                AppLog.write("\(targetHidden ? "隐藏" : "显示")扩展名: \(url.path)")
            } catch {
                AppLog.write("切换扩展名显示失败: \(url.path) \(error.localizedDescription)")
                failures.append("\(url.lastPathComponent)\(sep)\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("切换文件扩展名失败", "Toggle Extension Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(
                targetHidden
                    ? L10n.t("已隐藏扩展名", "Extensions Hidden", lang: lang)
                    : L10n.t("已显示扩展名", "Extensions Shown", lang: lang),
                snapshot: snapshot
            )
        }
    }

    // MARK: - 壁纸 / 打印 / 乱码修复 / 二维码 / 文件夹图标

    func setAsWallpaper(_ command: PendingCommand, snapshot: RightyConfig) {
        guard let imageURL = selectedURLs(command).first(where: { ToolboxCatalog.isImageURL($0) }) else {
            AppLog.write("设为墙纸: 没有选中图片")
            return
        }
        DispatchQueue.main.async {
            let screens = NSScreen.screens
            guard !screens.isEmpty else { return }
            var failures: [String] = []
            for screen in screens {
                do {
                    // 保留用户原有的桌面壁纸填充/居中/背景色选项
                    let existingOptions = NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:]
                    try NSWorkspace.shared.setDesktopImageURL(imageURL, for: screen, options: existingOptions)
                } catch {
                    failures.append(error.localizedDescription)
                }
            }
            AppLog.writeAsync("设置为墙纸: \(imageURL.path) screens=\(screens.count) errors=\(failures.count)")
            if !failures.isEmpty {
                self.showErrorAlert(title: L10n.t("设置为墙纸失败", "Set Wallpaper Failed", lang: snapshot.language), message: failures.first ?? "Failed to update wallpaper")
            } else {
                self.playCompletionSoundIfEnabled(snapshot: snapshot)
                self.showHUD(L10n.t("已设置为桌面墙纸", "Wallpaper Updated", lang: snapshot.language), systemImage: "photo.fill", snapshot: snapshot)
            }
        }
    }

    func printSelectedFiles(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let files = selectedURLs(command).filter { MenuModelBuilder.isPrintableFileEntry($0) }
        guard !files.isEmpty else {
            AppLog.write("打印文件: 没有选中可打印的文件")
            showErrorAlert(title: L10n.t("无法打印", "Cannot Print", lang: lang), message: L10n.t("请选择文件后再执行打印操作。", "Select one or more files before printing.", lang: lang))
            return
        }

        let unsupported = files.filter { ToolboxCatalog.isUnsupportedDirectLprFile($0) }
        let directFiles = files.filter { !ToolboxCatalog.isUnsupportedDirectLprFile($0) }

        DispatchQueue.main.async {
            if directFiles.isEmpty {
                let alert = NSAlert()
                self.applyAppearance(to: alert, mode: snapshot.appearance)
                alert.alertStyle = .informational
                alert.messageText = L10n.t("此类文件暂不支持直接静默打印", "Direct Silent Printing Unavailable", lang: lang)
                let names = unsupported.prefix(5).map(\.lastPathComponent).joined(separator: "\n")
                let more = unsupported.count > 5 ? "\n…" : ""
                alert.informativeText = L10n.t(
                    "系统命令行打印（lpr）仅支持 PDF、常见位图图片和纯文本。直接打印富文本文档、网页或压缩包/媒体文件可能导致输出乱码。\n\n\(names)\(more)\n\n是否改用默认应用打开后按 ⌘P 打印？",
                    "System lpr only renders PDF, standard raster images, and plain text directly. Sending other files directly can print raw garbage.\n\n\(names)\(more)\n\nOpen with the default app to print via ⌘P instead?",
                    lang: lang
                )
                alert.addButton(withTitle: L10n.t("用默认应用打开", "Open in Default App", lang: lang))
                alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
                NSApp.activate(ignoringOtherApps: true)
                if alert.runModal() == .alertFirstButtonReturn {
                    for file in unsupported {
                        NSWorkspace.shared.open(file)
                    }
                }
                return
            }

            let alert = NSAlert()
            self.applyAppearance(to: alert, mode: snapshot.appearance)
            alert.alertStyle = .informational
            alert.messageText = L10n.t(
                "确认打印 \(directFiles.count) 个文件？",
                "Print \(directFiles.count) file(s)?",
                lang: lang
            )
            var detail = directFiles.prefix(5).map(\.lastPathComponent).joined(separator: "\n")
            if directFiles.count > 5 { detail += "\n…" }
            if !unsupported.isEmpty {
                let skippedNames = unsupported.prefix(3).map(\.lastPathComponent).joined(separator: L10n.t("、", ", ", lang: lang))
                detail += L10n.t(
                    "\n\n已自动跳过不支持直接静默打印的文件：\(skippedNames)",
                    "\n\nSkipped file(s) requiring app printing: \(skippedNames)",
                    lang: lang
                )
            }
            alert.informativeText = detail + L10n.t(
                "\n\n将立即发送到系统默认打印机。",
                "\n\nFiles will be sent immediately to your default printer.",
                lang: lang
            )
            alert.addButton(withTitle: L10n.t("立即打印", "Print", lang: lang))
            alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else {
                AppLog.writeAsync("打印文件: 用户取消")
                return
            }

            self.commandQueue.async {
                // macOS CUPS lpr 不支持 -- 选项；传入规范化的绝对路径（均以 / 开头，不会误判为选项）
                let absolutePaths = directFiles.map { $0.standardizedFileURL.path }.filter { $0.hasPrefix("/") }
                let result = Shell.run("/usr/bin/lpr", absolutePaths, timeout: 30, lang: lang)
                let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                AppLog.write("打印文件: \(AppLog.summarize(paths: directFiles.map(\.path))) status=\(result.status) out=\(output)")
                if result.status != 0 {
                    self.showErrorAlert(title: L10n.t("打印失败", "Print Failed", lang: lang), message: output.isEmpty ? L10n.t("请检查系统设置中是否已配置默认打印机。", "Check that a default printer is configured in System Settings.", lang: lang) : output)
                } else {
                    self.playCompletionSoundIfEnabled(snapshot: snapshot)
                    self.showHUD(L10n.t("已发送到打印机", "Sent to Printer", lang: lang), systemImage: "printer.fill", snapshot: snapshot)
                }
            }
        }
    }

    func fixGarbledFilenames(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let sep = Self.localizedErrorSeparator(lang: lang)
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        let proposals = GarbledNameFixer.propose(for: urls)
        guard !proposals.isEmpty else {
            AppLog.write("修复乱码文件名: 未检测到乱码 \(AppLog.summarize(paths: urls.map(\.lastPathComponent)))")
            showErrorAlert(
                title: L10n.t("未检测到乱码文件名", "No Garbled Filenames Detected", lang: lang),
                message: L10n.t("所选项目已是正常字符编码，或暂不支持该编码的自动还原。", "Selected filenames already look valid or use an unsupported encoding.", lang: lang)
            )
            return
        }

        DispatchQueue.main.async {
            let alert = NSAlert()
            self.applyAppearance(to: alert, mode: snapshot.appearance)
            alert.alertStyle = .informational
            alert.messageText = L10n.t("预览修复乱码文件名", "Preview Garbled Filename Fix", lang: lang)
            alert.informativeText = L10n.t(
                "确认还原结果；如简体/繁体/日文识别有偏差，可切换下方目标编码实时预览：",
                "Verify the proposed names below. Switch the target encoding to preview GB18030, Big5, Shift-JIS, or UTF-8:",
                lang: lang
            )

            let accessoryController = GarbledPreviewAccessoryController(
                urls: urls,
                initialProposals: proposals,
                lang: lang
            )
            alert.accessoryView = accessoryController.containerView

            let renameBtn = alert.addButton(withTitle: L10n.t("确认修复", "Rename", lang: lang))
            alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
            accessoryController.confirmButton = renameBtn
            accessoryController.refreshPreview()

            NSApp.activate(ignoringOtherApps: true)
            let response = withExtendedLifetime(accessoryController) {
                alert.runModal()
            }
            guard response == .alertFirstButtonReturn else {
                AppLog.writeAsync("修复乱码文件名: 用户取消")
                return
            }
            let chosenProposals = accessoryController.currentProposals
            guard !chosenProposals.isEmpty else { return }

            self.commandQueue.async {
                let fm = FileManager.default
                var failures: [String] = []
                // 按路径深度倒序重命名（先子项后父目录），避免先改父目录导致子项路径失效
                let ordered = chosenProposals.sorted {
                    $0.originalURL.pathComponents.count > $1.originalURL.pathComponents.count
                }
                for item in ordered {
                    let rv = try? item.originalURL.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                    let isDir = rv?.isDirectory == true
                    let isPkg = rv?.isPackage == true
                    let parent = item.originalURL.deletingLastPathComponent()
                    let target = self.uniqueURL(in: parent, name: item.proposedName, isDirectory: isDir, preservePackageExtension: isPkg)
                    do {
                        try fm.moveItem(at: item.originalURL, to: target)
                        AppLog.write("修复乱码文件名: \(item.originalName) -> \(target.lastPathComponent)")
                    } catch {
                        AppLog.write("修复乱码文件名失败: \(item.originalName) \(error.localizedDescription)")
                        failures.append("\(item.originalName)\(sep)\(error.localizedDescription)")
                    }
                }
                if !failures.isEmpty {
                    self.showErrorAlert(title: L10n.t("部分文件名修复失败", "Some Filenames Could Not Be Fixed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
                } else {
                    self.playCompletionSoundIfEnabled(snapshot: snapshot)
                    self.showHUD(L10n.t("已修复 \(ordered.count) 个文件名", "Fixed \(ordered.count) Filename(s)", lang: lang), systemImage: "wand.and.stars", snapshot: snapshot)
                }
            }
        }
    }

    // 解码小文本文件（支持 UTF-8 / 带 BOM 的 UTF-16 / GB18030）
    private static func decodeTextFileForQR(_ data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) {
            let trimmed = utf8.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !trimmed.contains("\0") {
                return trimmed
            }
        }
        // UTF-16 仅在存在 BOM (FF FE / FE FF) 时解码，避免随机二进制误判为 UTF-16
        if data.count >= 2 && ((data[0] == 0xFF && data[1] == 0xFE) || (data[0] == 0xFE && data[1] == 0xFF)),
           let utf16 = String(data: data, encoding: .utf16) {
            let trimmed = utf16.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !trimmed.contains("\0") {
                return trimmed
            }
        }
        if !data.contains(0) {
            let cfEnc = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
            if let gb = String(data: data, encoding: String.Encoding(rawValue: cfEnc)) {
                let trimmed = gb.trimmingCharacters(in: .whitespacesAndNewlines)
                let hasBadControl = trimmed.unicodeScalars.contains { s in
                    s.value < 0x20 && s.value != 0x09 && s.value != 0x0A && s.value != 0x0D
                }
                if !trimmed.isEmpty && !hasBadControl {
                    return trimmed
                }
            }
        }
        return nil
    }

    private static func looksLikeTextFile(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        guard !ext.isEmpty else { return false }
        if ["txt", "md", "markdown", "json", "xml", "csv", "log", "yaml", "yml", "ini", "conf", "url"].contains(ext) {
            return true
        }
        return UTType(filenameExtension: ext)?.conforms(to: .plainText) == true
    }

    func showQRCode(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let urls = selectedURLs(command)
        let primaryText: String
        var alternateContent: String?
        var fallbackHint: String?
        let subtitle: String

        if !urls.isEmpty {
            primaryText = urls.map(\.path).joined(separator: "\n")
            subtitle = urls.count == 1 ? urls[0].lastPathComponent : L10n.t("已选 \(urls.count) 项路径", "\(urls.count) selected paths", lang: lang)
            if urls.count == 1 && !ToolboxCatalog.isDirectoryURL(urls[0]) {
                // 解析符号链接后再检查常规文件及实际大小，防止符号链接指向超大文件触发 OOM
                let resolved = urls[0].resolvingSymlinksInPath()
                if let rv = try? resolved.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                   rv.isRegularFile == true,
                   let size = rv.fileSize,
                   size > 0 {
                    if size <= QRCodeGenerator.maxRecommendedBytes {
                        if let data = try? Data(contentsOf: resolved),
                           let text = Self.decodeTextFileForQR(data) {
                            if text.utf8.count <= QRCodeGenerator.maxRecommendedBytes {
                                alternateContent = text
                            } else {
                                fallbackHint = L10n.t(
                                    "文本内容超出二维码容量上限（\(QRCodeGenerator.maxRecommendedBytes) 字节），已改为显示文件路径。",
                                    "Text file exceeds the \(QRCodeGenerator.maxRecommendedBytes)-byte QR limit; showing file path instead.",
                                    lang: lang
                                )
                            }
                        } else if Self.looksLikeTextFile(resolved) {
                            fallbackHint = L10n.t(
                                "无法以 UTF-8 / UTF-16 / GB18030 读取该文本内容，已显示文件路径。",
                                "Could not decode file text as UTF-8 / UTF-16 / GB18030; showing file path instead.",
                                lang: lang
                            )
                        }
                    } else if Self.looksLikeTextFile(resolved) {
                        fallbackHint = L10n.t(
                            "文本内容超出二维码容量上限（\(QRCodeGenerator.maxRecommendedBytes) 字节），已改为显示文件路径。",
                            "Text file exceeds the \(QRCodeGenerator.maxRecommendedBytes)-byte QR limit; showing file path instead.",
                            lang: lang
                        )
                    }
                }
            }
        } else if let dir = resolveWorkDirectory(command) {
            primaryText = dir.path
            subtitle = dir.lastPathComponent
        } else {
            AppLog.write("转换成二维码失败: 无法确定目标路径")
            showAutomationPermissionAlert(appName: nil, lang: lang)
            return
        }

        AppLog.write("转换成二维码: \(subtitle)")
        QRCodeWindowPresenter.shared.show(
            initialText: primaryText,
            alternateContent: alternateContent,
            title: subtitle,
            fallbackHint: fallbackHint,
            appearance: snapshot.appearance,
            language: lang
        )
    }

    func applyFolderIcon(iconPath: String, command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        guard let image = resolveFolderIconImage(iconPath) else {
            AppLog.write("设置图标失败: 无法读取图标 \(iconPath)")
            showErrorAlert(
                title: L10n.t("设置图标失败", "Set Icon Failed", lang: lang),
                message: L10n.t("找不到指定的图标文件：\n\(iconPath)", "Icon file not found:\n\(iconPath)", lang: lang)
            )
            return
        }
        var failures: [String] = []
        for url in urls {
            let ok = NSWorkspace.shared.setIcon(image, forFile: url.path, options: [])
            if ok {
                NSWorkspace.shared.noteFileSystemChanged(url.path)
                AppLog.write("设置图标: \(url.path) <- \(iconPath)")
            } else {
                AppLog.write("设置图标失败: \(url.path)")
                failures.append(L10n.t("\(url.lastPathComponent)：写入自定义图标失败（请检查权限）", "\(url.lastPathComponent): Failed to write custom icon (check permissions)", lang: lang))
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("设置图标失败", "Set Icon Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已更新图标", "Icon Updated", lang: lang), systemImage: "paintbrush.fill", snapshot: snapshot)
        }
    }

    func clearFolderIcon(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        var failures: [String] = []
        for url in urls {
            let ok = NSWorkspace.shared.setIcon(nil, forFile: url.path, options: [])
            if ok {
                NSWorkspace.shared.noteFileSystemChanged(url.path)
                AppLog.write("删除自定义图标: \(url.path)")
            } else {
                AppLog.write("删除自定义图标失败: \(url.path)")
                failures.append(L10n.t("\(url.lastPathComponent)：还原默认图标失败", "\(url.lastPathComponent): Failed to restore default icon", lang: lang))
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("删除自定义图标失败", "Restore Icon Failed", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已还原默认图标", "Default Icon Restored", lang: lang), systemImage: "arrow.counterclockwise", snapshot: snapshot)
        }
    }

    func resolveFolderIconImage(_ iconPath: String) -> NSImage? {
        if iconPath.hasPrefix("builtin:") {
            let key = String(iconPath.dropFirst("builtin:".count))
            guard let url = Bundle.main.resourceURL?
                .appendingPathComponent("FolderIcons", isDirectory: true)
                .appendingPathComponent("\(key).png") else {
                return nil
            }
            return NSImage(contentsOf: url)
        }
        return NSImage(contentsOfFile: MenuModelBuilder.expandTildePath(iconPath))
    }
}
