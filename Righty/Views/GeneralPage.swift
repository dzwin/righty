import SwiftUI
import AppKit

// 通用设置页

struct GeneralPage: View {
    @EnvironmentObject var model: AppModel
    @State private var hoveredBlacklistPath: String?
    @State private var copiedEngineKey: String?
    @State private var copyResetWorkItem: DispatchWorkItem?

    var body: some View {
        VStack(spacing: 0) {
            GlassPageHeader(section: .general)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 16) {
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
        }
        .onDisappear {
            copyResetWorkItem?.cancel()
            copyResetWorkItem = nil
        }
    }

    // MARK: 1. 外观与启动

    private var appearanceAndStartupCard: some View {
        GlassSectionCard(icon: "ui_nav_general", title: "外观与启动") {
            VStack(spacing: 0) {
                settingRow(title: "外观模式", subtitle: "实时切换液态玻璃浅色、深色或自动跟随系统") {
                    Picker("", selection: $model.config.appearance) {
                        ForEach(AppAppearance.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 268)
                }

                glassDivider

                settingRow(title: "右键菜单生效范围", subtitle: "仅在系统盘生效，或同时覆盖外接移动硬盘 / U 盘") {
                    Picker("", selection: $model.config.diskScope) {
                        ForEach(DiskScope.allCases) { scope in
                            Text(scope.title).tag(scope)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 316)
                }

                glassDivider

                settingSwitchRow(
                    title: "开机自动启动",
                    subtitle: "登录 macOS 时静默常驻顶部菜单栏，随时响应右键",
                    isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }
                    )
                )

                glassDivider

                settingSwitchRow(
                    title: "显示顶部菜单栏图标",
                    subtitle: model.config.showMenuBarIcon
                        ? "点窗口红叉只关窗口，图标常驻顶部菜单栏"
                        : "已隐藏菜单栏图标，后续可从「应用程序 → 小右键」打开本窗口",
                    isOn: $model.config.showMenuBarIcon
                )

                glassDivider

                settingSwitchRow(
                    title: "显示右键菜单彩色图标",
                    subtitle: "在访达右键菜单中为每项操作展示 Apple 液态玻璃徽章与官方 App 图标",
                    isOn: $model.config.showMenuIcons
                )

                glassDivider

                settingSwitchRow(
                    title: "操作完成提示音",
                    subtitle: "拷贝路径、压缩、解压等后台操作完成后播放轻柔系统提示音",
                    isOn: $model.config.enableSoundFeedback
                )
            }
        }
    }

    // MARK: 2. 云盘目录快捷呼出（iCloud / OneDrive）

    private var cloudMenuCard: some View {
        GlassSectionCard(icon: "ui_common_dir", title: "在 iCloud、OneDrive 文件夹中呼出菜单") {
            VStack(alignment: .leading, spacing: 12) {
                Text("macOS 14+ 系统限制第三方访达扩展在 iCloud 桌面/文稿与 OneDrive 同步目录弹出菜单。开启下方任一快捷方式后，即可在云盘目录直接呼出完整的小右键菜单。")
                    .font(.system(size: 12))
                    .foregroundStyle(UI.secondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("按住修饰键 + 鼠标右键点击")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(UI.text)
                            Text("在访达或桌面按住指定修饰键并右键，立即弹出小右键菜单")
                                .font(.system(size: 11.5))
                                .foregroundStyle(UI.secondary)
                        }
                        Spacer()
                        Picker("", selection: $model.config.cloudMenu.modifier) {
                            ForEach(CloudTriggerModifier.allCases) { mod in
                                Text(mod.title).tag(mod)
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
                        title: "鼠标中键点击",
                        subtitle: "在访达窗口或桌面直接按下鼠标滚轮中键呼出菜单",
                        isOn: $model.config.cloudMenu.enableMiddleClick
                    )
                }

                if model.config.cloudMenu.isAnyEnabled {
                    HStack(spacing: 10) {
                        StatusPill(
                            text: model.accessibilityGranted ? "辅助功能已授权 · 已生效" : "需授予辅助功能权限",
                            tint: model.accessibilityGranted ? UI.green : UI.orange,
                            dot: true
                        )
                        Spacer()
                        if !model.accessibilityGranted {
                            GlassButton(title: "前往辅助功能设置", systemImage: "hand.raised.fill", role: .primary) {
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
            title: "目录黑名单",
            accessory: {
                GlassButton(title: "添加目录", systemImage: "plus") {
                    model.addBlacklistDirectoriesViaPanel()
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text("在黑名单目录及其子目录下右键时，自动隐藏小右键菜单（例如不希望打扰的特殊同步目录）。")
                    .font(.system(size: 12))
                    .foregroundStyle(UI.secondary)

                if model.config.blacklistedDirs.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.shield")
                            .font(.system(size: 13))
                            .foregroundStyle(UI.tertiary)
                        Text("当前无黑名单目录，小右键在全部允许的目录中生效")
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
                                Image(nsImage: UIAssetCache.shared.icon(forFilePath: path))
                                    .resizable()
                                    .interpolation(.high)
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
            title: "本地引擎与系统权限",
            accessory: {
                GlassButton(title: "重新检测", systemImage: "arrow.clockwise") {
                    UIAssetCache.shared.invalidateDynamicStatus()
                    model.refreshAccessibilityState()
                    model.prewarmAssetsAndNotify(config: model.config)
                }
            }
        ) {
            let has7z = UIAssetCache.shared.has7zTool()
            let hasWebP = UIAssetCache.shared.hasCWEBPTool()

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("7-Zip 多格式压缩解压引擎")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(UI.text)
                        Text(has7z ? "7zz 已就绪 · 支持 7z / RAR / 加密压缩解压" : "未安装 · 终端执行 brew install sevenzip")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(UI.secondary)
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 10)
                    if !has7z {
                        GlassButton(
                            title: copiedEngineKey == "7z" ? "已复制" : "复制命令",
                            systemImage: copiedEngineKey == "7z" ? "checkmark" : "doc.on.doc"
                        ) {
                            copyInstallCommand("brew install sevenzip", key: "7z")
                        }
                    }
                    StatusPill(text: has7z ? "已就绪" : "未安装", tint: has7z ? UI.green : UI.orange, dot: true)
                }
                .padding(.vertical, 8)

                glassDivider

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("WebP 图片编码引擎（支持 HEIC/PNG/JPG）")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(UI.text)
                        Text(hasWebP ? "cwebp 已就绪 · 支持多格式互转 WebP" : "未安装 · 终端执行 brew install webp")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(UI.secondary)
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 10)
                    if !hasWebP {
                        GlassButton(
                            title: copiedEngineKey == "webp" ? "已复制" : "复制命令",
                            systemImage: copiedEngineKey == "webp" ? "checkmark" : "doc.on.doc"
                        ) {
                            copyInstallCommand("brew install webp", key: "webp")
                        }
                    }
                    StatusPill(text: hasWebP ? "已就绪" : "未安装", tint: hasWebP ? UI.green : UI.orange, dot: true)
                }
                .padding(.vertical, 8)

                glassDivider

                permissionActionRow(
                    title: "完全磁盘访问权限",
                    subtitle: "保障桌面、文稿、下载及受保护目录的文件读写、改图标与解压缩畅通",
                    buttonTitle: "打开设置"
                ) {
                    openExternal("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
                }

                glassDivider

                permissionActionRow(
                    title: "自动化 · 控制访达",
                    subtitle: "用于获取当前访达目录、新建文件定位与打开终端",
                    buttonTitle: "打开设置"
                ) {
                    openExternal("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
                }

                glassDivider

                settingRow(
                    title: "辅助功能权限",
                    subtitle: model.accessibilityGranted
                        ? "已授权 · 云盘快捷菜单与「新建后自动重命名」均可正常生效"
                        : "用于云盘快捷呼出菜单及「新建文件后自动进入重命名」"
                ) {
                    HStack(spacing: 8) {
                        if model.accessibilityGranted {
                            StatusPill(text: "已授权", tint: UI.green, dot: true)
                        }
                        GlassButton(
                            title: model.accessibilityGranted ? "管理" : "打开设置",
                            systemImage: "arrow.up.forward"
                        ) {
                            model.openAccessibilitySettings()
                        }
                    }
                }

                glassDivider

                permissionActionRow(
                    title: "访达扩展开关",
                    subtitle: "在系统「登录项与扩展 → 访达」中管理扩展启用状态",
                    buttonTitle: "打开设置"
                ) {
                    if #available(macOS 15.0, *) {
                        openExternal("x-apple.systempreferences:com.apple.LoginItems-Settings.extension")
                    } else {
                        openExternal("x-apple.systempreferences:com.apple.ExtensionsPreferences")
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

    private func permissionActionRow(title: String, subtitle: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        settingRow(title: title, subtitle: subtitle) {
            GlassButton(title: buttonTitle, systemImage: "arrow.up.forward", action: action)
        }
    }
}
