import Foundation

// 语义版本号比较（忽略前导 v / V 及构建元数据 +...，遵循 SemVer 预发布版本小于正式版规则）
enum VersionCompare {
    private struct SemVer {
        let core: [Int]
        let prerelease: [String]?
    }

    static func parse(_ raw: String) -> [Int] {
        parseSemVer(raw).core
    }

    private static func parseSemVer(_ raw: String) -> SemVer {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("v") || s.hasPrefix("V") {
            s.removeFirst()
        }
        if let plusIndex = s.firstIndex(of: "+") {
            s = String(s[..<plusIndex])
        }
        var prerelease: [String]?
        if let dashIndex = s.firstIndex(of: "-") {
            let preStr = String(s[s.index(after: dashIndex)...])
            let parts = preStr.split(separator: ".").map(String.init).filter { !$0.isEmpty }
            if !parts.isEmpty {
                prerelease = parts
            }
            s = String(s[..<dashIndex])
        }
        let coreParts = s.split(separator: ".").map { Int($0) ?? 0 }
        return SemVer(core: coreParts.isEmpty ? [0] : coreParts, prerelease: prerelease)
    }

    static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let a = parseSemVer(lhs)
        let b = parseSemVer(rhs)
        let count = max(a.core.count, b.core.count)
        for idx in 0..<count {
            let av = idx < a.core.count ? a.core[idx] : 0
            let bv = idx < b.core.count ? b.core[idx] : 0
            if av < bv { return .orderedAscending }
            if av > bv { return .orderedDescending }
        }
        switch (a.prerelease, b.prerelease) {
        case (nil, nil):
            return .orderedSame
        case (.some, nil):
            // 预发布版本始终小于对应的正式版（如 1.2.0-beta.1 < 1.2.0）
            return .orderedAscending
        case (nil, .some):
            return .orderedDescending
        case (.some(let ap), .some(let bp)):
            let preCount = min(ap.count, bp.count)
            for idx in 0..<preCount {
                let ai = ap[idx]
                let bi = bp[idx]
                if ai == bi { continue }
                switch (Int(ai), Int(bi)) {
                case (.some(let an), .some(let bn)):
                    if an == bn { continue }
                    return an < bn ? .orderedAscending : .orderedDescending
                case (.some, nil):
                    return .orderedAscending
                case (nil, .some):
                    return .orderedDescending
                case (nil, nil):
                    return ai < bi ? .orderedAscending : .orderedDescending
                }
            }
            if ap.count < bp.count { return .orderedAscending }
            if ap.count > bp.count { return .orderedDescending }
            return .orderedSame
        }
    }

    static let fallbackReleasePageURL = "https://github.com/dzwin/righty/releases"

    // 仅允许跳转到官方 HTTPS GitHub 仓库页面，拦截 file:// / smb:// / userinfo / .. / 编码斜杠与反斜杠路径遍历注入
    static func sanitizedReleaseURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowerRaw = trimmed.lowercased()
        guard !trimmed.contains("\\"),
              !lowerRaw.contains("%2f"),
              !lowerRaw.contains("%5c"),
              let parsed = URL(string: trimmed),
              parsed.scheme?.lowercased() == "https",
              parsed.host?.lowercased() == "github.com",
              parsed.user == nil,
              parsed.password == nil,
              parsed.port == nil,
              !parsed.pathComponents.contains(".."),
              parsed.standardized.path.lowercased().hasPrefix("/dzwin/righty/") else {
            return fallbackReleasePageURL
        }
        return parsed.absoluteString
    }
}
