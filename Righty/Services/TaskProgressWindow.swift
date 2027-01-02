import AppKit
import SwiftUI

// 常驻可拖拽的液态玻璃任务进度浮窗（不抢焦点、0% 待机开销、支持随时取消与清理临时文件）
final class TaskProgressPanelState: ObservableObject {
    @Published var tasks: [BackgroundTaskItem] = []
    @Published var language: AppLanguage = .system
    @Published var now: Date = Date()
    @Published var presentationToken: Int = 0
    var onCancel: ((UUID) -> Void)?
    var onCancelAll: (() -> Void)?
    var onMeasuredHeight: ((CGFloat) -> Void)?
    var onDragStateChanged: ((Bool) -> Void)?
}

private final class FloatingProgressPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct PanelDragBackground: NSViewRepresentable {
    var onDragStateChanged: ((Bool) -> Void)?

    final class DragView: NSView {
        var onDragStateChanged: ((Bool) -> Void)?
        override var mouseDownCanMoveWindow: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            onDragStateChanged?(true)
            window?.performDrag(with: event)
            onDragStateChanged?(false)
        }
    }
    func makeNSView(context: Context) -> DragView {
        let view = DragView()
        view.onDragStateChanged = onDragStateChanged
        return view
    }
    func updateNSView(_ nsView: DragView, context: Context) {
        nsView.onDragStateChanged = onDragStateChanged
    }
}

final class TaskProgressWindowPresenter: NSObject, NSWindowDelegate {
    static let shared = TaskProgressWindowPresenter()

    private let state = TaskProgressPanelState()
    private var panel: FloatingProgressPanel?
    private var hostingView: NSHostingView<TaskProgressCardView>?
    private var showWorkItem: DispatchWorkItem?
    private var tickTimer: Timer?
    private var onRefreshStagingSizes: (() -> Void)?
    private var currentAppearance: AppAppearance = .system
    private var hasUserPlacedPanel = false
    private var hasActiveTasks = false
    private var isFadingOut = false
    private var isDraggingPanel = false
    private var isProgrammaticMove = false
    private var pendingResizeAfterDrag = false
    private var lastTaskCount = 0
    private var measuredCardHeight: CGFloat = 0
    private let cardWidth: CGFloat = 348
    private let edgeMargin: CGFloat = 16
    private let savedOriginXKey = "taskProgressPanelOriginX"
    private let savedOriginYKey = "taskProgressPanelOriginY"

    private func loadSavedOrigin() -> NSPoint? {
        let defaults = UserDefaults.standard
        guard let x = defaults.object(forKey: savedOriginXKey) as? Double,
              let y = defaults.object(forKey: savedOriginYKey) as? Double else {
            return nil
        }
        return NSPoint(x: x, y: y)
    }

    private func saveUserOrigin(_ origin: NSPoint) {
        let defaults = UserDefaults.standard
        defaults.set(Double(origin.x), forKey: savedOriginXKey)
        defaults.set(Double(origin.y), forKey: savedOriginYKey)
    }

    private override init() {
        super.init()
    }

    func applyAppearance(_ mode: AppAppearance) {
        currentAppearance = mode
        panel?.appearance = RightyAppDelegate.nsAppearance(for: mode)
    }

    func applyLanguage(_ lang: AppLanguage) {
        state.language = lang
    }

    func update(
        tasks: [BackgroundTaskItem],
        appearance: AppAppearance,
        language: AppLanguage,
        onCancel: @escaping (UUID) -> Void,
        onCancelAll: @escaping () -> Void,
        onRefreshStagingSizes: @escaping () -> Void
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.currentAppearance = appearance
            self.state.language = language
            self.state.onCancel = onCancel
            self.state.onCancelAll = onCancelAll
            self.onRefreshStagingSizes = onRefreshStagingSizes
            self.panel?.appearance = RightyAppDelegate.nsAppearance(for: appearance)

            if tasks.isEmpty {
                self.hasActiveTasks = false
                self.lastTaskCount = 0
                self.showWorkItem?.cancel()
                self.showWorkItem = nil
                self.stopTickTimer()
                self.fadeOutPanel()
                return
            }

            let countChanged = tasks.count != self.lastTaskCount
            let wasFadingOut = self.isFadingOut
            self.hasActiveTasks = true
            self.lastTaskCount = tasks.count
            self.state.tasks = tasks
            self.startTickTimerIfNeeded()

            if let existing = self.panel, existing.isVisible {
                if wasFadingOut || existing.alphaValue < 0.99 {
                    self.isFadingOut = false
                    self.state.presentationToken &+= 1
                    existing.orderFrontRegardless()
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.12
                        ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                        existing.animator().alphaValue = 1
                    }
                }
                if countChanged || wasFadingOut {
                    DispatchQueue.main.async { [weak self] in
                        guard let self, let active = self.panel, active.isVisible else { return }
                        OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: active.contentView)
                        self.resizePanelKeepingAnchor(active)
                    }
                }
                return
            }

            // 短延迟防闪：瞬时完成的小文件任务不弹出浮窗
            guard self.showWorkItem == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.showWorkItem = nil
                guard self.hasActiveTasks, !self.state.tasks.isEmpty else { return }
                self.state.presentationToken &+= 1
                self.presentPanel()
            }
            self.showWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        }
    }

    private func ensurePanel() -> FloatingProgressPanel {
        if let existing = panel {
            return existing
        }
        let hosting = NSHostingView(rootView: TaskProgressCardView(state: state))
        // 关闭自动同步窗口尺寸，避免任务增加时窗口向下撑出屏幕；高度由 GeometryReader 精确回传
        hosting.sizingOptions = []
        hosting.translatesAutoresizingMaskIntoConstraints = true
        hosting.autoresizingMask = [.width, .height]
        let initialHeight = estimatedCardHeight(for: state.tasks.count)
        hosting.frame = NSRect(x: 0, y: 0, width: cardWidth, height: initialHeight)

        state.onMeasuredHeight = { [weak self] height in
            guard let self, height > 0 else { return }
            let rounded = ceil(height)
            guard abs(self.measuredCardHeight - rounded) > 0.5 else { return }
            self.measuredCardHeight = rounded
            DispatchQueue.main.async { [weak self] in
                guard let self, let active = self.panel, active.isVisible else { return }
                self.resizePanelKeepingAnchor(active)
            }
        }
        state.onDragStateChanged = { [weak self] dragging in
            guard let self else { return }
            self.isDraggingPanel = dragging
            if !dragging {
                if let active = self.panel, active.isVisible {
                    self.hasUserPlacedPanel = true
                    self.saveUserOrigin(active.frame.origin)
                    if self.pendingResizeAfterDrag {
                        self.pendingResizeAfterDrag = false
                        self.resizePanelKeepingAnchor(active)
                    }
                } else {
                    self.pendingResizeAfterDrag = false
                }
            }
        }

        let panel = FloatingProgressPanel(
            contentRect: NSRect(x: 0, y: 0, width: cardWidth, height: initialHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.delegate = self
        panel.contentView = hosting
        panel.appearance = RightyAppDelegate.nsAppearance(for: currentAppearance)
        self.panel = panel
        self.hostingView = hosting
        return panel
    }

    private func estimatedCardHeight(for count: Int) -> CGFloat {
        if count > 4 {
            return 56 + 288
        }
        let visibleRows = max(1, count)
        return min(CGFloat(56 + visibleRows * 74), 420)
    }

    private func desiredSize() -> NSSize {
        let height = measuredCardHeight > 0 ? measuredCardHeight : estimatedCardHeight(for: state.tasks.count)
        return NSSize(width: cardWidth, height: max(92, min(height, 420)))
    }

    private func clampedFrame(size: NSSize, current: NSRect, screen: NSScreen?) -> NSRect {
        // 锚定底边 origin.y，任务增多时向上伸展并严格钳制在可见屏幕范围内
        var frame = NSRect(x: current.origin.x, y: current.origin.y, width: size.width, height: size.height)
        if let visible = screen?.visibleFrame {
            let minX = visible.minX + edgeMargin
            let maxX = max(minX, visible.maxX - frame.width - edgeMargin)
            let minY = visible.minY + edgeMargin
            let maxY = max(minY, visible.maxY - frame.height - edgeMargin)
            frame.origin.x = min(max(frame.origin.x, minX), maxX)
            frame.origin.y = min(max(frame.origin.y, minY), maxY)
        }
        return frame
    }

    private func activeScreen(for panel: NSPanel?) -> NSScreen? {
        if let panelScreen = panel?.screen {
            return panelScreen
        }
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main
    }

    private func presentPanel() {
        let panel = ensurePanel()
        panel.appearance = RightyAppDelegate.nsAppearance(for: currentAppearance)
        OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: panel.contentView)
        let size = desiredSize()

        isProgrammaticMove = true
        if !hasUserPlacedPanel {
            if let savedOrigin = loadSavedOrigin() {
                let savedScreen = NSScreen.screens.first(where: { $0.frame.contains(savedOrigin) }) ?? activeScreen(for: nil)
                let initial = NSRect(origin: savedOrigin, size: size)
                panel.setFrame(clampedFrame(size: size, current: initial, screen: savedScreen), display: true)
                hasUserPlacedPanel = true
            } else {
                let screen = activeScreen(for: nil)
                if let visible = screen?.visibleFrame {
                    let initial = NSRect(
                        x: visible.maxX - size.width - 22,
                        y: visible.minY + 22,
                        width: size.width,
                        height: size.height
                    )
                    panel.setFrame(clampedFrame(size: size, current: initial, screen: screen), display: true)
                }
            }
        } else {
            let screen = activeScreen(for: panel)
            panel.setFrame(clampedFrame(size: size, current: panel.frame, screen: screen), display: true)
        }
        isProgrammaticMove = false

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, let active = self.panel, active.isVisible else { return }
            OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: active.contentView)
            self.resizePanelKeepingAnchor(active)
        }
    }

    private func resizePanelKeepingAnchor(_ panel: FloatingProgressPanel) {
        if isDraggingPanel {
            pendingResizeAfterDrag = true
            return
        }
        let size = desiredSize()
        let target = clampedFrame(size: size, current: panel.frame, screen: activeScreen(for: panel))
        let current = panel.frame
        guard abs(target.height - current.height) > 0.5
            || abs(target.width - current.width) > 0.5
            || abs(target.origin.x - current.origin.x) > 0.5
            || abs(target.origin.y - current.origin.y) > 0.5 else { return }
        isProgrammaticMove = true
        panel.setFrame(target, display: true)
        isProgrammaticMove = false
        hostingView?.frame = NSRect(origin: .zero, size: target.size)
        panel.invalidateShadow()
    }

    func windowDidMove(_ notification: Notification) {
        if let moved = notification.object as? NSWindow, moved === panel, moved.isVisible, !isProgrammaticMove {
            hasUserPlacedPanel = true
            saveUserOrigin(moved.frame.origin)
        }
    }

    private func fadeOutPanel() {
        guard let active = panel, active.isVisible else {
            state.tasks = []
            isFadingOut = false
            measuredCardHeight = 0
            return
        }
        isFadingOut = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            active.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, !self.hasActiveTasks else { return }
            self.isFadingOut = false
            active.orderOut(nil)
            self.state.tasks = []
            self.measuredCardHeight = 0
        })
    }

    private func startTickTimerIfNeeded() {
        guard tickTimer == nil else { return }
        state.now = Date()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            if !self.hasActiveTasks || self.state.tasks.isEmpty {
                self.stopTickTimer()
                return
            }
            self.state.now = Date()
            self.onRefreshStagingSizes?()
        }
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func stopTickTimer() {
        tickTimer?.invalidate()
        tickTimer = nil
    }
}

private struct TaskProgressCardView: View {
    @ObservedObject var state: TaskProgressPanelState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let lang = state.language
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: state.tasks.count == 1 ? state.tasks[0].systemImage : "gearshape.2.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(UI.accent)
                Text(L10n.t("后台任务", "Background Tasks", lang: lang))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(UI.text)

                if state.tasks.count > 1 {
                    Text("\(state.tasks.count)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(UI.accent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(UI.accent.opacity(0.14)))
                }

                Spacer()

                if state.tasks.count >= 2 {
                    let allCancelling = state.tasks.allSatisfy(\.isCancelling)
                    Button {
                        state.onCancelAll?()
                    } label: {
                        Text(L10n.t("全部取消", "Cancel All", lang: lang))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(UI.red)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(UI.red.opacity(colorScheme == .dark ? 0.16 : 0.10)))
                    }
                    .buttonStyle(.plain)
                    .disabled(allCancelling)
                    .opacity(allCancelling ? 0.45 : 1)
                }
            }
            .background(PanelDragBackground(onDragStateChanged: state.onDragStateChanged))

            if state.tasks.count > 4 {
                ScrollView(.vertical) {
                    VStack(spacing: 8) {
                        ForEach(state.tasks) { task in
                            TaskProgressRowView(
                                task: task,
                                now: state.now,
                                lang: lang,
                                onCancel: { state.onCancel?(task.id) }
                            )
                        }
                    }
                }
                .frame(height: 288)
                .background(OverlayScrollbarsConfigurator(trigger: state.tasks.count))
            } else {
                VStack(spacing: 8) {
                    ForEach(state.tasks) { task in
                        TaskProgressRowView(
                            task: task,
                            now: state.now,
                            lang: lang,
                            onCancel: { state.onCancel?(task.id) }
                        )
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 348)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            ZStack {
                LinearGradient(
                    colors: [UI.detailCanvasTop, UI.detailCanvasBottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                LinearGradient(
                    colors: [
                        Color.white.opacity(colorScheme == .dark ? 0.05 : 0.30),
                        Color.clear,
                        UI.accent.opacity(colorScheme == .dark ? 0.08 : 0.06),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                PanelDragBackground(onDragStateChanged: state.onDragStateChanged)
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { state.onMeasuredHeight?(proxy.size.height) }
                        .onChange(of: proxy.size.height) { _, newHeight in
                            state.onMeasuredHeight?(newHeight)
                        }
                        .onChange(of: state.presentationToken) { _, _ in
                            state.onMeasuredHeight?(proxy.size.height)
                        }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [UI.glassStrokeTop, UI.glassStrokeBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
    }
}

private struct TaskProgressRowView: View {
    let task: BackgroundTaskItem
    let now: Date
    let lang: AppLanguage
    let onCancel: () -> Void
    @State private var isHoveringCancel = false

    private var elapsedText: String {
        let anchor = task.startedAt ?? task.createdAt
        let secs = max(0, Int(now.timeIntervalSince(anchor)))
        return String(format: "%02d:%02d", secs / 60, secs % 60)
    }

    private var byteText: String? {
        guard task.writtenBytes > 0 else { return nil }
        return ByteCountFormatter.string(fromByteCount: task.writtenBytes, countStyle: .file)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.label)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(UI.text)
                        .lineLimit(1)
                    if !task.detail.isEmpty {
                        Text(task.detail)
                            .font(.system(size: 11))
                            .foregroundStyle(UI.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer(minLength: 6)

                HStack(spacing: 4) {
                    if task.isCancelling {
                        Text(L10n.t("正在清理…", "Cleaning up…", lang: lang))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(UI.orange)
                    } else if task.isQueued {
                        Text(L10n.t("排队中", "Queued", lang: lang))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(UI.secondary)
                    } else if let pct = task.progressPercent {
                        Text("\(pct)%")
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(UI.accent)
                        if let byteText {
                            Text("· \(byteText)")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(UI.tertiary)
                        }
                        Text("· \(elapsedText)")
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(UI.tertiary)
                    } else {
                        if let byteText {
                            Text(byteText)
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .foregroundStyle(UI.secondary)
                            Text("· \(elapsedText)")
                                .font(.system(size: 10.5).monospacedDigit())
                                .foregroundStyle(UI.tertiary)
                        } else {
                            Text(elapsedText)
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(UI.secondary)
                        }
                    }
                }

                Button(action: onCancel) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(isHoveringCancel ? UI.red : UI.tertiary)
                }
                .buttonStyle(.plain)
                .disabled(task.isCancelling)
                .help(
                    task.isQueued
                        ? L10n.t("取消排队任务", "Cancel queued task", lang: lang)
                        : L10n.t("取消并清理临时文件", "Cancel and remove temp files", lang: lang)
                )
                .onHover { hovering in
                    isHoveringCancel = hovering
                }
            }

            if task.isQueued {
                Capsule()
                    .fill(UI.glassInputFill)
                    .frame(height: 5)
            } else if let pct = task.progressPercent, !task.isCancelling {
                GeometryReader { geo in
                    let fraction = max(0.02, min(1.0, CGFloat(pct) / 100.0))
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(UI.glassInputFill)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [UI.accent, UI.accentCyan],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: geo.size.width * fraction)
                            .animation(.easeOut(duration: 0.18), value: pct)
                    }
                }
                .frame(height: 5)
            } else {
                IndeterminateProgressBar(isCancelling: task.isCancelling)
                    .frame(height: 5)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(UI.glassCardFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(UI.hairline, lineWidth: 0.8)
        )
    }
}

private struct IndeterminateProgressBar: View {
    let isCancelling: Bool
    @State private var slideRight = false

    var body: some View {
        GeometryReader { geo in
            let segWidth = max(48, geo.size.width * 0.34)
            let maxOffset = max(0, geo.size.width - segWidth)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(UI.glassInputFill)
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: isCancelling
                                ? [UI.orange.opacity(0.6), UI.orange]
                                : [UI.accent.opacity(0.75), UI.accentCyan],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: segWidth)
                    .offset(x: slideRight ? maxOffset : 0)
            }
            .clipped()
            .clipShape(Capsule())
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                slideRight = true
            }
        }
    }
}
