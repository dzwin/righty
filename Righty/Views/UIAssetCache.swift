import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 主界面资产缓存（图片、App 路径、外部命令检查）

final class UIAssetCache {
    static let shared = UIAssetCache()

    private final class TimedBoolEntry: NSObject {
        let value: Bool
        let timestamp: TimeInterval
        init(value: Bool, timestamp: TimeInterval) {
            self.value = value
            self.timestamp = timestamp
        }
    }

    private let lock = NSLock()
    private let dynamicCacheTTL: TimeInterval = 30
    private var appURLCache: [String: (url: URL?, ts: TimeInterval)] = [:]
    private let fileIconCache = NSCache<NSString, NSImage>()
    private let extIconCache = NSCache<NSString, NSImage>()
    private let rowIconCache = NSCache<NSString, NSImage>()
    private let folderPreviewCache = NSCache<NSString, NSImage>()
    private let namedUIIconCache = NSCache<NSString, NSImage>()
    private let fileExistsCache = NSCache<NSString, TimedBoolEntry>()
    private var cachedHas7z: (value: Bool, ts: TimeInterval)?
    private var cachedHasCWEBP: (value: Bool, ts: TimeInterval)?

    private init() {
        fileIconCache.countLimit = 256
        extIconCache.countLimit = 128
        rowIconCache.countLimit = 512
        folderPreviewCache.countLimit = 128
        namedUIIconCache.countLimit = 128
        fileExistsCache.countLimit = 512
    }

    // 清理可能随外部环境变化的缓存项
    func invalidateDynamicStatus() {
        lock.lock()
        appURLCache.removeAll()
        cachedHas7z = nil
        cachedHasCWEBP = nil
        lock.unlock()
        fileExistsCache.removeAllObjects()
        fileIconCache.removeAllObjects()
    }

    func clearDynamicCaches() {
        invalidateDynamicStatus()
    }

    func evictFolderIconPreview(for imagePath: String) {
        folderPreviewCache.removeObject(forKey: imagePath as NSString)
        let expanded = MenuModelBuilder.expandTildePath(imagePath)
        if expanded != imagePath {
            folderPreviewCache.removeObject(forKey: expanded as NSString)
        }
    }

    func evictFileExists(forPath path: String) {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let expanded = MenuModelBuilder.expandTildePath(trimmed)
        let keys = expanded == trimmed ? [trimmed] : [trimmed, expanded]
        for key in keys {
            fileExistsCache.removeObject(forKey: key as NSString)
            fileIconCache.removeObject(forKey: key as NSString)
            rowIconCache.removeObject(forKey: ("file:" + key) as NSString)
        }
    }

    // 后台预热图标和路径检查，完成后回调刷新界面
    func prewarmInBackground(config: RightyConfig, completion: (() -> Void)? = nil) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            _ = self.has7zTool()
            _ = self.hasCWEBPTool()
            for desc in ToolboxCatalog.descriptors {
                if desc.appBundleID != nil || desc.appName != nil,
                   let appURL = self.appURL(for: desc) {
                    _ = self.rowIcon(forFilePath: appURL.path)
                }
                if let custom = desc.customMenuIcon {
                    _ = self.rowNamedImage("ui_\(custom)")
                } else {
                    _ = self.rowNamedImage("ui_tool_\(desc.key)")
                }
            }
            for type in config.newFileTypes {
                _ = self.rowIcon(forExtension: type.ext)
            }
            for app in config.customOpenApps {
                _ = self.fileExists(atPath: app.appPath)
                _ = self.rowIcon(forFilePath: app.appPath)
            }
            for dir in config.commonDirs + config.copyToDirs + config.moveToDirs {
                let expanded = MenuModelBuilder.expandTildePath(dir.path)
                _ = self.fileExists(atPath: expanded)
                _ = self.rowIcon(forFilePath: expanded)
            }
            for icon in config.folderIcons {
                _ = self.folderIconPreview(for: icon.imagePath)
            }
            completion?()
        }
    }

    func has7zTool() -> Bool {
        let now = Date().timeIntervalSinceReferenceDate
        lock.lock()
        if let entry = cachedHas7z, now - entry.ts < dynamicCacheTTL {
            lock.unlock()
            return entry.value
        }
        lock.unlock()
        let v = AppModel.find7zTool() != nil
        lock.lock()
        cachedHas7z = (v, now)
        lock.unlock()
        return v
    }

    func hasCWEBPTool() -> Bool {
        let now = Date().timeIntervalSinceReferenceDate
        lock.lock()
        if let entry = cachedHasCWEBP, now - entry.ts < dynamicCacheTTL {
            lock.unlock()
            return entry.value
        }
        lock.unlock()
        let v = AppModel.findCWEBPTool() != nil
        lock.lock()
        cachedHasCWEBP = (v, now)
        lock.unlock()
        return v
    }

    func appURL(for descriptor: ToolboxDescriptor) -> URL? {
        let now = Date().timeIntervalSinceReferenceDate
        lock.lock()
        if let cached = appURLCache[descriptor.key], now - cached.ts < dynamicCacheTTL {
            lock.unlock()
            return cached.url
        }
        lock.unlock()

        let resolved = ToolboxCatalog.appURL(for: descriptor)
        lock.lock()
        appURLCache[descriptor.key] = (resolved, now)
        lock.unlock()
        return resolved
    }

    func fileExists(atPath path: String) -> Bool {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let now = Date().timeIntervalSinceReferenceDate
        let key = trimmed as NSString
        if let cached = fileExistsCache.object(forKey: key), now - cached.timestamp < dynamicCacheTTL {
            return cached.value
        }
        let exists = FileManager.default.fileExists(atPath: trimmed)
        fileExistsCache.setObject(TimedBoolEntry(value: exists, timestamp: now), forKey: key)
        return exists
    }

    func icon(forFilePath path: String) -> NSImage {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = trimmed as NSString
        if let cached = fileIconCache.object(forKey: key) {
            return cached
        }
        let img = NSWorkspace.shared.icon(forFile: trimmed)
        fileIconCache.setObject(img, forKey: key)
        return img
    }

    func icon(forExtension ext: String) -> NSImage {
        let key = NewFileType.normalizeExt(ext).lowercased() as NSString
        if let cached = extIconCache.object(forKey: key) {
            return cached
        }
        let type = UTType(filenameExtension: key as String) ?? .data
        let img = NSWorkspace.shared.icon(for: type)
        extIconCache.setObject(img, forKey: key)
        return img
    }

    // 预烘焙 56x56px（28pt @2x）单帧位图，滚动时避免主线程实时缩放 1024px 图标
    private static func rasterizeRowIcon(_ source: NSImage, pixelSize: Int = 56) -> NSImage {
        var proposed = NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize)
        guard let cg = source.cgImage(forProposedRect: &proposed, context: nil, hints: nil),
              cg.width > 0, cg.height > 0,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: pixelSize,
                  height: pixelSize,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return source
        }
        ctx.interpolationQuality = .high
        let scale = CGFloat(pixelSize) / CGFloat(max(cg.width, cg.height))
        let drawW = CGFloat(cg.width) * scale
        let drawH = CGFloat(cg.height) * scale
        ctx.draw(cg, in: CGRect(x: (CGFloat(pixelSize) - drawW) / 2, y: (CGFloat(pixelSize) - drawH) / 2, width: drawW, height: drawH))
        guard let baked = ctx.makeImage() else { return source }
        return NSImage(cgImage: baked, size: NSSize(width: CGFloat(pixelSize) / 2, height: CGFloat(pixelSize) / 2))
    }

    func rowIcon(forFilePath path: String) -> NSImage {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = ("file:" + trimmed) as NSString
        if let cached = rowIconCache.object(forKey: key) {
            return cached
        }
        let baked = Self.rasterizeRowIcon(icon(forFilePath: trimmed))
        rowIconCache.setObject(baked, forKey: key)
        return baked
    }

    func rowIcon(forExtension ext: String) -> NSImage {
        let normalized = NewFileType.normalizeExt(ext).lowercased()
        let key = ("ext:" + normalized) as NSString
        if let cached = rowIconCache.object(forKey: key) {
            return cached
        }
        let baked = Self.rasterizeRowIcon(icon(forExtension: normalized))
        rowIconCache.setObject(baked, forKey: key)
        return baked
    }

    func rowNamedImage(_ name: String) -> NSImage? {
        let key = ("named:" + name) as NSString
        if let cached = rowIconCache.object(forKey: key) {
            return cached
        }
        guard let raw = namedImage(name) else { return nil }
        let baked = Self.rasterizeRowIcon(raw)
        rowIconCache.setObject(baked, forKey: key)
        return baked
    }

    // 直接按 Bundle 资源 URL 读取 PNG，避免在后台线程触碰 NSImage(named:)
    func namedImage(_ name: String) -> NSImage? {
        let key = name as NSString
        if let cached = namedUIIconCache.object(forKey: key) {
            return cached
        }
        let loaded: NSImage?
        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let data = try? Data(contentsOf: url) {
            loaded = NSImage(data: data)
        } else if Thread.isMainThread {
            loaded = NSImage(named: name)
        } else {
            loaded = nil
        }
        if let loaded {
            namedUIIconCache.setObject(loaded, forKey: key)
        }
        return loaded
    }

    func folderIconPreview(for imagePath: String) -> NSImage? {
        let key = imagePath as NSString
        if let cached = folderPreviewCache.object(forKey: key) {
            return cached
        }

        let loaded: NSImage?
        if imagePath.hasPrefix("builtin:") {
            let iconKey = String(imagePath.dropFirst("builtin:".count))
            if let url = Bundle.main.resourceURL?
                .appendingPathComponent("FolderIcons", isDirectory: true)
                .appendingPathComponent("\(iconKey).png") {
                loaded = Self.downsampledThumbnail(at: url, maxPixel: 128) ?? NSImage(contentsOf: url)
            } else {
                loaded = nil
            }
        } else {
            let expanded = MenuModelBuilder.expandTildePath(imagePath)
            let url = URL(fileURLWithPath: expanded)
            loaded = Self.downsampledThumbnail(at: url, maxPixel: 128) ?? NSImage(contentsOfFile: expanded)
        }

        if let loaded {
            folderPreviewCache.setObject(loaded, forKey: key)
        }
        return loaded
    }

    // 画廊展示只需要 128px 缩略图，按需降采样减少内存占用
    private static func downsampledThumbnail(at url: URL, maxPixel: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: CGFloat(maxPixel) / 2, height: CGFloat(maxPixel) / 2))
    }
}
