import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 文件操作与系统交互

extension AppModel {

    // MARK: - 文件信息

    private func quickFolderSizeSummary(for directory: URL, maxItems: Int = 3000) -> String {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: []
        ) else {
            return "—"
        }
        var totalBytes: Int64 = 0
        var count = 0
        var truncated = false
        for case let fileURL as URL in enumerator {
            count += 1
            if count > maxItems {
                truncated = true
                break
            }
            if let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
               values.isRegularFile == true,
               let size = values.fileSize {
                totalBytes += Int64(size)
            }
        }
        let bcf = ByteCountFormatter()
        let sizeText = bcf.string(fromByteCount: totalBytes)
        return truncated ? "约 \(sizeText)+（超过 \(maxItems) 项）" : "\(sizeText)（\(count) 项）"
    }

    private func imagePixelDimensions(for url: URL) -> String? {
        guard ToolboxCatalog.isImageURL(url),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int else {
            return nil
        }
        return "\(w) × \(h) px"
    }

    func showFileInfo(_ command: PendingCommand, snapshot: RightyConfig) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else {
            AppLog.write("文件信息: 没有选中项")
            return
        }
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        let bcf = ByteCountFormatter()
        var blocks: [String] = []
        for url in urls.prefix(5) {
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            let fileType = attrs?[.type] as? FileAttributeType
            let isSymlink = fileType == .typeSymbolicLink
            let isPackage = (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) == true
            let isDir = fileType == .typeDirectory && !isPackage
            let sizeStr: String
            if isSymlink {
                let target = (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) ?? "未知目标"
                sizeStr = "指向 → \(target)"
            } else if isDir || isPackage {
                sizeStr = quickFolderSizeSummary(for: url)
            } else {
                sizeStr = (attrs?[.size] as? NSNumber).map { bcf.string(fromByteCount: $0.int64Value) } ?? "-"
            }
            let kind: String
            if isSymlink {
                kind = "符号链接"
            } else if isPackage {
                kind = UTType(filenameExtension: url.pathExtension)?.localizedDescription ?? "包"
            } else if isDir {
                kind = "文件夹"
            } else {
                kind = UTType(filenameExtension: url.pathExtension)?.localizedDescription ?? "文件"
            }
            let modified = (attrs?[.modificationDate] as? Date).map { df.string(from: $0) } ?? "-"
            let created = (attrs?[.creationDate] as? Date).map { df.string(from: $0) } ?? "-"
            let hidden = (try? url.resourceValues(forKeys: [.isHiddenKey]).isHidden) ?? false
            let locked = MenuModelBuilder.isLockedEntry(atPath: url.path)
            var lines = [
                url.lastPathComponent,
                "类型：\(kind)",
                "大小：\(sizeStr)",
            ]
            if let dim = imagePixelDimensions(for: url) {
                lines.append("尺寸：\(dim)")
            }
            lines += [
                "修改：\(modified)",
                "创建：\(created)",
                "状态：\(hidden ? "已隐藏" : "正常") · \(locked ? "已锁定" : "未锁定")",
                "路径：\(url.path)",
            ]
            blocks.append(lines.joined(separator: "\n"))
        }
        if urls.count > 5 {
            blocks.append("…另有 \(urls.count - 5) 项")
        }
        let text = blocks.joined(separator: "\n\n")
        AppLog.write("文件信息: \(AppLog.summarize(paths: urls.map(\.path)))")
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "文件信息"
            alert.informativeText = text
            alert.addButton(withTitle: "好")
            alert.addButton(withTitle: "拷贝信息")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertSecondButtonReturn {
                self.writePasteboardString(text)
                self.playCompletionSoundIfEnabled(snapshot: snapshot)
            }
        }
    }

    // MARK: - 快捷方式 / 隔空投送 / 拷贝名称与路径 / 常用目录

    func makeDesktopShortcuts(_ command: PendingCommand, snapshot: RightyConfig) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        let desktop = URL(fileURLWithPath: ConfigStore.realHomeDirectory).appendingPathComponent("Desktop", isDirectory: true)
        let fm = FileManager.default
        var failures: [String] = []
        for source in urls {
            var isDir: ObjCBool = false
            fm.fileExists(atPath: source.path, isDirectory: &isDir)
            let dest = uniqueURL(in: desktop, name: source.lastPathComponent, isDirectory: isDir.boolValue)
            do {
                try fm.createSymbolicLink(at: dest, withDestinationURL: source)
                AppLog.write("发送快捷方式到桌面: \(dest.path) -> \(source.path)")
            } catch {
                AppLog.write("发送快捷方式失败: \(source.path) \(error.localizedDescription)")
                failures.append("\(source.lastPathComponent)：\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: "发送快捷方式到桌面失败", message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
        }
    }

    func shareViaAirDrop(_ command: PendingCommand) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        DispatchQueue.main.async {
            guard let service = NSSharingService(named: .sendViaAirDrop) else {
                AppLog.writeAsync("隔空投送: 服务不可用")
                self.showErrorAlert(title: "隔空投送不可用", message: "当前系统未启用隔空投送服务，请检查蓝牙与 Wi-Fi 状态。")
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
        AppLog.write("拷贝名称: \(AppLog.summarize(paths: names))")
    }

    func copyPath(_ command: PendingCommand, snapshot: RightyConfig) {
        var paths = (command.selectedPaths ?? []).filter { !$0.isEmpty }
        if paths.isEmpty, let directory = resolveWorkDirectory(command) {
            paths = [directory.path]
        }
        guard !paths.isEmpty else {
            AppLog.write("拷贝路径失败: 无目标")
            showErrorAlert(title: "拷贝路径失败", message: "无法确定当前访达目录，请确认已允许小右键控制访达。")
            return
        }
        if snapshot.copyRealPath {
            paths = paths.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
        }
        writePasteboardString(paths.joined(separator: "\n"))
        playCompletionSoundIfEnabled(snapshot: snapshot)
        AppLog.write("拷贝路径(real=\(snapshot.copyRealPath)): \(AppLog.summarize(paths: paths))")
    }

    func addCommonDirectory(_ command: PendingCommand, snapshot: RightyConfig) {
        guard let directory = resolveWorkDirectory(command) else {
            AppLog.write("添加到常用目录失败: 无法确定目录")
            showErrorAlert(title: "添加到常用目录失败", message: "无法确定当前访达目录，请确认已允许小右键控制访达。")
            return
        }
        let path = directory.path
        let normalizedKey = MenuModelBuilder.normalizedPath(path).lowercased()
        let name = directory.lastPathComponent
        DispatchQueue.main.async {
            if self.config.commonDirs.contains(where: { MenuModelBuilder.normalizedPath($0.path).lowercased() == normalizedKey }) {
                AppLog.writeAsync("添加到常用目录: 已存在 \(path)")
                self.beep()
                return
            }
            self.config.commonDirs.append(CommonDir(name: name.isEmpty ? path : name, path: path))
            self.playCompletionSoundIfEnabled(snapshot: snapshot)
            AppLog.writeAsync("添加到常用目录: \(path)")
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
            let base = url.deletingPathExtension().lastPathComponent
            let name = base.isEmpty ? url.lastPathComponent : base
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
        if !failures.isEmpty {
            showErrorAlert(title: "根据文件名新建文件夹失败", message: failures.prefix(5).joined(separator: "\n"))
        } else if createdCount > 0 {
            playCompletionSoundIfEnabled(snapshot: snapshot)
        }
    }

    func dissolveFolders(_ command: PendingCommand, snapshot: RightyConfig) {
        let folders = selectedURLs(command).filter { MenuModelBuilder.isPlainFolderEntry($0) }
        guard !folders.isEmpty else {
            AppLog.write("解散文件夹: 没有选中普通文件夹")
            return
        }
        let fm = FileManager.default
        var failures: [String] = []
        for folder in folders {
            if MenuModelBuilder.isProtectedCriticalPath(folder) {
                failures.append("\(folder.lastPathComponent)：系统目录、卷宗或用户主目录不允许解散")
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
                    let rv = try? child.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                    let childIsDir = rv?.isDirectory == true
                    let childIsPkg = rv?.isPackage == true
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
            showErrorAlert(title: "解散文件夹失败", message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
        }
    }

    func transferFiles(isMove: Bool, destinationPath: String?, command: PendingCommand, snapshot: RightyConfig) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }

        if let destinationPath, !destinationPath.isEmpty {
            let expanded = MenuModelBuilder.expandTildePath(destinationPath)
            _ = performTransfer(urls: urls, to: URL(fileURLWithPath: expanded, isDirectory: true), isMove: isMove, snapshot: snapshot)
            return
        }

        DispatchQueue.main.async {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.canCreateDirectories = true
            panel.title = isMove ? "移动文件到" : "复制文件到"
            panel.prompt = isMove ? "移动到此处" : "复制到此处"
            NSApp.activate(ignoringOtherApps: true)
            guard panel.runModal() == .OK, let destDir = panel.url else {
                AppLog.write("\(isMove ? "移动" : "复制")文件到: 已取消")
                return
            }
            self.commandQueue.async {
                _ = self.performTransfer(urls: urls, to: destDir, isMove: isMove, snapshot: snapshot)
            }
        }
    }

    @discardableResult
    func performTransfer(urls: [URL], to destination: URL, isMove: Bool, snapshot: RightyConfig) -> Bool {
        let actionLabel = isMove ? "移动文件到" : "复制文件到"
        let fm = FileManager.default
        var isDestDir: ObjCBool = false
        guard fm.fileExists(atPath: destination.path, isDirectory: &isDestDir), isDestDir.boolValue else {
            AppLog.write("\(actionLabel)失败: 目标目录不存在 \(destination.path)")
            showErrorAlert(title: "\(actionLabel)失败", message: "目标目录不存在或外置磁盘尚未挂载：\n\(destination.path)")
            return false
        }

        let destResolved = destination.resolvingSymlinksInPath().standardizedFileURL.path
        let destLower = destResolved.lowercased()
        var failures: [String] = []
        for source in urls {
            let srcResolved = source.resolvingSymlinksInPath().standardizedFileURL.path
            let srcLower = srcResolved.lowercased()
            if destLower == srcLower || destLower.hasPrefix(srcLower + "/") {
                failures.append("\(source.lastPathComponent)：不能\(isMove ? "移动" : "复制")到自身或其子目录内")
                continue
            }
            let srcParentLower = source.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path.lowercased()
            if isMove && srcParentLower == destLower {
                continue
            }
            let rv = try? source.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .isPackageKey])
            let srcIsSymlink = rv?.isSymbolicLink == true
            let srcIsDir = !srcIsSymlink && rv?.isDirectory == true
            let srcIsPkg = !srcIsSymlink && rv?.isPackage == true
            let target = uniqueURL(
                in: destination,
                name: source.lastPathComponent,
                isDirectory: srcIsDir,
                preservePackageExtension: srcIsPkg
            )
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
        if !failures.isEmpty {
            showErrorAlert(title: "\(actionLabel)失败", message: failures.prefix(5).joined(separator: "\n"))
            return false
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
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

        // 先还原上一次未粘贴就被新剪切覆盖的隐藏文件
        if let prev = CutClipboardStore.load(), prev.hiddenByCut {
            let prevExisting = prev.paths.filter { ConfigStore.entryExists(atPath: $0) }
            if !prevExisting.isEmpty {
                _ = setHiddenFlag(false, paths: prevExisting)
            }
        }

        let paths = urls.map(\.path)
        let shouldHide = snapshot.hideFilesWhenCutting
        if shouldHide {
            _ = setHiddenFlag(true, paths: paths)
        }

        let changeCount: Int = DispatchQueue.main.sync {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects(urls.map { $0 as NSURL })
            pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType("com.dzwin.righty.cut"))
            return pasteboard.changeCount
        }
        CutClipboardStore.save(paths: paths, pasteboardChangeCount: changeCount, hiddenByCut: shouldHide)
        if shouldHide {
            startCutHiddenMonitorIfNeeded()
        } else {
            stopCutHiddenMonitor()
        }
        AppLog.write("剪切: \(AppLog.summarize(paths: paths)) hide=\(shouldHide) changeCount=\(changeCount)")
    }

    func pasteCutFiles(_ command: PendingCommand, snapshot: RightyConfig) {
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
            showErrorAlert(title: "无法粘贴", message: "当前没有待移动的剪切项目（可能已被新复制的内容覆盖或原文件已移除）。")
            return
        }
        guard let destination = resolveWorkDirectory(command) else {
            AppLog.write("粘贴剪切项失败: 无法确定目标目录")
            showErrorAlert(title: "粘贴失败", message: "无法确定当前访达目录，请确认已允许小右键控制访达。")
            return
        }

        let urls = state.paths.map { URL(fileURLWithPath: $0) }
        if state.hiddenByCut {
            _ = setHiddenFlag(false, paths: state.paths)
        }
        let succeeded = performTransfer(urls: urls, to: destination, isMove: true, snapshot: snapshot)
        if succeeded {
            CutClipboardStore.clear()
            stopCutHiddenMonitor()
            DispatchQueue.main.async {
                if NSPasteboard.general.changeCount == changeCount {
                    NSPasteboard.general.clearContents()
                }
            }
        } else {
            // 移动失败时保留剪切状态以便用户改贴到其他目录；原文件已恢复可见，因此同步标记 hiddenByCut = false
            let remaining = state.paths.filter { ConfigStore.entryExists(atPath: $0) }
            if remaining.isEmpty {
                CutClipboardStore.clear()
            } else {
                CutClipboardStore.save(paths: remaining, pasteboardChangeCount: changeCount, hiddenByCut: false)
            }
            stopCutHiddenMonitor()
        }
    }

    // MARK: - 删除 / 权限 / 隐藏 / 锁定 / 扩展名

    func confirmAndDelete(_ command: PendingCommand, snapshot: RightyConfig) {
        let all = selectedURLs(command)
        guard !all.isEmpty else { return }
        var blocked: [URL] = []
        var urls: [URL] = []
        for url in all {
            if MenuModelBuilder.isProtectedCriticalPath(url) {
                blocked.append(url)
            } else {
                urls.append(url)
            }
        }
        let blockedSummary: String = {
            let names = blocked.prefix(3).map { $0.lastPathComponent.isEmpty ? $0.path : $0.lastPathComponent }.joined(separator: "、")
            return blocked.count > 3 ? "\(names) 等 \(blocked.count) 项" : names
        }()
        if !blocked.isEmpty {
            AppLog.write("彻底删除已拦截受保护目录: \(AppLog.summarize(paths: blocked.map(\.path)))")
            if urls.isEmpty {
                showErrorAlert(title: "无法彻底删除", message: "系统根目录、卷宗、系统关键目录或用户主目录不允许彻底删除：\n\(blockedSummary)")
                return
            }
        }
        DispatchQueue.main.async {
            if snapshot.confirmPermanentDelete {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "彻底删除 \(urls.count) 项？"
                var text = urls.prefix(5).map(\.lastPathComponent).joined(separator: "\n")
                if urls.count > 5 { text += "\n…" }
                if !blocked.isEmpty {
                    text += "\n\n已自动跳过受保护目录（系统关键目录/卷宗/主目录）：\n\(blockedSummary)"
                }
                alert.informativeText = text + "\n\n删除后不进入废纸篓，无法恢复。"
                alert.addButton(withTitle: "彻底删除")
                alert.addButton(withTitle: "取消")
                if let first = alert.buttons.first {
                    first.hasDestructiveAction = true
                }
                NSApp.activate(ignoringOtherApps: true)
                guard alert.runModal() == .alertFirstButtonReturn else {
                    AppLog.writeAsync("彻底删除: 已取消")
                    return
                }
            }
            self.commandQueue.async {
                let fm = FileManager.default
                var failures: [String] = []
                for url in urls {
                    do {
                        try fm.removeItem(at: url)
                        AppLog.write("彻底删除: \(url.path)")
                    } catch {
                        AppLog.write("彻底删除失败: \(url.path) \(error.localizedDescription)")
                        failures.append("\(url.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                if !failures.isEmpty {
                    var message = failures.prefix(5).joined(separator: "\n")
                    if !blocked.isEmpty && !snapshot.confirmPermanentDelete {
                        message += "\n\n另已自动跳过受保护目录：\(blockedSummary)"
                    }
                    self.showErrorAlert(title: "部分项目彻底删除失败", message: message)
                } else if !blocked.isEmpty && !snapshot.confirmPermanentDelete {
                    self.showErrorAlert(
                        title: "已跳过受保护目录",
                        message: "已彻底删除其余 \(urls.count) 项。\n以下系统关键目录、卷宗或用户主目录不允许彻底删除，已自动跳过：\n\(blockedSummary)"
                    )
                } else {
                    self.playCompletionSoundIfEnabled(snapshot: snapshot)
                }
            }
        }
    }

    func grantWritePermission(_ command: PendingCommand, snapshot: RightyConfig) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        var failures: [String] = []
        for url in urls {
            let result = Shell.run("/bin/chmod", ["-R", "u+w", "--", url.path], timeout: 60)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("授予写权限: \(url.path) status=\(result.status) out=\(output)")
            if result.status != 0 {
                failures.append("\(url.lastPathComponent)：\(output.isEmpty ? "权限不足" : output)")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: "授予写入权限失败", message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
        }
    }

    func setSelectedHidden(_ hidden: Bool, command: PendingCommand, snapshot: RightyConfig) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        let errors = setHiddenFlag(hidden, paths: urls.map(\.path))
        AppLog.write("\(hidden ? "隐藏" : "取消隐藏")已选文件: \(AppLog.summarize(paths: urls.map(\.path)))")
        if !errors.isEmpty {
            showErrorAlert(title: "\(hidden ? "隐藏" : "取消隐藏")失败", message: errors.prefix(3).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
        }
    }

    private static let systemMetadataFileNames: Set<String> = [
        "Icon\r", ".DS_Store", ".localized", ".Spotlight-V100",
        ".fseventsd", ".Trashes", ".DocumentRevisions-V100",
    ]

    func setAllHidden(_ hidden: Bool, command: PendingCommand, snapshot: RightyConfig) {
        guard let directory = resolveContainingDirectory(command) else {
            AppLog.write("\(hidden ? "隐藏" : "取消隐藏")所有文件失败: 无法确定目录")
            showErrorAlert(title: "\(hidden ? "隐藏" : "取消隐藏")失败", message: "无法确定当前访达目录，请确认已允许小右键控制访达。")
            return
        }
        do {
            let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            // 跳过 Icon\r 等系统隐藏文件，避免取消隐藏后在访达里冒出 Icon?
            let paths = names
                .filter { !Self.systemMetadataFileNames.contains($0) }
                .map { directory.appendingPathComponent($0).path }
            let errors = setHiddenFlag(hidden, paths: paths)
            AppLog.write("\(hidden ? "隐藏" : "取消隐藏")所有文件: dir=\(directory.path) count=\(paths.count)")
            if !errors.isEmpty {
                showErrorAlert(title: "\(hidden ? "隐藏" : "取消隐藏")部分项目失败", message: errors.prefix(3).joined(separator: "\n"))
            } else {
                playCompletionSoundIfEnabled(snapshot: snapshot)
            }
        } catch {
            AppLog.write("\(hidden ? "隐藏" : "取消隐藏")所有文件失败: \(directory.path) \(error.localizedDescription)")
            showErrorAlert(title: "\(hidden ? "隐藏" : "取消隐藏")失败", message: error.localizedDescription)
        }
    }

    func setHiddenFlag(_ hidden: Bool, paths: [String]) -> [String] {
        guard !paths.isEmpty else { return [] }
        let flag = hidden ? "hidden" : "nohidden"
        var errors: [String] = []
        var index = 0
        while index < paths.count {
            let end = min(index + 100, paths.count)
            let chunk = Array(paths[index..<end])
            // BSD chflags 要求 -- 在 flag 之前，-h 表示不跟随符号链接
            let result = Shell.run("/usr/bin/chflags", ["-h", "--", flag] + chunk, timeout: 30)
            if result.status != 0 {
                let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                errors.append(output.isEmpty ? "chflags \(flag) 失败（错误码 \(result.status)）" : output)
            }
            index = end
        }
        return errors
    }

    func toggleLock(_ command: PendingCommand, snapshot: RightyConfig) {
        var targets = selectedURLs(command)
        if targets.isEmpty, let dir = resolveWorkDirectory(command) {
            targets = [dir]
        }
        guard !targets.isEmpty else {
            AppLog.write("锁定/取消锁定失败: 无目标路径")
            showErrorAlert(title: "锁定/取消锁定失败", message: "无法确定目标文件或目录，请确认已允许小右键控制访达。")
            return
        }
        let allLocked = targets.allSatisfy {
            MenuModelBuilder.isLockedEntry(atPath: $0.path)
        }
        setLocked(!allLocked, targets: targets, snapshot: snapshot)
    }

    func setLocked(_ locked: Bool, targets: [URL], snapshot: RightyConfig) {
        guard !targets.isEmpty else { return }
        let flag = locked ? "uchg" : "nouchg"
        let paths = targets.map(\.path)
        var errors: [String] = []
        var index = 0
        while index < paths.count {
            let end = min(index + 100, paths.count)
            let chunk = Array(paths[index..<end])
            let result = Shell.run("/usr/bin/chflags", ["-h", "--", flag] + chunk, timeout: 30)
            if result.status != 0 {
                let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                errors.append(output.isEmpty ? "chflags \(flag) 失败（错误码 \(result.status)）" : output)
            }
            index = end
        }
        AppLog.write("\(locked ? "锁定" : "取消锁定"): \(AppLog.summarize(paths: paths)) errors=\(errors.count)")
        if !errors.isEmpty {
            showErrorAlert(title: "\(locked ? "锁定" : "取消锁定")失败", message: errors.prefix(3).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
        }
    }

    func toggleFileExtensions(_ command: PendingCommand, snapshot: RightyConfig) {
        let urls = selectedURLs(command).filter { !ToolboxCatalog.isDirectoryURL($0) }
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
            showErrorAlert(title: "切换文件扩展名失败", message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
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
                self.showErrorAlert(title: "设置为墙纸失败", message: failures.first ?? "无法更新桌面壁纸")
            } else {
                self.playCompletionSoundIfEnabled(snapshot: snapshot)
            }
        }
    }

    func printSelectedFiles(_ command: PendingCommand) {
        let files = selectedURLs(command).filter { !ToolboxCatalog.isDirectoryURL($0) }
        guard !files.isEmpty else {
            AppLog.write("打印文件: 没有选中可打印的文件")
            showErrorAlert(title: "无法打印", message: "请选择文件后再执行打印操作。")
            return
        }
        // 使用 -- 分隔选项与文件路径，避免以 - 开头的文件名被误判为参数
        let result = Shell.run("/usr/bin/lpr", ["--"] + files.map(\.path), timeout: 30)
        let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        AppLog.write("打印文件: \(AppLog.summarize(paths: files.map(\.path))) status=\(result.status) out=\(output)")
        if result.status != 0 {
            showErrorAlert(title: "打印失败", message: output.isEmpty ? "请检查系统设置中是否已配置默认打印机。" : output)
        }
    }

    func fixGarbledFilenames(_ command: PendingCommand, snapshot: RightyConfig) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        let proposals = GarbledNameFixer.propose(for: urls)
        guard !proposals.isEmpty else {
            AppLog.write("修复乱码文件名: 未检测到乱码 \(AppLog.summarize(paths: urls.map(\.lastPathComponent)))")
            showErrorAlert(title: "未检测到乱码文件名", message: "所选项目已是正常字符编码，或暂不支持该编码的自动还原。")
            return
        }

        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.alertStyle = .informational
            alert.messageText = "检测到 \(proposals.count) 项可修复的乱码文件名"
            var lines = proposals.prefix(10).map { "\($0.originalName)  →  \($0.proposedName)（\($0.detectedEncoding)）" }
            if proposals.count > 10 {
                lines.append("…另有 \(proposals.count - 10) 项")
            }
            alert.informativeText = lines.joined(separator: "\n")
            alert.addButton(withTitle: "确认修复")
            alert.addButton(withTitle: "取消")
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
                    self.showErrorAlert(title: "部分文件名修复失败", message: failures.prefix(5).joined(separator: "\n"))
                } else {
                    self.playCompletionSoundIfEnabled(snapshot: snapshot)
                }
            }
        }
    }

    func showQRCode(_ command: PendingCommand, snapshot: RightyConfig) {
        let urls = selectedURLs(command)
        let primaryText: String
        var alternateContent: String?
        let subtitle: String

        if !urls.isEmpty {
            primaryText = urls.map(\.path).joined(separator: "\n")
            subtitle = urls.count == 1 ? urls[0].lastPathComponent : "已选 \(urls.count) 项路径"
            if urls.count == 1 && !ToolboxCatalog.isDirectoryURL(urls[0]) {
                // 解析符号链接后再检查常规文件及实际大小，防止符号链接指向超大文件触发 OOM
                let resolved = urls[0].resolvingSymlinksInPath()
                if let rv = try? resolved.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                   rv.isRegularFile == true,
                   let size = rv.fileSize,
                   size > 0 && size <= 2900,
                   let data = try? Data(contentsOf: resolved),
                   let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !text.isEmpty {
                    alternateContent = text
                }
            }
        } else if let dir = resolveWorkDirectory(command) {
            primaryText = dir.path
            subtitle = dir.lastPathComponent
        } else {
            AppLog.write("转换成二维码失败: 无法确定目标路径")
            showErrorAlert(title: "生成二维码失败", message: "无法确定当前访达目录，请确认已允许小右键控制访达。")
            return
        }

        AppLog.write("转换成二维码: \(subtitle)")
        QRCodeWindowPresenter.shared.show(
            initialText: primaryText,
            alternateContent: alternateContent,
            title: subtitle,
            appearance: snapshot.appearance
        )
    }

    func applyFolderIcon(iconPath: String, command: PendingCommand, snapshot: RightyConfig) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        guard let image = resolveFolderIconImage(iconPath) else {
            AppLog.write("设置图标失败: 无法读取图标 \(iconPath)")
            showErrorAlert(title: "设置图标失败", message: "找不到指定的图标文件：\n\(iconPath)")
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
                failures.append("\(url.lastPathComponent)：写入自定义图标失败（请检查权限）")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: "设置图标失败", message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
        }
    }

    func clearFolderIcon(_ command: PendingCommand, snapshot: RightyConfig) {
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
                failures.append("\(url.lastPathComponent)：还原默认图标失败")
            }
        }
        if !failures.isEmpty {
            showErrorAlert(title: "删除自定义图标失败", message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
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
