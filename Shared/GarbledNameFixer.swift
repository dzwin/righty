import Foundation

struct GarbledRenameProposal: Equatable, Identifiable {
    var id: String { originalURL.path }
    let originalURL: URL
    let originalName: String
    let proposedName: String
    let detectedEncoding: String
}

// 检测并修复 Windows 压缩包解压常见的文件名乱码（GB18030/GBK/Big5/Shift-JIS 被误按 Latin-1/MacRoman 解码）
enum GarbledNameFixer {
    private static let gb18030Encoding: String.Encoding = {
        let cf = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        return String.Encoding(rawValue: cf)
    }()

    private static let big5Encoding: String.Encoding = {
        let cf = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue))
        return String.Encoding(rawValue: cf)
    }()

    private static let shiftJISEncoding: String.Encoding = .shiftJIS

    static func propose(for urls: [URL]) -> [GarbledRenameProposal] {
        var proposals: [GarbledRenameProposal] = []
        for url in urls {
            let name = url.lastPathComponent
            if let (fixed, label) = repairFilename(name), fixed != name {
                proposals.append(GarbledRenameProposal(
                    originalURL: url,
                    originalName: name,
                    proposedName: fixed,
                    detectedEncoding: label
                ))
            }
        }
        return proposals
    }

    static func repairFilename(_ name: String) -> (String, String)? {
        guard !name.isEmpty else { return nil }
        // 统一先转为 NFC，兼容 macOS 文件系统以 NFD 拆分的拉丁重音乱码（如 A+U+0308）
        let normalized = name.precomposedStringWithCanonicalMapping
        // 纯 ASCII 文件名无需修复
        if normalized.unicodeScalars.allSatisfy({ $0.value < 128 }) {
            return nil
        }
        // 已包含清晰正常汉字且不含典型 Latin-1/MacRoman 乱码区字符时，视为正常文件名，避免误伤
        if containsNormalCJK(normalized) && !containsSuspiciousMojibakeChars(normalized) {
            return nil
        }

        // 正常欧文重音文件名（如 Café_2026.txt / Résumé.pdf）仅有孤立非 ASCII 字母，
        // 缺少连续高位字节对，跳过以避免被 GBK 双字节误拼成生僻汉字
        guard hasAdjacentNonASCIIScalars(normalized) else {
            return nil
        }

        let sourceEncodings: [(name: String, enc: String.Encoding)] = [
            ("Latin-1", .isoLatin1),
            ("MacRoman", .macOSRoman),
            ("CP1252", .windowsCP1252),
        ]
        // 合法的多字节 UTF-8 位模式极具辨识度，优先判定以免被 2 字节 GB18030 拆成更多乱码汉字抢分
        for src in sourceEncodings {
            guard let rawBytes = normalized.data(using: src.enc, allowLossyConversion: false),
                  let decoded = String(data: rawBytes, encoding: .utf8),
                  decoded != normalized,
                  isValidFilenameCandidate(decoded),
                  readabilityScore(decoded) > 0 else { continue }
            return (decoded, "\(src.name) → UTF-8")
        }

        let targetEncodings: [(name: String, enc: String.Encoding)] = [
            ("GB18030", gb18030Encoding),
            ("Big5", big5Encoding),
            ("Shift-JIS", shiftJISEncoding),
        ]

        let looksLikeEuropeanWord = looksLikeNaturalEuropeanWord(normalized)
        var best: (text: String, label: String, score: Int)?
        for src in sourceEncodings {
            guard let rawBytes = normalized.data(using: src.enc, allowLossyConversion: false) else { continue }
            for dst in targetEncodings {
                guard let decoded = String(data: rawBytes, encoding: dst.enc),
                      decoded != normalized,
                      isValidFilenameCandidate(decoded) else { continue }
                let (cjkOrKana, score) = readabilityMetrics(decoded)
                // 正常欧文单词中成对重音字母（如 Informação / créé / l’Égal）在双字节表下可能凑出单个生僻汉字
                if looksLikeEuropeanWord && cjkOrKana <= 1 {
                    continue
                }
                if score > 0, best == nil || score > best!.score {
                    best = (decoded, "\(src.name) → \(dst.name)", score)
                }
            }
        }
        guard let winner = best else { return nil }
        return (winner.text, winner.label)
    }

    // 识别正常欧文单词里的相邻重音字母或弯撇号+重音字母（紧挨 ASCII 字母且无乱码符号）
    private static func looksLikeNaturalEuropeanWord(_ text: String) -> Bool {
        let scalars = Array(text.unicodeScalars)
        var nonASCIICount = 0
        var hasAdjacentASCIILetter = false

        func isASCIILetter(_ v: UInt32) -> Bool {
            (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v)
        }

        func isLowercaseLatinAccented(_ v: UInt32) -> Bool {
            (0x00DF...0x00F6).contains(v) || (0x00F8...0x00FF).contains(v)
        }

        func isUppercaseLatinAccented(_ v: UInt32) -> Bool {
            (0x00C0...0x00D6).contains(v) || (0x00D8...0x00DE).contains(v)
        }

        for (i, s) in scalars.enumerated() where s.value >= 128 {
            nonASCIICount += 1
            let v = s.value
            let prevASCII = i > 0 && isASCIILetter(scalars[i - 1].value)
            let nextASCII = i + 1 < scalars.count && isASCIILetter(scalars[i + 1].value)
            if prevASCII || nextASCII {
                hasAdjacentASCIILetter = true
            }
            if isLowercaseLatinAccented(v) {
                continue
            }
            // 允许如 l’Égal 中的弯撇号 U+2019 与紧跟其后的大写重音字母
            if v == 0x2019 {
                continue
            }
            if isUppercaseLatinAccented(v), i > 0, scalars[i - 1].value == 0x2019 {
                continue
            }
            return false
        }
        return nonASCIICount > 0 && hasAdjacentASCIILetter
    }

    private static func hasAdjacentNonASCIIScalars(_ text: String) -> Bool {
        var prevNonASCII = false
        for scalar in text.unicodeScalars {
            let isNonASCII = scalar.value >= 128
            if isNonASCII && prevNonASCII {
                return true
            }
            prevNonASCII = isNonASCII
        }
        return false
    }

    private static func containsNormalCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            let v = scalar.value
            return (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v)
        }
    }

    private static func containsSuspiciousMojibakeChars(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            let v = scalar.value
            // Latin-1 Supplement (0x00A0-0x00FF) &常见 MacRoman 高位符号
            return (0x00A1...0x00FF).contains(v)
                || (0x0152...0x02DC).contains(v)
                || v == 0xFFFD
                || (0x2018...0x203A).contains(v)
                || (0x2200...0x2265).contains(v)
        }
    }

    private static func isValidFilenameCandidate(_ text: String) -> Bool {
        guard !text.isEmpty, !text.contains("\0"), !text.contains("/") else { return false }
        // 禁止控制字符与替代字符 U+FFFD
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if v < 0x20 || v == 0x7F || v == 0xFFFD { return false }
        }
        return true
    }

    private static func readabilityScore(_ text: String) -> Int {
        readabilityMetrics(text).score
    }

    private static func readabilityMetrics(_ text: String) -> (cjkOrKana: Int, score: Int) {
        var cjkCount = 0
        var kanaCount = 0
        var weirdCount = 0

        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) {
                cjkCount += 1
            } else if (0x3040...0x30FF).contains(v) {
                kanaCount += 1
            } else if (0x3000...0x303F).contains(v) || (0xFF01...0xFF5E).contains(v) {
                // 正常全角标点不加分也不扣分
                continue
            } else if v >= 0x20 && v < 0x7F {
                continue
            } else {
                // 包括半角片假名 (0xFF61...0xFF9F) 在内的异常字符强惩罚，避免 Shift-JIS 误判欧文
                weirdCount += 1
            }
        }

        let total = cjkCount + kanaCount
        guard total > 0 else { return (0, 0) }
        let score = cjkCount * 10 + kanaCount * 8 - weirdCount * 25
        return (total, score)
    }
}
