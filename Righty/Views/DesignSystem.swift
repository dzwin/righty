import SwiftUI
import AppKit

// MARK: - 设计常量

enum UI {
    static let sidebarTop = Color(red: 0.208, green: 0.216, blue: 0.235)
    static let sidebarBottom = Color(red: 0.165, green: 0.172, blue: 0.190)
    static let sidebarText = Color.white.opacity(0.92)
    static let sidebarSelected = Color.white.opacity(0.14)
    static let contentBG = Color(red: 0.929, green: 0.937, blue: 0.949)
    static let rowAlt = Color(red: 0.965, green: 0.969, blue: 0.976)
    static let border = Color(red: 0.847, green: 0.859, blue: 0.878)
    static let hairline = Color(red: 0.906, green: 0.914, blue: 0.925)
    static let text = Color(red: 0.13, green: 0.14, blue: 0.16)
    static let secondary = Color(red: 0.42, green: 0.44, blue: 0.48)
    static let tertiary = Color(red: 0.56, green: 0.58, blue: 0.62)
    static let link = Color(red: 0.055, green: 0.42, blue: 0.95)
    static let selectedRow = Color(red: 0.055, green: 0.42, blue: 0.95)
    static let green = Color(red: 0.12, green: 0.66, blue: 0.33)
    static let orange = Color(red: 0.92, green: 0.56, blue: 0.10)
    static let rowHeight: CGFloat = 50
    static let headerHeight: CGFloat = 42
}

enum SidebarSection: String, CaseIterable, Identifiable {
    case newFiles, commonDirs, toolbox, guide

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newFiles: return "新建文件"
        case .commonDirs: return "常用目录"
        case .toolbox: return "工具箱"
        case .guide: return "使用说明"
        }
    }
}

let rightyRepoURL = "https://github.com/dzwin/righty"
let rightyVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"

func openExternal(_ string: String) {
    if let url = URL(string: string) { NSWorkspace.shared.open(url) }
}

func uiImage(_ name: String) -> Image {
    if let image = NSImage(named: name) {
        return Image(nsImage: image)
    }
    return Image(systemName: "doc")
}
