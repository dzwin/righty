import SwiftUI
import AppKit

// 颜色、侧边栏定义与通用卡片样式

enum UI {
    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    // 主色和语义色
    static let accent = dynamic(
        light: NSColor(srgbRed: 0.02, green: 0.42, blue: 0.92, alpha: 1),
        dark: NSColor(srgbRed: 0.06, green: 0.48, blue: 0.96, alpha: 1)
    )
    static let accentCyan = dynamic(
        light: NSColor(srgbRed: 0.00, green: 0.49, blue: 0.80, alpha: 1),
        dark: NSColor(srgbRed: 0.05, green: 0.54, blue: 0.86, alpha: 1)
    )
    static let link = dynamic(
        light: NSColor(srgbRed: 0.02, green: 0.42, blue: 0.92, alpha: 1),
        dark: NSColor(srgbRed: 0.34, green: 0.72, blue: 1.00, alpha: 1)
    )

    static let green = dynamic(
        light: NSColor(srgbRed: 0.08, green: 0.60, blue: 0.30, alpha: 1),
        dark: NSColor(srgbRed: 0.24, green: 0.84, blue: 0.48, alpha: 1)
    )
    static let orange = dynamic(
        light: NSColor(srgbRed: 0.84, green: 0.45, blue: 0.04, alpha: 1),
        dark: NSColor(srgbRed: 1.00, green: 0.68, blue: 0.24, alpha: 1)
    )
    static let red = dynamic(
        light: NSColor(srgbRed: 0.84, green: 0.16, blue: 0.18, alpha: 1),
        dark: NSColor(srgbRed: 1.00, green: 0.40, blue: 0.40, alpha: 1)
    )

    // 文本层级
    static let text = dynamic(
        light: NSColor(srgbRed: 0.09, green: 0.10, blue: 0.13, alpha: 0.96),
        dark: NSColor(srgbRed: 0.96, green: 0.97, blue: 0.99, alpha: 0.96)
    )
    static let secondary = dynamic(
        light: NSColor(srgbRed: 0.22, green: 0.25, blue: 0.32, alpha: 0.84),
        dark: NSColor(srgbRed: 0.80, green: 0.84, blue: 0.90, alpha: 0.78)
    )
    static let tertiary = dynamic(
        light: NSColor(srgbRed: 0.30, green: 0.34, blue: 0.42, alpha: 0.74),
        dark: NSColor(srgbRed: 0.68, green: 0.72, blue: 0.80, alpha: 0.72)
    )

    // 分栏画布与卡片表面色（全窗不透明零兜底割裂，冰蓝/炭蓝层次展现液态玻璃通透感）
    static let sidebarCanvasTop = dynamic(
        light: NSColor(srgbRed: 0.77, green: 0.835, blue: 0.925, alpha: 1.0),
        dark: NSColor(srgbRed: 0.062, green: 0.074, blue: 0.102, alpha: 1.0)
    )
    static let sidebarCanvasBottom = dynamic(
        light: NSColor(srgbRed: 0.825, green: 0.875, blue: 0.945, alpha: 1.0),
        dark: NSColor(srgbRed: 0.078, green: 0.092, blue: 0.128, alpha: 1.0)
    )
    static let detailCanvasTop = dynamic(
        light: NSColor(srgbRed: 0.815, green: 0.870, blue: 0.945, alpha: 1.0),
        dark: NSColor(srgbRed: 0.078, green: 0.092, blue: 0.130, alpha: 1.0)
    )
    static let detailCanvasBottom = dynamic(
        light: NSColor(srgbRed: 0.865, green: 0.902, blue: 0.955, alpha: 1.0),
        dark: NSColor(srgbRed: 0.058, green: 0.068, blue: 0.098, alpha: 1.0)
    )
    static let glassCardFill = dynamic(
        light: NSColor(srgbRed: 0.955, green: 0.975, blue: 1.0, alpha: 0.56),
        dark: NSColor(srgbRed: 0.13, green: 0.155, blue: 0.205, alpha: 0.68)
    )
    static let glassCardElevated = dynamic(
        light: NSColor(srgbRed: 0.965, green: 0.982, blue: 1.0, alpha: 0.68),
        dark: NSColor(srgbRed: 0.175, green: 0.205, blue: 0.270, alpha: 0.78)
    )
    static let glassInputFill = dynamic(
        light: NSColor(srgbRed: 0.72, green: 0.79, blue: 0.895, alpha: 0.44),
        dark: NSColor(srgbRed: 0.085, green: 0.102, blue: 0.140, alpha: 0.74)
    )
    static let rowHover = dynamic(
        light: NSColor(srgbRed: 0.04, green: 0.44, blue: 0.95, alpha: 0.065),
        dark: NSColor(white: 1.0, alpha: 0.065)
    )
    static let rowSelected = dynamic(
        light: NSColor(srgbRed: 0.04, green: 0.44, blue: 0.95, alpha: 0.12),
        dark: NSColor(srgbRed: 0.20, green: 0.60, blue: 1.0, alpha: 0.18)
    )
    static let glassStrokeTop = dynamic(
        light: NSColor(white: 1.0, alpha: 0.88),
        dark: NSColor(white: 1.0, alpha: 0.22)
    )
    static let glassStrokeBottom = dynamic(
        light: NSColor(srgbRed: 0.56, green: 0.65, blue: 0.78, alpha: 0.45),
        dark: NSColor(white: 1.0, alpha: 0.12)
    )
    static let hairline = dynamic(
        light: NSColor(srgbRed: 0.54, green: 0.63, blue: 0.76, alpha: 0.34),
        dark: NSColor(white: 1.0, alpha: 0.11)
    )
    static let shadow = dynamic(
        light: NSColor(srgbRed: 0.08, green: 0.14, blue: 0.26, alpha: 0.08),
        dark: NSColor(white: 0.0, alpha: 0.36)
    )
}

// MARK: - 侧边栏导航定义

enum SidebarSection: String, CaseIterable, Identifiable {
    case general, newFiles, sendTo, commonDirs, fileIcons, toolbox, guide

    var id: String { rawValue }

    func title(lang: AppLanguage = .zhHans) -> String {
        switch self {
        case .general: return L10n.t("通用设置", "General", lang: lang)
        case .newFiles: return L10n.t("新建文件", "New Files", lang: lang)
        case .sendTo: return L10n.t("发送文件到…", "Send To…", lang: lang)
        case .commonDirs: return L10n.t("常用目录", "Favorites", lang: lang)
        case .fileIcons: return L10n.t("文件（夹）图标", "Folder Icons", lang: lang)
        case .toolbox: return L10n.t("工具箱", "Toolbox", lang: lang)
        case .guide: return L10n.t("状态与说明", "About & Status", lang: lang)
        }
    }

    func subtitle(lang: AppLanguage = .zhHans) -> String {
        switch self {
        case .general: return L10n.t("语言外观、启动行为、云盘快捷菜单与系统权限", "Language, appearance, startup, cloud shortcuts, and permissions", lang: lang)
        case .newFiles: return L10n.t("自定义访达右键新建文件类型、后缀与内置模板", "Customize file types, extensions, and templates for Finder", lang: lang)
        case .sendTo: return L10n.t("一键复制或移动文件至常用目录，遇重名自动避让", "Quickly copy or move selected files to preset folders", lang: lang)
        case .commonDirs: return L10n.t("在访达任意位置右键快速直达常用工作目录", "Jump directly to favorite folders from any Finder context menu", lang: lang)
        case .fileIcons: return L10n.t("可视化挑选高清 macOS 文件夹图标或导入自定义图标", "Pick built-in macOS folder icons or import your own", lang: lang)
        case .toolbox: return L10n.t("管理文件操作、图片转换、36 款终端/编辑器与压缩解压", "Manage file actions, image conversion, 36 dev tools, and archives", lang: lang)
        case .guide: return L10n.t("访达扩展健康度、检查更新与配置导入导出", "Extension health, updates, and configuration backup", lang: lang)
        }
    }

    var title: String { title(lang: .zhHans) }
    var subtitle: String { subtitle(lang: .zhHans) }

    var iconName: String {
        switch self {
        case .general: return "ui_nav_general"
        case .newFiles: return "ui_new_file"
        case .sendTo: return "ui_send_to_copy"
        case .commonDirs: return "ui_common_dir"
        case .fileIcons: return "ui_file_icon"
        case .toolbox: return "ui_nav_toolbox"
        case .guide: return "ui_nav_help"
        }
    }
}

let rightyRepoURL = "https://github.com/dzwin/righty"
let rightyVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"

func openExternal(_ string: String) {
    if let url = URL(string: string) { NSWorkspace.shared.open(url) }
}

func uiImage(_ name: String) -> Image {
    if let image = UIAssetCache.shared.namedImage(name) {
        return Image(nsImage: image)
    }
    return Image(systemName: "doc")
}

// MARK: - 毛玻璃材质与卡片修饰符

struct VisualEffectSurface: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material { nsView.material = material }
        if nsView.blendingMode != blendingMode { nsView.blendingMode = blendingMode }
        if nsView.state != state { nsView.state = state }
    }
}

// 卡片容器修饰符，保持液态玻璃高光与精致边框
struct LiquidGlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = 14
    var elevated: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let specularOpacity = colorScheme == .dark ? 0.08 : 0.32
        content
            .clipShape(shape)
            .background(
                ZStack {
                    if elevated {
                        shape
                            .fill(UI.glassCardElevated)
                            .shadow(color: UI.shadow, radius: 5, x: 0, y: 2)
                    } else {
                        shape
                            .fill(UI.glassCardFill)
                    }
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(specularOpacity), Color.white.opacity(0.0)],
                            startPoint: .top,
                            endPoint: UnitPoint(x: 0.5, y: 0.42)
                        )
                    )
                }
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [UI.glassStrokeTop, UI.glassStrokeBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
            )
    }
}

extension View {
    func liquidGlassCard(cornerRadius: CGFloat = 14, elevated: Bool = false) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, elevated: elevated))
    }
}
