import AppKit
import Foundation

// 终端与编辑器启动

extension AppModel {
    private enum TerminalTabResult {
        case opened
        case notRunningOrNoWindow
        case automationDenied(isSystemEvents: Bool)
        case failed
    }

    private static func isAutomationDenied(_ result: ShellResult) -> Bool {
        let lower = result.output.lowercased()
        return lower.contains("(-1743)")
            || lower.contains("not authorized to send apple events")
    }

    private static func isSystemEventsAutomationDenied(_ result: ShellResult) -> Bool {
        result.output.lowercased().contains("system events")
    }

    private static func percentEncodedPathQueryValue(_ path: String) -> String? {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#")
        return path.addingPercentEncoding(withAllowedCharacters: allowed)
    }

    func openTerminal(_ command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        guard let directory = resolveWorkDirectory(command) else {
            AppLog.write("进入终端失败: 无法确定目录 selected=\(command.selectedPaths ?? []) targeted=\(command.targetedPath ?? "nil")")
            showAutomationPermissionAlert(appName: nil, lang: lang)
            return
        }
        let mode = snapshot.terminalOpenMode(for: "terminal")

        // 新标签页需借助 AppleScript；新窗口直接交给系统 open，由 Terminal 以该目录作为工作目录启动，不会回显 cd 命令
        if mode == .newTab {
            switch openInNewTerminalTab(directory) {
            case .opened:
                AppLog.write("进入终端: mode=newTab path=\(directory.path) status=0")
                return
            case .automationDenied(let isSystemEvents):
                let targetApp = isSystemEvents
                    ? L10n.t("系统事件", "System Events", lang: lang)
                    : L10n.t("终端", "Terminal", lang: lang)
                AppLog.write("进入终端新标签页失败: \(targetApp)自动化权限被拒绝，已改用新窗口并提示授权")
                showAutomationPermissionAlert(appName: targetApp, lang: lang)
            case .notRunningOrNoWindow, .failed:
                break
            }
        }

        let result = Shell.run("/usr/bin/open", ["-a", "Terminal", directory.path], lang: lang)
        let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        AppLog.write("进入终端: mode=\(mode.rawValue) path=\(directory.path) status=\(result.status) out=\(output)")
        if result.status != 0 {
            showErrorAlert(
                title: L10n.t("进入终端失败", "Failed to Open Terminal", lang: lang),
                message: output.isEmpty ? directory.path : output
            )
        }
    }

    /// 在已有的 Terminal 窗口里新开标签页。
    /// macOS 26+ 使用原生 `do script in new tab`；macOS 14/15 无该语法，改为在已授辅助功能权限时用 Cmd+T + selected tab 兼容执行。
    private func openInNewTerminalTab(_ directory: URL) -> TerminalTabResult {
        let running = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.apple.Terminal" && !$0.isTerminated
        }
        guard running else { return .notRunningOrNoWindow }

        let osMajor = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        if osMajor >= 26 {
            let modernScript = """
            on run argv
                set targetDir to item 1 of argv
                tell application "Terminal"
                    if (count of windows) is 0 then return "none"
                    activate
                    do script in new tab (" cd " & quoted form of targetDir & " && \(Self.terminalResetCommand)")
                    return "ok"
                end tell
            end run
            """
            let osa = AppleScriptRunner.run(modernScript, arguments: [directory.path])
            if osa.status == 0 {
                if osa.output.contains("ok") { return .opened }
                if osa.output.contains("none") { return .notRunningOrNoWindow }
            }
            if Self.isAutomationDenied(osa) {
                return .automationDenied(isSystemEvents: Self.isSystemEventsAutomationDenied(osa))
            }
            AppLog.write("终端新标签页(原生)失败: status=\(osa.status) out=\(osa.output.trimmingCharacters(in: .whitespacesAndNewlines))")
        }

        // macOS 14 / 15 兼容路径：仅在已授予辅助功能权限时用 Cmd+T 新建标签页
        guard CloudMenuMonitor.isAccessibilityGranted else {
            AppLog.write("终端新标签页(macOS \(osMajor))回退: 未授予辅助功能权限，已改为 open -a Terminal")
            return .failed
        }
        let legacyScript = """
        on run argv
            set targetDir to item 1 of argv
            tell application "Terminal"
                if (count of windows) is 0 then return "none"
                activate
            end tell
            tell application "System Events"
                tell process "Terminal"
                    keystroke "t" using {command down}
                end tell
            end tell
            delay 0.15
            tell application "Terminal"
                do script (" cd " & quoted form of targetDir & " && \(Self.terminalResetCommand)") in selected tab of front window
                return "ok"
            end tell
        end run
        """
        let fallback = AppleScriptRunner.run(legacyScript, arguments: [directory.path])
        if fallback.status == 0 {
            if fallback.output.contains("ok") { return .opened }
            if fallback.output.contains("none") { return .notRunningOrNoWindow }
        }
        if Self.isAutomationDenied(fallback) {
            return .automationDenied(isSystemEvents: Self.isSystemEventsAutomationDenied(fallback))
        }
        AppLog.write("终端新标签页(兼容)失败: status=\(fallback.status) out=\(fallback.output.trimmingCharacters(in: .whitespacesAndNewlines))")
        return .failed
    }

    /// 清屏并清掉滚动缓冲区，上滑也看不到启动时敲入的 cd 命令
    static let terminalResetCommand = #"printf '\\033[H\\033[2J\\033[3J'"#

    func openTerminalApp(key: String? = nil, appURL: URL, directory: URL, mode: TerminalOpenMode, displayName: String, snapshot: RightyConfig) {
        let lang = snapshot.language
        let lowerName = appURL.deletingPathExtension().lastPathComponent.lowercased()

        func failLaunch(_ output: String) {
            showErrorAlert(
                title: L10n.t("\(displayName)失败", "\(displayName) Failed", lang: lang),
                message: output.isEmpty ? L10n.t("无法启动 \(appURL.lastPathComponent)", "Could not launch \(appURL.lastPathComponent)", lang: lang) : output
            )
        }

        // 系统 Terminal.app（当用户通过自定义 App 添加时也复用原生 AppleScript 精确模式）
        if lowerName == "terminal" {
            var cmd = PendingCommand(action: .toolbox)
            cmd.targetedPath = directory.path
            cmd.isContainer = true
            var overrideSnapshot = snapshot
            overrideSnapshot.terminalOpenModes["terminal"] = mode
            openTerminal(cmd, snapshot: overrideSnapshot)
            return
        }

        // iTerm2：用 AppleScript 区分新窗口 / 新标签页；权限被拒或失败时只回退 open -a，绝不走 -na 产生双实例
        if key == "openITerm2" || lowerName.contains("iterm") {
            let wasRunning = NSWorkspace.shared.runningApplications.contains {
                $0.bundleIdentifier == "com.googlecode.iterm2" && !$0.isTerminated
            }
            let script: String
            if !wasRunning {
                script = """
                on run argv
                    set targetDir to item 1 of argv
                    tell application "iTerm"
                        activate
                        if (count of windows) > 0 then
                            tell current session of current window
                                write text (" cd " & quoted form of targetDir & " && \(Self.terminalResetCommand)")
                            end tell
                        else
                            set newWin to (create window with default profile)
                            tell current session of newWin
                                write text (" cd " & quoted form of targetDir & " && \(Self.terminalResetCommand)")
                            end tell
                        end if
                    end tell
                end run
                """
            } else {
                switch mode {
                case .newWindow:
                    script = """
                    on run argv
                        set targetDir to item 1 of argv
                        tell application "iTerm"
                            set newWin to (create window with default profile)
                            tell current session of newWin
                                write text (" cd " & quoted form of targetDir & " && \(Self.terminalResetCommand)")
                            end tell
                            activate
                        end tell
                    end run
                    """
                case .newTab:
                    script = """
                    on run argv
                        set targetDir to item 1 of argv
                        tell application "iTerm"
                            if (count of windows) > 0 then
                                tell current window
                                    create tab with default profile
                                    tell current session
                                        write text (" cd " & quoted form of targetDir & " && \(Self.terminalResetCommand)")
                                    end tell
                                end tell
                            else
                                set newWin to (create window with default profile)
                                tell current session of newWin
                                    write text (" cd " & quoted form of targetDir & " && \(Self.terminalResetCommand)")
                                end tell
                            end if
                            activate
                        end tell
                    end run
                    """
                }
            }
            let osa = AppleScriptRunner.run(script, arguments: [directory.path])
            if osa.status == 0 {
                AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=0")
                return
            }
            AppLog.write("\(displayName) AppleScript 失败: status=\(osa.status) out=\(osa.output.trimmingCharacters(in: .whitespacesAndNewlines))")
            if Self.isAutomationDenied(osa) {
                let targetApp = Self.isSystemEventsAutomationDenied(osa)
                    ? L10n.t("系统事件", "System Events", lang: lang)
                    : "iTerm2"
                showAutomationPermissionAlert(appName: targetApp, lang: lang)
            }
            // 安全回退 open -a 复用单实例，避免 open -na --args 启动损坏的重复 Dock 图标
            let fallback = Shell.run("/usr/bin/open", ["-a", appURL.path, directory.path], lang: lang)
            let fallbackOut = fallback.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName)(fallback open -a): path=\(directory.path) status=\(fallback.status) out=\(fallbackOut)")
            if fallback.status != 0 && !Self.isAutomationDenied(osa) {
                failLaunch(fallbackOut)
            }
            return
        }

        // Warp / Warp Preview：显式传入 -a <appURL.path> 确保 Preview 版也能精准接收 warp:// 链接
        if key == "openWarp" || lowerName.contains("warp") {
            if let encoded = Self.percentEncodedPathQueryValue(directory.path) {
                let action = (mode == .newWindow) ? "new_window" : "new_tab"
                let urlStr = "warp://action/\(action)?path=\(encoded)"
                let res = Shell.run("/usr/bin/open", ["-a", appURL.path, urlStr], lang: lang)
                if res.status == 0 {
                    AppLog.write("\(displayName): mode=\(mode.rawValue) url=\(urlStr) status=0")
                    return
                }
            }
            let fallback = Shell.run("/usr/bin/open", ["-a", appURL.path, directory.path], lang: lang)
            let output = fallback.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName)(fallback): path=\(directory.path) status=\(fallback.status) out=\(output)")
            if fallback.status != 0 {
                failLaunch(output)
            }
            return
        }

        // Ghostty：已运行时用 open -a 复用单实例避免 Dock 出现重复图标
        if key == "openGhostty" || lowerName == "ghostty" {
            let isRunning = NSWorkspace.shared.runningApplications.contains {
                $0.bundleIdentifier == "com.mitchellh.ghostty" && !$0.isTerminated
            }
            let args: [String]
            if isRunning {
                args = ["-a", appURL.path, directory.path]
            } else if mode == .newWindow {
                args = ["-na", appURL.path, "--args", "--working-directory=\(directory.path)"]
            } else {
                args = ["-a", appURL.path, directory.path]
            }
            let res = Shell.run("/usr/bin/open", args, lang: lang)
            let output = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName): mode=\(mode.rawValue) running=\(isRunning) path=\(directory.path) status=\(res.status) out=\(output)")
            if res.status != 0 {
                failLaunch(output)
            }
            return
        }

        // Kitty：已运行时直接走内置 kitty --single-instance，避免 open -a 吞掉 --args
        if key == "openKitty" || lowerName.contains("kitty") {
            let isRunning = NSWorkspace.shared.runningApplications.contains {
                $0.bundleIdentifier == "net.kovidgoyal.kitty" && !$0.isTerminated
            }
            let kittyBin = appURL.appendingPathComponent("Contents/MacOS/kitty").path
            if isRunning && FileManager.default.isExecutableFile(atPath: kittyBin) {
                let cliArgs = ["-1", "--detach", "-d", directory.path]
                let cliRes = Shell.run(kittyBin, cliArgs, timeout: 10, lang: lang)
                if cliRes.status == 0 {
                    _ = Shell.run("/usr/bin/open", ["-a", appURL.path], timeout: 10, lang: lang)
                    AppLog.write("\(displayName)(cli): mode=\(mode.rawValue) path=\(directory.path) status=0")
                    return
                }
            }
            let args = ["-na", appURL.path, "--args", "--directory", directory.path]
            let res = Shell.run("/usr/bin/open", args, lang: lang)
            let output = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=\(res.status) out=\(output)")
            if res.status != 0 {
                failLaunch(output)
            }
            return
        }

        // WezTerm：已运行时优先调用内置 wezterm cli spawn，准确区分新窗口 / 新标签页
        if key == "openWezTerm" || lowerName.contains("wezterm") {
            let isRunning = NSWorkspace.shared.runningApplications.contains {
                $0.bundleIdentifier == "com.github.wez.wezterm" && !$0.isTerminated
            }
            let wezBin = appURL.appendingPathComponent("Contents/MacOS/wezterm").path
            if isRunning && FileManager.default.isExecutableFile(atPath: wezBin) {
                let spawnArgs = (mode == .newWindow)
                    ? ["cli", "spawn", "--new-window", "--cwd", directory.path]
                    : ["cli", "spawn", "--cwd", directory.path]
                let cliRes = Shell.run(wezBin, spawnArgs, timeout: 10, lang: lang)
                if cliRes.status == 0 {
                    _ = Shell.run("/usr/bin/open", ["-a", appURL.path], timeout: 10, lang: lang)
                    AppLog.write("\(displayName)(cli): mode=\(mode.rawValue) path=\(directory.path) status=0")
                    return
                }
            }
            let args = ["-na", appURL.path, "--args", "start", "--cwd", directory.path]
            let res = Shell.run("/usr/bin/open", args, lang: lang)
            let output = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=\(res.status) out=\(output)")
            if res.status != 0 {
                failLaunch(output)
            }
            return
        }

        // Alacritty：已运行时通过 msg create-window 避免 open -a 吞掉 --args，未运行时直接 -na 启动
        if key == "openAlacritty" || lowerName.contains("alacritty") {
            let isRunning = NSWorkspace.shared.runningApplications.contains {
                $0.bundleIdentifier == "org.alacritty" && !$0.isTerminated
            }
            let alacrittyBin = appURL.appendingPathComponent("Contents/MacOS/alacritty").path
            if isRunning && FileManager.default.isExecutableFile(atPath: alacrittyBin) {
                let msgRes = Shell.run(alacrittyBin, ["msg", "create-window", "--working-directory", directory.path], timeout: 10, lang: lang)
                if msgRes.status == 0 {
                    _ = Shell.run("/usr/bin/open", ["-a", appURL.path], timeout: 10, lang: lang)
                    AppLog.write("\(displayName)(msg): path=\(directory.path) status=0")
                    return
                }
            }
            let res = Shell.run("/usr/bin/open", ["-na", appURL.path, "--args", "--working-directory", directory.path], lang: lang)
            let output = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=\(res.status) out=\(output)")
            if res.status != 0 {
                failLaunch(output)
            }
            return
        }

        // Electron 终端（Tabby / Hyper）：禁用 open -na --args <dir> 以免撞单实例锁或丢目录参数
        if key == "openTabby" || lowerName.contains("tabby") || key == "openHyper" || lowerName == "hyper" {
            let result = Shell.run("/usr/bin/open", ["-a", appURL.path, directory.path], lang: lang)
            let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=\(result.status) out=\(output)")
            if result.status != 0 {
                failLaunch(output)
            }
            return
        }

        // 通用自定义终端
        let args: [String]
        if mode == .newWindow {
            args = ["-na", appURL.path, "--args", directory.path]
        } else {
            args = ["-a", appURL.path, directory.path]
        }
        let result = Shell.run("/usr/bin/open", args, lang: lang)
        let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=\(result.status) out=\(output)")
        if result.status != 0 {
            failLaunch(output)
        }
    }

    func openInApp(_ descriptor: ToolboxDescriptor, command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        let displayName: String = {
            if let item = snapshot.toolboxItems.first(where: { $0.key == descriptor.key }) {
                return L10n.toolboxName(for: item, descriptor: descriptor, lang: lang)
            }
            return L10n.toolboxName(for: ToolboxItem(key: descriptor.key, name: descriptor.name), descriptor: descriptor, lang: lang)
        }()
        guard let appURL = ToolboxCatalog.appURL(for: descriptor) else {
            AppLog.write("\(descriptor.name)失败: 没有找到应用")
            showErrorAlert(
                title: L10n.t("\(displayName)失败", "\(displayName) Failed", lang: lang),
                message: L10n.t(
                    "未找到已安装的 \(descriptor.appName ?? descriptor.name)。",
                    "Could not find installed app \(descriptor.appName ?? displayName).",
                    lang: lang
                )
            )
            return
        }
        let urls = selectedURLs(command)
        if descriptor.isTerminalApp {
            guard let dir = resolveWorkDirectory(command) ?? urls.first?.deletingLastPathComponent() else {
                AppLog.write("\(descriptor.name)失败: 没有目标目录")
                showAutomationPermissionAlert(appName: nil, lang: lang)
                return
            }
            let mode = snapshot.terminalOpenMode(for: descriptor.key)
            openTerminalApp(key: descriptor.key, appURL: appURL, directory: dir, mode: mode, displayName: displayName, snapshot: snapshot)
            return
        }

        let targets: [URL]
        if !urls.isEmpty {
            targets = urls
        } else if let dir = resolveWorkDirectory(command) {
            targets = [dir]
        } else {
            targets = []
        }
        guard !targets.isEmpty else {
            AppLog.write("\(descriptor.name)失败: 没有目标路径")
            showAutomationPermissionAlert(appName: nil, lang: lang)
            return
        }

        // Obsidian 忽略普通 open -a 路径参数，改用官方 obsidian://open?path=... URI 方案
        if descriptor.key == "openObsidian" || descriptor.appBundleID == "md.obsidian" {
            var failures: [String] = []
            for target in targets {
                if let encoded = Self.percentEncodedPathQueryValue(target.path) {
                    let uri = "obsidian://open?path=\(encoded)"
                    let res = Shell.run("/usr/bin/open", ["-a", appURL.path, uri], lang: lang)
                    let out = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
                    AppLog.write("\(descriptor.name)(uri): path=\(target.path) status=\(res.status) out=\(out)")
                    if res.status != 0 {
                        failures.append(out.isEmpty ? target.lastPathComponent : out)
                    }
                }
            }
            if !failures.isEmpty {
                showErrorAlert(
                    title: L10n.t("\(displayName)失败", "\(displayName) Failed", lang: lang),
                    message: failures.prefix(3).joined(separator: "\n")
                )
            }
            return
        }

        let result = Shell.run("/usr/bin/open", ["-a", appURL.path] + targets.map(\.path), lang: lang)
        let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        AppLog.write("\(descriptor.name): paths=\(AppLog.summarize(paths: targets.map(\.path))) status=\(result.status) out=\(output)")
        if result.status != 0 {
            showErrorAlert(
                title: L10n.t("\(displayName)失败", "\(displayName) Failed", lang: lang),
                message: output.isEmpty ? L10n.t("无法启动 \(appURL.lastPathComponent)", "Could not launch \(appURL.lastPathComponent)", lang: lang) : output
            )
        }
    }

    func openCustomApp(appPath: String, isTerminal: Bool, command: PendingCommand, snapshot: RightyConfig) {
        let lang = snapshot.language
        guard FileManager.default.fileExists(atPath: appPath) else {
            AppLog.write("自定义 App 失败: 应用不存在 \(appPath)")
            showErrorAlert(
                title: L10n.t("无法打开应用", "Unable to Open App", lang: lang),
                message: L10n.t("未找到已配置的应用程序：\n\(appPath)", "Configured application not found:\n\(appPath)", lang: lang)
            )
            return
        }
        let urls = selectedURLs(command)
        if isTerminal {
            guard let dir = resolveWorkDirectory(command) ?? urls.first?.deletingLastPathComponent() else {
                AppLog.write("自定义终端失败: 没有目标目录 \(appPath)")
                showAutomationPermissionAlert(appName: nil, lang: lang)
                return
            }
            let appURL = URL(fileURLWithPath: appPath)
            let customConfig = snapshot.customOpenApps.first { $0.appPath == appPath }
            let mode = customConfig?.terminalOpenMode ?? .newTab
            let displayName = customConfig?.name ?? appURL.deletingPathExtension().lastPathComponent
            openTerminalApp(appURL: appURL, directory: dir, mode: mode, displayName: displayName, snapshot: snapshot)
            return
        }
        let targets: [URL]
        if !urls.isEmpty {
            targets = urls
        } else if let dir = resolveWorkDirectory(command) {
            targets = [dir]
        } else {
            targets = []
        }
        guard !targets.isEmpty else {
            AppLog.write("自定义 App 失败: 没有目标路径 \(appPath)")
            showAutomationPermissionAlert(appName: nil, lang: lang)
            return
        }

        // 自定义添加 Obsidian 时同样走 URI 协议
        let appURL = URL(fileURLWithPath: appPath)
        if Bundle(url: appURL)?.bundleIdentifier == "md.obsidian"
            || appURL.deletingPathExtension().lastPathComponent.lowercased() == "obsidian" {
            var failures: [String] = []
            for target in targets {
                if let encoded = Self.percentEncodedPathQueryValue(target.path) {
                    let res = Shell.run("/usr/bin/open", ["-a", appPath, "obsidian://open?path=\(encoded)"], lang: lang)
                    if res.status != 0 {
                        let out = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
                        failures.append(out.isEmpty ? target.lastPathComponent : out)
                    }
                }
            }
            if !failures.isEmpty {
                showErrorAlert(title: L10n.t("打开应用失败", "Failed to Open App", lang: lang), message: failures.prefix(3).joined(separator: "\n"))
            }
            return
        }

        let result = Shell.run("/usr/bin/open", ["-a", appPath] + targets.map(\.path), lang: lang)
        let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        AppLog.write("自定义 App(\(appURL.lastPathComponent)): paths=\(AppLog.summarize(paths: targets.map(\.path))) status=\(result.status)")
        if result.status != 0 {
            showErrorAlert(
                title: L10n.t("打开应用失败", "Failed to Open App", lang: lang),
                message: output.isEmpty ? appPath : output
            )
        }
    }
}
