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

            Group {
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
                } else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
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
                    }
                }
            }
            .liquidGlassCard(cornerRadius: 14)
            .padding(.horizontal, 26)
            .padding(.bottom, 22)
        }
    }
}

// 通用目录行（常用目录和发送文件到共用）

struct DirectoryGlassRow: View {
    @EnvironmentObject var model: AppModel
    @Binding var dir: CommonDir
    let onDelete: () -> Void
    @State private var hovering = false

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
                .opacity(hovering ? 0.9 : 0.35)

            DirIcon(path: trimmedPath, refreshToken: refreshToken)

            VStack(alignment: .leading, spacing: 2) {
                EditableGlassTextField(
                    placeholder: L10n.t("显示名称", "Display Name", lang: model.config.language),
                    text: Binding(
                        get: { L10n.commonDirName(for: dir, lang: model.config.language) },
                        set: { dir.name = $0 }
                    ),
                    font: .system(size: 13.5, weight: .semibold)
                )
                EditableGlassTextField(
                    placeholder: L10n.t("目录路径", "Folder Path", lang: model.config.language),
                    text: $dir.path,
                    font: .system(size: 11.5, design: .monospaced),
                    color: exists ? UI.secondary : UI.orange,
                    sanitize: { raw in
                        let expanded = MenuModelBuilder.expandTildePath(raw)
                        UIAssetCache.shared.evictFileExists(forPath: expanded)
                        DispatchQueue.main.async {
                            model.assetRefreshToken &+= 1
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
                Button {
                    let url = URL(fileURLWithPath: trimmedPath)
                    NSWorkspace.shared.open(url)
                } label: {
                    Image(systemName: "arrow.up.forward.square")
                        .font(.system(size: 12.5))
                        .foregroundStyle(UI.secondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(hovering ? UI.rowHover : Color.clear))
                }
                .buttonStyle(.plain)
                .disabled(!exists)
                .help("在访达中打开目录")

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 12))
                        .foregroundStyle(UI.red.opacity(0.85))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(hovering ? UI.red.opacity(0.12) : Color.clear))
                }
                .buttonStyle(.plain)
                .help("移除此目录")
            }
            .opacity(hovering ? 1 : 0)
            .allowsHitTesting(hovering)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(hovering ? UI.rowHover : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

struct DirIcon: View {
    let path: String
    var refreshToken: Int = 0

    private var image: NSImage {
        let _ = refreshToken
        let trimmed = MenuModelBuilder.expandTildePath(path)
        if !trimmed.isEmpty, UIAssetCache.shared.fileExists(atPath: trimmed) {
            return UIAssetCache.shared.icon(forFilePath: trimmed)
        }
        return UIAssetCache.shared.namedImage("ui_folder") ?? UIAssetCache.shared.icon(forFilePath: "/System/Library/CoreServices")
    }

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: 30, height: 30)
    }
}
