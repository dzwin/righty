import SwiftUI
import AppKit

// 主窗口根视图（支持 Cmd+1..7 切换左侧分类）

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var section: SidebarSection = .general

    var body: some View {
        ZStack {
            LiquidGlassCanvasBackground()

            HStack(spacing: 0) {
                SidebarView(section: $section)

                Rectangle()
                    .fill(UI.hairline)
                    .frame(width: 1)
                    .ignoresSafeArea()

                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(OverlayScrollbarsConfigurator(trigger: section))
            }
        }
        .frame(minWidth: 980, minHeight: 640)
        .environment(\.glassFrostiness, model.config.glassOpacity)
        .environment(\.glassBackdropBlur, model.config.glassBackdropBlur)
        .ignoresSafeArea(.container, edges: .top)
        .background {
            // Cmd+1..7 切换侧边栏分类
            HStack {
                ForEach(Array(SidebarSection.allCases.enumerated()), id: \.element.id) { idx, item in
                    Button("") {
                        NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
                        section = item
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(idx + 1)")), modifiers: .command)
                }
            }
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var detail: some View {
        switch section {
        case .general: GeneralPage()
        case .newFiles: NewFilesPage()
        case .sendTo: SendToPage()
        case .commonDirs: CommonDirsPage()
        case .fileIcons: FileIconsPage()
        case .toolbox: ToolboxPage()
        case .guide: GuidePage()
        }
    }
}
