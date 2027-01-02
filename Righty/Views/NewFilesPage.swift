import SwiftUI
import AppKit
import UniformTypeIdentifiers

// 新建文件设置页

struct NewFilesPage: View {
    @EnvironmentObject var model: AppModel
    @State private var draggedID: UUID?
    @State private var scrollToID: UUID?
    @State private var showingAddSheet = false

    private var lang: AppLanguage { model.config.language }

    private enum PostCreateAction: String, CaseIterable, Identifiable {
        case none
        case open
        case rename
        var id: String { rawValue }

        func title(lang: AppLanguage) -> String {
            switch self {
            case .none: return L10n.t("仅创建文件", "Create Only", lang: lang)
            case .open: return L10n.t("创建后自动打开", "Auto-Open", lang: lang)
            case .rename: return L10n.t("创建后自动重命名", "Auto-Rename", lang: lang)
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
                    showingAddSheet = true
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
                    LiquidGlassSegmentedControl(
                        options: PostCreateAction.allCases,
                        selection: postCreateBinding,
                        title: { $0.title(lang: lang) }
                    )
                    .frame(width: 380)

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
                    VStack(spacing: 0) {
                        let lastID = model.config.newFileTypes.last?.id
                        let lang = model.config.language
                        ForEach($model.config.newFileTypes) { $type in
                            let snapshot = type
                            let templateMissing: Bool = {
                                guard let p = snapshot.templatePath, !p.isEmpty, !p.hasPrefix("builtin:") else {
                                    return false
                                }
                                return !UIAssetCache.shared.fileExists(atPath: p)
                            }()
                            NewFileGlassRow(
                                type: $type,
                                lang: lang,
                                icon: UIAssetCache.shared.rowIcon(forExtension: snapshot.ext),
                                displayName: L10n.newFileName(for: snapshot, lang: lang),
                                templateMissing: templateMissing,
                                onPickTemplate: { model.pickTemplate(for: snapshot.id) },
                                onRestoreBuiltinTemplate: snapshot.builtinTemplatePath.map { path in
                                    { model.restoreBuiltinTemplate(for: snapshot.id, templatePath: path) }
                                },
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
        .sheet(isPresented: $showingAddSheet) {
            AddFileTypeSheet(
                lang: lang,
                onAdd: { name, ext, templatePath in
                    scrollToID = model.addFileType(name: name, ext: ext, templatePath: templatePath)
                },
                onEnableExisting: { existingID in
                    if let idx = model.config.newFileTypes.firstIndex(where: { $0.id == existingID }) {
                        model.config.newFileTypes[idx].enabled = true
                    }
                    scrollToID = existingID
                }
            )
        }
    }
}

private struct AddFileTypeSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let lang: AppLanguage
    let onAdd: (String, String, String?) -> Void
    let onEnableExisting: (UUID) -> Void

    @State private var extInput: String = ""
    @State private var nameInput: String = ""
    @State private var nameEditedManually = false
    @State private var templatePath: String?
    @FocusState private var extFocused: Bool

    private var cleanExt: String {
        NewFileType.normalizeExt(extInput)
    }

    private var duplicateExisting: NewFileType? {
        guard !cleanExt.isEmpty else { return nil }
        return model.config.newFileTypes.first {
            $0.normalizedExt.caseInsensitiveCompare(cleanExt) == .orderedSame
        }
    }

    private var blocksDuplicateAdd: Bool {
        guard let existing = duplicateExisting else { return false }
        let hasDistinctCustomTemplate: Bool = {
            guard let path = templatePath, !path.isEmpty, !path.hasPrefix("builtin:") else { return false }
            return path != existing.templatePath
        }()
        return !hasDistinctCustomTemplate
    }

    private var suggestedName: String {
        guard !cleanExt.isEmpty else { return "" }
        let upper = cleanExt.uppercased()
        return "\(upper) (.\(cleanExt))"
    }

    private var effectiveName: String {
        let trimmed = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? suggestedName : trimmed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "doc.badge.plus")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(UI.accent)
                Text(L10n.t("添加新建文件类型", "Add New File Type", lang: lang))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(UI.text)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.t("文件扩展名", "File Extension", lang: lang))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(UI.secondary)
                    HStack(spacing: 4) {
                        Text(".")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(UI.tertiary)
                        TextField(L10n.t("例如：md、log、toml", "e.g. md, log, toml", lang: lang), text: $extInput)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(UI.text)
                            .focused($extFocused)
                            .onChange(of: extInput) { _, newValue in
                                let normalized = NewFileType.normalizeExt(newValue)
                                if !nameEditedManually {
                                    nameInput = normalized.isEmpty ? "" : "\(normalized.uppercased()) (.\(normalized))"
                                }
                                if let builtin = NewFileType.builtinTemplatePath(forExt: normalized),
                                   templatePath == nil || templatePath?.hasPrefix("builtin:") == true {
                                    templatePath = builtin
                                } else if templatePath?.hasPrefix("builtin:") == true {
                                    templatePath = nil
                                }
                            }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(UI.glassInputFill))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(duplicateExisting != nil ? UI.orange.opacity(0.75) : UI.glassStrokeBottom, lineWidth: 0.8))

                    if let existing = duplicateExisting {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(UI.orange)
                            Text(existing.enabled
                                 ? L10n.t("列表中已存在「\(L10n.newFileName(for: existing, lang: lang))」", "\"\(L10n.newFileName(for: existing, lang: lang))\" already exists", lang: lang)
                                 : L10n.t("「\(L10n.newFileName(for: existing, lang: lang))」已在列表中（未启用）", "\"\(L10n.newFileName(for: existing, lang: lang))\" already exists (disabled)", lang: lang))
                                .font(.system(size: 11.5))
                                .foregroundStyle(UI.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 6)
                            GlassButton(
                                title: existing.enabled
                                    ? L10n.t("定位", "Locate", lang: lang)
                                    : L10n.t("启用已有项", "Enable Existing", lang: lang),
                                role: existing.enabled ? .normal : .primary
                            ) {
                                onEnableExisting(existing.id)
                                dismiss()
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(UI.orange.opacity(0.11)))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(UI.orange.opacity(0.28), lineWidth: 0.7))
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.t("菜单显示名称", "Menu Display Name", lang: lang))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(UI.secondary)
                    TextField(L10n.t("例如：日志文件 (.log)", "e.g. Log File (.log)", lang: lang), text: $nameInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(UI.text)
                        .onChange(of: nameInput) { _, newValue in
                            if !newValue.isEmpty && newValue != suggestedName {
                                nameEditedManually = true
                            } else if newValue.isEmpty {
                                nameEditedManually = false
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(UI.glassInputFill))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(UI.glassStrokeBottom, lineWidth: 0.8))
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.t("模板文件（可选）", "Template File (Optional)", lang: lang))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(UI.secondary)
                    HStack(spacing: 8) {
                        if let path = templatePath, !path.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(UI.accent)
                                Text(path.hasPrefix("builtin:")
                                     ? L10n.t("内置空白模板", "Built-in Template", lang: lang)
                                     : URL(fileURLWithPath: path).lastPathComponent)
                                    .font(.system(size: 12))
                                    .foregroundStyle(UI.text)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Button {
                                    templatePath = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(UI.tertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(UI.glassInputFill))
                        } else {
                            Text(L10n.t("未绑定（默认新建空文件）", "None (creates an empty file)", lang: lang))
                                .font(.system(size: 12))
                                .foregroundStyle(UI.tertiary)
                            Spacer()
                        }

                        GlassButton(title: L10n.t("选择文件…", "Choose…", lang: lang), systemImage: "paperclip") {
                            let panel = NSOpenPanel()
                            model.applyAppearance(to: panel)
                            panel.canChooseFiles = true
                            panel.canChooseDirectories = false
                            panel.allowsMultipleSelection = false
                            panel.prompt = L10n.t("选择模板", "Choose Template", lang: lang)
                            if panel.runModal() == .OK, let url = panel.url {
                                templatePath = url.path
                                if cleanExt.isEmpty && !url.pathExtension.isEmpty {
                                    extInput = url.pathExtension
                                }
                            }
                        }
                    }
                }
            }

            HStack {
                Spacer()
                GlassButton(title: L10n.t("取消", "Cancel", lang: lang)) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                GlassButton(
                    title: L10n.t("添加", "Add", lang: lang),
                    systemImage: "plus",
                    role: .primary,
                    disabled: cleanExt.isEmpty || blocksDuplicateAdd
                ) {
                    onAdd(effectiveName, cleanExt, templatePath)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(22)
        .frame(width: 410)
        .background(LiquidGlassCanvasBackground())
        .onAppear {
            DispatchQueue.main.async {
                extFocused = true
            }
        }
    }
}

private struct NewFileGlassRow: View {
    @Binding var type: NewFileType
    let lang: AppLanguage
    let icon: NSImage
    let displayName: String
    let templateMissing: Bool
    let onPickTemplate: () -> Void
    let onRestoreBuiltinTemplate: (() -> Void)?
    let onClearTemplate: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            DragHandle()

            GlassMiniToggle(isOn: $type.enabled, accessibilityLabel: displayName, lang: lang)

            Image(nsImage: icon)
                .resizable()
                .frame(width: 28, height: 28)
                .opacity(type.enabled ? 1.0 : 0.52)

            EditableGlassTextField(
                placeholder: L10n.t("显示名称", "Display Name", lang: lang),
                text: Binding(
                    get: { displayName },
                    set: { type.name = L10n.canonicalNewFileName(edited: $0, type: type) }
                ),
                allowEmpty: true
            )
                .opacity(type.enabled ? 1.0 : 0.65)
                .frame(maxWidth: .infinity, alignment: .leading)

            // 后缀胶囊（自动去除前导 '.' 与非法路径字符，并同步内置空白模板）
            HStack(spacing: 0) {
                Text(".")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(UI.tertiary)
                EditableGlassTextField(
                    placeholder: "ext",
                    text: Binding(
                        get: { type.ext },
                        set: { newRaw in
                            let normalized = NewFileType.normalizeExt(newRaw)
                            guard !normalized.isEmpty else { return }
                            type.ext = normalized
                            if let builtin = NewFileType.builtinTemplatePath(forExt: normalized) {
                                if type.templatePath == nil || type.templatePath?.hasPrefix("builtin:") == true {
                                    type.templatePath = builtin
                                }
                            } else if type.templatePath?.hasPrefix("builtin:") == true {
                                type.templatePath = nil
                            }
                        }
                    ),
                    font: .system(size: 12, weight: .semibold, design: .monospaced),
                    color: UI.link,
                    width: 68,
                    sanitize: { raw in
                        NewFileType.normalizeExt(raw)
                    }
                )
            }

            // 模板绑定胶囊
            templateCell
                .frame(width: 174, alignment: .trailing)

            SubtleIconActionButton(
                systemImage: "trash",
                tint: UI.red,
                hoverFill: UI.red.opacity(0.12),
                helpText: L10n.t("删除此文件类型", "Delete file type", lang: lang),
                action: onDelete
            )
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .contentShape(Rectangle())
    }

    private func templateDisplayName(_ path: String) -> String {
        if path.hasPrefix("builtin:") { return L10n.t("内置空白模板", "Built-in Template", lang: lang) }
        return URL(fileURLWithPath: path).lastPathComponent
    }

    @ViewBuilder private var templateCell: some View {
        if let path = type.templatePath, !path.isEmpty {
            let missing = templateMissing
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
        } else if let onRestoreBuiltinTemplate {
            Menu {
                Button {
                    onRestoreBuiltinTemplate()
                } label: {
                    Label(L10n.t("恢复内置空白模板", "Restore Built-in Template", lang: lang), systemImage: "arrow.counterclockwise")
                }
                Button {
                    onPickTemplate()
                } label: {
                    Label(L10n.t("选择本地模板文件…", "Choose Local Template…", lang: lang), systemImage: "paperclip")
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "paperclip")
                        .font(.system(size: 10.5))
                    Text(L10n.t("绑定模板…", "Attach Template…", lang: lang))
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(UI.link)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(UI.accent.opacity(0.12)))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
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
                .background(Capsule().fill(UI.accent.opacity(0.12)))
            }
            .buttonStyle(.plain)
        }
    }
}

struct FileTypeIcon: View {
    let ext: String

    var body: some View {
        Image(nsImage: UIAssetCache.shared.rowIcon(forExtension: ext))
            .resizable()
            .frame(width: 28, height: 28)
    }
}
