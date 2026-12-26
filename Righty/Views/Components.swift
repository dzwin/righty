import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - 窗口背景

struct LiquidGlassCanvasBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let glowPrimary = colorScheme == .dark ? 0.12 : 0.08
        let glowSecondary = colorScheme == .dark ? 0.08 : 0.06
        ZStack {
            VisualEffectSurface(material: .underWindowBackground, blendingMode: .behindWindow)
            // 静态渐变底图栅格化为单张纹理，避免列表滚动时逐帧重算两层大半径渐变
            ZStack {
                UI.canvasTint
                RadialGradient(
                    colors: [UI.accent.opacity(glowPrimary), Color.clear],
                    center: UnitPoint(x: 0.86, y: 0.08),
                    startRadius: 20,
                    endRadius: 520
                )
                RadialGradient(
                    colors: [UI.accentCyan.opacity(glowSecondary), Color.clear],
                    center: UnitPoint(x: 0.14, y: 0.92),
                    startRadius: 20,
                    endRadius: 460
                )
            }
            .drawingGroup()
        }
        .ignoresSafeArea()
    }
}

// MARK: - 页面顶栏

struct GlassPageHeader<Trailing: View>: View {
    @EnvironmentObject var model: AppModel
    let section: SidebarSection
    @ViewBuilder var trailing: () -> Trailing

    init(section: SidebarSection, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.section = section
        self.trailing = trailing
    }

    var body: some View {
        let lang = model.config.language
        HStack(spacing: 14) {
            uiImage(section.iconName)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 34, height: 34)
                .shadow(color: UI.shadow, radius: 4, x: 0, y: 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(section.title(lang: lang))
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(UI.text)
                    .lineLimit(1)
                Text(section.subtitle(lang: lang))
                    .font(.system(size: 12))
                    .foregroundStyle(UI.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .layoutPriority(0)

            Spacer(minLength: 10)

            HStack(spacing: 8) {
                trailing()
            }
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }
        .padding(.horizontal, 26)
        .padding(.top, 20)
        .padding(.bottom, 14)
        .background(WindowDragArea())
    }
}

// 页头右侧的开关胶囊
struct GlassHeaderTogglePill: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 7) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(UI.text.opacity(0.86))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, 11)
        .frame(height: 30)
        .fixedSize(horizontal: true, vertical: false)
        .liquidGlassCard(cornerRadius: 9)
    }
}

// MARK: - 分组卡片

struct GlassSectionCard<HeaderAccessory: View, Content: View>: View {
    let icon: String?
    let title: String
    @ViewBuilder var accessory: () -> HeaderAccessory
    @ViewBuilder var content: () -> Content

    init(
        icon: String? = nil,
        title: String,
        @ViewBuilder accessory: @escaping () -> HeaderAccessory = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.icon = icon
        self.title = title
        self.accessory = accessory
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                if let icon {
                    uiImage(icon)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(UI.text)
                Spacer(minLength: 8)
                accessory()
            }

            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(cornerRadius: 14)
    }
}

// MARK: - 按钮

enum GlassButtonRole {
    case normal
    case primary
    case destructive
    case subtle
}

struct GlassButton: View {
    var title: String? = nil
    var systemImage: String? = nil
    var role: GlassButtonRole = .normal
    var disabled: Bool = false
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11.5, weight: .semibold))
                }
                if let title {
                    Text(title)
                        .font(.system(size: 12.5, weight: role == .primary ? .semibold : .medium))
                        .lineLimit(1)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(foregroundColor)
            .frame(height: 30)
            .frame(minWidth: title == nil ? 30 : nil)
            .padding(.horizontal, title == nil ? 0 : 12)
            .background(backgroundView)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(borderStyle, lineWidth: 0.9)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1.0)
        .onHover { hovering = $0 }
    }

    private var foregroundColor: Color {
        switch role {
        case .primary: return .white
        case .destructive: return UI.red
        case .normal: return UI.text
        case .subtle: return UI.secondary
        }
    }

    @ViewBuilder
    private var backgroundView: some View {
        switch role {
        case .primary:
            LinearGradient(
                colors: [
                    UI.accent.opacity(hovering ? 1.0 : 0.95),
                    UI.accentCyan.opacity(hovering ? 0.95 : 0.88),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .destructive:
            UI.red.opacity(hovering ? 0.18 : 0.11)
        case .normal:
            let specOpacity = colorScheme == .dark
                ? (hovering ? 0.08 : 0.045)
                : (hovering ? 0.22 : 0.14)
            ZStack {
                UI.glassCardElevated.opacity(hovering ? 1.0 : 0.88)
                LinearGradient(
                    colors: [Color.white.opacity(specOpacity), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        case .subtle:
            hovering ? UI.rowHover : Color.clear
        }
    }

    private var borderStyle: LinearGradient {
        switch role {
        case .primary:
            return LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0.10)], startPoint: .top, endPoint: .bottom)
        case .destructive:
            return LinearGradient(colors: [UI.red.opacity(0.35), UI.red.opacity(0.15)], startPoint: .top, endPoint: .bottom)
        case .normal:
            return LinearGradient(colors: [UI.glassStrokeTop, UI.glassStrokeBottom], startPoint: .top, endPoint: .bottom)
        case .subtle:
            return LinearGradient(colors: [Color.clear, Color.clear], startPoint: .top, endPoint: .bottom)
        }
    }
}

// 兼容别名
typealias BarButton = GlassButton

// MARK: - 行内点击可编辑文本（非编辑态只渲染 Text，编辑时按需挂载 TextField）

struct EditableGlassTextField: View {
    let placeholder: String
    @Binding var text: String
    var font: Font = .system(size: 13.5, weight: .medium)
    var color: Color = UI.text
    var width: CGFloat? = nil
    var alignment: Alignment = .leading
    var allowEmpty: Bool = false
    var sanitize: ((String) -> String)? = nil

    @State private var isEditing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    private func beginEditing() {
        draft = text
        isEditing = true
        DispatchQueue.main.async {
            focused = true
        }
    }

    private func commitEditing() {
        guard isEditing else { return }
        let raw = sanitize?(draft) ?? draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if allowEmpty || !raw.isEmpty {
            if raw != text {
                text = raw
            }
        }
        isEditing = false
        focused = false
    }

    private func cancelEditing() {
        draft = text
        isEditing = false
        focused = false
    }

    var body: some View {
        Group {
            if isEditing {
                TextField(placeholder, text: $draft)
                    .textFieldStyle(.plain)
                    .font(font)
                    .foregroundStyle(color)
                    .focused($focused)
                    .onSubmit {
                        commitEditing()
                    }
                    .onExitCommand {
                        cancelEditing()
                    }
                    .onChange(of: focused) { _, isFocused in
                        if !isFocused {
                            commitEditing()
                        }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .rightyCommitInlineEdits)) { _ in
                        commitEditing()
                    }
            } else {
                Text(text.isEmpty ? placeholder : text)
                    .font(font)
                    .foregroundStyle(text.isEmpty ? UI.tertiary : color)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .frame(width: width, alignment: alignment)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isEditing ? UI.glassInputFill : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    isEditing ? UI.accent.opacity(0.68) : Color.clear,
                    lineWidth: isEditing ? 1.2 : 0.8
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if !isEditing {
                beginEditing()
            }
        }
        .onDisappear {
            // 行被删除或页面重置触发 onDisappear 时仅清理本地编辑态，避免写入已失效的 ForEach 绑定
            isEditing = false
            focused = false
        }
    }
}

// MARK: - 状态胶囊标签

struct StatusPill: View {
    let text: String
    let tint: Color
    var dot: Bool = false

    var body: some View {
        HStack(spacing: 5) {
            if dot {
                Circle()
                    .fill(tint)
                    .frame(width: 6, height: 6)
            }
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 9)
        .padding(.vertical, 3.5)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(0.13))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(tint.opacity(0.24), lineWidth: 0.7)
        )
    }
}

// MARK: - 搜索框

struct GlassSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(UI.secondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(UI.text)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(UI.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 30)
        .background(
            Capsule(style: .continuous)
                .fill(UI.glassInputFill)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(UI.glassStrokeBottom, lineWidth: 0.8)
        )
    }
}

// MARK: - 通用交互小组件

enum MasterCheckState {
    case off
    case mixed
    case on

    var symbolName: String {
        switch self {
        case .off: return "circle"
        case .mixed: return "minus.circle.fill"
        case .on: return "checkmark.circle.fill"
        }
    }
}

struct MasterTogglePill: View {
    @EnvironmentObject var model: AppModel
    let state: MasterCheckState
    var titleOverride: String? = nil
    var disabled: Bool = false
    let onToggle: () -> Void

    var body: some View {
        let lang = model.config.language
        GlassButton(
            title: titleOverride ?? (state == .on ? L10n.t("全部停用", "Disable All", lang: lang) : L10n.t("全部启用", "Enable All", lang: lang)),
            systemImage: state.symbolName,
            role: .normal,
            disabled: disabled,
            action: onToggle
        )
    }
}

struct DragHandle: View {
    var isSelected: Bool = false

    var body: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(isSelected ? UI.accent : UI.tertiary)
            .opacity(isSelected ? 1.0 : 0.48)
            .frame(width: 18, height: 22)
    }
}

// 列表行内轻量操作按钮（仅按钮自身响应悬停，避免整行触发 onHover 重排）
struct SubtleIconActionButton: View {
    let systemImage: String
    var tint: Color = UI.secondary
    var hoverFill: Color = UI.rowHover
    var size: CGFloat = 26
    var iconSize: CGFloat = 12
    var disabled: Bool = false
    var helpText: String? = nil
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: .medium))
                .foregroundStyle(tint.opacity(disabled ? 0.35 : (hovering ? 1.0 : 0.62)))
                .frame(width: size, height: size)
                .background(Circle().fill(hovering && !disabled ? hoverFill : Color.clear))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovering = $0 }
        .help(helpText ?? "")
    }
}

// 列表拖拽排序代理
struct ReorderDropDelegate<Item: Identifiable>: DropDelegate where Item.ID: Equatable {
    let targetItem: Item
    @Binding var items: [Item]
    @Binding var draggedID: Item.ID?
    var isEnabled: Bool = true

    func validateDrop(info: DropInfo) -> Bool {
        isEnabled && draggedID != nil
    }

    func dropEntered(info: DropInfo) {
        guard isEnabled,
              let draggedID,
              draggedID != targetItem.id,
              let from = items.firstIndex(where: { $0.id == draggedID }),
              let to = items.firstIndex(where: { $0.id == targetItem.id }) else {
            return
        }
        withAnimation(.easeInOut(duration: 0.16)) {
            items.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard isEnabled, draggedID != nil else { return DropProposal(operation: .forbidden) }
        return DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedID = nil
        return isEnabled
    }
}

extension View {
    // 只在未筛选时启用拖拽排序，避免筛掉部分项后把原数组顺序拖乱
    @ViewBuilder
    func conditionalReorderDrag<Item: Identifiable>(
        enabled: Bool,
        item: Item,
        items: Binding<[Item]>,
        draggedID: Binding<Item.ID?>
    ) -> some View where Item.ID == UUID {
        if enabled {
            self
                .onDrag {
                    draggedID.wrappedValue = item.id
                    return NSItemProvider(object: item.id.uuidString as NSString)
                }
                .onDrop(
                    of: [.text],
                    delegate: ReorderDropDelegate(
                        targetItem: item,
                        items: items,
                        draggedID: draggedID,
                        isEnabled: true
                    )
                )
        } else {
            self
        }
    }
}

// 隐藏标题栏后让顶部区域仍然能拖着移动窗口
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// 强制使用悬浮式滚动条（.overlay），避免系统插鼠标时切回占宽滚动条导致窗口启动或切页时左右跳动
struct OverlayScrollbarsConfigurator<Trigger: Equatable>: NSViewRepresentable {
    let trigger: Trigger

    static func applyOverlayScrollers(in view: NSView?) {
        guard let root = view else { return }
        if let scrollView = root as? NSScrollView {
            if scrollView.scrollerStyle != .overlay {
                scrollView.scrollerStyle = .overlay
            }
            if !scrollView.autohidesScrollers {
                scrollView.autohidesScrollers = true
            }
        }
        for subview in root.subviews {
            applyOverlayScrollers(in: subview)
        }
    }

    final class ProbeView: NSView {
        private var styleObserver: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyNowAndNextRunLoop()
            if styleObserver == nil {
                styleObserver = NotificationCenter.default.addObserver(
                    forName: NSScroller.preferredScrollerStyleDidChangeNotification,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.applyNowAndNextRunLoop()
                }
            }
        }

        deinit {
            if let styleObserver {
                NotificationCenter.default.removeObserver(styleObserver)
            }
        }

        func applyNowAndNextRunLoop() {
            OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: window?.contentView)
            DispatchQueue.main.async { [weak self] in
                OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: self?.window?.contentView)
            }
        }
    }

    func makeNSView(context: Context) -> ProbeView {
        ProbeView()
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.applyNowAndNextRunLoop()
    }
}
