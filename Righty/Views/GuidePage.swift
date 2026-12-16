import SwiftUI
import AppKit

// MARK: - 使用说明页

struct GuidePage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 18) {
                hero
                statusCard
                quickStartCard
                permissionCard
                filesCard
                aboutCard
            }
            .padding(.horizontal, 34)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 顶部概览

    private var hero: some View {
        HStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage ?? NSImage())
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 68, height: 68)
            VStack(alignment: .leading, spacing: 5) {
                Text("小右键 Righty")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(UI.text)
                Text("版本 \(rightyVersion) · 给访达右键加上常用文件操作，纯本地运行，无需账号。")
                    .font(.system(size: 13))
                    .foregroundStyle(UI.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    // MARK: 扩展状态

    private var statusCard: some View {
        guideCard(icon: "ui_tool_fileInfo", title: "扩展状态") {
            HStack(spacing: 9) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 9, height: 9)
                Text("访达扩展：\(model.extensionState)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(UI.text)
                Spacer()
            }
            .padding(.bottom, 4)

            HStack(spacing: 10) {
                if model.extensionEnabled {
                    GuideAction(title: "停用扩展", color: UI.orange) { model.disableExtension() }
                } else {
                    GuideAction(title: "启用扩展", color: UI.link) { model.enableExtension() }
                }
                GuideAction(title: "重启访达", color: UI.link) { model.restartFinder() }
            }

            Text("右键菜单里没出现小右键的项时，先点「重启访达」。若同时装了超级右键等其他扩展，可能互相挤占菜单，停用其中一个即可。")
                .font(.system(size: 12.5))
                .foregroundStyle(UI.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)

            commandBox("/usr/bin/pluginkit -e use -i \(model.extensionBundleID)")
        }
    }

    // MARK: 快速开始

    private var quickStartCard: some View {
        guideCard(icon: "ui_new_file", title: "快速开始") {
            step(1, "打开主窗口", "点菜单栏的鼠标图标打开小右键，在这里管理新建文件类型、常用目录和工具箱。")
            step(2, "启用访达扩展", "首次启动会自动启用并重启一次访达。之后可随时在上方或菜单栏里启用 / 停用。")
            step(3, "在访达里右键", "任意文件夹空白处或文件上右键，菜单底部就是小右键的项；「新建文件」「工具箱」带子菜单。")
        }
    }

    // MARK: 权限

    private var permissionCard: some View {
        guideCard(icon: "ui_tool_grantWrite", title: "权限") {
            permissionRow(
                symbol: "folder.badge.questionmark",
                title: "完全磁盘访问权限",
                detail: "在桌面、文稿、下载等受保护目录操作时，macOS 可能要求授权。"
            ) {
                openExternal("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
            }
            permissionRow(
                symbol: "automation",
                title: "控制访达",
                detail: "首次在窗口空白处右键执行动作时会弹窗询问，用于定位当前窗口目录，点「允许」即可。"
            ) {
                openExternal("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
            }
        }
    }

    // MARK: 文件位置

    private var filesCard: some View {
        guideCard(icon: "ui_common_dir", title: "文件位置") {
            pathRow(symbol: "doc.text", label: "配置文件", path: ConfigStore.fileURL.path)
            pathRow(symbol: "doc.text.magnifyingglass", label: "操作日志", path: ConfigStore.directoryURL.appendingPathComponent("log.txt").path)
            HStack(spacing: 10) {
                GuideAction(title: "打开配置文件夹") {
                    try? FileManager.default.createDirectory(at: ConfigStore.directoryURL, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(ConfigStore.directoryURL)
                }
                Spacer()
            }
            .padding(.top, 4)
            Text("主窗口中的修改会立即写回配置，右键菜单每次弹出时重新读取。")
                .font(.system(size: 12.5))
                .foregroundStyle(UI.tertiary)
                .padding(.top, 2)
        }
    }

    // MARK: 关于

    private var aboutCard: some View {
        guideCard(icon: "ui_nav_help", title: "关于") {
            Text("小右键 Righty \(rightyVersion)")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(UI.text)
            Text("开源的 macOS 访达右键菜单工具，功能参考超级右键。")
                .font(.system(size: 12.5))
                .foregroundStyle(UI.secondary)
            HStack(spacing: 10) {
                GuideAction(title: "GitHub 仓库") { openExternal(rightyRepoURL) }
                GuideAction(title: "使用说明") { openExternal(rightyRepoURL + "#readme") }
                GuideAction(title: "反馈问题") { openExternal(rightyRepoURL + "/issues") }
            }
            .padding(.top, 2)
            if !model.lastMessage.isEmpty {
                Text(model.lastMessage)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(UI.secondary)
                    .textSelection(.enabled)
                    .padding(.top, 4)
            }
        }
    }

    // MARK: 组件

    private var statusColor: Color {
        if model.extensionEnabled { return UI.green }
        return UI.orange
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.white)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(UI.border, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.04), radius: 2, x: 0, y: 1)
    }

    private func guideCard<Content: View>(icon: String, title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 11) {
                uiImage(icon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 28, height: 28)
                Text(title)
                    .font(.system(size: 15.5, weight: .bold))
                    .foregroundStyle(UI.text)
                Spacer()
            }
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBackground)
    }

    private func step(_ number: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(UI.link.opacity(0.10))
                    .frame(width: 26, height: 26)
                Text("\(number)")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(UI.link)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(UI.text)
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(UI.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func permissionRow(symbol: String, title: String, detail: String, action: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(UI.link)
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(UI.text)
                    Button("打开设置 >>") { action() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(UI.link)
                }
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(UI.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func pathRow(symbol: String, label: String, path: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(UI.tertiary)
                .frame(width: 18, alignment: .leading)
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(UI.secondary)
                .frame(width: 58, alignment: .leading)
            Text(path)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(UI.text)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func commandBox(_ command: String) -> some View {
        HStack(spacing: 10) {
            Text(command)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.9))
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("复制") {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(command, forType: .string)
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.75))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(red: 0.16, green: 0.17, blue: 0.19))
        )
        .padding(.top, 2)
    }
}

struct GuideAction: View {
    let title: String
    var color: Color = UI.link
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(color.opacity(hovering ? 0.75 : 1))
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(color.opacity(hovering ? 0.14 : 0.09))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(color.opacity(0.22), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
