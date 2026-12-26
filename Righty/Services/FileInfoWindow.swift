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
    private var currentGlassOpacity: Double = RightyConfig.defaultGlassOpacity
    private var currentGlassBackdropBlur: Bool = false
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

    func applyGlassOpacity(_ value: Double) {
        let clamped = RightyConfig.clampGlassOpacity(value)
        currentGlassOpacity = clamped
        activeState?.glassOpacity = clamped
    }

    func applyGlassBackdropBlur(_ enabled: Bool) {
        currentGlassBackdropBlur = enabled
        activeState?.glassBackdropBlur = enabled
    }

    func show(urls: [URL], appearance: AppAppearance, language: AppLanguage, glassOpacity: Double = RightyConfig.defaultGlassOpacity, glassBackdropBlur: Bool = false, onCopyFeedback: ((String) -> Void)? = nil) {
        guard !urls.isEmpty else { return }
        DispatchQueue.main.async {
            self.currentAppearance = appearance
            self.currentLanguage = language
            self.currentGlassOpacity = RightyConfig.clampGlassOpacity(glassOpacity)
            self.currentGlassBackdropBlur = glassBackdropBlur
            self.activeState?.cancelWork()
            if let old = self.windowController {
                old.window?.delegate = nil
                old.close()
                self.windowController = nil
            }

            let state = FileInfoState(urls: urls, language: language, glassOpacity: self.currentGlassOpacity, glassBackdropBlur: self.currentGlassBackdropBlur, onCopyFeedback: onCopyFeedback)
            self.activeState = state
            let rootView = FileInfoSheetView(state: state)
            let hosting = NSHostingController(rootView: rootView)

            let window = NSWindow(contentViewController: hosting)
            window.title = L10n.t("文件信息", "File Info", lang: language)
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.isOpaque = false
            window.backgroundColor = .clear
            window.appearance = RightyAppDelegate.nsAppearance(for: appearance)
            window.setContentSize(NSSize(width: 480, height: urls.count == 1 ? 520 : 500))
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
    @Published var glassOpacity: Double
    @Published var glassBackdropBlur: Bool
    @Published var sha256: String?
    @Published var md5: String?
    @Published var isComputingHash = false
    @Published var hashError: String?
    @Published var copiedKey: String?
    let totalCount: Int
    let extraCount: Int
    private let onCopyFeedback: ((String) -> Void)?
    private var cancelled = false
    private let cancelLock = NSLock()
    private var copyResetWork: DispatchWorkItem?

    private static let autoHashMaxBytes: Int64 = 50 * 1024 * 1024

    init(urls: [URL], language: AppLanguage, glassOpacity: Double = RightyConfig.defaultGlassOpacity, glassBackdropBlur: Bool = false, onCopyFeedback: ((String) -> Void)?) {
        self.language = language
        self.glassOpacity = RightyConfig.clampGlassOpacity(glassOpacity)
        self.glassBackdropBlur = glassBackdropBlur
        self.totalCount = urls.count
        self.extraCount = max(0, urls.count - 5)
        self.onCopyFeedback = onCopyFeedback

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
            let hidden = (try? url.resourceValues(forKeys: [.isHiddenKey]).isHidden) ?? false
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
        let dirIndices = entries.indices.filter { entries[$0].isDirectoryOrPackage }
        let lang = language
        if !dirIndices.isEmpty {
            let targets = dirIndices.map { ($0, entries[$0].url) }
            DispatchQueue.global(qos: .utility).async { [weak self] in
                for (index, url) in targets {
                    guard let self, !self.isCancelled() else { return }
                    let summary = Self.folderSizeSummary(for: url, lang: lang) { [weak self] in
                        self?.isCancelled() ?? true
                    }
                    guard !self.isCancelled() else { return }
                    DispatchQueue.main.async {
                        if index < self.entries.count {
                            self.entries[index].sizeText = summary
                        }
                    }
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
        var blocks: [String] = []
        for entry in entries {
            let statusHidden = entry.hidden
                ? L10n.t("已隐藏", "Hidden", lang: language)
                : L10n.t("正常", "Visible", lang: language)
            let statusLocked = entry.locked
                ? L10n.t("已锁定", "Locked", lang: language)
                : L10n.t("未锁定", "Unlocked", lang: language)
            var lines = [
                entry.name,
                "\(L10n.t("类型", "Kind", lang: language))：\(entry.kind)",
                "\(L10n.t("大小", "Size", lang: language))：\(entry.sizeText)",
            ]
            if let dims = entry.dimensions {
                lines.append("\(L10n.t("尺寸", "Dimensions", lang: language))：\(dims)")
            }
            lines += [
                "\(L10n.t("修改", "Modified", lang: language))：\(entry.modified)",
                "\(L10n.t("创建", "Created", lang: language))：\(entry.created)",
                "\(L10n.t("状态", "Flags", lang: language))：\(statusHidden) · \(statusLocked)",
                "\(L10n.t("路径", "Path", lang: language))：\(entry.path)",
            ]
            blocks.append(lines.joined(separator: "\n"))
        }
        if totalCount == 1 {
            if let sha256 {
                blocks[0] += "\nSHA-256：\(sha256)"
            }
            if let md5 {
                blocks[0] += "\nMD5：\(md5)"
            }
        } else if extraCount > 0 {
            blocks.append(L10n.t("…另有 \(extraCount) 项", "…and \(extraCount) more", lang: language))
        }
        return blocks.joined(separator: "\n\n")
    }

    private static func imageDimensions(for url: URL) -> String? {
        guard ToolboxCatalog.isImageURL(url),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int else {
            return nil
        }
        return "\(w) × \(h) px"
    }

    private static func folderSizeSummary(for directory: URL, maxItems: Int = 6000, lang: AppLanguage, shouldCancel: () -> Bool) -> String {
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
            if shouldCancel() { return "—" }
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
        if truncated {
            return L10n.t("约 \(sizeText)+（超过 \(maxItems) 项）", "~\(sizeText)+ (>\(maxItems) items)", lang: lang)
        }
        return L10n.t("\(sizeText)（\(count) 项）", "\(sizeText) (\(count) items)", lang: lang)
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
                        ForEach(state.entries) { entry in
                            entryCard(entry)
                        }
                        if state.extraCount > 0 {
                            Text(L10n.t("…另有 \(state.extraCount) 项未展开", "…and \(state.extraCount) more items", lang: lang))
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
        .frame(width: 480, height: state.totalCount == 1 ? 520 : 500)
        .environment(\.glassFrostiness, state.glassOpacity)
        .environment(\.glassBackdropBlur, state.glassBackdropBlur)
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
