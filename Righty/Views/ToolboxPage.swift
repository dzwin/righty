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
        case all = "全部"
        case fileOps = "文件操作"
        case imageConvert = "图片转换"
        case openInApp = "进入 App"
        case archive = "压缩解压"

        var id: String { rawValue }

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
        return matchesSearch(item.name, extra: desc.hint + " " + item.key)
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

    var body: some View {
        let _ = model.assetRefreshToken
        let visibleTools = visibleToolboxIndices
        let visibleApps = visibleCustomAppIndices
        let visibleToolIDSet = Set(visibleTools.map { model.config.toolboxItems[$0].id })
        let visibleAppIDSet = Set(visibleApps.map { model.config.customOpenApps[$0].id })
        let totalVisible = visibleTools.count + visibleApps.count
        let checkState = computeMasterCheckState(toolboxIndices: visibleTools, customAppIndices: visibleApps)

        VStack(spacing: 0) {
            GlassPageHeader(section: .toolbox) {
                MasterTogglePill(
                    state: checkState,
                    titleOverride: isFiltered
                        ? (checkState == .on ? "停用当前筛选" : "启用当前筛选")
                        : nil,
                    disabled: totalVisible == 0,
                    onToggle: {
                        toggleAllVisible(toolboxIndices: visibleTools, customAppIndices: visibleApps, currentState: checkState)
                    }
                )
                GlassButton(title: "重置", systemImage: "arrow.counterclockwise") {
                    model.confirmReset(
                        title: "确认重置工具箱",
                        message: "内置工具箱开关、排序、终端打开方式及菜单合并选项将恢复为默认设置（自定义 App 保留）。"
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
                GlassButton(title: "添加 App", systemImage: "plus", role: .primary) {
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
                if visibleApps.isEmpty && visibleTools.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(UI.tertiary)
                        Text("没有匹配的工具项")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(UI.text)
                        Text("尝试切换分类标签、清空搜索词或关闭「仅看已安装」筛选。")
                            .font(.system(size: 12))
                            .foregroundStyle(UI.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            // 自定义进入 App 列表
                            let lastCustomID = visibleApps.last.map { model.config.customOpenApps[$0].id }
                            let hasVisibleBuiltins = !visibleTools.isEmpty
                            ForEach($model.config.customOpenApps) { $app in
                                if visibleAppIDSet.contains(app.id) {
                                    let snapshot = app
                                    CustomAppGlassRow(
                                        app: $app,
                                        canDrag: canReorder,
                                        onDelete: { model.removeCustomOpenApp(id: snapshot.id) }
                                    )
                                    .conditionalReorderDrag(
                                        enabled: canReorder,
                                        item: snapshot,
                                        items: $model.config.customOpenApps,
                                        draggedID: $draggedAppID
                                    )

                                    if snapshot.id != lastCustomID || hasVisibleBuiltins {
                                        Rectangle()
                                            .fill(UI.hairline)
                                            .frame(height: 0.7)
                                            .padding(.leading, 56)
                                    }
                                }
                            }

                            // 内置工具箱列表
                            let lastVisibleID = visibleTools.last.map { model.config.toolboxItems[$0].id }
                            ForEach($model.config.toolboxItems) { $item in
                                if visibleToolIDSet.contains(item.id) {
                                    let snapshot = item
                                    ToolboxGlassRow(
                                        item: $item,
                                        canDrag: canReorder
                                    )
                                    .conditionalReorderDrag(
                                        enabled: canReorder,
                                        item: snapshot,
                                        items: $model.config.toolboxItems,
                                        draggedID: $draggedToolboxID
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
        HStack(spacing: 5) {
            ForEach(ToolboxFilter.allCases) { filter in
                let isSelected = selectedFilter == filter
                Button {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.85)) {
                        selectedFilter = filter
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: filter.symbol)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(filter.rawValue)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                        Text("\(countForFilter(filter))")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(isSelected ? Color.white.opacity(0.92) : UI.tertiary)
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(isSelected ? .white : UI.text.opacity(0.88))
                    .padding(.horizontal, 9)
                    .frame(height: 30)
                    .background(
                        Group {
                            if isSelected {
                                Capsule().fill(
                                    LinearGradient(colors: [UI.accent, UI.accentCyan], startPoint: .topLeading, endPoint: .bottomTrailing)
                                )
                            } else {
                                Capsule().fill(UI.glassCardFill)
                            }
                        }
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            isSelected ? Color.white.opacity(0.28) : UI.glassStrokeBottom,
                            lineWidth: 0.8
                        )
                    )
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 6)

            GlassSearchField(placeholder: "搜索工具或编辑器…", text: $searchText)
                .focused($searchFocused)
                .frame(minWidth: 136, maxWidth: 200)
        }
    }

    private var groupingStrip: some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 11.5))
                    .foregroundStyle(UI.accent)
                Text("子菜单折叠：")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(UI.secondary)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)

            groupChip("文件操作", isOn: $model.config.menuGrouping.mergeFileOperations)
            groupChip("图片转换", isOn: $model.config.menuGrouping.mergeImageConversion)
            groupChip("进入 App", isOn: $model.config.menuGrouping.mergeOpenInApp)
            groupChip("压缩与解压", isOn: $model.config.menuGrouping.mergeArchive)

            Spacer(minLength: 8)

            if selectedFilter == .all || selectedFilter == .openInApp {
                HStack(spacing: 6) {
                    Text("仅看已安装 App")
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
    @State private var hovering = false

    private var exists: Bool {
        let _ = model.assetRefreshToken
        return UIAssetCache.shared.fileExists(atPath: app.appPath)
    }

    var body: some View {
        HStack(spacing: 12) {
            if canDrag {
                DragHandle()
                    .opacity(hovering ? 0.9 : 0.35)
            }

            Toggle("", isOn: $app.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

            Image(nsImage: UIAssetCache.shared.icon(forFilePath: app.appPath))
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
                .opacity(app.enabled ? 1.0 : 0.55)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    EditableGlassTextField(placeholder: "显示名称", text: $app.name)
                        .opacity(app.enabled ? 1.0 : 0.65)
                    StatusPill(text: "自定义 App", tint: UI.accent)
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
                Toggle("终端模式", isOn: $app.isTerminal)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                    .foregroundStyle(UI.secondary)
                    .help("开启后总是以目录路径打开")

                if !exists {
                    StatusPill(text: "路径失效", tint: UI.orange, dot: true)
                }

                if app.isTerminal {
                    Picker("", selection: $app.terminalOpenMode) {
                        ForEach(TerminalOpenMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 148)
                } else if exists {
                    StatusPill(text: "已安装", tint: UI.green, dot: true)
                }

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 12))
                        .foregroundStyle(UI.red.opacity(0.85))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(hovering ? UI.red.opacity(0.12) : Color.clear))
                }
                .buttonStyle(.plain)
                .opacity(hovering ? 1 : 0)
                .allowsHitTesting(hovering)
                .help("删除此自定义 App")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(hovering ? UI.rowHover : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}

// MARK: - 内置工具箱行

private struct ToolboxGlassRow: View {
    @EnvironmentObject var model: AppModel
    @Binding var item: ToolboxItem
    var canDrag: Bool = true
    @State private var hovering = false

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
                    .opacity(hovering ? 0.9 : 0.32)
            }

            Toggle("", isOn: $item.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

            ToolboxRowIcon(key: item.key, refreshToken: model.assetRefreshToken)
                .opacity(item.enabled ? 1.0 : 0.55)

            VStack(alignment: .leading, spacing: 1) {
                EditableGlassTextField(placeholder: "显示名称", text: $item.name)
                    .opacity(item.enabled ? 1.0 : 0.65)
                if let hint = descriptor?.hint, !hint.isEmpty {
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
        .padding(.vertical, 7)
        .background(hovering ? UI.rowHover : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    @ViewBuilder
    private var optionControl: some View {
        if isTerminalItem {
            HStack(spacing: 8) {
                if let desc = descriptor, desc.appBundleID != nil || desc.appName != nil {
                    let installed = UIAssetCache.shared.appURL(for: desc) != nil
                    if !installed {
                        StatusPill(text: "未安装", tint: UI.tertiary)
                    }
                }
                Picker("", selection: Binding(
                    get: { model.config.terminalOpenMode(for: item.key) },
                    set: { model.config.terminalOpenModes[item.key] = $0 }
                )) {
                    ForEach(TerminalOpenMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 152)
            }
        } else if item.key == "permanentDelete" {
            Picker("", selection: $model.config.confirmPermanentDelete) {
                Text("需要再次确认").tag(true)
                Text("不需要再次确认").tag(false)
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 152)
        } else if item.key == "cut" {
            Picker("", selection: $model.config.hideFilesWhenCutting) {
                Text("剪切时隐藏选中的文件").tag(true)
                Text("剪切时不隐藏选中的文件").tag(false)
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 186)
        } else if item.key == "copyPath" {
            Picker("", selection: $model.config.copyRealPath) {
                Text("原始路径").tag(false)
                Text("真实路径（解析符号链接）").tag(true)
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 186)
        } else if item.key == "compress7z" || item.key == "compress7zDelete" || item.key == "compressSeparate7z" {
            let ready = UIAssetCache.shared.has7zTool()
            StatusPill(text: ready ? "7zz 已就绪" : "需安装 7zz", tint: ready ? UI.green : UI.orange, dot: true)
        } else if item.key == "convertWebP" {
            let ready = UIAssetCache.shared.hasCWEBPTool()
            StatusPill(text: ready ? "cwebp 已就绪" : "需安装 cwebp", tint: ready ? UI.green : UI.orange, dot: true)
        } else if let desc = descriptor, desc.appBundleID != nil || desc.appName != nil {
            let installed = UIAssetCache.shared.appURL(for: desc) != nil
            StatusPill(text: installed ? "已安装" : "未安装", tint: installed ? UI.green : UI.tertiary, dot: installed)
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
            Image(nsImage: UIAssetCache.shared.icon(forFilePath: appURL.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
        } else if let custom = ToolboxCatalog.descriptor(for: key)?.customMenuIcon,
                  let image = UIAssetCache.shared.namedImage("ui_\(custom)") {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 28, height: 28)
        } else if let image = UIAssetCache.shared.namedImage("ui_tool_\(key)") {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 28, height: 28)
        } else {
            Image(systemName: ToolboxCatalog.descriptor(for: key)?.symbol ?? "wrench")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(UI.accent)
                .frame(width: 28, height: 28)
        }
    }
}
