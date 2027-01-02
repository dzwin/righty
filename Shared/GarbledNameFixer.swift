import Foundation

enum GarbledTargetEncoding: String, CaseIterable, Identifiable {
    case auto
    case gb18030
    case big5
    case shiftJIS
    case utf8

    var id: String { rawValue }

    func displayTitle(lang: AppLanguage) -> String {
        switch self {
        case .auto: return L10n.t("自动检测", "Auto", lang: lang)
        case .gb18030: return L10n.t("GB18030 / GBK（简体中文）", "GB18030 / GBK (Simplified Chinese)", lang: lang)
        case .big5: return L10n.t("Big5（繁体中文）", "Big5 (Traditional Chinese)", lang: lang)
        case .shiftJIS: return L10n.t("Shift-JIS（日文）", "Shift-JIS (Japanese)", lang: lang)
        case .utf8: return "UTF-8"
        }
    }
}

struct GarbledRenameProposal: Equatable, Identifiable {
    var id: String { originalURL.path }
    let originalURL: URL
    let originalName: String
    let proposedName: String
    let detectedEncoding: String
}

// 检测并修复 Windows 压缩包解压常见的文件名乱码（GB18030/GBK/Big5/Shift-JIS/UTF-8 被误按 Latin-1/MacRoman/CP1252 解码）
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

    static func propose(for urls: [URL], preferredEncoding: GarbledTargetEncoding = .auto) -> [GarbledRenameProposal] {
        var proposals: [GarbledRenameProposal] = []
        for url in urls {
            let name = url.lastPathComponent
            if let (fixed, label) = repairFilename(name, preferredEncoding: preferredEncoding), fixed != name {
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
        repairFilename(name, preferredEncoding: .auto)
    }

    static func repairFilename(_ name: String, preferredEncoding: GarbledTargetEncoding) -> (String, String)? {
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

        // 正常欧文重音文件名（如 Café_2026.txt / Résumé.pdf）仅有孤立拉丁重音字母，
        // 跳过以避免误拼；同时允许 Big5 尾字节落入 ASCII 0x40-0x7E（如 ≠pµe.docx -> 計畫.docx）与 Shift-JIS MacRoman 片假名（如 ÉJÉ^...）
        if preferredEncoding == .auto && !hasMojibakeSignal(normalized) {
            return nil
        }

        let sourceEncodings: [(name: String, enc: String.Encoding)] = [
            ("Latin-1", .isoLatin1),
            ("MacRoman", .macOSRoman),
            ("CP1252", .windowsCP1252),
        ]

        // 合法的多字节 UTF-8 位模式极具辨识度，在自动模式或显式 UTF-8 模式下优先判定（兼容中日韩及欧文重音 UTF-8 乱码）
        if preferredEncoding == .auto || preferredEncoding == .utf8 {
            for src in sourceEncodings {
                guard let rawBytes = normalized.data(using: src.enc, allowLossyConversion: false),
                      let decoded = String(data: rawBytes, encoding: .utf8),
                      decoded != normalized,
                      isValidFilenameCandidate(decoded),
                      isReadableUTF8Candidate(decoded, source: src.enc, original: normalized) else { continue }
                return (decoded, "\(src.name) → UTF-8")
            }
            if preferredEncoding == .utf8 {
                return nil
            }
        }

        // 自然欧文重音词（可含常见排版符号如 ™ © ® — • ¿）绝不进入双字节 CJK 误拼，避免 São_Paulo_Ação / Cœur_Œuvre 等多词文件被篡改
        if preferredEncoding == .auto && looksLikeNaturalEuropeanText(normalized) {
            return nil
        }

        let targetEncodings: [(kind: GarbledTargetEncoding, name: String, enc: String.Encoding)]
        switch preferredEncoding {
        case .auto:
            targetEncodings = [
                (.gb18030, "GB18030", gb18030Encoding),
                (.big5, "Big5", big5Encoding),
                (.shiftJIS, "Shift-JIS", shiftJISEncoding),
            ]
        case .gb18030:
            targetEncodings = [(.gb18030, "GB18030", gb18030Encoding)]
        case .big5:
            targetEncodings = [(.big5, "Big5", big5Encoding)]
        case .shiftJIS:
            targetEncodings = [(.shiftJIS, "Shift-JIS", shiftJISEncoding)]
        case .utf8:
            targetEncodings = []
        }

        var best: (text: String, label: String, score: Int)?
        for src in sourceEncodings {
            guard let rawBytes = normalized.data(using: src.enc, allowLossyConversion: false) else { continue }
            for dst in targetEncodings {
                guard let decoded = String(data: rawBytes, encoding: dst.enc),
                      decoded != normalized,
                      isValidFilenameCandidate(decoded) else { continue }
                let (cjkOrKana, score) = weightedScore(rawBytes: rawBytes, decoded: decoded, target: dst.kind)
                // 单独一个小假名（如 ÉÉ_Test.pdf -> ャ_Test.pdf）不可能是合法独立日文文件名
                if preferredEncoding == .auto && cjkOrKana == 1 && isOnlySmallKana(decoded) {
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

    // 结合字符类别与目标编码常用一级字区权重打分，让 Shift-JIS 假名/常用汉字与 Big5 常用繁体压过生僻 GB18030 扩展字
    private static func weightedScore(rawBytes: Data, decoded: String, target: GarbledTargetEncoding) -> (cjkOrKana: Int, score: Int) {
        let base = readabilityMetrics(decoded)
        guard base.cjkOrKana > 0 else { return (0, 0) }

        let bytes = [UInt8](rawBytes)
        var commonBonus = 0
        var rarePenalty = 0
        var i = 0
        while i < bytes.count {
            let b1 = bytes[i]
            if b1 < 0x80 {
                i += 1
                continue
            }
            if i + 1 >= bytes.count {
                rarePenalty += 1
                break
            }
            let b2 = bytes[i + 1]
            switch target {
            case .gb18030:
                // GB2312 一级常用汉字：0xB0A1...0xD7F9
                if (0xB0...0xD7).contains(b1) && (0xA1...0xFE).contains(b2) && !(b1 == 0xD7 && b2 >= 0xFA) {
                    commonBonus += 1
                } else if (0xA1...0xA9).contains(b1) && (0xA1...0xFE).contains(b2) {
                    // 全角标点不加减分
                } else if (0xD8...0xF7).contains(b1) && (0xA1...0xFE).contains(b2) {
                    rarePenalty += 1
                } else {
                    rarePenalty += 2
                }
            case .big5:
                // Big5 一级常用繁体字：0xA440...0xC67E
                let validTrail = (0x40...0x7E).contains(b2) || (0xA1...0xFE).contains(b2)
                if ((0xA4...0xC5).contains(b1) && validTrail) || (b1 == 0xC6 && (0x40...0x7E).contains(b2)) {
                    commonBonus += 1
                } else if (0xA1...0xA3).contains(b1) {
                    // 全角标点
                } else {
                    rarePenalty += 2
                }
            case .shiftJIS:
                // 平假名 (0x829F...0x82F1) 与片假名 (0x8340...0x8396) 是极强日文信号
                if (b1 == 0x82 && (0x9F...0xF1).contains(b2))
                    || (b1 == 0x83 && (0x40...0x96).contains(b2) && b2 != 0x7F) {
                    commonBonus += 2
                } else if ((0x88...0x97).contains(b1) && ((0x40...0x7E).contains(b2) || (0x80...0xFC).contains(b2)) && !(b1 == 0x88 && b2 < 0x9F))
                    || (b1 == 0x98 && (0x40...0x72).contains(b2)) {
                    // JIS X 0208 第一水准常用汉字
                    commonBonus += 1
                } else if (0x81...0x84).contains(b1) {
                    // 日文符号
                } else {
                    rarePenalty += 2
                }
            case .auto, .utf8:
                break
            }
            i += 2
        }

        let finalScore = base.score + commonBonus * 8 - rarePenalty * 6
        return (base.cjkOrKana, finalScore)
    }

    // 常见欧文/排版/数学符号：不应单独触发 Big5 ASCII 尾字节乱码启发式
    private static func isCommonTypographyOrMathSymbol(_ v: UInt32) -> Bool {
        switch v {
        case 0x00A1, 0x00A3, 0x00A5, 0x00A7, 0x00A9, 0x00AE, 0x00B0, 0x00B1,
             0x00B6, 0x00B7, 0x00BF, 0x00D7, 0x00F7,
             0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2020, 0x2021, 0x2022, 0x2026,
             0x20AC, 0x2122, 0x2260, 0x2264, 0x2265:
            return true
        default:
            return false
        }
    }

    private static func isLowercaseLatinAccented(_ v: UInt32) -> Bool {
        (0x00DF...0x00F6).contains(v) || (0x00F8...0x00FF).contains(v)
            || v == 0x0153 || v == 0x0161 || v == 0x017E
            || v == 0x00AA || v == 0x00BA
    }

    private static func isUppercaseLatinAccented(_ v: UInt32) -> Bool {
        (0x00C0...0x00D6).contains(v) || (0x00D8...0x00DE).contains(v)
            || v == 0x0152 || v == 0x0160 || v == 0x017D || v == 0x0178
    }

    private static func isLatinAccentedLetter(_ v: UInt32) -> Bool {
        isLowercaseLatinAccented(v) || isUppercaseLatinAccented(v)
    }

    private static func isASCIILetter(_ v: UInt32) -> Bool {
        (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v)
    }

    private static func isWordSeparator(_ v: UInt32) -> Bool {
        switch v {
        case 0x20, 0x2D, 0x2E, 0x5F, 0x28, 0x29, 0x5B, 0x5D, 0x27, 0x22, 0x2F,
             0x00A1, 0x00BF, 0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022:
            return true
        default:
            return false
        }
    }

    // 校验多字节 UTF-8 还原结果的可读性（支持中日韩 CJK/假名/韩文 Hangul、Emoji 及欧文重音/西里尔/希腊字母）
    private static func isReadableUTF8Candidate(_ text: String, source: String.Encoding, original: String) -> Bool {
        var cjkKanaHangul = 0
        var emojiCount = 0
        var latinAccented = 0
        var cyrillicOrGreek = 0
        var weird = 0

        for scalar in text.unicodeScalars {
            let v = scalar.value
            if v >= 0x20 && v < 0x7F {
                continue
            } else if (0x4E00...0x9FFF).contains(v)
                || (0x3400...0x4DBF).contains(v)
                || (0x3040...0x30FF).contains(v)
                || (0xAC00...0xD7AF).contains(v)
                || (0x3130...0x318F).contains(v) {
                cjkKanaHangul += 1
            } else if (0x1F300...0x1FAFF).contains(v)
                || (0x2600...0x27BF).contains(v) {
                emojiCount += 1
            } else if (0x3000...0x303F).contains(v)
                || (0xFF01...0xFF5E).contains(v)
                || isCommonTypographyOrMathSymbol(v)
                || v == 0xFE0F {
                continue
            } else if isLatinAccentedLetter(v)
                || (0x0100...0x024F).contains(v)
                || (0x1E00...0x1EFF).contains(v) {
                latinAccented += 1
            } else if (0x0400...0x04FF).contains(v) || (0x0370...0x03FF).contains(v) {
                cyrillicOrGreek += 1
            } else {
                weird += 1
            }
        }

        guard weird == 0 else { return false }
        if cjkKanaHangul > 0 || emojiCount > 0 { return true }
        // 避免正常 MacRoman 弯引号/破折号等排版符号误拼；但当原文本身含非自然排版字符（如 UTF-8 误解码特征 √ = 0xC3）时允许 MacRoman → UTF-8 还原
        if latinAccented > 0 || cyrillicOrGreek >= 2 {
            if source != .macOSRoman || !looksLikeNaturalEuropeanText(original) {
                return true
            }
        }
        return false
    }

    private static func isOnlySmallKana(_ text: String) -> Bool {
        let smallKana: Set<UInt32> = [
            0x3041, 0x3043, 0x3045, 0x3047, 0x3049, 0x3063, 0x3083, 0x3085, 0x3087, 0x308E,
            0x30A1, 0x30A3, 0x30A5, 0x30A7, 0x30A9, 0x30C3, 0x30E3, 0x30E5, 0x30E7, 0x30EE, 0x30F5, 0x30F6,
        ]
        var foundSmall = false
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v) { return false }
            if (0x3040...0x30FF).contains(v) {
                if smallKana.contains(v) {
                    foundSmall = true
                } else {
                    return false
                }
            }
        }
        return foundSmall
    }

    // 识别正常欧文单词与排版符号文件名（支持多词重音、Œ/œ、Š/š、Ž/ž、Ÿ、ª/º、¿/¡ 与 ™©®—•，避免正常欧文被双字节 CJK 误拼）
    private static func looksLikeNaturalEuropeanText(_ text: String) -> Bool {
        let stem = (text as NSString).deletingPathExtension
        let stemHasASCIILetter = stem.unicodeScalars.contains { isASCIILetter($0.value) }
        let scalars = Array(text.unicodeScalars)
        var nonASCIICount = 0
        var hasAdjacentASCIILetter = false

        // 检查按词分隔的连续字母段，避免全非 ASCII 的双字节乱码词（如 ÖÐÎÄ_test.txt -> 中文_test.txt 或 Š¿Žš_test.txt -> 漢字_test.txt）被误判为欧文
        var tokenNonASCII = 0
        var tokenASCII = 0
        var tokenAllUpper = true
        var tokenAllSameUpper = true
        var tokenHasExtendedLatin = false
        var tokenFirstNonASCII: UInt32?
        var hasValidShortUpperToken = false

        func validateCompletedToken() -> Bool {
            defer {
                tokenNonASCII = 0
                tokenASCII = 0
                tokenAllUpper = true
                tokenAllSameUpper = true
                tokenHasExtendedLatin = false
                tokenFirstNonASCII = nil
            }
            guard tokenNonASCII > 0 else { return true }
            if tokenASCII > 0 || tokenNonASCII == 1 {
                return true
            }
            // 允许 2 字符全大写重音词（如 ÉÉ / ŠŠ / ŽŽ / ŠŽ），或带 ASCII 词伴随的奇数 3 字符北欧大写缩写（如 ÆØÅ_Norsk）；
            // 拒绝纯高位字节双字节偶数字块（如 ÖÐÎÄ_test -> 中文_test、ÖÐ.txt -> 中.txt）
            if tokenAllUpper {
                if tokenNonASCII == 2 && (stemHasASCIILetter || tokenAllSameUpper || tokenHasExtendedLatin) {
                    if tokenAllSameUpper || tokenHasExtendedLatin {
                        hasValidShortUpperToken = true
                    }
                    return true
                }
                if tokenNonASCII == 3 && stemHasASCIILetter {
                    return true
                }
            }
            return false
        }

        for (i, s) in scalars.enumerated() {
            let v = s.value
            if isASCIILetter(v) {
                tokenASCII += 1
                tokenAllSameUpper = false
                if !(0x41...0x5A).contains(v) {
                    tokenAllUpper = false
                }
                continue
            }
            if v < 128 {
                if isWordSeparator(v) || (0x30...0x39).contains(v) {
                    if !validateCompletedToken() { return false }
                }
                continue
            }

            nonASCIICount += 1
            let prevV: UInt32? = i > 0 ? scalars[i - 1].value : nil
            let nextV: UInt32? = i + 1 < scalars.count ? scalars[i + 1].value : nil
            let prevASCII = prevV.map(isASCIILetter) ?? false
            let nextASCII = nextV.map(isASCIILetter) ?? false
            if prevASCII || nextASCII {
                hasAdjacentASCIILetter = true
            }

            // Shift-JIS 长音符号 'ー' (0x81 0x5B) 经 MacRoman 误解码的典型特征 'Å[' 绝不是自然欧文
            if v == 0x00C5 && nextV == 0x5B {
                return false
            }

            if isLowercaseLatinAccented(v) {
                tokenNonASCII += 1
                tokenAllUpper = false
                tokenAllSameUpper = false
                continue
            }
            if isUppercaseLatinAccented(v) {
                // 大写重音字母只允许出现在词首（后接字母）、独立单字词（如法语 _À_）或全大写欧文词内，
                // 排除 Shift-JIS MacRoman 片假名中反复穿插的词中 É
                let atWordStart = (prevV == nil) || isWordSeparator(prevV!)
                let nextIsSep = (nextV == nil) || isWordSeparator(nextV!)
                let nextIsLetter = nextV.map { isASCIILetter($0) || isLatinAccentedLetter($0) } ?? false
                let prevIsUpper = prevV.map { (0x41...0x5A).contains($0) || isUppercaseLatinAccented($0) } ?? false
                let nextIsUpperOrSep = nextV.map { (0x41...0x5A).contains($0) || isUppercaseLatinAccented($0) || isWordSeparator($0) } ?? true
                let standaloneUpperWord = atWordStart && nextIsSep && (v != 0x00C9 || stemHasASCIILetter)
                if (atWordStart && nextIsLetter) || standaloneUpperWord || (prevIsUpper && nextIsUpperOrSep) {
                    tokenNonASCII += 1
                    if v >= 0x0152 {
                        tokenHasExtendedLatin = true
                    }
                    if let first = tokenFirstNonASCII {
                        if first != v { tokenAllSameUpper = false }
                    } else {
                        tokenFirstNonASCII = v
                    }
                    continue
                }
                return false
            }
            if isCommonTypographyOrMathSymbol(v) {
                // ¿ / ¡ 仅允许出现在词首（排除 Shift-JIS CP1252 乱码中嵌在字母间的 Š¿Žš）
                if (v == 0x00BF || v == 0x00A1), let prevV, !isWordSeparator(prevV) {
                    return false
                }
                if isWordSeparator(v) {
                    if !validateCompletedToken() { return false }
                }
                continue
            }
            return false
        }
        if !validateCompletedToken() { return false }
        return nonASCIICount > 0 && (hasAdjacentASCIILetter || stemHasASCIILetter || hasValidShortUpperToken)
    }

    private static func hasMojibakeSignal(_ text: String) -> Bool {
        let scalars = Array(text.unicodeScalars)
        var prevNonASCII = false
        var nonASCIICount = 0
        var hasMojibakeNonLetterHighScalar = false
        var sjisMacRomanKatakanaPairs = 0
        var hasMidTokenMacRomanSjisLead = false
        var hasMacRomanSjisProlongedMark = false

        for (i, scalar) in scalars.enumerated() {
            let v = scalar.value
            let isNonASCII = v >= 128
            if isNonASCII {
                if prevNonASCII {
                    return true
                }
                nonASCIICount += 1
                if !isLatinAccentedLetter(v) && !isCommonTypographyOrMathSymbol(v) {
                    hasMojibakeNonLetterHighScalar = true
                }
                // Shift-JIS 片假名 (0x83 0x40..0x7E) 被 MacRoman 误解码为反复出现的 'É' (U+00C9) + ASCII 尾字节（如 ÉJÉ^ÉJÉiÉeÉXÉg）
                if v == 0x00C9, i + 1 < scalars.count {
                    let nextV = scalars[i + 1].value
                    if (0x40...0x7E).contains(nextV) {
                        sjisMacRomanKatakanaPairs += 1
                        if i > 0 && !isWordSeparator(scalars[i - 1].value) {
                            hasMidTokenMacRomanSjisLead = true
                        }
                    }
                }
                // Shift-JIS 片假名长音符号 'ー' (0x81 0x5B) 被 MacRoman 误解码为 'Å[' (U+00C5 + '[')
                if v == 0x00C5, i + 1 < scalars.count, scalars[i + 1].value == 0x5B {
                    hasMacRomanSjisProlongedMark = true
                    sjisMacRomanKatakanaPairs += 1
                }
            }
            prevNonASCII = isNonASCII
        }
        // 兼容 Big5 等尾字节落入 ASCII (0x40-0x7E) 的乱码（如 ≠pµe.docx -> 計畫.docx）与 Shift-JIS MacRoman 片假名乱码
        if sjisMacRomanKatakanaPairs >= 2 && (hasMidTokenMacRomanSjisLead || hasMacRomanSjisProlongedMark) {
            return true
        }
        return nonASCIICount >= 2 && hasMojibakeNonLetterHighScalar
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
        // 假名权重高于普通汉字，配合一级字区加分防止日文假名被 GB18030 生僻字抢分
        let score = cjkCount * 10 + kanaCount * 14 - weirdCount * 25
        return (total, score)
    }
}
