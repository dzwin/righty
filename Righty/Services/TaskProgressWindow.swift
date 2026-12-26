import AppKit
import SwiftUI

// 常驻可拖拽的液态玻璃任务进度浮窗（不抢焦点、0% 待机开销、支持随时取消与清理临时文件）
final class TaskProgressPanelState: ObservableObject {
    @Published var tasks: [BackgroundTaskItem] = []
    @Published var language: AppLanguage = .system
    @Published var now: Date = Date()
    var onCancel: ((UUID) -> Void)?
    var onCancelAll: (() -> Void)?
}

final class TaskProgressWindowPresenter {
    static let shared = TaskProgressWindowPresenter()

    private let state = TaskProgressPanelState()
    private var panel: NSPanel?
    private var hostingView: NSHostingView<TaskProgressCardView>?
    private var showWorkItem: DispatchWorkItem?
    private var tickTimer: Timer?
    private var onRefreshStagingSizes: (() -> Void)?
    private var currentAppearance: AppAppearance = .system
    private var hasUserPlacedPanel = false
    private let cardWidth: CGFloat = 348

    private init() {}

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
            self.state.tasks = tasks
            self.state.onCancel = onCancel
            self.state.onCancelAll = onCancelAll
            self.onRefreshStagingSizes = onRefreshStagingSizes
            self.panel?.appearance = RightyAppDelegate.nsAppearance(for: appearance)

            if tasks.isEmpty {
                self.showWorkItem?.cancel()
                self.showWorkItem = nil
                self.stopTickTimer()
                self.fadeOutPanel()
                return
            }

            self.startTickTimerIfNeeded()

            if let existing = self.panel, existing.isVisible {
                self.resizePanelKeepingAnchor(existing)
                return
            }

            // 短延迟防闪：瞬时完成的小文件任务不弹出浮窗
            guard self.showWorkItem == nil else { return }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.showWorkItem = nil
                guard !self.state.tasks.isEmpty else { return }
                self.presentPanel()
            }
            self.showWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        }
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel {
            return existing
        }
        let hosting = NSHostingView(rootView: TaskProgressCardView(state: state))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: cardWidth, height: 112),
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
        panel.contentView = hosting
        panel.appearance = RightyAppDelegate.nsAppearance(for: currentAppearance)
        self.panel = panel
        self.hostingView = hosting
        return panel
    }

    private func desiredSize() -> NSSize {
        hostingView?.layoutSubtreeIfNeeded()
        let fitted = hostingView?.fittingSize ?? NSSize(width: cardWidth, height: 112)
        return NSSize(width: cardWidth, height: max(92, min(fitted.height, 420)))
    }

    private func presentPanel() {
        let panel = ensurePanel()
        panel.appearance = RightyAppDelegate.nsAppearance(for: currentAppearance)
        let size = desiredSize()
        panel.setContentSize(size)

        if !hasUserPlacedPanel {
            let mouseLocation = NSEvent.mouseLocation
            let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main
            if let visible = screen?.visibleFrame {
                let origin = NSPoint(x: visible.maxX - size.width - 22, y: visible.minY + 22)
                panel.setFrameOrigin(origin)
            }
            hasUserPlacedPanel = true
        }

        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
    }

    private func resizePanelKeepingAnchor(_ panel: NSPanel) {
        let size = desiredSize()
        var frame = panel.frame
        let heightDelta = size.height - frame.height
        guard abs(heightDelta) > 0.5 || abs(size.width - frame.width) > 0.5 else { return }
        // 保持底部边缘稳定，仅向上伸展高度，避免遮挡或跳动
        frame.size = size
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
        }
    }

    private func fadeOutPanel() {
        guard let active = panel, active.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            active.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            guard let self, self.state.tasks.isEmpty else { return }
            active.orderOut(nil)
            self.hasUserPlacedPanel = false
        })
    }

    private func startTickTimerIfNeeded() {
        guard tickTimer == nil else { return }
        state.now = Date()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.state.tasks.isEmpty {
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
                }
            }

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
        .padding(14)
        .frame(width: 348)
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
        let secs = max(0, Int(now.timeIntervalSince(task.startedAt)))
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
                .help(L10n.t("取消并清理临时文件", "Cancel and remove temp files", lang: lang))
                .onHover { hovering in
                    isHoveringCancel = hovering
                }
            }

            if let pct = task.progressPercent, !task.isCancelling {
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
