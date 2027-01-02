import SwiftUI
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// 文件（夹）图标设置页

struct FileIconsPage: View {
    @EnvironmentObject var model: AppModel
    @State private var draggedID: UUID?

    // 156pt 最小列宽保证在 980px 最小窗口下保持 4 列网格
    private let columns = [
        GridItem(.adaptive(minimum: 156, maximum: 215), spacing: 14)
    ]

    private var masterCheckState: MasterCheckState {
        let total = model.config.folderIcons.count
        guard total > 0 else { return .off }
        let enabledCount = model.config.folderIcons.filter(\.enabled).count
        if enabledCount == 0 { return .off }
        if enabledCount == total { return .on }
        return .mixed
    }

    private func toggleAll() {
        let shouldEnable = masterCheckState != .on
        var next = model.config.folderIcons
        for idx in next.indices {
            next[idx].enabled = shouldEnable
        }
        model.config.folderIcons = next
    }

    var body: some View {
        let _ = model.assetRefreshToken
        let lang = model.config.language
        VStack(spacing: 0) {
            GlassPageHeader(section: .fileIcons) {
                GlassHeaderTogglePill(title: L10n.t("启用菜单", "Enabled", lang: lang), isOn: $model.config.enableFileIconMenu)

                MasterTogglePill(
                    state: masterCheckState,
                    disabled: model.config.folderIcons.isEmpty,
                    onToggle: toggleAll
                )

                GlassButton(title: L10n.t("重置", "Reset", lang: lang), systemImage: "arrow.counterclockwise") {
                    model.confirmReset(
                        title: L10n.t("确认重置文件夹图标", "Reset Folder Icons", lang: lang),
                        message: L10n.t("将恢复为 16 个内置默认图标，并清理已导入的自定义图标文件，确定继续吗？", "Restore the 16 built-in icons and delete imported custom icons?", lang: lang)
                    ) {
                        model.resetFolderIconsToDefault()
                    }
                }

                GlassButton(title: L10n.t("导入图标", "Import", lang: lang), systemImage: "plus", role: .primary) {
                    model.importCustomFolderIconViaPanel()
                }
            }

            // 轻提示条
            HStack(spacing: 10) {
                if !model.config.enableFileIconMenu {
                    StatusPill(text: L10n.t("菜单已停用", "Menu Disabled", lang: lang), tint: UI.orange, dot: true)
                    Text(L10n.t("「文件（夹）图标」菜单当前在访达右键中隐藏，开启右上角开关后恢复显示。", "\"Folder Icon\" menu is hidden in Finder. Turn on Enabled above to show it.", lang: lang))
                        .font(.system(size: 12))
                        .foregroundStyle(UI.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else {
                    Image(systemName: "hand.draw")
                        .font(.system(size: 12))
                        .foregroundStyle(UI.link)
                    Text(L10n.t("拖拽卡片调整顺序 · 点击名称改名 · 支持导入 PNG / ICNS / JPG", "Drag to reorder · Click name to rename · Supports PNG / ICNS / JPG", lang: lang))
                        .font(.system(size: 12))
                        .foregroundStyle(UI.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 8)
                Text(L10n.t(
                    "已启用 \(model.config.folderIcons.filter(\.enabled).count) / \(model.config.folderIcons.count)",
                    "\(model.config.folderIcons.filter(\.enabled).count) / \(model.config.folderIcons.count) enabled",
                    lang: lang
                ))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(UI.tertiary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .liquidGlassCard(cornerRadius: 11)
            .padding(.horizontal, 26)
            .padding(.bottom, 14)

            // 图标网格
            ScrollView(.vertical) {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach($model.config.folderIcons) { $item in
                        let snapshot = item
                        let resolvedPath = snapshot.isBuiltin ? snapshot.imagePath : MenuModelBuilder.expandTildePath(snapshot.imagePath)
                        let isMissingCustom = !snapshot.isBuiltin && !UIAssetCache.shared.fileExists(atPath: resolvedPath)
                        FolderIconGalleryCard(
                            item: $item,
                            previewImage: isMissingCustom ? nil : UIAssetCache.shared.folderIconPreview(for: resolvedPath),
                            isMissing: isMissingCustom,
                            onRepick: snapshot.isBuiltin ? nil : { repickCustomIcon(for: snapshot.id) },
                            onDelete: snapshot.isBuiltin ? nil : { model.removeFolderIcon(id: snapshot.id) }
                        )
                        .onDrag {
                            draggedID = snapshot.id
                            return NSItemProvider(object: snapshot.id.uuidString as NSString)
                        }
                        .onDrop(
                            of: [.text],
                            delegate: ReorderDropDelegate(
                                targetItem: snapshot,
                                items: $model.config.folderIcons,
                                draggedID: $draggedID
                            )
                        )
                    }
                }
                .padding(.horizontal, 26)
                .padding(.bottom, 28)
            }
            .opacity(model.config.enableFileIconMenu ? 1.0 : 0.55)
        }
    }

    private func repickCustomIcon(for id: UUID) {
        let lang = model.config.language
        let panel = NSOpenPanel()
        model.applyAppearance(to: panel)
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image, .icns]
        panel.prompt = L10n.t("重新选择图标", "Choose Icon", lang: lang)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let dir = ConfigStore.customIconsDirectoryURL
        DispatchQueue.global(qos: .userInitiated).async {
            guard let pngData = Self.renderSquarePNG(fromURL: url, size: 512) else {
                model.showErrorAlert(
                    title: L10n.t("导入图标失败", "Failed to Import Icon", lang: lang),
                    message: L10n.t("无法解析图片：\(url.lastPathComponent)", "Could not read image: \(url.lastPathComponent)", lang: lang)
                )
                return
            }
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let key = "custom-\(UUID().uuidString)"
                let dest = dir.appendingPathComponent("\(key).png")
                try pngData.write(to: dest, options: .atomic)
                DispatchQueue.main.async {
                    if let idx = model.config.folderIcons.firstIndex(where: { $0.id == id }) {
                        let oldPath = model.config.folderIcons[idx].imagePath
                        let oldExpanded = MenuModelBuilder.expandTildePath(oldPath)
                        UIAssetCache.shared.evictFolderIconPreview(for: oldPath)
                        UIAssetCache.shared.evictFolderIconPreview(for: oldExpanded)
                        UIAssetCache.shared.evictFileExists(forPath: oldPath)
                        model.config.folderIcons[idx].imagePath = dest.path
                        UIAssetCache.shared.evictFolderIconPreview(for: dest.path)
                        UIAssetCache.shared.evictFileExists(forPath: dest.path)
                        model.assetRefreshToken &+= 1
                    }
                }
            } catch {
                model.showErrorAlert(
                    title: L10n.t("保存图标失败", "Failed to Save Icon", lang: lang),
                    message: error.localizedDescription
                )
            }
        }
    }

    private static func renderSquarePNG(fromURL url: URL, size: Int) -> Data? {
        var decodedCG: CGImage?
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
            let count = CGImageSourceGetCount(src)
            var bestIndex = 0
            if count > 1 {
                var bestArea = 0
                for idx in 0..<count {
                    if let props = CGImageSourceCopyPropertiesAtIndex(src, idx, nil) as? [CFString: Any],
                       let w = props[kCGImagePropertyPixelWidth] as? Int,
                       let h = props[kCGImagePropertyPixelHeight] as? Int,
                       w * h > bestArea {
                        bestArea = w * h
                        bestIndex = idx
                    }
                }
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: size,
            ]
            decodedCG = CGImageSourceCreateThumbnailAtIndex(src, bestIndex, options as CFDictionary)
        }
        if decodedCG == nil, let image = NSImage(contentsOf: url) {
            var proposed = NSRect(x: 0, y: 0, width: size, height: size)
            decodedCG = image.cgImage(forProposedRect: &proposed, context: nil, hints: nil)
        }
        guard let cg = decodedCG, cg.width > 0, cg.height > 0,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: size,
                  height: size,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        ctx.interpolationQuality = .high
        let scale = CGFloat(size) * 0.92 / CGFloat(max(cg.width, cg.height))
        let w = CGFloat(cg.width) * scale
        let h = CGFloat(cg.height) * scale
        ctx.draw(cg, in: CGRect(x: (CGFloat(size) - w) / 2, y: (CGFloat(size) - h) / 2, width: w, height: h))
        guard let out = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:])
    }
}

private struct FolderIconGalleryCard: View {
    @EnvironmentObject var model: AppModel
    @Binding var item: FolderIconItem
    let previewImage: NSImage?
    let isMissing: Bool
    let onRepick: (() -> Void)?
    let onDelete: (() -> Void)?

    var body: some View {
        let lang = model.config.language
        let localizedName = L10n.folderIconName(for: item, lang: lang)
        VStack(spacing: 10) {
            // 卡片顶栏：内置/自定义/缺失标签 + 重选/删除按钮 + 开关
            HStack(spacing: 5) {
                if isMissing {
                    StatusPill(text: L10n.t("缺失", "Missing", lang: lang), tint: UI.orange, dot: true)
                } else {
                    Text(item.isBuiltin ? L10n.t("内置", "Built-in", lang: lang) : L10n.t("自定义", "Custom", lang: lang))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(item.isBuiltin ? UI.tertiary : UI.link)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(item.isBuiltin ? UI.glassInputFill : UI.link.opacity(0.15)))
                }

                Spacer(minLength: 4)

                if isMissing, let onRepick {
                    SubtleIconActionButton(
                        systemImage: "arrow.triangle.2.circlepath",
                        tint: UI.link,
                        hoverFill: UI.link.opacity(0.14),
                        size: 22,
                        iconSize: 10.5,
                        helpText: L10n.t("重新选择图标文件…", "Re-pick icon image…", lang: lang),
                        action: onRepick
                    )
                }

                if let onDelete {
                    SubtleIconActionButton(
                        systemImage: "trash",
                        tint: UI.red,
                        hoverFill: UI.red.opacity(0.14),
                        size: 22,
                        iconSize: 10.5,
                        helpText: L10n.t("删除此自定义图标", "Delete custom icon", lang: lang),
                        action: onDelete
                    )
                }

                GlassMiniToggle(isOn: $item.enabled, accessibilityLabel: localizedName, lang: lang)
            }

            // 居中文件夹预览图
            Group {
                if let previewImage {
                    Image(nsImage: previewImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                } else if isMissing {
                    Button {
                        onRepick?()
                    } label: {
                        ZStack(alignment: .bottomTrailing) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 38))
                                .foregroundStyle(UI.tertiary)
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(UI.orange)
                                .offset(x: 4, y: 2)
                        }
                    }
                    .buttonStyle(.plain)
                    .help(L10n.t("图标文件缺失，点击重新选择", "Icon file missing; click to re-pick", lang: lang))
                } else {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(UI.link)
                }
            }
            .frame(width: 64, height: 64)
            .opacity(item.enabled ? 1.0 : 0.45)

            // 底部可编辑名称
            EditableGlassTextField(
                placeholder: L10n.t("图标名称", "Icon Name", lang: lang),
                text: Binding(
                    get: { localizedName },
                    set: { item.name = L10n.canonicalFolderIconName(edited: $0, item: item) }
                ),
                font: .system(size: 12.5, weight: .medium),
                alignment: .center,
                allowEmpty: true
            )
            .frame(minWidth: 112)
            .multilineTextAlignment(.center)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .liquidGlassCard(cornerRadius: 15)
    }
}
