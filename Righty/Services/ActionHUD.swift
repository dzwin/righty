import AppKit
import SwiftUI

// 非抢占式液态玻璃悬浮提示条（不窃取焦点、鼠标穿透、自动淡出）
final class ActionHUDPresenter {
    static let shared = ActionHUDPresenter()

    enum Style {
        case success
        case progress
        case warning
        case error

        var tint: Color {
            switch self {
            case .success: return UI.green
            case .progress: return UI.accent
            case .warning: return UI.orange
            case .error: return UI.red
            }
        }
    }

    private var panel: NSPanel?
    private var dismissWorkItem: DispatchWorkItem?
    private var generation = 0

    func show(
        message: String,
        systemImage: String,
        style: Style = .success,
        duration: TimeInterval = 1.6,
        appearance: AppAppearance = .system,
        glassOpacity: Double = RightyConfig.defaultGlassOpacity,
        enabled: Bool = true
    ) {
        guard enabled else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.generation &+= 1
            let currentGen = self.generation
            self.dismissWorkItem?.cancel()
            self.dismissWorkItem = nil

            let view = ActionHUDView(
                message: message,
                systemImage: systemImage,
                tint: style.tint,
                glassOpacity: RightyConfig.clampGlassOpacity(glassOpacity)
            )
            let hosting = NSHostingView(rootView: view)
            let fitting = hosting.fittingSize
            let size = NSSize(width: min(max(fitting.width, 160), 420), height: max(fitting.height, 42))

            let panel = self.ensurePanel()
            panel.appearance = RightyAppDelegate.nsAppearance(for: appearance)
            panel.contentView = hosting
            panel.setContentSize(size)

            let mouseLocation = NSEvent.mouseLocation
            let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) }) ?? NSScreen.main
            if let visible = screen?.visibleFrame {
                let x = visible.midX - size.width / 2
                let y = visible.minY + 86
                panel.setFrameOrigin(NSPoint(x: x, y: y))
            }

            if !panel.isVisible {
                panel.alphaValue = 0
                panel.orderFrontRegardless()
            }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            }

            let work = DispatchWorkItem { [weak self] in
                guard let self, self.generation == currentGen, let activePanel = self.panel else { return }
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.22
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                    activePanel.animator().alphaValue = 0
                }, completionHandler: {
                    if self.generation == currentGen {
                        activePanel.orderOut(nil)
                    }
                })
            }
            self.dismissWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        }
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel {
            return existing
        }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 42),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        self.panel = panel
        return panel
    }
}

private struct ActionHUDView: View {
    @Environment(\.colorScheme) private var colorScheme
    let message: String
    let systemImage: String
    let tint: Color
    let glassOpacity: Double

    var body: some View {
        let t = RightyConfig.clampGlassOpacity(glassOpacity)
        HStack(spacing: 9) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(UI.text)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            ZStack {
                VisualEffectSurface(material: .popover, blendingMode: .behindWindow)
                Capsule(style: .continuous).fill(
                    colorScheme == .dark
                        ? Color(red: 0.12, green: 0.13, blue: 0.17, opacity: 0.28 + t * 0.54)
                        : Color(white: 1.0, opacity: 0.34 + t * 0.56)
                )
            }
            .clipShape(Capsule(style: .continuous))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [UI.glassStrokeTop, UI.glassStrokeBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
        )
    }
}
