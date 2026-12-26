import SwiftUI
import AppKit
import UniformTypeIdentifiers

// 工具箱设置页

struct ToolboxPage: View {
    @EnvironmentObject var model: AppModel
    @State private var searchText: String = ""
    @State private var selectedFilter: ToolboxFilter = .all
    @State private var onlyInstalledApps: Bool = false
    @State private var draggedToolboxID: UUID?
    @State private var draggedAppID: UUID?
    @FocusState private var searchFocused: Bool

    private var isFiltered: Bool {
        !trimmedSearch.isEmpty || selectedFilter != .all || onlyInstalledApps
    }

    private var canReorder: Bool {
        !isFiltered
    }

    enum ToolboxFilter: String, CaseIterable, Identifiable {
        case all
        case fileOps
        case imageConvert
        case openInApp
        case archive

        var id: String { rawValue }

        func title(lang: AppLanguage) -> String {
            switch self {
            case .all: return L10n.t("全部", "All", lang: lang)
            case .fileOps: return L10n.t("文件操作", "File Actions", lang: lang)
            case .imageConvert: return L10n.t("图片转换", "Images", lang: lang)
            case .openInApp: return L10n.t("进入 App", "Open With", lang: lang)
            case .archive: return L10n.t("压缩解压", "Archive", lang: lang)
            }
        }

        var symbol: String {
            switch self {
            case .all: return "square.grid.2x2.fill"
            case .fileOps: return "folder.badge.gearshape"
            case .imageConvert: return "photo.on.rectangle.angled"
            case .openInApp: return "macwindow.on.rectangle"
            case .archive: return "archivebox.fill"
            }
        }

        func matches(_ group: ToolboxGroup) -> Bool {
            switch self {
            case .all: return true
            case .fileOps: return group == .fileOps || group == .standalone
            case .imageConvert: return group == .imageConvert
            case .openInApp: return group == .openInApp
            case .archive: return group == .archive
            }
        }
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func matchesSearch(_ text: String, extra: String = "") -> Bool {
        guard !trimmedSearch.isEmpty else { return true }
        return text.lowercased().contains(trimmedSearch) || extra.lowercased().contains(trimmedSearch)
    }

    private func isInstalledApp(_ descriptor: ToolboxDescriptor) -> Bool {
        guard descriptor.appBundleID != nil || descriptor.appName != nil else { return true }
        return UIAssetCache.shared.appURL(for: descriptor) != nil
    }

    private func matchesToolbox(_ item: ToolboxItem) -> Bool {
        guard let desc = ToolboxCatalog.descriptor(for: item.key) else { return false }
        guard selectedFilter.matches(desc.group) else { return false }
        if onlyInstalledApps && desc.group == .openInApp && !isInstalledApp(desc) {
            return false
        }
        let localizedName = L10n.toolboxName(for: item, descriptor: desc, lang: model.config.language)
        let localizedHint = L10n.toolboxHint(for: desc, lang: model.config.language)
        return matchesSearch(item.name + " " + localizedName, extra: desc.hint + " " + localizedHint + " " + item.key)
    }

    private func matchesCustomApp(_ app: CustomOpenApp) -> Bool {
        guard selectedFilter == .all || selectedFilter == .openInApp else { return false }
        if onlyInstalledApps && !UIAssetCache.shared.fileExists(atPath: app.appPath) {
            return false
        }
        return matchesSearch(app.name, extra: app.appPath)
    }

    private var visibleToolboxIndices: [Int] {
        model.config.toolboxItems.indices.filter { matchesToolbox(model.config.toolboxItems[$0]) }
    }

    private var visibleCustomAppIndices: [Int] {
        model.config.customOpenApps.indices.filter { matchesCustomApp(model.config.customOpenApps[$0]) }
    }

    private func computeMasterCheckState(toolboxIndices: [Int], customAppIndices: [Int]) -> MasterCheckState {
        let total = toolboxIndices.count + customAppIndices.count
        guard total > 0 else { return .off }
        let enabledCount = toolboxIndices.filter { model.config.toolboxItems[$0].enabled }.count
            + customAppIndices.filter { model.config.customOpenApps[$0].enabled }.count
        if enabledCount == 0 { return .off }
        if enabledCount == total { return .on }
        return .mixed
    }

    private func toggleAllVisible(toolboxIndices: [Int], customAppIndices: [Int], currentState: MasterCheckState) {
        let shouldEnable = currentState != .on
        var next = model.config
        for idx in toolboxIndices where idx < next.toolboxItems.count {
            next.toolboxItems[idx].enabled = shouldEnable
        }
        for idx in customAppIndices where idx < next.customOpenApps.count {
            next.customOpenApps[idx].enabled = shouldEnable
        }
        model.config = next
    }

    private var orderedVisibleToolboxItems: [ToolboxItem] {
        let filtered = model.config.toolboxItems.filter { matchesToolbox($0) }
        return MenuModelBuilder.prioritizeInstalledApps(
            filtered,
            isOpenInApp: { ToolboxCatalog.descriptor(for: $0.key)?.group == .openInApp },
            isInstalled: { item in
                guard let desc = ToolboxCatalog.descriptor(for: item.key) else { return false }
                return isInstalledApp(desc)
            }
        )
    }

    private var orderedVisibleCustomApps: [CustomOpenApp] {
        let filtered = model.config.customOpenApps.filter { matchesCustomApp($0) }
        let installed = filtered.filter { UIAssetCache.shared.fileExists(atPath: $0.appPath) }
        let missing = filtered.filter { !UIAssetCache.shared.fileExists(atPath: $0.appPath) }
        return installed + missing
    }

    var body: some View {
        let _ = model.assetRefreshToken
        let lang = model.config.language
        let visibleTools = visibleToolboxIndices
        let visibleApps = visibleCustomAppIndices
        let orderedTools = orderedVisibleToolboxItems
        let orderedApps = orderedVisibleCustomApps
        let toolboxIndexByID = Dictionary(uniqueKeysWithValues: model.config.toolboxItems.enumerated().map { ($1.id, $0) })
        let customAppIndexByID = Dictionary(uniqueKeysWithValues: model.config.customOpenApps.enumerated().map { ($1.id, $0) })
        let totalVisible = orderedTools.count + orderedApps.count
        let checkState = computeMasterCheckState(toolboxIndices: visibleTools, customAppIndices: visibleApps)

        VStack(spacing: 0) {
            GlassPageHeader(section: .toolbox) {
                MasterTogglePill(
                    state: checkState,
                    titleOverride: isFiltered
                        ? (checkState == .on
                           ? L10n.t("停用当前筛选", "Disable Filtered", lang: lang)
                           : L10n.t("启用当前筛选", "Enable Filtered", lang: lang))
                        : nil,
                    disabled: totalVisible == 0,
                    onToggle: {
                        toggleAllVisible(toolboxIndices: visibleTools, customAppIndices: visibleApps, currentState: checkState)
                    }
                )
                GlassButton(title: L10n.t("重置", "Reset", lang: lang), systemImage: "arrow.counterclockwise") {
                    model.confirmReset(
                        title: L10n.t("确认重置工具箱", "Reset Toolbox", lang: lang),
                        message: L10n.t(
                            "内置工具箱开关、排序、终端打开方式及菜单合并选项将恢复为默认设置（自定义 App 保留）。",
                            "Built-in toolbox toggles, order, terminal modes, and folding will reset to defaults (custom apps are kept).",
                            lang: lang
                        )
                    ) {
                        var next = model.config
                        next.toolboxItems = RightyConfig.default.toolboxItems
                        next.menuGrouping = MenuGroupingConfig()
                        next.terminalOpenModes = RightyConfig.defaultTerminalOpenModes
                        next.confirmPermanentDelete = true
                        next.hideFilesWhenCutting = false
                        next.copyRealPath = false
                        model.config = next
                    }
                }
                GlassButton(title: L10n.t("添加 App", "Add App", lang: lang), systemImage: "plus", role: .primary) {
                    let prevCount = model.config.customOpenApps.count
                    model.addCustomOpenAppViaPanel()
                    if model.config.customOpenApps.count > prevCount,
                       selectedFilter != .all && selectedFilter != .openInApp {
                        selectedFilter = .openInApp
                    }
                }
            }

            // 分类筛选胶囊栏 + 搜索框
            filterBar
                .padding(.horizontal, 26)
                .padding(.bottom, 10)

            // 右键子菜单折叠快捷条 + 仅看已安装
            groupingStrip
                .padding(.horizontal, 26)
                .padding(.bottom, 12)

            // 工具列表（卡片外框固定在 ScrollView 外，滚动时不需要重绘整块背景阴影）
            Group {
                if orderedApps.isEmpty && orderedTools.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(UI.tertiary)
                        Text(L10n.t("没有匹配的工具项", "No matching items", lang: lang))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(UI.text)
                        Text(L10n.t("尝试切换分类标签、清空搜索词或关闭「仅看已安装」筛选。", "Try changing the category, clearing search, or turning off Installed Only.", lang: lang))
                            .font(.system(size: 12))
                            .foregroundStyle(UI.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            // 自定义进入 App 列表（已安装优先置顶）
                            let lastCustomID = orderedApps.last?.id
                            let hasVisibleBuiltins = !orderedTools.isEmpty
                            ForEach(orderedApps) { snapshot in
                                let appBinding = Binding<CustomOpenApp>(
                                    get: {
                                        guard let idx = customAppIndexByID[snapshot.id],
                                              idx < model.config.customOpenApps.count,
                                              model.config.customOpenApps[idx].id == snapshot.id else {
                                            return snapshot
                                        }
                                        return model.config.customOpenApps[idx]
                                    },
                                    set: { updated in
                                        if let idx = model.config.customOpenApps.firstIndex(where: { $0.id == snapshot.id }) {
                                            model.config.customOpenApps[idx] = updated
                                        }
                                    }
                                )
                                CustomAppGlassRow(
                                    app: appBinding,
                                    canDrag: canReorder,
                                    onDelete: { model.removeCustomOpenApp(id: snapshot.id) }
                                )
                                .conditionalReorderDrag(
                                    enabled: canReorder,
                                    item: snapshot,
                                    items: $model.config.customOpenApps,
                                    draggedID: $draggedAppID,
                                    canReorderPair: { source, target in
                                        UIAssetCache.shared.fileExists(atPath: source.appPath) == UIAssetCache.shared.fileExists(atPath: target.appPath)
                                    }
                                )

                                if snapshot.id != lastCustomID || hasVisibleBuiltins {
                                    Rectangle()
                                        .fill(UI.hairline)
                                        .frame(height: 0.7)
                                        .padding(.leading, 56)
                                }
                            }

                            // 内置工具箱列表（进入 App 分组内已安装应用优先排在前面）
                            let lastVisibleID = orderedTools.last?.id
                            ForEach(orderedTools) { snapshot in
                                let itemBinding = Binding<ToolboxItem>(
                                    get: {
                                        guard let idx = toolboxIndexByID[snapshot.id],
                                              idx < model.config.toolboxItems.count,
                                              model.config.toolboxItems[idx].id == snapshot.id else {
                                            return snapshot
                                        }
                                        return model.config.toolboxItems[idx]
                                    },
                                    set: { updated in
                                        if let idx = model.config.toolboxItems.firstIndex(where: { $0.id == snapshot.id }) {
                                            model.config.toolboxItems[idx] = updated
                                        }
                                    }
                                )
                                ToolboxGlassRow(
                                    item: itemBinding,
                                    canDrag: canReorder
                                )
                                .conditionalReorderDrag(
                                    enabled: canReorder,
                                    item: snapshot,
                                    items: $model.config.toolboxItems,
                                    draggedID: $draggedToolboxID,
                                    canReorderPair: { source, target in
                                        let sDesc = ToolboxCatalog.descriptor(for: source.key)
                                        let tDesc = ToolboxCatalog.descriptor(for: target.key)
                                        if sDesc?.group == .openInApp && tDesc?.group == .openInApp {
                                            return (sDesc.map { isInstalledApp($0) } ?? false) == (tDesc.map { isInstalledApp($0) } ?? false)
                                        }
                                        return true
                                    }
                                )

                                if snapshot.id != lastVisibleID {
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
        .onChange(of: canReorder) { _, allowed in
            if !allowed {
                draggedToolboxID = nil
                draggedAppID = nil
            }
        }
        .background {
            Button("") { searchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private func countForFilter(_ filter: ToolboxFilter) -> Int {
        let builtin = model.config.toolboxItems.filter { item in
            guard let d = ToolboxCatalog.descriptor(for: item.key) else { return false }
            return filter.matches(d.group)
        }.count
        let custom = (filter == .all || filter == .openInApp) ? model.config.customOpenApps.count : 0
        return builtin + custom
    }

    private var filterBar: some View {
        let lang = model.config.language
        return HStack(spacing: 8) {
            LiquidGlassFilterTabBar(
                options: ToolboxFilter.allCases,
                selection: $selectedFilter,
                title: { $0.title(lang: lang) },
                symbol: { $0.symbol },
                count: { countForFilter($0) }
            )

            Spacer(minLength: 6)

            GlassSearchField(placeholder: L10n.t("搜索工具或编辑器…", "Search tools or apps…", lang: lang), text: $searchText)
                .focused($searchFocused)
                .frame(minWidth: 136, maxWidth: 200)
        }
    }

    private var groupingStrip: some View {
        let lang = model.config.language
        return HStack(spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 11.5))
                    .foregroundStyle(UI.accent)
                Text(L10n.t("子菜单折叠：", "Fold submenus:", lang: lang))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(UI.secondary)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)

            groupChip(L10n.t("文件操作", "File Actions", lang: lang), isOn: $model.config.menuGrouping.mergeFileOperations)
            groupChip(L10n.t("图片转换", "Images", lang: lang), isOn: $model.config.menuGrouping.mergeImageConversion)
            groupChip(L10n.t("进入 App", "Open With", lang: lang), isOn: $model.config.menuGrouping.mergeOpenInApp)
            groupChip(L10n.t("压缩与解压", "Archive", lang: lang), isOn: $model.config.menuGrouping.mergeArchive)

            Spacer(minLength: 8)

            if selectedFilter == .all || selectedFilter == .openInApp {
                HStack(spacing: 6) {
                    Text(L10n.t("仅看已安装 App", "Installed Only", lang: lang))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(UI.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Toggle("", isOn: $onlyInstalledApps)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlassCard(cornerRadius: 11)
    }

    private func groupChip(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.14)) {
                isOn.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: isOn.wrappedValue ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(isOn.wrappedValue ? UI.accent : UI.tertiary)
                Text(title)
                    .font(.system(size: 11.5, weight: isOn.wrappedValue ? .semibold : .regular))
                    .foregroundStyle(isOn.wrappedValue ? UI.text : UI.secondary)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(isOn.wrappedValue ? UI.accent.opacity(0.12) : UI.glassInputFill.opacity(0.6))
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 自定义 App 行

private struct CustomAppGlassRow: View {
    @EnvironmentObject var model: AppModel
    @Binding var app: CustomOpenApp
    var canDrag: Bool = true
    let onDelete: () -> Void

    private var exists: Bool {
        let _ = model.assetRefreshToken
        return UIAssetCache.shared.fileExists(atPath: app.appPath)
    }

    var body: some View {
        HStack(spacing: 12) {
            if canDrag {
                DragHandle()
            }

            Toggle("", isOn: $app.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

            Image(nsImage: UIAssetCache.shared.rowIcon(forFilePath: app.appPath))
                .resizable()
                .frame(width: 28, height: 28)
                .opacity(app.enabled ? 1.0 : 0.55)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    EditableGlassTextField(placeholder: L10n.t("显示名称", "Display Name", lang: model.config.language), text: $app.name)
                        .opacity(app.enabled ? 1.0 : 0.65)
                    StatusPill(text: L10n.t("自定义 App", "Custom App", lang: model.config.language), tint: UI.accent)
                }
                Text(app.appPath)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(UI.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.leading, 7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                Toggle(L10n.t("终端模式", "Terminal", lang: model.config.language), isOn: $app.isTerminal)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                    .foregroundStyle(UI.secondary)
                    .help(L10n.t("开启后总是以目录路径打开", "Always launch with folder path", lang: model.config.language))

                if !exists {
                    StatusPill(text: L10n.t("路径失效", "Missing", lang: model.config.language), tint: UI.orange, dot: true)
                }

                if app.isTerminal {
                    Picker("", selection: $app.terminalOpenMode) {
                        ForEach(TerminalOpenMode.allCases) { mode in
                            Text(L10n.terminalOpenModeTitle(mode, lang: model.config.language)).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 158)
                } else if exists {
                    StatusPill(text: L10n.t("已安装", "Installed", lang: model.config.language), tint: UI.green, dot: true)
                }

                SubtleIconActionButton(
                    systemImage: "trash",
                    tint: UI.red,
                    hoverFill: UI.red.opacity(0.12),
                    helpText: L10n.t("删除此自定义 App", "Delete custom app", lang: model.config.language),
                    action: onDelete
                )
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
        .contentShape(Rectangle())
    }
}

// MARK: - 内置工具箱行

private struct ToolboxGlassRow: View {
    @EnvironmentObject var model: AppModel
    @Binding var item: ToolboxItem
    var canDrag: Bool = true

    private var descriptor: ToolboxDescriptor? {
        ToolboxCatalog.descriptor(for: item.key)
    }

    private var isTerminalItem: Bool {
        descriptor?.isTerminalApp == true
    }

    var body: some View {
        HStack(spacing: 12) {
            if canDrag {
                DragHandle()
            }

            Toggle("", isOn: $item.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

            ToolboxRowIcon(key: item.key, refreshToken: model.assetRefreshToken)
                .opacity(item.enabled ? 1.0 : 0.55)

            VStack(alignment: .leading, spacing: 1) {
                EditableGlassTextField(
                    placeholder: L10n.t("显示名称", "Display Name", lang: model.config.language),
                    text: Binding(
                        get: {
                            if let desc = descriptor {
                                return L10n.toolboxName(for: item, descriptor: desc, lang: model.config.language)
                            }
                            return item.name
                        },
                        set: { item.name = $0 }
                    )
                )
                    .opacity(item.enabled ? 1.0 : 0.65)
                if let desc = descriptor {
                    let hint = L10n.toolboxHint(for: desc, lang: model.config.language)
                    if !hint.isEmpty {
                        Text(hint)
                            .font(.system(size: 11))
                            .foregroundStyle(UI.tertiary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.leading, 7)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            optionControl
                .frame(minWidth: 110, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var optionControl: some View {
        let lang = model.config.language
        if isTerminalItem {
            HStack(spacing: 8) {
                if let desc = descriptor, desc.appBundleID != nil || desc.appName != nil {
                    let installed = UIAssetCache.shared.appURL(for: desc) != nil
                    if !installed {
                        StatusPill(text: L10n.t("未安装", "Not installed", lang: lang), tint: UI.tertiary)
                    }
                }
                Picker("", selection: Binding(
                    get: { model.config.terminalOpenMode(for: item.key) },
                    set: { model.config.terminalOpenModes[item.key] = $0 }
                )) {
                    ForEach(TerminalOpenMode.allCases) { mode in
                        Text(L10n.terminalOpenModeTitle(mode, lang: lang)).tag(mode)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 162)
            }
        } else if item.key == "permanentDelete" {
            Picker("", selection: $model.config.confirmPermanentDelete) {
                Text(L10n.t("需要再次确认", "Ask Confirmation", lang: lang)).tag(true)
                Text(L10n.t("不需要再次确认", "Delete Immediately", lang: lang)).tag(false)
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 162)
        } else if item.key == "cut" {
            Picker("", selection: $model.config.hideFilesWhenCutting) {
                Text(L10n.t("剪切时隐藏选中的文件", "Hide items when cut", lang: lang)).tag(true)
                Text(L10n.t("剪切时不隐藏选中的文件", "Keep items visible", lang: lang)).tag(false)
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 186)
        } else if item.key == "copyPath" {
            Picker("", selection: $model.config.copyRealPath) {
                Text(L10n.t("原始路径", "Original Path", lang: lang)).tag(false)
                Text(L10n.t("真实路径（解析符号链接）", "Real Path (resolve symlinks)", lang: lang)).tag(true)
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 196)
        } else if item.key == "compress7z" || item.key == "compress7zDelete" || item.key == "compressSeparate7z" {
            let ready = UIAssetCache.shared.has7zTool()
            StatusPill(
                text: ready ? L10n.t("7zz 已就绪", "7zz Ready", lang: lang) : L10n.t("需安装 7zz", "Requires 7zz", lang: lang),
                tint: ready ? UI.green : UI.orange,
                dot: true
            )
        } else if item.key == "convertWebP" {
            let ready = UIAssetCache.shared.hasCWEBPTool()
            StatusPill(
                text: ready ? L10n.t("cwebp 已就绪", "cwebp Ready", lang: lang) : L10n.t("需安装 cwebp", "Requires cwebp", lang: lang),
                tint: ready ? UI.green : UI.orange,
                dot: true
            )
        } else if let desc = descriptor, desc.appBundleID != nil || desc.appName != nil {
            let installed = UIAssetCache.shared.appURL(for: desc) != nil
            StatusPill(
                text: installed ? L10n.t("已安装", "Installed", lang: lang) : L10n.t("未安装", "Not installed", lang: lang),
                tint: installed ? UI.green : UI.tertiary,
                dot: installed
            )
        }
    }
}

struct ToolboxRowIcon: View {
    let key: String
    var refreshToken: Int = 0

    var body: some View {
        let _ = refreshToken
        if let descriptor = ToolboxCatalog.descriptor(for: key),
           descriptor.appBundleID != nil || descriptor.appName != nil,
           let appURL = UIAssetCache.shared.appURL(for: descriptor) {
            Image(nsImage: UIAssetCache.shared.rowIcon(forFilePath: appURL.path))
                .resizable()
                .frame(width: 28, height: 28)
        } else if let custom = ToolboxCatalog.descriptor(for: key)?.customMenuIcon,
                  let image = UIAssetCache.shared.rowNamedImage("ui_\(custom)") {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 28, height: 28)
        } else if let image = UIAssetCache.shared.rowNamedImage("ui_tool_\(key)") {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 28, height: 28)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(UI.glassCardElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(UI.glassStrokeBottom, lineWidth: 0.7)
                    )
                Image(systemName: ToolboxCatalog.descriptor(for: key)?.symbol ?? "wrench")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(UI.accent)
            }
            .frame(width: 28, height: 28)
        }
    }
}
