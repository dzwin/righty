import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

enum QRCodeGenerator {
    private static let sharedContext = CIContext(options: [.useSoftwareRenderer: false])
    static let maxRecommendedBytes = 2953

    static func makeImage(from text: String, dimension: CGFloat = 512) -> NSImage? {
        guard !text.isEmpty else { return nil }
        let payload = Data(text.utf8)
        guard payload.count <= maxRecommendedBytes else { return nil }

        let filter = CIFilter.qrCodeGenerator()
        filter.message = payload
        // 优先 M 级容错（<=2331 字节），更长文本自动回退至 L 级容错（<=2953 字节）
        filter.correctionLevel = payload.count <= 2300 ? "M" : "L"
        var outputImage = filter.outputImage
        if outputImage == nil && filter.correctionLevel == "M" {
            filter.correctionLevel = "L"
            outputImage = filter.outputImage
        }
        guard let outputImage else { return nil }
        let extent = outputImage.extent
        guard extent.width > 0, extent.height > 0 else { return nil }

        let scale = max(1.0, floor(dimension / max(extent.width, extent.height)))
        let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cgImage = sharedContext.createCGImage(scaled, from: scaled.extent) else { return nil }

        let pad = Int(dimension * 0.08)
        let finalW = cgImage.width + pad * 2
        let finalH = cgImage.height + pad * 2
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: finalW,
                  height: finalH,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return NSImage(cgImage: cgImage, size: NSSize(width: dimension, height: dimension))
        }
        ctx.interpolationQuality = .none
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: finalW, height: finalH))
        ctx.draw(cgImage, in: CGRect(x: pad, y: pad, width: cgImage.width, height: cgImage.height))
        guard let padded = ctx.makeImage() else {
            return NSImage(cgImage: cgImage, size: NSSize(width: dimension, height: dimension))
        }
        return NSImage(cgImage: padded, size: NSSize(width: finalW, height: finalH))
    }

    static func pngData(from image: NSImage) -> Data? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}

final class QRCodeState: ObservableObject {
    @Published var language: AppLanguage
    @Published var glassOpacity: Double
    @Published var glassBackdropBlur: Bool

    init(language: AppLanguage, glassOpacity: Double = RightyConfig.defaultGlassOpacity, glassBackdropBlur: Bool = false) {
        self.language = language
        self.glassOpacity = RightyConfig.clampGlassOpacity(glassOpacity)
        self.glassBackdropBlur = glassBackdropBlur
    }
}

final class QRCodeWindowPresenter: NSObject, NSWindowDelegate {
    static let shared = QRCodeWindowPresenter()
    private var windowController: NSWindowController?
    private var currentAppearance: AppAppearance = .system
    private var currentLanguage: AppLanguage = .system
    private var currentGlassOpacity: Double = RightyConfig.defaultGlassOpacity
    private var currentGlassBackdropBlur: Bool = false
    private var activeState: QRCodeState?

    func applyAppearance(_ mode: AppAppearance) {
        currentAppearance = mode
        windowController?.window?.appearance = RightyAppDelegate.nsAppearance(for: mode)
    }

    func applyLanguage(_ lang: AppLanguage) {
        currentLanguage = lang
        activeState?.language = lang
        windowController?.window?.title = L10n.t("转换成二维码", "Generate QR Code", lang: lang)
    }

    func applyGlassOpacity(_ value: Double) {
        let clamped = RightyConfig.clampGlassOpacity(value)
        currentGlassOpacity = clamped
        activeState?.glassOpacity = clamped
    }

    func applyGlassBackdropBlur(_ enabled: Bool) {
        currentGlassBackdropBlur = enabled
        activeState?.glassBackdropBlur = enabled
    }

    func show(initialText: String, alternateContent: String?, title: String, appearance: AppAppearance? = nil, language: AppLanguage = .system, glassOpacity: Double? = nil, glassBackdropBlur: Bool? = nil) {
        DispatchQueue.main.async {
            if let appearance {
                self.currentAppearance = appearance
            }
            if let glassOpacity {
                self.currentGlassOpacity = RightyConfig.clampGlassOpacity(glassOpacity)
            }
            if let glassBackdropBlur {
                self.currentGlassBackdropBlur = glassBackdropBlur
            }
            self.currentLanguage = language
            // 关闭并释放上一次打开的二维码窗口，避免窗口堆叠与长期内存残留
            if let old = self.windowController {
                old.window?.delegate = nil
                old.close()
                self.windowController = nil
            }

            let state = QRCodeState(language: language, glassOpacity: self.currentGlassOpacity, glassBackdropBlur: self.currentGlassBackdropBlur)
            self.activeState = state
            let rootView = QRCodeSheetView(
                state: state,
                initialText: initialText,
                alternateContent: alternateContent,
                subtitle: title
            )
            let hosting = NSHostingController(rootView: rootView)
            let window = NSWindow(contentViewController: hosting)
            window.title = L10n.t("转换成二维码", "Generate QR Code", lang: language)
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.isOpaque = false
            window.backgroundColor = .clear
            window.appearance = RightyAppDelegate.nsAppearance(for: self.currentAppearance)
            window.setContentSize(NSSize(width: 420, height: 536))
            window.center()
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.layoutIfNeeded()
            OverlayScrollbarsConfigurator<Int>.applyOverlayScrollers(in: window.contentView)

            let controller = NSWindowController(window: window)
            self.windowController = controller
            controller.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func windowWillClose(_ notification: Notification) {
        if let closed = notification.object as? NSWindow, closed === windowController?.window {
            activeState = nil
            closed.delegate = nil
            windowController = nil
        }
    }
}

private struct QRCodeSheetView: View {
    @ObservedObject var state: QRCodeState
    @State private var text: String
    @State private var qrImage: NSImage?
    @State private var useFileContent: Bool = false
    @State private var statusHint: String = ""
    @State private var statusIsError: Bool = false
    let pathText: String
    let alternateContent: String?
    let subtitle: String

    private var lang: AppLanguage { state.language }

    init(state: QRCodeState, initialText: String, alternateContent: String?, subtitle: String) {
        self.state = state
        self._text = State(initialValue: initialText)
        self._qrImage = State(initialValue: QRCodeGenerator.makeImage(from: initialText, dimension: 512))
        self.pathText = initialText
        self.alternateContent = alternateContent
        self.subtitle = subtitle
    }

    private var utf8ByteCount: Int {
        text.utf8.count
    }

    private var isOversized: Bool {
        utf8ByteCount > QRCodeGenerator.maxRecommendedBytes
    }

    private enum QRSourceMode: String, CaseIterable, Identifiable {
        case path
        case content
        var id: String { rawValue }
    }

    private var sourceModeBinding: Binding<QRSourceMode> {
        Binding(
            get: { useFileContent ? .content : .path },
            set: { useFileContent = ($0 == .content) }
        )
    }

    var body: some View {
        ZStack {
            LiquidGlassCanvasBackground()

            VStack(spacing: 14) {
                if let alternateContent, !alternateContent.isEmpty {
                    LiquidGlassSegmentedControl(
                        options: QRSourceMode.allCases,
                        selection: sourceModeBinding,
                        title: { mode in
                            mode == .content
                                ? L10n.t("文件文本内容", "File Content", lang: lang)
                                : L10n.t("文件路径", "File Path", lang: lang)
                        }
                    )
                    .onChange(of: useFileContent) { _, useContent in
                        text = useContent ? alternateContent : pathText
                    }
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white)
                        .shadow(color: UI.shadow, radius: 10, x: 0, y: 4)
                    if let qrImage {
                        Image(nsImage: qrImage)
                            .resizable()
                            .interpolation(.none)
                            .scaledToFit()
                            .padding(12)
                    } else if text.isEmpty {
                        VStack(spacing: 6) {
                            Image(systemName: "qrcode")
                                .font(.system(size: 28, weight: .light))
                                .foregroundStyle(Color.black.opacity(0.35))
                            Text(L10n.t("请输入要生成二维码的内容", "Enter text to encode", lang: lang))
                                .font(.system(size: 13))
                                .foregroundStyle(Color.black.opacity(0.60))
                        }
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 24))
                                .foregroundStyle(Color.orange)
                            Text(L10n.t("内容过长（\(utf8ByteCount) 字节）", "Too long (\(utf8ByteCount) bytes)", lang: lang))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.black.opacity(0.78))
                            Text(L10n.t("超出二维码容量上限（最多约 \(QRCodeGenerator.maxRecommendedBytes) 字节）", "Exceeds QR capacity (max ~\(QRCodeGenerator.maxRecommendedBytes) bytes)", lang: lang))
                                .font(.system(size: 11.5))
                                .foregroundStyle(Color.black.opacity(0.58))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 16)
                        }
                    }
                }
                .frame(width: 248, height: 248)

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(subtitle)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(UI.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text("\(utf8ByteCount) / \(QRCodeGenerator.maxRecommendedBytes) B")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(isOversized ? UI.red : UI.tertiary)
                    }
                    TextEditor(text: $text)
                        .font(.system(size: 12.5, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .frame(height: 86)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(UI.glassInputFill)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(isOversized ? UI.red.opacity(0.65) : UI.glassStrokeBottom, lineWidth: 0.9)
                        )
                }

                HStack(spacing: 10) {
                    GlassButton(title: L10n.t("拷贝二维码", "Copy QR", lang: lang), systemImage: "doc.on.doc", role: .primary, disabled: qrImage == nil) {
                        guard let image = qrImage else { return }
                        let pb = NSPasteboard.general
                        let item = NSPasteboardItem()
                        // 单条 PasteboardItem 同时提供 PNG 与 TIFF 表示，兼容微信/Chrome/Electron 与原生应用且不重复粘贴
                        if let png = QRCodeGenerator.pngData(from: image) {
                            item.setData(png, forType: .png)
                        }
                        if let tiff = image.tiffRepresentation {
                            item.setData(tiff, forType: .tiff)
                        }
                        pb.clearContents()
                        pb.writeObjects([item])
                        statusIsError = false
                        statusHint = L10n.t("已拷贝到剪贴板", "Copied", lang: lang)
                    }

                    GlassButton(title: L10n.t("保存 PNG…", "Save PNG…", lang: lang), systemImage: "square.and.arrow.down", disabled: qrImage == nil) {
                        savePNG()
                    }

                    Spacer()

                    if !statusHint.isEmpty {
                        StatusPill(text: statusHint, tint: statusIsError ? UI.red : UI.green)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 34)
            .padding(.bottom, 20)
        }
        .frame(width: 420, height: 536)
        .environment(\.glassFrostiness, state.glassOpacity)
        .environment(\.glassBackdropBlur, state.glassBackdropBlur)
        .background(OverlayScrollbarsConfigurator(trigger: 0))
        .onChange(of: text) { _, newValue in
            qrImage = QRCodeGenerator.makeImage(from: newValue, dimension: 512)
            statusHint = ""
            statusIsError = false
        }
    }

    private func savePNG() {
        guard let image = qrImage, let png = QRCodeGenerator.pngData(from: image) else { return }
        let panel = NSSavePanel()
        panel.title = L10n.t("保存二维码", "Save QR Code", lang: lang)
        panel.nameFieldStringValue = "qrcode.png"
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try png.write(to: url, options: .atomic)
            statusIsError = false
            statusHint = L10n.t("已保存", "Saved", lang: lang)
        } catch {
            statusIsError = true
            statusHint = L10n.t("保存失败", "Save Failed", lang: lang)
        }
    }
}
