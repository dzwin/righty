import SwiftUI
import AppKit

// MARK: - 使用说明页

struct GuidePage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                section("扩展状态") {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 8, height: 8)
                        Text("访达扩展：\(model.extensionState)")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(UI.text)
                    }
                    .padding(.bottom, 14)
                    HStack(spacing: 26) {
                        LinkButton("启用扩展") { model.enableExtension() }
                        LinkButton("重启访达") { model.restartFinder() }
                        LinkButton("停用扩展") { model.disableExtension() }
                    }
                    .padding(.bottom, 14)
                    Text("若右键菜单里没有出现小右键的项，先点「重启访达」。同时启用超级右键等其他右键工具时，可能互相挤占同一目录的菜单，停用其一即可。")
                        .font(.system(size: 12.5))
                        .foregroundStyle(UI.secondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Text("/usr/bin/pluginkit -e use -i \(model.extensionBundleID)")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(UI.secondary)
                            .textSelection(.enabled)
                        Button("复制") {
                            let pb = NSPasteboard.general
                            pb.clearContents()
                            pb.setString("/usr/bin/pluginkit -e use -i \(model.extensionBundleID)", forType: .string)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(UI.link)
                    }
                    .padding(.top, 10)
                }

                divider

                section("权限") {
                    Text("在桌面、文稿、下载等受保护目录执行操作时，macOS 可能要求授权。首次在访达窗口空白处右键执行动作时，会请求「控制访达」的自动化权限，用于定位当前窗口所在目录。")
                        .font(.system(size: 13))
                        .foregroundStyle(UI.secondary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 16)
                    HStack(spacing: 26) {
                        LinkButton("打开完全磁盘访问权限设置") {
                            openExternal("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
                        }
                        LinkButton("打开自动化设置") {
                            openExternal("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
                        }
                    }
                }

                divider

                section("文件位置") {
                    pathRow(label: "配置文件", path: ConfigStore.fileURL.path)
                    pathRow(label: "操作日志", path: ConfigStore.directoryURL.appendingPathComponent("log.txt").path)
                    LinkButton("打开配置文件夹") {
                        try? FileManager.default.createDirectory(at: ConfigStore.directoryURL, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(ConfigStore.directoryURL)
                    }
                    .padding(.top, 14)
                    Text("主窗口中的修改会立即写回配置，右键菜单每次弹出时重新读取。")
                        .font(.system(size: 12.5))
                        .foregroundStyle(UI.secondary)
                        .padding(.top, 12)
                }

                divider

                section("关于") {
                    Text("小右键 Righty \(rightyVersion)")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(UI.text)
                        .padding(.bottom, 10)
                    Text("开源的 macOS 访达右键菜单工具，功能参考超级右键。")
                        .font(.system(size: 13))
                        .foregroundStyle(UI.secondary)
                        .padding(.bottom, 14)
                    HStack(spacing: 26) {
                        LinkButton("GitHub 仓库") { openExternal(rightyRepoURL) }
                        LinkButton("查看使用说明") { openExternal(rightyRepoURL + "#readme") }
                        if let url = URL(string: "https://github.com/dzwin/righty/issues") {
                            LinkButton("反馈问题") { NSWorkspace.shared.open(url) }
                        }
                    }
                    if !model.lastMessage.isEmpty {
                        Text(model.lastMessage)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(UI.secondary)
                            .textSelection(.enabled)
                            .padding(.top, 14)
                    }
                }
            }
            .padding(.horizontal, 46)
            .padding(.top, 42)
            .padding(.bottom, 44)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var statusColor: Color {
        if model.extensionState.contains("已启用") || model.extensionState.contains("运行中") {
            return UI.green
        }
        return UI.orange
    }

    private var divider: some View {
        Rectangle()
            .fill(UI.border)
            .frame(height: 1)
            .padding(.vertical, 26)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(UI.text)
                .padding(.bottom, 16)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pathRow(label: String, path: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(UI.secondary)
                .frame(width: 64, alignment: .leading)
            Text(path)
                .font(.system(size: 12.5, design: .monospaced))
                .foregroundStyle(UI.text)
                .textSelection(.enabled)
        }
        .padding(.bottom, 8)
    }
}
