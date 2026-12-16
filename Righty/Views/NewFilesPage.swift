import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - 新建文件页

struct NewFilesPage: View {
    @EnvironmentObject var model: AppModel
    @State private var selectedID: UUID?

    private let colEnable: CGFloat = 58
    private let colIcon: CGFloat = 58
    private let colExt: CGFloat = 96
    private let colTemplate: CGFloat = 212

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
        .onChange(of: model.config.newFileTypes.map(\.id)) { _, ids in
            if let selectedID, !ids.contains(selectedID) {
                self.selectedID = nil
            }
        }
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HeaderCell(title: "启用").frame(width: colEnable, alignment: .leading)
                HeaderCell(title: "图标").frame(width: colIcon, alignment: .leading)
                HeaderCell(title: "显示名称（单击编辑）").frame(maxWidth: .infinity, alignment: .leading)
                HeaderCell(title: "后缀").frame(width: colExt, alignment: .leading)
                HeaderCell(title: "模板文件").frame(width: colTemplate, alignment: .leading)
            }
            .frame(height: UI.headerHeight)
            .background(Color.white)

            ZStack(alignment: .top) {
                StripeBackground(rowHeight: UI.rowHeight)
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach($model.config.newFileTypes) { $type in
                            NewFileRow(
                                type: $type,
                                index: model.config.newFileTypes.firstIndex(where: { $0.id == type.id }) ?? 0,
                                isSelected: selectedID == type.id,
                                colEnable: colEnable,
                                colIcon: colIcon,
                                colExt: colExt,
                                colTemplate: colTemplate,
                                onSelect: { selectedID = type.id },
                                onPickTemplate: { model.pickTemplate(for: type.id) },
                                onClearTemplate: { model.clearTemplate(for: type.id) }
                            )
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
            BarButton(title: "添加类型", systemImage: "plus") {
                model.addFileType()
                selectedID = model.config.newFileTypes.last?.id
            }
            BarButton(systemImage: "minus", disabled: selectedID == nil) {
                if let id = selectedID {
                    model.removeFileType(id: id)
                    selectedID = nil
                }
            }
            BarButton(title: "?", help: true) {
                openExternal(rightyRepoURL + "#readme")
            }
            Spacer()
            BarButton(title: "重置") {
                model.config.newFileTypes = RightyConfig.default.newFileTypes
                selectedID = nil
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 44) {
            Toggle("显示菜单图标", isOn: $model.config.showMenuIcons)
                .font(.system(size: 13))
                .foregroundStyle(UI.text)
            Toggle("新建文件后自动打开", isOn: $model.config.autoOpenCreatedFile)
                .font(.system(size: 13))
                .foregroundStyle(UI.text)
            Spacer()
        }
        .toggleStyle(.checkbox)
    }
}

struct NewFileRow: View {
    @Binding var type: NewFileType
    let index: Int
    let isSelected: Bool
    let colEnable: CGFloat
    let colIcon: CGFloat
    let colExt: CGFloat
    let colTemplate: CGFloat
    let onSelect: () -> Void
    let onPickTemplate: () -> Void
    let onClearTemplate: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            CheckBox(isOn: $type.enabled, activeColor: isSelected ? .white : UI.link)
                .padding(.leading, 15)
                .frame(width: colEnable, alignment: .leading)

            FileTypeIcon(ext: type.ext)
                .padding(.leading, 8)
                .frame(width: colIcon, alignment: .leading)

            TextField("显示名称", text: $type.name)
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

            TextField("后缀", text: $type.ext)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
                .foregroundStyle(isSelected ? Color.white : UI.text)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isSelected ? Color.white.opacity(0.16) : Color.clear)
                )
                .padding(.horizontal, 6)
                .frame(width: colExt, alignment: .leading)

            templateCell
                .padding(.horizontal, 8)
                .frame(width: colTemplate, alignment: .leading)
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

    // builtin: 开头的是 App 自带的模板
    private func templateDisplayName(_ path: String) -> String {
        if path.hasPrefix("builtin:") { return "内置空白模板" }
        return URL(fileURLWithPath: path).lastPathComponent
    }

    @ViewBuilder private var templateCell: some View {
        if let path = type.templatePath, !path.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "doc.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(templateDisplayName(path))
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(path.hasPrefix("builtin:") ? "使用 App 内置的空白模板" : path)
                Button(action: onClearTemplate) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("清除模板")
            }
            .foregroundStyle(isSelected ? Color.white : UI.secondary)
        } else {
            Button("选择模板…", action: onPickTemplate)
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(isSelected ? Color.white : UI.link)
        }
    }
}

struct FileTypeIcon: View {
    let ext: String

    private var image: NSImage {
        let trimmed = ext.trimmingCharacters(in: .whitespaces)
        let type = UTType(filenameExtension: trimmed) ?? .data
        return NSWorkspace.shared.icon(for: type)
    }

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: 30, height: 30)
    }
}
