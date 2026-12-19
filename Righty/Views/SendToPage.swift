import SwiftUI
import AppKit
import UniformTypeIdentifiers

// 发送文件到…设置页

struct SendToPage: View {
    @EnvironmentObject var model: AppModel
    @State private var mode: SendToMode = .copy
    @State private var draggedID: UUID?

    enum SendToMode: String, CaseIterable, Identifiable {
        case copy = "复制文件到…"
        case move = "移动文件到…"
        var id: String { rawValue }
        var isMove: Bool { self == .move }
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
                GlassButton(title: "重置", systemImage: "arrow.counterclockwise") {
                    model.confirmReset(title: "确认重置目标目录", message: "当前「\(mode.rawValue)」目标列表将恢复为默认目录（桌面/下载/文稿）。") {
                        if mode.isMove {
                            model.config.moveToDirs = RightyConfig.defaultSendToDirs()
                        } else {
                            model.config.copyToDirs = RightyConfig.defaultSendToDirs()
                        }
                    }
                }
                GlassButton(title: "添加目录", systemImage: "folder.badge.plus", role: .primary) {
                    model.addSendToDirectoriesViaPanel(isMove: mode.isMove)
                }
            }

            // 模式切换与启用开关控制条
            HStack(spacing: 14) {
                Picker("", selection: $mode) {
                    ForEach(SendToMode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 250)

                Spacer()

                HStack(spacing: 8) {
                    Text("在右键菜单中启用「\(mode.rawValue)」")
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
            Text("还没有预设目标目录")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(UI.text)
            Text("点击右上角「添加目录」预设常用归档位置；即使列表为空，右键菜单依然内置「选择文件夹…」可随时临时选取。")
                .font(.system(size: 12.5))
                .foregroundStyle(UI.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 54)
    }
}
