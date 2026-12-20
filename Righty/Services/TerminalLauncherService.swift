import AppKit
import Foundation

// 终端与编辑器启动

extension AppModel {
    func openTerminal(_ command: PendingCommand, snapshot: RightyConfig) {
        guard let directory = resolveWorkDirectory(command) else {
            AppLog.write("进入终端失败: 无法确定目录 selected=\(command.selectedPaths ?? []) targeted=\(command.targetedPath ?? "nil")")
            showErrorAlert(title: "进入终端失败", message: "无法确定当前访达目录，请确认已允许小右键控制访达。")
            return
        }
        let mode = snapshot.terminalOpenMode(for: "terminal")
        let wasRunning = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.apple.Terminal" && !$0.isTerminated
        }
        let script: String
        if !wasRunning {
            // 冷启动时 Terminal.app 会自动创建一个默认窗口，直接复用它避免同时弹出两个窗口
            script = """
            on run argv
                set targetDir to item 1 of argv
                tell application "Terminal"
                    activate
                    if (count of windows) > 0 then
                        do script (" cd " & quoted form of targetDir & " && clear") in front window
                    else
                        do script (" cd " & quoted form of targetDir & " && clear")
                    end if
                end tell
            end run
            """
        } else {
            switch mode {
            case .newWindow:
                // 先 do script 再 activate，避免 Terminal 已运行但无窗口时 activate 额外触发空窗口
                script = """
                on run argv
                    set targetDir to item 1 of argv
                    tell application "Terminal"
                        do script (" cd " & quoted form of targetDir & " && clear")
                        activate
                    end tell
                end run
                """
            case .newTab:
                script = """
                on run argv
                    set targetDir to item 1 of argv
                    tell application "Terminal"
                        if (count of windows) > 0 then
                            do script in new tab (" cd " & quoted form of targetDir & " && clear")
                        else
                            do script (" cd " & quoted form of targetDir & " && clear")
                        end if
                        activate
                    end tell
                end run
                """
            }
        }

        let osa = AppleScriptRunner.run(script, arguments: [directory.path])
        if osa.status == 0 {
            AppLog.write("进入终端: mode=\(mode.rawValue) path=\(directory.path) status=0")
            return
        }

        // 若未授予 Terminal 自动化权限或旧版不支持 do script in new tab，自动降级为 open -a
        let fallback = Shell.run("/usr/bin/open", ["-a", "Terminal", directory.path])
        let output = fallback.output.trimmingCharacters(in: .whitespacesAndNewlines)
        AppLog.write("进入终端(fallback): mode=\(mode.rawValue) path=\(directory.path) osaStatus=\(osa.status) status=\(fallback.status) out=\(output)")
        if fallback.status != 0 {
            showErrorAlert(title: "进入终端失败", message: output.isEmpty ? directory.path : output)
        }
    }

    func openTerminalApp(key: String? = nil, appURL: URL, directory: URL, mode: TerminalOpenMode, displayName: String) {
        let lowerName = appURL.deletingPathExtension().lastPathComponent.lowercased()

        // 系统 Terminal.app（当用户通过自定义 App 添加时也复用原生 AppleScript 精确模式）
        if lowerName == "terminal" {
            var cmd = PendingCommand(action: .toolbox)
            cmd.targetedPath = directory.path
            cmd.isContainer = true
            var overrideSnapshot = RightyConfig.default
            overrideSnapshot.terminalOpenModes["terminal"] = mode
            openTerminal(cmd, snapshot: overrideSnapshot)
            return
        }

        // iTerm2：用 AppleScript 区分新窗口 / 新标签页，冷启动时复用默认窗口避免开两个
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
                                write text (" cd " & quoted form of targetDir & " && clear")
                            end tell
                        else
                            set newWin to (create window with default profile)
                            tell current session of newWin
                                write text (" cd " & quoted form of targetDir & " && clear")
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
                                write text (" cd " & quoted form of targetDir & " && clear")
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
                                        write text (" cd " & quoted form of targetDir & " && clear")
                                    end tell
                                end tell
                            else
                                set newWin to (create window with default profile)
                                tell current session of newWin
                                    write text (" cd " & quoted form of targetDir & " && clear")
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
        }

        // Warp：官方 URL Scheme 区分 new_window / new_tab
        if key == "openWarp" || lowerName == "warp" {
            var allowed = CharacterSet.urlQueryAllowed
            allowed.remove(charactersIn: "&+=?#")
            if let encoded = directory.path.addingPercentEncoding(withAllowedCharacters: allowed) {
                let action = (mode == .newWindow) ? "new_window" : "new_tab"
                let urlStr = "warp://action/\(action)?path=\(encoded)"
                let res = Shell.run("/usr/bin/open", [urlStr])
                if res.status == 0 {
                    AppLog.write("\(displayName): mode=\(mode.rawValue) url=\(urlStr) status=0")
                    return
                }
            }
        }

        // Ghostty：newTab 复用已有窗口开新标签页，newWindow 启动新窗口并指定工作目录
        if key == "openGhostty" || lowerName == "ghostty" {
            let args: [String] = (mode == .newWindow)
                ? ["-na", appURL.path, "--args", "--working-directory=\(directory.path)"]
                : ["-a", appURL.path, directory.path]
            let res = Shell.run("/usr/bin/open", args)
            let output = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=\(res.status) out=\(output)")
            if res.status != 0 {
                showErrorAlert(title: "\(displayName)失败", message: output.isEmpty ? "无法启动 \(appURL.lastPathComponent)" : output)
            }
            return
        }

        // Kitty：官方 CLI 参数 --directory
        if lowerName.contains("kitty") {
            let args = (mode == .newWindow)
                ? ["-na", appURL.path, "--args", "--directory", directory.path]
                : ["-a", appURL.path, "--args", "--directory", directory.path]
            let res = Shell.run("/usr/bin/open", args)
            let output = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=\(res.status) out=\(output)")
            if res.status != 0 {
                showErrorAlert(title: "\(displayName)失败", message: output.isEmpty ? "无法启动 \(appURL.lastPathComponent)" : output)
            }
            return
        }

        // WezTerm：官方 CLI 参数 start --cwd
        if lowerName.contains("wezterm") {
            let args = (mode == .newWindow)
                ? ["-na", appURL.path, "--args", "start", "--cwd", directory.path]
                : ["-a", appURL.path, "--args", "start", "--cwd", directory.path]
            let res = Shell.run("/usr/bin/open", args)
            let output = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=\(res.status) out=\(output)")
            if res.status != 0 {
                showErrorAlert(title: "\(displayName)失败", message: output.isEmpty ? "无法启动 \(appURL.lastPathComponent)" : output)
            }
            return
        }

        // Alacritty：已运行时通过 msg create-window 避免 open -a 吞掉 --args，未运行时直接 -na 启动
        if lowerName.contains("alacritty") {
            let alacrittyBin = appURL.appendingPathComponent("Contents/MacOS/alacritty").path
            if FileManager.default.isExecutableFile(atPath: alacrittyBin) {
                let msgRes = Shell.run(alacrittyBin, ["msg", "create-window", "--working-directory", directory.path], timeout: 10)
                if msgRes.status == 0 {
                    AppLog.write("\(displayName)(msg): path=\(directory.path) status=0")
                    return
                }
            }
            let res = Shell.run("/usr/bin/open", ["-na", appURL.path, "--args", "--working-directory", directory.path])
            let output = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=\(res.status) out=\(output)")
            if res.status != 0 {
                showErrorAlert(title: "\(displayName)失败", message: output.isEmpty ? "无法启动 \(appURL.lastPathComponent)" : output)
            }
            return
        }

        // 通用终端（Tabby / Hyper / 自定义终端）
        let args: [String]
        if mode == .newWindow {
            args = ["-na", appURL.path, "--args", directory.path]
        } else {
            args = ["-a", appURL.path, directory.path]
        }
        let result = Shell.run("/usr/bin/open", args)
        let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        AppLog.write("\(displayName): mode=\(mode.rawValue) path=\(directory.path) status=\(result.status) out=\(output)")
        if result.status != 0 {
            showErrorAlert(title: "\(displayName)失败", message: output.isEmpty ? "无法启动 \(appURL.lastPathComponent)" : output)
        }
    }

    func openInApp(_ descriptor: ToolboxDescriptor, command: PendingCommand, snapshot: RightyConfig) {
        guard let appURL = ToolboxCatalog.appURL(for: descriptor) else {
            AppLog.write("\(descriptor.name)失败: 没有找到应用")
            showErrorAlert(title: "\(descriptor.name)失败", message: "未找到已安装的 \(descriptor.appName ?? descriptor.name)。")
            return
        }
        let urls = selectedURLs(command)
        if descriptor.isTerminalApp {
            guard let dir = resolveWorkDirectory(command) ?? urls.first?.deletingLastPathComponent() else {
                AppLog.write("\(descriptor.name)失败: 没有目标目录")
                showErrorAlert(title: "\(descriptor.name)失败", message: "无法确定目标目录，请确认已允许小右键控制访达。")
                return
            }
            let mode = snapshot.terminalOpenMode(for: descriptor.key)
            openTerminalApp(key: descriptor.key, appURL: appURL, directory: dir, mode: mode, displayName: descriptor.name)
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
            showErrorAlert(title: "\(descriptor.name)失败", message: "无法确定目标文件或目录，请确认已允许小右键控制访达。")
            return
        }
        let result = Shell.run("/usr/bin/open", ["-a", appURL.path] + targets.map(\.path))
        let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        AppLog.write("\(descriptor.name): paths=\(targets.map(\.path)) status=\(result.status) out=\(output)")
        if result.status != 0 {
            showErrorAlert(title: "\(descriptor.name)失败", message: output.isEmpty ? "无法启动 \(appURL.lastPathComponent)" : output)
        }
    }

    func openCustomApp(appPath: String, isTerminal: Bool, command: PendingCommand, snapshot: RightyConfig) {
        guard FileManager.default.fileExists(atPath: appPath) else {
            AppLog.write("自定义 App 失败: 应用不存在 \(appPath)")
            showErrorAlert(title: "无法打开应用", message: "未找到已配置的应用程序：\n\(appPath)")
            return
        }
        let urls = selectedURLs(command)
        if isTerminal {
            guard let dir = resolveWorkDirectory(command) ?? urls.first?.deletingLastPathComponent() else {
                AppLog.write("自定义终端失败: 没有目标目录 \(appPath)")
                showErrorAlert(title: "打开终端失败", message: "无法确定目标目录，请确认已允许小右键控制访达。")
                return
            }
            let appURL = URL(fileURLWithPath: appPath)
            let customConfig = snapshot.customOpenApps.first { $0.appPath == appPath }
            let mode = customConfig?.terminalOpenMode ?? .newTab
            let displayName = customConfig?.name ?? appURL.deletingPathExtension().lastPathComponent
            openTerminalApp(appURL: appURL, directory: dir, mode: mode, displayName: displayName)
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
            showErrorAlert(title: "打开应用失败", message: "无法确定目标文件或目录，请确认已允许小右键控制访达。")
            return
        }
        let result = Shell.run("/usr/bin/open", ["-a", appPath] + targets.map(\.path))
        let output = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        AppLog.write("自定义 App(\(URL(fileURLWithPath: appPath).lastPathComponent)): paths=\(targets.map(\.path)) status=\(result.status)")
        if result.status != 0 {
            showErrorAlert(title: "打开应用失败", message: output.isEmpty ? appPath : output)
        }
    }
}
