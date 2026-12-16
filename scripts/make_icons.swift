// 把原始图标切成菜单图标（16/32/96px）和 AppIcon.icns
// 用法：swift scripts/make_icons.swift <原始图标目录> [预览输出目录]
import AppKit
import CoreGraphics

let fm = FileManager.default
let root = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
let args = CommandLine.arguments
guard args.count > 1 else {
    print("用法: swift scripts/make_icons.swift <原始图标目录> [预览输出目录]")
    exit(1)
}
let sourceDir = URL(fileURLWithPath: args[1], isDirectory: true)

// 源文件名 -> 输出名
let menuSources: [(source: String, name: String)] = [
    ("icon_new_file.png", "new_file"),
    ("icon_common_dir.png", "common_dir"),
    ("icon_copy_path.png", "copy_path"),
    ("icon_add_common.png", "add_common"),
    ("icon_show_hidden.png", "show_hidden"),
    ("icon_hide_hidden.png", "hide_hidden"),
    ("icon_terminal.png", "terminal"),
]

func loadImage(_ url: URL) -> CGImage {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        fatalError("无法读取图片：\(url.path)")
    }
    return image
}

func makeContext(_ size: Int) -> CGContext {
    let context = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.interpolationQuality = .high
    return context
}

// 算非透明区域的包围盒，每 2 像素采样一次
func topLeftAlphaBoundingBox(_ image: CGImage, threshold: UInt8 = 20) -> CGRect {
    let width = image.width
    let height = image.height
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let context = CGContext(
        data: &pixels,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

    // CGContext 原点在左下，换成左上
    var minX = width, minY = height, maxX = 0, maxY = 0
    for row in stride(from: 0, to: height, by: 2) {
        for x in stride(from: 0, to: width, by: 2) {
            if pixels[(row * width + x) * 4 + 3] > threshold {
                let y = height - 1 - row
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
    }
    guard maxX > minX, maxY > minY else {
        return CGRect(x: 0, y: 0, width: width, height: height)
    }
    return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
}

func pngData(_ image: CGImage) -> Data {
    NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
}

// 裁到内容范围，等比缩放到目标尺寸，居中
func renderMenuIcon(_ source: CGImage, px: Int) -> Data {
    let bbox = topLeftAlphaBoundingBox(source)
    let cropped = source.cropping(to: bbox) ?? source
    let context = makeContext(px)
    let fill = CGFloat(px) * 0.94
    let scale = fill / CGFloat(max(cropped.width, cropped.height))
    let drawWidth = CGFloat(cropped.width) * scale
    let drawHeight = CGFloat(cropped.height) * scale
    context.draw(
        cropped,
        in: CGRect(
            x: (CGFloat(px) - drawWidth) / 2,
            y: (CGFloat(px) - drawHeight) / 2,
            width: drawWidth,
            height: drawHeight
        )
    )
    return pngData(context.makeImage()!)
}

// App 图标：裁到内容范围，缩到 macOS 图标网格的 80% 居中
func renderAppIcon(_ source: CGImage, px: Int) -> Data {
    let bbox = topLeftAlphaBoundingBox(source)
    let cropped = source.cropping(to: bbox) ?? source
    let context = makeContext(px)
    let fill = CGFloat(px) * 0.805
    let scale = fill / CGFloat(max(cropped.width, cropped.height))
    let drawWidth = CGFloat(cropped.width) * scale
    let drawHeight = CGFloat(cropped.height) * scale
    context.draw(
        cropped,
        in: CGRect(
            x: (CGFloat(px) - drawWidth) / 2,
            y: (CGFloat(px) - drawHeight) / 2,
            width: drawWidth,
            height: drawHeight
        )
    )
    return pngData(context.makeImage()!)
}

// MARK: - 生成菜单图标

let iconsetDir = root.appendingPathComponent("RightyExt/MenuIcons", isDirectory: true)
try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)
// 界面里用的 96px 图标
let uiIconsDir = root.appendingPathComponent("Righty/UIIcons", isDirectory: true)
try fm.createDirectory(at: uiIconsDir, withIntermediateDirectories: true)
var menuImages: [(name: String, image: NSImage)] = []

for entry in menuSources {
    let source = loadImage(sourceDir.appendingPathComponent(entry.source))
    let data1x = renderMenuIcon(source, px: 16)
    let data2x = renderMenuIcon(source, px: 32)
    try data1x.write(to: iconsetDir.appendingPathComponent("\(entry.name).png"))
    try data2x.write(to: iconsetDir.appendingPathComponent("\(entry.name)@2x.png"))
    let dataUI = renderMenuIcon(source, px: 96)
    try dataUI.write(to: uiIconsDir.appendingPathComponent("ui_\(entry.name).png"))
    menuImages.append((entry.name, NSImage(data: data2x)!))
}

// MARK: - 生成 AppIcon.icns

let appSource = loadImage(sourceDir.appendingPathComponent("app_icon.png"))
let tmpDir = fm.temporaryDirectory.appendingPathComponent("righty-iconset-\(UUID().uuidString)")
let iconset = tmpDir.appendingPathComponent("AppIcon.iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
let entries: [(name: String, px: Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for entry in entries {
    try renderAppIcon(appSource, px: entry.px).write(to: iconset.appendingPathComponent("\(entry.name).png"))
}
let icnsURL = root.appendingPathComponent("Righty/AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", icnsURL.path]
try iconutil.run()
iconutil.waitUntilExit()
try? fm.removeItem(at: tmpDir)
guard iconutil.terminationStatus == 0 else {
    fputs("iconutil 失败\n", stderr)
    exit(1)
}

// MARK: - 预览

if args.count > 2 {
    let previewDir = URL(fileURLWithPath: args[2], isDirectory: true)
    try? fm.createDirectory(at: previewDir, withIntermediateDirectories: true)
    try renderAppIcon(appSource, px: 512).write(to: previewDir.appendingPathComponent("appicon.png"))

    let cell: CGFloat = 72
    let pad: CGFloat = 14
    let appBlockW: CGFloat = 220
    let width = Int(appBlockW + pad + cell * CGFloat(menuImages.count) + pad)
    let height = 250
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!

    // 左边放 App 图标
    NSColor(white: 0.95, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: appBlockW, height: CGFloat(height)).fill()
    let appPreview = NSImage(data: renderAppIcon(appSource, px: 256))!
    appPreview.draw(in: NSRect(x: (appBlockW - 200) / 2, y: 60, width: 200, height: 200))

    // 右边分别看浅色和深色背景下的菜单图标
    let rightX = appBlockW
    let midY = CGFloat(height) / 2
    NSColor(white: 0.96, alpha: 1).setFill()
    NSRect(x: rightX, y: midY, width: CGFloat(width) - rightX, height: midY).fill()
    NSColor(red: 0.13, green: 0.13, blue: 0.15, alpha: 1).setFill()
    NSRect(x: rightX, y: 0, width: CGFloat(width) - rightX, height: midY).fill()

    for (i, item) in menuImages.enumerated() {
        let x = rightX + pad + CGFloat(i) * cell
        let img32 = item.image
        // 浅色背景
        img32.draw(in: NSRect(x: x, y: midY + 32, width: 32, height: 32))
        let data16 = try Data(contentsOf: iconsetDir.appendingPathComponent("\(item.name).png"))
        NSImage(data: data16)!.draw(in: NSRect(x: x + 8, y: midY + 8, width: 16, height: 16))
        // 深色背景
        img32.draw(in: NSRect(x: x, y: 32, width: 32, height: 32))
        if let rep16 = NSBitmapImageRep(data: data16), let cg16 = rep16.cgImage {
            NSGraphicsContext.current?.imageInterpolation = .none
            NSImage(cgImage: cg16, size: NSSize(width: 16, height: 16))
                .draw(in: NSRect(x: x, y: 96, width: 64, height: 64), from: .zero, operation: .sourceOver, fraction: 1)
            NSGraphicsContext.current?.imageInterpolation = .high
        }
    }
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!
        .write(to: previewDir.appendingPathComponent("preview.png"))
}

print("icons generated")
