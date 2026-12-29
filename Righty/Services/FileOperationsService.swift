import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 文件操作与系统交互

extension AppModel {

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
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        let desktop = URL(fileURLWithPath: ConfigStore.realHomeDirectory).appendingPathComponent("Desktop", isDirectory: true)
        let fm = FileManager.default
        var failures: [String] = []
        for source in urls {
            var isDir: ObjCBool = false
            fm.fileExists(atPath: source.path, isDirectory: &isDir)
            let rawName = source.lastPathComponent
            let linkName = (rawName.isEmpty || rawName == "/") ? L10n.t("根目录", "Root", lang: lang) : rawName
            let dest = uniqueURL(in: desktop, name: linkName, isDirectory: isDir.boolValue)
            do {
                try fm.createSymbolicLink(at: dest, withDestinationURL: source)
                AppLog.write("发送快捷方式到桌面: \(dest.path) -> \(source.path)")
            } catch {
                AppLog.write("发送快捷方式失败: \(source.path) \(error.localizedDescription)")
                failures.append("\(source.lastPathComponent)：\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("发送快捷方式到桌面失败", "Failed to Create Shortcut", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已发送快捷方式到桌面", "Shortcut Created on Desktop", lang: lang), systemImage: "arrow.up.forward.app.fill", snapshot: snapshot)
        }
    }

    func shareViaAirDrop(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        DispatchQueue.main.async {
            guard let service = NSSharingService(named: .sendViaAirDrop) else {
                AppLog.writeAsync("隔空投送: 服务不可用")
                self.showErrorAlert(
                    title: L10n.t("隔空投送不可用", "AirDrop Unavailable", lang: lang),
                    message: L10n.t("当前系统未启用隔空投送服务，请检查蓝牙与 Wi-Fi 状态。", "AirDrop is not available. Check Bluetooth and Wi-Fi settings.", lang: lang)
                )
                return
            }
            AppLog.writeAsync("隔空投送: \(AppLog.summarize(paths: urls.map(\.path)))")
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
            showErrorAlert(title: L10n.t("拷贝路径失败", "Copy Path Failed", lang: snapshot.language), message: L10n.t("无法确定当前访达目录，请确认已允许小右键控制访达。", "Unable to determine active Finder folder. Allow Automation access to Finder.", lang: snapshot.language))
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
        let selectedFolders = selectedURLs(command).filter { MenuModelBuilder.isPlainFolderEntry($0) }
        let targets: [URL]
        if !selectedFolders.isEmpty {
            targets = selectedFolders
        } else if let directory = resolveWorkDirectory(command) {
            targets = [directory]
        } else {
            AppLog.write("添加到常用目录失败: 无法确定目录")
            showErrorAlert(title: L10n.t("添加到常用目录失败", "Failed to Add Favorite", lang: snapshot.language), message: L10n.t("无法确定当前访达目录，请确认已允许小右键控制访达。", "Unable to determine active Finder folder. Allow Automation access to Finder.", lang: snapshot.language))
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
        let fm = FileManager.default
        var failures: [String] = []
        var createdCount = 0
        for url in selectedURLs(command) {
            if ToolboxCatalog.isDirectoryURL(url) { continue }
            let parent = url.deletingLastPathComponent()
            let name = MenuModelBuilder.folderNameFromFileName(url.lastPathComponent, lang: snapshot.language)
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
                failures.append("\(url.lastPathComponent)：\(error.localizedDescription)")
            }
        }
        let lang = snapshot.language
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
                        failures.append("\(childName)：\(error.localizedDescription)")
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
                failures.append("\(folder.lastPathComponent)：\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("解散文件夹失败", "Failed to Dissolve Folder", lang: lang), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(L10n.t("已解散 \(folders.count) 个文件夹", "Dissolved \(folders.count) Folder(s)", lang: lang), systemImage: "folder.badge.minus", snapshot: snapshot)
        }
    }

    private static func isSameVolume(source: URL, destination: URL) -> Bool {
        var stSrc = stat()
        var stDst = stat()
        let srcParent = source.deletingLastPathComponent().path
        return stat(srcParent, &stSrc) == 0
            && stat(destination.path, &stDst) == 0
            && stSrc.st_dev == stDst.st_dev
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
        DispatchQueue.main.async {
            let panel = NSOpenPanel()
            self.applyAppearance(to: panel, mode: snapshot.appearance)
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.canCreateDirectories = true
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

        let destLower = MenuModelBuilder.normalizedPath(destination.path).lowercased()
        var failures: [String] = []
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
            let srcParentLower = MenuModelBuilder.normalizedPath(source.deletingLastPathComponent().path).lowercased()
            if isMove && srcParentLower == destLower {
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
            if !srcIsSymlink && !Self.isSameVolume(source: source, destination: destination) {
                // 跨卷拷贝/移动改用可中断 ditto 写入同卷隐藏暂存目录，再原子改名落盘，杜绝半成品与不可取消阻塞
                let stagingDir = destination.appendingPathComponent(".righty-transfer-\(UUID().uuidString)", isDirectory: true)
                do {
                    try fm.createDirectory(at: stagingDir, withIntermediateDirectories: false)
                } catch {
                    failures.append("\(source.lastPathComponent)：\(error.localizedDescription)")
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
                    AppLog.write("\(actionLabel)跨卷失败: \(source.path) status=\(res.status) out=\(output)")
                    failures.append("\(source.lastPathComponent)：\(output.isEmpty ? L10n.t("跨磁盘复制失败", "Cross-volume copy failed", lang: lang) : output)")
                    continue
                }
                if Shell.isCancelled(taskID: taskID) { return false }
                do {
                    try fm.moveItem(at: stagedTarget, to: target)
                    if isMove {
                        if MenuModelBuilder.isProtectedCriticalPath(source) {
                            failures.append(L10n.t(
                                "已复制到目标目录，但「\(source.lastPathComponent)」属于受保护目录，已保留原目录",
                                "Copied to destination, but \"\(source.lastPathComponent)\" is a protected folder and was kept",
                                lang: lang
                            ))
                        } else {
                            try fm.removeItem(at: source)
                        }
                    }
                    AppLog.write("\(actionLabel)(跨卷): \(source.path) -> \(target.path)")
                } catch {
                    AppLog.write("\(actionLabel)跨卷落盘失败: \(source.path) \(error.localizedDescription)")
                    failures.append("\(source.lastPathComponent)：\(error.localizedDescription)")
                }
            } else {
                do {
                    if isMove {
                        try fm.moveItem(at: source, to: target)
                    } else {
                        try fm.copyItem(at: source, to: target)
                    }
                    AppLog.write("\(actionLabel): \(source.path) -> \(target.path)")
                } catch {
                    AppLog.write("\(actionLabel)失败: \(source.path) \(error.localizedDescription)")
                    failures.append("\(source.lastPathComponent)：\(error.localizedDescription)")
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
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            let msg = isMove
                ? L10n.t("已移动 \(urls.count) 项", "Moved \(urls.count) item(s)", lang: lang)
                : L10n.t("已复制 \(urls.count) 项", "Copied \(urls.count) item(s)", lang: lang)
            showHUD(msg, systemImage: isMove ? "arrow.right.doc.on.clipboard" : "doc.on.doc.fill", snapshot: snapshot)
            return true
        }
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
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }

        // 先还原上一次未粘贴就被新剪切覆盖的隐藏文件（仅还原由小右键隐藏的子集）
        if let prev = CutClipboardStore.load() {
            let prevHidden = prev.effectiveHiddenPaths.filter { ConfigStore.entryExists(atPath: $0) }
            if !prevHidden.isEmpty {
                _ = setHiddenFlag(false, paths: prevHidden)
            }
        }

        let paths = urls.map(\.path)
        let shouldHide = snapshot.hideFilesWhenCutting
        let pathsToHide = shouldHide ? paths.filter { !MenuModelBuilder.isHiddenEntry(atPath: $0) } : []
        if !pathsToHide.isEmpty {
            _ = setHiddenFlag(true, paths: pathsToHide)
        }

        let changeCount: Int = DispatchQueue.main.sync {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects(urls.map { $0 as NSURL })
            pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType("com.dzwin.righty.cut"))
            return pasteboard.changeCount
        }
        CutClipboardStore.save(
            paths: paths,
            pasteboardChangeCount: changeCount,
            hiddenByCut: !pathsToHide.isEmpty,
            hiddenPaths: pathsToHide
        )
        if !pathsToHide.isEmpty {
            startCutHiddenMonitorIfNeeded()
        } else {
            stopCutHiddenMonitor()
        }
        showHUD(
            L10n.t("已剪切 \(paths.count) 项", "Cut \(paths.count) item(s)", lang: snapshot.language),
            systemImage: "scissors",
            snapshot: snapshot
        )
        AppLog.write("剪切: \(AppLog.summarize(paths: paths)) hide=\(!pathsToHide.isEmpty) hiddenCount=\(pathsToHide.count) changeCount=\(changeCount)")
    }

    func pasteCutFiles(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let changeCount: Int = DispatchQueue.main.sync { NSPasteboard.general.changeCount }
        guard let state = CutClipboardStore.activeState(currentPasteboardChangeCount: changeCount) else {
            if let abandoned = CutClipboardStore.abandonedHiddenState(currentPasteboardChangeCount: changeCount) {
                let errors = setHiddenFlag(false, paths: abandoned.paths)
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
            showErrorAlert(
                title: L10n.t("粘贴失败", "Paste Failed", lang: lang),
                message: L10n.t("无法确定当前访达目录，请确认已允许小右键控制访达。", "Unable to determine active Finder folder. Allow Righty to control Finder in Automation settings.", lang: lang)
            )
            return
        }

        let urls = state.paths.map { URL(fileURLWithPath: $0) }
        let destLower = MenuModelBuilder.normalizedPath(destination.path).lowercased()
        let allInSameDir = urls.allSatisfy {
            MenuModelBuilder.normalizedPath($0.deletingLastPathComponent().path).lowercased() == destLower
        }
        let hiddenToRestore = state.effectiveHiddenPaths
        if allInSameDir {
            if !hiddenToRestore.isEmpty {
                _ = setHiddenFlag(false, paths: hiddenToRestore)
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
                _ = self.setHiddenFlag(false, paths: hiddenToRestore)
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
                alert.addButton(withTitle: L10n.t("彻底删除", "Delete Permanently", lang: lang))
                alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
                if let first = alert.buttons.first {
                    first.hasDestructiveAction = true
                }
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
                    do {
                        try fm.removeItem(at: url)
                        AppLog.write("彻底删除: \(url.path)")
                    } catch {
                        AppLog.write("彻底删除失败: \(url.path) \(error.localizedDescription)")
                        failures.append("\(url.lastPathComponent)：\(error.localizedDescription)")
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
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        var failures: [String] = []
        for (idx, url) in urls.enumerated() {
            if Shell.isCancelled(taskID: taskID) { return }
            // BSD chmod 要求 -- 放在 mode (u+w) 之前，否则会把 -- 当作文件名报错
            let result = Shell.run("/bin/chmod", ["-R", "--", "u+w", url.path], timeout: 60, lang: lang, taskID: taskID)
            if result.cancelled || Shell.isCancelled(taskID: taskID) { return }
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("授予写权限: \(url.path) status=\(result.status) out=\(output)")
            if result.status != 0 {
                failures.append("\(url.lastPathComponent)：\(output.isEmpty ? L10n.t("权限不足", "Permission denied", lang: lang) : output)")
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
            showErrorAlert(title: L10n.t("\(hidden ? "隐藏" : "取消隐藏")失败", hidden ? "Hide Failed" : "Unhide Failed", lang: lang), message: L10n.t("无法确定当前访达目录，请确认已允许小右键控制访达。", "Unable to determine active Finder folder.", lang: lang))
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
            let paths = names
                .filter { !Self.systemMetadataFileNames.contains($0) }
                .map { directory.appendingPathComponent($0).path }
            if paths.isEmpty {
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
                    alert.addButton(withTitle: L10n.t("隐藏全部", "Hide All", lang: lang))
                    alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
                    if let first = alert.buttons.first { first.hasDestructiveAction = true }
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
            showErrorAlert(
                title: L10n.t("锁定/取消锁定失败", "Lock / Unlock Failed", lang: lang),
                message: L10n.t("无法确定目标文件或目录，请确认已允许小右键控制访达。", "Unable to determine target file or folder. Allow Righty to control Finder in Automation settings.", lang: lang)
            )
            return
        }
        let allLocked = targets.allSatisfy {
            MenuModelBuilder.isLockedEntry(atPath: $0.path)
        }
        setLocked(!allLocked, targets: targets, snapshot: snapshot)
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
        let urls = selectedURLs(command).filter { MenuModelBuilder.isFileWithExtensionEntry($0) }
        guard !urls.isEmpty else {
            AppLog.write("隐藏/显示扩展名: 没有选中文件")
            return
        }
        let allHidden = urls.allSatisfy {
            (try? $0.resourceValues(forKeys: [.hasHiddenExtensionKey]).hasHiddenExtension) == true
        }
        let targetHidden = !allHidden
        var failures: [String] = []
        for var url in urls {
            do {
                var values = URLResourceValues()
                values.hasHiddenExtension = targetHidden
                try url.setResourceValues(values)
                AppLog.write("\(targetHidden ? "隐藏" : "显示")扩展名: \(url.path)")
            } catch {
                AppLog.write("切换扩展名显示失败: \(url.path) \(error.localizedDescription)")
                failures.append("\(url.lastPathComponent)：\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: L10n.t("切换文件扩展名失败", "Toggle Extension Failed", lang: snapshot.language), message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(
                targetHidden
                    ? L10n.t("已隐藏扩展名", "Extensions Hidden", lang: snapshot.language)
                    : L10n.t("已显示扩展名", "Extensions Shown", lang: snapshot.language),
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
                alert.messageText = L10n.t("此类文档暂不支持直接静默打印", "Direct Silent Printing Unavailable", lang: lang)
                let names = unsupported.prefix(5).map(\.lastPathComponent).joined(separator: "\n")
                let more = unsupported.count > 5 ? "\n…" : ""
                alert.informativeText = L10n.t(
                    "系统命令行打印（lpr）仅支持 PDF、图片和纯文本。直接打印 Word / Excel / PPT / Pages 等富文本文档可能导致输出乱码。\n\n\(names)\(more)\n\n是否改用默认应用打开后按 ⌘P 打印？",
                    "System lpr only renders PDF, images, and plain text directly. Sending Office/iWork documents directly can print raw garbage.\n\n\(names)\(more)\n\nOpen with the default app to print via ⌘P instead?",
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
                    "\n\n已自动跳过不支持直接静默打印的办公文档：\(skippedNames)",
                    "\n\nSkipped Office/rich document(s) that require app printing: \(skippedNames)",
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
            alert.messageText = L10n.t("检测到 \(proposals.count) 项可修复的乱码文件名", "Found \(proposals.count) garbled filename(s) to fix", lang: lang)
            var lines = proposals.prefix(10).map { "\($0.originalName)  →  \($0.proposedName)（\($0.detectedEncoding)）" }
            if proposals.count > 10 {
                lines.append(L10n.t("…另有 \(proposals.count - 10) 项", "…and \(proposals.count - 10) more", lang: lang))
            }
            alert.informativeText = lines.joined(separator: "\n")
            alert.addButton(withTitle: L10n.t("确认修复", "Rename", lang: lang))
            alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else {
                AppLog.writeAsync("修复乱码文件名: 用户取消")
                return
            }

            self.commandQueue.async {
                let fm = FileManager.default
                var failures: [String] = []
                // 按路径深度倒序重命名（先子项后父目录），避免先改父目录导致子项路径失效
                let ordered = proposals.sorted {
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
                        failures.append("\(item.originalName)：\(error.localizedDescription)")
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

    func showQRCode(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let urls = selectedURLs(command)
        let primaryText: String
        var alternateContent: String?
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
                   size > 0 && size <= 2900,
                   let data = try? Data(contentsOf: resolved),
                   let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !text.isEmpty,
                   !text.contains("\0") {
                    alternateContent = text
                }
            }
        } else if let dir = resolveWorkDirectory(command) {
            primaryText = dir.path
            subtitle = dir.lastPathComponent
        } else {
            AppLog.write("转换成二维码失败: 无法确定目标路径")
            showErrorAlert(
                title: L10n.t("生成二维码失败", "QR Code Failed", lang: lang),
                message: L10n.t("无法确定当前访达目录，请确认已允许小右键控制访达。", "Unable to determine active Finder folder. Allow Righty to control Finder in Automation settings.", lang: lang)
            )
            return
        }

        AppLog.write("转换成二维码: \(subtitle)")
        QRCodeWindowPresenter.shared.show(
            initialText: primaryText,
            alternateContent: alternateContent,
            title: subtitle,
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
        return NSImage(contentsOfFile: iconPath)
    }
}
