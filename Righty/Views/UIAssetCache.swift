import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 主界面资产缓存（图片、App 路径、外部命令检查）

final class UIAssetCache {
    static let shared = UIAssetCache()

    private let lock = NSLock()
    private var appURLCache: [String: URL?] = [:]
    private let fileIconCache = NSCache<NSString, NSImage>()
    private let extIconCache = NSCache<NSString, NSImage>()
    private let folderPreviewCache = NSCache<NSString, NSImage>()
    private let namedUIIconCache = NSCache<NSString, NSImage>()
    private let fileExistsCache = NSCache<NSString, NSNumber>()
    private var cachedHas7z: Bool?
    private var cachedHasCWEBP: Bool?

    private init() {
        fileIconCache.countLimit = 256
        extIconCache.countLimit = 128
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

    func evictFolderIconPreview(for imagePath: String) {
        folderPreviewCache.removeObject(forKey: imagePath as NSString)
    }

    func evictFileExists(forPath path: String) {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        fileExistsCache.removeObject(forKey: trimmed as NSString)
        fileIconCache.removeObject(forKey: trimmed as NSString)
    }

    // 后台预热图标和路径检查，完成后回调刷新界面
    func prewarmInBackground(config: RightyConfig, completion: (() -> Void)? = nil) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            _ = self.has7zTool()
            _ = self.hasCWEBPTool()
            for desc in ToolboxCatalog.descriptors {
                if desc.appBundleID != nil || desc.appName != nil {
                    _ = self.appURL(for: desc)
                }
                if let custom = desc.customMenuIcon {
                    _ = self.namedImage("ui_\(custom)")
                } else {
                    _ = self.namedImage("ui_tool_\(desc.key)")
                }
            }
            for dir in config.commonDirs + config.copyToDirs + config.moveToDirs {
                _ = self.fileExists(atPath: dir.path)
            }
            for icon in config.folderIcons {
                _ = self.folderIconPreview(for: icon.imagePath)
            }
            completion?()
        }
    }

    func has7zTool() -> Bool {
        lock.lock()
        if let v = cachedHas7z {
            lock.unlock()
            return v
        }
        lock.unlock()
        let v = AppModel.find7zTool() != nil
        lock.lock()
        cachedHas7z = v
        lock.unlock()
        return v
    }

    func hasCWEBPTool() -> Bool {
        lock.lock()
        if let v = cachedHasCWEBP {
            lock.unlock()
            return v
        }
        lock.unlock()
        let v = AppModel.findCWEBPTool() != nil
        lock.lock()
        cachedHasCWEBP = v
        lock.unlock()
        return v
    }

    func appURL(for descriptor: ToolboxDescriptor) -> URL? {
        lock.lock()
        if let cached = appURLCache[descriptor.key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let resolved = ToolboxCatalog.appURL(for: descriptor)
        lock.lock()
        appURLCache[descriptor.key] = resolved
        lock.unlock()
        return resolved
    }

    func fileExists(atPath path: String) -> Bool {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let key = trimmed as NSString
        if let cached = fileExistsCache.object(forKey: key) {
            return cached.boolValue
        }
        let exists = FileManager.default.fileExists(atPath: trimmed)
        fileExistsCache.setObject(NSNumber(value: exists), forKey: key)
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
            let url = URL(fileURLWithPath: imagePath)
            loaded = Self.downsampledThumbnail(at: url, maxPixel: 128) ?? NSImage(contentsOfFile: imagePath)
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
