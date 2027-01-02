import SwiftUI
import AppKit

// 状态与说明页

struct GuidePage: View {
    @EnvironmentObject var model: AppModel
    @State private var copiedCommand = false
    @State private var showManualTerminalFix = false
    @State private var copyResetWorkItem: DispatchWorkItem?

    private var lang: AppLanguage { model.config.language }

    var body: some View {
        VStack(spacing: 0) {
            GlassPageHeader(section: .guide) {
                GlassButton(title: L10n.t("GitHub 仓库", "GitHub", lang: lang), systemImage: "safari") {
                    openExternal(rightyRepoURL)
                }
                GlassButton(title: L10n.t("反馈问题", "Report Issue", lang: lang), systemImage: "exclamationmark.bubble") {
                    openExternal(rightyRepoURL + "/issues")
                }
            }

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 16) {
                    heroCard
                    extensionCard
                    quickGuideCard
                    filesCard
                    uninstallCard
                }
                .padding(.horizontal, 26)
                .padding(.top, 4)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onAppear {
            model.refreshExtensionState()
        }
        .onDisappear {
            copyResetWorkItem?.cancel()
            copyResetWorkItem = nil
        }
    }

    private var heroCard: some View {
        HStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 72, height: 72)
                .shadow(color: UI.accent.opacity(0.30), radius: 12, x: 0, y: 5)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Text(L10n.t("小右键 Righty", "Righty", lang: lang))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(UI.text)
                    StatusPill(text: "v\(rightyVersion)", tint: UI.link)
                }
                Text(L10n.t(
                    "为 macOS 访达打造的开源纯净右键增强工具。零广告、零账号、纯本地原生运行，支持中英双语、深浅液态玻璃与 36 款主流开发工具。",
                    "Open-source, ad-free Finder context menu enhancement built natively for macOS with bilingual UI, dark/light glass themes, and 36 developer tools.",
                    lang: lang
                ))
                    .font(.system(size: 12.5))
                    .foregroundStyle(UI.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    GlassButton(
                        title: model.isCheckingUpdate
                            ? L10n.t("正在检查…", "Checking…", lang: lang)
                            : L10n.t("检查更新", "Check for Updates", lang: lang),
                        systemImage: "arrow.down.circle",
                        disabled: model.isCheckingUpdate
                    ) {
                        model.checkForUpdates(presentAlert: false)
                    }

                    if let status = model.updateStatus {
                        switch status {
                        case .upToDate(let ver):
                            StatusPill(text: L10n.t("已是最新 v\(ver)", "Up to date (v\(ver))", lang: lang), tint: UI.green, dot: true)
                        case .updateAvailable(let ver, let url):
                            StatusPill(text: L10n.t("发现新版本 \(ver)", "New version \(ver)", lang: lang), tint: UI.orange, dot: true)
                            GlassButton(title: L10n.t("前往下载", "Download", lang: lang), systemImage: "arrow.up.forward", role: .primary) {
                                openExternal(url)
                            }
                        case .failed:
                            EmptyView()
                        }
                    }
                }
                .padding(.top, 2)

                if case .failed(let msg) = model.updateStatus {
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(UI.red)
                        Text(msg)
                            .font(.system(size: 11.5))
                            .foregroundStyle(UI.red)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        GlassButton(
                            title: L10n.t("打开 Releases", "Open GitHub Releases", lang: lang),
                            systemImage: "arrow.up.forward"
                        ) {
                            openExternal(VersionCompare.fallbackReleasePageURL)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(UI.red.opacity(0.10))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(UI.red.opacity(0.24), lineWidth: 0.7)
                    )
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(cornerRadius: 16, elevated: true)
    }

    private var extensionCard: some View {
        let isHealthy = model.extensionEnabled && !model.extensionNeedsRestart
        return GlassSectionCard(
            icon: "ui_tool_fileInfo",
            title: L10n.t("访达扩展健康状态", "Finder Extension Status", lang: lang),
            accessory: {
                StatusPill(
                    text: model.extensionState,
                    tint: isHealthy ? UI.green : UI.orange,
                    dot: true
                )
            }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    if !model.extensionEnabled {
                        GlassButton(title: L10n.t("启用并重启访达", "Enable & Restart Finder", lang: lang), systemImage: "play.circle.fill", role: .primary, disabled: model.isExtensionBusy) {
                            model.enableExtension()
                        }
                    }
                    GlassButton(
                        title: L10n.t("重启访达", "Restart Finder", lang: lang),
                        systemImage: "arrow.clockwise",
                        role: model.extensionNeedsRestart ? .primary : .normal,
                        disabled: model.isExtensionBusy
                    ) {
                        model.restartFinder()
                    }
                    GlassButton(
                        title: L10n.t("扩展设置", "Extension Settings", lang: lang),
                        systemImage: "arrow.up.forward"
                    ) {
                        model.openExtensionSettings()
                    }
                    Spacer()
                    if model.extensionEnabled {
                        GlassButton(title: L10n.t("停用访达扩展", "Disable Extension", lang: lang), systemImage: "pause.circle", role: .destructive, disabled: model.isExtensionBusy) {
                            confirmDisableExtension()
                        }
                    }
                }

                Text(L10n.t(
                    "右键菜单未刷新时点击上方「重启访达」即可生效；也可前往系统设置手动确认开关（macOS 15+：通用 → 登录项与扩展 → 访达扩展；macOS 14：隐私与安全性 → 扩展 → 已添加的扩展）。",
                    "Click Restart Finder above if the context menu does not refresh. You can also check System Settings manually (macOS 15+: General → Login Items & Extensions → Finder Extensions; macOS 14: Privacy & Security → Extensions → Added Extensions).",
                    lang: lang
                ))
                    .font(.system(size: 12))
                    .foregroundStyle(UI.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        showManualTerminalFix.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showManualTerminalFix ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(UI.tertiary)
                            .frame(width: 12)
                        Image(systemName: "terminal")
                            .font(.system(size: 11.5))
                            .foregroundStyle(UI.secondary)
                        Text(L10n.t("手动终端修复命令（高级）", "Manual Terminal Fix (Advanced)", lang: lang))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(UI.secondary)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showManualTerminalFix {
                    let cmd = "/usr/bin/pluginkit -a \"\(model.extensionBundlePath)\" && /usr/bin/pluginkit -e use -i \(model.extensionBundleID) && killall Finder"
                    HStack(spacing: 10) {
                        Text(cmd)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(UI.text)
                            .textSelection(.enabled)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        GlassButton(
                            title: copiedCommand ? L10n.t("已复制", "Copied", lang: lang) : L10n.t("复制命令", "Copy", lang: lang),
                            systemImage: copiedCommand ? "checkmark" : "doc.on.doc",
                            role: .normal
                        ) {
                            let pb = NSPasteboard.general
                            pb.clearContents()
                            pb.setString(cmd, forType: .string)
                            copiedCommand = true
                            copyResetWorkItem?.cancel()
                            let work = DispatchWorkItem { copiedCommand = false }
                            copyResetWorkItem = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(UI.glassInputFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(UI.glassStrokeBottom, lineWidth: 0.7)
                    )
                }

                if !model.lastMessage.isEmpty {
                    Text(model.lastMessage)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(UI.secondary)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var quickGuideCard: some View {
        GlassSectionCard(
            icon: "ui_nav_help",
            title: L10n.t("快速上手", "Quick Start", lang: lang),
            accessory: {
                if model.hasDismissedReadinessTips {
                    GlassButton(title: L10n.t("恢复就绪提示", "Show Setup Check", lang: lang), systemImage: "arrow.counterclockwise", role: .subtle) {
                        model.resetDismissedReadinessTips()
                        model.showHUD(
                            L10n.t("已恢复「通用设置」中的就绪提示", "Restored Setup Check tips in General", lang: lang),
                            systemImage: "checkmark.circle.fill"
                        )
                    }
                }
            }
        ) {
            HStack(alignment: .top, spacing: 14) {
                guideStepTile(
                    number: "1",
                    title: L10n.t("自由定制菜单", "Customize Menus", lang: lang),
                    detail: L10n.t("在左侧各页配置新建模板、发送目录、文件夹图标与工具箱，关闭窗口后常驻顶部菜单栏。", "Configure templates, send-to targets, folder icons, and toolbox items. Closing this window keeps Righty running in the menu bar.", lang: lang)
                )
                guideStepTile(
                    number: "2",
                    title: L10n.t("访达直接右键", "Right-Click in Finder", lang: lang),
                    detail: L10n.t("空白处或选中文件右键即用；默认折叠分组保持清爽，也可在工具箱自由开关折叠。", "Works on files and blank areas. Groups fold cleanly by default and can be toggled in Toolbox.", lang: lang)
                )
                guideStepTile(
                    number: "3",
                    title: L10n.t("云盘与全局服务", "Cloud & Global Services", lang: lang),
                    detail: L10n.t("iCloud / OneDrive 可用「通用设置」云盘快捷键呼出；任意 App 划选文本支持「服务 → 小右键：转换成二维码」（系统服务菜单名称跟随 macOS 系统语言）。", "Use the cloud shortcut in General for iCloud/OneDrive. Select text in any app and invoke Services → Righty: Generate QR Code (Services menu language follows macOS system language).", lang: lang)
                )
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func guideStepTile(number: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(number)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(
                    Circle().fill(
                        LinearGradient(colors: [UI.accent, UI.accentCyan], startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                )
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(UI.text)
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundStyle(UI.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(UI.glassInputFill.opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(UI.hairline, lineWidth: 0.7)
        )
    }

    private var filesCard: some View {
        GlassSectionCard(
            icon: "ui_folder",
            title: L10n.t("本地配置与日志", "Configuration & Logs", lang: lang),
            accessory: {
                HStack(spacing: 8) {
                    GlassButton(title: L10n.t("导出配置", "Export", lang: lang), systemImage: "square.and.arrow.up") {
                        model.exportConfigViaPanel()
                    }
                    GlassButton(title: L10n.t("导入配置", "Import", lang: lang), systemImage: "square.and.arrow.down") {
                        model.importConfigViaPanel()
                    }
                    GlassButton(title: L10n.t("在访达中打开", "Reveal", lang: lang), systemImage: "folder") {
                        try? FileManager.default.createDirectory(at: ConfigStore.directoryURL, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(ConfigStore.directoryURL)
                    }
                }
            }
        ) {
            VStack(spacing: 10) {
                pathRow(label: L10n.t("配置文件", "Config", lang: lang), path: ConfigStore.fileURL.path)
                pathRow(label: L10n.t("运行日志", "Log", lang: lang), path: ConfigStore.directoryURL.appendingPathComponent("log.txt").path)
            }
        }
    }

    private var uninstallCard: some View {
        GlassSectionCard(
            icon: "ui_tool_permanentDelete",
            title: L10n.t("彻底卸载小右键", "Clean Uninstall", lang: lang),
            accessory: {
                GlassButton(title: L10n.t("准备卸载…", "Prepare for Uninstall…", lang: lang), systemImage: "trash", role: .destructive) {
                    confirmPrepareForUninstall()
                }
            }
        ) {
            Text(L10n.t(
                "直接把应用拖入废纸篓可能会残留访达扩展注册与登录项。点击「准备卸载…」将先注销访达扩展、移除开机自启、重启访达并退出程序，之后再将「应用程序」中的小右键移入废纸篓即可干净卸载。",
                "Dragging Righty.app to the Trash directly can leave Finder extension registrations and login items behind. Click Prepare for Uninstall… to unregister the extension, remove the login item, restart Finder, and quit Righty cleanly before moving Righty.app to the Trash.",
                lang: lang
            ))
                .font(.system(size: 12))
                .foregroundStyle(UI.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func confirmDisableExtension() {
        let alert = NSAlert()
        model.applyAppearance(to: alert)
        alert.alertStyle = .warning
        alert.messageText = L10n.t("停用访达扩展？", "Disable Finder Extension?", lang: lang)
        alert.informativeText = L10n.t(
            "停用后，访达右键菜单将不再显示小右键（需重启一次访达生效）。你可随时在此页或左侧底栏重新启用。",
            "Righty will stop appearing in Finder's context menu after Finder restarts. You can re-enable it anytime here or from the sidebar.",
            lang: lang
        )
        let cancelButton = alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
        cancelButton.keyEquivalent = "\u{1b}"
        let disableButton = alert.addButton(withTitle: L10n.t("停用", "Disable", lang: lang))
        disableButton.hasDestructiveAction = true
        disableButton.keyEquivalent = ""

        if alert.runModal() == .alertSecondButtonReturn {
            model.disableExtension()
        }
    }

    private func confirmPrepareForUninstall() {
        let alert = NSAlert()
        model.applyAppearance(to: alert)
        alert.alertStyle = .warning
        alert.messageText = L10n.t("准备卸载小右键？", "Prepare Righty for Uninstall?", lang: lang)
        alert.informativeText = L10n.t(
            "将停用并注销访达扩展、取消开机自动启动、重启访达并退出小右键。完成后请将「应用程序」中的小右键拖入废纸篓。",
            "This will disable and unregister the Finder extension, remove Launch at Login, restart Finder, and quit Righty. Afterward, drag Righty.app from /Applications to the Trash.",
            lang: lang
        )
        let removeDataCheck = NSButton(
            checkboxWithTitle: L10n.t("同时删除本地配置、自定义图标与运行日志", "Also remove settings, custom icons, and logs", lang: lang),
            target: nil,
            action: nil
        )
        removeDataCheck.state = .off
        removeDataCheck.sizeToFit()
        alert.accessoryView = removeDataCheck

        let cancelButton = alert.addButton(withTitle: L10n.t("取消", "Cancel", lang: lang))
        cancelButton.keyEquivalent = "\u{1b}"
        let proceedButton = alert.addButton(withTitle: L10n.t("停用并退出", "Disable & Quit", lang: lang))
        proceedButton.hasDestructiveAction = true
        proceedButton.keyEquivalent = ""

        if alert.runModal() == .alertSecondButtonReturn {
            model.prepareForUninstall(removeUserData: removeDataCheck.state == .on)
        }
    }

    private func pathRow(label: String, path: String) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(UI.secondary)
                .frame(width: 58, alignment: .leading)
            Text(path)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(UI.text)
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
        }
    }
}
