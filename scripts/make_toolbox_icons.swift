// 把 Gemini 生成的一批工具箱图标切到菜单（16/32px）和界面（96px）所需尺寸
// 用法：swift scripts/make_toolbox_icons.swift <原始图标目录> [预览输出目录]
// 源文件名必须等于工具箱条目的 key（不带 .png），例如 openVSCode.png、permanentDelete.png
import AppKit
import CoreGraphics

let fm = FileManager.default
let root = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
let args = CommandLine.arguments
guard args.count > 1 else {
    print("用法: swift scripts/make_toolbox_icons.swift <原始图标目录> [预览输出目录]")
    exit(1)
}
let sourceDir = URL(fileURLWithPath: args[1], isDirectory: true)
let files = try fm.contentsOfDirectory(at: sourceDir, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension.lowercased() == "png" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }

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

// 裁到内容范围，等比居中铺到目标画布的 92%
func renderIcon(_ source: CGImage, px: Int) -> Data {
    let bbox = topLeftAlphaBoundingBox(source)
    let cropped = source.cropping(to: bbox) ?? source
    let context = makeContext(px)
    let fill = CGFloat(px) * 0.92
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

let menuDir = root.appendingPathComponent("RightyExt/MenuIcons", isDirectory: true)
let uiDir = root.appendingPathComponent("Righty/UIIcons", isDirectory: true)
try fm.createDirectory(at: menuDir, withIntermediateDirectories: true)
try fm.createDirectory(at: uiDir, withIntermediateDirectories: true)

var generated: [(key: String, menu32: NSImage, menu16: Data)] = []
for file in files {
    let key = file.deletingPathExtension().lastPathComponent
    let source = loadImage(file)
    let data16 = renderIcon(source, px: 16)
    let data32 = renderIcon(source, px: 32)
    let data96 = renderIcon(source, px: 96)
    try data16.write(to: menuDir.appendingPathComponent("tool_\(key).png"))
    try data32.write(to: menuDir.appendingPathComponent("tool_\(key)@2x.png"))
    try data96.write(to: uiDir.appendingPathComponent("ui_tool_\(key).png"))
    generated.append((key, NSImage(data: data32)!, data16))
}

if args.count > 2, !generated.isEmpty {
    let previewDir = URL(fileURLWithPath: args[2], isDirectory: true)
    try? fm.createDirectory(at: previewDir, withIntermediateDirectories: true)
    let cell: CGFloat = 88
    let pad: CGFloat = 12
    let cols = 8
    let rows = (generated.count + cols - 1) / cols
    let width = Int(CGFloat(cols) * (cell + pad) + pad)
    let height = Int(CGFloat(rows) * (cell + 24 + pad) + pad)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
    NSColor(white: 0.96, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    for (i, item) in generated.enumerated() {
        let col = i % cols, row = i / cols
        let x = pad + CGFloat(col) * (cell + pad)
        let y = CGFloat(height) - pad - CGFloat(row + 1) * (cell + 24) - CGFloat(row) * pad
        let data96 = try Data(contentsOf: uiDir.appendingPathComponent("ui_tool_\(item.key).png"))
        NSImage(data: data96)!.draw(in: NSRect(x: x + 12, y: y + 26, width: 64, height: 64))
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11),
            .foregroundColor: NSColor.darkGray,
        ]
        (item.key as NSString).draw(in: NSRect(x: x, y: y + 4, width: cell, height: 18), withAttributes: attrs)
    }
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!
        .write(to: previewDir.appendingPathComponent("preview.png"))
}

print("generated \(generated.count) toolbox icons")
