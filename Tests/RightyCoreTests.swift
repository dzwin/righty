import AppKit
import Foundation

// 核心逻辑与安全回归测试，直接用 scripts/run_tests.sh 编译运行

@main
struct RightyCoreTests {
    private static var passed = 0
    private static var failed = 0

    static func main() {
        print("Running RightyCoreTests...\n")

        run("Config decoding and migration") { try testConfigDecodingAndMigration() }
        run("ToolboxCatalog archive helpers") { try testToolboxCatalogArchiveHelpers() }
        run("GarbledNameFixer GBK repair") { try testGarbledNameFixer() }
        run("MenuModelBuilder blacklist, folding and titles") { try testMenuModelBuilder() }
        run("Shell.run timeout and large pipe drain") { try testShellRunnerTimeoutAndPipeDrain() }
        run("AppleScriptRunner argv escaping") { try testAppleScriptInjectionSafety() }
        run("CutClipboardStore abandoned hidden reclaim") { try testCutClipboardReclaim() }
        run("ArchiveSecurity symlink boundary checks") { try testArchiveSecurityValidation() }
        run("ConfigStore dangling symlink lstat and home dir") { try testDanglingSymlinkAndHomeDir() }
        run("Shell.run closes stdin") { try testShellClosesStdin() }
        run("ArchiveSecurity symlinked staging root") { try testArchiveSecuritySymlinkedRoot() }
        run("GarbledNameFixer UTF-8 repair and European filenames") { try testGarbledNameFixerEdgeCases() }
        run("CutClipboardStore conditional clear and stale cleanup") { try testCutClipboardConditionalClear() }
        run("MenuModelBuilder uniqueURL, tilde expansion and batch blacklist") { try testUniqueURLAndBatchBlacklist() }
        run("Shell.run caps huge output without deadlock") { try testShellOutputCap() }
        run("AppLog.summarize compacts long path lists") { try testAppLogSummarize() }
        run("GarbledNameFixer NFD mojibake and adjacent European accents") { try testGarbledNameFixerNFDAndEuropeanWords() }
        run("Shell.run preserves truncated UTF-8, invalid bytes and large stdin") { try testShellUTF8AndLargeStdin() }
        run("MenuModelBuilder symlink folder guard, tilde blacklist and lstat lock") { try testMenuModelSymlinkAndTildeRules() }
        run("CutClipboardStore cleans missing paths and Config deduplicates blacklist") { try testCutMissingCleanupAndBlacklistDedup() }
        run("MenuModelBuilder protected critical path vs symlink shortcuts") { try testProtectedCriticalPathVsSymlinks() }
        run("MenuModelBuilder normalizedPath, trailing-slash symlink blacklist and transfer guard") { try testNormalizedPathBlacklistAndTransferGuard() }
        run("Shell.runToFile stream decompression, failure cleanup and timeout") { try testShellRunToFileDecompressionAndCleanup() }
        run("L10n bilingual names and dynamic titles") { try testLocalizationAndDynamicTitles() }
        run("RightyConfig defaults, legacy decode and import validation") { try testConfigDefaultsAndImportValidation() }
        run("VersionCompare semantic comparison") { try testVersionCompare() }
        run("FileHash streaming SHA-256 and MD5") { try testFileHashStreaming() }
        run("ToolboxCatalog.isImageURL rejects SVG and accepts raster formats") { try testImageURLFiltering() }
        run("English localization for errors, security and helpers") { try testEnglishErrorAndHelperLocalization() }
        run("ToolboxCatalog completeness for English names and icon assets") { try testToolboxDescriptorCompleteness() }
        run("Legacy config ignores removed glass keys") { try testLegacyGlassKeysIgnored() }
        run("MenuModelBuilder prioritizeInstalledApps stable ordering") { try testPrioritizeInstalledAppsOrdering() }
        run("MenuModelBuilder context-aware menu filtering") { try testContextAwareMenuFiltering() }
        run("Shell cancellation and progress percentage parsing") { try testShellCancellationAndProgressParsing() }
        run("Shell staging registry and quit cleanup") { try testStagingRegistryAndQuitCleanup() }
        run("Shell.drainPipe real-time streaming and 7zz banner percent parsing") { try testShellStreamingAndBannerPercentParsing() }
        run("BackgroundTaskQueue concurrency, queued visibility, cancel and cancelAll") { try testBackgroundTaskQueueConcurrencyAndCancel() }
        run("NewFileType.normalizeExt security and MenuModelBuilder.folderNameFromFileName") { try testNormalizeExtAndFolderName() }
        run("CutClipboardStore hiddenPaths subset preservation and legacy decode") { try testCutHiddenPathsSubsetAndLegacyDecode() }
        run("End-to-end archive pack, extract, password and security matrix") { try testEndToEndArchiveMatrix() }
        run("End-to-end image and icon conversion toolchain matrix") { try testEndToEndImageConversionMatrix() }
        run("Bundled assets, templates and FileWithExtension consistency") { try testBundledAssetsAndExtensionConsistency() }
        run("Missing CLI hiding, SendTo sync, template restore and direct lpr guard") { try testUXFixesAndSafetyGuards() }
        run("Security hardening: single-root unwrap, chmod, cut race, URL whitelist, pipe close") { try testSecurityHardeningAndConcurrencyFixes() }
        run("MenuModelBuilder Trash suppression, read-only filtering and virtual container") { try testMenuTrashReadOnlyAndVirtualContainer() }
        run("MenuModelBuilder isFolderLikeEntry, Folder Icon scoping and Paste cut guard") { try testMenuFolderLikeIconScopingAndPasteGuard() }
        run("MenuModelBuilder isOnExternalVolume secondary internal volume and middle truncation") { try testExternalVolumeAndMiddleTruncation() }
        run("ToolboxCatalog CUPS-safe direct lpr allowlist and terminal open mode support") { try testDirectLprAllowlistAndTerminalOpenMode() }
        run("GarbledNameFixer Japanese Shift-JIS and Traditional Chinese Big5 repair") { try testGarbledNameFixerShiftJISAndBig5() }
        run("Shell.parseLastPercentage ignores filename percents while tracking real progress") { try testShellParsePercentageIgnoresFilenames() }
        run("VersionCompare SemVer pre-release ordering") { try testVersionCompareSemVerPrerelease() }
        run("L10n.canonicalBuiltinName and portable tilde default directories") { try testCanonicalBuiltinNamesAndTildeDefaults() }
        run("ConfigStore.drainCommands 60s expiration and PendingCommand.targetState") { try testConfigStoreDrainCommandsExpirationAndTargetState() }
        run("Shell force-remove uchg, stdin F_SETNOSIGPIPE and filename percent guard") { try testShellForceRemoveLockedAndSigpipeAndFilenamePercent() }
        run("GarbledNameFixer European/typography zero-FP and UTF-8/SJIS-MacRoman repair") { try testGarbledNameFixerEuropeanZeroFPAndMultilingualMojibake() }
        run("MenuModelBuilder full blacklist, Finder alias block, Trash index and entry guards") { try testMenuModelBuilderFullBlacklistAliasTrashAndEntryGuards() }
        run("VersionCompare antisymmetry and sanitizedReleaseURL traversal/userinfo guard") { try testVersionCompareAntisymmetryAndReleaseURLTraversal() }
        run("L10n commonDirName and canonicalCommonDirName trailing-slash normalization") { try testLocalizationTrailingSlashCommonDirs() }
        run("Toolchain bsdtar --null @-files, unzip -P-password and cwebp -metadata all") { try testToolchainTarNullUnzipDashPasswordAndCwebpMetadata() }
        run("Shell.moveItemPreservingPermissionsAndLock for 0555 dirs, uchg locks and rollback") { try testShellMoveItemPreservingPermissionsAndLock() }
        run("GarbledNameFixer extended European zero-FP and MacRoman/Emoji/CJK mojibake") { try testGarbledNameFixerExtendedEuropeanAndMacRomanEmoji() }
        run("VersionCompare.sanitizedReleaseURL blocks backslash and encoded slash traversal") { try testVersionCompareSanitizedReleaseURLBackslashAndEncodedSlash() }

        print("\nSummary: \(passed) passed, \(failed) failed")
        if failed > 0 {
            exit(1)
        }
    }

    private struct AssertionFailure: Error, CustomStringConvertible {
        let message: String
        var description: String { message }
    }

    private static func run(_ name: String, _ block: () throws -> Void) {
        do {
            try block()
            passed += 1
            print("  [PASS] \(name)")
        } catch {
            failed += 1
            print("  [FAIL] \(name): \(error)")
        }
    }

    private static func expect(_ condition: Bool, _ message: String) throws {
        if !condition {
            throw AssertionFailure(message: message)
        }
    }

    private static func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) throws {
        if actual != expected {
            throw AssertionFailure(message: "\(message) (actual=\(actual), expected=\(expected))")
        }
    }

    // MARK: - 1. Config 解码与迁移

    private static func testConfigDecodingAndMigration() throws {
        // 模拟极简旧版 JSON + 未来未知枚举值（单个坏字段绝不连坐清空其他配置）
        let minimalJSON = #"{"autoOpenCreatedFile": true, "diskScope": "future_unknown_scope", "commonDirs": [{"id": "11111111-1111-1111-1111-111111111111", "name": "测试目录", "path": "/tmp"}]}"#
        let decoded = try JSONDecoder().decode(RightyConfig.self, from: Data(minimalJSON.utf8))
        try expectEqual(decoded.autoOpenCreatedFile, true, "autoOpenCreatedFile 应保持解码值")
        try expectEqual(decoded.commonDirs.count, 1, "单字段坏枚举绝不能抹掉用户的 commonDirs")
        try expectEqual(decoded.diskScope, .systemAndExternal, "未知枚举值应安全回退默认")
        try expect(!decoded.toolboxItems.isEmpty, "缺失 toolboxItems 时应自动回退内置默认列表")
        try expectEqual(decoded.terminalOpenMode(for: "terminal"), .newWindow, "默认终端模式应为 newWindow")

        // 测试无损合并新内置项
        var custom = decoded
        custom.newFileTypes = [NewFileType(name: "自定义日志 (.log)", ext: "log", enabled: true)]
        let merged = custom.mergingNewBuiltinTypes()
        try expect(merged.newFileTypes.contains(where: { $0.normalizedExt == "log" }), "合并后应保留用户自定义文件类型")
        try expect(merged.newFileTypes.contains(where: { $0.normalizedExt == "txt" }), "合并后应补齐内置 txt 类型")

        // 测试已升级版本下用户主动移除 RTF 模板绑定不会被再次强制写回
        var afterUserClear = merged
        if let rtfIdx = afterUserClear.newFileTypes.firstIndex(where: { $0.normalizedExt == "rtf" }) {
            afterUserClear.newFileTypes[rtfIdx].templatePath = nil
        }
        let reloaded = afterUserClear.mergingNewBuiltinTypes()
        let rtfAfterReload = reloaded.newFileTypes.first(where: { $0.normalizedExt == "rtf" })
        try expect(rtfAfterReload?.templatePath == nil, "用户显式移除 RTF 模板后不应被重新写回")
    }

    // MARK: - 2. ToolboxCatalog 辅助校验

    private static func testToolboxCatalogArchiveHelpers() throws {
        try expect(ToolboxCatalog.isArchiveURL(URL(fileURLWithPath: "/tmp/demo.7z")), ".7z 应识别为压缩包")
        try expect(ToolboxCatalog.isArchiveURL(URL(fileURLWithPath: "/tmp/demo.tar.gz")), ".tar.gz 应识别为压缩包")
        try expect(ToolboxCatalog.isArchiveURL(URL(fileURLWithPath: "/tmp/demo.ZIP")), "大写 .ZIP 应识别为压缩包")
        try expect(!ToolboxCatalog.isArchiveURL(URL(fileURLWithPath: "/tmp/readme.md")), ".md 不应识别为压缩包")

        try expectEqual(
            ToolboxCatalog.archiveBaseName(for: URL(fileURLWithPath: "/tmp/project.tar.gz")),
            "project",
            "复合后缀 .tar.gz 基名应剥离双层后缀"
        )
        try expectEqual(
            ToolboxCatalog.archiveBaseName(for: URL(fileURLWithPath: "/tmp/archive.tar.bz2")),
            "archive",
            "复合后缀 .tar.bz2 基名应剥离双层后缀"
        )
        try expectEqual(
            ToolboxCatalog.archiveBaseName(for: URL(fileURLWithPath: "/tmp/report.7z")),
            "report",
            "单后缀 .7z 基名应正确剥离"
        )
    }

    // MARK: - 3. GarbledNameFixer 乱码修复

    private static func testGarbledNameFixer() throws {
        // 正常中文与英文绝不能被误判或篡改
        try expect(GarbledNameFixer.repairFilename("项目计划书_2026.docx") == nil, "正常中文文件名不应触发修复")
        try expect(GarbledNameFixer.repairFilename("README.md") == nil, "正常 ASCII 文件名不应触发修复")

        // 构造典型的 Windows GBK 字节被误按 Latin-1 解码产生的乱码："中文测试.txt"
        let gbkEncoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        ))
        let original = "中文测试.txt"
        guard let gbkData = original.data(using: gbkEncoding),
              let garbled = String(data: gbkData, encoding: .isoLatin1) else {
            throw AssertionFailure(message: "无法构造 GBK->Latin1 乱码测试样本")
        }
        let fixed = GarbledNameFixer.repairFilename(garbled)?.0
        try expectEqual(fixed, original, "GBK 乱码应准确还原为「中文测试.txt」")
    }

    // MARK: - 4. MenuModelBuilder 菜单编排

    private static func testMenuModelBuilder() throws {
        // 黑名单精确匹配、子路径匹配与尾斜杠归一化，且不能误杀同前缀兄弟目录
        let rules = ["/Users/test/Secret/", "/Volumes/Private"]
        try expect(
            MenuModelBuilder.isBlacklisted(selectedPaths: [], targetedPath: "/Users/test/Secret", blacklistedDirs: rules),
            "黑名单目录本身应命中（忽略尾斜杠）"
        )
        try expect(
            MenuModelBuilder.isBlacklisted(selectedPaths: ["/Users/test/Secret/sub/a.txt"], targetedPath: nil, blacklistedDirs: rules),
            "黑名单子目录文件应命中"
        )
        try expect(
            !MenuModelBuilder.isBlacklisted(selectedPaths: ["/Users/test/SecretBackup/a.txt"], targetedPath: "/Users/test/SecretBackup", blacklistedDirs: rules),
            "同前缀兄弟目录 SecretBackup 不应误命中 Secret"
        )
        try expect(
            MenuModelBuilder.isBlacklisted(selectedPaths: [], targetedPath: "/Users/test/secret/sub", blacklistedDirs: rules),
            "APFS 大小写不敏感路径应命中黑名单"
        )
        try expect(
            MenuModelBuilder.isBlacklisted(selectedPaths: [], targetedPath: "/Users/anything", blacklistedDirs: ["/"]),
            "根目录 / 加入黑名单后应命中所有路径"
        )
        try expect(
            MenuModelBuilder.isBlacklisted(selectedPaths: [], targetedPath: "/private/tmp/demo", blacklistedDirs: ["/tmp"]),
            "符号链接 /tmp 与真实路径 /private/tmp 应等价命中黑名单"
        )

        // 单选 vs 多选菜单项 & 单项分组自动平铺
        var cfg = RightyConfig.default
        for i in cfg.toolboxItems.indices {
            if cfg.toolboxItems[i].key == "compressSeparateZip" || cfg.toolboxItems[i].key == "compressSeparate7z" {
                cfg.toolboxItems[i].enabled = true
            }
        }
        cfg.menuGrouping = MenuGroupingConfig(
            mergeFileOperations: true,
            mergeImageConversion: true,
            mergeOpenInApp: true,
            mergeArchive: true
        )
        let f1 = URL(fileURLWithPath: "/tmp/a.txt")
        let f2 = URL(fileURLWithPath: "/tmp/b.txt")

        let singlePlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [f1],
            targeted: URL(fileURLWithPath: "/tmp"),
            appURLResolver: { _ in nil },
            customAppExists: { _ in false }
        )
        let singleKeys = singlePlan.entries.compactMap { entry -> String? in
            if case .builtin(let item, _) = entry { return item.key }
            return nil
        }
        try expect(!singleKeys.contains("compressSeparateZip"), "单选时不应出现「压缩到单独的 zip」")
        try expect(!singleKeys.contains("compressSeparate7z"), "单选时不应出现「压缩到单独的 7z」")
        try expectEqual(singlePlan.singleSelectedName, "a.txt", "单选文件名应正确提取")

        let multiPlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [f1, f2],
            targeted: URL(fileURLWithPath: "/tmp"),
            appURLResolver: { _ in nil },
            customAppExists: { _ in false }
        )
        let multiKeys = multiPlan.entries.compactMap { entry -> String? in
            if case .builtin(let item, _) = entry { return item.key }
            return nil
        }
        try expect(multiKeys.contains("compressSeparateZip"), "多选时应出现「压缩到单独的 zip」")

        // 单项组自动平铺测试：只启用 1 个文件操作项时 shouldFold 必须为 false
        var singleGroupCfg = cfg
        for i in singleGroupCfg.toolboxItems.indices {
            singleGroupCfg.toolboxItems[i].enabled = (singleGroupCfg.toolboxItems[i].key == "copyPath")
        }
        let foldPlan = MenuModelBuilder.buildPlan(
            config: singleGroupCfg,
            isItemContext: true,
            selected: [f1],
            targeted: URL(fileURLWithPath: "/tmp"),
            appURLResolver: { _ in nil },
            customAppExists: { _ in false }
        )
        try expect(!foldPlan.shouldFold(.fileOps, grouping: singleGroupCfg.menuGrouping), "同组仅有 1 项时必须自动平铺，不得折叠")

        // 动态标题校验
        let zipDesc = ToolboxCatalog.descriptor(for: "compressZip")!
        let defaultZipItem = ToolboxItem(key: "compressZip", name: zipDesc.name, enabled: true)
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: defaultZipItem, descriptor: zipDesc, allTargetsLocked: false, singleSelectedName: "notes.md"),
            "压缩为 \"notes.md.zip\"",
            "单选时默认名称应动态嵌入文件名"
        )
        let renamedZipItem = ToolboxItem(key: "compressZip", name: "我的打包", enabled: true)
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: renamedZipItem, descriptor: zipDesc, allTargetsLocked: false, singleSelectedName: "notes.md"),
            "我的打包",
            "用户自定义名称后应尊重用户名称，不强行覆盖"
        )
    }

    // MARK: - 5. Shell.run 超时与大输出不死锁

    private static func testShellRunnerTimeoutAndPipeDrain() throws {
        // 5a. 超时保护：sleep 5 必须在 ~0.5s 被终止且标记 timedOut
        let start = Date()
        let timeoutRes = Shell.run("/bin/sleep", ["5"], timeout: 0.5)
        let elapsed = Date().timeIntervalSince(start)
        try expect(timeoutRes.timedOut, "sleep 5 在 0.5s 超时设置下必须返回 timedOut == true")
        try expect(timeoutRes.status != 0, "超时退出码不得为 0")
        try expect(elapsed < 3.0, "超时进程必须在 3 秒内被清理完毕，实际耗时 \(elapsed)s")

        // 5b. 超过 macOS 64KB 管道缓冲区的并发 stdout + stderr 写入绝不死锁
        let bigOut = Shell.run("/bin/sh", ["-c", "python3 -c 'import sys; sys.stdout.write(\"A\"*150000); sys.stderr.write(\"B\"*150000)'"], timeout: 10)
        try expectEqual(bigOut.status, 0, "大输出命令应正常退出")
        try expect(!bigOut.timedOut, "大输出命令不应超时死锁")
        try expect(bigOut.output.count >= 290_000, "应完整收集 stdout+stderr，实际长度 \(bigOut.output.count)")
    }

    // MARK: - 6. AppleScriptRunner argv 参数防注入

    private static func testAppleScriptInjectionSafety() throws {
        let markerFile = "/tmp/righty-as-inject-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(atPath: markerFile) }

        // 包含引号、反斜杠、换行和子命令的参数必须按纯文本原样传给 AppleScript
        let evilPayload = "foo\" & (do shell script \"touch \(markerFile)\") & \"\nline2\\end"
        let script = """
        on run argv
            return item 1 of argv
        end run
        """
        let res = AppleScriptRunner.run(script, arguments: [evilPayload], timeout: 10)
        try expectEqual(res.status, 0, "AppleScript argv 执行应成功")
        try expect(!FileManager.default.fileExists(atPath: markerFile), "恶意载荷绝不能被当作脚本执行")
        let returned = res.output.trimmingCharacters(in: .newlines)
        try expectEqual(returned, evilPayload, "argv 参数应原封不动透传，无任何转义破坏")
    }

    // MARK: - 7. CutClipboardStore 孤儿隐藏文件回收

    private static func testCutClipboardReclaim() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("righty-cut-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer {
            CutClipboardStore.clear()
            try? fm.removeItem(at: tempDir)
        }

        let file = tempDir.appendingPathComponent("secret.txt")
        try Data("hello".utf8).write(to: file)

        // 模拟写入剪切态并隐藏原文件
        CutClipboardStore.save(paths: [file.path], pasteboardChangeCount: 1000, hiddenByCut: true)

        // 剪贴板未变化时，不应回收
        let stillActive = CutClipboardStore.reclaimAbandonedHiddenPaths(currentPasteboardChangeCount: 1000)
        try expect(stillActive.isEmpty, "剪贴板未失效时不应回收隐藏文件")

        // 剪贴板被用户其他复制覆盖（changeCount 变化）时，必须返回待恢复的隐藏路径并清空旧状态
        let reclaimed = CutClipboardStore.reclaimAbandonedHiddenPaths(currentPasteboardChangeCount: 1005)
        try expectEqual(reclaimed, [file.path], "剪贴板覆盖后应准确返回被遗弃的隐藏文件路径")
        try expect(CutClipboardStore.load() == nil, "回收后剪切状态应自动清空")
    }

    // MARK: - 8. ArchiveSecurity 符号链接越界与 Zip Slip 防护

    private static func testArchiveSecurityValidation() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-sec-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        // 8a. 合法目录 + 合法内部相对符号链接 -> 必须放行
        let safeDir = base.appendingPathComponent("safe", isDirectory: true)
        let subDir = safeDir.appendingPathComponent("sub", isDirectory: true)
        try fm.createDirectory(at: subDir, withIntermediateDirectories: true)
        try Data("ok".utf8).write(to: safeDir.appendingPathComponent("hello.txt"))
        try fm.createSymbolicLink(atPath: subDir.appendingPathComponent("internal_link").path, withDestinationPath: "../hello.txt")
        try ArchiveSecurity.validateExtractedDirectory(safeDir)

        // 8b. 恶意相对路径越界符号链接 -> 必须拦截
        let evilRelDir = base.appendingPathComponent("evil_rel", isDirectory: true)
        try fm.createDirectory(at: evilRelDir, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: evilRelDir.appendingPathComponent("escape").path, withDestinationPath: "../../../../../../etc/hosts")
        var blockedRel = false
        do {
            try ArchiveSecurity.validateExtractedDirectory(evilRelDir)
        } catch {
            blockedRel = true
        }
        try expect(blockedRel, "相对路径越界符号链接必须被拦截")

        // 8c. 恶意绝对路径符号链接 -> 必须拦截
        let evilAbsDir = base.appendingPathComponent("evil_abs", isDirectory: true)
        try fm.createDirectory(at: evilAbsDir, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: evilAbsDir.appendingPathComponent("abs_escape").path, withDestinationPath: "/etc/hosts")
        var blockedAbs = false
        do {
            try ArchiveSecurity.validateExtractedDirectory(evilAbsDir)
        } catch {
            blockedAbs = true
        }
        try expect(blockedAbs, "绝对路径越界符号链接必须被拦截")

        // 8d. 恶意悬空相对路径越界符号链接 -> 必须拦截
        let evilDanglingDir = base.appendingPathComponent("evil_dangling", isDirectory: true)
        try fm.createDirectory(at: evilDanglingDir, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: evilDanglingDir.appendingPathComponent("dangling").path, withDestinationPath: "../../../nonexistent_target_outside")
        var blockedDangling = false
        do {
            try ArchiveSecurity.validateExtractedDirectory(evilDanglingDir)
        } catch {
            blockedDangling = true
        }
        try expect(blockedDangling, "悬空越界符号链接也必须被拦截")

        // 8e. 恶意链式悬空符号链接绕过（dir/sub -> .., dir/escape -> sub/../victim_outside）-> 必须拦截
        let evilChainDir = base.appendingPathComponent("evil_chain", isDirectory: true)
        let chainSub = evilChainDir.appendingPathComponent("dir", isDirectory: true)
        try fm.createDirectory(at: chainSub, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: chainSub.appendingPathComponent("sub").path, withDestinationPath: "..")
        try fm.createSymbolicLink(atPath: chainSub.appendingPathComponent("escape").path, withDestinationPath: "sub/../victim_outside")
        var blockedChain = false
        do {
            try ArchiveSecurity.validateExtractedDirectory(evilChainDir)
        } catch {
            blockedChain = true
        }
        try expect(blockedChain, "链式悬空符号链接越界（dir/escape -> sub/../victim_outside）必须被拦截")

        // 8f. 循环符号链接环（a -> b, b -> a）-> 必须拦截
        let evilLoopDir = base.appendingPathComponent("evil_loop", isDirectory: true)
        try fm.createDirectory(at: evilLoopDir, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: evilLoopDir.appendingPathComponent("a").path, withDestinationPath: "b")
        try fm.createSymbolicLink(atPath: evilLoopDir.appendingPathComponent("b").path, withDestinationPath: "a")
        var blockedLoop = false
        do {
            try ArchiveSecurity.validateExtractedDirectory(evilLoopDir)
        } catch {
            blockedLoop = true
        }
        try expect(blockedLoop, "循环符号链接环必须被拦截")
    }

    // MARK: - 9. 悬空符号链接 lstat 探测与线程安全主目录

    private static func testDanglingSymlinkAndHomeDir() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("righty-lstat-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let broken = dir.appendingPathComponent("broken_link")
        try fm.createSymbolicLink(atPath: broken.path, withDestinationPath: "/nonexistent/path/\(UUID().uuidString)")
        try expect(!fm.fileExists(atPath: broken.path), "FileManager.fileExists 对悬空链接返回 false")
        try expect(ConfigStore.entryExists(atPath: broken.path), "ConfigStore.entryExists (lstat) 必须能识别悬空符号链接")
        try expect(!ConfigStore.realHomeDirectory.isEmpty, "realHomeDirectory 不能为空")
    }

    // MARK: - 10. Shell.run 关闭 stdin 防挂起

    private static func testShellClosesStdin() throws {
        let start = Date()
        let res = Shell.run("/bin/cat", [], timeout: 3)
        let elapsed = Date().timeIntervalSince(start)
        try expectEqual(res.status, 0, "stdin 绑定 /dev/null 后 /bin/cat 应立即正常退出")
        try expect(!res.timedOut, "/bin/cat 不应超时")
        try expect(elapsed < 1.5, "/bin/cat 应在 1.5s 内返回，实际 \(elapsed)s")
    }

    // MARK: - 11. ArchiveSecurity 符号链接工作目录兼容与越界拦截

    private static func testArchiveSecuritySymlinkedRoot() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-sec-symroot-\(UUID().uuidString)", isDirectory: true)
        let realTarget = base.appendingPathComponent("real_dest", isDirectory: true)
        let symlinkParent = base.appendingPathComponent("link_dest")
        try fm.createDirectory(at: realTarget, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: symlinkParent, withDestinationURL: realTarget)
        defer { try? fm.removeItem(at: base) }

        // 合法压缩包在符号链接目录内解压必须放行
        let stagingViaLink = symlinkParent.appendingPathComponent(".righty-extract-safe", isDirectory: true)
        try fm.createDirectory(at: stagingViaLink, withIntermediateDirectories: true)
        try Data("ok".utf8).write(to: stagingViaLink.appendingPathComponent("hello.txt"))
        try ArchiveSecurity.validateExtractedDirectory(stagingViaLink)

        // 符号链接目录内的越界符号链接仍必须拦截
        let evilStagingViaLink = symlinkParent.appendingPathComponent(".righty-extract-evil", isDirectory: true)
        try fm.createDirectory(at: evilStagingViaLink, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: evilStagingViaLink.appendingPathComponent("bad").path, withDestinationPath: "../../etc/hosts")
        var blocked = false
        do {
            try ArchiveSecurity.validateExtractedDirectory(evilStagingViaLink)
        } catch {
            blocked = true
        }
        try expect(blocked, "符号链接目录内解压出的越界符号链接仍必须拦截")
    }

    // MARK: - 12. GarbledNameFixer UTF-8 乱码与欧文重音文件名

    private static func testGarbledNameFixerEdgeCases() throws {
        // UTF-8 字节被误按 Latin-1 解码，必须优先按 UTF-8 准确还原而非被 GB18030 拆成乱码
        let original = "项目计划_中文测试.txt"
        guard let utf8Data = original.data(using: .utf8),
              let garbledUTF8 = String(data: utf8Data, encoding: .isoLatin1) else {
            throw AssertionFailure(message: "无法构造 UTF-8->Latin1 测试样本")
        }
        let repaired = GarbledNameFixer.repairFilename(garbledUTF8)
        try expectEqual(repaired?.0, original, "UTF-8 乱码应准确还原为「\(original)」")

        // 正常欧文重音文件名与中文弯引号文件名绝不能误判
        for safeName in ["Café_2026.txt", "Résumé.pdf", "Über_report.docx", "naïve_file.txt", "“通知”文档.txt"] {
            try expect(GarbledNameFixer.repairFilename(safeName) == nil, "正常文件名「\(safeName)」不应被误判为乱码")
        }
    }

    // MARK: - 13. CutClipboardStore 条件清理与过期非隐藏态自动清理

    private static func testCutClipboardConditionalClear() throws {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("righty-cut-cond-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer {
            CutClipboardStore.clear()
            try? fm.removeItem(at: tempDir)
        }

        let f1 = tempDir.appendingPathComponent("a.txt")
        let f2 = tempDir.appendingPathComponent("b.txt")
        try Data("a".utf8).write(to: f1)
        try Data("b".utf8).write(to: f2)

        // 模拟新一次剪切已写入 changeCount = 2002，旧回收任务按 2001 清理不得误删新状态
        CutClipboardStore.save(paths: [f2.path], pasteboardChangeCount: 2002, hiddenByCut: true)
        CutClipboardStore.clearIfMatching(pasteboardChangeCount: 2001)
        try expectEqual(CutClipboardStore.load()?.pasteboardChangeCount, 2002, "不匹配的 changeCount 不得清空新剪切状态")

        CutClipboardStore.clearIfMatching(pasteboardChangeCount: 2002)
        try expect(CutClipboardStore.load() == nil, "匹配的 changeCount 应正常清空")

        // 非隐藏态的过期剪切状态在 activeState 查询时自动清理
        CutClipboardStore.save(paths: [f1.path], pasteboardChangeCount: 3001, hiddenByCut: false)
        try expect(CutClipboardStore.activeState(currentPasteboardChangeCount: 3005) == nil, "过期剪切状态应返回 nil")
        try expect(CutClipboardStore.load() == nil, "过期非隐藏剪切状态应自动清理文件")
    }

    // MARK: - 14. uniqueURL 边界命名、波浪号展开与大批量黑名单

    private static func testUniqueURLAndBatchBlacklist() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("righty-unique-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        // 隐藏文件与复合后缀避让
        for name in [".env", ".env.", ".bashrc.bak", "archive.tar.gz", "App.app"] {
            let url = dir.appendingPathComponent(name)
            if name == "App.app" {
                try fm.createDirectory(at: url, withIntermediateDirectories: true)
            } else {
                try Data().write(to: url)
            }
        }
        try expectEqual(MenuModelBuilder.uniqueURL(in: dir, name: ".env", isDirectory: false).lastPathComponent, ".env 2", ".env 避让应保留整体文件名")
        try expectEqual(MenuModelBuilder.uniqueURL(in: dir, name: ".env.", isDirectory: false).lastPathComponent, ".env. 2", ".env. 尾点文件避让不应破坏文件名")
        try expectEqual(MenuModelBuilder.uniqueURL(in: dir, name: ".bashrc.bak", isDirectory: false).lastPathComponent, ".bashrc 2.bak", ".bashrc.bak 避让应保留 .bak")
        try expectEqual(MenuModelBuilder.uniqueURL(in: dir, name: "archive.tar.gz", isDirectory: false).lastPathComponent, "archive 2.tar.gz", ".tar.gz 避让应保留双后缀")
        try expectEqual(MenuModelBuilder.uniqueURL(in: dir, name: "App.app", isDirectory: true).lastPathComponent, "App 2.app", ".app 包目录避让应保留 .app")

        // 波浪号展开
        try expectEqual(MenuModelBuilder.expandTildePath("~"), ConfigStore.realHomeDirectory, "~ 应展开为真实主目录")
        try expectEqual(MenuModelBuilder.expandTildePath("~/Desktop"), ConfigStore.realHomeDirectory + "/Desktop", "~/Desktop 应展开为真实主目录下路径")

        // 大批量文件黑名单检测（含符号链接指向黑名单目录）
        let allowedDir = dir.appendingPathComponent("allowed", isDirectory: true)
        let blockedDir = dir.appendingPathComponent("blocked", isDirectory: true)
        try fm.createDirectory(at: allowedDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: blockedDir, withIntermediateDirectories: true)
        var manyPaths: [String] = []
        for i in 0..<200 {
            let p = allowedDir.appendingPathComponent("f\(i).txt")
            try Data().write(to: p)
            manyPaths.append(p.path)
        }
        try expect(!MenuModelBuilder.isBlacklisted(selectedPaths: manyPaths, targetedPath: allowedDir.path, blacklistedDirs: [blockedDir.path]), "非黑名单目录的 200 项不应误命中")

        let symIntoBlocked = allowedDir.appendingPathComponent("sym_to_blocked")
        try fm.createSymbolicLink(at: symIntoBlocked, withDestinationURL: blockedDir)
        manyPaths.append(symIntoBlocked.path)
        try expect(MenuModelBuilder.isBlacklisted(selectedPaths: manyPaths, targetedPath: allowedDir.path, blacklistedDirs: [blockedDir.path]), "指向黑名单目录的符号链接必须命中")
    }

    // MARK: - 15. Shell.run 超大输出截断不阻塞

    private static func testShellOutputCap() throws {
        // 生成 6 MiB 输出，验证既不会超过 4 MiB 内存上限，也不会因未读完管道而卡死
        let res = Shell.run("/bin/sh", ["-c", "python3 -c 'import sys; sys.stdout.write(\"X\" * (6 * 1024 * 1024))'"], timeout: 10)
        try expectEqual(res.status, 0, "超大输出命令应正常退出")
        try expect(!res.timedOut, "超大输出命令不应超时")
        try expect(res.output.count == 4 * 1024 * 1024, "输出应截断至 4 MiB 上限，实际 \(res.output.count)")
    }

    // MARK: - 16. AppLog.summarize

    private static func testAppLogSummarize() throws {
        try expectEqual(AppLog.summarize(paths: []), "[]", "空列表应格式化为 []")
        try expectEqual(AppLog.summarize(paths: ["a", "b"]), "[a, b]", "短列表应完整保留")
        let long = (1...10).map { "f\($0)" }
        let summary = AppLog.summarize(paths: long, maxVisible: 3)
        try expectEqual(summary, "[f1, f2, f3, …共 10 项]", "长列表应折叠并标明总数")
    }

    // MARK: - 17. GarbledNameFixer NFD 乱码与连续欧文重音词

    private static func testGarbledNameFixerNFDAndEuropeanWords() throws {
        let gbkEncoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        ))

        // 单字 GBK 乱码在 macOS NFD 分解后呈 ASCII+组合重音交替，必须先转 NFC 再检测
        for original in ["拟.txt", "中文测试.txt"] {
            guard let gbkData = original.data(using: gbkEncoding),
                  let nfcGarbled = String(data: gbkData, encoding: .isoLatin1) else {
                throw AssertionFailure(message: "无法构造 GBK 测试样本: \(original)")
            }
            let nfdGarbled = nfcGarbled.decomposedStringWithCanonicalMapping
            try expectEqual(
                GarbledNameFixer.repairFilename(nfdGarbled)?.0,
                original,
                "NFD 分解态 GBK 乱码应准确还原为「\(original)」"
            )
        }

        // 包含相邻重音字母或弯撇号的正常欧文文件名绝不能被误改成生僻汉字或半角片假名
        for safeEuro in [
            "Informação.pdf",
            "Configuração.json",
            "créé.txt",
            "créée.docx",
            "l’Égal.txt",
            "Åäö.txt",
            "hääpäivä.jpg",
            "Pokémon_Édition.txt",
        ] {
            try expect(
                GarbledNameFixer.repairFilename(safeEuro) == nil,
                "正常欧文文件名「\(safeEuro)」不应被误判为乱码"
            )
        }
    }

    // MARK: - 18. Shell.run UTF-8 截断/非 UTF-8 字节与大 stdin 防死锁

    private static func testShellUTF8AndLargeStdin() throws {
        // 超过 4 MiB 的中文 UTF-8 输出会在 4 MiB 处切开 3 字节汉字，不能整段清空为 ""
        let cjkRes = Shell.run("/bin/sh", ["-c", "python3 -c 'import sys; sys.stdout.buffer.write(\"中\".encode(\"utf-8\") * (1500000))'"], timeout: 10)
        try expectEqual(cjkRes.status, 0, "大段 UTF-8 输出命令应正常退出")
        try expect(cjkRes.output.count > 1_000_000, "4 MiB 截断处切开多字节 UTF-8 时必须保留有效前文，实际长度 \(cjkRes.output.count)")

        // 包含非 UTF-8 字节的错误输出同样必须保留可读信息
        let rawRes = Shell.run("/bin/sh", ["-c", "python3 -c 'import sys; sys.stdout.buffer.write(b\"ERROR: \\xff\\xfe bad name\")'"], timeout: 10)
        try expectEqual(rawRes.status, 0, "非 UTF-8 输出命令应正常退出")
        try expect(rawRes.output.contains("ERROR:"), "非 UTF-8 字节不应导致整条输出丢失，实际=\(rawRes.output)")

        // > 64KB 的 stdin 管道输入不能与 stdout 读取死锁
        let payload = Data(repeating: 0x41, count: 200_000)
        let pipeRes = Shell.run("/bin/cat", [], timeout: 10, stdinData: payload)
        try expectEqual(pipeRes.status, 0, "大 stdin 透传应正常退出")
        try expect(!pipeRes.timedOut, "大 stdin 透传不应超时死锁")
        try expectEqual(pipeRes.output.count, payload.count, "大 stdin 透传应完整回显")
    }

    // MARK: - 19. MenuModelBuilder 符号链接目录防误解散、波浪号黑名单、lstat 锁状态

    private static func testMenuModelSymlinkAndTildeRules() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-menu-sym-\(UUID().uuidString)", isDirectory: true)
        let realDir = base.appendingPathComponent("real_dir", isDirectory: true)
        let symDir = base.appendingPathComponent("link_to_dir")
        let blockedDir = base.appendingPathComponent("blocked", isDirectory: true)
        let siblingDir = base.appendingPathComponent("sibling", isDirectory: true)
        try fm.createDirectory(at: realDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: blockedDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: siblingDir, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: symDir, withDestinationURL: realDir)
        defer { try? fm.removeItem(at: base) }

        // 指向目录的符号链接绝不能被识别为普通文件夹，避免「解散文件夹」清空目标目录
        try expect(MenuModelBuilder.isPlainFolderEntry(realDir), "普通真实文件夹应识别为 plain folder")
        try expect(!MenuModelBuilder.isPlainFolderEntry(symDir), "指向目录的符号链接不得识别为 plain folder")

        let symPlan = MenuModelBuilder.buildPlan(
            config: .default,
            isItemContext: true,
            selected: [symDir],
            targeted: base,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false }
        )
        let symKeys = symPlan.entries.compactMap { entry -> String? in
            if case .builtin(let item, _) = entry { return item.key }
            return nil
        }
        try expect(!symKeys.contains("dissolveFolder"), "选中目录符号链接时不得展示「解散文件夹」")

        // 波浪号黑名单规则应正确展开匹配
        let desktopPath = ConfigStore.realHomeDirectory + "/Desktop/demo.txt"
        try expect(
            MenuModelBuilder.isBlacklisted(selectedPaths: [desktopPath], targetedPath: nil, blacklistedDirs: ["~/Desktop"]),
            "黑名单规则 ~/Desktop 应展开并命中桌面文件"
        )

        // 符号链接 + .. 路径应按内核真实路径解析（link_to_blocked_sub/../other -> blocked/other）
        let blockedSub = blockedDir.appendingPathComponent("sub", isDirectory: true)
        let blockedOther = blockedDir.appendingPathComponent("other.txt")
        try fm.createDirectory(at: blockedSub, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: blockedOther)
        let symToSub = siblingDir.appendingPathComponent("jump")
        try fm.createSymbolicLink(at: symToSub, withDestinationURL: blockedSub)
        let sneakyPath = symToSub.path + "/../other.txt"
        try expect(
            MenuModelBuilder.isBlacklisted(selectedPaths: [sneakyPath], targetedPath: siblingDir.path, blacklistedDirs: [blockedDir.path]),
            "含符号链接与 .. 的路径必须按真实目标命中黑名单"
        )

        // lstat 锁定检查不跟随符号链接
        let targetFile = realDir.appendingPathComponent("locked.txt")
        let symToLocked = realDir.appendingPathComponent("sym_locked.txt")
        try Data("lock".utf8).write(to: targetFile)
        try fm.createSymbolicLink(at: symToLocked, withDestinationURL: targetFile)
        let lockRes = Shell.run("/usr/bin/chflags", ["-h", "--", "uchg", targetFile.path], timeout: 10)
        defer { _ = Shell.run("/usr/bin/chflags", ["-h", "--", "nouchg", targetFile.path], timeout: 10) }
        try expectEqual(lockRes.status, 0, "测试文件加锁应成功")
        try expect(MenuModelBuilder.isLockedEntry(atPath: targetFile.path), "已锁定文件应返回 true")
        try expect(!MenuModelBuilder.isLockedEntry(atPath: symToLocked.path), "指向已锁定文件的未锁定符号链接应返回 false")
    }

    // MARK: - 20. CutClipboardStore 空路径清理与黑名单去重

    private static func testCutMissingCleanupAndBlacklistDedup() throws {
        defer { CutClipboardStore.clear() }
        let missing = "/tmp/righty-nonexistent-\(UUID().uuidString).txt"
        CutClipboardStore.save(paths: [missing], pasteboardChangeCount: 4001, hiddenByCut: false)
        try expect(CutClipboardStore.activeState(currentPasteboardChangeCount: 4001) == nil, "所有源文件已消失时 activeState 应返回 nil")
        try expect(CutClipboardStore.load() == nil, "所有源文件已消失时应自动清理 cut_state.json")

        var cfg = RightyConfig.default
        cfg.blacklistedDirs = ["/tmp", "/private/tmp/", "  ", "/Users/demo", "/users/demo/"]
        let merged = cfg.mergingNewBuiltinTypes()
        try expectEqual(merged.blacklistedDirs.count, 2, "重复与空白黑名单项应在合并时去重，实际=\(merged.blacklistedDirs)")
    }

    // MARK: - 21. 受保护关键路径与符号链接快捷方式区分

    private static func testProtectedCriticalPathVsSymlinks() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-protected-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        // 真实系统关键目录与用户主目录必须受保护
        let realProtectedPaths = [
            "/",
            "/System",
            "/Library",
            "/Applications",
            "/applications",
            "/Users",
            "/Volumes",
            ConfigStore.realHomeDirectory,
            ConfigStore.realHomeDirectory.lowercased(),
        ]
        for path in realProtectedPaths {
            try expect(
                MenuModelBuilder.isProtectedCriticalPath(URL(fileURLWithPath: path)),
                "真实受保护路径 \(path) 必须被拦截"
            )
        }

        // 指向系统关键目录、主目录、卷宗的符号链接（含桌面快捷方式与尾斜杠）本身必须放行
        let symToHome = base.appendingPathComponent("HomeShortcut")
        let symToApps = base.appendingPathComponent("AppsShortcut")
        let symToRoot = base.appendingPathComponent("RootShortcut")
        let symToVolumes = base.appendingPathComponent("VolumesShortcut")
        let danglingSym = base.appendingPathComponent("DanglingShortcut")
        try fm.createSymbolicLink(atPath: symToHome.path, withDestinationPath: ConfigStore.realHomeDirectory)
        try fm.createSymbolicLink(atPath: symToApps.path, withDestinationPath: "/Applications")
        try fm.createSymbolicLink(atPath: symToRoot.path, withDestinationPath: "/")
        try fm.createSymbolicLink(atPath: symToVolumes.path, withDestinationPath: "/Volumes")
        try fm.createSymbolicLink(atPath: danglingSym.path, withDestinationPath: "/Applications/NonExistent-\(UUID().uuidString)")

        for sym in [symToHome, symToApps, symToRoot, symToVolumes, danglingSym] {
            try expect(
                MenuModelBuilder.isSymbolicLinkEntry(atPath: sym.path),
                "\(sym.lastPathComponent) 应识别为符号链接"
            )
            try expect(
                MenuModelBuilder.isSymbolicLinkEntry(atPath: sym.path + "/"),
                "带尾斜杠的符号链接路径 \(sym.lastPathComponent)/ 仍应识别为符号链接"
            )
            try expect(
                !MenuModelBuilder.isProtectedCriticalPath(sym),
                "指向受保护目录的符号链接 \(sym.lastPathComponent) 本身应允许删除"
            )
        }

        // 若本机 /Volumes 下存在真实挂载卷（非符号链接），真实卷宗拦截、指向卷宗的符号链接放行
        if let volumeEntries = try? fm.contentsOfDirectory(atPath: "/Volumes") {
            for name in volumeEntries {
                let volURL = URL(fileURLWithPath: "/Volumes").appendingPathComponent(name)
                if !MenuModelBuilder.isSymbolicLinkEntry(atPath: volURL.path),
                   (try? volURL.resourceValues(forKeys: [.isVolumeKey]).isVolume) == true {
                    try expect(
                        MenuModelBuilder.isProtectedCriticalPath(volURL),
                        "真实挂载卷宗 \(volURL.path) 必须被拦截"
                    )
                    let symToVol = base.appendingPathComponent("VolShortcut")
                    try fm.createSymbolicLink(at: symToVol, withDestinationURL: volURL)
                    try expect(
                        !MenuModelBuilder.isProtectedCriticalPath(symToVol),
                        "指向挂载卷宗的符号链接本身应允许删除"
                    )
                    break
                }
            }
        }

        // 经由父级符号链接或 ./.. 指向受保护真实目录的路径（末级非符号链接）仍必须拦截
        let viaRootSymApps = symToRoot.appendingPathComponent("Applications")
        let viaHomeSymDot = URL(fileURLWithPath: symToHome.path + "/.")
        let viaHomeSymDotDot = URL(fileURLWithPath: symToHome.path + "/..")
        try expect(!MenuModelBuilder.isSymbolicLinkEntry(atPath: viaRootSymApps.path), "父级符号链接下的真实子目录不是符号链接")
        try expect(!MenuModelBuilder.isSymbolicLinkEntry(atPath: viaHomeSymDot.path), "sym/. 解析后是真实目录而非符号链接")
        try expect(MenuModelBuilder.isProtectedCriticalPath(viaRootSymApps), "经由父级符号链接访问 /Applications 必须拦截")
        try expect(MenuModelBuilder.isProtectedCriticalPath(viaHomeSymDot), "sym_to_home/. 指向真实主目录必须拦截")
        try expect(MenuModelBuilder.isProtectedCriticalPath(viaHomeSymDotDot), "sym_to_home/.. 指向真实 /Users 必须拦截")

        // 普通目录与普通文件不受拦截
        let normalDir = base.appendingPathComponent("normal_dir", isDirectory: true)
        let normalFile = base.appendingPathComponent("normal.txt")
        try fm.createDirectory(at: normalDir, withIntermediateDirectories: true)
        try Data("ok".utf8).write(to: normalFile)
        try expect(!MenuModelBuilder.isSymbolicLinkEntry(atPath: normalDir.path), "普通目录不是符号链接")
        try expect(!MenuModelBuilder.isProtectedCriticalPath(normalDir), "普通目录应允许删除")
        try expect(!MenuModelBuilder.isProtectedCriticalPath(normalFile), "普通文件应允许删除")

        // 混合选择分区：真实受保护目录与普通文件/快捷方式正确分流
        let mixed = [URL(fileURLWithPath: "/Applications"), normalFile, symToHome, URL(fileURLWithPath: ConfigStore.realHomeDirectory)]
        let partitioned = MenuModelBuilder.partitionProtectedPaths(mixed)
        try expectEqual(partitioned.allowed, [normalFile, symToHome], "普通文件与快捷方式符号链接应进入允许删除队列")
        try expectEqual(
            partitioned.protected,
            [URL(fileURLWithPath: "/Applications"), URL(fileURLWithPath: ConfigStore.realHomeDirectory)],
            "真实系统目录与主目录应进入受保护跳过队列"
        )
    }

    // MARK: - 22. normalizedPath 符号链接+..不存在子项、尾斜杠符号链接黑名单与搬运防递归

    private static func testNormalizedPathBlacklistAndTransferGuard() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-norm-guard-\(UUID().uuidString)", isDirectory: true)
        let blockedDir = base.appendingPathComponent("blocked", isDirectory: true)
        let blockedSub = blockedDir.appendingPathComponent("sub", isDirectory: true)
        let siblingDir = base.appendingPathComponent("sibling", isDirectory: true)
        try fm.createDirectory(at: blockedSub, withIntermediateDirectories: true)
        try fm.createDirectory(at: siblingDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        let symToSub = siblingDir.appendingPathComponent("jump")
        let symToBlocked = siblingDir.appendingPathComponent("sym_blocked")
        try fm.createSymbolicLink(at: symToSub, withDestinationURL: blockedSub)
        try fm.createSymbolicLink(at: symToBlocked, withDestinationURL: blockedDir)

        // 符号链接 + .. + 不存在的子文件名：不得提前词法折叠，必须命中 blocked
        let nonexistentViaSymDotDot = symToSub.path + "/../future_child.txt"
        let expectedNorm = MenuModelBuilder.normalizedPath(blockedDir.path) + "/future_child.txt"
        try expectEqual(
            MenuModelBuilder.normalizedPath(nonexistentViaSymDotDot),
            expectedNorm,
            "符号链接 + .. + 不存在子项必须先解析真实祖先"
        )
        try expect(
            MenuModelBuilder.isBlacklisted(selectedPaths: [nonexistentViaSymDotDot], targetedPath: siblingDir.path, blacklistedDirs: [blockedDir.path]),
            "符号链接 + .. + 不存在子项必须命中黑名单"
        )

        // 带尾部斜杠的指向黑名单目录符号链接：lstat 不得因尾斜杠误走父目录缓存绕过黑名单
        try expect(
            MenuModelBuilder.isBlacklisted(selectedPaths: [symToBlocked.path + "/"], targetedPath: siblingDir.path, blacklistedDirs: [blockedDir.path]),
            "带尾斜杠的符号链接指向黑名单目录时必须命中黑名单"
        )

        // 锁定状态：锁定符号链接自身时 isLockedEntry 为 true，锁定目标时未锁定符号链接为 false
        let lockTarget = siblingDir.appendingPathComponent("t.txt")
        let symToLockTarget = siblingDir.appendingPathComponent("s.txt")
        try Data("x".utf8).write(to: lockTarget)
        try fm.createSymbolicLink(at: symToLockTarget, withDestinationURL: lockTarget)
        defer {
            _ = Shell.run("/usr/bin/chflags", ["-h", "--", "nouchg", symToLockTarget.path, lockTarget.path], timeout: 10)
        }
        try expectEqual(Shell.run("/usr/bin/chflags", ["-h", "--", "uchg", symToLockTarget.path], timeout: 10).status, 0, "锁定符号链接自身应成功")
        try expect(MenuModelBuilder.isLockedEntry(atPath: symToLockTarget.path), "已锁定的符号链接应返回 true")
        try expect(!MenuModelBuilder.isLockedEntry(atPath: lockTarget.path), "目标文件本身未锁定时应返回 false")

        // 移动/复制自包含检查：真实目录落入自身/子目录及根目录必须拦截；符号链接指向主目录/父目录允许搬运
        let symToHome = siblingDir.appendingPathComponent("HomeShortcut")
        try fm.createSymbolicLink(atPath: symToHome.path, withDestinationPath: ConfigStore.realHomeDirectory)
        let desktopURL = URL(fileURLWithPath: ConfigStore.realHomeDirectory).appendingPathComponent("Desktop", isDirectory: true)
        try expect(MenuModelBuilder.wouldTransferIntoSelf(source: blockedDir, destination: blockedDir), "真实目录不得搬运到自身")
        try expect(MenuModelBuilder.wouldTransferIntoSelf(source: blockedDir, destination: blockedSub), "真实目录不得搬运到自身子目录")
        try expect(MenuModelBuilder.wouldTransferIntoSelf(source: URL(fileURLWithPath: "/"), destination: base), "根目录 / 不得搬运到任何子目录")
        try expect(!MenuModelBuilder.wouldTransferIntoSelf(source: blockedDir, destination: siblingDir), "真实目录搬运到兄弟目录应放行")
        try expect(!MenuModelBuilder.wouldTransferIntoSelf(source: symToHome, destination: desktopURL), "指向主目录的快捷方式符号链接应允许移动/复制到 ~/Desktop")
        try expect(!MenuModelBuilder.wouldTransferIntoSelf(source: symToBlocked, destination: blockedDir), "指向目标目录的符号链接应允许移动/复制到该目录")
    }

    // MARK: - 23. Shell.runToFile 流式解压、失败清理与超时保护

    private static func testShellRunToFileDecompressionAndCleanup() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-runtofile-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        // 23a. 合法 .gz 流式解压落盘字节完全一致
        let original = base.appendingPathComponent("payload.bin")
        let payload = Data((0..<128_000).map { UInt8($0 & 0xFF) })
        try payload.write(to: original)
        let gzRes = Shell.run("/usr/bin/gzip", ["-k", "--", original.path], timeout: 15)
        try expectEqual(gzRes.status, 0, "构造 gzip 样本应成功")
        let gzURL = base.appendingPathComponent("payload.bin.gz")

        let outGood = base.appendingPathComponent("decoded.bin")
        let decRes = Shell.runToFile("/usr/bin/gunzip", ["-c", "--", gzURL.path], outputFile: outGood, timeout: 15)
        try expectEqual(decRes.status, 0, "gunzip 流式解压合法样本应成功")
        try expect(!decRes.timedOut, "合法样本解压不应超时")
        try expectEqual(try Data(contentsOf: outGood), payload, "流式解压产物内容应与原始文件完全一致")

        // 23b. 损坏的 .gz 流式解压失败时必须清理半成品并保留 stderr 报错
        var corrupted = try Data(contentsOf: gzURL)
        corrupted[corrupted.count - 5] ^= 0xFF
        let badGz = base.appendingPathComponent("corrupt.bin.gz")
        try corrupted.write(to: badGz)
        let outBad = base.appendingPathComponent("bad_decoded.bin")
        let badRes = Shell.runToFile("/usr/bin/gunzip", ["-c", "--", badGz.path], outputFile: outBad, timeout: 15)
        try expect(badRes.status != 0, "损坏的 .gz 必须返回非零状态")
        try expect(!ConfigStore.entryExists(atPath: outBad.path), "流式解压失败后必须自动删除半成品输出文件")
        try expect(!badRes.output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "流式解压失败应保留 stderr 报错信息")

        // 23c. 超时进程终止并删除未完成输出文件
        let outTimeout = base.appendingPathComponent("timeout.bin")
        let start = Date()
        let timeoutRes = Shell.runToFile("/bin/sleep", ["5"], outputFile: outTimeout, timeout: 0.4)
        let elapsed = Date().timeIntervalSince(start)
        try expect(timeoutRes.timedOut, "超时命令必须返回 timedOut == true")
        try expect(timeoutRes.status != 0, "超时退出码不得为 0")
        try expect(elapsed < 3.0, "超时进程必须在 3 秒内清理完毕，实际 \(elapsed)s")
        try expect(!ConfigStore.entryExists(atPath: outTimeout.path), "超时后必须清理输出文件")

        // 23d. 连续调用不应泄漏文件描述符
        for i in 0..<40 {
            let iterOut = base.appendingPathComponent("iter-\(i).bin")
            let r = Shell.runToFile("/usr/bin/gunzip", ["-c", "--", gzURL.path], outputFile: iterOut, timeout: 15)
            try expectEqual(r.status, 0, "循环流式解压第 \(i) 次应成功")
            try fm.removeItem(at: iterOut)
        }
    }

    // MARK: - 24. L10n 双语与动态标题

    private static func testLocalizationAndDynamicTitles() throws {
        try expectEqual(L10n.isEnglish(.en), true, ".en 应返回英文")
        try expectEqual(L10n.isEnglish(.zhHans), false, ".zhHans 应返回中文")

        let zipDesc = ToolboxCatalog.descriptor(for: "compressZip")!
        let defaultZip = ToolboxItem(key: "compressZip", name: zipDesc.name, enabled: true)
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: defaultZip, descriptor: zipDesc, allTargetsLocked: false, singleSelectedName: "notes.md", lang: .en),
            "Compress to \"notes.md.zip\"",
            "英文单选动态标题应正确"
        )
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: defaultZip, descriptor: zipDesc, allTargetsLocked: false, singleSelectedName: "notes.md", lang: .zhHans),
            "压缩为 \"notes.md.zip\"",
            "中文单选动态标题应正确"
        )

        let customZip = ToolboxItem(key: "compressZip", name: "MyZip", enabled: true)
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: customZip, descriptor: zipDesc, allTargetsLocked: false, singleSelectedName: "notes.md", lang: .en),
            "MyZip",
            "用户改名项在英文模式下也应保留自定义名称"
        )

        let lockDesc = ToolboxCatalog.descriptor(for: "toggleLock")!
        let defaultLock = ToolboxItem(key: "toggleLock", name: lockDesc.name, enabled: true)
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: defaultLock, descriptor: lockDesc, allTargetsLocked: true, singleSelectedName: nil, lang: .en),
            "Unlock",
            "英文已锁定状态应显示 Unlock"
        )
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: defaultLock, descriptor: lockDesc, allTargetsLocked: false, singleSelectedName: nil, lang: .en),
            "Lock",
            "英文未锁定状态应显示 Lock"
        )

        try expectEqual(L10n.newFileName(for: NewFileType(name: "文本文件 (.txt)", ext: "txt"), lang: .en), "Plain Text (.txt)", "内置新建类型应切换英文")
        try expectEqual(L10n.newFileName(for: NewFileType(name: "我的模板 (.md)", ext: "md"), lang: .en), "我的模板 (.md)", "自定义新建类型名应保持不变")
        try expectEqual(L10n.folderIconName(for: FolderIconItem(key: "code", name: "代码", imagePath: "builtin:code"), lang: .en), "Code", "内置文件夹图标名应切换英文")
        try expect(ToolboxCatalog.descriptor(for: "openXcode") != nil, "应内置 Xcode")
        try expect(ToolboxCatalog.descriptor(for: "openKitty") != nil, "应内置 Kitty")
        try expect(ToolboxCatalog.descriptor(for: "openWezTerm") != nil, "应内置 WezTerm")
        try expect(ToolboxCatalog.descriptor(for: "openAlacritty") != nil, "应内置 Alacritty")
    }

    // MARK: - 25. 配置默认值、旧版兼容与导入校验

    private static func testConfigDefaultsAndImportValidation() throws {
        let fresh = RightyConfig.default
        try expectEqual(fresh.language, .system, "新配置默认语言应为 .system")
        try expectEqual(fresh.showActionHUD, true, "新配置默认开启 HUD")
        try expectEqual(fresh.menuGrouping.mergeFileOperations, true, "新配置默认折叠文件操作")
        try expectEqual(fresh.menuGrouping.mergeImageConversion, true, "新配置默认折叠图片转换")
        try expectEqual(fresh.menuGrouping.mergeOpenInApp, true, "新配置默认折叠进入 App")
        try expectEqual(fresh.menuGrouping.mergeArchive, true, "新配置默认折叠压缩与解压")

        // 旧配置缺失 menuGrouping/language/showActionHUD 时保持原先平铺行为不突变
        let legacyData = Data(#"{"showMenuIcons": true}"#.utf8)
        let legacy = try JSONDecoder().decode(RightyConfig.self, from: legacyData)
        try expectEqual(legacy.menuGrouping.mergeFileOperations, false, "旧配置缺失 menuGrouping 时应保持不折叠")
        try expectEqual(legacy.menuGrouping.mergeArchive, false, "旧配置缺失 menuGrouping 时应保持压缩不折叠")
        try expectEqual(legacy.language, .system, "旧配置缺失 language 应回退 .system")
        try expectEqual(legacy.showActionHUD, true, "旧配置缺失 showActionHUD 应回退 true")

        // 导入校验：拒绝非配置 JSON，接受合法导出的配置
        var rejected = false
        do {
            _ = try ConfigStore.validateAndDecode(Data(#"{"hello": "world"}"#.utf8))
        } catch {
            rejected = true
        }
        try expect(rejected, "无关 JSON 必须被 validateAndDecode 拒绝")

        var custom = fresh
        custom.language = .en
        custom.showActionHUD = false
        let encoded = try JSONEncoder().encode(custom)
        let roundTripped = try ConfigStore.validateAndDecode(encoded)
        try expectEqual(roundTripped.language, .en, "导出再导入应保留语言设置")
        try expectEqual(roundTripped.showActionHUD, false, "导出再导入应保留 HUD 设置")
    }

    // MARK: - 26. 语义版本号比较

    private static func testVersionCompare() throws {
        try expectEqual(VersionCompare.compare("1.0.0", "v1.0.0"), .orderedSame, "带 v 前缀同版本应相等")
        try expectEqual(VersionCompare.compare("1.0.0", "v1.0.1"), .orderedAscending, "1.0.0 < v1.0.1")
        try expectEqual(VersionCompare.compare("1.0.0", "v1.2"), .orderedAscending, "1.0.0 < v1.2")
        try expectEqual(VersionCompare.compare("1.10.0", "1.2.9"), .orderedDescending, "1.10.0 > 1.2.9")
        try expectEqual(VersionCompare.compare("2.0.0", "v1.9.9-beta.1"), .orderedDescending, "2.0.0 > v1.9.9-beta.1")
    }

    // MARK: - 27. FileHash 流式 SHA-256 & MD5

    private static func testFileHashStreaming() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-hash-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        // 空文件已知哈希
        let emptyFile = base.appendingPathComponent("empty.bin")
        try Data().write(to: emptyFile)
        let emptyHash = try FileHash.computeHashes(for: emptyFile)
        try expectEqual(emptyHash?.sha256, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", "空文件 SHA-256 应匹配标准值")
        try expectEqual(emptyHash?.md5, "d41d8cd98f00b204e9800998ecf8427e", "空文件 MD5 应匹配标准值")

        // "abc" 已知哈希
        let abcFile = base.appendingPathComponent("abc.txt")
        try Data("abc".utf8).write(to: abcFile)
        let abcHash = try FileHash.computeHashes(for: abcFile)
        try expectEqual(abcHash?.sha256, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "abc SHA-256 应匹配标准值")
        try expectEqual(abcHash?.md5, "900150983cd24fb0d6963f7d28e17f72", "abc MD5 应匹配标准值")

        // 超过 1 MiB 多分块文件与系统 shasum -a 256 / md5 -q 结果一致
        let bigFile = base.appendingPathComponent("big.bin")
        let bigData = Data((0..<(1_500_000)).map { UInt8($0 & 0xFF) })
        try bigData.write(to: bigFile)
        let bigHash = try FileHash.computeHashes(for: bigFile)
        let sysSHA = Shell.run("/usr/bin/shasum", ["-a", "256", bigFile.path], timeout: 10).output.split(separator: " ").first.map(String.init)
        let sysMD5 = Shell.run("/sbin/md5", ["-q", bigFile.path], timeout: 10).output.trimmingCharacters(in: .whitespacesAndNewlines)
        try expectEqual(bigHash?.sha256, sysSHA, "大文件流式 SHA-256 应与 shasum 一致")
        try expectEqual(bigHash?.md5, sysMD5, "大文件流式 MD5 应与 md5 一致")
    }

    // MARK: - 28. ToolboxCatalog.isImageURL 过滤 SVG

    private static func testImageURLFiltering() throws {
        try expect(!ToolboxCatalog.isImageURL(URL(fileURLWithPath: "/tmp/icon.svg")), ".svg 不应触发位图转换菜单")
        try expect(!ToolboxCatalog.isImageURL(URL(fileURLWithPath: "/tmp/icon.svgz")), ".svgz 不应触发位图转换菜单")
        try expect(ToolboxCatalog.isImageURL(URL(fileURLWithPath: "/tmp/photo.png")), ".png 应识别为图片")
        try expect(ToolboxCatalog.isImageURL(URL(fileURLWithPath: "/tmp/photo.jpg")), ".jpg 应识别为图片")
        try expect(ToolboxCatalog.isImageURL(URL(fileURLWithPath: "/tmp/photo.heic")), ".heic 应识别为图片")
        try expect(ToolboxCatalog.isImageURL(URL(fileURLWithPath: "/tmp/photo.webp")), ".webp 应识别为图片")
        try expect(ToolboxCatalog.isImageURL(URL(fileURLWithPath: "/tmp/app.icns")), ".icns 应识别为图片")
    }

    // MARK: - 29. 英文错误提示与辅助文案本地化

    private static func testEnglishErrorAndHelperLocalization() throws {
        try expectEqual(L10n.diskScopeTitle(.systemAndExternal, lang: .en), "System & External", "英文磁盘范围文案应精简不截断")
        try expectEqual(ToolboxCatalog.archiveBaseName(for: URL(fileURLWithPath: "/tmp/.tar.gz"), lang: .en), "Extracted", "英文解压默认目录名应为 Extracted")

        do {
            _ = try ConfigStore.validateAndDecode(Data("[]".utf8), lang: .en)
            throw AssertionFailure(message: "数组根节点应抛出校验错误")
        } catch let error as NSError {
            try expect(error.localizedDescription.contains("JSON root"), "英文 JSON 校验错误应为英文: \(error.localizedDescription)")
        }

        do {
            _ = try ConfigStore.validateAndDecode(Data(#"{"foo": 1}"#.utf8), lang: .en)
            throw AssertionFailure(message: "未知对象应抛出校验错误")
        } catch let error as NSError {
            try expect(error.localizedDescription.contains("No recognized"), "英文配置字段校验错误应为英文: \(error.localizedDescription)")
        }

        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("righty-en-sec-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }
        try fm.createSymbolicLink(atPath: staging.appendingPathComponent("escape").path, withDestinationPath: "/etc/hosts")
        do {
            try ArchiveSecurity.validateExtractedDirectory(staging, lang: .en)
            throw AssertionFailure(message: "越界符号链接应被拦截")
        } catch let error as NSError {
            try expect(error.localizedDescription.contains("Blocked symlink"), "英文解压安全错误应为英文: \(error.localizedDescription)")
        }

        let timedOut = Shell.run("/bin/sleep", ["2"], timeout: 0.2, lang: .en)
        try expect(timedOut.timedOut && timedOut.output.contains("timed out"), "英文超时提示应为英文: \(timedOut.output)")
    }

    // MARK: - 30. ToolboxCatalog 英文名与图标资源完整性

    private static func testToolboxDescriptorCompleteness() throws {
        let fm = FileManager.default
        let cjk = try NSRegularExpression(pattern: "[\\u4e00-\\u9fff]")
        let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
        let repoRoot = ProcessInfo.processInfo.environment["RIGHTY_REPO_ROOT"].map { URL(fileURLWithPath: $0) } ?? cwd
        let uiDir = repoRoot.appendingPathComponent("Righty/UIIcons", isDirectory: true)
        let menuDir = repoRoot.appendingPathComponent("RightyExt/MenuIcons", isDirectory: true)
        let checkAssets = fm.fileExists(atPath: uiDir.path) && fm.fileExists(atPath: menuDir.path)

        for desc in ToolboxCatalog.descriptors {
            let item = ToolboxItem(key: desc.key, name: desc.name, enabled: true)
            let enName = L10n.toolboxName(for: item, descriptor: desc, lang: .en)
            let range = NSRange(enName.startIndex..., in: enName)
            try expect(cjk.firstMatch(in: enName, range: range) == nil, "\(desc.key) 的英文名称不应包含中文: \(enName)")

            if checkAssets {
                let uiName = desc.customMenuIcon.map { "ui_\($0).png" } ?? "ui_tool_\(desc.key).png"
                let menuBase = desc.customMenuIcon ?? "tool_\(desc.key)"
                try expect(fm.fileExists(atPath: uiDir.appendingPathComponent(uiName).path), "缺少 UIIcon: \(uiName)")
                try expect(fm.fileExists(atPath: menuDir.appendingPathComponent("\(menuBase).png").path), "缺少 MenuIcon @1x: \(menuBase).png")
                try expect(fm.fileExists(atPath: menuDir.appendingPathComponent("\(menuBase)@2x.png").path), "缺少 MenuIcon @2x: \(menuBase)@2x.png")
            }
        }
    }

    // MARK: - 31. 旧配置兼容：自动忽略已移除的玻璃滑块/模糊开关字段

    private static func testLegacyGlassKeysIgnored() throws {
        let legacyData = Data(#"{"showMenuIcons": true, "glassOpacity": 0.25, "glassBackdropBlur": false}"#.utf8)
        let decoded = try ConfigStore.validateAndDecode(legacyData)
        try expectEqual(decoded.showMenuIcons, true, "含旧玻璃字段的配置应正常解码")
        let encoded = try JSONEncoder().encode(decoded)
        let roundTripped = try ConfigStore.validateAndDecode(encoded)
        try expectEqual(roundTripped.showMenuIcons, true, "重新编码解码应保持一致")
    }

    // MARK: - 32. 工具箱已安装应用稳定置顶

    private static func testPrioritizeInstalledAppsOrdering() throws {
        let items = [
            ToolboxItem(key: "fileInfo", name: "File Info"),
            ToolboxItem(key: "openVSCode", name: "VS Code"),
            ToolboxItem(key: "openXcode", name: "Xcode"),
            ToolboxItem(key: "openCursor", name: "Cursor"),
            ToolboxItem(key: "openAntigravity", name: "Antigravity"),
            ToolboxItem(key: "compressZip", name: "ZIP"),
        ]
        let installedKeys: Set<String> = ["openXcode", "openAntigravity"]
        let sorted = MenuModelBuilder.prioritizeInstalledApps(
            items,
            isOpenInApp: { $0.key.hasPrefix("open") },
            isInstalled: { installedKeys.contains($0.key) }
        )
        try expectEqual(
            sorted.map(\.key),
            ["fileInfo", "openXcode", "openAntigravity", "openVSCode", "openCursor", "compressZip"],
            "进入 App 组内应稳定将已安装应用排在未安装应用之前，其余项位置不变"
        )
    }

    // MARK: - 33. 右键菜单按选中对象精准过滤

    private static func testContextAwareMenuFiltering() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-ctx-menu-\(UUID().uuidString)", isDirectory: true)
        let plainFolder = base.appendingPathComponent("MyFolder", isDirectory: true)
        let appPkg = base.appendingPathComponent("Demo.app", isDirectory: true)
        let regularFile = base.appendingPathComponent("notes.txt")
        let normalCJKFile = base.appendingPathComponent("项目.txt")
        let extensionlessFile = base.appendingPathComponent("Makefile")
        let hiddenFile = base.appendingPathComponent("secret.txt")
        let extHiddenFile = base.appendingPathComponent("report.pdf")
        let archiveFile = base.appendingPathComponent("demo.zip")
        let imageFile = base.appendingPathComponent("photo.png")

        try fm.createDirectory(at: plainFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: appPkg.appendingPathComponent("Contents", isDirectory: true), withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: regularFile)
        try Data("cjk".utf8).write(to: normalCJKFile)
        try Data("all:".utf8).write(to: extensionlessFile)
        try Data("hidden".utf8).write(to: hiddenFile)
        try Data("%PDF".utf8).write(to: extHiddenFile)
        try Data("PK".utf8).write(to: archiveFile)
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: imageFile)

        // 构造 Windows GBK->Latin-1 乱码文件名
        let gbkEnc = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        ))
        guard let gbkData = "乱码测试.txt".data(using: gbkEnc),
              let garbledName = String(data: gbkData, encoding: .isoLatin1) else {
            throw AssertionFailure(message: "无法构造 GBK->Latin-1 乱码测试文件名")
        }
        let garbledFile = base.appendingPathComponent(garbledName)
        try Data("g".utf8).write(to: garbledFile)

        defer {
            _ = Shell.run("/usr/bin/chflags", ["-h", "--", "nouchg", "nohidden", hiddenFile.path], timeout: 10)
            try? fm.removeItem(at: base)
        }

        // 设置隐藏标记与隐藏扩展名属性
        try expectEqual(Shell.run("/usr/bin/chflags", ["-h", "--", "hidden", hiddenFile.path], timeout: 10).status, 0, "设置 hidden 标记应成功")
        var extHiddenURL = extHiddenFile
        var extVals = URLResourceValues()
        extVals.hasHiddenExtension = true
        try extHiddenURL.setResourceValues(extVals)

        var cfg = RightyConfig.default
        let extraEnable: Set<String> = ["compressTarGz", "compressZipDelete", "compress7zDelete", "openVSCode"]
        for i in cfg.toolboxItems.indices where extraEnable.contains(cfg.toolboxItems[i].key) {
            cfg.toolboxItems[i].enabled = true
        }
        let customTerm = CustomOpenApp(name: "MyTerm", appPath: "/Applications/MyTerm.app", isTerminal: true, enabled: true)
        let customEditor = CustomOpenApp(name: "MyEditor", appPath: "/Applications/MyEditor.app", isTerminal: false, enabled: true)
        cfg.customOpenApps = [customTerm, customEditor]

        func plan(isItem: Bool, selected: [URL]) -> BuiltMenuPlan {
            MenuModelBuilder.buildPlan(
                config: cfg,
                isItemContext: isItem,
                selected: selected,
                targeted: base,
                appURLResolver: { desc in URL(fileURLWithPath: "/Applications/\(desc.appName ?? desc.key).app") },
                customAppExists: { _ in true }
            )
        }

        func keys(of p: BuiltMenuPlan) -> Set<String> {
            var set = Set<String>()
            for e in p.entries {
                switch e {
                case .builtin(let item, _): set.insert(item.key)
                case .customApp(let app): set.insert("custom:\(app.name)")
                }
            }
            return set
        }

        // 1. 空白处
        let blankPlan = plan(isItem: false, selected: [])
        let blankKeys = keys(of: blankPlan)
        try expect(blankPlan.showNewFileMenu, "空白处应显示新建文件")
        try expect(blankPlan.showCommonDirectoryMenu, "空白处应显示常用目录")
        try expect(blankPlan.showPasteCutMenu, "空白处应显示粘贴剪切项")
        try expect(!blankPlan.showCopyToMenu && !blankPlan.showMoveToMenu && !blankPlan.showFileIconMenu, "空白处不应显示发送/图标菜单")
        for k in ["hideAll", "unhideAll", "addCommonDir", "copyPath", "generateQRCode", "terminal", "openVSCode", "custom:MyTerm", "custom:MyEditor"] {
            try expect(blankKeys.contains(k), "空白处应包含 \(k)")
        }
        for k in ["hideSelected", "unhideSelected", "toggleLock", "fileInfo", "printFiles", "toggleFileExtension", "newFolderByName", "dissolveFolder", "fixGarbledFilename", "compressZip", "decompressHere"] {
            try expect(!blankKeys.contains(k), "空白处不应包含 \(k)")
        }

        // 2. 普通文件夹
        let folderPlan = plan(isItem: true, selected: [plainFolder])
        let folderKeys = keys(of: folderPlan)
        try expect(!folderPlan.showNewFileMenu && !folderPlan.showCommonDirectoryMenu, "文件夹不应显示新建文件/常用目录")
        try expect(folderPlan.showPasteCutMenu && folderPlan.showCopyToMenu && folderPlan.showMoveToMenu && folderPlan.showFileIconMenu, "单选文件夹应显示粘贴/发送/图标菜单")
        for k in ["dissolveFolder", "addCommonDir", "terminal", "openVSCode", "hideSelected", "toggleLock", "compressZip", "custom:MyTerm"] {
            try expect(folderKeys.contains(k), "文件夹应包含 \(k)")
        }
        for k in ["hideAll", "unhideAll", "unhideSelected", "newFolderByName", "toggleFileExtension", "printFiles", "fixGarbledFilename", "setAsWallpaper", "convertWebP", "decompressHere"] {
            try expect(!folderKeys.contains(k), "文件夹不应包含 \(k)")
        }

        // 3. 普通可见文件（notes.txt）
        let filePlan = plan(isItem: true, selected: [regularFile])
        let fileKeys = keys(of: filePlan)
        try expect(!filePlan.showNewFileMenu && !filePlan.showCommonDirectoryMenu && !filePlan.showPasteCutMenu, "普通文件不应显示新建/常用目录/粘贴")
        for k in ["newFolderByName", "toggleFileExtension", "printFiles", "hideSelected", "openVSCode", "custom:MyEditor", "compressZip"] {
            try expect(fileKeys.contains(k), "普通文件应包含 \(k)")
        }
        for k in ["hideAll", "unhideAll", "unhideSelected", "dissolveFolder", "addCommonDir", "terminal", "custom:MyTerm", "fixGarbledFilename", "setAsWallpaper", "decompressHere"] {
            try expect(!fileKeys.contains(k), "普通文件不应包含 \(k)")
        }
        let extDesc = ToolboxCatalog.descriptor(for: "toggleFileExtension")!
        let extItem = ToolboxItem(key: "toggleFileExtension", name: extDesc.name, enabled: true)
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: extItem, descriptor: extDesc, allTargetsLocked: false, singleSelectedName: "notes.txt", lang: .zhHans, allFileExtensionsHidden: filePlan.allFileExtensionsHidden),
            "隐藏文件扩展名",
            "扩展名可见时应显示「隐藏文件扩展名」"
        )
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: extItem, descriptor: extDesc, allTargetsLocked: false, singleSelectedName: "notes.txt", lang: .en, allFileExtensionsHidden: filePlan.allFileExtensionsHidden),
            "Hide Extension",
            "英文扩展名可见时应显示 Hide Extension"
        )

        // 4. 无扩展名文件（Makefile）与 .app 包（Demo.app）
        let makeKeys = keys(of: plan(isItem: true, selected: [extensionlessFile]))
        try expect(!makeKeys.contains("toggleFileExtension"), "无扩展名文件不应显示扩展名开关")
        try expect(makeKeys.contains("printFiles") && makeKeys.contains("newFolderByName"), "无扩展名文件应保留打印与按名建文件夹")

        let appKeys = keys(of: plan(isItem: true, selected: [appPkg]))
        try expect(!appKeys.contains("dissolveFolder") && !appKeys.contains("printFiles"), ".app 包不应显示解散文件夹或打印")
        try expect(appKeys.contains("toggleFileExtension") && appKeys.contains("newFolderByName"), ".app 包应保留扩展名与按名建文件夹")

        // 5. 隐藏文件 & 隐藏+可见混选
        let hiddenOnlyKeys = keys(of: plan(isItem: true, selected: [hiddenFile]))
        try expect(hiddenOnlyKeys.contains("unhideSelected") && !hiddenOnlyKeys.contains("hideSelected"), "仅选隐藏项应只显示取消隐藏")
        let mixedKeys = keys(of: plan(isItem: true, selected: [hiddenFile, regularFile]))
        try expect(mixedKeys.contains("unhideSelected") && mixedKeys.contains("hideSelected"), "混选隐藏与可见项时应同时显示两者")

        // 6. 已隐藏扩展名文件
        let extHiddenPlan = plan(isItem: true, selected: [extHiddenFile])
        try expect(extHiddenPlan.allFileExtensionsHidden, "已隐藏扩展名文件应标记 allFileExtensionsHidden == true")
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: extItem, descriptor: extDesc, allTargetsLocked: false, singleSelectedName: "report.pdf", lang: .zhHans, allFileExtensionsHidden: extHiddenPlan.allFileExtensionsHidden),
            "显示文件扩展名",
            "扩展名已隐藏时应显示「显示文件扩展名」"
        )
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: extItem, descriptor: extDesc, allTargetsLocked: false, singleSelectedName: "report.pdf", lang: .en, allFileExtensionsHidden: extHiddenPlan.allFileExtensionsHidden),
            "Show Extension",
            "英文扩展名已隐藏时应显示 Show Extension"
        )

        // 7. 乱码文件名 vs 正常中英文文件名
        try expect(keys(of: plan(isItem: true, selected: [garbledFile])).contains("fixGarbledFilename"), "乱码文件名应显示修复乱码菜单")
        try expect(!keys(of: plan(isItem: true, selected: [normalCJKFile])).contains("fixGarbledFilename"), "正常中文文件名不应显示修复乱码菜单")
        try expect(!keys(of: plan(isItem: true, selected: [regularFile])).contains("fixGarbledFilename"), "正常英文文件名不应显示修复乱码菜单")

        // 8. 单选压缩包 vs 混选压缩包
        let singleZipKeys = keys(of: plan(isItem: true, selected: [archiveFile]))
        for k in ["decompressHere", "decompressToFolder", "compressEncrypted"] {
            try expect(singleZipKeys.contains(k), "单选压缩包应保留 \(k)")
        }
        for k in ["compressZip", "compress7z", "compressTarGz", "compressZipDelete", "compress7zDelete"] {
            try expect(!singleZipKeys.contains(k), "单选压缩包不应重复显示 \(k)")
        }
        let multiZipKeys = keys(of: plan(isItem: true, selected: [archiveFile, regularFile]))
        for k in ["compressZip", "compress7z", "decompressHere", "decompressToFolder"] {
            try expect(multiZipKeys.contains(k), "多选含压缩包时应同时显示压缩与解压项 \(k)")
        }

        // 9. 位图图片（photo.png）
        let imgKeys = keys(of: plan(isItem: true, selected: [imageFile]))
        try expect(imgKeys.contains("setAsWallpaper") && imgKeys.contains("convertWebP"), "位图图片应显示壁纸与转格式")
        try expect(!imgKeys.contains("dissolveFolder") && !imgKeys.contains("terminal") && !imgKeys.contains("decompressHere"), "图片不应显示解散/终端/解压")
    }

    // MARK: - 34. Shell 任务取消与 7zz 进度百分比解析

    private static func testShellCancellationAndProgressParsing() throws {
        // 34a. 进度解析
        try expectEqual(Shell.parseLastPercentage(in: Data("0%".utf8)), 0, "应解析 0%")
        try expectEqual(Shell.parseLastPercentage(in: Data("14%".utf8)), 14, "应解析 14%")
        try expectEqual(Shell.parseLastPercentage(in: Data("100%".utf8)), 100, "应解析 100%")
        try expectEqual(Shell.parseLastPercentage(in: Data("  0%\u{08} 14% + foo\u{08} 87% ".utf8)), 87, "应解析退格分隔输出中的最后一个百分比")
        try expectEqual(Shell.parseLastPercentage(in: Data("abc%".utf8)), nil, "非数字百分比应返回 nil")
        try expectEqual(Shell.parseLastPercentage(in: Data("150%".utf8)), nil, "超过 100 的百分比应返回 nil")
        try expectEqual(Shell.parseLastPercentage(in: Data("".utf8)), nil, "空数据应返回 nil")

        // 34b. 取消运行中的命令
        let taskID = UUID()
        defer { Shell.clearCancellation(taskID: taskID) }
        var runResult: ShellResult?
        let done = DispatchSemaphore(value: 0)
        let start = Date()
        DispatchQueue.global(qos: .userInitiated).async {
            runResult = Shell.run("/bin/sleep", ["10"], timeout: 20, taskID: taskID)
            done.signal()
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.2) {
            Shell.cancel(taskID: taskID)
        }
        try expectEqual(done.wait(timeout: .now() + 3.0), .success, "取消任务应在 3s 内返回")
        let elapsed = Date().timeIntervalSince(start)
        try expect(elapsed < 2.0, "取消任务耗时应 < 2.0s，实际 \(elapsed)s")
        try expectEqual(runResult?.cancelled, true, "取消后 cancelled 应为 true")
        try expectEqual(runResult?.timedOut, false, "取消后 timedOut 应为 false")
        try expectEqual(runResult?.status, -3, "取消后退出码应为 -3")

        // 34c. 预取消短路与 clearCancellation 重置
        let shortRes = Shell.run("/bin/echo", ["ok"], timeout: 5, taskID: taskID)
        try expectEqual(shortRes.cancelled, true, "已取消 taskID 应直接短路返回")
        Shell.clearCancellation(taskID: taskID)
        let resetRes = Shell.run("/bin/echo", ["ok"], timeout: 5, taskID: taskID)
        try expectEqual(resetRes.status, 0, "清除取消标志后应正常执行")
        try expectEqual(resetRes.cancelled, false, "清除取消标志后 cancelled 应为 false")

        // 34d. runToFile 取消时自动清理半成品文件
        let fm = FileManager.default
        let outFile = fm.temporaryDirectory.appendingPathComponent("righty-cancel-out-\(UUID().uuidString).bin")
        defer { try? fm.removeItem(at: outFile) }
        let fileTaskID = UUID()
        defer { Shell.clearCancellation(taskID: fileTaskID) }
        var fileResult: ShellResult?
        let fileDone = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            fileResult = Shell.runToFile("/bin/sleep", ["10"], outputFile: outFile, timeout: 20, taskID: fileTaskID)
            fileDone.signal()
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.2) {
            Shell.cancel(taskID: fileTaskID)
        }
        try expectEqual(fileDone.wait(timeout: .now() + 3.0), .success, "取消流式任务应在 3s 内返回")
        try expectEqual(fileResult?.cancelled, true, "流式任务取消后 cancelled 应为 true")
        try expect(!ConfigStore.entryExists(atPath: outFile.path), "流式任务取消后必须清理输出文件")
    }

    // MARK: - 35. 临时目录登记、只读嵌套强制清理与退出回收

    private static func testStagingRegistryAndQuitCleanup() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-staging-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { Shell.removePathForcefully(base) }

        // 35a. 含 0555 只读子目录和 .tmp 文件的暂存目录必须被 cleanupStagingURLs 彻底清空
        let staging1 = base.appendingPathComponent(".righty-archive-1", isDirectory: true)
        let readOnlySub = staging1.appendingPathComponent("ro", isDirectory: true)
        try fm.createDirectory(at: readOnlySub, withIntermediateDirectories: true)
        try Data("partial".utf8).write(to: readOnlySub.appendingPathComponent("chunk.tmp"))
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: readOnlySub.path)

        let task1 = UUID()
        defer { Shell.clearCancellation(taskID: task1) }
        Shell.registerStagingURL(staging1, for: task1)
        Shell.cleanupStagingURLs(for: task1)
        try expect(!ConfigStore.entryExists(atPath: staging1.path), "cleanupStagingURLs 应彻底清理含只读子目录的暂存目录")

        // 35b. terminateAllActiveProcesses 应同步终止活跃进程并删除其暂存目录
        let staging2 = base.appendingPathComponent(".righty-archive-2", isDirectory: true)
        try fm.createDirectory(at: staging2, withIntermediateDirectories: true)
        try Data("wip".utf8).write(to: staging2.appendingPathComponent("archive.7z.tmp"))

        let task2 = UUID()
        defer { Shell.clearCancellation(taskID: task2) }
        Shell.registerStagingURL(staging2, for: task2)

        var sleepRes: ShellResult?
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            sleepRes = Shell.run("/bin/sleep", ["10"], timeout: 20, taskID: task2)
            done.signal()
        }
        Thread.sleep(forTimeInterval: 0.2)
        Shell.terminateAllActiveProcesses()
        try expectEqual(done.wait(timeout: .now() + 3.0), .success, "退出清理应在 3s 内终止活跃子进程")
        try expectEqual(sleepRes?.cancelled, true, "退出清理应标记任务为 cancelled")
        try expect(!ConfigStore.entryExists(atPath: staging2.path), "退出清理应同步删除全部暂存废料")
    }

    // MARK: - 36. Shell.drainPipe 实时流式回调与 7zz 收尾横幅百分比解析

    private static func testShellStreamingAndBannerPercentParsing() throws {
        // 36a. 7zz 结尾 ": 0% :" 临时文件重命名行不应覆盖主进度 100%
        try expectEqual(
            Shell.parseLastPercentage(in: Data("100% 1  : 0% : 0 MiB / 81 MiB : temporary".utf8)),
            100,
            "应跳过冒号后的 0% 子进度并返回 100%"
        )

        // 36b. 分段输出应在子进程退出前实时触发 onOutputChunk，而不必攒满 64KB
        let lock = NSLock()
        var events: [(time: TimeInterval, percent: Int)] = []
        let start = Date()
        let result = Shell.run(
            "/bin/sh",
            ["-c", "printf ' 12%% '; sleep 0.35; printf ' 68%% '; sleep 0.35; printf ' 100%% '"],
            timeout: 5
        ) { chunk in
            if let pct = Shell.parseLastPercentage(in: chunk) {
                lock.lock()
                events.append((Date().timeIntervalSince(start), pct))
                lock.unlock()
            }
        }
        let finishedAt = Date().timeIntervalSince(start)
        try expectEqual(result.status, 0, "流式脚本应正常退出")
        lock.lock()
        let captured = events
        lock.unlock()
        let earlyEvents = captured.filter { $0.time < finishedAt - 0.15 }
        try expect(earlyEvents.count >= 2, "退出前应已收到至少 2 段流式进度回调，实际=\(captured)")
        try expectEqual(captured.map(\.percent), [12, 68, 100], "流式百分比应按顺序到达")
    }

    // MARK: - 37. BackgroundTaskQueue 并发、排队可见性、单取消与全部取消

    private static func testBackgroundTaskQueueConcurrencyAndCancel() throws {
        func waitUntil(timeout: TimeInterval = 3.0, _ predicate: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if predicate() { return true }
                Thread.sleep(forTimeInterval: 0.02)
            }
            return predicate()
        }

        // 37a. 入队 3 项任务立即全部可见，取消排队中的第 3 项后永不执行
        let queueA = BackgroundTaskQueue(maxConcurrent: 2)
        let release1 = DispatchSemaphore(value: 0)
        let release2 = DispatchSemaphore(value: 0)
        let flagLock = NSLock()
        var thirdStarted = false

        _ = queueA.enqueue(label: "t1") { _ in _ = release1.wait(timeout: .now() + 5) }
        _ = queueA.enqueue(label: "t2") { _ in _ = release2.wait(timeout: .now() + 5) }
        let thirdID = queueA.enqueue(label: "t3") { _ in
            flagLock.lock()
            thirdStarted = true
            flagLock.unlock()
        }
        try expectEqual(queueA.snapshot.count, 3, "3 项任务入队后必须立即可见")
        try expect(waitUntil {
            let snap = queueA.snapshot
            return snap.filter { $0.state == .running }.count == 2
                && snap.first(where: { $0.id == thirdID })?.state == .queued
        }, "应有 2 项 running、第 3 项为 queued")

        let qCancel = queueA.cancel(id: thirdID)
        try expectEqual(qCancel.cancelledQueuedCount, 1, "取消第 3 项应计入 cancelledQueuedCount")
        try expectEqual(qCancel.cancelledRunningCount, 0, "取消排队项不应计入 cancelledRunningCount")
        try expectEqual(queueA.snapshot.count, 2, "取消排队项后快照应只剩 2 项")

        release1.signal()
        release2.signal()
        try expect(waitUntil { queueA.snapshot.isEmpty }, "释放前两项后队列应清空")
        flagLock.lock()
        let didThirdRun = thirdStarted
        flagLock.unlock()
        try expect(!didThirdRun, "已取消的排队任务不得被启动")

        // 37b. cancelAll 同时取消 2 个运行中 + 2 个排队中任务，并清理所有暂存文件
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-queue-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { Shell.removePathForcefully(base) }

        let queueB = BackgroundTaskQueue(maxConcurrent: 2)
        let countLock = NSLock()
        var startedCount = 0
        var stagingURLs: [URL] = []
        for idx in 1...4 {
            let stg = base.appendingPathComponent("stg-\(idx)", isDirectory: true)
            stagingURLs.append(stg)
            _ = queueB.enqueue(label: "job-\(idx)") { taskID in
                countLock.lock()
                startedCount += 1
                countLock.unlock()
                try? fm.createDirectory(at: stg, withIntermediateDirectories: true)
                Shell.registerStagingURL(stg, for: taskID)
                _ = Shell.run("/bin/sleep", ["10"], timeout: 15, taskID: taskID)
                Shell.unregisterStagingURL(stg, for: taskID)
                Shell.removePathForcefully(stg)
            }
        }
        try expect(waitUntil {
            let snap = queueB.snapshot
            return snap.count == 4
                && snap.filter { $0.state == .running }.count == 2
                && snap.filter { $0.state == .queued }.count == 2
        }, "4 项任务应保持 2 running + 2 queued")

        let allSummary = queueB.cancelAll()
        try expectEqual(allSummary.totalCancelled, 4, "cancelAll 应一次性取消全部 4 项")
        try expectEqual(allSummary.cancelledRunningCount, 2, "cancelAll 应取消 2 项运行中任务")
        try expectEqual(allSummary.cancelledQueuedCount, 2, "cancelAll 应取消 2 项排队任务")
        try expect(waitUntil { queueB.snapshot.isEmpty }, "cancelAll 后全部任务应在 3s 内退出")
        countLock.lock()
        let finalStarted = startedCount
        countLock.unlock()
        try expectEqual(finalStarted, 2, "排队中的 2 项任务在 cancelAll 后绝不能再启动")
        for stg in stagingURLs {
            try expect(!ConfigStore.entryExists(atPath: stg.path), "取消后暂存目录 \(stg.lastPathComponent) 必须被彻底清理")
        }

        // 37c. 高频入队后连点两次 cancelAll（二次应返回 0 且无残留）
        let queueC = BackgroundTaskQueue(maxConcurrent: 2)
        for idx in 1...10 {
            _ = queueC.enqueue(label: "burst-\(idx)") { taskID in
                _ = Shell.run("/bin/sleep", ["10"], timeout: 15, taskID: taskID)
            }
        }
        let firstCancel = queueC.cancelAll()
        try expectEqual(firstCancel.totalCancelled, 10, "首次 cancelAll 应取消全部 10 项")
        let secondCancel = queueC.cancelAll()
        try expectEqual(secondCancel.totalCancelled, 0, "重复 cancelAll 应去重返回 0")
        try expect(waitUntil { queueC.snapshot.isEmpty }, "高频取消后队列应彻底清空")
    }

    // MARK: - 38. NewFileType.normalizeExt 安全清洗与 folderNameFromFileName 推导

    private static func testNormalizeExtAndFolderName() throws {
        try expectEqual(NewFileType.normalizeExt("../../etc/passwd"), "etcpasswd", "normalizeExt 必须移除路径分隔符与 ..")
        try expectEqual(NewFileType.normalizeExt(" .md "), "md", "normalizeExt 应去除空白与前导点")
        try expectEqual(NewFileType.normalizeExt("tar.gz"), "tar.gz", "normalizeExt 应保留合法复合扩展名")
        try expectEqual(NewFileType.normalizeExt("a/b:c\0"), "abc", "normalizeExt 应移除非法路径字符与 NUL")
        try expectEqual(NewFileType.normalizeExt("..."), "", "纯点号扩展名应清洗为空字符串")

        try expectEqual(MenuModelBuilder.folderNameFromFileName(".env"), "env", ".env 不应生成隐藏目录")
        try expectEqual(MenuModelBuilder.folderNameFromFileName(".bashrc.bak"), "bashrc", ".bashrc.bak 应去掉前导点与后缀")
        try expectEqual(MenuModelBuilder.folderNameFromFileName("archive.tar.gz"), "archive", "复合后缀压缩包应提取主干名")
        try expectEqual(MenuModelBuilder.folderNameFromFileName("Makefile"), "Makefile", "无后缀文件应保留原名")
        try expectEqual(MenuModelBuilder.folderNameFromFileName("report.pdf"), "report", "普通文件应去掉后缀")
        try expectEqual(MenuModelBuilder.folderNameFromFileName("...", lang: .en), "New Folder", "纯点号文件名应回退默认英文名")
    }

    // MARK: - 39. CutClipboardStore hiddenPaths 子集保留与旧 JSON 兼容解码

    private static func testCutHiddenPathsSubsetAndLegacyDecode() throws {
        defer { CutClipboardStore.clear() }
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-cut-subset-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        let alreadyHidden = base.appendingPathComponent("already_hidden.txt")
        let newlyHidden = base.appendingPathComponent("newly_hidden.txt")
        try Data("old".utf8).write(to: alreadyHidden)
        try Data("new".utf8).write(to: newlyHidden)

        CutClipboardStore.save(
            paths: [alreadyHidden.path, newlyHidden.path],
            pasteboardChangeCount: 9101,
            hiddenByCut: true,
            hiddenPaths: [newlyHidden.path]
        )
        try expectEqual(
            CutClipboardStore.allHiddenCutPaths(),
            [newlyHidden.path],
            "allHiddenCutPaths 应只返回本次剪切新隐藏的文件"
        )
        let abandoned = CutClipboardStore.abandonedHiddenState(currentPasteboardChangeCount: 9102)
        try expectEqual(
            abandoned?.paths,
            [newlyHidden.path],
            "abandonedHiddenState 应只恢复本次剪切新隐藏的文件"
        )

        let legacyHidden = try JSONDecoder().decode(
            CutClipboardState.self,
            from: Data(#"{"paths":["/a","/b"],"pasteboardChangeCount":123,"hiddenByCut":true}"#.utf8)
        )
        try expectEqual(legacyHidden.effectiveHiddenPaths, ["/a", "/b"], "旧版 hiddenByCut=true 应回退为全部 paths")

        let legacyVisible = try JSONDecoder().decode(
            CutClipboardState.self,
            from: Data(#"{"paths":["/a"],"pasteboardChangeCount":123,"hiddenByCut":false}"#.utf8)
        )
        try expectEqual(legacyVisible.effectiveHiddenPaths, [], "旧版 hiddenByCut=false 应回退为空")
    }

    // MARK: - 40. 端到端压缩/解压/加密/特殊文件名/安全边界矩阵

    private static func testEndToEndArchiveMatrix() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-e2e-arch-\(UUID().uuidString)", isDirectory: true)
        let srcDir = base.appendingPathComponent("src", isDirectory: true)
        let stagingDir = base.appendingPathComponent("staging", isDirectory: true)
        try fm.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        defer { Shell.removePathForcefully(base) }

        let helloContent = Data("hello righty 中文内容\n".utf8)
        let dashContent = Data("dash file\n".utf8)
        let atContent = Data("at file\n".utf8)
        let bracketContent = Data("bracket file\n".utf8)
        let nestedContent = Data("nested item\n".utf8)

        let helloFile = srcDir.appendingPathComponent("hello.txt")
        let dashFile = srcDir.appendingPathComponent("-dash.txt")
        let atFile = srcDir.appendingPathComponent("@at.txt")
        let bracketFile = srcDir.appendingPathComponent("[bracket] 中文 空格.txt")
        let nestedDir = srcDir.appendingPathComponent("nested", isDirectory: true)
        let nestedSub = nestedDir.appendingPathComponent("sub", isDirectory: true)
        let nestedFile = nestedSub.appendingPathComponent("item.txt")
        let emptyDir = srcDir.appendingPathComponent("empty_dir", isDirectory: true)
        let withSymDir = srcDir.appendingPathComponent("with_sym", isDirectory: true)

        try fm.createDirectory(at: nestedSub, withIntermediateDirectories: true)
        try fm.createDirectory(at: emptyDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: withSymDir, withIntermediateDirectories: true)
        try helloContent.write(to: helloFile)
        try dashContent.write(to: dashFile)
        try atContent.write(to: atFile)
        try bracketContent.write(to: bracketFile)
        try nestedContent.write(to: nestedFile)
        try fm.createSymbolicLink(atPath: withSymDir.appendingPathComponent("broken_link").path, withDestinationPath: "/nonexistent/righty-target")

        // 40a. 单项 ditto zip（嵌套目录、空目录、含悬空链接目录）
        let nestedZip = base.appendingPathComponent("nested.zip")
        try expectEqual(Shell.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", nestedDir.path, nestedZip.path], timeout: 30).status, 0, "ditto 打包 nested 应成功")
        let outNested = base.appendingPathComponent("out_nested", isDirectory: true)
        try fm.createDirectory(at: outNested, withIntermediateDirectories: true)
        try expectEqual(Shell.run("/usr/bin/ditto", ["-x", "-k", nestedZip.path, outNested.path], timeout: 30).status, 0, "ditto 解压 nested 应成功")
        try ArchiveSecurity.validateExtractedDirectory(outNested, lang: .en)
        try expectEqual(try Data(contentsOf: outNested.appendingPathComponent("nested/sub/item.txt")), nestedContent, "nested 解压内容应一致")

        let emptyZip = base.appendingPathComponent("empty_dir.zip")
        try expectEqual(Shell.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", emptyDir.path, emptyZip.path], timeout: 30).status, 0, "ditto 打包空目录应成功")
        let outEmpty = base.appendingPathComponent("out_empty", isDirectory: true)
        try fm.createDirectory(at: outEmpty, withIntermediateDirectories: true)
        try expectEqual(Shell.run("/usr/bin/ditto", ["-x", "-k", emptyZip.path, outEmpty.path], timeout: 30).status, 0, "ditto 解压空目录应成功")
        try ArchiveSecurity.validateExtractedDirectory(outEmpty, lang: .en)
        try expect(fm.fileExists(atPath: outEmpty.appendingPathComponent("empty_dir").path), "空目录解压后应存在")

        let symZip = base.appendingPathComponent("with_sym.zip")
        try expectEqual(Shell.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", withSymDir.path, symZip.path], timeout: 30).status, 0, "ditto 打包含悬空链接目录应成功")
        let outSym = base.appendingPathComponent("out_sym", isDirectory: true)
        try fm.createDirectory(at: outSym, withIntermediateDirectories: true)
        try expectEqual(Shell.run("/usr/bin/ditto", ["-x", "-k", symZip.path, outSym.path], timeout: 30).status, 0, "ditto 解压含悬空链接目录应成功")
        var symBlocked = false
        do {
            try ArchiveSecurity.validateExtractedDirectory(outSym, lang: .en)
        } catch {
            symBlocked = true
        }
        try expect(symBlocked, "ArchiveSecurity 必须拦截指向外部绝对路径的悬空符号链接")

        // 40b. 多项 zip（含 -dash / @at / [bracket] 中文 空格）
        let multiZip = base.appendingPathComponent("multi.zip")
        let multiPack = Shell.run("/usr/bin/zip", ["-r", "-y", "-q", "-b", stagingDir.path, multiZip.path, "--", "-dash.txt", "@at.txt", "[bracket] 中文 空格.txt", "hello.txt"], workingDirectory: srcDir, timeout: 30)
        try expectEqual(multiPack.status, 0, "多项 zip 打包应成功: \(multiPack.output)")
        let outMulti = base.appendingPathComponent("out_multi", isDirectory: true)
        try fm.createDirectory(at: outMulti, withIntermediateDirectories: true)
        try expectEqual(Shell.run("/usr/bin/ditto", ["-x", "-k", multiZip.path, outMulti.path], timeout: 30).status, 0, "多项 zip 解压应成功")
        try ArchiveSecurity.validateExtractedDirectory(outMulti, lang: .en)
        try expectEqual(try Data(contentsOf: outMulti.appendingPathComponent("-dash.txt")), dashContent, "-dash.txt 内容应一致")
        try expectEqual(try Data(contentsOf: outMulti.appendingPathComponent("@at.txt")), atContent, "@at.txt 内容应一致")
        try expectEqual(try Data(contentsOf: outMulti.appendingPathComponent("[bracket] 中文 空格.txt")), bracketContent, "特殊字符文件名内容应一致")
        try expectEqual(try Data(contentsOf: outMulti.appendingPathComponent("hello.txt")), helloContent, "hello.txt 内容应一致")

        // 40c. 加密 zip：错密码返回 82，对密码解压一致
        let encZip = base.appendingPathComponent("enc.zip")
        let encPack = Shell.run("/usr/bin/zip", ["-r", "-y", "-q", "-b", stagingDir.path, "-P", "p@ss!123", encZip.path, "--", "hello.txt"], workingDirectory: srcDir, timeout: 30)
        try expectEqual(encPack.status, 0, "加密 zip 打包应成功")
        let outEncBad = base.appendingPathComponent("out_enc_bad", isDirectory: true)
        try fm.createDirectory(at: outEncBad, withIntermediateDirectories: true)
        let badUnzip = Shell.run("/usr/bin/unzip", ["-P", "wrong", "-o", "-q", encZip.path, "-d", outEncBad.path], timeout: 30)
        try expectEqual(badUnzip.status, 82, "unzip 错密码在静默模式下应返回 82")
        let outEncOk = base.appendingPathComponent("out_enc_ok", isDirectory: true)
        try fm.createDirectory(at: outEncOk, withIntermediateDirectories: true)
        let okUnzip = Shell.run("/usr/bin/unzip", ["-P", "p@ss!123", "-o", "-q", encZip.path, "-d", outEncOk.path], timeout: 30)
        try expectEqual(okUnzip.status, 0, "unzip 正确密码应成功")
        try ArchiveSecurity.validateExtractedDirectory(outEncOk, lang: .en)
        try expectEqual(try Data(contentsOf: outEncOk.appendingPathComponent("hello.txt")), helloContent, "加密 zip 解压内容应一致")

        // 40d. tar.gz（./@ 前缀与 -dash）
        try expectEqual(ToolboxCatalog.safeArchiveOperandName("@at.txt"), "./@at.txt", "@ 开头文件名应加 ./ 前缀防止被当成控制指令/listfile")
        try expectEqual(ToolboxCatalog.safeArchiveOperandName("-dash.txt"), "-dash.txt", "非 @ 开头文件名应原样保留")
        let tgz = base.appendingPathComponent("special.tar.gz")
        let tarPack = Shell.run("/usr/bin/bsdtar", ["-czf", tgz.path, "-C", srcDir.path, "--", ToolboxCatalog.safeArchiveOperandName("@at.txt"), ToolboxCatalog.safeArchiveOperandName("-dash.txt")], timeout: 30)
        try expectEqual(tarPack.status, 0, "tar.gz 打包应成功: \(tarPack.output)")
        let outTar = base.appendingPathComponent("out_tar", isDirectory: true)
        try fm.createDirectory(at: outTar, withIntermediateDirectories: true)
        try expectEqual(Shell.run("/usr/bin/bsdtar", ["--no-same-owner", "-xf", tgz.path, "-C", outTar.path], timeout: 30).status, 0, "tar.gz 解压应成功")
        try ArchiveSecurity.validateExtractedDirectory(outTar, lang: .en)
        try expectEqual(try Data(contentsOf: outTar.appendingPathComponent("@at.txt")), atContent, "tar.gz @at.txt 内容应一致")
        try expectEqual(try Data(contentsOf: outTar.appendingPathComponent("-dash.txt")), dashContent, "tar.gz -dash.txt 内容应一致")

        // 40e. .gz 与 .bz2 流式解压
        let gzFile = base.appendingPathComponent("hello.txt.gz")
        try expectEqual(Shell.runToFile("/usr/bin/gzip", ["-c", "--", helloFile.path], outputFile: gzFile, timeout: 30).status, 0, "gzip 压缩应成功")
        let gzOut = base.appendingPathComponent("hello_from_gz.txt")
        try expectEqual(Shell.runToFile("/usr/bin/gunzip", ["-c", "--", gzFile.path], outputFile: gzOut, timeout: 30).status, 0, "gunzip 流式解压应成功")
        try expectEqual(try Data(contentsOf: gzOut), helloContent, "gz 解压内容应一致")

        let bz2File = base.appendingPathComponent("hello.txt.bz2")
        try expectEqual(Shell.runToFile("/usr/bin/bzip2", ["-c", "--", helloFile.path], outputFile: bz2File, timeout: 30).status, 0, "bzip2 压缩应成功")
        let bz2Out = base.appendingPathComponent("hello_from_bz2.txt")
        try expectEqual(Shell.runToFile("/usr/bin/bunzip2", ["-c", "--", bz2File.path], outputFile: bz2Out, timeout: 30).status, 0, "bunzip2 流式解压应成功")
        try expectEqual(try Data(contentsOf: bz2Out), helloContent, "bz2 解压内容应一致")

        // 40f. 7zz（若本机已安装）：普通 7z、-mhe=on 加密 7z 及 -bsp1 流式输出
        let sevenZ = ["/opt/homebrew/bin/7zz", "/usr/local/bin/7zz", "/opt/homebrew/bin/7z", "/usr/local/bin/7z"]
            .first { fm.isExecutableFile(atPath: $0) }
        if let sevenZ {
            let plain7z = base.appendingPathComponent("plain.7z")
            var receivedBytes = 0
            let chunkLock = NSLock()
            let pack7 = Shell.run(sevenZ, ["a", "-t7z", "-mx=3", "-mmt=on", "-bsp1", "-y", "-spd", "-snl", "-w\(stagingDir.path)", plain7z.path, "--", ToolboxCatalog.safeArchiveOperandName("hello.txt"), ToolboxCatalog.safeArchiveOperandName("-dash.txt"), ToolboxCatalog.safeArchiveOperandName("@at.txt")], workingDirectory: srcDir, timeout: 30) { data in
                chunkLock.lock()
                receivedBytes += data.count
                chunkLock.unlock()
            }
            try expectEqual(pack7.status, 0, "7zz 普通打包应成功: \(pack7.output)")
            try expect(receivedBytes > 0, "7zz -bsp1 应触发实时输出回调")
            let out7z = base.appendingPathComponent("out_7z", isDirectory: true)
            try fm.createDirectory(at: out7z, withIntermediateDirectories: true)
            try expectEqual(Shell.run(sevenZ, ["x", "-bsp1", "-y", "-spd", "-p", "-o\(out7z.path)", plain7z.path], timeout: 30).status, 0, "7zz 解压应成功")
            try ArchiveSecurity.validateExtractedDirectory(out7z, lang: .en)
            try expectEqual(try Data(contentsOf: out7z.appendingPathComponent("hello.txt")), helloContent, "7z hello.txt 内容应一致")
            try expectEqual(try Data(contentsOf: out7z.appendingPathComponent("-dash.txt")), dashContent, "7z -dash.txt 内容应一致")
            try expectEqual(try Data(contentsOf: out7z.appendingPathComponent("@at.txt")), atContent, "7z @at.txt 内容应一致")

            let enc7z = base.appendingPathComponent("enc.7z")
            let encPack7 = Shell.run(sevenZ, ["a", "-t7z", "-mx=3", "-mmt=on", "-bsp1", "-y", "-spd", "-snl", "-ps3cr3t!@#", "-mhe=on", "-w\(stagingDir.path)", enc7z.path, "--", "hello.txt"], workingDirectory: srcDir, timeout: 30)
            try expectEqual(encPack7.status, 0, "7zz -mhe=on 加密打包应成功")
            let outEnc7Bad = base.appendingPathComponent("out_enc7_bad", isDirectory: true)
            try fm.createDirectory(at: outEnc7Bad, withIntermediateDirectories: true)
            let bad7 = Shell.run(sevenZ, ["x", "-bsp1", "-y", "-spd", "-p", "-o\(outEnc7Bad.path)", enc7z.path], timeout: 30)
            let badOutLower = bad7.output.lowercased()
            try expect(bad7.status != 0 && (badOutLower.contains("wrong password") || badOutLower.contains("encrypted")), "7zz 错密码应失败并包含密码错误提示: \(bad7.output)")
            let outEnc7Ok = base.appendingPathComponent("out_enc7_ok", isDirectory: true)
            try fm.createDirectory(at: outEnc7Ok, withIntermediateDirectories: true)
            try expectEqual(Shell.run(sevenZ, ["x", "-bsp1", "-y", "-spd", "-ps3cr3t!@#", "-o\(outEnc7Ok.path)", enc7z.path], timeout: 30).status, 0, "7zz 正确密码应解压成功")
            try ArchiveSecurity.validateExtractedDirectory(outEnc7Ok, lang: .en)
            try expectEqual(try Data(contentsOf: outEnc7Ok.appendingPathComponent("hello.txt")), helloContent, "加密 7z 解压内容应一致")
        }

        // 40g. ArchiveSecurity 放行合法内部相对符号链接，拦截越界与循环链接
        let validRoot = base.appendingPathComponent("valid_root", isDirectory: true)
        let insideDir = validRoot.appendingPathComponent("inside", isDirectory: true)
        try fm.createDirectory(at: insideDir, withIntermediateDirectories: true)
        try Data("ok".utf8).write(to: insideDir.appendingPathComponent("target.txt"))
        try fm.createSymbolicLink(atPath: insideDir.appendingPathComponent("link").path, withDestinationPath: "target.txt")
        try ArchiveSecurity.validateExtractedDirectory(validRoot, lang: .en)

        let escRoot = base.appendingPathComponent("esc_root", isDirectory: true)
        try fm.createDirectory(at: escRoot, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: escRoot.appendingPathComponent("escape").path, withDestinationPath: "../../etc/passwd")
        var escBlocked = false
        do { try ArchiveSecurity.validateExtractedDirectory(escRoot, lang: .en) } catch { escBlocked = true }
        try expect(escBlocked, "ArchiveSecurity 必须拦截越界相对符号链接")

        let cycRoot = base.appendingPathComponent("cyc_root", isDirectory: true)
        try fm.createDirectory(at: cycRoot, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: cycRoot.appendingPathComponent("loopA").path, withDestinationPath: "loopB")
        try fm.createSymbolicLink(atPath: cycRoot.appendingPathComponent("loopB").path, withDestinationPath: "loopA")
        var cycBlocked = false
        do { try ArchiveSecurity.validateExtractedDirectory(cycRoot, lang: .en) } catch { cycBlocked = true }
        try expect(cycBlocked, "ArchiveSecurity 必须拦截循环符号链接")
    }

    // MARK: - 41. 端到端图片与图标集转换工具链矩阵

    private static func testEndToEndImageConversionMatrix() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-e2e-img-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { Shell.removePathForcefully(base) }

        func writeSamplePNG(to url: URL, width: Int, height: Int) throws {
            guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(
                      data: nil,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: 0,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else {
                throw AssertionFailure(message: "无法创建 CGContext")
            }
            ctx.setFillColor(CGColor(red: 0.15, green: 0.55, blue: 0.95, alpha: 0.9))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            guard let cg = ctx.makeImage(),
                  let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
                throw AssertionFailure(message: "无法创建 PNG 输出")
            }
            CGImageDestinationAddImage(dest, cg, nil)
            try expect(CGImageDestinationFinalize(dest), "写入测试 PNG 应成功")
        }

        let srcPNG = base.appendingPathComponent("sample.png")
        try writeSamplePNG(to: srcPNG, width: 64, height: 32)

        for ext in ["png", "jpg", "heic", "icns"] {
            try expect(ToolboxCatalog.isImageURL(base.appendingPathComponent("x.\(ext)")), ".\(ext) 应被识别为图片")
        }
        for ext in ["svg", "svgz"] {
            try expect(!ToolboxCatalog.isImageURL(base.appendingPathComponent("x.\(ext)")), ".\(ext) 不应被识别为可转换位图")
        }

        for (ext, sipsFmt) in [("jpg", "jpeg"), ("heic", "heic"), ("png", "png"), ("gif", "gif"), ("bmp", "bmp")] {
            let out = base.appendingPathComponent("out.\(ext)")
            var args = ["-s", "format", sipsFmt]
            if sipsFmt == "jpeg" { args += ["-s", "formatOptions", "90"] }
            args += [srcPNG.path, "--out", out.path]
            let res = Shell.run("/usr/bin/sips", args, timeout: 30)
            try expectEqual(res.status, 0, "sips 转换 \(ext) 应成功: \(res.output)")
            guard let imgSrc = CGImageSourceCreateWithURL(out as CFURL, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(imgSrc, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int,
                  let h = props[kCGImagePropertyPixelHeight] as? Int else {
                throw AssertionFailure(message: "转换产物 \(ext) 无法解析图像尺寸")
            }
            try expectEqual(w, 64, "\(ext) 宽度应为 64")
            try expectEqual(h, 32, "\(ext) 高度应为 32")
        }

        if let cwebp = ["/opt/homebrew/bin/cwebp", "/usr/local/bin/cwebp"].first(where: { fm.isExecutableFile(atPath: $0) }) {
            func verifyWebPMagic(_ url: URL, label: String) throws {
                let data = try Data(contentsOf: url)
                try expect(data.count >= 12, "\(label) WebP 输出过小")
                let riff = String(decoding: data[0..<4], as: UTF8.self)
                let webp = String(decoding: data[8..<12], as: UTF8.self)
                try expectEqual(riff, "RIFF", "\(label) 魔数应以 RIFF 开头")
                try expectEqual(webp, "WEBP", "\(label) 魔数应包含 WEBP")
            }

            let outWebP1 = base.appendingPathComponent("from_png.webp")
            try expectEqual(Shell.run(cwebp, ["-q", "88", srcPNG.path, "-quiet", "-o", outWebP1.path], timeout: 30).status, 0, "cwebp 直接转 PNG 应成功")
            try verifyWebPMagic(outWebP1, label: "PNG->WebP")

            let tmpPNG = base.appendingPathComponent("from_heic_tmp.png")
            try expectEqual(Shell.run("/usr/bin/sips", ["-s", "format", "png", base.appendingPathComponent("out.heic").path, "--out", tmpPNG.path], timeout: 30).status, 0, "HEIC->PNG 临时转换应成功")
            let outWebP2 = base.appendingPathComponent("from_heic.webp")
            try expectEqual(Shell.run(cwebp, ["-q", "88", tmpPNG.path, "-quiet", "-o", outWebP2.path], timeout: 30).status, 0, "cwebp 转 HEIC 临时 PNG 应成功")
            try verifyWebPMagic(outWebP2, label: "HEIC->WebP")
        }

        // iconset -> iconutil -> icns 魔数校验
        let iconset = base.appendingPathComponent("demo.iconset", isDirectory: true)
        try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
        let sizes: [(String, Int)] = [
            ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
        ]
        for (name, px) in sizes {
            try writeSamplePNG(to: iconset.appendingPathComponent(name), width: px, height: px)
        }
        let icnsOut = base.appendingPathComponent("demo.icns")
        let iconRes = Shell.run("/usr/bin/iconutil", ["-c", "icns", iconset.path, "-o", icnsOut.path], timeout: 30)
        try expectEqual(iconRes.status, 0, "iconutil 生成 .icns 应成功: \(iconRes.output)")
        let icnsData = try Data(contentsOf: icnsOut)
        try expect(icnsData.count >= 8, ".icns 文件过小")
        try expectEqual(String(decoding: icnsData[0..<4], as: UTF8.self), "icns", ".icns 文件魔数应为 icns")
    }

    // MARK: - 42. 内置模板、文件夹图标资源与扩展名判定一致性

    private static func testBundledAssetsAndExtensionConsistency() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-ext-check-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        let makefile = base.appendingPathComponent("Makefile")
        let dotEnv = base.appendingPathComponent(".env")
        let reportPDF = base.appendingPathComponent("report.pdf")
        let bashrcBak = base.appendingPathComponent(".bashrc.bak")
        for f in [makefile, dotEnv, reportPDF, bashrcBak] {
            try Data("x".utf8).write(to: f)
        }

        try expect(!MenuModelBuilder.isFileWithExtensionEntry(makefile), "Makefile 无扩展名")
        try expect(!MenuModelBuilder.isFileWithExtensionEntry(dotEnv), ".env 纯点文件不应视为带扩展名")
        try expect(MenuModelBuilder.isFileWithExtensionEntry(reportPDF), "report.pdf 应识别为带扩展名文件")
        try expect(MenuModelBuilder.isFileWithExtensionEntry(bashrcBak), ".bashrc.bak 应识别为带扩展名文件")

        let plan = MenuModelBuilder.buildPlan(
            config: .default,
            isItemContext: true,
            selected: [makefile, dotEnv],
            targeted: base,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false }
        )
        let keys = plan.entries.compactMap { entry -> String? in
            if case .builtin(let item, _) = entry { return item.key }
            return nil
        }
        try expect(!keys.contains("toggleFileExtension"), "仅选 Makefile 和 .env 时不应显示切换扩展名")

        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let resDir = repoRoot.appendingPathComponent("Righty/Templates", isDirectory: true)
        let folderIconsDir = repoRoot.appendingPathComponent("Righty/FolderIcons", isDirectory: true)
        let menuIconsDir = repoRoot.appendingPathComponent("RightyExt/MenuIcons", isDirectory: true)

        func expectNonEmpty(_ url: URL, _ label: String) throws {
            let attrs = try fm.attributesOfItem(atPath: url.path)
            let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
            try expect(size > 0, "\(label) 必须存在且非空: \(url.lastPathComponent)")
        }

        for tpl in ["Blank.docx", "Blank.xlsx", "Blank.pptx", "Blank.rtf"] {
            try expectNonEmpty(resDir.appendingPathComponent(tpl), "内置模板")
        }
        for (key, _) in BuiltinFolderIcons.all {
            try expectNonEmpty(folderIconsDir.appendingPathComponent("\(key).png"), "文件夹图标 \(key)")
            try expectNonEmpty(menuIconsDir.appendingPathComponent("folder_\(key).png"), "菜单文件夹图标 @1x \(key)")
            try expectNonEmpty(menuIconsDir.appendingPathComponent("folder_\(key)@2x.png"), "菜单文件夹图标 @2x \(key)")
        }
    }

    // MARK: - 43. 缺依赖自动隐藏、发送目录复用、模板恢复与打印格式保护

    private static func testUXFixesAndSafetyGuards() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-ux-guards-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        let img1 = base.appendingPathComponent("shot.png")
        let img2 = base.appendingPathComponent("shot2.jpg")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: img1)
        try Data([0xFF, 0xD8, 0xFF]).write(to: img2)

        var cfg = RightyConfig.default
        for i in cfg.toolboxItems.indices {
            if ["compress7z", "compress7zDelete", "compressSeparate7z", "convertWebP"].contains(cfg.toolboxItems[i].key) {
                cfg.toolboxItems[i].enabled = true
            }
        }

        // 43a. 缺少 7zz / cwebp 时右键菜单自动隐藏相关项，但不误伤 ZIP / PNG / 加密压缩
        let hiddenPlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [img1, img2],
            targeted: base,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false },
            has7zTool: false,
            hasCWEBPTool: false
        )
        let hiddenKeys = Set(hiddenPlan.entries.compactMap { entry -> String? in
            if case .builtin(let item, _) = entry { return item.key }
            return nil
        })
        for k in ["compress7z", "compress7zDelete", "compressSeparate7z", "convertWebP"] {
            try expect(!hiddenKeys.contains(k), "缺少外部引擎时不应在菜单显示 \(k)")
        }
        for k in ["compressZip", "compressEncrypted", "convertPNG", "convertJPG"] {
            try expect(hiddenKeys.contains(k), "缺少 7zz/cwebp 时仍应保留原生支持的 \(k)")
        }

        // 43b. 外部引擎就绪时正常展示
        let readyPlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [img1, img2],
            targeted: base,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false },
            has7zTool: true,
            hasCWEBPTool: true
        )
        let readyKeys = Set(readyPlan.entries.compactMap { entry -> String? in
            if case .builtin(let item, _) = entry { return item.key }
            return nil
        })
        for k in ["compress7z", "compress7zDelete", "compressSeparate7z", "convertWebP"] {
            try expect(readyKeys.contains(k), "外部引擎就绪时应正常显示 \(k)")
        }

        // 43c. 发送文件到复用常用目录（默认关闭保兼容，开启后实时读取 commonDirs）
        try expectEqual(RightyConfig.default.syncSendToWithCommonDirs, false, "新配置默认应保持独立列表兼容")
        let legacyDecoded = try JSONDecoder().decode(RightyConfig.self, from: Data(#"{"showMenuIcons": true}"#.utf8))
        try expectEqual(legacyDecoded.syncSendToWithCommonDirs, false, "旧配置缺失 syncSendToWithCommonDirs 时应解码为 false")

        var syncCfg = RightyConfig.default
        syncCfg.commonDirs = [CommonDir(name: "工作区", path: "/tmp/work")]
        syncCfg.copyToDirs = [CommonDir(name: "仅复制", path: "/tmp/copy")]
        syncCfg.moveToDirs = [CommonDir(name: "仅移动", path: "/tmp/move")]
        try expectEqual(MenuModelBuilder.effectiveCopyToDirs(for: syncCfg).map(\.name), ["仅复制"], "未开启复用时应使用独立 copyToDirs")
        try expectEqual(MenuModelBuilder.effectiveMoveToDirs(for: syncCfg).map(\.name), ["仅移动"], "未开启复用时应使用独立 moveToDirs")

        syncCfg.syncSendToWithCommonDirs = true
        try expectEqual(MenuModelBuilder.effectiveCopyToDirs(for: syncCfg).map(\.name), ["工作区"], "开启复用后复制到应自动使用 commonDirs")
        try expectEqual(MenuModelBuilder.effectiveMoveToDirs(for: syncCfg).map(\.name), ["工作区"], "开启复用后移动到应自动使用 commonDirs")
        let roundTrip = try ConfigStore.validateAndDecode(try JSONEncoder().encode(syncCfg))
        try expectEqual(roundTrip.syncSendToWithCommonDirs, true, "导出导入应完整保留 syncSendToWithCommonDirs")

        // 43d. 内置空白模板恢复映射
        try expectEqual(NewFileType.builtinTemplatePath(forExt: ".DOCX"), "builtin:Blank.docx", "docx 应映射内置空白模板")
        try expectEqual(NewFileType.builtinTemplatePath(forExt: "xlsx"), "builtin:Blank.xlsx", "xlsx 应映射内置空白模板")
        try expectEqual(NewFileType.builtinTemplatePath(forExt: "pptx"), "builtin:Blank.pptx", "pptx 应映射内置空白模板")
        try expectEqual(NewFileType.builtinTemplatePath(forExt: "rtf"), "builtin:Blank.rtf", "rtf 应映射内置空白模板")
        try expectEqual(NewFileType.builtinTemplatePath(forExt: "md"), nil, "md 无内置空白模板")

        // 43e. 打印非直接 lpr 格式保护
        for name in ["report.docx", "sheet.XLSX", "deck.pptx", "notes.pages", "doc.rtf"] {
            try expect(ToolboxCatalog.isUnsupportedDirectLprFile(URL(fileURLWithPath: "/tmp/\(name)")), "\(name) 应被识别为不支持直接 lpr 打印")
        }
        for name in ["manual.pdf", "photo.png", "readme.txt", "notes.md"] {
            try expect(!ToolboxCatalog.isUnsupportedDirectLprFile(URL(fileURLWithPath: "/tmp/\(name)")), "\(name) 应允许直接 lpr 打印")
        }

        // 43f. 扩展三态文案（已启用 / 需重启访达 / 未启用）
        try expectEqual(L10n.extensionStateLabel(enabled: true, needsRestart: false, lang: .zhHans), "已启用", "正常状态中文应为已启用")
        try expectEqual(L10n.extensionStateLabel(enabled: true, needsRestart: true, lang: .zhHans), "需重启访达", "待重启状态中文应为需重启访达")
        try expectEqual(L10n.extensionStateLabel(enabled: true, needsRestart: true, lang: .en), "Restart Finder", "待重启状态英文应为 Restart Finder")
        try expectEqual(L10n.extensionStateLabel(enabled: false, needsRestart: true, lang: .en), "Disabled", "停用状态英文应为 Disabled")
    }

    // MARK: - 44. 安全加固与并发竞态回归测试

    private static func testSecurityHardeningAndConcurrencyFixes() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-sec-hardening-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { Shell.removePathForcefully(base) }

        // 44a. 单根防套娃提级绕过防护：bundle/leak -> ../secret.txt 与 bundle/root -> .. 虽在 staging 内合法，但提级前二次校验必须拦截
        let staging1 = base.appendingPathComponent("staging1", isDirectory: true)
        let evilBundle = staging1.appendingPathComponent("bundle", isDirectory: true)
        try fm.createDirectory(at: evilBundle, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: evilBundle.appendingPathComponent("leak").path, withDestinationPath: "../secret.txt")
        try fm.createSymbolicLink(atPath: evilBundle.appendingPathComponent("root").path, withDestinationPath: "..")
        try ArchiveSecurity.validateExtractedDirectory(staging1) // 以 staging 为根时该相对链接会逃过第一层检查
        var blockedSingleRootDir = false
        do {
            try ArchiveSecurity.validateSingleRootForUnwrap(evilBundle, lang: .en)
        } catch let err as NSError {
            blockedSingleRootDir = (err.code == 403)
        }
        try expect(blockedSingleRootDir, "单顶层目录内指向 ../ 的相对符号链接在提级前必须被 validateSingleRootForUnwrap 拦截")

        // 单顶层符号链接 (top_link -> .) 也必须拦截
        let staging2 = base.appendingPathComponent("staging2", isDirectory: true)
        try fm.createDirectory(at: staging2, withIntermediateDirectories: true)
        let topLink = staging2.appendingPathComponent("top_link")
        try fm.createSymbolicLink(atPath: topLink.path, withDestinationPath: ".")
        var blockedTopSymlink = false
        do {
            try ArchiveSecurity.validateSingleRootForUnwrap(topLink, lang: .en)
        } catch let err as NSError {
            blockedTopSymlink = (err.code == 403)
        }
        try expect(blockedTopSymlink, "单顶层符号链接在提级前必须被拦截")

        // 合法的单顶层目录内部相对链接（sub/inner -> ../ok.txt）仍须放行
        let staging3 = base.appendingPathComponent("staging3", isDirectory: true)
        let safeBundle = staging3.appendingPathComponent("safe_bundle", isDirectory: true)
        let safeSub = safeBundle.appendingPathComponent("sub", isDirectory: true)
        try fm.createDirectory(at: safeSub, withIntermediateDirectories: true)
        try Data("ok".utf8).write(to: safeBundle.appendingPathComponent("ok.txt"))
        try fm.createSymbolicLink(atPath: safeSub.appendingPathComponent("inner").path, withDestinationPath: "../ok.txt")
        try ArchiveSecurity.validateSingleRootForUnwrap(safeBundle, lang: .en)

        // 44b. BSD chmod 参数顺序修正（-R -- u+w）对只读文件返回 0 且无错误输出
        let roFile = base.appendingPathComponent("readonly.txt")
        try Data("ro".utf8).write(to: roFile)
        try fm.setAttributes([.posixPermissions: 0o444], ofItemAtPath: roFile.path)
        let chmodRes = Shell.run("/bin/chmod", ["-R", "--", "u+w", roFile.path], timeout: 10)
        try expectEqual(chmodRes.status, 0, "BSD chmod -R -- u+w 应成功返回 0: \(chmodRes.output)")
        let perms = (try fm.attributesOfItem(atPath: roFile.path)[.posixPermissions] as? NSNumber)?.uint16Value ?? 0
        try expect((perms & 0o200) != 0, "chmod 后应已授予拥有者写权限")

        // 44c. CutClipboardStore.updateIfMatching 防止过时粘贴任务覆盖并发新剪切的隐藏记录
        defer { CutClipboardStore.clear() }
        let fileA = base.appendingPathComponent("cutA.txt")
        let fileB = base.appendingPathComponent("cutB.txt")
        try Data("a".utf8).write(to: fileA)
        try Data("b".utf8).write(to: fileB)
        CutClipboardStore.save(paths: [fileB.path], pasteboardChangeCount: 500, hiddenByCut: true, hiddenPaths: [fileB.path])
        CutClipboardStore.clearIfMatching(pasteboardChangeCount: 499)
        let staleUpdated = CutClipboardStore.updateIfMatching(
            pasteboardChangeCount: 499,
            paths: [fileA.path],
            hiddenByCut: false,
            hiddenPaths: []
        )
        try expectEqual(staleUpdated, false, "旧粘贴任务的 changeCount 不匹配时不得覆写新剪切状态")
        try expectEqual(CutClipboardStore.allHiddenCutPaths(), [fileB.path], "新剪切的隐藏文件 B 记录必须完整保留")
        let matchingUpdated = CutClipboardStore.updateIfMatching(
            pasteboardChangeCount: 500,
            paths: [fileB.path],
            hiddenByCut: false,
            hiddenPaths: []
        )
        try expectEqual(matchingUpdated, true, "匹配的 changeCount 应允许原子更新")
        try expectEqual(CutClipboardStore.allHiddenCutPaths(), [], "更新后应清除隐藏列表")

        // 44d. VersionCompare.sanitizedReleaseURL 严格白名单拦截恶意 URL Scheme / 非官方域名
        try expectEqual(
            VersionCompare.sanitizedReleaseURL("https://github.com/dzwin/righty/releases/tag/v1.2.0"),
            "https://github.com/dzwin/righty/releases/tag/v1.2.0",
            "官方 HTTPS GitHub Release 地址应放行"
        )
        for badURL in [
            "file:///System/Applications/Calculator.app",
            "smb://attacker.local/share",
            "http://github.com/dzwin/righty/releases",
            "https://evil.com/dzwin/righty/releases",
            "https://github.com/other/repo/releases",
            "javascript:alert(1)",
        ] {
            try expectEqual(
                VersionCompare.sanitizedReleaseURL(badURL),
                VersionCompare.fallbackReleasePageURL,
                "非法或非官方更新链接必须回退到安全默认地址: \(badURL)"
            )
        }

        // 44e. Shell.run 孙子进程继承 stdout 管道时，经 poll + StopFlag 安全收尾且不阻塞不崩溃
        let startGrandchild = Date()
        let grandRes = Shell.run("/bin/sh", ["-c", "sleep 3 & echo parent_ok"], timeout: 10)
        let grandElapsed = Date().timeIntervalSince(startGrandchild)
        try expectEqual(grandRes.status, 0, "含后台孙进程的命令主进程退出码应为 0")
        try expect(grandRes.output.contains("parent_ok"), "应保留主进程输出: \(grandRes.output)")
        try expect(grandElapsed < 3.0, "读线程应经 StopFlag 及时退出而无需死等孙进程结束，实际 \(grandElapsed)s")

        // 44f. BackgroundTaskQueue.finish 先摘除再清取消表，并发 cancel 后不得残留 cancelledTaskIDs
        let raceQueue = BackgroundTaskQueue(maxConcurrent: 2)
        var createdIDs: [UUID] = []
        for idx in 0..<20 {
            let id = raceQueue.enqueue(label: "race-\(idx)") { _ in
                usleep(3_000)
            }
            createdIDs.append(id)
            if idx % 2 == 0 {
                DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.002) {
                    _ = raceQueue.cancel(id: id)
                }
            }
        }
        let deadline = Date().addingTimeInterval(4.0)
        while Date() < deadline && !raceQueue.snapshot.isEmpty {
            Thread.sleep(forTimeInterval: 0.02)
        }
        try expect(raceQueue.snapshot.isEmpty, "并发竞态队列应在 4s 内清空")
        for id in createdIDs {
            try expect(!Shell.isCancelled(taskID: id), "已结束的任务 UUID 不得残留于 Shell.cancelledTaskIDs")
        }
    }

    // MARK: - 45. MenuModelBuilder 废纸篓拦截、只读目录过滤与虚拟容器

    private static func testMenuTrashReadOnlyAndVirtualContainer() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-trash-ro-\(UUID().uuidString)", isDirectory: true)
        let roDir = base.appendingPathComponent("readonly_dir", isDirectory: true)
        let roFile = roDir.appendingPathComponent("doc.txt")
        let roSubFolder = roDir.appendingPathComponent("sub_folder", isDirectory: true)
        let roImage = roDir.appendingPathComponent("photo.png")
        let roArchive = roDir.appendingPathComponent("bundle.zip")
        try fm.createDirectory(at: roSubFolder, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: roFile)
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: roImage)
        try Data("PK".utf8).write(to: roArchive)
        defer {
            _ = try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: roDir.path)
            _ = try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: roSubFolder.path)
            try? fm.removeItem(at: base)
        }

        // 45a. 废纸篓路径检测（~/.Trash、真实主目录 .Trash、外置卷 /.Trashes，不误伤同前缀兄弟目录）
        let userTrash = ConfigStore.realHomeDirectory + "/.Trash"
        try expect(MenuModelBuilder.isTrashPath(userTrash), "~/.Trash 应命中废纸篓")
        try expect(MenuModelBuilder.isTrashPath(userTrash + "/deleted_file.txt"), "~/.Trash 子文件应命中废纸篓")
        try expect(MenuModelBuilder.isTrashPath("~/.Trash"), "波浪号 ~/.Trash 应命中废纸篓")
        try expect(MenuModelBuilder.isTrashPath("~/.Trash/sub/item.pdf"), "波浪号 ~/.Trash 子路径应命中废纸篓")
        try expect(MenuModelBuilder.isTrashPath("/Volumes/USB/.Trashes"), "外置卷 /.Trashes 应命中废纸篓")
        try expect(MenuModelBuilder.isTrashPath("/Volumes/USB/.Trashes/501/old.doc"), "外置卷 /.Trashes 子项应命中废纸篓")
        try expect(!MenuModelBuilder.isTrashPath(ConfigStore.realHomeDirectory + "/.TrashBackup/a.txt"), "同前缀兄弟目录 .TrashBackup 不应误判为废纸篓")
        try expect(!MenuModelBuilder.isTrashPath("/tmp/Trash/a.txt"), "普通 Trash 文件夹不应误判为系统废纸篓")
        try expect(MenuModelBuilder.isInTrash(selectedPaths: [], targetedPath: userTrash), "targetedPath 在废纸篓时 isInTrash 应为 true")
        try expect(MenuModelBuilder.isInTrash(selectedPaths: [userTrash + "/a.txt"], targetedPath: "/tmp"), "selectedPaths 在废纸篓时 isInTrash 应为 true")
        try expect(!MenuModelBuilder.isInTrash(selectedPaths: [roFile.path], targetedPath: roDir.path), "普通目录 isInTrash 应为 false")

        // 45b. 只读目录权限检测与菜单过滤：隐藏写入/变更项，保留只读项
        try expect(MenuModelBuilder.isDirectoryWritable(base), "普通临时目录应可写")
        try expect(!MenuModelBuilder.isDirectoryWritable(nil), "nil 目录应不可写")
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: roSubFolder.path)
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: roDir.path)
        if geteuid() != 0 {
            try expect(!MenuModelBuilder.isDirectoryWritable(roDir), "chmod 0555 只读目录应返回 isDirectoryWritable == false")
        }

        var cfg = RightyConfig.default
        for i in cfg.toolboxItems.indices {
            if cfg.toolboxItems[i].key == "openVSCode" {
                cfg.toolboxItems[i].enabled = true
            }
        }
        func keys(of plan: BuiltMenuPlan) -> Set<String> {
            Set(plan.entries.compactMap { entry -> String? in
                if case .builtin(let item, _) = entry { return item.key }
                return nil
            })
        }

        // 只读目录选中普通文件（显式传 isWritable: false，确保在任何权限环境下都覆盖过滤路径）
        let roFilePlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [roFile],
            targeted: roDir,
            appURLResolver: { desc in URL(fileURLWithPath: "/Applications/\(desc.appName ?? desc.key).app") },
            customAppExists: { _ in true },
            isWritable: false
        )
        let roFileKeys = keys(of: roFilePlan)
        try expect(roFilePlan.showCopyToMenu, "只读目录应保留「复制到」")
        try expect(!roFilePlan.showMoveToMenu, "只读目录应隐藏「移动到」")
        try expect(!roFilePlan.showFileIconMenu, "只读目录应隐藏「文件夹图标」")
        try expect(!roFilePlan.showPasteCutMenu, "只读目录应隐藏「粘贴」")
        for kept in ["copyPath", "copyName", "fileInfo", "shortcutDesktop", "airDrop", "printFiles", "generateQRCode", "openVSCode"] {
            try expect(roFileKeys.contains(kept), "只读目录选中文件应保留只读项 \(kept)")
        }
        for hidden in ["cut", "permanentDelete", "hideSelected", "toggleLock", "toggleFileExtension", "newFolderByName", "compressZip"] {
            try expect(!roFileKeys.contains(hidden), "只读目录选中文件应隐藏变更项 \(hidden)")
        }

        // 只读目录选中图片/压缩包/文件夹同样隐藏转换/解压/解散/修改图标等写入项，保留只读查看/终端/外部 App
        let roImgKeys = keys(of: MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [roImage],
            targeted: roDir,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false },
            isWritable: false
        ))
        try expect(roImgKeys.contains("setAsWallpaper") && roImgKeys.contains("fileInfo"), "只读目录图片应保留设为壁纸与文件详情")
        try expect(!roImgKeys.contains("convertPNG") && !roImgKeys.contains("convertJPG"), "只读目录图片应隐藏图片转换")

        let roArchKeys = keys(of: MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [roArchive],
            targeted: roDir,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false },
            isWritable: false
        ))
        try expect(!roArchKeys.contains("decompressHere") && !roArchKeys.contains("decompressToFolder"), "只读目录压缩包应隐藏就地解压")

        let roFolderPlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [roSubFolder],
            targeted: roDir,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false },
            isWritable: false
        )
        let roFolderKeys = keys(of: roFolderPlan)
        try expect(roFolderKeys.contains("terminal") && roFolderKeys.contains("addCommonDir") && roFolderKeys.contains("copyPath"), "只读目录文件夹应保留终端/常用目录/拷贝路径")
        try expect(!roFolderKeys.contains("dissolveFolder") && !roFolderPlan.showFileIconMenu, "只读目录文件夹应隐藏解散与文件夹图标")
        if geteuid() != 0 {
            try expect(!roFolderPlan.showPasteCutMenu, "只读子文件夹自身不可写时应隐藏粘贴")
            // 自动检测（isWritable == nil）在真实 0555 目录上也应生效
            let autoROPlan = MenuModelBuilder.buildPlan(
                config: cfg,
                isItemContext: true,
                selected: [roFile],
                targeted: roDir,
                appURLResolver: { _ in nil },
                customAppExists: { _ in false }
            )
            try expect(!autoROPlan.showMoveToMenu && autoROPlan.showCopyToMenu, "自动检测真实只读目录时应隐藏移动并保留复制")
            try expect(!keys(of: autoROPlan).contains("permanentDelete") && keys(of: autoROPlan).contains("copyPath"), "自动检测真实只读目录时应隐藏彻底删除并保留拷贝路径")
        }

        // 只读目录空白处：隐藏新建/粘贴/全部隐藏，保留常用目录与只读工具
        let roBlankPlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: false,
            selected: [],
            targeted: roDir,
            appURLResolver: { desc in URL(fileURLWithPath: "/Applications/\(desc.appName ?? desc.key).app") },
            customAppExists: { _ in false },
            isWritable: false
        )
        let roBlankKeys = keys(of: roBlankPlan)
        try expect(!roBlankPlan.showNewFileMenu && !roBlankPlan.showPasteCutMenu, "只读目录空白处应隐藏新建与粘贴")
        try expect(roBlankPlan.showCommonDirectoryMenu, "只读目录空白处应保留常用目录跳转")
        try expect(roBlankKeys.contains("copyPath") && roBlankKeys.contains("terminal") && roBlankKeys.contains("addCommonDir"), "只读目录空白处应保留只读动作")
        try expect(!roBlankKeys.contains("hideAll") && !roBlankKeys.contains("unhideAll"), "只读目录空白处应隐藏全局隐藏/取消隐藏")

        // 45c. 虚拟容器空白处（targeted == nil，如最近使用/搜索/网络）省略所有目录绑定动作
        let virtualBlankPlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: false,
            selected: [],
            targeted: nil,
            appURLResolver: { desc in URL(fileURLWithPath: "/Applications/\(desc.appName ?? desc.key).app") },
            customAppExists: { _ in true }
        )
        try expect(!virtualBlankPlan.showNewFileMenu && !virtualBlankPlan.showPasteCutMenu, "虚拟容器空白处不应显示新建或粘贴")
        try expect(virtualBlankPlan.entries.isEmpty, "虚拟容器空白处不应展示目录绑定工具项")
        try expect(MenuModelBuilder.destructiveToolboxKeys.contains("permanentDelete") && MenuModelBuilder.destructiveToolboxKeys.contains("hideAll"), "破坏性分隔线集合应包含 permanentDelete 与 hideAll")
    }

    // MARK: - 46. isFolderLikeEntry vs isPlainFolderEntry、文件夹图标范围限制与剪贴板防粘贴进剪切目录

    private static func testMenuFolderLikeIconScopingAndPasteGuard() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-folderlike-\(UUID().uuidString)", isDirectory: true)
        let realDir = base.appendingPathComponent("RealFolder", isDirectory: true)
        let nestedDir = realDir.appendingPathComponent("Child/GrandChild", isDirectory: true)
        let siblingDir = base.appendingPathComponent("SiblingFolder", isDirectory: true)
        let appPkg = base.appendingPathComponent("Sample.app", isDirectory: true)
        let regularFile = base.appendingPathComponent("notes.txt")
        let otherFile = base.appendingPathComponent("readme.md")
        try fm.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: siblingDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: appPkg.appendingPathComponent("Contents", isDirectory: true), withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: regularFile)
        try Data("# hi".utf8).write(to: otherFile)
        defer { try? fm.removeItem(at: base) }

        let symToDir = base.appendingPathComponent("FolderLink")
        let symToDirWithExt = base.appendingPathComponent("ProjectLink.v1")
        let symToFile = base.appendingPathComponent("FileLink.txt")
        let symToApp = base.appendingPathComponent("AppLink.app")
        let danglingSym = base.appendingPathComponent("BrokenLink")
        try fm.createSymbolicLink(at: symToDir, withDestinationURL: realDir)
        try fm.createSymbolicLink(at: symToDirWithExt, withDestinationURL: realDir)
        try fm.createSymbolicLink(at: symToFile, withDestinationURL: regularFile)
        try fm.createSymbolicLink(at: symToApp, withDestinationURL: appPkg)
        try fm.createSymbolicLink(atPath: danglingSym.path, withDestinationPath: "/nonexistent/righty-\(UUID().uuidString)")

        // 46a. isFolderLikeEntry vs 严格的 isPlainFolderEntry
        try expect(MenuModelBuilder.isPlainFolderEntry(realDir) && MenuModelBuilder.isFolderLikeEntry(realDir), "真实文件夹两者均应为 true")
        try expect(!MenuModelBuilder.isPlainFolderEntry(symToDir), "文件夹符号链接的 isPlainFolderEntry 必须为 false")
        try expect(MenuModelBuilder.isFolderLikeEntry(symToDir), "文件夹符号链接的 isFolderLikeEntry 必须为 true")
        try expect(!MenuModelBuilder.isFileWithExtensionEntry(symToDirWithExt), "带点后缀的文件夹符号链接不应被视为带扩展名文件")
        try expect(!MenuModelBuilder.isPrintableFileEntry(symToDirWithExt), "文件夹符号链接不应被视为可打印文件")
        try expect(!MenuModelBuilder.isFolderLikeEntry(symToFile), "指向普通文件的符号链接不是 folder-like")
        try expect(MenuModelBuilder.isPrintableFileEntry(symToFile), "指向普通文件的符号链接应保留可打印能力")
        try expect(!MenuModelBuilder.isPrintableFileEntry(symToApp), "指向 .app 包的符号链接不应判为可打印文件")
        try expect(!MenuModelBuilder.isFolderLikeEntry(appPkg) && !MenuModelBuilder.isFolderLikeEntry(symToApp), ".app 包及指向包的符号链接均不是 folder-like")
        try expect(!MenuModelBuilder.isFolderLikeEntry(danglingSym), "悬空符号链接不是 folder-like")

        // resolvedFolderURL 对真实目录、符号链接与替身均解析为目标目录，对文件/包/悬空链接返回 nil
        let normRealDir = MenuModelBuilder.normalizedPath(realDir.path)
        try expectEqual(MenuModelBuilder.resolvedFolderURL(for: realDir).map { MenuModelBuilder.normalizedPath($0.path) }, normRealDir, "真实文件夹应解析为自身")
        try expectEqual(MenuModelBuilder.resolvedFolderURL(for: symToDir).map { MenuModelBuilder.normalizedPath($0.path) }, normRealDir, "文件夹符号链接应解析为目标文件夹")
        for nonFolder in [regularFile, symToFile, appPkg, symToApp, danglingSym] {
            try expect(MenuModelBuilder.resolvedFolderURL(for: nonFolder) == nil, "\(nonFolder.lastPathComponent) 的 resolvedFolderURL 应为 nil")
        }

        // Finder Alias（书签文件）指向普通文件夹也应识别为 isFolderLikeEntry，但不是 isPlainFolderEntry
        let aliasToDir = base.appendingPathComponent("FolderAlias")
        let aliasToRODir = base.appendingPathComponent("ROFolderAlias")
        let roTargetDir = base.appendingPathComponent("ROTarget", isDirectory: true)
        try fm.createDirectory(at: roTargetDir, withIntermediateDirectories: true)
        defer { _ = try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: roTargetDir.path) }
        if let bookmark = try? realDir.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil) {
            try URL.writeBookmarkData(bookmark, to: aliasToDir)
            try expect(!MenuModelBuilder.isPlainFolderEntry(aliasToDir), "文件夹替身的 isPlainFolderEntry 必须为 false")
            try expect(MenuModelBuilder.isFolderLikeEntry(aliasToDir), "文件夹替身的 isFolderLikeEntry 必须为 true")
            try expectEqual(MenuModelBuilder.resolvedFolderURL(for: aliasToDir).map { MenuModelBuilder.normalizedPath($0.path) }, normRealDir, "文件夹替身应解析为目标文件夹")
            try expect(!MenuModelBuilder.canPasteCut(paths: [realDir.path], into: aliasToDir), "禁止将剪切的文件夹粘贴到指向其自身的访达替身")
        }
        if let roBookmark = try? roTargetDir.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil) {
            try URL.writeBookmarkData(roBookmark, to: aliasToRODir)
            try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: roTargetDir.path)
            if geteuid() != 0 {
                try expect(!MenuModelBuilder.isDirectoryWritable(aliasToRODir), "指向只读目录的访达替身应检测为不可写")
                try expect(!MenuModelBuilder.canPasteCut(paths: [regularFile.path], into: aliasToRODir), "指向只读目录的访达替身应禁止粘贴")
            }
        }

        // 选中文件夹符号链接时：不展示 dissolveFolder，但展示 terminal/addCommonDir/自定义终端/文件夹图标/粘贴
        var cfg = RightyConfig.default
        cfg.enableFileIconMenu = true
        cfg.customOpenApps = [CustomOpenApp(name: "CustomTerm", appPath: "/Applications/CustomTerm.app", isTerminal: true, enabled: true)]
        let symPlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [symToDir],
            targeted: base,
            appURLResolver: { _ in nil },
            customAppExists: { _ in true }
        )
        let symKeys = Set(symPlan.entries.compactMap { entry -> String? in
            switch entry {
            case .builtin(let item, _): return item.key
            case .customApp(let app): return "custom:\(app.name)"
            }
        })
        try expect(!symKeys.contains("dissolveFolder"), "文件夹符号链接绝不能展示「解散文件夹」")
        try expect(symKeys.contains("terminal") && symKeys.contains("addCommonDir") && symKeys.contains("custom:CustomTerm"), "文件夹符号链接应展示终端/常用目录/自定义终端")
        try expect(!symKeys.contains("printFiles") && !symKeys.contains("newFolderByName") && !symKeys.contains("toggleFileExtension"), "文件夹符号链接不应展示文件专属操作")
        try expect(symPlan.showFileIconMenu, "文件夹符号链接应显示文件夹图标菜单")
        try expect(symPlan.showPasteCutMenu, "单选可写文件夹符号链接应允许粘贴")

        // 46b. 顶层「文件夹图标」菜单限定于含文件夹的选集
        let singleFilePlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [regularFile],
            targeted: base,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false }
        )
        let multiFilePlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [regularFile, otherFile],
            targeted: base,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false }
        )
        let folderPlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [realDir],
            targeted: base,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false }
        )
        let mixedPlan = MenuModelBuilder.buildPlan(
            config: cfg,
            isItemContext: true,
            selected: [regularFile, realDir],
            targeted: base,
            appURLResolver: { _ in nil },
            customAppExists: { _ in false }
        )
        try expect(!singleFilePlan.showFileIconMenu, "单选普通文件不应显示「文件夹图标」")
        try expect(!multiFilePlan.showFileIconMenu, "多选纯普通文件不应显示「文件夹图标」")
        try expect(folderPlan.showFileIconMenu, "选中文件夹应显示「文件夹图标」")
        try expect(mixedPlan.showFileIconMenu, "混选含文件夹时应显示「文件夹图标」")

        // 46c. 目标位于被剪切文件夹自身或子目录内时抑制「粘贴」
        try expect(!MenuModelBuilder.canPasteCut(paths: [realDir.path], into: realDir), "禁止将剪切的文件夹粘贴到其自身")
        try expect(!MenuModelBuilder.canPasteCut(paths: [realDir.path], into: nestedDir), "禁止将剪切的文件夹粘贴到其深层子目录")
        try expect(!MenuModelBuilder.canPasteCut(paths: [regularFile.path, realDir.path], into: nestedDir), "批量剪切含目标祖先文件夹时必须禁止粘贴")
        try expect(MenuModelBuilder.canPasteCut(paths: [realDir.path], into: siblingDir), "剪切文件夹应允许粘贴到兄弟目录")
        try expect(MenuModelBuilder.canPasteCut(paths: [symToDir.path], into: realDir), "指向目标目录的符号链接快捷方式应允许粘贴")
        try expect(!MenuModelBuilder.canPasteCut(paths: [], into: siblingDir), "空剪切列表不应允许粘贴")
        try expect(!MenuModelBuilder.canPasteCut(paths: [regularFile.path], into: nil), "目标目录为 nil 时不应允许粘贴")
    }

    // MARK: - 47. isOnExternalVolume 内置第二 APFS 卷逻辑与单选文件名中间截断

    private static func testExternalVolumeAndMiddleTruncation() throws {
        // 47a. isOnExternalVolume：系统卷与内置第二分区（volumeIsInternal == true）均返回 false；外置卷返回 true
        try expect(!MenuModelBuilder.isOnExternalVolume(URL(fileURLWithPath: "/")), "根卷 / 不应判为外接磁盘")
        try expect(!MenuModelBuilder.isOnExternalVolume(URL(fileURLWithPath: ConfigStore.realHomeDirectory)), "主目录所在系统卷不应判为外接磁盘")

        let fm = FileManager.default
        if let volNames = try? fm.contentsOfDirectory(atPath: "/Volumes") {
            for name in volNames {
                let volURL = URL(fileURLWithPath: "/Volumes").appendingPathComponent(name)
                if let rv = try? volURL.resourceValues(forKeys: [.volumeIsRootFileSystemKey, .volumeIsInternalKey]) {
                    if rv.volumeIsRootFileSystem == true {
                        try expect(!MenuModelBuilder.isOnExternalVolume(volURL), "根卷 \(name) 不应判为外接磁盘")
                    } else if rv.volumeIsInternal == true {
                        try expect(!MenuModelBuilder.isOnExternalVolume(volURL), "内置第二卷 \(name)（volumeIsInternal == true）不应误判为外接磁盘")
                    } else if rv.volumeIsInternal == false {
                        try expect(MenuModelBuilder.isOnExternalVolume(volURL), "真实外接卷 \(name)（volumeIsInternal == false）应判为外接磁盘")
                    }
                }
            }
        }
        // 不存在的合成路径回退逻辑：/Volumes/... 视为外置，其余本地路径视为内置
        let syntheticExternal = URL(fileURLWithPath: "/Volumes/RightyFakeUSB-\(UUID().uuidString)/data.txt")
        let syntheticLocal = URL(fileURLWithPath: "/tmp/RightyFakeLocal-\(UUID().uuidString)/data.txt")
        try expect(MenuModelBuilder.isOnExternalVolume(syntheticExternal), "无法查询属性时 /Volumes/ 路径应回退判为外接磁盘")
        try expect(!MenuModelBuilder.isOnExternalVolume(syntheticLocal), "无法查询属性时本地路径应回退判为非外接磁盘")

        // 47b. singleSelectedName 中间省略（默认 28 字符）
        let exact28 = String(repeating: "a", count: 28)
        try expectEqual(MenuModelBuilder.truncatedMenuDisplayName("notes.md"), "notes.md", "短文件名不应截断")
        try expectEqual(MenuModelBuilder.truncatedMenuDisplayName(exact28), exact28, "恰好 28 字符不应截断")

        let longName = "Quarterly_Financial_Report_2026_Final_Reviewed.docx"
        let truncated = MenuModelBuilder.truncatedMenuDisplayName(longName)
        try expectEqual(truncated.count, 28, "超长文件名应中间截断至 28 字符，实际=\(truncated)")
        try expect(truncated.contains("…"), "截断结果应包含中间省略号")
        try expect(truncated.hasPrefix("Quarterly_Fin"), "截断结果应保留开头前缀: \(truncated)")
        try expect(truncated.hasSuffix("_Reviewed.docx"), "截断结果应保留末尾后缀与扩展名: \(truncated)")

        // dynamicTitle 在中英文下均使用中间截断后的名称
        let zipDesc = ToolboxCatalog.descriptor(for: "compressZip")!
        let defaultZip = ToolboxItem(key: "compressZip", name: zipDesc.name, enabled: true)
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: defaultZip, descriptor: zipDesc, allTargetsLocked: false, singleSelectedName: longName, lang: .en),
            "Compress to \"\(truncated).zip\"",
            "英文单选压缩标题应对超长文件名做中间省略"
        )
        try expectEqual(
            MenuModelBuilder.dynamicTitle(for: defaultZip, descriptor: zipDesc, allTargetsLocked: false, singleSelectedName: longName, lang: .zhHans),
            "压缩为 \"\(truncated).zip\"",
            "中文单选压缩标题应对超长文件名做中间省略"
        )
    }

    // MARK: - 48. ToolboxCatalog CUPS 直接打印白名单与终端打开模式支持矩阵

    private static func testDirectLprAllowlistAndTerminalOpenMode() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-lpr-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        // 48a. CUPS-safe 白名单：拒绝不支持直打的二进制/富文本/网页/现代图片格式，放行 PDF/纯文本/常见位图
        for rejected in [
            "archive.zip", "installer.dmg", "movie.mp4", "page.html", "page.htm",
            "photo.heic", "banner.webp", "report.docx", "sheet.xlsx", "deck.pptx",
            "notes.rtf", "doc.pages", "Archive.ZIP", "Image.HEIC", "Web.HTML",
        ] {
            try expect(
                ToolboxCatalog.isUnsupportedDirectLprFile(URL(fileURLWithPath: "/tmp/\(rejected)")),
                "\(rejected) 应被 CUPS 白名单拒绝直接 lpr 打印"
            )
        }
        for accepted in [
            "manual.pdf", "doc.PDF", "notes.txt", "README.md", "photo.png",
            "picture.jpg", "picture.JPEG", "anim.gif", "scan.tiff", "bitmap.bmp",
            "Main.swift", "config.json", "data.csv", "diagram.ps",
        ] {
            try expect(
                !ToolboxCatalog.isUnsupportedDirectLprFile(URL(fileURLWithPath: "/tmp/\(accepted)")),
                "\(accepted) 应被 CUPS 白名单允许直接 lpr 打印"
            )
        }

        // 无后缀文件：纯文本放行，含 NUL 字节的二进制可执行文件拒绝
        let plainMakefile = base.appendingPathComponent("Makefile")
        let binaryBlob = base.appendingPathComponent("my_binary")
        try Data("all:\n\techo ok\n".utf8).write(to: plainMakefile)
        try Data([0xCF, 0xFA, 0xED, 0xFE, 0x00, 0x00, 0x01, 0x00]).write(to: binaryBlob)
        try expect(!ToolboxCatalog.isUnsupportedDirectLprFile(plainMakefile), "无后缀纯文本文件应允许直接 lpr 打印")
        try expect(ToolboxCatalog.isUnsupportedDirectLprFile(binaryBlob), "含 NUL 字节的无后缀二进制文件应拒绝直接 lpr 打印")

        // 48b. 终端新窗口/新标签页模式支持矩阵
        for supported in ["terminal", "openITerm2", "openWarp", "openWezTerm"] {
            try expect(ToolboxCatalog.supportsTerminalOpenMode(for: supported), "\(supported) 应支持区分窗口/标签页模式")
        }
        for unsupported in ["openTabby", "openHyper", "openKitty", "openAlacritty", "openGhostty", "openVSCode", "copyPath", ""] {
            try expect(!ToolboxCatalog.supportsTerminalOpenMode(for: unsupported), "\(unsupported) 不应标记为支持窗口/标签页模式")
        }
    }

    // MARK: - 49. GarbledNameFixer 日文 Shift-JIS 与繁体中文 Big5 乱码修复

    private static func testGarbledNameFixerShiftJISAndBig5() throws {
        let big5Encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.big5.rawValue)
        ))

        func makeGarbled(_ original: String, from srcEnc: String.Encoding, as wrongEnc: String.Encoding) throws -> String {
            guard let raw = original.data(using: srcEnc, allowLossyConversion: false),
                  let garbled = String(data: raw, encoding: wrongEnc) else {
                throw AssertionFailure(message: "无法构造乱码测试样本: \(original)")
            }
            return garbled
        }

        // 49a. 日文 Shift-JIS（汉字与平假名，绝不能被 GB18030 生僻字抢分）
        for jpName in ["報告書.docx", "ありがとう.txt"] {
            let garbled = try makeGarbled(jpName, from: .shiftJIS, as: .isoLatin1)
            let repaired = GarbledNameFixer.repairFilename(garbled)
            try expectEqual(repaired?.0, jpName, "Shift-JIS 乱码应准确还原为「\(jpName)」")
            try expect(repaired?.1.contains("Shift-JIS") == true, "「\(jpName)」应识别为 Shift-JIS 而非 GB18030，实际=\(repaired?.1 ?? "nil")")
        }

        // 49b. 繁体中文 Big5（含普通高字节对与尾字节落入 ASCII 0x40-0x7E 的 mojibake 如「計畫.docx」）
        for twName in ["發票.pdf", "會議記錄.docx", "計畫.docx"] {
            let garbledLatin1 = try makeGarbled(twName, from: big5Encoding, as: .isoLatin1)
            let repairedLatin1 = GarbledNameFixer.repairFilename(garbledLatin1)
            try expectEqual(repairedLatin1?.0, twName, "Big5->Latin1 乱码应准确还原为「\(twName)」")
            try expect(repairedLatin1?.1.contains("Big5") == true, "「\(twName)」(Latin1) 应识别为 Big5 而非 GB18030，实际=\(repairedLatin1?.1 ?? "nil")")

            let garbledMacRoman = try makeGarbled(twName, from: big5Encoding, as: .macOSRoman)
            let repairedMacRoman = GarbledNameFixer.repairFilename(garbledMacRoman)
            try expectEqual(repairedMacRoman?.0, twName, "Big5->MacRoman 乱码应准确还原为「\(twName)」")
            try expect(repairedMacRoman?.1.contains("Big5") == true, "「\(twName)」(MacRoman) 应识别为 Big5 而非 GB18030，实际=\(repairedMacRoman?.1 ?? "nil")")
        }

        // 49c. 显式 preferredEncoding 选择器（propose 与 repairFilename）
        let planGarbled = try makeGarbled("計畫.docx", from: big5Encoding, as: .macOSRoman)
        let proposals = GarbledNameFixer.propose(for: [URL(fileURLWithPath: "/tmp/\(planGarbled)")], preferredEncoding: .big5)
        try expectEqual(proposals.first?.proposedName, "計畫.docx", "显式指定 Big5 时 propose 应准确修复「計畫.docx」")
        try expect(proposals.first?.detectedEncoding.contains("Big5") == true, "显式指定 Big5 时编码标签应包含 Big5")
    }

    // MARK: - 50. Shell.parseLastPercentage 忽略文件名内嵌 % 同时准确追踪真实进度

    private static func testShellParsePercentageIgnoresFilenames() throws {
        // 含 % 的文件名绝不能误触发进度跳变
        try expectEqual(
            Shell.parseLastPercentage(in: Data("Sale_50%_off.pdf".utf8)),
            nil,
            "纯文件名中的 50% 不应被解析为进度"
        )
        try expectEqual(
            Shell.parseLastPercentage(in: Data(" 12% + Sale_50%_off.pdf".utf8)),
            12,
            "带前导进度的 7zz 行应返回前导 12% 而忽略文件名中的 50%"
        )
        try expectEqual(
            Shell.parseLastPercentage(in: Data("  34% U docs/discount 80% off/report_99%_final.docx".utf8)),
            34,
            "路径目录与文件名中的 80% / 99% 均不应覆盖行首进度 34%"
        )
        try expectEqual(
            Shell.parseLastPercentage(in: Data("Adding Sale_50%_off.pdf (75% done)".utf8)),
            nil,
            "非行首文本后的百分比不应被误认为 7zz 进度令牌"
        )
        // 真实的 7zz 退格/回车分隔进度流应持续追踪最后一个有效进度
        try expectEqual(
            Shell.parseLastPercentage(in: Data("  0%\u{08}\u{08}\u{08}\u{08} 25% + Sale_50%_off.pdf\u{08}\u{08}\u{08}\u{08} 73% + Big_90%_Archive.zip".utf8)),
            73,
            "退格分隔的多段 7zz 输出应返回最后一段行首的 73%"
        )
        try expectEqual(
            Shell.parseLastPercentage(in: Data("\r  5% + a\r 64% + Sale_50%_off.pdf\r 98% ".utf8)),
            98,
            "回车分隔的进度输出应返回最后的 98%"
        )
        try expectEqual(
            Shell.parseLastPercentage(in: Data("100% 1  : 0% : 0 MiB / 81 MiB : temporary".utf8)),
            100,
            "7zz 结尾重命名行应返回 100% 而非冒号后的 0%"
        )
        try expectEqual(
            Shell.parseLastPercentage(in: Data("  50%x".utf8)),
            nil,
            "紧跟非空白字符的 50%x 不应解析为进度"
        )
    }

    // MARK: - 51. VersionCompare SemVer 预发布版本排序

    private static func testVersionCompareSemVerPrerelease() throws {
        try expectEqual(VersionCompare.compare("1.2.0-beta.1", "1.2.0"), .orderedAscending, "1.2.0-beta.1 应小于正式版 1.2.0")
        try expectEqual(VersionCompare.compare("1.2.0", "1.2.0-beta.1"), .orderedDescending, "正式版 1.2.0 应大于 1.2.0-beta.1")
        try expectEqual(VersionCompare.compare("1.2.0-beta.1", "1.2.0-rc.1"), .orderedAscending, "1.2.0-beta.1 应小于 1.2.0-rc.1")
        try expectEqual(VersionCompare.compare("1.2.0-rc.1", "1.2.0-beta.1"), .orderedDescending, "1.2.0-rc.1 应大于 1.2.0-beta.1")
        try expectEqual(VersionCompare.compare("1.2.0-alpha", "1.2.0-alpha.1"), .orderedAscending, "更短预发布标识应小于更长同前缀标识")
        try expectEqual(VersionCompare.compare("1.2.0-beta.2", "1.2.0-beta.11"), .orderedAscending, "数字预发布段应按数值比较 (2 < 11)")
        try expectEqual(VersionCompare.compare("1.2.0-1", "1.2.0-alpha"), .orderedAscending, "数字预发布标识应小于非数字标识")
        try expectEqual(VersionCompare.compare("v1.2.0-beta.1+build.42", "1.2.0-beta.1+other"), .orderedSame, "带 v 前缀与 +build 元数据的相同预发布版应相等")
        try expectEqual(VersionCompare.compare("1.2.0+20260101", "1.2.0"), .orderedSame, "仅构建元数据不同时版本号应相等")
    }

    // MARK: - 52. L10n.canonicalBuiltinName 恢复内置键与可移植 ~/ 默认目录

    private static func testCanonicalBuiltinNamesAndTildeDefaults() throws {
        // 52a. canonicalBuiltinName：空白、原中文键、或默认英文（忽略大小写与首尾空白）均恢复 canonicalKey
        try expectEqual(
            L10n.canonicalBuiltinName(edited: "Compress to ZIP", canonicalKey: "压缩为 ZIP", defaultEnglish: "Compress to ZIP"),
            "压缩为 ZIP",
            "编辑为默认英文名时应恢复内置中文键"
        )
        try expectEqual(
            L10n.canonicalBuiltinName(edited: "  compress to zip  ", canonicalKey: "压缩为 ZIP", defaultEnglish: "Compress to ZIP"),
            "压缩为 ZIP",
            "忽略大小写与空白的默认英文名也应恢复内置键"
        )
        try expectEqual(
            L10n.canonicalBuiltinName(edited: "   ", canonicalKey: "压缩为 ZIP", defaultEnglish: "Compress to ZIP"),
            "压缩为 ZIP",
            "空白编辑应恢复内置键"
        )
        try expectEqual(
            L10n.canonicalBuiltinName(edited: "压缩为 ZIP", canonicalKey: "压缩为 ZIP", defaultEnglish: "Compress to ZIP"),
            "压缩为 ZIP",
            "原内置键应原样保留"
        )
        try expectEqual(
            L10n.canonicalBuiltinName(edited: "  My Custom ZIP  ", canonicalKey: "压缩为 ZIP", defaultEnglish: "Compress to ZIP"),
            "My Custom ZIP",
            "自定义名称应去空白并保留"
        )

        // 各域辅助函数校验（Toolbox / NewFile / FolderIcon / CommonDir）
        let newFolderDesc = ToolboxCatalog.descriptor(for: "newFolderByName")!
        try expectEqual(
            L10n.canonicalToolboxName(edited: "New Folder per File", descriptor: newFolderDesc),
            newFolderDesc.name,
            "工具箱编辑为默认英文名时应恢复内置 canonicalKey"
        )
        try expectEqual(
            L10n.canonicalToolboxName(edited: "", descriptor: newFolderDesc),
            newFolderDesc.name,
            "工具箱清空编辑时应恢复内置 canonicalKey"
        )
        let txtType = NewFileType(name: "My Notes", ext: "txt")
        try expectEqual(
            L10n.canonicalNewFileName(edited: "Plain Text (.txt)", type: txtType),
            "文本文件 (.txt)",
            "内置扩展名类型恢复为英文默认名时应还原 canonicalKey"
        )
        try expectEqual(
            L10n.canonicalNewFileName(edited: "", type: txtType),
            "文本文件 (.txt)",
            "内置扩展名类型清空名称时应还原 canonicalKey"
        )
        let codeIcon = FolderIconItem(key: "code", name: "自定义代码", imagePath: "builtin:code")
        try expectEqual(
            L10n.canonicalFolderIconName(edited: "Code", item: codeIcon),
            "代码",
            "内置文件夹图标恢复为默认英文名应还原 canonicalKey"
        )
        let desktopDir = CommonDir(name: "My Desk", path: "~/Desktop")
        try expectEqual(
            L10n.canonicalCommonDirName(edited: "Desktop", dir: desktopDir),
            "桌面",
            "~/Desktop 恢复为 Desktop 应还原 canonicalKey"
        )

        // 52b. 默认 commonDirs 与 defaultSendToDirs() 必须使用可移植的 ~/ 主目录相对路径
        let expectedPaths = ["~/Desktop", "~/Downloads", "~/Documents"]
        let fresh = RightyConfig.default
        try expectEqual(fresh.commonDirs.map(\.path), expectedPaths, "默认 commonDirs 应使用可移植 ~/ 路径")
        try expectEqual(RightyConfig.defaultSendToDirs().map(\.path), expectedPaths, "defaultSendToDirs() 应使用可移植 ~/ 路径")
        try expectEqual(fresh.copyToDirs.map(\.path), expectedPaths, "默认 copyToDirs 应使用可移植 ~/ 路径")
        try expectEqual(fresh.moveToDirs.map(\.path), expectedPaths, "默认 moveToDirs 应使用可移植 ~/ 路径")
        for dir in fresh.commonDirs {
            try expect(!dir.path.hasPrefix("/Users/"), "默认目录不得硬编码本机 /Users/ 绝对路径: \(dir.path)")
            try expect(MenuModelBuilder.expandTildePath(dir.path).hasPrefix(ConfigStore.realHomeDirectory + "/"), "默认 ~/ 路径应正确展开到当前真实主目录")
        }
        try expectEqual(
            fresh.commonDirs.map { L10n.commonDirName(for: $0, lang: .en) },
            ["Desktop", "Downloads", "Documents"],
            "~/ 路径默认常用目录在英文界面下应正确本地化"
        )
    }

    // MARK: - 53. ConfigStore.drainCommands 60 秒过期丢弃与 PendingCommand.targetState 透传

    private static func testConfigStoreDrainCommandsExpirationAndTargetState() throws {
        let fm = FileManager.default
        let tempCmdDir = fm.temporaryDirectory.appendingPathComponent("righty-cmd-queue-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempCmdDir) }

        // 53a. PendingCommand.targetState 编解码及旧版 JSON 兼容
        let legacyJSON = Data(#"{"action":"toolbox","toolboxKey":"toggleLock","createdAt":1700000000}"#.utf8)
        let decodedLegacy = try JSONDecoder().decode(PendingCommand.self, from: legacyJSON)
        try expectEqual(decodedLegacy.targetState, nil, "旧版不含 targetState 字段的命令应解码为 nil")

        let now = Date().timeIntervalSince1970
        try expectEqual(ConfigStore.commandExpirationSeconds, 60, "命令过期阈值应为 60 秒")

        // 53b. 超过 60s 的陈旧命令自动丢弃并清理文件；新鲜命令按时间顺序返回且保留 targetState
        let expiredOld = PendingCommand(
            action: .toolbox,
            toolboxKey: "toggleLock",
            targetState: true,
            selectedPaths: ["/tmp/expired1.txt"],
            targetedPath: "/tmp",
            isContainer: false,
            createdAt: now - 120
        )
        let expiredEdge = PendingCommand(
            action: .toolbox,
            toolboxKey: "toggleFileExtension",
            targetState: false,
            selectedPaths: ["/tmp/expired2.txt"],
            targetedPath: "/tmp",
            isContainer: false,
            createdAt: now - 65
        )
        let freshLockTrue = PendingCommand(
            action: .toolbox,
            toolboxKey: "toggleLock",
            targetState: true,
            selectedPaths: ["/tmp/a.txt"],
            targetedPath: "/tmp",
            isContainer: false,
            createdAt: now - 5
        )
        let freshExtFalse = PendingCommand(
            action: .toolbox,
            toolboxKey: "toggleFileExtension",
            targetState: false,
            selectedPaths: ["/tmp/b.txt"],
            targetedPath: "/tmp",
            isContainer: false,
            createdAt: now - 1
        )
        let freshNilState = PendingCommand(
            action: .toolbox,
            toolboxKey: "copyPath",
            targetState: nil,
            selectedPaths: ["/tmp/c.txt"],
            targetedPath: "/tmp",
            isContainer: false,
            createdAt: now
        )

        for cmd in [expiredOld, expiredEdge, freshLockTrue, freshExtFalse, freshNilState] {
            try expect(ConfigStore.enqueue(cmd, in: tempCmdDir), "enqueue 应成功写入隔离队列目录")
        }

        let drained = ConfigStore.drainCommands(in: tempCmdDir)
        try expectEqual(drained.count, 3, "超过 60s 的 2 条陈旧命令应被丢弃，仅保留 3 条新鲜命令")
        try expectEqual(drained[0].toolboxKey, "toggleLock", "第 1 条新鲜命令应按时间戳排序")
        try expectEqual(drained[0].targetState, true, "drainCommands 应完整保留 targetState == true")
        try expectEqual(drained[0].selectedPaths, ["/tmp/a.txt"], "drainCommands 应保留 selectedPaths")
        try expectEqual(drained[1].toolboxKey, "toggleFileExtension", "第 2 条新鲜命令应按时间戳排序")
        try expectEqual(drained[1].targetState, false, "drainCommands 应完整保留 targetState == false")
        try expectEqual(drained[2].toolboxKey, "copyPath", "第 3 条新鲜命令应按时间戳排序")
        try expectEqual(drained[2].targetState, nil, "drainCommands 应完整保留 targetState == nil")

        let remainingAfterDrain = (try? fm.contentsOfDirectory(atPath: tempCmdDir.path)) ?? []
        try expect(remainingAfterDrain.isEmpty, "过期与已消费命令文件均应被清理，剩余=\(remainingAfterDrain)")
        try expect(ConfigStore.drainCommands(in: tempCmdDir).isEmpty, "二次 drainCommands 应为空")

        // 53c. 自定义 maxAge 边界与损坏 JSON 容错
        let midAgeCmd = PendingCommand(
            action: .toolbox,
            toolboxKey: "toggleLock",
            targetState: false,
            createdAt: now - 25
        )
        try expect(ConfigStore.enqueue(midAgeCmd, in: tempCmdDir), "enqueue 25s 前命令应成功")
        try expect(ConfigStore.drainCommands(maxAge: 10, in: tempCmdDir).isEmpty, "maxAge=10s 时 25s 前的命令应被丢弃")
        try expect(((try? fm.contentsOfDirectory(atPath: tempCmdDir.path)) ?? []).isEmpty, "自定义 maxAge 丢弃后应删除队列文件")

        try expect(ConfigStore.enqueue(midAgeCmd, in: tempCmdDir), "再次 enqueue 25s 前命令应成功")
        let keptDefault = ConfigStore.drainCommands(in: tempCmdDir)
        try expectEqual(keptDefault.count, 1, "默认 maxAge=60s 时 25s 前的命令应保留")
        try expectEqual(keptDefault.first?.targetState, false, "保留命令应 intact targetState == false")

        // 损坏的 JSON 文件不应阻塞后续有效命令
        try Data("{broken json".utf8).write(to: tempCmdDir.appendingPathComponent("000000.000000-corrupt.json"))
        try expect(ConfigStore.enqueue(freshLockTrue, in: tempCmdDir), "enqueue 有效命令应成功")
        let afterCorrupt = ConfigStore.drainCommands(in: tempCmdDir)
        try expectEqual(afterCorrupt.count, 1, "损坏的队列文件应被跳过，不影响有效命令消费")
        try expectEqual(afterCorrupt.first?.targetState, true, "有效命令的 targetState 应正常返回")
        try expect(((try? fm.contentsOfDirectory(atPath: tempCmdDir.path)) ?? []).isEmpty, "损坏队列文件消费后也应删除")
    }

    // MARK: - 54. Shell 强制清理 uchg 锁定目录、stdin F_SETNOSIGPIPE 与文件名 % 防误判

    private static func testShellForceRemoveLockedAndSigpipeAndFilenamePercent() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-shell-hard-\(UUID().uuidString)", isDirectory: true)
        let staging = base.appendingPathComponent(".righty-transfer-locked", isDirectory: true)
        let nested = staging.appendingPathComponent("nested", isDirectory: true)
        let externalTarget = base.appendingPathComponent("external_locked.txt")
        try fm.createDirectory(at: nested, withIntermediateDirectories: true)
        defer {
            _ = Shell.run("/usr/bin/chflags", ["-R", "-P", "--", "nouchg", base.path], timeout: 10)
            _ = Shell.run("/bin/chmod", ["-R", "--", "u+rwx", base.path], timeout: 10)
            try? fm.removeItem(at: base)
        }

        let lockedFile = nested.appendingPathComponent("locked.txt")
        try Data("immutable".utf8).write(to: lockedFile)
        try Data("keep-me-locked".utf8).write(to: externalTarget)
        let lockedSym = staging.appendingPathComponent("sym_to_external")
        try fm.createSymbolicLink(at: lockedSym, withDestinationURL: externalTarget)

        try expectEqual(Shell.run("/usr/bin/chflags", ["uchg", lockedFile.path, externalTarget.path], timeout: 5).status, 0, "锁定测试文件应成功")
        try expectEqual(Shell.run("/usr/bin/chflags", ["-h", "uchg", lockedSym.path], timeout: 5).status, 0, "锁定符号链接自身应成功")
        try expectEqual(Shell.run("/usr/bin/chflags", ["uchg", nested.path], timeout: 5).status, 0, "锁定嵌套目录应成功")

        Shell.removePathForcefully(staging)
        try expect(!ConfigStore.entryExists(atPath: staging.path), "Shell.removePathForcefully 必须能通过 chflags -R -P -- nouchg 彻底清理含 uchg 锁定文件与链接的暂存目录")
        try expect(MenuModelBuilder.isLockedEntry(atPath: externalTarget.path), "chflags -R -P 不得跟随符号链接解锁外部目标文件")

        // 54b. 大块 stdinData 写入立即退出的子进程时，F_SETNOSIGPIPE 应防止触发 SIGPIPE 终止宿主进程
        let bigStdin = Data(repeating: 0x42, count: 4 * 1024 * 1024)
        for _ in 0..<3 {
            let res = Shell.run("/usr/bin/true", [], timeout: 5, stdinData: bigStdin)
            try expectEqual(res.status, 0, "写入 4MB stdin 到提前退出的子进程应平稳返回而非崩溃")
        }

        // 54c. parseLastPercentage 拒绝以 "<N>% <单词>" 开头的独立文件名行，保留真实 7zz 进度行
        try expectEqual(Shell.parseLastPercentage(in: Data(" 50% off.pdf".utf8)), nil, "独立文件名 ' 50% off.pdf' 不应被误判为进度")
        try expectEqual(Shell.parseLastPercentage(in: Data(" 50% discount.txt".utf8)), nil, "独立文件名 ' 50% discount.txt' 不应被误判为进度")
        try expectEqual(
            Shell.parseLastPercentage(in: Data("99% 1 - file\r\n 50% discount.txt".utf8)),
            99,
            "末尾独立文件名行被跳过后应准确回退到前一段真实进度 99%"
        )
        try expectEqual(Shell.parseLastPercentage(in: Data(" 12% 34% 56% ".utf8)), 56, "连续进度令牌应返回末尾 56%")
        try expectEqual(Shell.parseLastPercentage(in: Data("  88%   : 0% : temp".utf8)), 88, "带冒号子进度的主进度应返回 88%")
    }

    // MARK: - 55. GarbledNameFixer 欧文/排版符号零误判与 UTF-8/Shift-JIS-MacRoman 修复

    private static func testGarbledNameFixerEuropeanZeroFPAndMultilingualMojibake() throws {
        // 55a. 11 个曾误判的真实欧文重音与排版符号文件名绝不能触发修复
        let safeFilenames = [
            "São_Paulo_Ação.pdf",
            "Informação_Coração.docx",
            "Educação_Pública.pdf",
            "Relatório_Ações.xlsx",
            "Cœur_Œuvre.txt",
            "Créé_à_Paris.docx",
            "¿Qué_Pasa?.txt",
            "item1•item2•item3.md",
            "A≠B≤C≥D.pdf",
            "café™_résumé©2026.pdf",
            "ÉÉ_Test.pdf",
        ]
        for safeName in safeFilenames {
            let res = GarbledNameFixer.repairFilename(safeName)
            try expect(res == nil, "正常文件名「\(safeName)」绝不能误判为乱码，实际=\(res.map { "\($0.0) (\($0.1))" } ?? "nil")")
        }

        // 55b. UTF-8 欧文重音乱码与韩文 UTF-8 乱码必须在自动与显式 .utf8 模式下准确还原（不得落入 GB18030）
        for original in ["Café_Résumé.pdf", "보고서_회의록.pdf"] {
            guard let raw = original.data(using: .utf8),
                  let garbled = String(data: raw, encoding: .isoLatin1) else {
                throw AssertionFailure(message: "无法构造 UTF-8->Latin1 测试样本: \(original)")
            }
            let autoFixed = GarbledNameFixer.repairFilename(garbled)
            try expectEqual(autoFixed?.0, original, "自动模式应准确还原 UTF-8 乱码「\(original)」")
            try expect(autoFixed?.1.contains("UTF-8") == true, "「\(original)」应识别为 UTF-8 而非 GB18030，实际=\(autoFixed?.1 ?? "nil")")
            let explicitFixed = GarbledNameFixer.repairFilename(garbled, preferredEncoding: .utf8)
            try expectEqual(explicitFixed?.0, original, "显式 UTF-8 模式应准确还原「\(original)」")
        }

        // 55c. Shift-JIS 片假名经 MacRoman 误解码（ÉJÉ^ÉJÉiÉeÉXÉg.md -> カタカナテスト.md）
        let jpKana = "カタカナテスト.md"
        guard let sjisData = jpKana.data(using: .shiftJIS, allowLossyConversion: false),
              let garbledMacRoman = String(data: sjisData, encoding: .macOSRoman) else {
            throw AssertionFailure(message: "无法构造 Shift-JIS->MacRoman 片假名测试样本")
        }
        let autoKana = GarbledNameFixer.repairFilename(garbledMacRoman)
        try expectEqual(autoKana?.0, jpKana, "自动模式应准确还原 Shift-JIS MacRoman 片假名乱码「\(jpKana)」")
        try expect(autoKana?.1.contains("Shift-JIS") == true, "应识别为 Shift-JIS，实际=\(autoKana?.1 ?? "nil")")
        let explicitKana = GarbledNameFixer.repairFilename(garbledMacRoman, preferredEncoding: .shiftJIS)
        try expectEqual(explicitKana?.0, jpKana, "显式 Shift-JIS 模式应准确还原「\(jpKana)」")
    }

    // MARK: - 56. MenuModelBuilder 全量黑名单/替身阻断、全量废纸篓与非目录/悬空链接边界

    private static func testMenuModelBuilderFullBlacklistAliasTrashAndEntryGuards() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-menu-adv-\(UUID().uuidString)", isDirectory: true)
        let normalDir = base.appendingPathComponent("normal", isDirectory: true)
        let blockedDir = base.appendingPathComponent("blocked", isDirectory: true)
        let appPkg = base.appendingPathComponent("Sample.app", isDirectory: true)
        try fm.createDirectory(at: normalDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: blockedDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: appPkg.appendingPathComponent("Contents", isDirectory: true), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        let blockedFile = blockedDir.appendingPathComponent("secret.txt")
        let plainFile = normalDir.appendingPathComponent("plain.txt")
        try Data("s".utf8).write(to: blockedFile)
        try Data("p".utf8).write(to: plainFile)

        // 56a. 第 300/1000 项黑名单文件必须命中（无首尾 256 抽样盲区）
        var batch1000 = (0..<1000).map { normalDir.appendingPathComponent("f_\($0).txt").path }
        batch1000[300] = blockedFile.path
        try expect(
            MenuModelBuilder.isBlacklisted(selectedPaths: batch1000, targetedPath: nil, blacklistedDirs: [blockedDir.path]),
            "1000 项选集中位于索引 300 的黑名单项绝不能被抽样漏掉"
        )

        // 56b. 指向黑名单目录的访达替身在 selectedPaths 和 targetedPath 下均应阻断
        let aliasToBlocked = base.appendingPathComponent("BlockedAlias")
        if let bm = try? blockedDir.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil) {
            try URL.writeBookmarkData(bm, to: aliasToBlocked)
            try expect(
                MenuModelBuilder.isBlacklisted(selectedPaths: [aliasToBlocked.path], targetedPath: nil, blacklistedDirs: [blockedDir.path]),
                "选中指向黑名单目录的访达替身应命中黑名单"
            )
            try expect(
                MenuModelBuilder.isBlacklisted(selectedPaths: [], targetedPath: aliasToBlocked.path, blacklistedDirs: [blockedDir.path]),
                "targetedPath 为指向黑名单目录的访达替身时应命中黑名单"
            )
        }

        // 56c. isInTrash 全量检查，第 10/20 项废纸篓路径必须命中
        var trashBatch = (0..<20).map { normalDir.appendingPathComponent("t_\($0).txt").path }
        trashBatch[10] = ConfigStore.realHomeDirectory + "/.Trash/deleted.txt"
        try expect(
            MenuModelBuilder.isInTrash(selectedPaths: trashBatch, targetedPath: nil),
            "isInTrash 不得仅检前 8 项，索引 10 的废纸篓文件必须命中"
        )

        // 56d. 悬空/循环符号链接、失效替身、普通文件与 .app 包的 isDirectoryWritable / canPasteCut / isPrintableFileEntry
        let danglingSym = base.appendingPathComponent("dangling.txt")
        let circA = base.appendingPathComponent("circ_a.txt")
        let circB = base.appendingPathComponent("circ_b.txt")
        try fm.createSymbolicLink(atPath: danglingSym.path, withDestinationPath: base.appendingPathComponent("does_not_exist.txt").path)
        try fm.createSymbolicLink(atPath: circA.path, withDestinationPath: circB.path)
        try fm.createSymbolicLink(atPath: circB.path, withDestinationPath: circA.path)

        let aliasFile = base.appendingPathComponent("PlainFileAlias")
        let symToAliasFile = base.appendingPathComponent("SymToAliasFile")
        if let fbm = try? plainFile.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil) {
            try URL.writeBookmarkData(fbm, to: aliasFile)
            try fm.createSymbolicLink(at: symToAliasFile, withDestinationURL: aliasFile)
            try expect(!MenuModelBuilder.isPrintableFileEntry(symToAliasFile), "指向访达替身的符号链接不应判为可打印文件")
        }

        let ephemeralDir = base.appendingPathComponent("ephemeral", isDirectory: true)
        try fm.createDirectory(at: ephemeralDir, withIntermediateDirectories: true)
        let brokenAlias = base.appendingPathComponent("BrokenAlias")
        if let ebm = try? ephemeralDir.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil) {
            try URL.writeBookmarkData(ebm, to: brokenAlias)
            try fm.removeItem(at: ephemeralDir)
            try expect(!MenuModelBuilder.isDirectoryWritable(brokenAlias), "失效访达替身不应判为可写目录")
            try expect(!MenuModelBuilder.canPasteCut(paths: [plainFile.path], into: brokenAlias), "不得允许粘贴到失效访达替身")
        }

        try expect(!MenuModelBuilder.isDirectoryWritable(plainFile), "普通文件不应判为可写目录")
        try expect(!MenuModelBuilder.isDirectoryWritable(appPkg), ".app 包目录不应判为可写普通目录")
        try expect(!MenuModelBuilder.isDirectoryWritable(danglingSym), "悬空符号链接不应判为可写目录")
        try expect(!MenuModelBuilder.isDirectoryWritable(circA), "循环符号链接不应判为可写目录")
        try expect(!MenuModelBuilder.canPasteCut(paths: [plainFile.path], into: plainFile), "不得允许粘贴到普通文件")
        try expect(!MenuModelBuilder.canPasteCut(paths: [plainFile.path], into: appPkg), "不得允许粘贴到 .app 包目录")
        try expect(!MenuModelBuilder.isPrintableFileEntry(danglingSym), "悬空符号链接不应判为可打印文件")
        try expect(!MenuModelBuilder.isPrintableFileEntry(circA), "循环符号链接不应判为可打印文件")
        try expect(MenuModelBuilder.resolvedFolderURL(for: URL(fileURLWithPath: "/tmp")) != nil, "/tmp 符号链接应经 POSIX realpath 正确解析为真实目录")
        try expect(MenuModelBuilder.isDirectoryWritable(URL(fileURLWithPath: "/tmp")), "/tmp 目录应判定为可写")
    }

    // MARK: - 57. VersionCompare 预发布数字反对称性与 sanitizedReleaseURL 路径遍历/用户信息拦截

    private static func testVersionCompareAntisymmetryAndReleaseURLTraversal() throws {
        try expectEqual(VersionCompare.compare("1.2.3-01", "1.2.3-1"), .orderedSame, "数值相等的预发布段 01 与 1 应判定相等")
        try expectEqual(VersionCompare.compare("1.2.3-1", "1.2.3-01"), .orderedSame, "compare 必须满足反对称性")

        for malicious in [
            "https://github.com/dzwin/righty/../../evil/repo/releases",
            "https://evil@github.com/dzwin/righty/releases",
            "https://user:pass@github.com/dzwin/righty/releases",
            "https://github.com:8443/dzwin/righty/releases",
        ] {
            try expectEqual(
                VersionCompare.sanitizedReleaseURL(malicious),
                VersionCompare.fallbackReleasePageURL,
                "恶意发布页 URL 应被拦截回退: \(malicious)"
            )
        }
        let validURL = "https://github.com/dzwin/righty/releases/tag/v1.0.1"
        try expectEqual(VersionCompare.sanitizedReleaseURL(validURL), validURL, "官方 HTTPS 发布页 URL 应放行")
    }

    // MARK: - 58. L10n.commonDirName 与 canonicalCommonDirName 尾斜杠归一化

    private static func testLocalizationTrailingSlashCommonDirs() throws {
        let desktopSlash = CommonDir(name: "桌面", path: "~/Desktop/")
        let downloadsMultiSlash = CommonDir(name: "下载", path: "~/Downloads///")
        let docsSlash = CommonDir(name: "文稿", path: "~/Documents/")

        try expectEqual(L10n.commonDirName(for: desktopSlash, lang: .en), "Desktop", "~/Desktop/ 英文名应本地化为 Desktop")
        try expectEqual(L10n.commonDirName(for: downloadsMultiSlash, lang: .en), "Downloads", "~/Downloads/// 英文名应本地化为 Downloads")
        try expectEqual(L10n.commonDirName(for: docsSlash, lang: .en), "Documents", "~/Documents/ 英文名应本地化为 Documents")

        try expectEqual(L10n.canonicalCommonDirName(edited: "Desktop", dir: desktopSlash), "桌面", "~/Desktop/ 编辑为 Desktop 应恢复 canonicalKey")
        try expectEqual(L10n.canonicalCommonDirName(edited: "Downloads", dir: downloadsMultiSlash), "下载", "~/Downloads/// 编辑为 Downloads 应恢复 canonicalKey")
        try expectEqual(L10n.canonicalCommonDirName(edited: "Documents", dir: docsSlash), "文稿", "~/Documents/ 编辑为 Documents 应恢复 canonicalKey")
    }

    // MARK: - 59. 工具链矩阵：bsdtar --null 无 ./ 前缀、unzip -P-密码、cwebp -metadata all

    private static func testToolchainTarNullUnzipDashPasswordAndCwebpMetadata() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-toolchain-adv-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { Shell.removePathForcefully(base) }

        // 59a. bsdtar --null -T - 打包 @at.txt / -dash.txt / @real.zip 时不得写入多余 "./" 前缀且不触发 @archive 合并
        let atFile = base.appendingPathComponent("@at.txt")
        let dashFile = base.appendingPathComponent("-dash.txt")
        let atRealZip = base.appendingPathComponent("@real.zip")
        try Data("at".utf8).write(to: atFile)
        try Data("dash".utf8).write(to: dashFile)
        try expectEqual(Shell.run("/usr/bin/zip", ["-q", atRealZip.path, "@at.txt"], workingDirectory: base, timeout: 10).status, 0, "构造 @real.zip 应成功")

        let tarOut = base.appendingPathComponent("clean.tar.gz")
        let nulNames = Data(["@at.txt", "-dash.txt", "@real.zip"].joined(separator: "\0").utf8) + Data([0])
        let tarRes = Shell.run("/usr/bin/bsdtar", ["-czf", tarOut.path, "-C", base.path, "--null", "-T", "-"], timeout: 15, stdinData: nulNames)
        try expectEqual(tarRes.status, 0, "bsdtar --null -T - 打包应成功: \(tarRes.output)")
        let listRes = Shell.run("/usr/bin/bsdtar", ["-tf", tarOut.path], timeout: 10)
        try expectEqual(listRes.status, 0, "读取 tar.gz 目录应成功")
        let entries = listRes.output.split(separator: "\n").map(String.init)
        try expect(entries.contains("@at.txt") && entries.contains("-dash.txt") && entries.contains("@real.zip"), "tar.gz 应保留原始文件名，实际=\(entries)")
        try expect(!entries.contains(where: { $0.hasPrefix("./") }), "bsdtar --null -T - 产物绝不能带多余 ./ 前缀，实际=\(entries)")

        // 59b. /usr/bin/unzip -P-secret 单参数支持以 '-' 开头的密码
        let dashPwdZip = base.appendingPathComponent("dash_pwd.zip")
        try expectEqual(
            Shell.run("/usr/bin/zip", ["-q", "-P-secret", dashPwdZip.path, "--", "-dash.txt"], workingDirectory: base, timeout: 10).status,
            0,
            "zip -P-secret 加密应成功"
        )
        let uzDest = base.appendingPathComponent("uz_out", isDirectory: true)
        try fm.createDirectory(at: uzDest, withIntermediateDirectories: true)
        let uzRes = Shell.run("/usr/bin/unzip", ["-P-secret", "-o", dashPwdZip.path, "-d", uzDest.path], timeout: 10)
        try expectEqual(uzRes.status, 0, "unzip -P-secret 解压以 '-' 开头密码应成功: \(uzRes.output)")
        try expect(fm.fileExists(atPath: uzDest.appendingPathComponent("-dash.txt").path), "解压后应存在 -dash.txt")

        // 59c. 若已安装 cwebp：-metadata all 应保留竖拍 JPEG 的 EXIF orientation == 6
        if let cwebp = ToolboxCatalog.findCWEBPTool() {
            guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(
                      data: nil,
                      width: 64,
                      height: 32,
                      bitsPerComponent: 8,
                      bytesPerRow: 0,
                      space: srgb,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                  ) else {
                throw AssertionFailure(message: "无法创建测试 JPEG CGContext")
            }
            ctx.setFillColor(CGColor(red: 0.2, green: 0.6, blue: 0.9, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 32))
            let jpgURL = base.appendingPathComponent("portrait_orient6.jpg")
            guard let cg = ctx.makeImage(),
                  let dest = CGImageDestinationCreateWithURL(jpgURL as CFURL, "public.jpeg" as CFString, 1, nil) else {
                throw AssertionFailure(message: "无法创建测试 JPEG 输出")
            }
            let props: [CFString: Any] = [
                kCGImagePropertyOrientation: 6,
                kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFOrientation: 6],
            ]
            CGImageDestinationAddImage(dest, cg, props as CFDictionary)
            try expect(CGImageDestinationFinalize(dest), "写入带 EXIF orientation=6 的 JPEG 应成功")

            let webpURL = base.appendingPathComponent("portrait_orient6.webp")
            let webpRes = Shell.run(cwebp, ["-q", "88", "-metadata", "all", jpgURL.path, "-quiet", "-o", webpURL.path], timeout: 20)
            try expectEqual(webpRes.status, 0, "cwebp -metadata all 转换应成功: \(webpRes.output)")
            guard let webpSrc = CGImageSourceCreateWithURL(webpURL as CFURL, nil),
                  let outProps = CGImageSourceCopyPropertiesAtIndex(webpSrc, 0, nil) as? [CFString: Any] else {
                throw AssertionFailure(message: "无法读取输出 WebP 属性")
            }
            let outOrientation = (outProps[kCGImagePropertyOrientation] as? Int)
                ?? ((outProps[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFOrientation] as? Int)
            try expectEqual(outOrientation, 6, "cwebp -metadata all 必须保留 EXIF orientation == 6")
        }
    }

    // MARK: - 60. Shell.moveItemPreservingPermissionsAndLock 跨父目录移动 0555 只读目录、uchg 锁定项与失败回滚

    private static func testShellMoveItemPreservingPermissionsAndLock() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("righty-move-perm-\(UUID().uuidString)", isDirectory: true)
        let srcParent = base.appendingPathComponent("src", isDirectory: true)
        let dstParent = base.appendingPathComponent("dst", isDirectory: true)
        try fm.createDirectory(at: srcParent, withIntermediateDirectories: true)
        try fm.createDirectory(at: dstParent, withIntermediateDirectories: true)
        defer { Shell.removePathForcefully(base) }

        func modeAndLock(_ url: URL) throws -> (mode: UInt16, locked: Bool) {
            var st = stat()
            try expectEqual(lstat(url.path, &st), 0, "lstat 应成功: \(url.path)")
            return (UInt16(st.st_mode & 0o7777), (st.st_flags & UInt32(UF_IMMUTABLE)) != 0)
        }

        // 60a. 跨父目录移动 0555 只读目录并保留目标 0555 权限
        let d0555 = srcParent.appendingPathComponent("ro_dir_0555", isDirectory: true)
        try fm.createDirectory(at: d0555, withIntermediateDirectories: true)
        try Data("payload".utf8).write(to: d0555.appendingPathComponent("a.txt"))
        try expectEqual(Shell.run("/bin/chmod", ["0555", d0555.path], timeout: 5).status, 0, "chmod 0555 应成功")
        let d0555Dst = dstParent.appendingPathComponent("ro_dir_0555", isDirectory: true)
        try Shell.moveItemPreservingPermissionsAndLock(from: d0555, to: d0555Dst)
        try expect(fm.fileExists(atPath: d0555Dst.appendingPathComponent("a.txt").path), "0555 目录内容应完整移入目标")
        let ml0555 = try modeAndLock(d0555Dst)
        try expectEqual(ml0555.mode, 0o555, "目标目录应恢复原始 0555 权限")
        try expect(!ml0555.locked, "未锁定的 0555 目录移动后仍应为未锁定")

        // 60b. 跨父目录移动 0555 + uchg 锁定目录并同时保留 0555 与 UF_IMMUTABLE
        let d0555Lock = srcParent.appendingPathComponent("ro_dir_0555_uchg", isDirectory: true)
        try fm.createDirectory(at: d0555Lock, withIntermediateDirectories: true)
        try Data("locked-dir".utf8).write(to: d0555Lock.appendingPathComponent("b.txt"))
        try expectEqual(Shell.run("/bin/chmod", ["0555", d0555Lock.path], timeout: 5).status, 0, "chmod 0555 应成功")
        try expectEqual(Shell.run("/usr/bin/chflags", ["uchg", d0555Lock.path], timeout: 5).status, 0, "chflags uchg 应成功")
        let d0555LockDst = dstParent.appendingPathComponent("ro_dir_0555_uchg", isDirectory: true)
        try Shell.moveItemPreservingPermissionsAndLock(from: d0555Lock, to: d0555LockDst)
        let ml0555Lock = try modeAndLock(d0555LockDst)
        try expectEqual(ml0555Lock.mode, 0o555, "0555+uchg 目录落盘后应恢复 0555 权限")
        try expect(ml0555Lock.locked, "0555+uchg 目录落盘后应恢复 UF_IMMUTABLE")

        // 60c. 跨父目录移动 0444 + uchg 锁定文件并保留 0444 与 UF_IMMUTABLE
        let f0444Lock = srcParent.appendingPathComponent("ro_file_0444_uchg.txt")
        try Data("locked-file".utf8).write(to: f0444Lock)
        try expectEqual(Shell.run("/bin/chmod", ["0444", f0444Lock.path], timeout: 5).status, 0, "chmod 0444 应成功")
        try expectEqual(Shell.run("/usr/bin/chflags", ["uchg", f0444Lock.path], timeout: 5).status, 0, "chflags uchg 应成功")
        let f0444LockDst = dstParent.appendingPathComponent("ro_file_0444_uchg.txt")
        try Shell.moveItemPreservingPermissionsAndLock(from: f0444Lock, to: f0444LockDst)
        let mlFile = try modeAndLock(f0444LockDst)
        try expectEqual(mlFile.mode, 0o444, "0444+uchg 文件落盘后应保留 0444 权限")
        try expect(mlFile.locked, "0444+uchg 文件落盘后应恢复 UF_IMMUTABLE")

        // 60d. 目标已存在导致 moveItem 失败时，必须完整回滚源目录的 0555 权限与 UF_IMMUTABLE 标记
        let collideSrc = srcParent.appendingPathComponent("collide_0555_uchg", isDirectory: true)
        let collideDst = dstParent.appendingPathComponent("collide_0555_uchg", isDirectory: true)
        try fm.createDirectory(at: collideSrc, withIntermediateDirectories: true)
        try fm.createDirectory(at: collideDst, withIntermediateDirectories: true)
        try expectEqual(Shell.run("/bin/chmod", ["0555", collideSrc.path], timeout: 5).status, 0, "chmod 0555 应成功")
        try expectEqual(Shell.run("/usr/bin/chflags", ["uchg", collideSrc.path], timeout: 5).status, 0, "chflags uchg 应成功")

        var didThrow = false
        do {
            try Shell.moveItemPreservingPermissionsAndLock(from: collideSrc, to: collideDst)
        } catch {
            didThrow = true
        }
        try expect(didThrow, "目标已存在时 moveItemPreservingPermissionsAndLock 必须抛出错误")
        let mlRollback = try modeAndLock(collideSrc)
        try expectEqual(mlRollback.mode, 0o555, "失败回滚后源目录必须恢复 0555 权限")
        try expect(mlRollback.locked, "失败回滚后源目录必须恢复 UF_IMMUTABLE 锁定标记")
    }

    // MARK: - 61. GarbledNameFixer 扩展欧文零误判、MacRoman/Emoji UTF-8 与 SJIS 长音符号修复

    private static func testGarbledNameFixerExtendedEuropeanAndMacRomanEmoji() throws {
        // 61a. 新增扩展欧文重音/CP1252/序数词/北欧缩写文件名绝不得误判
        let cleanEuropean = [
            "CRÉÉ_À_PARIS.pdf",
            "ÉÉ.pdf",
            "Škoda_Život.pdf",
            "Šárka_Žofie.docx",
            "ŠŠ_Test.pdf",
            "ŽŽ_Report.pdf",
            "ŠŽ_2026.pdf",
            "1ª_Edição.pdf",
            "2º_Relatório.pdf",
            "ÆØÅ_Norsk.txt",
        ]
        for safeName in cleanEuropean {
            let res = GarbledNameFixer.repairFilename(safeName)
            try expect(res == nil, "正常欧文文件名「\(safeName)」绝不能误判为乱码，实际=\(res.map { "\($0.0) (\($0.1))" } ?? "nil")")
        }

        // 61b. UTF-8 → MacRoman 欧文乱码（Caf√©.pdf -> Café.pdf，不得跌落成 GB18030）
        guard let cafeUTF8 = "Café.pdf".data(using: .utf8),
              let cafeMacRoman = String(data: cafeUTF8, encoding: .macOSRoman) else {
            throw AssertionFailure(message: "无法构造 Café.pdf UTF-8→MacRoman 样本")
        }
        let cafeFix = GarbledNameFixer.repairFilename(cafeMacRoman)
        try expectEqual(cafeFix?.0, "Café.pdf", "Caf√©.pdf 应准确还原为 Café.pdf")
        try expect(cafeFix?.1.contains("UTF-8") == true, "Caf√©.pdf 应识别为 UTF-8，实际=\(cafeFix?.1 ?? "nil")")

        // 61c. Shift-JIS 含长音符号 'ー' (0x81 0x5B -> MacRoman 'Å[') 片假名乱码
        for jpOriginal in ["データ_2026.csv", "ユーザー.txt"] {
            guard let sjis = jpOriginal.data(using: .shiftJIS, allowLossyConversion: false),
                  let garbledMR = String(data: sjis, encoding: .macOSRoman) else {
                throw AssertionFailure(message: "无法构造 Shift-JIS→MacRoman 样本: \(jpOriginal)")
            }
            let fixed = GarbledNameFixer.repairFilename(garbledMR)
            try expectEqual(fixed?.0, jpOriginal, "含长音符号的 SJIS MacRoman 乱码应准确还原为「\(jpOriginal)」")
            try expect(fixed?.1.contains("Shift-JIS") == true, "应识别为 Shift-JIS，实际=\(fixed?.1 ?? "nil")")
        }

        // 61d. 纯 Emoji UTF-8 → Latin-1 乱码（🚀_launch.png）
        guard let emojiUTF8 = "🚀_launch.png".data(using: .utf8),
              let emojiLatin1 = String(data: emojiUTF8, encoding: .isoLatin1) else {
            throw AssertionFailure(message: "无法构造 Emoji UTF-8→Latin-1 样本")
        }
        let emojiFix = GarbledNameFixer.repairFilename(emojiLatin1)
        try expectEqual(emojiFix?.0, "🚀_launch.png", "纯 Emoji UTF-8 乱码应准确还原为 🚀_launch.png")
        try expect(emojiFix?.1.contains("UTF-8") == true, "Emoji 乱码应识别为 UTF-8，实际=\(emojiFix?.1 ?? "nil")")

        // 61e. 全大写 Latin-1 形态的短 CJK GBK 乱码与 CP1252 SJIS 乱码仍须准确修复
        let gbEnc = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        for orig in ["中.txt", "中文_test.txt"] {
            guard let raw = orig.data(using: gbEnc, allowLossyConversion: false),
                  let garbled = String(data: raw, encoding: .isoLatin1) else {
                throw AssertionFailure(message: "无法构造 GBK→Latin-1 样本: \(orig)")
            }
            let fixed = GarbledNameFixer.repairFilename(garbled)
            try expectEqual(fixed?.0, orig, "短 CJK 乱码「\(garbled)」必须继续准确还原为「\(orig)」")
        }
        if let rawKanji = "漢字_test.txt".data(using: .shiftJIS, allowLossyConversion: false),
           let garbledCP = String(data: rawKanji, encoding: .windowsCP1252) {
            let fixedKanji = GarbledNameFixer.repairFilename(garbledCP)
            try expectEqual(fixedKanji?.0, "漢字_test.txt", "SJIS→CP1252 乱码「\(garbledCP)」必须继续准确还原为 漢字_test.txt")
        }
    }

    // MARK: - 62. VersionCompare.sanitizedReleaseURL 拦截反斜杠与百分号编码斜杠路径遍历

    private static func testVersionCompareSanitizedReleaseURLBackslashAndEncodedSlash() throws {
        let traversalURLs = [
            "https://github.com/dzwin/righty/releases\\..\\..\\evil",
            "https://github.com/dzwin/righty/releases/..%2f..%2f..%2fevil",
            "https://github.com/dzwin/righty/releases/..%2F..%2Fevil",
            "https://github.com/dzwin/righty/releases/..%5c..%5cevil",
            "https://github.com/dzwin/righty/releases/..%5C..%5Cevil",
        ]
        for malicious in traversalURLs {
            try expectEqual(
                VersionCompare.sanitizedReleaseURL(malicious),
                VersionCompare.fallbackReleasePageURL,
                "反斜杠/编码斜杠路径遍历 URL 必须被拦截回退: \(malicious)"
            )
        }
        let validURL = "https://github.com/dzwin/righty/releases/tag/v1.0.2"
        try expectEqual(VersionCompare.sanitizedReleaseURL(validURL), validURL, "官方 HTTPS 发布页 URL 应正常放行")
    }
}
