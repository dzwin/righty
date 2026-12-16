import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class AppModel: ObservableObject {
    @Published var config: RightyConfig {
        didSet { ConfigStore.save(config) }
    }
    @Published var extensionState: String = "已启用"
    @Published var lastMessage: String = ""

    // 扩展的启用状态由 App 自己记住。macOS 15 上 pluginkit -m 会被系统拒绝，
    // 扩展进程又由访达按需加载，靠 pgrep 猜会出现停用后仍显示“运行中”的情况。
    private let extensionEnabledKey = "extensionEnabled"

    var extensionEnabled: Bool {
        extensionState == "已启用"
    }

    let extensionBundleID = "com.dzwin.righty.finder"
    private let savePanelDelegate = SavePanelDelegate()
    private var observers: [NSObjectProtocol] = []
    private var commandTimer: Timer?

    init() {
        let loaded = ConfigStore.load()
        config = loaded
        // 把迁移后的类型列表写回去
        ConfigStore.save(loaded)
        refreshExtensionState()
        autoEnableIfNeeded()
        observeEvents()
        processPendingCommands()
    }

    deinit {
        commandTimer?.invalidate()
        observers.forEach { DistributedNotificationCenter.default().removeObserver($0) }
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // 第一次启动时自动启用一次扩展
    private func autoEnableIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: "didAutoEnableExtension") else { return }
        UserDefaults.standard.set(true, forKey: "didAutoEnableExtension")
        enableExtension()
    }

    var extensionBundlePath: String {
        Bundle.main.bundleURL
            .appendingPathComponent("Contents/PlugIns/RightyExt.appex").path
    }

    // MARK: - 事件监听

    private func observeEvents() {
        // 扩展入队后发的通知
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: .rightyCommand,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.processPendingCommands()
        })
        // 扩展那边改了 config.json，重新读一下，不然这边保存时会把改动盖掉
        observers.append(DistributedNotificationCenter.default().addObserver(
            forName: .rightyConfigChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reloadConfigFromDisk()
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reloadConfigFromDisk()
        })
        // 通知万一丢了，靠轮询兜底
        commandTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.processPendingCommands()
        }
    }

    private func reloadConfigFromDisk() {
        let loaded = ConfigStore.load()
        if loaded != config {
            config = loaded
        }
    }

    // MARK: - 执行右键动作

    private func processPendingCommands() {
        let commands = ConfigStore.drainCommands()
        guard !commands.isEmpty else { return }
        let autoOpen = config.autoOpenCreatedFile
        DispatchQueue.global().async {
            for command in commands {
                self.execute(command, autoOpenCreatedFile: autoOpen)
            }
        }
    }

    private func execute(_ command: PendingCommand, autoOpenCreatedFile: Bool) {
        switch command.action {
        case .openDirectory:
            guard let path = command.path, !path.isEmpty else { return }
            let result = Shell.run("/usr/bin/open", [path])
            AppLog.write("打开目录: path=\(path) status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")

        case .createFile:
            guard let directory = resolveWorkDirectory(command) else {
                AppLog.write("新建文件失败: 无法确定目录 selected=\(command.selectedPaths ?? []) targeted=\(command.targetedPath ?? "nil")")
                return
            }
            guard let ext = command.ext else {
                AppLog.write("新建文件失败: 缺少后缀")
                return
            }
            createFile(in: directory, ext: ext, templatePath: command.templatePath, autoOpen: autoOpenCreatedFile)

        case .createFileViaPanel:
            guard let directory = resolveWorkDirectory(command) else {
                AppLog.write("新建文件失败: 无法确定目录 selected=\(command.selectedPaths ?? []) targeted=\(command.targetedPath ?? "nil")")
                return
            }
            DispatchQueue.main.async {
                self.createFileViaPanel(in: directory, autoOpen: autoOpenCreatedFile)
            }

        case .toolbox:
            guard let key = command.toolboxKey else { return }
            executeToolbox(key, command: command)
        }
    }

    // MARK: - 工具箱

    private func executeToolbox(_ key: String, command: PendingCommand) {
        if let descriptor = ToolboxCatalog.descriptor(for: key), descriptor.appBundleID != nil || descriptor.appName != nil {
            openInApp(descriptor, command: command)
            return
        }
        switch key {
        case "fileInfo": showFileInfo(command)
        case "shortcutDesktop": makeDesktopShortcuts(command)
        case "airDrop": shareViaAirDrop(command)
        case "copyName": copyFileNames(command)
        case "newFolderByName": createFoldersByFileName(command)
        case "cut": cutFiles(command)
        case "copyPath": copyPath(command)
        case "addCommonDir": addCommonDirectory(command)
        case "permanentDelete": confirmAndDelete(command)
        case "grantWrite": grantWritePermission(command)
        case "hideAll": setAllHidden(true, command: command)
        case "unhideAll": setAllHidden(false, command: command)
        case "hideSelected": setSelectedHidden(true, command: command)
        case "unhideSelected": setSelectedHidden(false, command: command)
        case "convertWebP": convertImages(to: "webp", command: command)
        case "convertHEIC": convertImages(to: "heic", command: command)
        case "convertJPG": convertImages(to: "jpg", command: command)
        case "convertPNG": convertImages(to: "png", command: command)
        case "convertICNS": convertImages(to: "icns", command: command)
        case "convertMacIconset": convertImages(to: "iconset", command: command)
        case "convertIOSIconset": convertImages(to: "appiconset", command: command)
        case "terminal": openTerminal(command)
        case "compressZip": compressZip(command)
        case "decompressHere": decompressHere(command)
        default:
            AppLog.write("工具箱: 未实现的动作 \(key)")
        }
    }

    private func selectedURLs(_ command: PendingCommand) -> [URL] {
        let fm = FileManager.default
        return (command.selectedPaths ?? [])
            .filter { !$0.isEmpty && fm.fileExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    // 当前窗口所在目录：优先 targetedURL（目录），否则取选中项的父目录
    private func resolveContainingDirectory(_ command: PendingCommand) -> URL? {
        let fm = FileManager.default
        if let target = command.targetedPath, !target.isEmpty {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: target, isDirectory: &isDir), isDir.boolValue {
                return URL(fileURLWithPath: target)
            }
        }
        if let first = command.selectedPaths?.first, !first.isEmpty {
            let url = URL(fileURLWithPath: first)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: first, isDirectory: &isDir) {
                return isDir.boolValue ? url : url.deletingLastPathComponent()
            }
        }
        return resolveWorkDirectory(command)
    }

    private func showFileInfo(_ command: PendingCommand) {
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
            let isDir = (attrs?[.type] as? FileAttributeType) == .typeDirectory
            let size = (attrs?[.size] as? NSNumber).map { bcf.string(fromByteCount: $0.int64Value) } ?? "-"
            let kind = isDir ? "文件夹" : (UTType(filenameExtension: url.pathExtension)?.localizedDescription ?? "文件")
            let modified = (attrs?[.modificationDate] as? Date).map { df.string(from: $0) } ?? "-"
            let created = (attrs?[.creationDate] as? Date).map { df.string(from: $0) } ?? "-"
            let hidden = (try? url.resourceValues(forKeys: [.isHiddenKey]).isHidden) ?? false
            blocks.append("""
            \(url.lastPathComponent)
            类型：\(kind)
            大小：\(isDir ? "—" : size)
            修改：\(modified)
            创建：\(created)
            隐藏：\(hidden ? "是" : "否")
            路径：\(url.path)
            """)
        }
        if urls.count > 5 {
            blocks.append("…另有 \(urls.count - 5) 项")
        }
        let text = blocks.joined(separator: "\n\n")
        AppLog.write("文件信息: \(urls.map(\.path))")
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "文件信息"
            alert.informativeText = text
            alert.addButton(withTitle: "好")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    private func makeDesktopShortcuts(_ command: PendingCommand) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        let desktop = URL(fileURLWithPath: ConfigStore.realHomeDirectory).appendingPathComponent("Desktop", isDirectory: true)
        let fm = FileManager.default
        for source in urls {
            let dest = uniqueURL(in: desktop, name: source.lastPathComponent, isDirectory: false)
            do {
                try fm.createSymbolicLink(at: dest, withDestinationURL: source)
                AppLog.write("发送快捷方式到桌面: \(dest.path) -> \(source.path)")
            } catch {
                AppLog.write("发送快捷方式失败: \(source.path) \(error.localizedDescription)")
            }
        }
    }

    private func shareViaAirDrop(_ command: PendingCommand) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        DispatchQueue.main.async {
            guard let service = NSSharingService(named: .sendViaAirDrop) else {
                AppLog.write("隔空投送: 服务不可用")
                NSSound.beep()
                return
            }
            AppLog.write("隔空投送: \(urls.map(\.path))")
            service.perform(withItems: urls)
        }
    }

    private func copyFileNames(_ command: PendingCommand) {
        let names = selectedURLs(command).map(\.lastPathComponent)
        guard !names.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(names.joined(separator: "\n"), forType: .string)
        AppLog.write("拷贝名称: \(names.joined(separator: " | "))")
    }

    private func createFoldersByFileName(_ command: PendingCommand) {
        let fm = FileManager.default
        for url in selectedURLs(command) {
            var isDir: ObjCBool = false
            fm.fileExists(atPath: url.path, isDirectory: &isDir)
            if isDir.boolValue { continue }
            let parent = url.deletingLastPathComponent()
            let base = url.deletingPathExtension().lastPathComponent
            let folder = uniqueURL(in: parent, name: base, isDirectory: true)
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: false)
                try fm.moveItem(at: url, to: folder.appendingPathComponent(url.lastPathComponent))
                AppLog.write("根据文件名新建文件夹: \(folder.path)")
            } catch {
                AppLog.write("根据文件名新建文件夹失败: \(url.path) \(error.localizedDescription)")
            }
        }
    }

    private func cutFiles(_ command: PendingCommand) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(urls.map { $0 as NSURL })
        pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType("com.dzwin.righty.cut"))
        AppLog.write("剪切: \(urls.map(\.path))（到目标处按 ⌥⌘V 移动）")
    }

    private func confirmAndDelete(_ command: PendingCommand) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        DispatchQueue.main.async {
            if self.config.confirmPermanentDelete {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "彻底删除 \(urls.count) 项？"
                var text = urls.prefix(5).map(\.lastPathComponent).joined(separator: "\n")
                if urls.count > 5 { text += "\n…" }
                alert.informativeText = text + "\n\n删除后不进入废纸篓，无法恢复。"
                alert.addButton(withTitle: "彻底删除")
                alert.addButton(withTitle: "取消")
                NSApp.activate(ignoringOtherApps: true)
                guard alert.runModal() == .alertFirstButtonReturn else {
                    AppLog.write("彻底删除: 已取消")
                    return
                }
            }
            DispatchQueue.global().async {
                let fm = FileManager.default
                for url in urls {
                    do {
                        try fm.removeItem(at: url)
                        AppLog.write("彻底删除: \(url.path)")
                    } catch {
                        AppLog.write("彻底删除失败: \(url.path) \(error.localizedDescription)")
                    }
                }
            }
        }
    }

    private func grantWritePermission(_ command: PendingCommand) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        for url in urls {
            let result = Shell.run("/bin/chmod", ["-R", "u+w", url.path])
            AppLog.write("授予写权限: \(url.path) status=\(result.status)")
        }
    }

    private func setSelectedHidden(_ hidden: Bool, command: PendingCommand) {
        let urls = selectedURLs(command)
        guard !urls.isEmpty else { return }
        setHiddenFlag(hidden, paths: urls.map(\.path))
        AppLog.write("\(hidden ? "隐藏" : "取消隐藏")已选文件: \(urls.map(\.path))")
    }

    private func setAllHidden(_ hidden: Bool, command: PendingCommand) {
        guard let directory = resolveContainingDirectory(command) else {
            AppLog.write("\(hidden ? "隐藏" : "取消隐藏")所有文件失败: 无法确定目录")
            return
        }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let paths = names.map { directory.appendingPathComponent($0).path }
        setHiddenFlag(hidden, paths: paths)
        AppLog.write("\(hidden ? "隐藏" : "取消隐藏")所有文件: dir=\(directory.path) count=\(paths.count)")
    }

    private func setHiddenFlag(_ hidden: Bool, paths: [String]) {
        guard !paths.isEmpty else { return }
        let flag = hidden ? "hidden" : "nohidden"
        var index = 0
        while index < paths.count {
            let end = min(index + 100, paths.count)
            let chunk = Array(paths[index..<end])
            let result = Shell.run("/usr/bin/chflags", [flag] + chunk)
            if result.status != 0 {
                AppLog.write("chflags \(flag) 失败: \(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
            index = end
        }
    }

    private func openTerminal(_ command: PendingCommand) {
        guard let directory = resolveWorkDirectory(command) else {
            AppLog.write("进入终端失败: 无法确定目录 selected=\(command.selectedPaths ?? []) targeted=\(command.targetedPath ?? "nil")")
            return
        }
        let result = Shell.run("/usr/bin/open", ["-a", "Terminal", directory.path])
        AppLog.write("进入终端: path=\(directory.path) status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
    }

    private func openInApp(_ descriptor: ToolboxDescriptor, command: PendingCommand) {
        guard let appURL = ToolboxCatalog.appURL(for: descriptor) else {
            AppLog.write("\(descriptor.name)失败: 没有找到应用")
            NSSound.beep()
            return
        }
        let urls = selectedURLs(command)
        let target: URL?
        if descriptor.isTerminalApp {
            target = resolveWorkDirectory(command) ?? urls.first?.deletingLastPathComponent()
        } else {
            target = urls.first ?? resolveWorkDirectory(command)
        }
        guard let target else {
            AppLog.write("\(descriptor.name)失败: 没有目标路径")
            return
        }
        let result = Shell.run("/usr/bin/open", ["-a", appURL.path, target.path])
        AppLog.write("\(descriptor.name): path=\(target.path) status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
    }

    private func convertImages(to format: String, command: PendingCommand) {
        let images = selectedURLs(command).filter { ToolboxCatalog.isImageURL($0) }
        guard !images.isEmpty else {
            AppLog.write("图片转换: 没有选中的图片")
            return
        }
        for source in images {
            let parent = source.deletingLastPathComponent()
            let base = source.deletingPathExtension().lastPathComponent
            do {
                let output: URL
                switch format {
                case "webp":
                    output = uniqueURL(in: parent, name: base + ".webp", isDirectory: false)
                    try convertWithCWEBP(source, destination: output)
                case "icns":
                    output = uniqueURL(in: parent, name: base + ".icns", isDirectory: false)
                    try convertToICNS(source, destination: output)
                case "iconset":
                    output = uniqueURL(in: parent, name: base + ".iconset", isDirectory: true)
                    try convertToMacIconset(source, destination: output)
                case "appiconset":
                    output = uniqueURL(in: parent, name: base + ".appiconset", isDirectory: true)
                    try convertToIOSIconset(source, destination: output)
                default:
                    let ext = format == "jpg" ? "jpg" : format
                    let sipsFormat = format == "jpg" ? "jpeg" : format
                    output = uniqueURL(in: parent, name: base + "." + ext, isDirectory: false)
                    try convertWithSips(source, format: sipsFormat, destination: output)
                }
                AppLog.write("图片转换: \(source.path) -> \(output.path)")
            } catch {
                AppLog.write("图片转换失败: \(source.path) \(error.localizedDescription)")
            }
        }
    }

    private func convertError(_ message: String) -> NSError {
        NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    private func convertWithSips(_ source: URL, format: String, destination: URL, pixelSize: Int? = nil) throws {
        var args = ["-s", "format", format]
        if let pixelSize {
            args += ["-z", "\(pixelSize)", "\(pixelSize)"]
        }
        args += [source.path, "--out", destination.path]
        let result = Shell.run("/usr/bin/sips", args)
        guard result.status == 0, FileManager.default.fileExists(atPath: destination.path) else {
            throw convertError(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func convertWithCWEBP(_ source: URL, destination: URL) throws {
        let tools = ["/opt/homebrew/bin/cwebp", "/usr/local/bin/cwebp"]
        guard let tool = tools.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw convertError("未安装 cwebp，可执行 brew install webp")
        }
        let result = Shell.run(tool, [source.path, "-quiet", "-o", destination.path])
        guard result.status == 0, FileManager.default.fileExists(atPath: destination.path) else {
            throw convertError(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func iconFiles() -> [(name: String, size: Int)] {
        [
            ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
        ]
    }

    private func writeIconset(_ source: URL, to directory: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: false)
        for entry in iconFiles() {
            try convertWithSips(source, format: "png", destination: directory.appendingPathComponent(entry.name), pixelSize: entry.size)
        }
    }

    private func convertToICNS(_ source: URL, destination: URL) throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("righty-\(UUID().uuidString).iconset", isDirectory: true)
        defer { try? fm.removeItem(at: temp) }
        try writeIconset(source, to: temp)
        let result = Shell.run("/usr/bin/iconutil", ["-c", "icns", temp.path, "-o", destination.path])
        guard result.status == 0, fm.fileExists(atPath: destination.path) else {
            throw convertError(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func convertToMacIconset(_ source: URL, destination: URL) throws {
        try writeIconset(source, to: destination)
    }

    private func convertToIOSIconset(_ source: URL, destination: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: false)
        let specs: [(idiom: String, size: String, scale: String, px: Int)] = [
            ("iphone", "20x20", "2x", 40), ("iphone", "20x20", "3x", 60),
            ("iphone", "29x29", "2x", 58), ("iphone", "29x29", "3x", 87),
            ("iphone", "40x40", "2x", 80), ("iphone", "40x40", "3x", 120),
            ("iphone", "60x60", "2x", 120), ("iphone", "60x60", "3x", 180),
            ("ipad", "20x20", "1x", 20), ("ipad", "20x20", "2x", 40),
            ("ipad", "29x29", "1x", 29), ("ipad", "29x29", "2x", 58),
            ("ipad", "40x40", "1x", 40), ("ipad", "40x40", "2x", 80),
            ("ipad", "76x76", "1x", 76), ("ipad", "76x76", "2x", 152),
            ("ipad", "83.5x83.5", "2x", 167), ("ios-marketing", "1024x1024", "1x", 1024),
        ]
        let pixels = Set(specs.map(\.px)).sorted()
        for px in pixels {
            try convertWithSips(source, format: "png", destination: destination.appendingPathComponent("icon-\(px).png"), pixelSize: px)
        }
        let images: [[String: String]] = specs.map { spec in
            [
                "idiom": spec.idiom,
                "size": spec.size,
                "scale": spec.scale,
                "filename": "icon-\(spec.px).png",
            ]
        }
        let contents: [String: Any] = [
            "images": images,
            "info": ["author": "xcode", "version": 1],
        ]
        let data = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted])
        try data.write(to: destination.appendingPathComponent("Contents.json"))
    }

    private func compressZip(_ command: PendingCommand) {
        let all = selectedURLs(command)
        guard let first = all.first else { return }
        let parent = first.deletingLastPathComponent()
        let urls = all.filter { $0.deletingLastPathComponent().path == parent.path }
        if urls.count == 1 {
            let dest = uniqueURL(in: parent, name: urls[0].lastPathComponent + ".zip", isDirectory: false)
            let result = Shell.run(
                "/usr/bin/ditto",
                ["-c", "-k", "--sequesterRsrc", "--keepParent", urls[0].lastPathComponent, dest.path],
                workingDirectory: parent
            )
            AppLog.write("压缩为 zip: \(dest.path) status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
        } else {
            let dest = uniqueURL(in: parent, name: "归档.zip", isDirectory: false)
            let names = urls.map(\.lastPathComponent)
            let result = Shell.run("/usr/bin/zip", ["-r", "-q", dest.lastPathComponent] + names, workingDirectory: parent)
            AppLog.write("压缩为 zip: \(dest.path) status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }

    private func decompressHere(_ command: PendingCommand) {
        let archives = selectedURLs(command).filter { ToolboxCatalog.isArchiveURL($0) }
        guard !archives.isEmpty else {
            AppLog.write("解压: 没有选中的 zip 文件")
            return
        }
        let destination = resolveContainingDirectory(command) ?? archives[0].deletingLastPathComponent()
        for archive in archives {
            let result = Shell.run("/usr/bin/ditto", ["-x", "-k", archive.path, destination.path])
            AppLog.write("解压: \(archive.path) -> \(destination.path) status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }

    private func uniqueURL(in directory: URL, name: String, isDirectory: Bool) -> URL {
        let fm = FileManager.default
        let ext = isDirectory ? "" : (name as NSString).pathExtension
        let stem: String
        if isDirectory || ext.isEmpty {
            stem = name
        } else {
            stem = (name as NSString).deletingPathExtension
        }
        var candidate = directory.appendingPathComponent(name)
        var index = 2
        while fm.fileExists(atPath: candidate.path) {
            let suffix = ext.isEmpty ? " \(index)" : " \(index).\(ext)"
            candidate = directory.appendingPathComponent(stem + suffix)
            index += 1
        }
        return candidate
    }


    // 选中文件夹就用它本身，选中文件就用所在目录；空白处右键先看 targetedURL，拿不到再问 Finder
    private func resolveWorkDirectory(_ command: PendingCommand) -> URL? {
        let fileManager = FileManager.default

        func asDirectory(_ path: String?) -> URL? {
            guard let path = path, !path.isEmpty else { return nil }
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory) else { return nil }
            let url = URL(fileURLWithPath: path)
            return isDirectory.boolValue ? url : url.deletingLastPathComponent()
        }

        let isContainer = command.isContainer ?? false
        if !isContainer {
            for path in command.selectedPaths ?? [] {
                if let directory = asDirectory(path) { return directory }
            }
        }
        if let directory = asDirectory(command.targetedPath) { return directory }
        if isContainer {
            for path in command.selectedPaths ?? [] {
                if let directory = asDirectory(path) { return directory }
            }
        }
        if let path = finderInsertionLocation(), let directory = asDirectory(path) {
            return directory
        }
        return nil
    }

    // 空白处右键 targetedURL 经常是 nil，用 AppleScript 取 Finder 当前窗口的目录
    private func finderInsertionLocation() -> String? {
        let result = Shell.run("/usr/bin/osascript", [
            "-e", "tell application \"Finder\" to get POSIX path of (insertion location as alias)",
        ])
        guard result.status == 0 else {
            AppLog.write("查询访达当前目录失败: status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            return nil
        }
        let path = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : path
    }

    private func createFile(in directory: URL, ext: String, templatePath: String?, autoOpen: Bool) {
        let fileManager = FileManager.default
        let suffix = ext.isEmpty ? "" : ".\(ext)"
        var name = "未命名\(suffix)"
        var counter = 2
        while fileManager.fileExists(atPath: directory.appendingPathComponent(name).path) {
            name = "未命名 \(counter)\(suffix)"
            counter += 1
        }
        let destination = directory.appendingPathComponent(name)

        do {
            if let templateURL = resolveTemplateURL(templatePath), fileManager.fileExists(atPath: templateURL.path) {
                try fileManager.copyItem(at: templateURL, to: destination)
            } else if !fileManager.createFile(atPath: destination.path, contents: Data(), attributes: nil) {
                AppLog.write("新建文件失败: 无法创建 \(destination.path)")
                return
            }
            AppLog.write("新建文件: \(destination.path)")
            if autoOpen {
                _ = Shell.run("/usr/bin/open", [destination.path])
            }
        } catch {
            AppLog.write("新建文件失败: \(destination.path) \(error.localizedDescription)")
        }
    }

    // 弹出系统存储面板，在当前目录新建文件
    private func createFileViaPanel(in directory: URL, autoOpen: Bool) {
        let panel = NSSavePanel()
        panel.title = "新建文件"
        panel.prompt = "存储"
        panel.directoryURL = directory
        panel.nameFieldStringValue = "未命名"
        panel.canCreateDirectories = true
        panel.delegate = savePanelDelegate
        if #available(macOS 15.0, *) {
            panel.showsContentTypes = true
        }

        var contentTypes: [UTType] = []
        var seen = Set<String>()
        for type in config.newFileTypes where type.enabled {
            let ext = type.ext.trimmingCharacters(in: .whitespaces)
            guard !ext.isEmpty, let ut = UTType(filenameExtension: ext), !seen.contains(ut.identifier) else { continue }
            seen.insert(ut.identifier)
            contentTypes.append(ut)
        }
        panel.allowedContentTypes = contentTypes.isEmpty ? [.plainText] : contentTypes

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else {
            AppLog.write("窗口新建文件: 取消")
            return
        }

        let matched = config.newFileTypes.first {
            $0.ext.caseInsensitiveCompare(url.pathExtension) == .orderedSame
        }
        let fileManager = FileManager.default
        do {
            if fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
            if let templateURL = resolveTemplateURL(matched?.templatePath), fileManager.fileExists(atPath: templateURL.path) {
                try fileManager.copyItem(at: templateURL, to: url)
            } else if !fileManager.createFile(atPath: url.path, contents: Data(), attributes: nil) {
                AppLog.write("新建文件失败: 无法创建 \(url.path)")
                return
            }
            AppLog.write("新建文件(窗口): \(url.path)")
            if autoOpen {
                _ = Shell.run("/usr/bin/open", [url.path])
            }
        } catch {
            AppLog.write("新建文件失败: \(url.path) \(error.localizedDescription)")
        }
    }

    // builtin:xxx 指向 App 包里自带的模板，其他按普通路径处理
    private func resolveTemplateURL(_ templatePath: String?) -> URL? {
        guard let raw = templatePath, !raw.isEmpty else { return nil }
        if raw.hasPrefix("builtin:") {
            let name = String(raw.dropFirst("builtin:".count))
            return Bundle.main.resourceURL?.appendingPathComponent(name)
        }
        return URL(fileURLWithPath: raw)
    }

    private func copyPath(_ command: PendingCommand) {
        var paths = (command.selectedPaths ?? []).filter { !$0.isEmpty }
        if paths.isEmpty, let directory = resolveWorkDirectory(command) {
            paths = [directory.path]
        }
        guard !paths.isEmpty else {
            AppLog.write("拷贝路径失败: 无目标")
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(paths.joined(separator: "\n"), forType: .string)
        AppLog.write("拷贝路径: \(paths.joined(separator: " | "))")
    }

    private func addCommonDirectory(_ command: PendingCommand) {
        guard let directory = resolveWorkDirectory(command) else {
            AppLog.write("添加到常用目录失败: 无法确定目录")
            return
        }
        let path = directory.path
        let name = directory.lastPathComponent
        DispatchQueue.main.async {
            if self.config.commonDirs.contains(where: { $0.path == path }) {
                AppLog.write("添加到常用目录: 已存在 \(path)")
                NSSound.beep()
                return
            }
            self.config.commonDirs.append(CommonDir(name: name.isEmpty ? path : name, path: path))
            AppLog.write("添加到常用目录: \(path)")
        }
    }

    // MARK: - 扩展状态与管理

    func refreshExtensionState() {
        let bundleID = extensionBundleID
        DispatchQueue.global().async {
            // pluginkit -m 能读到就直接采用，读不到就用本地记住的状态
            let listed = Shell.run("/usr/bin/pluginkit", ["-m", "-i", bundleID]).output
            var detected: Bool?
            for line in listed.split(separator: "\n") {
                let text = line.trimmingCharacters(in: .whitespaces)
                guard text.contains(bundleID) else { continue }
                if text.hasPrefix("+") { detected = true; break }
                if text.hasPrefix("-") { detected = false; break }
            }
            let remembered = UserDefaults.standard.object(forKey: self.extensionEnabledKey) as? Bool ?? true
            let enabled = detected ?? remembered
            DispatchQueue.main.async { self.extensionState = enabled ? "已启用" : "未启用" }
        }
    }

    func enableExtension() {
        let appex = extensionBundlePath
        let bundleID = extensionBundleID
        DispatchQueue.global().async {
            _ = Shell.run("/usr/bin/pluginkit", ["-a", appex])
            let use = Shell.run("/usr/bin/pluginkit", ["-e", "use", "-i", bundleID])
            let ok = use.status == 0
            AppLog.write("启用扩展: status=\(use.status) out=\(use.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            if ok {
                // 重启 Finder 让扩展马上加载
                _ = Shell.run("/usr/bin/killall", ["Finder"])
            }
            DispatchQueue.main.async {
                if ok {
                    UserDefaults.standard.set(true, forKey: self.extensionEnabledKey)
                    self.extensionState = "已启用"
                }
                let output = use.output.trimmingCharacters(in: .whitespacesAndNewlines)
                self.lastMessage = ok
                    ? (output.isEmpty ? "已启用访达扩展。" : output)
                    : (output.isEmpty ? "启用失败，请查看日志。" : output)
            }
        }
    }

    func disableExtension() {
        let bundleID = extensionBundleID
        DispatchQueue.global().async {
            let result = Shell.run("/usr/bin/pluginkit", ["-e", "ignore", "-i", bundleID])
            let ok = result.status == 0
            AppLog.write("停用扩展: status=\(result.status) out=\(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            DispatchQueue.main.async {
                if ok {
                    UserDefaults.standard.set(false, forKey: self.extensionEnabledKey)
                    self.extensionState = "未启用"
                }
                let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                self.lastMessage = ok
                    ? (output.isEmpty ? "已停用访达扩展，重启访达后完全生效。" : output)
                    : (output.isEmpty ? "停用失败，请查看日志。" : output)
            }
        }
    }

    func restartFinder() {
        DispatchQueue.global().async {
            _ = Shell.run("/usr/bin/killall", ["Finder"])
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.refreshExtensionState() }
        }
    }

    func openSystemExtensionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - 常用目录

    func addCommonDirectoriesViaPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "添加"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls where !config.commonDirs.contains(where: { $0.path == url.path }) {
            config.commonDirs.append(CommonDir(name: url.lastPathComponent, path: url.path))
        }
    }

    func removeCommonDir(id: UUID) {
        config.commonDirs.removeAll { $0.id == id }
    }

    // MARK: - 新建文件类型

    func addFileType() {
        config.newFileTypes.append(NewFileType(name: "自定义 (.new)", ext: "new"))
    }

    func removeFileType(id: UUID) {
        config.newFileTypes.removeAll { $0.id == id }
    }

    func pickTemplate(for id: UUID) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "选择模板"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let index = config.newFileTypes.firstIndex(where: { $0.id == id }) {
            config.newFileTypes[index].templatePath = url.path
        }
    }

    func clearTemplate(for id: UUID) {
        if let index = config.newFileTypes.firstIndex(where: { $0.id == id }) {
            config.newFileTypes[index].templatePath = nil
        }
    }

    func resetDefaults() {
        config = .default
    }
}

// 格式下拉里直接显示后缀名
final class SavePanelDelegate: NSObject, NSOpenSavePanelDelegate {
    func panel(_ sender: Any, displayNameFor type: UTType) -> String? {
        type.preferredFilenameExtension
    }
}

struct ShellResult {
    let output: String
    let status: Int32
}

enum Shell {
    // 同步跑一个命令，stderr 一起收回来
    static func run(_ executable: String, _ arguments: [String], workingDirectory: URL? = nil) -> ShellResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let workingDirectory {
            process.currentDirectoryURL = workingDirectory
        }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return ShellResult(output: "SHELL_ERROR(\(executable)): \(error.localizedDescription)", status: -1)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return ShellResult(output: String(data: data, encoding: .utf8) ?? "", status: process.terminationStatus)
    }
}
