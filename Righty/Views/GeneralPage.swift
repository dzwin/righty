import SwiftUI
import AppKit

// 通用设置页

struct GeneralPage: View {
    @EnvironmentObject var model: AppModel
    @State private var hoveredBlacklistPath: String?
    @State private var copiedEngineKey: String?
    @State private var copyResetWorkItem: DispatchWorkItem?

    private var lang: AppLanguage { model.config.language }

    var body: some View {
        VStack(spacing: 0) {
            GlassPageHeader(section: .general)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 16) {
                    if shouldShowReadinessCard {
                        quickReadinessCard
                    }
                    appearanceAndStartupCard
                    cloudMenuCard
                    blacklistCard
                    enginesAndPermissionsCard
                }
                .padding(.horizontal, 26)
                .padding(.top, 4)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onAppear {
            model.refreshExtensionState()
            model.refreshLaunchAtLoginState()
            model.refreshAccessibilityState()
            model.refreshFullDiskAccessState()
            model.refreshAutomationFinderStatus()
            model.refreshICloudDesktopStatus()
        }
        .onDisappear {
            copyResetWorkItem?.cancel()
            copyResetWorkItem = nil
        }
    }

    // MARK: 0. 快速就绪检查条（可收起）

    private struct ReadinessItem: Identifiable {
        let id: String
        let icon: String
        let tint: Color
        let title: String
        let detail: String
        let buttonTitle: String
        let buttonRole: GlassButtonRole
        let disabled: Bool
        let isCritical: Bool
        let action: () -> Void
    }

    private var readinessItems: [ReadinessItem] {
        var items: [ReadinessItem] = []
        if !model.extensionEnabled {
            items.append(ReadinessItem(
                id: "ext-disabled",
                icon: "bolt.slash.fill",
                tint: UI.orange,
                title: L10n.t("访达扩展未启用", "Finder extension is disabled", lang: lang),
                detail: L10n.t("启用并重启访达后，即可在访达右键菜单中看到小右键。", "Enable and restart Finder so Righty appears in Finder's context menu.", lang: lang),
                buttonTitle: L10n.t("启用并重启访达", "Enable & Restart", lang: lang),
                buttonRole: .primary,
                disabled: model.isExtensionBusy,
                isCritical: true,
                action: { model.enableExtension() }
            ))
        } else if model.extensionNeedsRestart {
            items.append(ReadinessItem(
                id: "ext-restart",
                icon: "arrow.clockwise.circle.fill",
                tint: UI.orange,
                title: L10n.t("重启一次访达即可出现右键菜单", "Restart Finder once to activate menu", lang: lang),
                detail: L10n.t("首次安装、更新版本或更换路径后需刷新访达进程，右键菜单才会加载。", "After installing, updating, or moving Righty, Finder must restart to load the extension.", lang: lang),
                buttonTitle: L10n.t("重启访达", "Restart Finder", lang: lang),
                buttonRole: .primary,
                disabled: model.isExtensionBusy,
                isCritical: true,
                action: { model.restartFinder() }
            ))
        }

        if model.isDesktopOrDocumentsInICloud && !model.config.cloudMenu.isAnyEnabled && !model.isReadinessTipDismissed("icloud-desktop") {
            items.append(ReadinessItem(
                id: "icloud-desktop",
                icon: "icloud.fill",
                tint: UI.link,
                title: L10n.t("检测到桌面或文稿已开启 iCloud 同步", "Desktop / Documents synced with iCloud", lang: lang),
                detail: L10n.t("macOS 限制第三方扩展在 iCloud 目录直接弹出右键菜单，开启下方快捷键即可在桌面/文稿呼出。", "macOS restricts Finder extensions inside iCloud folders. Enable Shift + Right-Click to open Righty there.", lang: lang),
                buttonTitle: L10n.t("开启 Shift + 右键", "Enable Shift + Right-Click", lang: lang),
                buttonRole: .primary,
                disabled: false,
                isCritical: false,
                action: {
                    var next = model.config.cloudMenu
                    next.enableModifierRightClick = true
                    next.modifier = .shift
                    model.config.cloudMenu = next
                }
            ))
        } else if model.config.cloudMenu.isAnyEnabled && !model.accessibilityGranted {
            items.append(ReadinessItem(
                id: "cloud-ax",
                icon: "hand.raised.fill",
                tint: UI.orange,
                title: L10n.t("云盘快捷菜单尚需辅助功能权限", "Cloud menu requires Accessibility permission", lang: lang),
                detail: L10n.t("授予辅助功能权限后，即可在 iCloud 桌面/文稿与 OneDrive 中响应快捷键。", "Grant Accessibility access so cloud shortcuts work in Finder and Desktop.", lang: lang),
                buttonTitle: L10n.t("前往授权", "Grant Access", lang: lang),
                buttonRole: .primary,
                disabled: false,
                isCritical: true,
                action: { model.openAccessibilitySettings() }
            ))
        }

        if model.automationFinderStatus == .denied {
            items.append(ReadinessItem(
                id: "automation-denied",
                icon: "exclamationmark.triangle.fill",
                tint: UI.red,
                title: L10n.t("「控制访达」自动化权限已被拒绝", "Finder Automation permission denied", lang: lang),
                detail: L10n.t("空白处新建文件、打开终端和云盘菜单需要读取当前访达目录，请在系统设置中重新勾选。", "Creating files in blank areas, opening terminals, and cloud menus need Finder Automation access.", lang: lang),
                buttonTitle: L10n.t("打开设置", "Open Settings", lang: lang),
                buttonRole: .normal,
                disabled: false,
                isCritical: true,
                action: { model.openAutomationSettings() }
            ))
        }

        if !model.launchAtLogin && !model.isReadinessTipDismissed("launch-login") {
            items.append(ReadinessItem(
                id: "launch-login",
                icon: "sunrise.fill",
                tint: UI.link,
                title: L10n.t("开机自动启动尚未开启", "Launch at Login is off", lang: lang),
                detail: L10n.t("开启后重启电脑自动静默驻留菜单栏，右键随时即点即用。", "Stay silently in the menu bar after reboot so actions respond immediately.", lang: lang),
                buttonTitle: L10n.t("立即开启", "Enable", lang: lang),
                buttonRole: .normal,
                disabled: false,
                isCritical: false,
                action: { model.setLaunchAtLogin(true) }
            ))
        }
        return items
    }

    private var shouldShowReadinessCard: Bool {
        !readinessItems.isEmpty
    }

    private var quickReadinessCard: some View {
        let items = readinessItems
        let optionalIDs = items.filter { !$0.isCritical }.map(\.id)
        return GlassSectionCard(
            icon: "ui_nav_help",
            title: L10n.t("快速就绪检查", "Quick Setup Check", lang: lang),
            accessory: {
                if !optionalIDs.isEmpty && optionalIDs.count == items.count {
                    GlassButton(title: L10n.t("暂不提示", "Dismiss Tips", lang: lang), systemImage: "xmark", role: .subtle) {
                        withAnimation(.easeOut(duration: 0.18)) {
                            for id in optionalIDs {
                                model.dismissReadinessTip(id)
                            }
                        }
                    }
                }
            }
        ) {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: 12) {
                        Image(systemName: item.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(item.tint)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(item.tint.opacity(0.14)))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(UI.text)
                            Text(item.detail)
                                .font(.system(size: 11.5))
                                .foregroundStyle(UI.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 10)

                        HStack(spacing: 6) {
                            GlassButton(
                                title: item.buttonTitle,
                                role: item.buttonRole,
                                disabled: item.disabled,
                                action: item.action
                            )
                            if !item.isCritical {
                                SubtleIconActionButton(
                                    systemImage: "xmark",
                                    tint: UI.tertiary,
                                    size: 24,
                                    iconSize: 10.5,
                                    helpText: L10n.t("隐藏此建议（可在「状态与说明」恢复）", "Dismiss tip (restorable in About & Status)", lang: lang)
                                ) {
                                    withAnimation(.easeOut(duration: 0.18)) {
                                        model.dismissReadinessTip(item.id)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 8)

                    if index < items.count - 1 {
                        glassDivider
                    }
                }
            }
        }
    }

    // MARK: 1. 语言、外观与启动

    private var appearanceAndStartupCard: some View {
        GlassSectionCard(icon: "ui_nav_general", title: L10n.t("外观与启动", "Appearance & Startup", lang: lang)) {
            VStack(spacing: 0) {
                settingRow(
                    title: L10n.t("界面与菜单语言", "Language", lang: lang),
                    subtitle: L10n.t("主窗口与访达右键菜单同步切换，自定义改名项保留原样", "Applies to both settings window and Finder context menu", lang: lang)
                ) {
                    LiquidGlassSegmentedControl(
                        options: AppLanguage.allCases,
                        selection: $model.config.language,
                        title: { L10n.languageTitle($0, lang: lang) }
                    )
                    .frame(width: 268)
                }

                glassDivider

                settingRow(
                    title: L10n.t("外观模式", "Appearance", lang: lang),
                    subtitle: L10n.t("实时切换液态玻璃浅色、深色或自动跟随系统", "Switch between light, dark, or system glass theme", lang: lang)
                ) {
                    LiquidGlassSegmentedControl(
                        options: AppAppearance.allCases,
                        selection: $model.config.appearance,
                        title: { L10n.appearanceTitle($0, lang: lang) }
                    )
                    .frame(width: 268)
                }

                glassDivider

                settingRow(
                    title: L10n.t("右键菜单生效范围", "Disk Scope", lang: lang),
                    subtitle: L10n.t("仅在系统盘生效，或同时覆盖外接移动硬盘 / U 盘", "Limit context menu to system disk or include external drives", lang: lang)
                ) {
                    LiquidGlassSegmentedControl(
                        options: DiskScope.allCases,
                        selection: $model.config.diskScope,
                        title: { L10n.diskScopeTitle($0, lang: lang) }
                    )
                    .frame(width: 328)
                }

                glassDivider

                settingSwitchRow(
                    title: L10n.t("开机自动启动", "Launch at Login", lang: lang),
                    subtitle: L10n.t("登录 macOS 时静默常驻顶部菜单栏，随时响应右键", "Stay silently in the menu bar when you sign in", lang: lang),
                    isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    )
                )

                glassDivider

                settingSwitchRow(
                    title: L10n.t("显示顶部菜单栏图标", "Show Menu Bar Icon", lang: lang),
                    subtitle: model.config.showMenuBarIcon
                        ? L10n.t("点窗口红叉只关窗口，图标常驻顶部菜单栏", "Closing this window keeps Righty active in the menu bar", lang: lang)
                        : L10n.t("已隐藏菜单栏图标，后续可从「应用程序 → 小右键」打开本窗口", "Menu bar icon hidden. Reopen Righty from /Applications anytime", lang: lang),
                    isOn: Binding(
                        get: { model.config.showMenuBarIcon },
                        set: { model.setShowMenuBarIconWithConfirmation($0) }
                    )
                )

                glassDivider

                settingSwitchRow(
                    title: L10n.t("显示右键菜单彩色图标", "Show Menu Icons", lang: lang),
                    subtitle: L10n.t("在访达右键菜单中为每项操作展示图标与官方 App 图标", "Display crisp icons and native app icons in Finder menu", lang: lang),
                    isOn: $model.config.showMenuIcons
                )

                glassDivider

                settingSwitchRow(
                    title: L10n.t("操作悬浮提示（HUD）", "Action Feedback HUD", lang: lang),
                    subtitle: L10n.t("拷贝路径、新建、压缩解压等操作完成时短暂浮窗提示，不抢焦点", "Show a subtle non-focus-stealing toast when actions complete", lang: lang),
                    isOn: $model.config.showActionHUD
                )

                glassDivider

                settingSwitchRow(
                    title: L10n.t("操作完成提示音", "Sound Feedback", lang: lang),
                    subtitle: L10n.t("拷贝路径、压缩、解压等后台操作完成后播放轻柔系统提示音", "Play a subtle system sound after actions finish", lang: lang),
                    isOn: $model.config.enableSoundFeedback
                )
            }
        }
    }

    // MARK: 2. 云盘目录快捷呼出（iCloud / OneDrive）

    private var cloudMenuCard: some View {
        GlassSectionCard(icon: "ui_common_dir", title: L10n.t("在 iCloud、OneDrive 文件夹中呼出菜单", "Cloud Folder Shortcut Menu (iCloud / OneDrive)", lang: lang)) {
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.t(
                    "macOS 14+ 系统限制第三方访达扩展在 iCloud 桌面/文稿与 OneDrive 同步目录弹出菜单。开启下方任一快捷方式后，在访达中左键选中文件（或点击空白处）再触发快捷键，即可呼出完整的小右键菜单（菜单顶部会显示当前作用目标）。",
                    "macOS 14+ restricts Finder Sync extensions inside iCloud Drive and OneDrive folders. Enable a shortcut below, then select files (or click blank space) in Finder and press it to open Righty's menu (the menu header shows the active target).",
                    lang: lang
                ))
                    .font(.system(size: 12))
                    .foregroundStyle(UI.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.t("按住修饰键 + 鼠标右键点击", "Modifier + Right-Click", lang: lang))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(UI.text)
                            Text(L10n.t("在访达或桌面按住指定修饰键并右键，立即弹出小右键菜单", "Hold the selected modifier key and right-click in Finder", lang: lang))
                                .font(.system(size: 11.5))
                                .foregroundStyle(UI.secondary)
                        }
                        Spacer()
                        Picker("", selection: $model.config.cloudMenu.modifier) {
                            ForEach(CloudTriggerModifier.allCases) { mod in
                                Text(L10n.cloudModifierTitle(mod, lang: lang)).tag(mod)
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)
                        .frame(width: 124)
                        .disabled(!model.config.cloudMenu.enableModifierRightClick)
                        .opacity(model.config.cloudMenu.enableModifierRightClick ? 1.0 : 0.45)
                        Toggle("", isOn: $model.config.cloudMenu.enableModifierRightClick)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                    .padding(.vertical, 8)

                    glassDivider

                    settingSwitchRow(
                        title: L10n.t("鼠标中键点击", "Middle-Click", lang: lang),
                        subtitle: L10n.t("在访达窗口或桌面直接按下鼠标滚轮中键呼出菜单", "Press the middle mouse button in Finder or Desktop", lang: lang),
                        isOn: $model.config.cloudMenu.enableMiddleClick
                    )
                }

                if model.config.cloudMenu.isAnyEnabled {
                    HStack(spacing: 10) {
                        StatusPill(
                            text: model.accessibilityGranted
                                ? L10n.t("辅助功能已授权 · 已生效", "Accessibility Granted", lang: lang)
                                : L10n.t("需授予辅助功能权限", "Accessibility Permission Needed", lang: lang),
                            tint: model.accessibilityGranted ? UI.green : UI.orange,
                            dot: true
                        )
                        Spacer()
                        if !model.accessibilityGranted {
                            GlassButton(title: L10n.t("前往辅助功能设置", "Open Accessibility", lang: lang), systemImage: "hand.raised.fill", role: .primary) {
                                model.openAccessibilitySettings()
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    // MARK: 3. 目录黑名单

    private var blacklistCard: some View {
        GlassSectionCard(
            icon: "ui_hide_hidden",
            title: L10n.t("目录黑名单", "Ignored Folders", lang: lang),
            accessory: {
                GlassButton(title: L10n.t("添加目录", "Add Folder", lang: lang), systemImage: "plus") {
                    model.addBlacklistDirectoriesViaPanel()
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.t(
                    "在黑名单目录及其子目录下右键时，自动隐藏小右键菜单（例如不希望打扰的特殊同步目录）。",
                    "Hide Righty's context menu inside these folders and their subfolders.",
                    lang: lang
                ))
                    .font(.system(size: 12))
                    .foregroundStyle(UI.secondary)

                if model.config.blacklistedDirs.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.shield")
                            .font(.system(size: 13))
                            .foregroundStyle(UI.tertiary)
                        Text(L10n.t("当前无黑名单目录，小右键在全部允许的目录中生效", "No ignored folders. Righty is active everywhere allowed.", lang: lang))
                            .font(.system(size: 12.5))
                            .foregroundStyle(UI.tertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(UI.glassInputFill.opacity(0.65))
                    )
                } else {
                    VStack(spacing: 0) {
                        let lastPath = model.config.blacklistedDirs.last
                        ForEach(model.config.blacklistedDirs, id: \.self) { path in
                            HStack(spacing: 10) {
                                Image(nsImage: UIAssetCache.shared.rowIcon(forFilePath: MenuModelBuilder.expandTildePath(path)))
                                    .resizable()
                                    .frame(width: 22, height: 22)
                                Text(path)
                                    .font(.system(size: 12.5, design: .monospaced))
                                    .foregroundStyle(UI.text)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                GlassButton(systemImage: "trash", role: .destructive) {
                                    model.removeBlacklistDir(path)
                                }
                                .opacity(hoveredBlacklistPath == path ? 1 : 0.7)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(hoveredBlacklistPath == path ? UI.rowHover : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .onHover { hoveredBlacklistPath = $0 ? path : nil }

                            if path != lastPath {
                                glassDivider
                            }
                        }
                    }
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(UI.glassInputFill.opacity(0.5))
                    )
                }
            }
        }
    }

    // MARK: 4. 本地引擎与系统权限

    private func copyInstallCommand(_ command: String, key: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(command, forType: .string)
        copiedEngineKey = key
        copyResetWorkItem?.cancel()
        let work = DispatchWorkItem { copiedEngineKey = nil }
        copyResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    private var enginesAndPermissionsCard: some View {
        let _ = model.assetRefreshToken
        return GlassSectionCard(
            icon: "ui_tool_grantWrite",
            title: L10n.t("本地引擎与系统权限", "Local Engines & Permissions", lang: lang),
            accessory: {
                GlassButton(title: L10n.t("重新检测", "Re-check", lang: lang), systemImage: "arrow.clockwise") {
                    model.refreshDetectedToolsNow()
                    model.refreshExtensionState()
                    model.refreshAccessibilityState()
                    model.refreshFullDiskAccessState()
                    model.refreshAutomationFinderStatus()
                    model.refreshICloudDesktopStatus()
                    model.notifyFinderCacheRefresh()
                }
            }
        ) {
            let has7z = UIAssetCache.shared.has7zTool()
            let hasWebP = UIAssetCache.shared.hasCWEBPTool()

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("7-Zip 多格式压缩解压引擎", "7-Zip Engine (7zz)", lang: lang))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(UI.text)
                        Text(has7z
                             ? L10n.t("7zz 已就绪 · 支持 7z / RAR / 加密压缩解压", "7zz ready · 7z, RAR, and encrypted archives enabled", lang: lang)
                             : L10n.t("未安装 · 终端执行 brew install sevenzip（需先安装 Homebrew）", "Not installed · run: brew install sevenzip (requires Homebrew)", lang: lang))
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(UI.secondary)
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 10)
                    if !has7z {
                        GlassButton(
                            title: copiedEngineKey == "7z" ? L10n.t("已复制", "Copied", lang: lang) : L10n.t("复制命令", "Copy", lang: lang),
                            systemImage: copiedEngineKey == "7z" ? "checkmark" : "doc.on.doc"
                        ) {
                            copyInstallCommand("brew install sevenzip", key: "7z")
                        }
                    }
                    StatusPill(
                        text: has7z ? L10n.t("已就绪", "Ready", lang: lang) : L10n.t("未安装", "Missing", lang: lang),
                        tint: has7z ? UI.green : UI.orange,
                        dot: true
                    )
                }
                .padding(.vertical, 8)

                glassDivider

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("WebP 图片编码引擎（支持 HEIC/PNG/JPG）", "WebP Encoder (cwebp)", lang: lang))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(UI.text)
                        Text(hasWebP
                             ? L10n.t("cwebp 已就绪 · 支持多格式互转 WebP", "cwebp ready · convert raster images to WebP", lang: lang)
                             : L10n.t("未安装 · 终端执行 brew install webp（需先安装 Homebrew）", "Not installed · run: brew install webp (requires Homebrew)", lang: lang))
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(UI.secondary)
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 10)
                    if !hasWebP {
                        GlassButton(
                            title: copiedEngineKey == "webp" ? L10n.t("已复制", "Copied", lang: lang) : L10n.t("复制命令", "Copy", lang: lang),
                            systemImage: copiedEngineKey == "webp" ? "checkmark" : "doc.on.doc"
                        ) {
                            copyInstallCommand("brew install webp", key: "webp")
                        }
                    }
                    StatusPill(
                        text: hasWebP ? L10n.t("已就绪", "Ready", lang: lang) : L10n.t("未安装", "Missing", lang: lang),
                        tint: hasWebP ? UI.green : UI.orange,
                        dot: true
                    )
                }
                .padding(.vertical, 8)

                glassDivider

                settingRow(
                    title: L10n.t("完全磁盘访问权限", "Full Disk Access", lang: lang),
                    subtitle: L10n.t("保障桌面、文稿、下载及受保护目录的文件读写、改图标与解压缩畅通", "Ensures smooth file operations, icons, and archives in protected folders", lang: lang)
                ) {
                    HStack(spacing: 8) {
                        StatusPill(
                            text: model.fullDiskAccessGranted
                                ? L10n.t("已授权", "Granted", lang: lang)
                                : L10n.t("未授权", "Not Granted", lang: lang),
                            tint: model.fullDiskAccessGranted ? UI.green : UI.orange,
                            dot: true
                        )
                        GlassButton(
                            title: model.fullDiskAccessGranted ? L10n.t("管理", "Manage", lang: lang) : L10n.t("打开设置", "Open Settings", lang: lang),
                            systemImage: "arrow.up.forward"
                        ) {
                            openExternal("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
                        }
                    }
                }

                glassDivider

                settingRow(
                    title: L10n.t("自动化 · 控制访达", "Automation · Finder", lang: lang),
                    subtitle: L10n.t("用于获取当前访达目录、新建文件定位与打开终端", "Required to detect active Finder folder and target actions", lang: lang)
                ) {
                    HStack(spacing: 8) {
                        switch model.automationFinderStatus {
                        case .granted:
                            StatusPill(text: L10n.t("已授权", "Granted", lang: lang), tint: UI.green, dot: true)
                        case .denied:
                            StatusPill(text: L10n.t("已被拒绝", "Denied", lang: lang), tint: UI.red, dot: true)
                        case .notDetermined:
                            StatusPill(text: L10n.t("按需弹窗", "Prompt on Use", lang: lang), tint: UI.tertiary, dot: true)
                        case .unknown:
                            EmptyView()
                        }
                        GlassButton(
                            title: model.automationFinderStatus == .granted ? L10n.t("管理", "Manage", lang: lang) : L10n.t("打开设置", "Open Settings", lang: lang),
                            systemImage: "arrow.up.forward"
                        ) {
                            model.openAutomationSettings()
                        }
                    }
                }

                glassDivider

                settingRow(
                    title: L10n.t("辅助功能权限", "Accessibility", lang: lang),
                    subtitle: model.accessibilityGranted
                        ? L10n.t("已授权 · 云盘快捷菜单与「新建后自动重命名」均可正常生效", "Granted · Cloud menu shortcuts and auto-rename are active", lang: lang)
                        : L10n.t("用于云盘快捷呼出菜单及「新建文件后自动进入重命名」", "Used for cloud folder shortcuts and auto-rename after creating files", lang: lang)
                ) {
                    HStack(spacing: 8) {
                        StatusPill(
                            text: model.accessibilityGranted
                                ? L10n.t("已授权", "Granted", lang: lang)
                                : L10n.t("未授权", "Not Granted", lang: lang),
                            tint: model.accessibilityGranted ? UI.green : UI.orange,
                            dot: true
                        )
                        GlassButton(
                            title: model.accessibilityGranted ? L10n.t("管理", "Manage", lang: lang) : L10n.t("打开设置", "Open Settings", lang: lang),
                            systemImage: "arrow.up.forward"
                        ) {
                            model.openAccessibilitySettings()
                        }
                    }
                }

                glassDivider

                settingRow(
                    title: L10n.t("访达扩展开关", "Finder Extensions", lang: lang),
                    subtitle: L10n.t(
                        "macOS 15+：「通用 → 登录项与扩展 → 访达扩展」；macOS 14：「隐私与安全性 → 扩展 → 已添加的扩展」",
                        "macOS 15+: General → Login Items & Extensions → Finder; macOS 14: Privacy & Security → Extensions → Added Extensions",
                        lang: lang
                    )
                ) {
                    let isHealthy = model.extensionEnabled && !model.extensionNeedsRestart
                    HStack(spacing: 8) {
                        StatusPill(
                            text: model.extensionState,
                            tint: isHealthy ? UI.green : UI.orange,
                            dot: true
                        )
                        GlassButton(
                            title: L10n.t("打开设置", "Open Settings", lang: lang),
                            systemImage: "arrow.up.forward"
                        ) {
                            model.openExtensionSettings()
                        }
                    }
                }
            }
        }
    }

    // MARK: 行构建辅助

    private var glassDivider: some View {
        Rectangle()
            .fill(UI.hairline)
            .frame(height: 0.7)
            .padding(.vertical, 2)
    }

    private func settingRow<Control: View>(title: String, subtitle: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(UI.text)
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(UI.secondary)
            }
            Spacer(minLength: 12)
            control()
        }
        .padding(.vertical, 8)
    }

    private func settingSwitchRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        settingRow(title: title, subtitle: subtitle) {
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}
