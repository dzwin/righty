import SwiftUI
import AppKit

// MARK: - 常用目录页

struct CommonDirsPage: View {
    @EnvironmentObject var model: AppModel
    @State private var selectedID: UUID?

    private let colIcon: CGFloat = 64
    private let colName: CGFloat = 220

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            table
            bottomBar
                .padding(.top, 12)
            footer
                .padding(.top, 20)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
        .padding(.bottom, 18)
        .tint(UI.link)
        .onChange(of: model.config.commonDirs.map(\.id)) { _, ids in
            if let selectedID, !ids.contains(selectedID) {
                self.selectedID = nil
            }
        }
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HeaderCell(title: "图标").frame(width: colIcon, alignment: .leading)
                HeaderCell(title: "真实路径").frame(maxWidth: .infinity, alignment: .leading)
                HeaderCell(title: "显示名称（单击编辑）").frame(width: colName, alignment: .leading)
            }
            .frame(height: UI.headerHeight)
            .background(Color.white)

            ZStack(alignment: .top) {
                StripeBackground(rowHeight: UI.rowHeight)
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        if model.config.commonDirs.isEmpty {
                            VStack(spacing: 10) {
                                uiImage("ui_common_dir")
                                    .resizable()
                                    .interpolation(.high)
                                    .scaledToFit()
                                    .frame(width: 46, height: 46)
                                    .opacity(0.85)
                                Text("还没有常用目录")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(UI.text)
                                Text("点击左下角「添加目录」，或在访达里右键任意目录选择「添加到常用目录」。")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(UI.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 72)
                        } else {
                            ForEach($model.config.commonDirs) { $dir in
                                CommonDirRow(
                                    dir: $dir,
                                    index: model.config.commonDirs.firstIndex(where: { $0.id == dir.id }) ?? 0,
                                    isSelected: selectedID == dir.id,
                                    colIcon: colIcon,
                                    colName: colName,
                                    onSelect: { selectedID = dir.id }
                                )
                            }
                        }
                    }
                }
            }
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(UI.border, lineWidth: 1)
        )
    }

    private var bottomBar: some View {
        HStack(spacing: 8) {
            BarButton(title: "添加目录", systemImage: "plus") {
                model.addCommonDirectoriesViaPanel()
                selectedID = model.config.commonDirs.last?.id
            }
            BarButton(systemImage: "minus", disabled: selectedID == nil) {
                if let id = selectedID {
                    model.removeCommonDir(id: id)
                    selectedID = nil
                }
            }
            BarButton(title: "?", help: true) {
                openExternal(rightyRepoURL + "#readme")
            }
            Spacer()
            BarButton(title: "重置") {
                model.config.commonDirs = RightyConfig.default.commonDirs
                selectedID = nil
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 44) {
            Toggle("显示菜单图标", isOn: $model.config.showMenuIcons)
                .font(.system(size: 13))
                .foregroundStyle(UI.text)
            Toggle("在右键菜单中显示「常用目录」", isOn: $model.config.showCommonDirectoryMenu)
                .font(.system(size: 13))
                .foregroundStyle(UI.text)
            Spacer()
        }
        .toggleStyle(.checkbox)
    }
}

struct CommonDirRow: View {
    @Binding var dir: CommonDir
    let index: Int
    let isSelected: Bool
    let colIcon: CGFloat
    let colName: CGFloat
    let onSelect: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            DirIcon(path: dir.path)
                .padding(.leading, 14)
                .frame(width: colIcon, alignment: .leading)

            TextField("真实路径", text: $dir.path)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
                .foregroundStyle(isSelected ? Color.white : UI.text)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isSelected ? Color.white.opacity(0.16) : Color.clear)
                )
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, alignment: .leading)

            TextField("显示名称", text: $dir.name)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
                .foregroundStyle(isSelected ? Color.white : UI.text)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isSelected ? Color.white.opacity(0.16) : Color.clear)
                )
                .padding(.horizontal, 8)
                .frame(width: colName, alignment: .leading)
        }
        .frame(height: UI.rowHeight)
        .background(isSelected ? UI.selectedRow : (index % 2 == 0 ? Color.white : UI.rowAlt))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(isSelected ? Color.clear : UI.hairline)
                .frame(height: 1)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { onSelect() })
    }
}


// 直接用访达给这个目录显示的图标（普通文件夹、音乐/图片等特殊目录、自定义图标都能对上）
struct DirIcon: View {
    let path: String

    private var image: NSImage {
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty, FileManager.default.fileExists(atPath: trimmed) {
            return NSWorkspace.shared.icon(forFile: trimmed)
        }
        return NSImage(named: "ui_folder") ?? NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices")
    }

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: 30, height: 30)
    }
}
