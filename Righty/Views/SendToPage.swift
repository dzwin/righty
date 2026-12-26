import SwiftUI
import AppKit
import UniformTypeIdentifiers

// 发送文件到…设置页

struct SendToPage: View {
    @EnvironmentObject var model: AppModel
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

    private var dirsBinding: Binding<[CommonDir]> {
        mode.isMove ? $model.config.moveToDirs : $model.config.copyToDirs
    }

    private var dirs: [CommonDir] {
        mode.isMove ? model.config.moveToDirs : model.config.copyToDirs
    }

    private var menuEnabledBinding: Binding<Bool> {
        mode.isMove ? $model.config.enableMoveToMenu : $model.config.enableCopyToMenu
    }

    var body: some View {
        VStack(spacing: 0) {
            GlassPageHeader(section: .sendTo) {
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

            // 模式切换与启用开关控制条
            HStack(spacing: 14) {
                Picker("", selection: $mode) {
                    ForEach(SendToMode.allCases) { item in
                        Text(item.title(lang: lang)).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 250)

                Spacer()

                HStack(spacing: 8) {
                    Text(L10n.t("在右键菜单中启用「\(mode.title(lang: lang))」", "Show \"\(mode.title(lang: lang))\" in menu", lang: lang))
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
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .liquidGlassCard(cornerRadius: 12)
            .padding(.horizontal, 26)
            .padding(.bottom, 12)

            Group {
                if dirs.isEmpty {
                    emptyState
                } else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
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
            Text(L10n.t("还没有预设目标目录", "No preset folders yet", lang: lang))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(UI.text)
            Text(L10n.t(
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
