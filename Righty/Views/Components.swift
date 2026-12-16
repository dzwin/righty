import SwiftUI
import AppKit

// MARK: - 通用组件

struct CheckBox: View {
    @Binding var isOn: Bool
    var activeColor: Color = UI.link
    var idleColor: Color = UI.secondary

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Image(systemName: isOn ? "checkmark.square.fill" : "square")
                .font(.system(size: 15.5, weight: .regular))
                .foregroundStyle(isOn ? activeColor : idleColor.opacity(0.75))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct HeaderCell: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(UI.text.opacity(0.88))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(maxHeight: .infinity, alignment: .center)
            .overlay(alignment: .trailing) {
                Rectangle()
                    .fill(UI.border)
                    .frame(width: 1)
                    .padding(.vertical, 10)
            }
    }
}

struct StripeBackground: View {
    let rowHeight: CGFloat

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                ForEach(0..<max(1, Int(ceil(geometry.size.height / rowHeight))), id: \.self) { row in
                    (row % 2 == 0 ? Color.white : UI.rowAlt)
                        .frame(height: rowHeight)
                }
                Spacer(minLength: 0)
            }
        }
        .allowsHitTesting(false)
    }
}

struct BarButton: View {
    var title: String? = nil
    var systemImage: String? = nil
    var help: Bool = false
    var disabled: Bool = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .semibold))
                }
                if let title {
                    Text(title)
                        .font(.system(size: help ? 13 : 13, weight: help ? .semibold : .regular))
                }
            }
            .foregroundStyle(disabled ? UI.secondary.opacity(0.45) : UI.text.opacity(0.92))
            .frame(height: 29)
            .frame(minWidth: 29)
            .padding(.horizontal, (title == nil || help) ? 5 : 12)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(hovering && !disabled ? 1.0 : 0.96))
                    .shadow(color: .black.opacity(0.06), radius: 1.5, x: 0, y: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(UI.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovering = $0 }
    }
}

struct LinkButton: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text("\(title) >>")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(UI.link.opacity(hovering ? 0.72 : 1.0))
                .underline(hovering, color: UI.link)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// 无标题栏窗口里用来拖动的区域
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
    }

    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
