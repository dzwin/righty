import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

// 独立的文件信息检查器窗口，支持异步目录大小统计与流式 SHA-256 / MD5 计算
final class FileInfoWindowPresenter: NSObject, NSWindowDelegate {
    static let shared = FileInfoWindowPresenter()
    private var windowController: NSWindowController?
    private var currentAppearance: AppAppearance = .system
    private var currentLanguage: AppLanguage = .system
    private var activeState: FileInfoState?

    func applyAppearance(_ mode: AppAppearance) {
        currentAppearance = mode
        windowController?.window?.appearance = RightyAppDelegate.nsAppearance(for: mode)
    }

    func applyLanguage(_ lang: AppLanguage) {
        currentLanguage = lang
        activeState?.language = lang
        windowController?.window?.title = L10n.t("文件信息", "File Info", lang: lang)
    }

    func show(urls: [URL], appearance: AppAppearance, language: AppLanguage, onCopyFeedback: ((String) -> Void)? = nil) {
        guard !urls.isEmpty else { return }
        DispatchQueue.main.async {
            self.currentAppearance = appearance
            self.currentLanguage = language
            self.activeState?.cancelWork()
            if let old = self.windowController {
                old.window?.delegate = nil
                old.close()
                self.windowController = nil
            }

            let state = FileInfoState(urls: urls, language: language, onCopyFeedback: onCopyFeedback)
            self.activeState = state
            let rootView = FileInfoSheetView(state: state)
            let hosting = NSHostingController(rootView: rootView)

            let window = NSWindow(contentViewController: hosting)
            window.title = L10n.t("文件信息", "File Info", lang: language)
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.isOpaque = true
            window.backgroundColor = .windowBackgroundColor
            window.appearance = RightyAppDelegate.nsAppearance(for: appearance)
            window.minSize = NSSize(width: 440, height: 420)
            window.setContentSize(NSSize(width: 496, height: urls.count == 1 ? 520 : 540))
            window.center()
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.layoutIfNeeded()
            OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: window.contentView)

            let controller = NSWindowController(window: window)
            self.windowController = controller
            controller.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
            state.startBackgroundInspection()
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let closed = notification.object as? NSWindow, closed === windowController?.window {
            activeState?.cancelWork()
            activeState = nil
            closed.delegate = nil
            windowController = nil
        }
    }
}

struct FileInfoEntry: Identifiable {
    let id = UUID()
    let url: URL
    let name: String
    let icon: NSImage
    let kind: String
    let isSymlink: Bool
    let isDirectoryOrPackage: Bool
    let isRegularFile: Bool
    let fileSizeBytes: Int64?
    var sizeText: String
    let dimensions: String?
    let modified: String
    let created: String
    let hidden: Bool
    let locked: Bool
    let path: String
}

final class FileInfoState: ObservableObject {
    @Published var entries: [FileInfoEntry]
    @Published var language: AppLanguage
    @Published var multiSelectSummaryText: String?
    @Published var sha256: String?
    @Published var md5: String?
    @Published var isComputingHash = false
    @Published var hashError: String?
    @Published var copiedKey: String?
    let allURLs: [URL]
    let totalCount: Int
    let extraCount: Int
    private let onCopyFeedback: ((String) -> Void)?
    private var cancelled = false
    private let cancelLock = NSLock()
    private var copyResetWork: DispatchWorkItem?

    private static let autoHashMaxBytes: Int64 = 50 * 1024 * 1024
    private static let maxFolderScanItems = 50_000

    init(urls: [URL], language: AppLanguage, onCopyFeedback: ((String) -> Void)?) {
        self.allURLs = urls
        self.language = language
        self.totalCount = urls.count
        self.extraCount = max(0, urls.count - 5)
        self.onCopyFeedback = onCopyFeedback
        if urls.count > 1 {
            self.multiSelectSummaryText = L10n.t("正在统计全部 \(urls.count) 项总大小…", "Calculating total size of \(urls.count) items…", lang: language)
        }

        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        df.locale = L10n.isEnglish(language) ? Locale(identifier: "en_US") : Locale(identifier: "zh_CN")
        let bcf = ByteCountFormatter()

        self.entries = urls.prefix(5).map { url in
            let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
            let fileType = attrs?[.type] as? FileAttributeType
            let isSymlink = MenuModelBuilder.isSymbolicLinkEntry(atPath: url.path)
            let isPackage = !isSymlink && (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) == true
            let isDir = !isSymlink && fileType == .typeDirectory && !isPackage
            let isDirOrPkg = isDir || isPackage
            let isRegular = !isSymlink && !isDirOrPkg && fileType == .typeRegular
            let rawBytes = (attrs?[.size] as? NSNumber)?.int64Value

            let sizeText: String
            if isSymlink {
                let target = (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) ?? L10n.t("未知目标", "Unknown target", lang: language)
                sizeText = L10n.t("指向 → \(target)", "Points to → \(target)", lang: language)
            } else if isDirOrPkg {
                sizeText = L10n.t("正在计算…", "Calculating…", lang: language)
            } else {
                sizeText = rawBytes.map { bcf.string(fromByteCount: $0) } ?? "—"
            }

            let kind: String
            if isSymlink {
                kind = L10n.t("符号链接", "Symbolic Link", lang: language)
            } else if isPackage {
                kind = UTType(filenameExtension: url.pathExtension)?.localizedDescription ?? L10n.t("包", "Package", lang: language)
            } else if isDir {
                kind = L10n.t("文件夹", "Folder", lang: language)
            } else {
                kind = UTType(filenameExtension: url.pathExtension)?.localizedDescription ?? L10n.t("文件", "File", lang: language)
            }

            let dims: String? = (!isSymlink && !isDirOrPkg) ? Self.imageDimensions(for: url) : nil
            let modified = (attrs?[.modificationDate] as? Date).map { df.string(from: $0) } ?? "—"
            let created = (attrs?[.creationDate] as? Date).map { df.string(from: $0) } ?? "—"
            let hidden = ((try? url.resourceValues(forKeys: [.isHiddenKey]).isHidden) ?? false)
                || MenuModelBuilder.isHiddenEntry(atPath: url.path)
            let locked = MenuModelBuilder.isLockedEntry(atPath: url.path)

            return FileInfoEntry(
                url: url,
                name: url.lastPathComponent,
                icon: NSWorkspace.shared.icon(forFile: url.path),
                kind: kind,
                isSymlink: isSymlink,
                isDirectoryOrPackage: isDirOrPkg,
                isRegularFile: isRegular,
                fileSizeBytes: rawBytes,
                sizeText: sizeText,
                dimensions: dims,
                modified: modified,
                created: created,
                hidden: hidden,
                locked: locked,
                path: url.path
            )
        }
    }

    var singleRegularFile: FileInfoEntry? {
        guard totalCount == 1, let first = entries.first, first.isRegularFile else { return nil }
        return first
    }

    func isCancelled() -> Bool {
        cancelLock.lock()
        defer { cancelLock.unlock() }
        return cancelled
    }

    func cancelWork() {
        cancelLock.lock()
        cancelled = true
        cancelLock.unlock()
        copyResetWork?.cancel()
        copyResetWork = nil
    }

    func startBackgroundInspection() {
        let lang = language
        if totalCount == 1 {
            if let first = entries.first, first.isDirectoryOrPackage {
                let url = first.url
                DispatchQueue.global(qos: .utility).async { [weak self] in
                    guard let self, !self.isCancelled() else { return }
                    let result = Self.scanFolder(
                        at: url,
                        maxItems: Self.maxFolderScanItems,
                        lang: lang,
                        shouldCancel: { [weak self] in self?.isCancelled() ?? true },
                        onProgress: { [weak self] _, _, partial in
                            DispatchQueue.main.async {
                                guard let self, !self.isCancelled(), !self.entries.isEmpty else { return }
                                self.entries[0].sizeText = partial
                            }
                        }
                    )
                    guard !self.isCancelled() else { return }
                    DispatchQueue.main.async {
                        if !self.entries.isEmpty {
                            self.entries[0].sizeText = result.summaryText
                        }
                    }
                }
            }
        } else if totalCount > 1 {
            // 多选场景合并为单次遍历，同时产出前 5 个可见文件夹卡片的大小与多项汇总，避免对相同目录树做 2× 磁盘 I/O
            let urls = allURLs
            let visibleSnapshot = entries.map { (url: $0.url, isSymlink: $0.isSymlink, isDirectoryOrPackage: $0.isDirectoryOrPackage, isRegularFile: $0.isRegularFile, fileSizeBytes: $0.fileSizeBytes) }
            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let self, !self.isCancelled() else { return }
                let fm = FileManager.default
                let bcf = ByteCountFormatter()
                var combinedBytes: Int64 = 0
                var combinedScannedItems = 0
                var combinedTruncated = false
                var lastCombinedReportAt = Date()

                func reportCombinedProgressIfNeeded(_ currentBytes: Int64) {
                    let now = Date()
                    guard now.timeIntervalSince(lastCombinedReportAt) >= 0.2 else { return }
                    lastCombinedReportAt = now
                    let partial = bcf.string(fromByteCount: currentBytes)
                    let text = L10n.t("共 \(urls.count) 项 · 统计中 \(partial)…", "\(urls.count) items · Calculating \(partial)…", lang: lang)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, !self.isCancelled() else { return }
                        self.multiSelectSummaryText = text
                    }
                }

                for (idx, url) in urls.enumerated() {
                    guard !self.isCancelled() else { return }
                    if idx < visibleSnapshot.count {
                        let item = visibleSnapshot[idx]
                        if item.isSymlink {
                            continue
                        }
                        if item.isDirectoryOrPackage {
                            let baseBytes = combinedBytes
                            let result = Self.scanFolder(
                                at: url,
                                maxItems: Self.maxFolderScanItems,
                                lang: lang,
                                shouldCancel: { [weak self] in self?.isCancelled() ?? true },
                                onProgress: { [weak self] partialBytes, _, partialEntryText in
                                    DispatchQueue.main.async {
                                        guard let self, !self.isCancelled(), idx < self.entries.count else { return }
                                        self.entries[idx].sizeText = partialEntryText
                                    }
                                    reportCombinedProgressIfNeeded(baseBytes + partialBytes)
                                }
                            )
                            guard !self.isCancelled() else { return }
                            combinedBytes += result.bytes
                            combinedScannedItems += result.scannedItems
                            if result.truncated || combinedScannedItems > Self.maxFolderScanItems {
                                combinedTruncated = true
                            }
                            DispatchQueue.main.async { [weak self] in
                                guard let self, !self.isCancelled(), idx < self.entries.count else { return }
                                self.entries[idx].sizeText = result.summaryText
                            }
                            reportCombinedProgressIfNeeded(combinedBytes)
                        } else if item.isRegularFile {
                            combinedBytes += item.fileSizeBytes ?? 0
                            combinedScannedItems += 1
                            if combinedScannedItems > Self.maxFolderScanItems {
                                combinedTruncated = true
                            }
                        }
                        continue
                    }

                    // 超出前 5 项的剩余选中项仅在未触发总量上限时继续计入汇总
                    if combinedTruncated { break }
                    if MenuModelBuilder.isSymbolicLinkEntry(atPath: url.path) {
                        continue
                    }
                    let attrs = try? fm.attributesOfItem(atPath: url.path)
                    let fileType = attrs?[.type] as? FileAttributeType
                    if fileType == .typeRegular {
                        combinedBytes += (attrs?[.size] as? NSNumber)?.int64Value ?? 0
                        combinedScannedItems += 1
                        if combinedScannedItems > Self.maxFolderScanItems {
                            combinedTruncated = true
                        }
                    } else if fileType == .typeDirectory {
                        if let enumerator = fm.enumerator(
                            at: url,
                            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
                            options: []
                        ) {
                            for case let fileURL as URL in enumerator {
                                guard !self.isCancelled() else { return }
                                combinedScannedItems += 1
                                if combinedScannedItems > Self.maxFolderScanItems {
                                    combinedTruncated = true
                                    break
                                }
                                if let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                                   values.isRegularFile == true,
                                   let size = values.fileSize {
                                    combinedBytes += Int64(size)
                                }
                                if combinedScannedItems % 1500 == 0 {
                                    reportCombinedProgressIfNeeded(combinedBytes)
                                }
                            }
                        }
                    }
                }

                guard !self.isCancelled() else { return }
                let sizeText = bcf.string(fromByteCount: combinedBytes)
                let finalSummary: String
                if combinedTruncated {
                    finalSummary = L10n.t("共 \(urls.count) 项 · 约 \(sizeText)+（扫描超 \(Self.maxFolderScanItems) 个子项）", "\(urls.count) items · ~\(sizeText)+ (>\(Self.maxFolderScanItems) nested items)", lang: lang)
                } else {
                    finalSummary = L10n.t("共 \(urls.count) 项 · 总大小 \(sizeText)", "\(urls.count) items · Total \(sizeText)", lang: lang)
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self, !self.isCancelled() else { return }
                    self.multiSelectSummaryText = finalSummary
                }
            }
        }

        if let single = singleRegularFile,
           let size = single.fileSizeBytes,
           size <= Self.autoHashMaxBytes {
            computeHashes()
        }
    }

    func computeHashes() {
        guard let single = singleRegularFile, !isComputingHash else { return }
        isComputingHash = true
        hashError = nil
        let targetURL = single.url
        let lang = language
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            do {
                let result = try FileHash.computeHashes(for: targetURL) { [weak self] in
                    self?.isCancelled() ?? true
                }
                guard let result, !self.isCancelled() else { return }
                DispatchQueue.main.async {
                    self.sha256 = result.sha256
                    self.md5 = result.md5
                    self.isComputingHash = false
                }
            } catch {
                guard !self.isCancelled() else { return }
                DispatchQueue.main.async {
                    self.hashError = L10n.t("计算失败：\(error.localizedDescription)", "Failed: \(error.localizedDescription)", lang: lang)
                    self.isComputingHash = false
                }
            }
        }
    }

    func copy(_ text: String, key: String, toastMessage: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        copiedKey = key
        copyResetWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.copiedKey = nil
        }
        copyResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
        onCopyFeedback?(toastMessage)
    }

    func summaryText() -> String {
        let sep = L10n.t("：", ": ", lang: language)
        var blocks: [String] = []
        if totalCount > 1, let totalSummary = multiSelectSummaryText {
            blocks.append("\(L10n.t("选中汇总", "Selection Summary", lang: language))\(sep)\(totalSummary)")
        }
        for entry in entries {
            let statusHidden = entry.hidden
                ? L10n.t("已隐藏", "Hidden", lang: language)
                : L10n.t("正常", "Visible", lang: language)
            let statusLocked = entry.locked
                ? L10n.t("已锁定", "Locked", lang: language)
                : L10n.t("未锁定", "Unlocked", lang: language)
            var lines = [
                entry.name,
                "\(L10n.t("类型", "Kind", lang: language))\(sep)\(entry.kind)",
                "\(L10n.t("大小", "Size", lang: language))\(sep)\(entry.sizeText)",
            ]
            if let dims = entry.dimensions {
                lines.append("\(L10n.t("尺寸", "Dimensions", lang: language))\(sep)\(dims)")
            }
            lines += [
                "\(L10n.t("修改", "Modified", lang: language))\(sep)\(entry.modified)",
                "\(L10n.t("创建", "Created", lang: language))\(sep)\(entry.created)",
                "\(L10n.t("状态", "Flags", lang: language))\(sep)\(statusHidden) · \(statusLocked)",
                "\(L10n.t("路径", "Path", lang: language))\(sep)\(entry.path)",
            ]
            blocks.append(lines.joined(separator: "\n"))
        }
        if totalCount == 1 {
            if let sha256 {
                blocks[0] += "\nSHA-256\(sep)\(sha256)"
            }
            if let md5 {
                blocks[0] += "\nMD5\(sep)\(md5)"
            }
        } else if extraCount > 0 {
            blocks.append(L10n.t("…另有 \(extraCount) 项未展开", "…and \(extraCount) more item(s) not expanded", lang: language))
        }
        return blocks.joined(separator: "\n\n")
    }

    // 读取图像像素尺寸：多帧图（如 .icns）取最大帧，并按 EXIF 方向（5...8）自动交换竖拍宽高
    private static func imageDimensions(for url: URL) -> String? {
        guard ToolboxCatalog.isImageURL(url),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let count = CGImageSourceGetCount(src)
        guard count > 0 else { return nil }
        var bestW = 0
        var bestH = 0
        var bestArea = 0
        for idx in 0..<count {
            guard let props = CGImageSourceCopyPropertiesAtIndex(src, idx, nil) as? [CFString: Any],
                  var w = props[kCGImagePropertyPixelWidth] as? Int,
                  var h = props[kCGImagePropertyPixelHeight] as? Int else {
                continue
            }
            let orientation = (props[kCGImagePropertyOrientation] as? Int)
                ?? ((props[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFOrientation] as? Int)
                ?? 1
            if (5...8).contains(orientation) {
                swap(&w, &h)
            }
            let area = w * h
            if area > bestArea {
                bestArea = area
                bestW = w
                bestH = h
            }
        }
        guard bestW > 0 && bestH > 0 else { return nil }
        return "\(bestW) × \(bestH) px"
    }

    private struct FolderScanResult {
        let bytes: Int64
        let scannedItems: Int
        let truncated: Bool
        let summaryText: String
    }

    private static func scanFolder(
        at directory: URL,
        maxItems: Int = maxFolderScanItems,
        lang: AppLanguage,
        shouldCancel: () -> Bool,
        onProgress: ((Int64, Int, String) -> Void)? = nil
    ) -> FolderScanResult {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: []
        ) else {
            return FolderScanResult(bytes: 0, scannedItems: 0, truncated: false, summaryText: "—")
        }
        let bcf = ByteCountFormatter()
        var totalBytes: Int64 = 0
        var count = 0
        var truncated = false
        var lastReportAt = Date()
        for case let fileURL as URL in enumerator {
            if shouldCancel() {
                return FolderScanResult(bytes: totalBytes, scannedItems: count, truncated: truncated, summaryText: "—")
            }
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
            if let onProgress, count % 1500 == 0 {
                let now = Date()
                if now.timeIntervalSince(lastReportAt) >= 0.2 {
                    lastReportAt = now
                    let partialSize = bcf.string(fromByteCount: totalBytes)
                    onProgress(
                        totalBytes,
                        count,
                        L10n.t("正在计算：\(partialSize)（\(count) 项）…", "Calculating: \(partialSize) (\(count) items)…", lang: lang)
                    )
                }
            }
        }
        let sizeText = bcf.string(fromByteCount: totalBytes)
        let summaryText = truncated
            ? L10n.t("约 \(sizeText)+（超过 \(maxItems) 项）", "~\(sizeText)+ (>\(maxItems) items)", lang: lang)
            : L10n.t("\(sizeText)（\(count) 项）", "\(sizeText) (\(count) items)", lang: lang)
        return FolderScanResult(bytes: totalBytes, scannedItems: count, truncated: truncated, summaryText: summaryText)
    }
}

private struct FileInfoSheetView: View {
    @ObservedObject var state: FileInfoState

    private var lang: AppLanguage { state.language }

    var body: some View {
        ZStack {
            LiquidGlassCanvasBackground()

            VStack(spacing: 14) {
                ScrollView(.vertical) {
                    VStack(spacing: 12) {
                        if state.totalCount > 1, let totalSummary = state.multiSelectSummaryText {
                            HStack(spacing: 10) {
                                Image(systemName: "square.stack.3d.up.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(UI.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L10n.t("多项汇总", "Selection Summary", lang: lang))
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(UI.text)
                                    Text(totalSummary)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(UI.secondary)
                                        .textSelection(.enabled)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 11)
                            .liquidGlassCard(cornerRadius: 12)
                        }
                        ForEach(state.entries) { entry in
                            entryCard(entry)
                        }
                        if state.extraCount > 0 {
                            Text(L10n.t("…另有 \(state.extraCount) 项未展开（已计入上方总大小）", "…and \(state.extraCount) more item(s) not expanded (included in total above)", lang: lang))
                                .font(.system(size: 12))
                                .foregroundStyle(UI.secondary)
                        }
                        if state.singleRegularFile != nil {
                            checksumCard
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 34)
                    .padding(.bottom, 6)
                }

                HStack(spacing: 10) {
                    GlassButton(
                        title: state.copiedKey == "all"
                            ? L10n.t("已拷贝全部信息", "Copied", lang: lang)
                            : L10n.t("拷贝全部信息", "Copy All Info", lang: lang),
                        systemImage: state.copiedKey == "all" ? "checkmark" : "doc.on.doc",
                        role: .primary
                    ) {
                        state.copy(
                            state.summaryText(),
                            key: "all",
                            toastMessage: L10n.t("已拷贝文件信息", "File Info Copied", lang: lang)
                        )
                    }

                    if let first = state.entries.first, state.totalCount == 1 {
                        GlassButton(
                            title: L10n.t("在访达中显示", "Reveal in Finder", lang: lang),
                            systemImage: "folder"
                        ) {
                            NSWorkspace.shared.activateFileViewerSelecting([first.url])
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
            }
        }
        .frame(minWidth: 440, minHeight: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OverlayScrollbarsConfigurator(trigger: state.entries.count))
    }

    private func entryCard(_ entry: FileInfoEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(nsImage: entry.icon)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.name)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(UI.text)
                        .textSelection(.enabled)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        StatusPill(text: entry.kind, tint: UI.accent)
                        if entry.hidden {
                            StatusPill(text: L10n.t("已隐藏", "Hidden", lang: lang), tint: UI.orange)
                        }
                        if entry.locked {
                            StatusPill(text: L10n.t("已锁定", "Locked", lang: lang), tint: UI.red)
                        }
                    }
                }
                Spacer(minLength: 0)
            }

            Rectangle().fill(UI.hairline).frame(height: 0.7)

            VStack(spacing: 6) {
                infoRow(label: L10n.t("大小", "Size", lang: lang), value: entry.sizeText)
                if let dims = entry.dimensions {
                    infoRow(label: L10n.t("尺寸", "Dimensions", lang: lang), value: dims)
                }
                infoRow(label: L10n.t("修改", "Modified", lang: lang), value: entry.modified)
                infoRow(label: L10n.t("创建", "Created", lang: lang), value: entry.created)
                HStack(alignment: .top, spacing: 8) {
                    Text(L10n.t("路径", "Path", lang: lang))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(UI.secondary)
                        .frame(width: 68, alignment: .leading)
                    Text(entry.path)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(UI.text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        state.copy(
                            entry.path,
                            key: "path-\(entry.id)",
                            toastMessage: L10n.t("已拷贝路径", "Path Copied", lang: lang)
                        )
                    } label: {
                        Image(systemName: state.copiedKey == "path-\(entry.id)" ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(state.copiedKey == "path-\(entry.id)" ? UI.green : UI.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 14, elevated: true)
    }

    private var checksumCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.t("文件校验值（SHA-256 / MD5）", "Checksums (SHA-256 / MD5)", lang: lang))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(UI.text)
                Spacer()
                if state.isComputingHash {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(L10n.t("计算中…", "Computing…", lang: lang))
                            .font(.system(size: 11.5))
                            .foregroundStyle(UI.secondary)
                    }
                } else if state.sha256 == nil {
                    GlassButton(title: L10n.t("立即计算", "Compute", lang: lang), systemImage: "number") {
                        state.computeHashes()
                    }
                }
            }

            if let sha256 = state.sha256, let md5 = state.md5 {
                hashRow(label: "SHA-256", value: sha256, key: "sha256")
                hashRow(label: "MD5", value: md5, key: "md5")
            } else if let error = state.hashError {
                Text(error)
                    .font(.system(size: 11.5))
                    .foregroundStyle(UI.red)
            } else if !state.isComputingHash {
                Text(L10n.t("文件超过 50 MB，点击「立即计算」按流式分块校验。", "File exceeds 50 MB. Click Compute to stream-hash it.", lang: lang))
                    .font(.system(size: 11.5))
                    .foregroundStyle(UI.secondary)
            }
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 14)
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(UI.secondary)
                .frame(width: 68, alignment: .leading)
            Text(value)
                .font(.system(size: 11.5))
                .foregroundStyle(UI.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func hashRow(label: String, value: String, key: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(UI.secondary)
                .frame(width: 56, alignment: .leading)
            Text(value)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(UI.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                state.copy(
                    value,
                    key: key,
                    toastMessage: L10n.t("已拷贝 \(label)", "\(label) Copied", lang: lang)
                )
            } label: {
                Image(systemName: state.copiedKey == key ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(state.copiedKey == key ? UI.green : UI.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(UI.glassInputFill))
    }
}
