import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - 窗口背景

struct LiquidGlassCanvasBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [UI.detailCanvasTop, UI.detailCanvasBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            LinearGradient(
                colors: [
                    UI.accentCyan.opacity(colorScheme == .dark ? 0.06 : 0.07),
                    Color.clear,
                    UI.accent.opacity(colorScheme == .dark ? 0.08 : 0.08)
                ],
                startPoint: .bottomLeading,
                endPoint: .topTrailing
            )
            // 轻量原生渐变光晕，让半透明玻璃卡片透出柔和层次且不建离屏金属层
            RadialGradient(
                colors: [
                    colorScheme == .dark
                        ? UI.accent.opacity(0.14)
                        : Color(red: 0.36, green: 0.64, blue: 0.98, opacity: 0.22),
                    Color.clear
                ],
                center: UnitPoint(x: 0.88, y: 0.08),
                startRadius: 20,
                endRadius: 520
            )
            RadialGradient(
                colors: [
                    colorScheme == .dark
                        ? UI.accentCyan.opacity(0.10)
                        : Color(red: 0.52, green: 0.58, blue: 0.96, opacity: 0.15),
                    Color.clear
                ],
                center: UnitPoint(x: 0.10, y: 0.92),
                startRadius: 20,
                endRadius: 460
            )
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
    let systemIcon: String?
    let systemIconTint: Color
    let title: String
    @ViewBuilder var accessory: () -> HeaderAccessory
    @ViewBuilder var content: () -> Content

    init(
        icon: String? = nil,
        systemIcon: String? = nil,
        systemIconTint: Color = UI.link,
        title: String,
        @ViewBuilder accessory: @escaping () -> HeaderAccessory = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.icon = icon
        self.systemIcon = systemIcon
        self.systemIconTint = systemIconTint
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
                } else if let systemIcon {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(systemIconTint.opacity(0.14))
                        Image(systemName: systemIcon)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(systemIconTint)
                    }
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
    var fullWidth: Bool = false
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
            .fixedSize(horizontal: !fullWidth, vertical: false)
            .foregroundStyle(foregroundColor)
            .frame(height: 30)
            .frame(minWidth: title == nil ? 30 : nil, maxWidth: fullWidth ? .infinity : nil)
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

// MARK: - 行内点击可编辑文本（非编辑态只渲染 Text，编辑时按需挂载 TextField）

struct EditableGlassTextField: View {
    let placeholder: String
    @Binding var text: String
    var font: Font = .system(size: 13.5, weight: .medium)
    var color: Color = UI.text
    var prefix: String? = nil
    var width: CGFloat? = nil
    var verticalPadding: CGFloat = 4
    var alignment: Alignment = .leading
    var allowEmpty: Bool = false
    var sanitize: ((String) -> String)? = nil

    @State private var isEditing = false
    @State private var isHovering = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    private func beginEditing() {
        NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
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
            if raw != text || allowEmpty && raw.isEmpty {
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
                HStack(spacing: 1) {
                    if let prefix {
                        Text(prefix)
                            .font(font)
                            .foregroundStyle(UI.tertiary)
                    }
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
                }
                .padding(.horizontal, 7)
                .padding(.vertical, verticalPadding)
                .frame(width: width, alignment: alignment)
            } else {
                Button(action: beginEditing) {
                    Group {
                        if alignment == .center {
                            HStack(spacing: prefix != nil ? 1 : 0) {
                                if let prefix {
                                    Text(prefix)
                                        .font(font)
                                        .foregroundStyle(UI.tertiary)
                                }
                                Text(text.isEmpty ? placeholder : text)
                                    .font(font)
                                    .foregroundStyle(text.isEmpty ? UI.tertiary : color)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.horizontal, 14)
                            .overlay(alignment: .trailing) {
                                if width == nil && isHovering {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(UI.tertiary)
                                        .transition(.opacity)
                                }
                            }
                        } else {
                            HStack(spacing: prefix != nil ? 1 : 5) {
                                if let prefix {
                                    Text(prefix)
                                        .font(font)
                                        .foregroundStyle(UI.tertiary)
                                }
                                Text(text.isEmpty ? placeholder : text)
                                    .font(font)
                                    .foregroundStyle(text.isEmpty ? UI.tertiary : color)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                if width == nil && isHovering {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(UI.tertiary)
                                        .transition(.opacity)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, verticalPadding)
                    .frame(width: width, alignment: alignment)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(text.isEmpty ? placeholder : "\(placeholder): \(prefix ?? "")\(text)")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isEditing ? UI.glassInputFill : (isHovering ? UI.glassInputFill.opacity(0.55) : Color.clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    isEditing ? UI.accent.opacity(0.68) : (isHovering ? UI.glassStrokeBottom : Color.clear),
                    lineWidth: isEditing ? 1.2 : 0.8
                )
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
        .onDisappear {
            // 行被删除或页面重置触发 onDisappear 时仅清理本地编辑态，避免写入已失效的 ForEach 绑定
            isEditing = false
            isHovering = false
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
    var lang: AppLanguage = .system

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(UI.secondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(UI.text)
                .onExitCommand {
                    if !text.isEmpty {
                        text = ""
                    }
                }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(UI.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.t("清除", "Clear", lang: lang))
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

// MARK: - 液态玻璃可拖动分段标签

private struct LiquidGlassThumbSurface: View {
    @Environment(\.colorScheme) private var colorScheme
    var isDragging: Bool

    var body: some View {
        let shape = Capsule(style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [
                        UI.accent.opacity(isDragging ? 0.94 : 0.98),
                        UI.accentCyan.opacity(isDragging ? 0.86 : 0.92),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            shape.fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(colorScheme == .dark ? (isDragging ? 0.30 : 0.22) : (isDragging ? 0.42 : 0.34)),
                        Color.white.opacity(0.02),
                    ],
                    startPoint: .top,
                    endPoint: .center
                )
            )
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(isDragging ? 0.72 : 0.46),
                        Color.white.opacity(0.14),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: isDragging ? 1.1 : 0.85
            )
        }
        .shadow(
            color: UI.accent.opacity(isDragging ? 0.36 : 0.22),
            radius: isDragging ? 7 : 2.5,
            x: 0,
            y: isDragging ? 2.5 : 1.5
        )
    }
}

struct LiquidGlassSegmentedControl<Option: Identifiable & Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    var height: CGFloat = 32

    @Environment(\.colorScheme) private var colorScheme
    @State private var isDragging = false
    @State private var dragThumbX: CGFloat?
    @State private var previewIndex: Int?

    private var selectedIndex: Int {
        options.firstIndex(of: selection) ?? 0
    }

    private var activeIndex: Int {
        previewIndex ?? selectedIndex
    }

    var body: some View {
        let trackShape = Capsule(style: .continuous)
        GeometryReader { geo in
            let inset: CGFloat = 3
            let count = max(options.count, 1)
            let innerWidth = max(1, geo.size.width - inset * 2)
            let segmentWidth = innerWidth / CGFloat(count)
            let maxOffset = max(0, innerWidth - segmentWidth)
            let restX = CGFloat(selectedIndex) * segmentWidth
            let currentX = isDragging ? (dragThumbX ?? restX) : restX

            ZStack(alignment: .leading) {
                // 凹槽玻璃底轨
                trackShape
                    .fill(UI.glassInputFill)
                    .overlay(
                        trackShape.strokeBorder(
                            LinearGradient(
                                colors: [UI.glassStrokeBottom, UI.glassStrokeTop.opacity(colorScheme == .dark ? 0.25 : 0.8)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.85
                        )
                    )

                // 浮动液态玻璃滑块
                LiquidGlassThumbSurface(isDragging: isDragging)
                    .frame(width: segmentWidth, height: max(1, geo.size.height - inset * 2))
                    .scaleEffect(x: isDragging ? 1.03 : 1.0, y: isDragging ? 1.08 : 1.0)
                    .offset(x: inset + min(max(currentX, 0), maxOffset))
                    .animation(
                        isDragging
                            ? .interactiveSpring(response: 0.18, dampingFraction: 0.84)
                            : .spring(response: 0.32, dampingFraction: 0.78),
                        value: currentX
                    )
                    .animation(.spring(response: 0.24, dampingFraction: 0.76), value: isDragging)

                // 文案标签层
                HStack(spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.element.id) { idx, option in
                        let isActive = idx == activeIndex
                        Text(title(option))
                            .font(.system(size: 12, weight: isActive ? .semibold : .medium))
                            .foregroundStyle(isActive ? Color.white : UI.text.opacity(0.84))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .padding(.horizontal, 6)
                            .frame(width: segmentWidth, height: geo.size.height)
                            .contentShape(Rectangle())
                            .animation(.easeOut(duration: 0.15), value: isActive)
                    }
                }
                .padding(.horizontal, inset)
                .allowsHitTesting(false)
            }
            .contentShape(Capsule(style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        let localX = value.location.x - inset
                        let clampedIndex = min(max(Int(floor(localX / segmentWidth)), 0), count - 1)
                        if abs(value.translation.width) > 4 || isDragging {
                            isDragging = true
                            let rawX = localX - segmentWidth / 2
                            dragThumbX = min(max(rawX, 0), maxOffset)
                            previewIndex = clampedIndex
                        } else {
                            previewIndex = clampedIndex
                        }
                    }
                    .onEnded { value in
                        let localX = value.location.x - inset
                        let targetIdx: Int
                        if isDragging, let previewIndex {
                            targetIdx = previewIndex
                        } else {
                            targetIdx = min(max(Int(floor(localX / segmentWidth)), 0), count - 1)
                        }
                        let nextOption = options[targetIdx]
                        NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                            isDragging = false
                            dragThumbX = nil
                            previewIndex = nil
                        }
                        if nextOption != selection {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                selection = nextOption
                            }
                        }
                    }
            )
        }
        .frame(height: height)
        .focusable()
        .onKeyPress(.leftArrow) {
            guard options.count > 1 else { return .ignored }
            NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
            let prevIdx = max(0, selectedIndex - 1)
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                selection = options[prevIdx]
            }
            return .handled
        }
        .onKeyPress(.rightArrow) {
            guard options.count > 1 else { return .ignored }
            NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
            let nextIdx = min(options.count - 1, selectedIndex + 1)
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                selection = options[nextIdx]
            }
            return .handled
        }
        .accessibilityRepresentation {
            Picker("", selection: $selection) {
                ForEach(options) { option in
                    Text(title(option)).tag(option)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}

private struct FilterTabFrameKey<Option: Hashable>: PreferenceKey {
    static var defaultValue: [Option: CGRect] { [:] }
    static func reduce(value: inout [Option: CGRect], nextValue: () -> [Option: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}

struct LiquidGlassFilterTabBar<Option: Identifiable & Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    let symbol: (Option) -> String
    let count: (Option) -> Int

    @Environment(\.colorScheme) private var colorScheme
    @State private var itemFrames: [Option: CGRect] = [:]
    @State private var isDragging = false
    @State private var dragCenterX: CGFloat?
    @State private var previewOption: Option?

    private let spaceName = "RightyFilterTabBarSpace"

    private var activeOption: Option {
        previewOption ?? selection
    }

    private func nearestOption(at x: CGFloat) -> Option {
        let measured = options.compactMap { opt in itemFrames[opt].map { (opt, $0) } }
        guard let first = measured.first else { return selection }
        return measured.min(by: { abs($0.1.midX - x) < abs($1.1.midX - x) })?.0 ?? first.0
    }

    private func interpolatedFrame(for centerX: CGFloat) -> CGRect? {
        let ordered = options.compactMap { opt in itemFrames[opt].map { ($0.midX, $0) } }.sorted { $0.0 < $1.0 }
        guard let first = ordered.first, let last = ordered.last else { return nil }
        if centerX <= first.0 { return first.1 }
        if centerX >= last.0 { return last.1 }
        for i in 0..<(ordered.count - 1) {
            let (x0, r0) = ordered[i]
            let (x1, r1) = ordered[i + 1]
            if centerX >= x0 && centerX <= x1 {
                let ratio = (x1 - x0) > 0.01 ? (centerX - x0) / (x1 - x0) : 0
                let w = r0.width + (r1.width - r0.width) * ratio
                let h = r0.height + (r1.height - r0.height) * ratio
                let midY = r0.midY + (r1.midY - r0.midY) * ratio
                return CGRect(x: centerX - w / 2, y: midY - h / 2, width: w, height: h)
            }
        }
        return itemFrames[selection]
    }

    var body: some View {
        let trackShape = Capsule(style: .continuous)
        let activeFrame: CGRect? = {
            if isDragging, let cx = dragCenterX {
                return interpolatedFrame(for: cx)
            }
            return itemFrames[activeOption]
        }()

        ZStack(alignment: .leading) {
            if let frame = activeFrame, frame.width > 1 {
                LiquidGlassThumbSurface(isDragging: isDragging)
                    .frame(width: frame.width, height: frame.height)
                    .scaleEffect(x: isDragging ? 1.04 : 1.0, y: isDragging ? 1.08 : 1.0)
                    .position(x: frame.midX, y: frame.midY)
                    .animation(
                        isDragging
                            ? .interactiveSpring(response: 0.16, dampingFraction: 0.84)
                            : .spring(response: 0.34, dampingFraction: 0.78),
                        value: frame
                    )
                    .animation(.spring(response: 0.24, dampingFraction: 0.76), value: isDragging)
            }

            HStack(spacing: 2) {
                ForEach(options) { option in
                    let isSelected = option == activeOption
                    HStack(spacing: 4) {
                        Image(systemName: symbol(option))
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(title(option))
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                        Text("\(count(option))")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(isSelected ? Color.white.opacity(0.92) : UI.tertiary)
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(isSelected ? Color.white : UI.text.opacity(0.86))
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: FilterTabFrameKey<Option>.self,
                                value: [option: proxy.frame(in: .named(spaceName))]
                            )
                        }
                    )
                    .animation(.easeOut(duration: 0.15), value: isSelected)
                }
            }
            .padding(3)
            .allowsHitTesting(false)
        }
        .fixedSize(horizontal: true, vertical: true)
        .coordinateSpace(name: spaceName)
        .background(
            trackShape
                .fill(UI.glassInputFill)
                .overlay(
                    trackShape.strokeBorder(
                        LinearGradient(
                            colors: [UI.glassStrokeBottom, UI.glassStrokeTop.opacity(colorScheme == .dark ? 0.25 : 0.8)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.85
                    )
                )
        )
        .contentShape(Capsule(style: .continuous))
        .onPreferenceChange(FilterTabFrameKey<Option>.self) { frames in
            itemFrames = frames
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(spaceName))
                .onChanged { value in
                    let nearest = nearestOption(at: value.location.x)
                    if abs(value.translation.width) > 4 || isDragging {
                        isDragging = true
                        let ordered = itemFrames.values.sorted { $0.midX < $1.midX }
                        if let first = ordered.first, let last = ordered.last {
                            dragCenterX = min(max(value.location.x, first.midX), last.midX)
                        } else {
                            dragCenterX = value.location.x
                        }
                        previewOption = nearest
                    } else {
                        previewOption = nearest
                    }
                }
                .onEnded { value in
                    let target = previewOption ?? nearestOption(at: value.location.x)
                    NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                        isDragging = false
                        dragCenterX = nil
                        previewOption = nil
                        if target != selection {
                            selection = target
                        }
                    }
                }
        )
        .focusable()
        .onKeyPress(.leftArrow) {
            guard let idx = options.firstIndex(of: selection), idx > 0 else { return .ignored }
            NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                selection = options[idx - 1]
            }
            return .handled
        }
        .onKeyPress(.rightArrow) {
            guard let idx = options.firstIndex(of: selection), idx + 1 < options.count else { return .ignored }
            NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                selection = options[idx + 1]
            }
            return .handled
        }
        .accessibilityRepresentation {
            Picker("", selection: $selection) {
                ForEach(options) { option in
                    Text("\(title(option)) (\(count(option)))").tag(option)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}

// MARK: - 轻量纯 SwiftUI 液态玻璃开关（替代列表内 AppKit NSSwitch，避免滚动卡顿）

struct GlassMiniToggle: View {
    @Binding var isOn: Bool
    var accessibilityLabel: String = ""
    var lang: AppLanguage = .system
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let trackW: CGFloat = 30
        let trackH: CGFloat = 17
        let knobSize: CGFloat = 13

        Button {
            NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
            withAnimation(.spring(response: 0.22, dampingFraction: 0.80)) {
                isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(
                        isOn
                            ? LinearGradient(
                                colors: [UI.accent, UI.accentCyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            : LinearGradient(
                                colors: colorScheme == .dark
                                    ? [Color.white.opacity(0.18), Color.white.opacity(0.12)]
                                    : [Color.black.opacity(0.16), Color.black.opacity(0.12)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(
                                isOn ? Color.white.opacity(0.28) : UI.glassStrokeBottom.opacity(0.65),
                                lineWidth: 0.7
                            )
                    )

                Circle()
                    .fill(Color.white)
                    .frame(width: knobSize, height: knobSize)
                    .padding(.horizontal, 2)
                    .shadow(color: Color.black.opacity(0.22), radius: 1.5, x: 0, y: 0.8)
            }
            .frame(width: trackW, height: trackH)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel.isEmpty ? L10n.t("开关", "Toggle", lang: lang) : accessibilityLabel)
        .accessibilityValue(isOn ? L10n.t("已启用", "On", lang: lang) : L10n.t("已停用", "Off", lang: lang))
    }
}

// MARK: - 通用交互小组件

enum MasterCheckState {
    case off
    case mixed
    case on

    var symbolName: String {
        switch self {
        case .off, .mixed: return "checkmark.circle"
        case .on: return "xmark.circle"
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
    var canReorderPair: ((Item, Item) -> Bool)? = nil

    func validateDrop(info: DropInfo) -> Bool {
        guard isEnabled, let draggedID else { return false }
        guard let canReorderPair,
              let sourceItem = items.first(where: { $0.id == draggedID }) else {
            return true
        }
        return canReorderPair(sourceItem, targetItem)
    }

    func dropEntered(info: DropInfo) {
        guard isEnabled,
              let draggedID,
              draggedID != targetItem.id,
              let from = items.firstIndex(where: { $0.id == draggedID }),
              let to = items.firstIndex(where: { $0.id == targetItem.id }) else {
            return
        }
        if let canReorderPair, !canReorderPair(items[from], items[to]) {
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
        draggedID: Binding<Item.ID?>,
        canReorderPair: ((Item, Item) -> Bool)? = nil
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
                        isEnabled: true,
                        canReorderPair: canReorderPair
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
