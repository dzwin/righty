import SwiftUI
import AppKit
import Darwin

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

    // 卡片与输入区半透明表面色
    static let canvasTint = dynamic(
        light: NSColor(srgbRed: 0.95, green: 0.965, blue: 0.99, alpha: 0.62),
        dark: NSColor(srgbRed: 0.075, green: 0.085, blue: 0.110, alpha: 0.58)
    )
    static let sidebarTint = dynamic(
        light: NSColor(srgbRed: 0.93, green: 0.95, blue: 0.985, alpha: 0.38),
        dark: NSColor(srgbRed: 0.06, green: 0.07, blue: 0.095, alpha: 0.42)
    )
    static let glassCardFill = dynamic(
        light: NSColor(white: 1.0, alpha: 0.70),
        dark: NSColor(srgbRed: 0.15, green: 0.17, blue: 0.21, alpha: 0.56)
    )
    static let glassCardElevated = dynamic(
        light: NSColor(white: 1.0, alpha: 0.86),
        dark: NSColor(srgbRed: 0.20, green: 0.225, blue: 0.28, alpha: 0.68)
    )
    static let glassInputFill = dynamic(
        light: NSColor(srgbRed: 0.91, green: 0.93, blue: 0.96, alpha: 0.68),
        dark: NSColor(srgbRed: 0.10, green: 0.115, blue: 0.145, alpha: 0.64)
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
        light: NSColor(white: 1.0, alpha: 0.92),
        dark: NSColor(white: 1.0, alpha: 0.20)
    )
    static let glassStrokeBottom = dynamic(
        light: NSColor(srgbRed: 0.70, green: 0.75, blue: 0.84, alpha: 0.54),
        dark: NSColor(white: 1.0, alpha: 0.13)
    )
    static let hairline = dynamic(
        light: NSColor(srgbRed: 0.74, green: 0.78, blue: 0.85, alpha: 0.40),
        dark: NSColor(white: 1.0, alpha: 0.11)
    )
    static let shadow = dynamic(
        light: NSColor(srgbRed: 0.08, green: 0.14, blue: 0.26, alpha: 0.08),
        dark: NSColor(white: 0.0, alpha: 0.36)
    )

    // 根据通透度（0 = 最通透，1 = 最磨砂）连续插值背景与卡片质感
    static func clampedFrost(_ value: Double) -> Double {
        RightyConfig.clampGlassOpacity(value)
    }

    static func blurRadius(for frost: Double) -> Int32 {
        Int32((16.0 + clampedFrost(frost) * 34.0).rounded())
    }

    static func canvasMaterial(for frost: Double) -> NSVisualEffectView.Material {
        let t = clampedFrost(frost)
        if t < 0.33 { return .hudWindow }
        if t < 0.72 { return .underWindowBackground }
        return .windowBackground
    }

    static func sidebarMaterial(for frost: Double) -> NSVisualEffectView.Material {
        let t = clampedFrost(frost)
        if t < 0.33 { return .hudWindow }
        if t < 0.72 { return .sidebar }
        return .windowBackground
    }

    static func canvasFill(frost: Double, colorScheme: ColorScheme) -> Color {
        let t = clampedFrost(frost)
        if WindowBackdropBlur.isAvailable {
            if colorScheme == .dark {
                return Color(red: 0.075, green: 0.085, blue: 0.115, opacity: 0.34 + t * 0.60)
            }
            return Color(red: 0.955, green: 0.968, blue: 0.992, opacity: 0.38 + t * 0.56)
        }
        if colorScheme == .dark {
            return Color(red: 0.075, green: 0.085, blue: 0.110, opacity: 0.10 + t * 0.78)
        }
        return Color(red: 0.95, green: 0.965, blue: 0.99, opacity: 0.12 + t * 0.78)
    }

    static func sidebarFill(frost: Double, colorScheme: ColorScheme) -> Color {
        let t = clampedFrost(frost)
        if colorScheme == .dark {
            return Color(red: 0.06, green: 0.07, blue: 0.095, opacity: 0.08 + t * 0.74)
        }
        return Color(red: 0.93, green: 0.95, blue: 0.985, opacity: 0.08 + t * 0.74)
    }

    static func sidebarOverlayFill(frost: Double, colorScheme: ColorScheme) -> Color {
        let t = clampedFrost(frost)
        if colorScheme == .dark {
            return Color(red: 0.02, green: 0.03, blue: 0.05, opacity: 0.14 + t * 0.12)
        }
        return Color(red: 0.86, green: 0.90, blue: 0.96, opacity: 0.16 + t * 0.14)
    }

    static func cardFill(frost: Double, elevated: Bool, colorScheme: ColorScheme) -> Color {
        let t = clampedFrost(frost)
        if colorScheme == .dark {
            let base = elevated ? 0.28 : 0.20
            return Color(red: 0.15, green: 0.17, blue: 0.21, opacity: min(0.94, base + t * 0.62))
        }
        let base = elevated ? 0.36 : 0.26
        return Color(white: 1.0, opacity: min(0.95, base + t * 0.64))
    }

    static func specularOpacity(frost: Double, colorScheme: ColorScheme) -> Double {
        let t = clampedFrost(frost)
        if colorScheme == .dark {
            return 0.045 + (1.0 - t) * 0.055
        }
        return 0.12 + (1.0 - t) * 0.12
    }
}

private struct GlassFrostinessKey: EnvironmentKey {
    static let defaultValue: Double = RightyConfig.defaultGlassOpacity
}

extension EnvironmentValues {
    var glassFrostiness: Double {
        get { self[GlassFrostinessKey.self] }
        set { self[GlassFrostinessKey.self] = newValue }
    }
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

// 窗口级背景模糊，避免 Mission Control 时 NSVisualEffectView 退回不透明底色
enum WindowBackdropBlur {
    private typealias MainConnectionIDFn = @convention(c) () -> Int32
    private typealias SetBlurRadiusFn = @convention(c) (Int32, Int32, Int32) -> Int32

    private static let symbols: (mainConnection: MainConnectionIDFn, setBlurRadius: SetBlurRadiusFn)? = {
        let candidates = [
            "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics",
            "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        ]
        for path in candidates {
            guard let handle = dlopen(path, RTLD_LAZY | RTLD_LOCAL) else { continue }
            guard let connSym = dlsym(handle, "CGSMainConnectionID"),
                  let blurSym = dlsym(handle, "CGSSetWindowBackgroundBlurRadius") else {
                continue
            }
            let mainConnection = unsafeBitCast(connSym, to: MainConnectionIDFn.self)
            let setBlurRadius = unsafeBitCast(blurSym, to: SetBlurRadiusFn.self)
            return (mainConnection, setBlurRadius)
        }
        return nil
    }()

    static var isAvailable: Bool { symbols != nil }

    static func apply(to window: NSWindow, radius: Int32) {
        guard let symbols, window.windowNumber > 0 else { return }
        _ = symbols.setBlurRadius(symbols.mainConnection(), Int32(window.windowNumber), max(0, radius))
    }
}

struct WindowBackdropBlurSetter: NSViewRepresentable {
    let radius: Int32

    func makeNSView(context: Context) -> BlurHostNSView {
        let view = BlurHostNSView()
        view.radius = radius
        return view
    }

    func updateNSView(_ nsView: BlurHostNSView, context: Context) {
        nsView.applyIfNeeded(radius: radius)
    }

    final class BlurHostNSView: NSView {
        var radius: Int32 = 24
        private var lastWindowNumber: Int = 0
        private var lastRadius: Int32 = -1

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyIfNeeded(radius: radius)
        }

        func applyIfNeeded(radius newRadius: Int32) {
            radius = newRadius
            guard let window, window.windowNumber > 0 else {
                lastWindowNumber = 0
                lastRadius = -1
                return
            }
            let winNum = window.windowNumber
            guard winNum != lastWindowNumber || newRadius != lastRadius else { return }
            window.isOpaque = false
            WindowBackdropBlur.apply(to: window, radius: newRadius)
            lastWindowNumber = winNum
            lastRadius = newRadius
        }
    }
}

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
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}

// 卡片容器修饰符，跟随当前 colorScheme 与液态玻璃通透度调整填充与高光
struct LiquidGlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.glassFrostiness) private var glassFrostiness
    var cornerRadius: CGFloat = 14
    var elevated: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let specularOpacity = UI.specularOpacity(frost: glassFrostiness, colorScheme: colorScheme)
        content
            .clipShape(shape)
            .background(
                ZStack {
                    shape
                        .fill(UI.cardFill(frost: glassFrostiness, elevated: elevated, colorScheme: colorScheme))
                        .shadow(color: UI.shadow, radius: elevated ? 10 : 6, x: 0, y: elevated ? 4 : 2)
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(specularOpacity), Color.white.opacity(0.0)],
                            startPoint: .top,
                            endPoint: .center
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
