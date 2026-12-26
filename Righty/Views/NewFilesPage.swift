import SwiftUI
import AppKit
import UniformTypeIdentifiers

// 新建文件设置页

struct NewFilesPage: View {
    @EnvironmentObject var model: AppModel
    @State private var draggedID: UUID?
    @State private var scrollToID: UUID?

    private var lang: AppLanguage { model.config.language }

    private enum PostCreateAction: String, CaseIterable, Identifiable {
        case none
        case open
        case rename
        var id: String { rawValue }

        func title(lang: AppLanguage) -> String {
            switch self {
            case .none: return L10n.t("仅创建文件", "Create Only", lang: lang)
            case .open: return L10n.t("创建后自动打开", "Open After Creating", lang: lang)
            case .rename: return L10n.t("创建后自动重命名", "Rename After Creating", lang: lang)
            }
        }
    }

    private var postCreateBinding: Binding<PostCreateAction> {
        Binding(
            get: {
                if model.config.autoOpenCreatedFile { return .open }
                if model.config.autoRenameCreatedFile { return .rename }
                return .none
            },
            set: { mode in
                var next = model.config
                next.autoOpenCreatedFile = (mode == .open)
                next.autoRenameCreatedFile = (mode == .rename)
                model.config = next
            }
        )
    }

    private var masterCheckState: MasterCheckState {
        let total = model.config.newFileTypes.count
        guard total > 0 else { return .off }
        let enabledCount = model.config.newFileTypes.filter(\.enabled).count
        if enabledCount == 0 { return .off }
        if enabledCount == total { return .on }
        return .mixed
    }

    private func toggleAll() {
        let shouldEnable = masterCheckState != .on
        var next = model.config.newFileTypes
        for idx in next.indices {
            next[idx].enabled = shouldEnable
        }
        model.config.newFileTypes = next
    }

    var body: some View {
        let _ = model.assetRefreshToken
        VStack(spacing: 0) {
            GlassPageHeader(section: .newFiles) {
                MasterTogglePill(
                    state: masterCheckState,
                    disabled: model.config.newFileTypes.isEmpty,
                    onToggle: toggleAll
                )
                GlassButton(title: L10n.t("重置", "Reset", lang: lang), systemImage: "arrow.counterclockwise") {
                    model.confirmReset(
                        title: L10n.t("确认重置新建文件", "Reset New File Types", lang: lang),
                        message: L10n.t("新建文件类型列表及模板绑定将恢复为默认设置。", "File types and template bindings will be restored to defaults.", lang: lang)
                    ) {
                        model.config.newFileTypes = RightyConfig.default.newFileTypes
                    }
                }
                GlassButton(title: L10n.t("添加类型", "Add Type", lang: lang), systemImage: "plus", role: .primary) {
                    scrollToID = model.addFileType()
                }
            }

            // 创建后行为控制条
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Text(L10n.t("新建完成后：", "After creating:", lang: lang))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(UI.secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Picker("", selection: postCreateBinding) {
                        ForEach(PostCreateAction.allCases) { mode in
                            Text(mode.title(lang: lang)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 416)

                    Spacer(minLength: 8)

                    Text(L10n.t(
                        "共 \(model.config.newFileTypes.count) 种 · 已启用 \(model.config.newFileTypes.filter { $0.enabled && !$0.normalizedExt.isEmpty }.count) 种",
                        "\(model.config.newFileTypes.filter { $0.enabled && !$0.normalizedExt.isEmpty }.count) / \(model.config.newFileTypes.count) enabled",
                        lang: lang
                    ))
                        .font(.system(size: 11.5))
                        .foregroundStyle(UI.tertiary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                if model.config.autoRenameCreatedFile && !model.accessibilityGranted {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(UI.orange)
                        Text(L10n.t(
                            "「创建后自动重命名」需要授予辅助功能权限，否则仅会在访达中自动选中新文件。",
                            "Auto-rename requires Accessibility permission; otherwise the new file is only selected.",
                            lang: lang
                        ))
                            .font(.system(size: 11.5))
                            .foregroundStyle(UI.secondary)
                        Spacer()
                        GlassButton(title: L10n.t("前往授权", "Grant Access", lang: lang), systemImage: "arrow.up.forward") {
                            model.openAccessibilitySettings()
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .liquidGlassCard(cornerRadius: 12)
            .padding(.horizontal, 26)
            .padding(.bottom, 12)

            // 文件类型列表
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        let lastID = model.config.newFileTypes.last?.id
                        ForEach($model.config.newFileTypes) { $type in
                            let snapshot = type
                            NewFileGlassRow(
                                type: $type,
                                onPickTemplate: { model.pickTemplate(for: snapshot.id) },
                                onClearTemplate: { model.clearTemplate(for: snapshot.id) },
                                onDelete: { model.removeFileType(id: snapshot.id) }
                            )
                            .id(snapshot.id)
                            .onDrag {
                                draggedID = snapshot.id
                                return NSItemProvider(object: snapshot.id.uuidString as NSString)
                            }
                            .onDrop(
                                of: [.text],
                                delegate: ReorderDropDelegate(
                                    targetItem: snapshot,
                                    items: $model.config.newFileTypes,
                                    draggedID: $draggedID
                                )
                            )

                            if snapshot.id != lastID {
                                Rectangle()
                                    .fill(UI.hairline)
                                    .frame(height: 0.7)
                                    .padding(.leading, 56)
                            }
                        }
                    }
                }
                .onChange(of: scrollToID) { _, targetID in
                    guard let targetID else { return }
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo(targetID, anchor: .bottom)
                    }
                    scrollToID = nil
                }
            }
            .liquidGlassCard(cornerRadius: 14)
            .padding(.horizontal, 26)
            .padding(.bottom, 22)
        }
    }
}

private struct NewFileGlassRow: View {
    @EnvironmentObject var model: AppModel
    @Binding var type: NewFileType
    let onPickTemplate: () -> Void
    let onClearTemplate: () -> Void
    let onDelete: () -> Void
    @State private var hovering = false

    private var lang: AppLanguage { model.config.language }

    var body: some View {
        HStack(spacing: 12) {
            DragHandle()
                .opacity(hovering ? 0.9 : 0.35)

            Toggle("", isOn: $type.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

            FileTypeIcon(ext: type.ext)
                .opacity(type.enabled ? 1.0 : 0.52)

            EditableGlassTextField(
                placeholder: L10n.t("显示名称", "Display Name", lang: lang),
                text: Binding(
                    get: { L10n.newFileName(for: type, lang: lang) },
                    set: { type.name = $0 }
                )
            )
                .opacity(type.enabled ? 1.0 : 0.65)
                .frame(maxWidth: .infinity, alignment: .leading)

            // 后缀胶囊（自动去除前导 '.' 与非法路径字符）
            HStack(spacing: 2) {
                Text(".")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(UI.tertiary)
                EditableGlassTextField(
                    placeholder: "ext",
                    text: $type.ext,
                    font: .system(size: 12, weight: .semibold, design: .monospaced),
                    color: UI.link,
                    width: 68,
                    sanitize: { raw in
                        NewFileType.normalizeExt(raw)
                            .replacingOccurrences(of: "/", with: "")
                            .replacingOccurrences(of: ":", with: "")
                            .replacingOccurrences(of: "\0", with: "")
                            .components(separatedBy: .whitespacesAndNewlines)
                            .joined()
                    }
                )
            }

            // 模板绑定胶囊
            templateCell
                .frame(width: 174, alignment: .trailing)

            // 悬停显示的删除按钮
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(UI.red.opacity(0.85))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(hovering ? UI.red.opacity(0.12) : Color.clear))
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
            .allowsHitTesting(hovering)
            .help("删除此文件类型")
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(hovering ? UI.rowHover : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private func templateDisplayName(_ path: String) -> String {
        if path.hasPrefix("builtin:") { return L10n.t("内置空白模板", "Built-in Template", lang: lang) }
        return URL(fileURLWithPath: path).lastPathComponent
    }

    private func isTemplateMissing(_ path: String) -> Bool {
        if path.hasPrefix("builtin:") { return false }
        return !UIAssetCache.shared.fileExists(atPath: path)
    }

    @ViewBuilder private var templateCell: some View {
        if let path = type.templatePath, !path.isEmpty {
            let missing = isTemplateMissing(path)
            HStack(spacing: 5) {
                Image(systemName: missing ? "exclamationmark.triangle.fill" : "doc.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(missing ? UI.orange : UI.accent)
                Text(missing ? L10n.t("模板缺失", "Missing", lang: lang) : templateDisplayName(path))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(missing ? UI.orange : UI.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(path.hasPrefix("builtin:") ? L10n.t("使用 App 内置合法模板", "Uses bundled blank template", lang: lang) : (missing ? "\(L10n.t("模板文件已不存在", "Template missing", lang: lang)): \(path)" : path))
                Button(action: onClearTemplate) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(UI.tertiary)
                }
                .buttonStyle(.plain)
                .help(L10n.t("移除模板绑定", "Remove template", lang: lang))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(missing ? UI.orange.opacity(0.14) : UI.glassInputFill))
        } else {
            Button(action: onPickTemplate) {
                HStack(spacing: 4) {
                    Image(systemName: "paperclip")
                        .font(.system(size: 10.5))
                    Text(L10n.t("绑定模板…", "Attach Template…", lang: lang))
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(UI.link)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(UI.accent.opacity(hovering ? 0.16 : 0.10)))
            }
            .buttonStyle(.plain)
        }
    }
}

struct FileTypeIcon: View {
    let ext: String

    var body: some View {
        Image(nsImage: UIAssetCache.shared.icon(forExtension: ext))
            .resizable()
            .interpolation(.high)
            .frame(width: 28, height: 28)
    }
}
