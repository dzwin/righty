import SwiftUI
import AppKit
import UniformTypeIdentifiers

// 发送文件到…设置页

struct SendToPage: View {
    @EnvironmentObject var model: AppModel
    var onOpenCommonDirs: (() -> Void)? = nil
    @State private var mode: SendToMode = .copy
    @State private var draggedID: UUID?

    private var lang: AppLanguage { model.config.language }

    enum SendToMode: String, CaseIterable, Identifiable {
        case copy
        case move
        var id: String { rawValue }
        var isMove: Bool { self == .move }
        func title(lang: AppLanguage) -> String {
            switch self {
            case .copy: return L10n.t("复制文件到…", "Copy to…", lang: lang)
            case .move: return L10n.t("移动文件到…", "Move to…", lang: lang)
            }
        }
    }

    private var isSyncedWithCommonDirs: Bool {
        model.config.syncSendToWithCommonDirs
    }

    private var dirsBinding: Binding<[CommonDir]> {
        mode.isMove ? $model.config.moveToDirs : $model.config.copyToDirs
    }

    private var dirs: [CommonDir] {
        if isSyncedWithCommonDirs {
            return model.config.commonDirs
        }
        return mode.isMove ? model.config.moveToDirs : model.config.copyToDirs
    }

    private var menuEnabledBinding: Binding<Bool> {
        mode.isMove ? $model.config.enableMoveToMenu : $model.config.enableCopyToMenu
    }

    private func syncCurrentModeFromCommonDirs() {
        let copied = model.config.commonDirs.map { CommonDir(name: $0.name, path: $0.path) }
        if mode.isMove {
            model.config.moveToDirs = copied
        } else {
            model.config.copyToDirs = copied
        }
        model.showHUD(
            L10n.t("已从常用目录同步", "Synced from Favorites", lang: lang),
            systemImage: "arrow.triangle.2.circlepath.circle.fill"
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            GlassPageHeader(section: .sendTo) {
                GlassHeaderTogglePill(
                    title: L10n.t("复用常用目录", "Use Favorites", lang: lang),
                    isOn: $model.config.syncSendToWithCommonDirs
                )

                if isSyncedWithCommonDirs {
                    if let onOpenCommonDirs {
                        GlassButton(title: L10n.t("管理常用目录", "Edit Favorites", lang: lang), systemImage: "star.fill", role: .primary) {
                            onOpenCommonDirs()
                        }
                    }
                } else {
                    GlassButton(title: L10n.t("重置", "Reset", lang: lang), systemImage: "arrow.counterclockwise") {
                        model.confirmReset(
                            title: L10n.t("确认重置目标目录", "Reset Target Folders", lang: lang),
                            message: L10n.t(
                                "当前「\(mode.title(lang: lang))」目标列表将恢复为默认目录（桌面/下载/文稿）。",
                                "Reset targets for \"\(mode.title(lang: lang))\" back to Desktop, Downloads, and Documents?",
                                lang: lang
                            )
                        ) {
                            if mode.isMove {
                                model.config.moveToDirs = RightyConfig.defaultSendToDirs()
                            } else {
                                model.config.copyToDirs = RightyConfig.defaultSendToDirs()
                            }
                        }
                    }
                    GlassButton(title: L10n.t("添加目录", "Add Folder", lang: lang), systemImage: "folder.badge.plus", role: .primary) {
                        model.addSendToDirectoriesViaPanel(isMove: mode.isMove)
                    }
                }
            }

            // 模式切换与启用开关控制条
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    LiquidGlassSegmentedControl(
                        options: SendToMode.allCases,
                        selection: $mode,
                        title: { $0.title(lang: lang) }
                    )
                    .frame(width: 244)

                    if !isSyncedWithCommonDirs {
                        GlassButton(title: L10n.t("同步常用目录", "Copy Favorites", lang: lang), systemImage: "arrow.down.doc", role: .subtle) {
                            syncCurrentModeFromCommonDirs()
                        }
                        .help(L10n.t("将「常用目录」列表复制到当前模式", "Copy your Favorite Folders list into this mode", lang: lang))
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 8) {
                        Text(L10n.t("启用「\(mode.title(lang: lang))」", "Enable \"\(mode.title(lang: lang))\"", lang: lang))
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(UI.text)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Toggle("", isOn: menuEnabledBinding)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }

                if isSyncedWithCommonDirs {
                    HStack(spacing: 8) {
                        Image(systemName: "link.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(UI.accent)
                        Text(L10n.t(
                            "已开启「复用常用目录」：「复制文件到…」和「移动文件到…」将自动同步使用常用目录列表，无需重复维护。",
                            "\"Use Favorites\" is on: Copy to… and Move to… automatically share your Favorite Folders list.",
                            lang: lang
                        ))
                            .font(.system(size: 11.5))
                            .foregroundStyle(UI.secondary)
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .liquidGlassCard(cornerRadius: 12)
            .padding(.horizontal, 26)
            .padding(.bottom, 12)

            Group {
                if dirs.isEmpty {
                    emptyState
                } else if isSyncedWithCommonDirs {
                    ScrollView(.vertical) {
                        VStack(spacing: 0) {
                            let lastID = dirs.last?.id
                            ForEach(dirs) { dir in
                                SyncedDirectoryPreviewRow(dir: dir)
                                if dir.id != lastID {
                                    Rectangle()
                                        .fill(UI.hairline)
                                        .frame(height: 0.7)
                                        .padding(.leading, 56)
                                }
                            }
                        }
                    }
                } else {
                    ScrollView(.vertical) {
                        VStack(spacing: 0) {
                            let lastID = dirs.last?.id
                            ForEach(dirsBinding) { $dir in
                                let snapshot = dir
                                DirectoryGlassRow(
                                    dir: $dir,
                                    onDelete: { model.removeSendToDir(id: snapshot.id, isMove: mode.isMove) }
                                )
                                .onDrag {
                                    draggedID = snapshot.id
                                    return NSItemProvider(object: snapshot.id.uuidString as NSString)
                                }
                                .onDrop(
                                    of: [.text],
                                    delegate: ReorderDropDelegate(targetItem: snapshot, items: dirsBinding, draggedID: $draggedID)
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
        .onChange(of: mode) { _, _ in
            draggedID = nil
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            uiImage(mode.isMove ? "ui_send_to_move" : "ui_send_to_copy")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 48, height: 48)
            Text(isSyncedWithCommonDirs
                 ? L10n.t("常用目录列表为空", "Favorite Folders is empty", lang: lang)
                 : L10n.t("还没有预设目标目录", "No preset folders yet", lang: lang))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(UI.text)
            Text(isSyncedWithCommonDirs
                 ? L10n.t("前往「常用目录」添加文件夹后将自动同步到此处；右键菜单依然内置「选择文件夹…」可临时选取。", "Add folders in Favorites and they will appear here automatically. \"Choose Folder…\" is always available.", lang: lang)
                 : L10n.t(
                    "点击右上角「添加目录」预设常用归档位置；即使列表为空，右键菜单依然内置「选择文件夹…」可随时临时选取。",
                    "Click Add Folder to pin common destinations. \"Choose Folder…\" is always available in the menu.",
                    lang: lang
                 ))
                .font(.system(size: 12.5))
                .foregroundStyle(UI.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 54)
    }
}

private struct SyncedDirectoryPreviewRow: View {
    @EnvironmentObject var model: AppModel
    let dir: CommonDir

    private var trimmedPath: String {
        MenuModelBuilder.expandTildePath(dir.path)
    }

    private var exists: Bool {
        let _ = model.assetRefreshToken
        return UIAssetCache.shared.fileExists(atPath: trimmedPath)
    }

    var body: some View {
        let lang = model.config.language
        HStack(spacing: 12) {
            Image(systemName: "star.fill")
                .font(.system(size: 11))
                .foregroundStyle(UI.accent.opacity(0.7))
                .frame(width: 18)

            DirIcon(path: trimmedPath, refreshToken: model.assetRefreshToken)

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.commonDirName(for: dir, lang: lang))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(UI.text)
                    .lineLimit(1)
                Text(dir.path)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(exists ? UI.secondary : UI.orange)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !exists {
                StatusPill(text: L10n.t("路径不存在", "Missing", lang: lang), tint: UI.orange)
            }

            SubtleIconActionButton(
                systemImage: "arrow.up.forward.square",
                tint: UI.secondary,
                iconSize: 12.5,
                disabled: !exists,
                helpText: L10n.t("在访达中打开目录", "Reveal in Finder", lang: lang)
            ) {
                NSWorkspace.shared.open(URL(fileURLWithPath: trimmedPath))
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
    }
}
