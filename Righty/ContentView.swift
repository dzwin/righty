import SwiftUI
import AppKit

// MARK: - 根视图

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @State private var section: SidebarSection = .newFiles

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(section: $section)
            ZStack {
                UI.contentBG.ignoresSafeArea()
                detail
            }
        }
        .frame(minWidth: 1060, minHeight: 660)
        .ignoresSafeArea(.container, edges: .top)
    }

    @ViewBuilder private var detail: some View {
        switch section {
        case .newFiles: NewFilesPage()
        case .commonDirs: CommonDirsPage()
        case .toolbox: ToolboxPage()
        case .guide: GuidePage()
        }
    }
}
