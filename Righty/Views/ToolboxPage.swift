import SwiftUI
import AppKit

struct ToolboxPage: View {
    @EnvironmentObject var model: AppModel
    private let colEnable: CGFloat = 58
    private let colIcon: CGFloat = 58
    private let colOption: CGFloat = 196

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
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HeaderCell(title: "启用").frame(width: colEnable, alignment: .leading)
                HeaderCell(title: "图标").frame(width: colIcon, alignment: .leading)
                HeaderCell(title: "显示名称（单击编辑）").frame(maxWidth: .infinity, alignment: .leading)
                HeaderCell(title: "选项").frame(width: colOption, alignment: .leading)
            }
            .frame(height: UI.headerHeight)
            .background(Color.white)

            ZStack(alignment: .top) {
                StripeBackground(rowHeight: UI.rowHeight)
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach($model.config.toolboxItems) { $item in
                            ToolboxRow(
                                item: $item,
                                index: model.config.toolboxItems.firstIndex(where: { $0.id == item.id }) ?? 0,
                                colEnable: colEnable,
                                colIcon: colIcon,
                                colOption: colOption,
                                optionText: optionText(for: item.key)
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
            BarButton(title: "?", help: true) {
                openExternal(rightyRepoURL + "#readme")
            }
            Spacer()
            BarButton(title: "重置") {
                model.config.toolboxItems = RightyConfig.default.toolboxItems
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 44) {
            Toggle("显示菜单图标", isOn: $model.config.showMenuIcons)
                .font(.system(size: 13))
                .foregroundStyle(UI.text)
            Toggle("彻底删除前再次确认", isOn: $model.config.confirmPermanentDelete)
                .font(.system(size: 13))
                .foregroundStyle(UI.text)
            Spacer()
        }
        .toggleStyle(.checkbox)
    }

    private func optionText(for key: String) -> String {
        if key == "permanentDelete" {
            return model.config.confirmPermanentDelete ? "需要再次确认" : "直接删除"
        }
        if let descriptor = ToolboxCatalog.descriptor(for: key), descriptor.appBundleID != nil || descriptor.appName != nil {
            return ToolboxCatalog.appURL(for: descriptor) != nil ? "在新窗口打开" : "未安装"
        }
        return ToolboxCatalog.descriptor(for: key)?.hint ?? ""
    }
}

struct ToolboxRow: View {
    @Binding var item: ToolboxItem
    let index: Int
    let colEnable: CGFloat
    let colIcon: CGFloat
    let colOption: CGFloat
    let optionText: String

    var body: some View {
        HStack(spacing: 0) {
            CheckBox(isOn: $item.enabled)
                .padding(.leading, 15)
                .frame(width: colEnable, alignment: .leading)

            ToolboxRowIcon(key: item.key)
                .padding(.leading, 8)
                .frame(width: colIcon, alignment: .leading)

            TextField("显示名称", text: $item.name)
                .textFieldStyle(.plain)
                .font(.system(size: 13.5))
                .foregroundStyle(UI.text)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(optionText)
                .font(.system(size: 12))
                .foregroundStyle(UI.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(optionText)
                .padding(.horizontal, 8)
                .frame(width: colOption, alignment: .leading)
        }
        .frame(height: UI.rowHeight)
        .background(index % 2 == 0 ? Color.white : UI.rowAlt)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(UI.hairline)
                .frame(height: 1)
        }
    }
}

struct ToolboxRowIcon: View {
    let key: String

    var body: some View {
        if let descriptor = ToolboxCatalog.descriptor(for: key),
           descriptor.appBundleID != nil || descriptor.appName != nil,
           let appURL = ToolboxCatalog.appURL(for: descriptor) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
        } else if let custom = ToolboxCatalog.descriptor(for: key)?.customMenuIcon, let image = NSImage(named: "ui_\(custom)") {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 28, height: 28)
        } else if let image = NSImage(named: "ui_tool_\(key)") {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 28, height: 28)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(LinearGradient(colors: tintColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 26, height: 26)
                Image(systemName: ToolboxCatalog.descriptor(for: key)?.symbol ?? "wrench")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
    }

    private var tintColors: [Color] {
        if key.hasPrefix("convert") {
            return [Color(red: 0.66, green: 0.54, blue: 0.98), Color(red: 0.88, green: 0.48, blue: 0.90)]
        }
        if key == "permanentDelete" {
            return [Color(red: 1.0, green: 0.46, blue: 0.42), Color(red: 0.90, green: 0.25, blue: 0.24)]
        }
        if key == "compressZip" || key == "decompressHere" {
            return [Color(red: 1.0, green: 0.70, blue: 0.34), Color(red: 0.93, green: 0.46, blue: 0.14)]
        }
        if key == "grantWrite" || key == "airDrop" {
            return [Color(red: 0.36, green: 0.78, blue: 0.70), Color(red: 0.16, green: 0.60, blue: 0.56)]
        }
        return [Color(red: 0.36, green: 0.62, blue: 1.0), Color(red: 0.16, green: 0.38, blue: 0.90)]
    }
}
