import SwiftUI
import AppKit

// 左侧导航栏

struct SidebarView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @Binding var section: SidebarSection

    var body: some View {
        VStack(spacing: 0) {
            // 顶部品牌区（支持拖拽移动窗口）
            VStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 62, height: 62)
                    .shadow(color: UI.accent.opacity(0.28), radius: 10, x: 0, y: 4)

                VStack(spacing: 3) {
                    Text(L10n.appName(lang: model.config.language))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(UI.text)

                    HStack(spacing: 6) {
                        Text("v\(rightyVersion)")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(UI.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(UI.glassInputFill))

                        Button {
                            openExternal(rightyRepoURL)
                        } label: {
                            Text("GitHub")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(UI.link)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 42)
            .padding(.bottom, 18)
            .background(WindowDragArea())

            // 导航胶囊列表
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(SidebarSection.allCases) { item in
                        SidebarNavRow(
                            item: item,
                            selected: section == item,
                            badgeCount: badgeCount(for: item),
                            badgeHelp: badgeHelp(for: item)
                        ) {
                            NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                                section = item
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }

            Spacer(minLength: 8)

            // 底部扩展状态卡片
            extensionDock
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
        }
        .frame(width: 228)
        .frame(maxHeight: .infinity)
        .background(
            ZStack {
                LinearGradient(
                    colors: [UI.sidebarCanvasTop, UI.sidebarCanvasBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
                LinearGradient(
                    colors: [
                        Color.white.opacity(colorScheme == .dark ? 0.04 : 0.24),
                        Color.clear,
                        UI.accent.opacity(colorScheme == .dark ? 0.06 : 0.07)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .ignoresSafeArea()
        )
    }

    private func badgeCount(for item: SidebarSection) -> Int? {
        switch item {
        case .newFiles:
            return model.config.newFileTypes.filter { $0.enabled && !$0.normalizedExt.isEmpty }.count
        case .toolbox:
            return model.config.toolboxItems.filter(\.enabled).count + model.config.customOpenApps.filter(\.enabled).count
        case .fileIcons:
            return model.config.enableFileIconMenu ? model.config.folderIcons.filter(\.enabled).count : 0
        default:
            return nil
        }
    }

    private func badgeHelp(for item: SidebarSection) -> String? {
        guard let count = badgeCount(for: item) else { return nil }
        let lang = model.config.language
        switch item {
        case .newFiles:
            return L10n.t("已启用 \(count) 种新建文件类型", "\(count) file types enabled", lang: lang)
        case .toolbox:
            return L10n.t("已启用 \(count) 项工具箱功能", "\(count) toolbox items enabled", lang: lang)
        case .fileIcons:
            return L10n.t("已启用 \(count) 款文件夹图标", "\(count) folder icons enabled", lang: lang)
        default:
            return nil
        }
    }

    private var extensionDock: some View {
        let lang = model.config.language
        let isHealthy = model.extensionEnabled && !model.extensionNeedsRestart
        let statusTint = isHealthy ? UI.green : UI.orange
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Circle()
                    .fill(statusTint)
                    .frame(width: 7, height: 7)
                    .shadow(color: statusTint.opacity(0.60), radius: 3.5)

                VStack(alignment: .leading, spacing: 1) {
                    Text(L10n.t("访达扩展", "Finder Extension", lang: lang))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(UI.text)
                        .lineLimit(1)
                    Text(model.extensionState)
                        .font(.system(size: 10.5))
                        .foregroundStyle(statusTint)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if isHealthy {
                    SubtleIconActionButton(
                        systemImage: "arrow.clockwise",
                        tint: UI.secondary,
                        size: 26,
                        iconSize: 11.5,
                        disabled: model.isExtensionBusy,
                        helpText: L10n.t("重启访达以刷新右键菜单", "Restart Finder to refresh context menu", lang: lang)
                    ) {
                        model.restartFinder()
                    }
                    .accessibilityLabel(L10n.t("重启访达", "Restart Finder", lang: lang))
                }
            }

            if !model.extensionEnabled {
                GlassButton(
                    title: L10n.t("启用并重启访达", "Enable & Restart", lang: lang),
                    systemImage: "bolt.fill",
                    role: .primary,
                    disabled: model.isExtensionBusy,
                    fullWidth: true
                ) {
                    model.enableExtension()
                }
            } else if model.extensionNeedsRestart {
                GlassButton(
                    title: L10n.t("重启访达以生效", "Restart Finder to Apply", lang: lang),
                    systemImage: "arrow.clockwise",
                    role: .primary,
                    disabled: model.isExtensionBusy,
                    fullWidth: true
                ) {
                    model.restartFinder()
                }
                .help(L10n.t("重启访达以刷新右键菜单", "Restart Finder to refresh context menu", lang: lang))
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, isHealthy ? 8 : 11)
        .liquidGlassCard(cornerRadius: isHealthy ? 11 : 12)
    }
}

private struct SidebarNavRow: View {
    @EnvironmentObject var model: AppModel
    let item: SidebarSection
    let selected: Bool
    let badgeCount: Int?
    let badgeHelp: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                uiImage(item.iconName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 24, height: 24)

                Text(item.title(lang: model.config.language))
                    .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? UI.text : UI.text.opacity(0.82))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let count = badgeCount {
                    Text("\(count)")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(selected ? UI.link : UI.tertiary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule().fill(selected ? UI.link.opacity(0.16) : UI.glassInputFill.opacity(0.75))
                        )
                        .help(badgeHelp ?? "")
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 38)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(rowBackground)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        selected
                            ? LinearGradient(colors: [UI.glassStrokeTop, UI.accent.opacity(0.28)], startPoint: .top, endPoint: .bottom)
                            : LinearGradient(colors: [Color.clear, Color.clear], startPoint: .top, endPoint: .bottom),
                        lineWidth: 0.9
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.14), value: hovering)
    }

    @ViewBuilder
    private var rowBackground: some View {
        if selected {
            ZStack {
                UI.glassCardElevated
                LinearGradient(
                    colors: [UI.accent.opacity(0.14), UI.accentCyan.opacity(0.06)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        } else if hovering {
            UI.rowHover
        } else {
            Color.clear
        }
    }
}
