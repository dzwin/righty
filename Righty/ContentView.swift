import SwiftUI
import AppKit

// 主窗口根视图（支持 Cmd+1..7 切换左侧分类）

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var section: SidebarSection

    init(initialSection: SidebarSection = .general) {
        _section = State(initialValue: initialSection)
    }

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(section: $section)

            Rectangle()
                .fill(UI.hairline)
                .frame(width: 1)
                .ignoresSafeArea()

            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(LiquidGlassCanvasBackground())
                .background(OverlayScrollbarsConfigurator(trigger: section))
        }
        .frame(minWidth: 980, minHeight: 640)
        .ignoresSafeArea(.container, edges: .top)
        .onAppear {
            if let target = model.requestedSection {
                section = target
                model.requestedSection = nil
            }
        }
        .onChange(of: model.requestedSection) { _, target in
            guard let target else { return }
            NotificationCenter.default.post(name: .rightyCommitInlineEdits, object: nil)
            section = target
            model.requestedSection = nil
        }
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
        case .sendTo: SendToPage(onOpenCommonDirs: { section = .commonDirs })
        case .commonDirs: CommonDirsPage()
        case .fileIcons: FileIconsPage()
        case .toolbox: ToolboxPage()
        case .guide: GuidePage()
        }
    }
}
