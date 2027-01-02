import AppKit
import CoreGraphics
import Foundation
import ImageIO

// 图片与图标集转换服务

extension AppModel {
    func convertImages(to format: String, command: PendingCommand, snapshot: RightyConfig, taskID: UUID? = nil) {
        let lang = snapshot.language
        let sep = L10n.t("：", ": ", lang: lang)
        let images = selectedURLs(command).filter { ToolboxCatalog.isImageURL($0) }
        guard !images.isEmpty else {
            AppLog.write("图片转换: 没有选中的图片")
            return
        }
        if format == "webp" && Self.findCWEBPTool() == nil {
            let msg = L10n.t(
                "未检测到 cwebp 工具，请在终端执行：\nbrew install webp",
                "cwebp is not installed. Run in Terminal:\nbrew install webp",
                lang: lang
            )
            AppLog.write("图片转换失败: 未安装 cwebp")
            showErrorAlert(title: L10n.t("转为 webp 失败", "WebP Conversion Failed", lang: lang), message: msg)
            return
        }
        var failures: [String] = []
        var succeededCount = 0
        for (idx, source) in images.enumerated() {
            if Shell.isCancelled(taskID: taskID) { return }
            let parent = source.deletingLastPathComponent()
            let base = source.deletingPathExtension().lastPathComponent
            var activeOutput: URL?
            defer {
                if let activeOutput {
                    Shell.unregisterStagingURL(activeOutput, for: taskID)
                }
            }
            do {
                let output: URL
                switch format {
                case "webp":
                    output = uniqueURL(in: parent, name: base + ".webp", isDirectory: false)
                    activeOutput = output
                    Shell.registerStagingURL(output, for: taskID)
                    try convertWithCWEBP(source, destination: output, lang: lang, taskID: taskID)
                case "icns":
                    output = uniqueURL(in: parent, name: base + ".icns", isDirectory: false)
                    activeOutput = output
                    Shell.registerStagingURL(output, for: taskID)
                    try convertToICNS(source, destination: output, lang: lang, taskID: taskID)
                case "iconset":
                    output = uniqueURL(in: parent, name: base + ".iconset", isDirectory: true)
                    activeOutput = output
                    Shell.registerStagingURL(output, for: taskID)
                    try convertToMacIconset(source, destination: output, lang: lang, taskID: taskID)
                case "appiconset":
                    output = uniqueURL(in: parent, name: base + ".appiconset", isDirectory: true)
                    activeOutput = output
                    Shell.registerStagingURL(output, for: taskID)
                    try convertToIOSIconset(source, destination: output, lang: lang, taskID: taskID)
                default:
                    let ext = format == "jpg" ? "jpg" : format
                    let sipsFormat = format == "jpg" ? "jpeg" : format
                    output = uniqueURL(in: parent, name: base + "." + ext, isDirectory: false)
                    activeOutput = output
                    Shell.registerStagingURL(output, for: taskID)
                    try convertWithSips(source, format: sipsFormat, destination: output, lang: lang, taskID: taskID)
                }
                if Shell.isCancelled(taskID: taskID) {
                    Shell.removePathForcefully(output)
                    return
                }
                Shell.unregisterStagingURL(output, for: taskID)
                activeOutput = nil
                succeededCount += 1
                AppLog.write("图片转换: \(source.path) -> \(output.path)")
                if let taskID {
                    updateBackgroundTaskProgress(taskID, percent: Int(Double(idx + 1) / Double(images.count) * 100))
                }
            } catch {
                if let activeOutput {
                    Shell.unregisterStagingURL(activeOutput, for: taskID)
                    Shell.removePathForcefully(activeOutput)
                }
                if (error as NSError).code == 999 || Shell.isCancelled(taskID: taskID) {
                    return
                }
                AppLog.write("图片转换失败: \(source.path) \(error.localizedDescription)")
                failures.append("\(source.lastPathComponent)\(sep)\(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            let title: String
            if succeededCount > 0 {
                title = L10n.t(
                    "部分图片转换失败（成功 \(succeededCount) 项，失败 \(failures.count) 项）",
                    "Image Conversion Partially Failed (\(succeededCount) succeeded, \(failures.count) failed)",
                    lang: lang
                )
            } else {
                title = L10n.t("图片转换失败", "Image Conversion Failed", lang: lang)
            }
            showErrorAlert(title: title, message: failures.prefix(5).joined(separator: "\n"))
        } else {
            playCompletionSoundIfEnabled(snapshot: snapshot)
            showHUD(
                L10n.t("图片转换完成（\(images.count) 项）", "Converted \(images.count) image(s)", lang: lang),
                snapshot: snapshot
            )
        }
    }

    private func convertError(_ message: String) -> NSError {
        NSError(domain: "Righty", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    private func convertCancelledError(lang: AppLanguage) -> NSError {
        NSError(domain: "Righty", code: 999, userInfo: [NSLocalizedDescriptionKey: L10n.t("已取消", "Cancelled", lang: lang)])
    }

    static func findCWEBPTool() -> String? {
        ToolboxCatalog.findCWEBPTool()
    }

    private func convertWithSips(_ source: URL, format: String, destination: URL, pixelSize: Int? = nil, lang: AppLanguage, taskID: UUID? = nil) throws {
        var args = ["-s", "format", format]
        if format == "jpeg" {
            args += ["-s", "formatOptions", "90"]
        }
        if let pixelSize {
            args += ["-z", "\(pixelSize)", "\(pixelSize)"]
        }
        args += [source.path, "--out", destination.path]
        let result = Shell.run("/usr/bin/sips", args, timeout: 60, lang: lang, taskID: taskID)
        if result.cancelled || Shell.isCancelled(taskID: taskID) {
            try? FileManager.default.removeItem(at: destination)
            throw convertCancelledError(lang: lang)
        }
        guard result.status == 0, FileManager.default.fileExists(atPath: destination.path) else {
            try? FileManager.default.removeItem(at: destination)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            throw convertError(output.isEmpty ? L10n.t("sips 图片转换失败", "sips conversion failed", lang: lang) : output)
        }
    }

    private func convertWithCWEBP(_ source: URL, destination: URL, lang: AppLanguage, taskID: UUID? = nil) throws {
        guard let tool = Self.findCWEBPTool() else {
            throw convertError(L10n.t("未安装 cwebp 工具（brew install webp）", "cwebp not installed (brew install webp)", lang: lang))
        }
        // cwebp 仅直接支持 png/jpg/jpeg/tiff/webp；遇到 HEIC/GIF/BMP/ICNS 等格式先用系统 sips 转为临时 PNG
        let nativeSupported: Set<String> = ["png", "jpg", "jpeg", "tif", "tiff", "webp"]
        let ext = source.pathExtension.lowercased()
        var inputURL = source
        var tempPNG: URL?
        defer {
            if let tempPNG {
                Shell.unregisterStagingURL(tempPNG, for: taskID)
                try? FileManager.default.removeItem(at: tempPNG)
            }
        }
        if !nativeSupported.contains(ext) {
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent("righty-webp-\(UUID().uuidString).png")
            Shell.registerStagingURL(tmp, for: taskID)
            tempPNG = tmp
            try convertWithSips(source, format: "png", destination: tmp, lang: lang, taskID: taskID)
            inputURL = tmp
        }
        // 保留 EXIF 方向与 ICC 色彩配置文件，避免竖拍照片转为 WebP 后横向倒转或 P3 广色域发灰
        let result = Shell.run(tool, ["-q", "88", "-metadata", "all", inputURL.path, "-quiet", "-o", destination.path], timeout: 60, lang: lang, taskID: taskID)
        if result.cancelled || Shell.isCancelled(taskID: taskID) {
            try? FileManager.default.removeItem(at: destination)
            throw convertCancelledError(lang: lang)
        }
        guard result.status == 0, FileManager.default.fileExists(atPath: destination.path) else {
            try? FileManager.default.removeItem(at: destination)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            throw convertError(output.isEmpty ? L10n.t("cwebp 转换失败", "cwebp conversion failed", lang: lang) : output)
        }
    }

    // 限幅缩略图解码（单次解码最大 maxPixelSize 且自动修正 EXIF 方向，避免超大图/像素炸弹 OOM 与循环重复解码）
    private func decodeBoundedSourceImage(from source: URL, maxPixelSize: Int = 1024, lang: AppLanguage) throws -> CGImage {
        if let src = CGImageSourceCreateWithURL(source as CFURL, nil) {
            let count = CGImageSourceGetCount(src)
            var bestIndex = 0
            if count > 1 {
                // 多帧 .icns / 多页图选取像素面积最大的那一帧，避免误选 16x16 低清帧
                var bestArea = 0
                for idx in 0..<count {
                    if let props = CGImageSourceCopyPropertiesAtIndex(src, idx, nil) as? [CFString: Any],
                       let w = props[kCGImagePropertyPixelWidth] as? Int,
                       let h = props[kCGImagePropertyPixelHeight] as? Int {
                        let area = w * h
                        if area > bestArea {
                            bestArea = area
                            bestIndex = idx
                        }
                    }
                }
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            ]
            if let thumb = CGImageSourceCreateThumbnailAtIndex(src, bestIndex, options as CFDictionary) {
                return thumb
            }
        }
        if let nsImage = NSImage(contentsOf: source) {
            var proposed = NSRect(x: 0, y: 0, width: maxPixelSize, height: maxPixelSize)
            if let rep = nsImage.cgImage(forProposedRect: &proposed, context: nil, hints: nil) {
                return rep
            }
        }
        throw convertError(L10n.t("无法解码图片：\(source.lastPathComponent)", "Unable to decode image: \(source.lastPathComponent)", lang: lang))
    }

    // 用 CoreGraphics 按等比缩放居中绘制正方形 PNG；iOS 图标集使用不透明白底且剥离 Alpha 通道，防止 App Store ITMS-90717 拒审
    private func renderSquareCGImage(from cgImage: CGImage, pixelSize: Int, opaqueBackground: Bool = false, lang: AppLanguage) throws -> CGImage {
        let srcW = cgImage.width
        let srcH = cgImage.height
        let alphaInfo: CGImageAlphaInfo = opaqueBackground ? .noneSkipLast : .premultipliedLast
        guard srcW > 0, srcH > 0,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: pixelSize,
                  height: pixelSize,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: alphaInfo.rawValue
              ) else {
            throw convertError(L10n.t("无法创建图形渲染上下文", "Failed to create graphics context", lang: lang))
        }

        if opaqueBackground {
            ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 1]) ?? CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
        }

        ctx.interpolationQuality = .high
        let scale = CGFloat(pixelSize) / CGFloat(max(srcW, srcH))
        let drawW = CGFloat(srcW) * scale
        let drawH = CGFloat(srcH) * scale
        let drawX = (CGFloat(pixelSize) - drawW) / 2
        let drawY = (CGFloat(pixelSize) - drawH) / 2
        ctx.draw(cgImage, in: CGRect(x: drawX, y: drawY, width: drawW, height: drawH))

        guard let out = ctx.makeImage() else {
            throw convertError(L10n.t("缩放图标渲染失败", "Failed to render resized icon", lang: lang))
        }
        return out
    }

    private func writeAspectFitIconPNG(from baseImage: CGImage, to destination: URL, pixelSize: Int, opaqueBackground: Bool = false, lang: AppLanguage) throws {
        let cg = try renderSquareCGImage(from: baseImage, pixelSize: pixelSize, opaqueBackground: opaqueBackground, lang: lang)
        guard let dest = CGImageDestinationCreateWithURL(destination as CFURL, "public.png" as CFString, 1, nil) else {
            throw convertError(L10n.t("无法创建 PNG 输出文件", "Failed to create PNG destination", lang: lang))
        }
        CGImageDestinationAddImage(dest, cg, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw convertError(L10n.t("写入 PNG 失败：\(destination.lastPathComponent)", "Failed to write PNG: \(destination.lastPathComponent)", lang: lang))
        }
    }

    private func iconFiles() -> [(name: String, size: Int)] {
        [
            ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
        ]
    }

    private func writeIconset(_ source: URL, to directory: URL, lang: AppLanguage, taskID: UUID? = nil) throws {
        let fm = FileManager.default
        let baseImage = try decodeBoundedSourceImage(from: source, maxPixelSize: 1024, lang: lang)
        try fm.createDirectory(at: directory, withIntermediateDirectories: false)
        do {
            for entry in iconFiles() {
                if Shell.isCancelled(taskID: taskID) {
                    throw convertCancelledError(lang: lang)
                }
                try writeAspectFitIconPNG(from: baseImage, to: directory.appendingPathComponent(entry.name), pixelSize: entry.size, opaqueBackground: false, lang: lang)
            }
        } catch {
            try? fm.removeItem(at: directory)
            throw error
        }
    }

    private func convertToICNS(_ source: URL, destination: URL, lang: AppLanguage, taskID: UUID? = nil) throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("righty-\(UUID().uuidString).iconset", isDirectory: true)
        Shell.registerStagingURL(temp, for: taskID)
        defer {
            Shell.unregisterStagingURL(temp, for: taskID)
            try? fm.removeItem(at: temp)
        }
        try writeIconset(source, to: temp, lang: lang, taskID: taskID)
        let result = Shell.run("/usr/bin/iconutil", ["-c", "icns", temp.path, "-o", destination.path], timeout: 60, lang: lang, taskID: taskID)
        if result.cancelled || Shell.isCancelled(taskID: taskID) {
            try? fm.removeItem(at: destination)
            throw convertCancelledError(lang: lang)
        }
        guard result.status == 0, fm.fileExists(atPath: destination.path) else {
            try? fm.removeItem(at: destination)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            throw convertError(output.isEmpty ? L10n.t("iconutil 生成 ICNS 失败", "iconutil failed", lang: lang) : output)
        }
    }

    private func convertToMacIconset(_ source: URL, destination: URL, lang: AppLanguage, taskID: UUID? = nil) throws {
        try writeIconset(source, to: destination, lang: lang, taskID: taskID)
    }

    private func convertToIOSIconset(_ source: URL, destination: URL, lang: AppLanguage, taskID: UUID? = nil) throws {
        let fm = FileManager.default
        let baseImage = try decodeBoundedSourceImage(from: source, maxPixelSize: 1024, lang: lang)
        try fm.createDirectory(at: destination, withIntermediateDirectories: false)
        do {
            let specs: [(idiom: String, size: String, scale: String, px: Int)] = [
                ("iphone", "20x20", "2x", 40), ("iphone", "20x20", "3x", 60),
                ("iphone", "29x29", "2x", 58), ("iphone", "29x29", "3x", 87),
                ("iphone", "40x40", "2x", 80), ("iphone", "40x40", "3x", 120),
                ("iphone", "60x60", "2x", 120), ("iphone", "60x60", "3x", 180),
                ("ipad", "20x20", "1x", 20), ("ipad", "20x20", "2x", 40),
                ("ipad", "29x29", "1x", 29), ("ipad", "29x29", "2x", 58),
                ("ipad", "40x40", "1x", 40), ("ipad", "40x40", "2x", 80),
                ("ipad", "76x76", "1x", 76), ("ipad", "76x76", "2x", 152),
                ("ipad", "83.5x83.5", "2x", 167), ("ios-marketing", "1024x1024", "1x", 1024),
            ]
            let pixels = Set(specs.map(\.px)).sorted()
            for px in pixels {
                if Shell.isCancelled(taskID: taskID) {
                    throw convertCancelledError(lang: lang)
                }
                // iOS 图标必须为不透明 RGB PNG（无 Alpha 通道），防止 App Store ITMS-90717 拒绝
                try writeAspectFitIconPNG(from: baseImage, to: destination.appendingPathComponent("icon-\(px).png"), pixelSize: px, opaqueBackground: true, lang: lang)
            }
            let images: [[String: String]] = specs.map { spec in
                [
                    "idiom": spec.idiom,
                    "size": spec.size,
                    "scale": spec.scale,
                    "filename": "icon-\(spec.px).png",
                ]
            }
            let contents: [String: Any] = [
                "images": images,
                "info": ["author": "xcode", "version": 1],
            ]
            let data = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted])
            try data.write(to: destination.appendingPathComponent("Contents.json"))
        } catch {
            try? fm.removeItem(at: destination)
            throw error
        }
    }
}
