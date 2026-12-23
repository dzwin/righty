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
        // 纯 ASCII 文件名无需修复
        if name.unicodeScalars.allSatisfy({ $0.value < 128 }) {
            return nil
        }
        // 已包含清晰正常汉字且不含典型 Latin-1/MacRoman 乱码区字符时，视为正常文件名，避免误伤
        if containsNormalCJK(name) && !containsSuspiciousMojibakeChars(name) {
            return nil
        }

        // 正常欧文重音文件名（如 Café_2026.txt / Résumé.pdf）仅有孤立非 ASCII 字母，
        // 缺少连续高位字节对，跳过以避免被 GBK 双字节误拼成生僻汉字
        guard hasAdjacentNonASCIIScalars(name) else {
            return nil
        }

        let sourceEncodings: [(name: String, enc: String.Encoding)] = [
            ("Latin-1", .isoLatin1),
            ("MacRoman", .macOSRoman),
            ("CP1252", .windowsCP1252),
        ]
        // 合法的多字节 UTF-8 位模式极具辨识度，优先判定以免被 2 字节 GB18030 拆成更多乱码汉字抢分
        for src in sourceEncodings {
            guard let rawBytes = name.data(using: src.enc, allowLossyConversion: false),
                  let decoded = String(data: rawBytes, encoding: .utf8),
                  decoded != name,
                  isValidFilenameCandidate(decoded),
                  readabilityScore(decoded) > 0 else { continue }
            return (decoded, "\(src.name) → UTF-8")
        }

        let targetEncodings: [(name: String, enc: String.Encoding)] = [
            ("GB18030", gb18030Encoding),
            ("Big5", big5Encoding),
            ("Shift-JIS", shiftJISEncoding),
        ]

        var best: (text: String, label: String, score: Int)?
        for src in sourceEncodings {
            guard let rawBytes = name.data(using: src.enc, allowLossyConversion: false) else { continue }
            for dst in targetEncodings {
                guard let decoded = String(data: rawBytes, encoding: dst.enc),
                      decoded != name,
                      isValidFilenameCandidate(decoded) else { continue }
                let score = readabilityScore(decoded)
                if score > 0, best == nil || score > best!.score {
                    best = (decoded, "\(src.name) → \(dst.name)", score)
                }
            }
        }
        guard let winner = best else { return nil }
        return (winner.text, winner.label)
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
        var cjkCount = 0
        var kanaCount = 0
        var asciiSafe = 0
        var weirdCount = 0

        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) {
                cjkCount += 1
            } else if (0x3040...0x30FF).contains(v) {
                kanaCount += 1
            } else if (0x3000...0x303F).contains(v) || (0xFF00...0xFFEF).contains(v) {
                asciiSafe += 1
            } else if v >= 0x20 && v < 0x7F {
                asciiSafe += 1
            } else {
                weirdCount += 1
            }
        }

        // 必须显著出现中文或日文假名，且怪异字符极少
        guard cjkCount + kanaCount > 0 else { return 0 }
        let score = cjkCount * 10 + kanaCount * 8 + asciiSafe - weirdCount * 25
        return score
    }
}
