import SwiftUI
import AppKit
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
                Image(systemName: "hand.draw")
                    .font(.system(size: 12))
                    .foregroundStyle(UI.accent)
                Text(L10n.t("拖拽卡片调整顺序 · 点击名称改名 · 支持导入 PNG / ICNS / JPG", "Drag to reorder · Click name to rename · Supports PNG / ICNS / JPG", lang: lang))
                    .font(.system(size: 12))
                    .foregroundStyle(UI.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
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
                        FolderIconGalleryCard(
                            item: $item,
                            previewImage: UIAssetCache.shared.folderIconPreview(for: item.imagePath),
                            onDelete: item.isBuiltin ? nil : { model.removeFolderIcon(id: snapshot.id) }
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
        }
    }
}

private struct FolderIconGalleryCard: View {
    @EnvironmentObject var model: AppModel
    @Binding var item: FolderIconItem
    let previewImage: NSImage?
    let onDelete: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        let lang = model.config.language
        VStack(spacing: 10) {
            // 卡片顶栏：内置/自定义标签 + 开关 + 自定义删除按钮
            HStack(spacing: 6) {
                Text(item.isBuiltin ? L10n.t("内置", "Built-in", lang: lang) : L10n.t("自定义", "Custom", lang: lang))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(item.isBuiltin ? UI.tertiary : UI.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(item.isBuiltin ? UI.glassInputFill : UI.accent.opacity(0.14)))

                Spacer(minLength: 4)

                if let onDelete {
                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(UI.red)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(UI.red.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .opacity(hovering ? 1 : 0)
                    .allowsHitTesting(hovering)
                    .help(L10n.t("删除此自定义图标", "Delete custom icon", lang: lang))
                }

                Toggle("", isOn: $item.enabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }

            // 居中文件夹预览图
            Group {
                if let previewImage {
                    Image(nsImage: previewImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                } else {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(UI.accent)
                }
            }
            .frame(width: 64, height: 64)
            .opacity(item.enabled ? 1.0 : 0.45)

            // 底部可编辑名称
            EditableGlassTextField(
                placeholder: L10n.t("图标名称", "Icon Name", lang: lang),
                text: Binding(
                    get: { L10n.folderIconName(for: item, lang: lang) },
                    set: { item.name = $0 }
                ),
                font: .system(size: 12.5, weight: .medium),
                alignment: .center
            )
            .frame(minWidth: 112)
            .multilineTextAlignment(.center)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .liquidGlassCard(cornerRadius: 15, elevated: hovering)
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(item.enabled && hovering ? UI.accent.opacity(0.45) : Color.clear, lineWidth: 1.2)
        )
        .onHover { hovering = $0 }
    }
}
