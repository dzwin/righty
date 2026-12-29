import Foundation

// 语义版本号比较（忽略前导 v / V 以及预发布后缀）
enum VersionCompare {
    static func parse(_ raw: String) -> [Int] {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        if let dashIndex = s.firstIndex(of: "-") {
            s = String(s[..<dashIndex])
        }
        if let plusIndex = s.firstIndex(of: "+") {
            s = String(s[..<plusIndex])
        }
        let parts = s.split(separator: ".").map { Int($0) ?? 0 }
        return parts.isEmpty ? [0] : parts
    }

    static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let a = parse(lhs)
        let b = parse(rhs)
        let count = max(a.count, b.count)
        for idx in 0..<count {
            let av = idx < a.count ? a[idx] : 0
            let bv = idx < b.count ? b[idx] : 0
            if av < bv { return .orderedAscending }
            if av > bv { return .orderedDescending }
        }
        return .orderedSame
    }

    static let fallbackReleasePageURL = "https://github.com/dzwin/righty/releases"

    // 仅允许跳转到官方 HTTPS GitHub 仓库页面，拦截 file:// / smb:// 等恶意 Scheme 注入
    static func sanitizedReleaseURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = URL(string: trimmed),
              parsed.scheme?.lowercased() == "https",
              parsed.host?.lowercased() == "github.com",
              parsed.path.lowercased().hasPrefix("/dzwin/righty/") else {
            return fallbackReleasePageURL
        }
        return parsed.absoluteString
    }
}
