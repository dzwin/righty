#!/usr/bin/env swift
import AppKit
import CoreGraphics

// 生成内置工具与导航栏图标：输出 UIIcons (96px) 与 MenuIcons (32px @2x / 16px @1x)
// 第三方终端和编辑器的应用图标保持各自原版，不在这里覆盖

struct GlyphTone {
    let top: (CGFloat, CGFloat, CGFloat)
    let bottom: (CGFloat, CGFloat, CGFloat)

    static let blue      = GlyphTone(top: (0.12, 0.56, 1.00), bottom: (0.04, 0.36, 0.88))
    static let cyan      = GlyphTone(top: (0.08, 0.68, 0.92), bottom: (0.04, 0.46, 0.80))
    static let teal      = GlyphTone(top: (0.08, 0.70, 0.68), bottom: (0.04, 0.48, 0.52))
    static let green     = GlyphTone(top: (0.14, 0.74, 0.42), bottom: (0.06, 0.54, 0.28))
    static let amber     = GlyphTone(top: (0.96, 0.62, 0.10), bottom: (0.84, 0.42, 0.04))
    static let orange    = GlyphTone(top: (0.96, 0.46, 0.16), bottom: (0.84, 0.28, 0.08))
    static let red       = GlyphTone(top: (0.94, 0.28, 0.30), bottom: (0.78, 0.14, 0.18))
    static let rose      = GlyphTone(top: (0.92, 0.26, 0.46), bottom: (0.76, 0.14, 0.32))
    static let purple    = GlyphTone(top: (0.58, 0.34, 0.96), bottom: (0.40, 0.18, 0.82))
    static let indigo    = GlyphTone(top: (0.34, 0.40, 0.94), bottom: (0.20, 0.24, 0.78))
    static let magenta   = GlyphTone(top: (0.84, 0.30, 0.76), bottom: (0.64, 0.16, 0.62))
    static let slate     = GlyphTone(top: (0.36, 0.40, 0.48), bottom: (0.20, 0.23, 0.30))
    static let bronze    = GlyphTone(top: (0.72, 0.48, 0.26), bottom: (0.52, 0.32, 0.16))

    var primaryNSColor: NSColor {
        NSColor(srgbRed: (top.0 + bottom.0) * 0.5, green: (top.1 + bottom.1) * 0.5, blue: (top.2 + bottom.2) * 0.5, alpha: 1.0)
    }
}

struct IconSpec {
    let uiName: String
    let menuBase: String?
    let tone: GlyphTone
    let symbol: String
    let fallbackSymbol: String?
    let badgeText: String?
    let cornerSymbol: String?

    init(
        ui: String,
        menu: String?,
        tone: GlyphTone,
        symbol: String,
        fallback: String? = nil,
        badge: String? = nil,
        corner: String? = nil
    ) {
        self.uiName = ui
        self.menuBase = menu
        self.tone = tone
        self.symbol = symbol
        self.fallbackSymbol = fallback
        self.badgeText = badge
        self.cornerSymbol = corner
    }
}

let specs: [IconSpec] = [
    // --- 侧边栏与主菜单入口 ---
    IconSpec(ui: "ui_nav_general", menu: nil, tone: .slate, symbol: "gearshape.fill"),
    IconSpec(ui: "ui_new_file", menu: "new_file", tone: .blue, symbol: "doc.badge.plus"),
    IconSpec(ui: "ui_send_to_copy", menu: "send_to_copy", tone: .green, symbol: "doc.on.doc.fill"),
    IconSpec(ui: "ui_send_to_move", menu: "send_to_move", tone: .cyan, symbol: "arrow.right.circle.fill"),
    IconSpec(ui: "ui_common_dir", menu: "common_dir", tone: .amber, symbol: "star.fill"),
    IconSpec(ui: "ui_file_icon", menu: "file_icon", tone: .rose, symbol: "paintbrush.pointed.fill"),
    IconSpec(ui: "ui_clear_icon", menu: "clear_icon", tone: .slate, symbol: "arrow.counterclockwise"),
    IconSpec(ui: "ui_nav_toolbox", menu: nil, tone: .indigo, symbol: "square.grid.2x2.fill"),
    IconSpec(ui: "ui_nav_help", menu: nil, tone: .teal, symbol: "sparkles"),
    IconSpec(ui: "ui_folder", menu: "folder", tone: .blue, symbol: "folder.fill"),

    // --- 折叠子菜单分组 ---
    IconSpec(ui: "ui_group_fileOps", menu: "group_fileOps", tone: .blue, symbol: "folder.badge.gearshape", fallback: "folder.fill"),
    IconSpec(ui: "ui_group_imageConvert", menu: "group_imageConvert", tone: .purple, symbol: "photo.on.rectangle.angled"),
    IconSpec(ui: "ui_group_openInApp", menu: "group_openInApp", tone: .indigo, symbol: "macwindow.on.rectangle", fallback: "app.fill"),
    IconSpec(ui: "ui_group_archive", menu: "group_archive", tone: .amber, symbol: "archivebox.fill"),

    // --- 文件操作 ---
    IconSpec(ui: "ui_tool_fileInfo", menu: "tool_fileInfo", tone: .blue, symbol: "info.circle.fill"),
    IconSpec(ui: "ui_tool_shortcutDesktop", menu: "tool_shortcutDesktop", tone: .cyan, symbol: "arrow.up.forward.app.fill"),
    IconSpec(ui: "ui_tool_airDrop", menu: "tool_airDrop", tone: .blue, symbol: "dot.radiowaves.left.and.right"),
    IconSpec(ui: "ui_tool_copyName", menu: "tool_copyName", tone: .teal, symbol: "text.badge.checkmark", fallback: "doc.text.fill"),
    IconSpec(ui: "ui_tool_newFolderByName", menu: "tool_newFolderByName", tone: .blue, symbol: "folder.fill.badge.plus"),
    IconSpec(ui: "ui_tool_dissolveFolder", menu: "tool_dissolveFolder", tone: .amber, symbol: "arrow.up.left.and.arrow.down.right"),
    IconSpec(ui: "ui_tool_cut", menu: "tool_cut", tone: .orange, symbol: "scissors"),
    IconSpec(ui: "ui_tool_pasteCut", menu: "tool_pasteCut", tone: .green, symbol: "list.clipboard.fill", fallback: "doc.on.clipboard.fill"),
    IconSpec(ui: "ui_copy_path", menu: "copy_path", tone: .cyan, symbol: "link"),
    IconSpec(ui: "ui_add_common", menu: "add_common", tone: .amber, symbol: "star.fill", corner: "plus"),
    IconSpec(ui: "ui_tool_permanentDelete", menu: "tool_permanentDelete", tone: .red, symbol: "trash.fill"),
    IconSpec(ui: "ui_tool_grantWrite", menu: "tool_grantWrite", tone: .green, symbol: "key.fill"),
    IconSpec(ui: "ui_tool_toggleLock", menu: "tool_lockFile", tone: .rose, symbol: "lock.fill"),
    IconSpec(ui: "ui_tool_unlockFile", menu: "tool_unlockFile", tone: .green, symbol: "lock.open.fill"),
    IconSpec(ui: "ui_tool_toggleFileExtension", menu: "tool_toggleFileExtension", tone: .indigo, symbol: "doc.fill", badge: "EXT"),
    IconSpec(ui: "ui_show_hidden", menu: "show_hidden", tone: .teal, symbol: "eye.fill"),
    IconSpec(ui: "ui_hide_hidden", menu: "hide_hidden", tone: .slate, symbol: "eye.slash.fill"),
    IconSpec(ui: "ui_tool_setAsWallpaper", menu: "tool_setAsWallpaper", tone: .magenta, symbol: "photo.fill"),
    IconSpec(ui: "ui_tool_printFiles", menu: "tool_printFiles", tone: .slate, symbol: "printer.fill"),
    IconSpec(ui: "ui_tool_fixGarbledFilename", menu: "tool_fixGarbledFilename", tone: .cyan, symbol: "wand.and.stars"),
    IconSpec(ui: "ui_tool_generateQRCode", menu: "tool_generateQRCode", tone: .slate, symbol: "qrcode"),

    // --- 图片转换 ---
    IconSpec(ui: "ui_tool_convertWebP", menu: "tool_convertWebP", tone: .purple, symbol: "photo.fill", badge: "WEBP"),
    IconSpec(ui: "ui_tool_convertHEIC", menu: "tool_convertHEIC", tone: .purple, symbol: "photo.fill", badge: "HEIC"),
    IconSpec(ui: "ui_tool_convertJPG", menu: "tool_convertJPG", tone: .magenta, symbol: "photo.fill", badge: "JPG"),
    IconSpec(ui: "ui_tool_convertPNG", menu: "tool_convertPNG", tone: .indigo, symbol: "photo.fill", badge: "PNG"),
    IconSpec(ui: "ui_tool_convertICNS", menu: "tool_convertICNS", tone: .magenta, symbol: "photo.artframe", fallback: "photo.fill", badge: "ICNS"),
    IconSpec(ui: "ui_tool_convertMacIconset", menu: "tool_convertMacIconset", tone: .blue, symbol: "laptopcomputer", badge: "MAC"),
    IconSpec(ui: "ui_tool_convertIOSIconset", menu: "tool_convertIOSIconset", tone: .purple, symbol: "iphone", badge: "iOS"),

    // --- 压缩与解压 ---
    IconSpec(ui: "ui_tool_compressZip", menu: "tool_compressZip", tone: .amber, symbol: "doc.zipper", badge: "ZIP"),
    IconSpec(ui: "ui_tool_compressZipDelete", menu: "tool_compressZipDelete", tone: .orange, symbol: "doc.zipper", badge: "ZIP", corner: "trash.fill"),
    IconSpec(ui: "ui_tool_compressSeparateZip", menu: "tool_compressSeparateZip", tone: .amber, symbol: "square.stack.3d.up.fill", badge: "ZIP"),
    IconSpec(ui: "ui_tool_compress7z", menu: "tool_compress7z", tone: .purple, symbol: "doc.zipper", badge: "7Z"),
    IconSpec(ui: "ui_tool_compress7zDelete", menu: "tool_compress7zDelete", tone: .rose, symbol: "doc.zipper", badge: "7Z", corner: "trash.fill"),
    IconSpec(ui: "ui_tool_compressSeparate7z", menu: "tool_compressSeparate7z", tone: .indigo, symbol: "square.stack.3d.up.fill", badge: "7Z"),
    IconSpec(ui: "ui_tool_compressTarGz", menu: "tool_compressTarGz", tone: .bronze, symbol: "archivebox.fill", badge: "TGZ"),
    IconSpec(ui: "ui_tool_compressEncrypted", menu: "tool_compressEncrypted", tone: .red, symbol: "lock.doc.fill", fallback: "lock.fill"),
    IconSpec(ui: "ui_tool_decompressHere", menu: "tool_decompressHere", tone: .green, symbol: "tray.and.arrow.up.fill"),
    IconSpec(ui: "ui_tool_decompressToFolder", menu: "tool_decompressToFolder", tone: .teal, symbol: "folder.fill", corner: "arrow.up.circle.fill"),
    IconSpec(ui: "ui_tool_decompressHereDelete", menu: "tool_decompressHereDelete", tone: .teal, symbol: "tray.and.arrow.up.fill", corner: "trash.fill"),
    IconSpec(ui: "ui_tool_decompressToFolderDelete", menu: "tool_decompressToFolderDelete", tone: .cyan, symbol: "folder.fill", corner: "trash.fill"),
]

func resolveSymbol(_ primary: String, fallback: String?, pointSize: CGFloat, weight: NSFont.Weight = .semibold) -> NSImage? {
    let cfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    if let img = NSImage(systemSymbolName: primary, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
        return img
    }
    if let fb = fallback, let img = NSImage(systemSymbolName: fb, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
        return img
    }
    return NSImage(systemSymbolName: "sparkle", accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
}

func gradientTintedSymbol(_ image: NSImage, tone: GlyphTone) -> NSImage {
    let size = image.size
    let w = max(1, Int(ceil(size.width * 2)))
    let h = max(1, Int(ceil(size.height * 2)))
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    let rect = CGRect(x: 0, y: 0, width: w, height: h)

    // Draw symbol mask
    image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)

    // Fill with crisp vertical gradient clipped to symbol alpha
    ctx.setBlendMode(.sourceIn)
    let cs = CGColorSpaceCreateDeviceRGB()
    let cTop = CGColor(colorSpace: cs, components: [tone.top.0, tone.top.1, tone.top.2, 1.0])!
    let cBot = CGColor(colorSpace: cs, components: [tone.bottom.0, tone.bottom.1, tone.bottom.2, 1.0])!
    if let grad = CGGradient(colorsSpace: cs, colors: [cTop, cBot] as CFArray, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: CGFloat(h)), end: CGPoint(x: 0, y: 0), options: [])
    }
    NSGraphicsContext.restoreGraphicsState()

    let out = NSImage(size: size)
    out.addRepresentation(rep)
    return out
}

func renderWhiteGlassTile(spec: IconSpec, pixelSize: Int) -> Data? {
    let s = CGFloat(pixelSize)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixelSize, pixelsHigh: pixelSize,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    nsCtx.imageInterpolation = .high
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let inset = s * (pixelSize <= 32 ? 0.04 : 0.055)
    let tileRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = tileRect.width * 0.24
    let tilePath = NSBezierPath(roundedRect: tileRect, xRadius: radius, yRadius: radius)

    // Soft drop shadow on UI-sized tiles
    if pixelSize >= 64 {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.018), blur: s * 0.038, color: CGColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 0.18))
        NSColor.white.setFill()
        tilePath.fill()
        ctx.restoreGState()
    }

    // White rounded tile background
    ctx.saveGState()
    tilePath.addClip()

    let cs = CGColorSpaceCreateDeviceRGB()
    let bgTop = CGColor(colorSpace: cs, components: [1.00, 1.00, 1.00, 1.0])!
    let bgBot = CGColor(colorSpace: cs, components: [0.935, 0.948, 0.972, 1.0])!
    if let grad = CGGradient(colorsSpace: cs, colors: [bgTop, bgBot] as CFArray, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: tileRect.midX, y: tileRect.maxY),
            end: CGPoint(x: tileRect.midX, y: tileRect.minY),
            options: []
        )
    }

    // Slight tint near the bottom edge
    let glowColor = CGColor(colorSpace: cs, components: [spec.tone.top.0, spec.tone.top.1, spec.tone.top.2, 0.075])!
    let clearColor = CGColor(colorSpace: cs, components: [spec.tone.top.0, spec.tone.top.1, spec.tone.top.2, 0.0])!
    if let rad = CGGradient(colorsSpace: cs, colors: [glowColor, clearColor] as CFArray, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            rad,
            startCenter: CGPoint(x: tileRect.midX, y: tileRect.minY + tileRect.height * 0.2),
            startRadius: 0,
            endCenter: CGPoint(x: tileRect.midX, y: tileRect.midY),
            endRadius: tileRect.width * 0.72,
            options: []
        )
    }

    // Subtle border for contrast on light and dark backgrounds
    let borderInset = max(0.5, s * 0.01)
    let borderRect = tileRect.insetBy(dx: borderInset, dy: borderInset)
    let borderPath = NSBezierPath(roundedRect: borderRect, xRadius: max(1, radius - borderInset), yRadius: max(1, radius - borderInset))
    borderPath.lineWidth = max(0.75, s * 0.015)
    NSColor(srgbRed: 0.72, green: 0.76, blue: 0.84, alpha: 0.45).setStroke()
    borderPath.stroke()

    ctx.restoreGState()

    // Center SF Symbol
    let showBadge = (spec.badgeText != nil) && (pixelSize >= 32)
    let symbolPointSize = tileRect.width * (showBadge ? 0.37 : 0.49)
    let symbolWeight: NSFont.Weight = pixelSize <= 16 ? .bold : .semibold

    if let rawSym = resolveSymbol(spec.symbol, fallback: spec.fallbackSymbol, pointSize: symbolPointSize, weight: symbolWeight) {
        let tinted = gradientTintedSymbol(rawSym, tone: spec.tone)
        let maxW = tileRect.width * (showBadge ? 0.56 : 0.64)
        let maxH = tileRect.height * (showBadge ? 0.44 : 0.62)
        let scale = min(maxW / max(tinted.size.width, 1), maxH / max(tinted.size.height, 1))
        let dw = tinted.size.width * scale
        let dh = tinted.size.height * scale
        let cy = showBadge ? (tileRect.midY + tileRect.height * 0.145) : tileRect.midY
        let drawRect = NSRect(x: tileRect.midX - dw / 2, y: cy - dh / 2, width: dw, height: dh)

        ctx.saveGState()
        if pixelSize >= 32 {
            ctx.setShadow(
                offset: CGSize(width: 0, height: -s * 0.012),
                blur: s * 0.022,
                color: CGColor(red: spec.tone.bottom.0, green: spec.tone.bottom.1, blue: spec.tone.bottom.2, alpha: 0.22)
            )
        }
        tinted.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        ctx.restoreGState()
    }

    // Format badge pill (ZIP / 7Z / PNG / JPG / WEBP / HEIC / EXT / MAC / iOS)
    if let badge = spec.badgeText, showBadge {
        let pillH = tileRect.height * 0.255
        let pillW = tileRect.width * 0.78
        let pillRect = CGRect(
            x: tileRect.midX - pillW / 2,
            y: tileRect.minY + tileRect.height * 0.105,
            width: pillW,
            height: pillH
        )
        let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: pillH * 0.40, yRadius: pillH * 0.40)
        spec.tone.primaryNSColor.withAlphaComponent(0.14).setFill()
        pillPath.fill()
        spec.tone.primaryNSColor.withAlphaComponent(0.28).setStroke()
        pillPath.lineWidth = max(0.5, s * 0.009)
        pillPath.stroke()

        let fontSize = pillH * (badge.count >= 4 ? 0.63 : 0.71)
        let font = NSFont.systemFont(ofSize: fontSize, weight: .heavy)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: spec.tone.primaryNSColor,
        ]
        let textSize = (badge as NSString).size(withAttributes: attrs)
        let textPoint = NSPoint(
            x: pillRect.midX - textSize.width / 2,
            y: pillRect.midY - textSize.height / 2 - (pixelSize <= 32 ? 0.2 : 0.5)
        )
        (badge as NSString).draw(at: textPoint, withAttributes: attrs)
    }

    // Corner badge (trash / plus / expand)
    if let corner = spec.cornerSymbol, pixelSize >= 32 {
        let dotSize = tileRect.width * 0.34
        let dotRect = CGRect(
            x: tileRect.maxX - dotSize + s * 0.02,
            y: tileRect.maxY - dotSize + s * 0.02,
            width: dotSize,
            height: dotSize
        )
        let dotPath = NSBezierPath(ovalIn: dotRect)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 2, color: CGColor(gray: 0, alpha: 0.22))
        if corner.contains("trash") {
            NSColor(srgbRed: 0.92, green: 0.24, blue: 0.26, alpha: 1.0).setFill()
        } else {
            NSColor(srgbRed: 0.12, green: 0.72, blue: 0.40, alpha: 1.0).setFill()
        }
        dotPath.fill()
        ctx.restoreGState()

        NSColor.white.setStroke()
        dotPath.lineWidth = max(0.9, s * 0.016)
        dotPath.stroke()

        if let cSym = resolveSymbol(corner, fallback: nil, pointSize: dotSize * 0.50, weight: .bold) {
            let whiteSym = NSImage(size: cSym.size)
            whiteSym.lockFocus()
            NSColor.white.set()
            let r = NSRect(origin: .zero, size: cSym.size)
            cSym.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1.0)
            r.fill(using: .sourceAtop)
            whiteSym.unlockFocus()

            let maxD = dotSize * 0.56
            let sc = min(maxD / max(whiteSym.size.width, 1), maxD / max(whiteSym.size.height, 1))
            let dw = whiteSym.size.width * sc
            let dh = whiteSym.size.height * sc
            whiteSym.draw(
                in: NSRect(x: dotRect.midX - dw / 2, y: dotRect.midY - dh / 2, width: dw, height: dh),
                from: .zero, operation: .sourceOver, fraction: 1.0
            )
        }
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let root = FileManager.default.currentDirectoryPath
let uiDir = "\(root)/Righty/UIIcons"
let menuDir = "\(root)/RightyExt/MenuIcons"

var generated = 0
for spec in specs {
    if let d96 = renderWhiteGlassTile(spec: spec, pixelSize: 96) {
        try d96.write(to: URL(fileURLWithPath: "\(uiDir)/\(spec.uiName).png"))
    }
    if let m = spec.menuBase {
        if let d32 = renderWhiteGlassTile(spec: spec, pixelSize: 32) {
            try d32.write(to: URL(fileURLWithPath: "\(menuDir)/\(m)@2x.png"))
        }
        if let d16 = renderWhiteGlassTile(spec: spec, pixelSize: 16) {
            try d16.write(to: URL(fileURLWithPath: "\(menuDir)/\(m).png"))
        }
    }
    generated += 1
}

let fm = FileManager.default
try? fm.removeItem(atPath: "\(uiDir)/ui_tool_lockFile.png")
try? fm.copyItem(atPath: "\(uiDir)/ui_tool_toggleLock.png", toPath: "\(uiDir)/ui_tool_lockFile.png")

print("Generated \(generated) unified White-Tile Apple Glass icons (UI 96px + Menu 32px/16px).")

if let sheetIdx = CommandLine.arguments.firstIndex(of: "--sheet"),
   sheetIdx + 1 < CommandLine.arguments.count {
    let outSheet = CommandLine.arguments[sheetIdx + 1]
    let cols = 9
    let rows = Int(ceil(Double(specs.count) / Double(cols)))
    let cellW = 112, cellH = 128
    let sheetW = cols * cellW, sheetH = rows * cellH
    let sheetRep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: sheetW, pixelsHigh: sheetH,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sheetRep)
    NSColor(srgbRed: 0.11, green: 0.12, blue: 0.14, alpha: 1.0).setFill()
    NSRect(x: 0, y: 0, width: sheetW, height: sheetH).fill()
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 9.5, weight: .medium),
        .foregroundColor: NSColor.white.withAlphaComponent(0.86)
    ]
    for (idx, spec) in specs.enumerated() {
        let col = idx % cols
        let row = idx / cols
        let x = col * cellW
        let y = sheetH - (row + 1) * cellH
        if let img = NSImage(contentsOfFile: "\(uiDir)/\(spec.uiName).png") {
            img.draw(in: NSRect(x: x + 16, y: y + 32, width: 80, height: 80), from: .zero, operation: .sourceOver, fraction: 1.0)
        }
        let short = spec.uiName
            .replacingOccurrences(of: "ui_tool_", with: "")
            .replacingOccurrences(of: "ui_", with: "")
        (short as NSString).draw(at: NSPoint(x: x + 8, y: y + 10), withAttributes: attrs)
    }
    NSGraphicsContext.restoreGraphicsState()
    if let png = sheetRep.representation(using: .png, properties: [:]) {
        try png.write(to: URL(fileURLWithPath: outSheet))
        print("Contact sheet: \(outSheet)")
    }
}
