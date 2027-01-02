import SwiftUI
import AppKit
import UniformTypeIdentifiers

// 常用目录设置页

struct CommonDirsPage: View {
    @EnvironmentObject var model: AppModel
    @State private var draggedID: UUID?

    private var lang: AppLanguage { model.config.language }

    var body: some View {
        VStack(spacing: 0) {
            GlassPageHeader(section: .commonDirs) {
                GlassHeaderTogglePill(title: L10n.t("启用菜单", "Enabled", lang: lang), isOn: $model.config.showCommonDirectoryMenu)

                GlassButton(title: L10n.t("重置", "Reset", lang: lang), systemImage: "arrow.counterclockwise") {
                    model.confirmReset(
                        title: L10n.t("确认重置常用目录", "Reset Favorite Folders", lang: lang),
                        message: L10n.t("常用目录列表将恢复为默认目录（桌面/下载/文稿）。", "Restore Favorites to Desktop, Downloads, and Documents?", lang: lang)
                    ) {
                        model.config.commonDirs = RightyConfig.default.commonDirs
                    }
                }
                GlassButton(title: L10n.t("添加目录", "Add Folder", lang: lang), systemImage: "folder.badge.plus", role: .primary) {
                    model.addCommonDirectoriesViaPanel()
                }
            }

            if !model.config.showCommonDirectoryMenu {
                HStack(spacing: 10) {
                    StatusPill(text: L10n.t("菜单已停用", "Menu Disabled", lang: lang), tint: UI.orange, dot: true)
                    Text(L10n.t(
                        "「常用目录」菜单当前在访达右键中隐藏，开启右上角开关后即恢复显示。",
                        "\"Favorite Folders\" is currently hidden in Finder. Turn on Enabled above to show it.",
                        lang: lang
                    ))
                        .font(.system(size: 12))
                        .foregroundStyle(UI.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .liquidGlassCard(cornerRadius: 11)
                .padding(.horizontal, 26)
                .padding(.bottom, 12)
            }

            if model.config.commonDirs.isEmpty {
                VStack(spacing: 12) {
                    uiImage("ui_common_dir")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 48, height: 48)
                    Text(L10n.t("还没有常用目录", "No favorite folders yet", lang: lang))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(UI.text)
                    Text(L10n.t("点击右上角「添加目录」，或在访达里右键任意文件夹直接选择「添加到常用目录」。", "Click Add Folder or right-click any folder in Finder to add it.", lang: lang))
                        .font(.system(size: 12.5))
                        .foregroundStyle(UI.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 56)
                .opacity(model.config.showCommonDirectoryMenu ? 1.0 : 0.55)
                .liquidGlassCard(cornerRadius: 14)
                .padding(.horizontal, 26)
                .padding(.bottom, 22)
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        let lastID = model.config.commonDirs.last?.id
                        ForEach($model.config.commonDirs) { $dir in
                            let snapshot = dir
                            DirectoryGlassRow(
                                dir: $dir,
                                onDelete: { model.removeCommonDir(id: snapshot.id) }
                            )
                            .onDrag {
                                draggedID = snapshot.id
                                return NSItemProvider(object: snapshot.id.uuidString as NSString)
                            }
                            .onDrop(
                                of: [.text],
                                delegate: ReorderDropDelegate(
                                    targetItem: snapshot,
                                    items: $model.config.commonDirs,
                                    draggedID: $draggedID
                                )
                            )

                            if snapshot.id != lastID {
                                Rectangle()
                                    .fill(UI.hairline)
                                    .frame(height: 0.7)
                                    .padding(.leading, 56)
                            }
                        }
                    }
                    .opacity(model.config.showCommonDirectoryMenu ? 1.0 : 0.55)
                    .liquidGlassCard(cornerRadius: 14)
                    .padding(.horizontal, 26)
                    .padding(.bottom, 22)
                }
            }
        }
    }
}

// 通用目录行（常用目录和发送文件到共用）

struct DirectoryGlassRow: View {
    @EnvironmentObject var model: AppModel
    @Binding var dir: CommonDir
    let onDelete: () -> Void

    private var trimmedPath: String {
        MenuModelBuilder.expandTildePath(dir.path)
    }

    private var exists: Bool {
        let _ = model.assetRefreshToken
        return UIAssetCache.shared.fileExists(atPath: trimmedPath)
    }

    var body: some View {
        let refreshToken = model.assetRefreshToken
        HStack(spacing: 12) {
            DragHandle()

            DirIcon(path: trimmedPath, refreshToken: refreshToken)

            VStack(alignment: .leading, spacing: 1) {
                EditableGlassTextField(
                    placeholder: L10n.t("显示名称", "Display Name", lang: model.config.language),
                    text: Binding(
                        get: { L10n.commonDirName(for: dir, lang: model.config.language) },
                        set: { dir.name = L10n.canonicalCommonDirName(edited: $0, dir: dir) }
                    ),
                    font: .system(size: 13.5, weight: .semibold),
                    verticalPadding: 2,
                    allowEmpty: true
                )
                EditableGlassTextField(
                    placeholder: L10n.t("目录路径", "Folder Path", lang: model.config.language),
                    text: $dir.path,
                    font: .system(size: 11.5, design: .monospaced),
                    color: exists ? UI.secondary : UI.orange,
                    verticalPadding: 2,
                    sanitize: { raw in
                        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                        let expanded = MenuModelBuilder.expandTildePath(trimmed)
                        UIAssetCache.shared.evictFileExists(forPath: expanded)
                        DispatchQueue.main.async {
                            model.assetRefreshToken &+= 1
                        }
                        if trimmed == "~" || trimmed.hasPrefix("~/") {
                            return trimmed
                        }
                        return expanded
                    }
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !exists {
                StatusPill(text: L10n.t("路径不存在", "Missing", lang: model.config.language), tint: UI.orange)
            }

            HStack(spacing: 4) {
                SubtleIconActionButton(
                    systemImage: "arrow.up.forward.square",
                    tint: UI.secondary,
                    iconSize: 12.5,
                    disabled: !exists,
                    helpText: L10n.t("在访达中打开目录", "Reveal in Finder", lang: model.config.language)
                ) {
                    NSWorkspace.shared.open(URL(fileURLWithPath: trimmedPath))
                }

                SubtleIconActionButton(
                    systemImage: "trash",
                    tint: UI.red,
                    hoverFill: UI.red.opacity(0.12),
                    helpText: L10n.t("移除此目录", "Remove folder", lang: model.config.language),
                    action: onDelete
                )
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
        .contentShape(Rectangle())
    }
}

struct DirIcon: View {
    let path: String
    var refreshToken: Int = 0

    private var image: NSImage {
        let _ = refreshToken
        let trimmed = MenuModelBuilder.expandTildePath(path)
        if !trimmed.isEmpty, UIAssetCache.shared.fileExists(atPath: trimmed) {
            return UIAssetCache.shared.rowIcon(forFilePath: trimmed)
        }
        return UIAssetCache.shared.rowNamedImage("ui_folder") ?? UIAssetCache.shared.rowIcon(forFilePath: "/System/Library/CoreServices")
    }

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .frame(width: 30, height: 30)
    }
}
