import SwiftUI
import AppKit
import UniformTypeIdentifiers

// 工具箱设置页

struct ToolboxPage: View {
    @EnvironmentObject var model: AppModel
    @State private var searchText: String = ""
    @State private var selectedFilter: ToolboxFilter = .all
    @State private var onlyInstalledApps: Bool = true
    @State private var draggedToolboxID: UUID?
    @State private var draggedAppID: UUID?
    @FocusState private var searchFocused: Bool

    private var isSearchOrCategoryFiltered: Bool {
        !trimmedSearch.isEmpty || selectedFilter != .all
    }

    private var isFiltered: Bool {
        isSearchOrCategoryFiltered || onlyInstalledApps
    }

    private var canReorder: Bool {
        !isSearchOrCategoryFiltered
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
        // 未处于搜索或分类筛选时停用全部，同时停用因「仅看已安装 App」隐藏的未安装应用，避免侧边栏计数残留
        if !shouldEnable && !isSearchOrCategoryFiltered && onlyInstalledApps {
            for idx in next.toolboxItems.indices {
                if let desc = ToolboxCatalog.descriptor(for: next.toolboxItems[idx].key),
                   desc.group == .openInApp, !isInstalledApp(desc) {
                    next.toolboxItems[idx].enabled = false
                }
            }
            for idx in next.customOpenApps.indices {
                if !UIAssetCache.shared.fileExists(atPath: next.customOpenApps[idx].appPath) {
                    next.customOpenApps[idx].enabled = false
                }
            }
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

    private var hiddenUninstalledAppsCount: Int {
        guard onlyInstalledApps, selectedFilter == .all || selectedFilter == .openInApp else { return 0 }
        let hiddenBuiltin = model.config.toolboxItems.filter { item in
            guard let desc = ToolboxCatalog.descriptor(for: item.key),
                  desc.group == .openInApp,
                  !isInstalledApp(desc) else { return false }
            let localizedName = L10n.toolboxName(for: item, descriptor: desc, lang: model.config.language)
            let localizedHint = L10n.toolboxHint(for: desc, lang: model.config.language)
            return matchesSearch(item.name + " " + localizedName, extra: desc.hint + " " + localizedHint + " " + item.key)
        }.count
        let hiddenCustom = model.config.customOpenApps.filter { app in
            !UIAssetCache.shared.fileExists(atPath: app.appPath) && matchesSearch(app.name, extra: app.appPath)
        }.count
        return hiddenBuiltin + hiddenCustom
    }

    private var hasHiddenEnabledUninstalledApps: Bool {
        guard onlyInstalledApps, selectedFilter == .all || selectedFilter == .openInApp else { return false }
        let hiddenBuiltin = model.config.toolboxItems.contains { item in
            guard item.enabled,
                  let desc = ToolboxCatalog.descriptor(for: item.key),
                  desc.group == .openInApp,
                  !isInstalledApp(desc) else { return false }
            return true
        }
        if hiddenBuiltin { return true }
        return model.config.customOpenApps.contains { app in
            app.enabled && !UIAssetCache.shared.fileExists(atPath: app.appPath)
        }
    }

    private func copyBrewCommand(_ command: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(command, forType: .string)
        let lang = model.config.language
        model.showHUD(
            L10n.t("已复制：\(command)（需先安装 Homebrew）", "Copied: \(command) (requires Homebrew)", lang: lang),
            systemImage: "doc.on.doc.fill"
        )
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
        let visibleEnabledCount = visibleTools.filter { model.config.toolboxItems[$0].enabled }.count
            + visibleApps.filter { model.config.customOpenApps[$0].enabled }.count
        let totalEnabledCount = model.config.toolboxItems.filter(\.enabled).count
            + model.config.customOpenApps.filter(\.enabled).count
        let checkState = computeMasterCheckState(toolboxIndices: visibleTools, customAppIndices: visibleApps)
        let hiddenApps = hiddenUninstalledAppsCount
        let masterTitleOverride: String? = {
            if isSearchOrCategoryFiltered {
                return checkState == .on
                    ? L10n.t("停用当前筛选", "Disable Filtered", lang: lang)
                    : L10n.t("启用当前筛选", "Enable Filtered", lang: lang)
            }
            if onlyInstalledApps && (hiddenApps > 0 || hasHiddenEnabledUninstalledApps) {
                return checkState == .on
                    ? L10n.t("停用全部", "Disable All", lang: lang)
                    : L10n.t("启用当前显示", "Enable Shown", lang: lang)
            }
            return nil
        }()

        VStack(spacing: 0) {
            GlassPageHeader(section: .toolbox) {
                MasterTogglePill(
                    state: checkState,
                    titleOverride: masterTitleOverride,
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
                .padding(.bottom, canReorder ? 12 : 8)

            if !canReorder && !(orderedApps.isEmpty && orderedTools.isEmpty) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(UI.tertiary)
                    Text(L10n.t(
                        "当前处于分类或搜索筛选状态，切回「全部」并清空搜索后可拖拽调整菜单顺序。",
                        "Drag reordering is paused while filtering or searching. Switch back to All to reorder.",
                        lang: lang
                    ))
                        .font(.system(size: 11.5))
                        .foregroundStyle(UI.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 8)
                    GlassButton(title: L10n.t("切回全部以排序", "Show All to Reorder", lang: lang), role: .subtle) {
                        searchText = ""
                        selectedFilter = .all
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .liquidGlassCard(cornerRadius: 10)
                .padding(.horizontal, 26)
                .padding(.bottom, 10)
            }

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
                        if isFiltered {
                            GlassButton(title: L10n.t("重置筛选条件", "Clear Filters", lang: lang), systemImage: "arrow.counterclockwise") {
                                searchText = ""
                                selectedFilter = .all
                                onlyInstalledApps = false
                            }
                            .padding(.top, 4)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Image(systemName: canReorder ? "hand.draw" : "pencil")
                                .font(.system(size: 11))
                                .foregroundStyle(UI.tertiary)
                            Text(canReorder
                                 ? L10n.t("拖拽左侧把手调整顺序 · 点击名称改名", "Drag handle to reorder · Click name to rename", lang: lang)
                                 : L10n.t("点击名称可直接改名", "Click name to rename", lang: lang))
                                .font(.system(size: 11.5))
                                .foregroundStyle(UI.tertiary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 8)
                            Text(visibleEnabledCount == totalEnabledCount
                                 ? L10n.t("已启用 \(visibleEnabledCount) / \(totalVisible)", "\(visibleEnabledCount) / \(totalVisible) enabled", lang: lang)
                                 : L10n.t("当前已启用 \(visibleEnabledCount) / \(totalVisible) · 共启用 \(totalEnabledCount)", "\(visibleEnabledCount) / \(totalVisible) enabled · \(totalEnabledCount) total", lang: lang))
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(UI.secondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)

                        Rectangle()
                            .fill(UI.hairline)
                            .frame(height: 0.7)

                        ScrollView(.vertical) {
                            VStack(spacing: 0) {
                                let has7z = UIAssetCache.shared.has7zTool()
                                let hasCWEBP = UIAssetCache.shared.hasCWEBPTool()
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
                                    lang: lang,
                                    icon: UIAssetCache.shared.rowIcon(forFilePath: snapshot.appPath),
                                    exists: UIAssetCache.shared.fileExists(atPath: snapshot.appPath),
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
                                let desc = ToolboxCatalog.descriptor(for: snapshot.key)
                                let isInstalled: Bool = desc.map { isInstalledApp($0) } ?? false
                                let rowIconImage: NSImage? = {
                                    guard let desc else { return nil }
                                    if (desc.appBundleID != nil || desc.appName != nil),
                                       let appURL = UIAssetCache.shared.appURL(for: desc) {
                                        return UIAssetCache.shared.rowIcon(forFilePath: appURL.path)
                                    }
                                    if let custom = desc.customMenuIcon,
                                       let img = UIAssetCache.shared.rowNamedImage("ui_\(custom)") {
                                        return img
                                    }
                                    return UIAssetCache.shared.rowNamedImage("ui_tool_\(snapshot.key)")
                                }()
                                let displayName = desc.map { L10n.toolboxName(for: snapshot, descriptor: $0, lang: lang) } ?? snapshot.name
                                let hint = desc.map { L10n.toolboxHint(for: $0, lang: lang) } ?? ""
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
                                let terminalModeBinding = Binding<TerminalOpenMode>(
                                    get: { model.config.terminalOpenMode(for: snapshot.key) },
                                    set: { model.config.terminalOpenModes[snapshot.key] = $0 }
                                )
                                ToolboxGlassRow(
                                    item: itemBinding,
                                    descriptor: desc,
                                    lang: lang,
                                    displayName: displayName,
                                    hint: hint,
                                    rowIconImage: rowIconImage,
                                    isInstalled: isInstalled,
                                    has7z: has7z,
                                    hasCWEBP: hasCWEBP,
                                    canDrag: canReorder,
                                    terminalOpenMode: terminalModeBinding,
                                    confirmPermanentDelete: $model.config.confirmPermanentDelete,
                                    hideFilesWhenCutting: $model.config.hideFilesWhenCutting,
                                    copyRealPath: $model.config.copyRealPath,
                                    onCopyBrewCommand: { copyBrewCommand($0) }
                                )
                                .conditionalReorderDrag(
                                    enabled: canReorder,
                                    item: snapshot,
                                    items: $model.config.toolboxItems,
                                    draggedID: $draggedToolboxID,
                                    canReorderPair: { source, target in
                                        let sDesc = ToolboxCatalog.descriptor(for: source.key)
                                        let tDesc = ToolboxCatalog.descriptor(for: target.key)
                                        let sOpen = sDesc?.group == .openInApp
                                        let tOpen = tDesc?.group == .openInApp
                                        if sOpen && tOpen {
                                            return (sDesc.map { isInstalledApp($0) } ?? false) == (tDesc.map { isInstalledApp($0) } ?? false)
                                        }
                                        // 禁止跨「进入 App」边界拖拽，避免拆散已安装/未安装连续区块导致排序跳变
                                        if sOpen != tOpen {
                                            return false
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

                            if hiddenApps > 0 {
                                Rectangle()
                                    .fill(UI.hairline)
                                    .frame(height: 0.7)
                                HStack(spacing: 8) {
                                    Image(systemName: "eye.slash")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(UI.tertiary)
                                    Text(L10n.t(
                                        "已隐藏 \(hiddenApps) 款本机未安装的终端/编辑器",
                                        "\(hiddenApps) uninstalled app(s) hidden",
                                        lang: lang
                                    ))
                                        .font(.system(size: 12))
                                        .foregroundStyle(UI.secondary)
                                    Spacer()
                                    GlassButton(title: L10n.t("显示全部", "Show All", lang: lang), role: .subtle) {
                                        withAnimation(.easeOut(duration: 0.16)) {
                                            onlyInstalledApps = false
                                        }
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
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
            guard filter.matches(d.group) else { return false }
            if onlyInstalledApps && d.group == .openInApp && !isInstalledApp(d) {
                return false
            }
            return true
        }.count
        let custom: Int
        if filter == .all || filter == .openInApp {
            custom = onlyInstalledApps
                ? model.config.customOpenApps.filter { UIAssetCache.shared.fileExists(atPath: $0.appPath) }.count
                : model.config.customOpenApps.count
        } else {
            custom = 0
        }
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

            GlassSearchField(placeholder: L10n.t("搜索工具或编辑器…", "Search tools or apps…", lang: lang), text: $searchText, lang: lang)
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

            SubtleIconActionButton(
                systemImage: "arrow.clockwise",
                tint: UI.secondary,
                size: 24,
                iconSize: 11,
                helpText: L10n.t("重新检测本机已安装应用与命令行引擎（7zz / cwebp）", "Re-check installed apps and CLI engines (7zz / cwebp)", lang: lang)
            ) {
                model.refreshDetectedToolsNow()
                model.notifyFinderCacheRefresh()
                model.showHUD(
                    L10n.t("已重新检测应用与引擎", "Re-checked apps & CLI tools", lang: lang),
                    systemImage: "arrow.clockwise.circle.fill"
                )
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
    @Binding var app: CustomOpenApp
    let lang: AppLanguage
    let icon: NSImage
    let exists: Bool
    var canDrag: Bool = true
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if canDrag {
                DragHandle()
            }

            GlassMiniToggle(isOn: $app.enabled, accessibilityLabel: app.name, lang: lang)

            Image(nsImage: icon)
                .resizable()
                .frame(width: 28, height: 28)
                .opacity(app.enabled ? 1.0 : 0.55)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    EditableGlassTextField(placeholder: L10n.t("显示名称", "Display Name", lang: lang), text: $app.name)
                        .opacity(app.enabled ? 1.0 : 0.65)
                    StatusPill(text: L10n.t("自定义 App", "Custom App", lang: lang), tint: UI.link)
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
                Toggle(L10n.t("终端模式", "Terminal", lang: lang), isOn: $app.isTerminal)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                    .foregroundStyle(UI.secondary)
                    .help(L10n.t("开启后总是以目录路径打开", "Always launch with folder path", lang: lang))

                if !exists {
                    StatusPill(text: L10n.t("路径失效", "Missing", lang: lang), tint: UI.orange, dot: true)
                } else if app.isTerminal {
                    Picker("", selection: $app.terminalOpenMode) {
                        ForEach(TerminalOpenMode.allCases) { mode in
                            Text(L10n.terminalOpenModeTitle(mode, lang: lang)).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 158)
                } else {
                    StatusPill(text: L10n.t("已安装", "Installed", lang: lang), tint: UI.green, dot: true)
                }

                SubtleIconActionButton(
                    systemImage: "trash",
                    tint: UI.red,
                    hoverFill: UI.red.opacity(0.12),
                    helpText: L10n.t("删除此自定义 App", "Delete custom app", lang: lang),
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
    @Binding var item: ToolboxItem
    let descriptor: ToolboxDescriptor?
    let lang: AppLanguage
    let displayName: String
    let hint: String
    let rowIconImage: NSImage?
    let isInstalled: Bool
    let has7z: Bool
    let hasCWEBP: Bool
    var canDrag: Bool = true
    @Binding var terminalOpenMode: TerminalOpenMode
    @Binding var confirmPermanentDelete: Bool
    @Binding var hideFilesWhenCutting: Bool
    @Binding var copyRealPath: Bool
    let onCopyBrewCommand: (String) -> Void

    private var isTerminalItem: Bool {
        descriptor?.isTerminalApp == true
    }

    var body: some View {
        HStack(spacing: 12) {
            if canDrag {
                DragHandle()
            }

            GlassMiniToggle(isOn: $item.enabled, accessibilityLabel: displayName, lang: lang)

            Group {
                if let rowIconImage {
                    Image(nsImage: rowIconImage)
                        .resizable()
                        .scaledToFit()
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(UI.glassCardElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(UI.glassStrokeBottom, lineWidth: 0.7)
                            )
                        Image(systemName: descriptor?.symbol ?? "wrench")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(UI.link)
                    }
                }
            }
            .frame(width: 28, height: 28)
            .opacity(item.enabled ? 1.0 : 0.55)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    EditableGlassTextField(
                        placeholder: L10n.t("显示名称", "Display Name", lang: lang),
                        text: Binding(
                            get: { displayName },
                            set: { edited in
                                if let desc = descriptor {
                                    item.name = L10n.canonicalToolboxName(edited: edited, descriptor: desc)
                                } else {
                                    item.name = edited
                                }
                            }
                        ),
                        allowEmpty: true
                    )
                    .opacity(item.enabled ? 1.0 : 0.65)

                    if let desc = descriptor, item.name != desc.name {
                        SubtleIconActionButton(
                            systemImage: "arrow.uturn.backward",
                            tint: UI.tertiary,
                            size: 20,
                            iconSize: 9.5,
                            helpText: L10n.t("恢复默认名称（同步多语言与动态标题）", "Restore default name (enables localization & dynamic titles)", lang: lang)
                        ) {
                            item.name = desc.name
                        }
                    }
                }
                if !hint.isEmpty {
                    Text(hint)
                        .font(.system(size: 11))
                        .foregroundStyle(UI.tertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.leading, 7)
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
        if isTerminalItem {
            if let desc = descriptor, (desc.appBundleID != nil || desc.appName != nil), !isInstalled {
                StatusPill(text: L10n.t("未安装", "Not installed", lang: lang), tint: UI.tertiary)
            } else if let desc = descriptor, ToolboxCatalog.supportsTerminalOpenMode(for: desc.key) {
                Picker("", selection: $terminalOpenMode) {
                    ForEach(TerminalOpenMode.allCases) { mode in
                        Text(L10n.terminalOpenModeTitle(mode, lang: lang)).tag(mode)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 162)
            } else {
                StatusPill(text: L10n.t("已安装", "Installed", lang: lang), tint: UI.green, dot: true)
            }
        } else if item.key == "permanentDelete" {
            Picker("", selection: $confirmPermanentDelete) {
                Text(L10n.t("需要再次确认", "Ask Confirmation", lang: lang)).tag(true)
                Text(L10n.t("不需要再次确认", "Delete Immediately", lang: lang)).tag(false)
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 162)
        } else if item.key == "cut" {
            Picker("", selection: $hideFilesWhenCutting) {
                Text(L10n.t("剪切时隐藏（需右键小右键粘贴）", "Hide items (use Righty Paste)", lang: lang)).tag(true)
                Text(L10n.t("剪切时不隐藏选中的文件", "Keep items visible", lang: lang)).tag(false)
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 210)
            .help(L10n.t(
                "开启「剪切时隐藏」后，请在目标目录使用小右键「粘贴」移动，避免 Finder 原生 ⌥⌘V 保留隐藏标记",
                "When hiding cut items, paste via Righty's Paste menu item instead of Finder's ⌥⌘V so hidden flags are cleared",
                lang: lang
            ))
        } else if item.key == "copyPath" {
            Picker("", selection: $copyRealPath) {
                Text(L10n.t("原始路径", "Original Path", lang: lang)).tag(false)
                Text(L10n.t("真实路径（解析符号链接）", "Real Path (resolve symlinks)", lang: lang)).tag(true)
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 196)
        } else if item.key == "compress7z" || item.key == "compress7zDelete" || item.key == "compressSeparate7z" {
            if has7z {
                StatusPill(text: L10n.t("7zz 已就绪", "7zz Ready", lang: lang), tint: UI.green, dot: true)
            } else {
                Button {
                    onCopyBrewCommand("brew install sevenzip")
                } label: {
                    StatusPill(text: L10n.t("需安装 7zz · 复制", "Requires 7zz · Copy", lang: lang), tint: UI.orange, dot: true)
                }
                .buttonStyle(.plain)
                .help(L10n.t(
                    "未安装 7zz 时访达右键自动隐藏此项。点击复制安装命令：brew install sevenzip（需先安装 Homebrew）",
                    "Hidden in Finder until 7zz is installed. Click to copy: brew install sevenzip (requires Homebrew)",
                    lang: lang
                ))
            }
        } else if item.key == "convertWebP" {
            if hasCWEBP {
                StatusPill(text: L10n.t("cwebp 已就绪", "cwebp Ready", lang: lang), tint: UI.green, dot: true)
            } else {
                Button {
                    onCopyBrewCommand("brew install webp")
                } label: {
                    StatusPill(text: L10n.t("需安装 cwebp · 复制", "Requires cwebp · Copy", lang: lang), tint: UI.orange, dot: true)
                }
                .buttonStyle(.plain)
                .help(L10n.t(
                    "未安装 cwebp 时访达右键自动隐藏此项。点击复制安装命令：brew install webp（需先安装 Homebrew）",
                    "Hidden in Finder until cwebp is installed. Click to copy: brew install webp (requires Homebrew)",
                    lang: lang
                ))
            }
        } else if let desc = descriptor, desc.appBundleID != nil || desc.appName != nil {
            StatusPill(
                text: isInstalled ? L10n.t("已安装", "Installed", lang: lang) : L10n.t("未安装", "Not installed", lang: lang),
                tint: isInstalled ? UI.green : UI.tertiary,
                dot: isInstalled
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
