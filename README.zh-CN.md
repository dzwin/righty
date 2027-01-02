<div align="center">

<img src="docs/screenshots/app-icon.png" width="104" height="104" alt="小右键图标" />

# 小右键 Righty

**轻量、原生、开源的 macOS 访达右键菜单增强工具。**

[![CI](https://github.com/dzwin/righty/actions/workflows/ci.yml/badge.svg)](https://github.com/dzwin/righty/actions/workflows/ci.yml)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B-007AFF?style=flat-square&logo=apple&logoColor=white)](https://github.com/dzwin/righty/releases)
[![Architecture](https://img.shields.io/badge/架构-Apple%20Silicon%20%26%20Intel-34C759?style=flat-square)](https://github.com/dzwin/righty/releases)
[![Swift](https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
[![License](https://img.shields.io/badge/License-MIT-5856D6?style=flat-square)](LICENSE)

[English](README.md) · **简体中文**

<br />

<img src="docs/screenshots/toolbox.png" width="840" alt="小右键 工具箱设置界面" />

</div>

---

## 为什么做小右键？

macOS 原生访达右键缺少不少日常高频功能——新建文件、直接进入终端或 IDE、拷贝路径、图片批量转格式、解压 `.7z`/`.rar` 等。市面上的同类工具大多闭源收费、捆绑截图/磁盘清理等无关功能，或者后台常驻占资源。

**小右键**只把右键这件事做到干净顺手：

- **纯原生、极轻快** — Swift + AppKit + SwiftUI 原生开发，常驻顶部菜单栏，**待机 0% CPU**（基于 `kqueue` 内核目录监听，无定时轮询）；轻量操作与耗时压缩/解压/图片转换分队列并行，大文件处理不阻塞日常右键点击。
- **零广告、零账号、默认零联网** — 不夹带截图或清理插件，仅提供手动点击的 **检查更新**（GitHub Releases）；所有配置均保存在本地 JSON 并支持一键**导出 / 导入**。
- **中英文双语原生支持** — 物理包名为 `Righty.app`（中文 macOS 显示为 **小右键**，英文系统显示为 **Righty**），支持应用内切换「跟随系统 / 简体中文 / English」，设置界面、弹窗面板与访达右键菜单即时同步切换（macOS 全局服务菜单跟随 macOS 系统语言）。
- **全场景覆盖** — 支持系统盘、外接移动硬盘，也支持在 **iCloud 桌面/文稿与 OneDrive** 目录中通过快捷键或鼠标中键呼出完整菜单。
- **默认安全克制 + 悬浮反馈** — 全新安装默认折叠分组保持右键清爽；首次启动提供可收起的「快速就绪检查」（自动检测 iCloud 桌面/文稿同步、展示全量系统权限状态）；未安装 `7zz`/`cwebp` 时自动隐藏对应右键项防踩雷；「隐藏所有文件」与「打印」均带防误触确认（自动拦截不宜直打的办公文档）；解压校验 Zip Slip、符号链接越界与单根防套娃二次边界；提供不抢焦点的液态玻璃 **操作悬浮提示（HUD）** 与菜单栏忙碌状态指示。

---

## 界面预览

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/general.png" alt="通用设置（深色模式）" />
      <br />
      <sub><b>通用设置</b> — 双语切换、外观模式、操作 HUD、云盘快捷菜单与黑名单</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/new-files-light.png" alt="新建文件（浅色模式）" />
      <br />
      <sub><b>新建文件（浅色模式）</b> — 22 种内置类型、自定义模板与创建后行为</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/file-icons.png" alt="文件（夹）图标画廊" />
      <br />
      <sub><b>文件（夹）图标</b> — 16 款高清内置图标，支持导入 PNG / ICNS / JPG</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/toolbox.png" alt="工具箱" />
      <br />
      <sub><b>工具箱</b> — 分类筛选、子菜单折叠、36 款终端/编辑器与自定义 App</sub>
    </td>
  </tr>
</table>

---

## 与常见收费右键工具对比

| 维度 | 小右键 Righty | 常见收费闭源工具 |
| :--- | :--- | :--- |
| **价格与开源** | 完全免费，MIT 开源 | 订阅制或一次性付费闭源 |
| **功能边界** | 专注访达右键效率增强 | 常捆绑截图、磁盘清理等推广功能 |
| **隐私与联网** | 纯本地运行，仅手动检查更新 | 账号登录、埋点统计、静默联网 |
| **待机资源占用** | `kqueue` 内核事件监听（0% CPU） | 常见轮询守护进程 |
| **解压安全性** | 校验 Zip Slip 与符号链接越界 | 少有明确说明 |
| **多语言体验** | 中英双语完整同步（含弹窗/服务菜单） | 常只支持单一语言或汉化不全 |
| **配置迁移** | 本地明文 JSON，一键导出 / 导入 | 私有格式或依赖账号同步 |

---

## 核心功能

### 1. 新建文件与模板
- 在当前访达目录直接创建 `未命名.后缀`（英文模式自动生成 `Untitled.ext`），重名自动顺延编号。
- **内置 22 种常用类型**（TXT、RTF、XML、Word、Excel、PPT、Markdown、CSV、JSON、YAML、HTML、JS/TS、Python、Swift、Shell 等），自带合法空白 Office / RTF 模板。
- 支持绑定任意本地文件作为模板、拖拽排序，并可选择创建后行为：**仅创建**、**自动打开**或**自动进入重命名**。

### 2. 发送文件到… 与 常用目录
- **复制文件到… / 移动文件到…** — 预设常用归档目录，支持一键开启**「复用常用目录」**免重复维护（或按需一键从常用目录同步），同时内置「选择文件夹…」临时选取，同名自动避让。
- **常用目录** — 在访达任意位置右键直达常用工作目录，也支持把当前目录一键加入常用目录。

### 3. 文件（夹）图标
- **内置 16 款 512px 彩色文件夹图标**（代码、设计、工作、云端、私密、下载等），支持导入本地 PNG / ICNS / JPG。
- 一键「删除自定义图标」还原系统默认图标。

### 4. 日常文件效率工具
- **剪切与粘贴（移动）闭环** — 访达右键剪切后在目标目录直接「粘贴（移动 N 项）」，可选「剪切时隐藏原文件」（开启隐藏时请使用小右键「粘贴」菜单项移动，剪贴板被覆盖或退出 App 时自动恢复可见）。
- **智能锁定 / 取消锁定** — 在选中文件/文件夹时自动识别锁定状态并单行切换（`chflags -h uchg`）。
- **隐藏 / 取消隐藏** — 单独或批量切换隐藏标记，无需重启访达，也不会误暴露 `Icon\r` 图标元数据。
- **解散文件夹** — 把文件夹内容提至上级并安全移除空目录（非递归 `rmdir`，自动跳过 `.DS_Store` 和 `Icon\r`）。
- **更多实用操作** — **独立文件信息检查器**（异步统计目录体积、图片像素尺寸、流式 **SHA-256 / MD5** 校验值与一键复制）、根据文件名新建文件夹、拷贝名称、拷贝路径（原始路径 / 解析真实符号链接路径）、发送快捷方式到桌面、隔空投送、彻底删除（默认二次确认 + 受保护目录拦截）、授予写入权限、隐藏/显示文件扩展名、设置为墙纸、打印（带确认弹窗与办公文档防乱码保护）、**修复乱码文件名**（GB18030 / Big5 / Shift-JIS / UTF-8 预览确认后批量修复）、**转换成二维码**（文本文件默认优先编码正文，支持全局「服务 → 小右键：转换成二维码」）。

### 5. 图片与图标集转换
仅在选中位图图片时自动出现（自动排除矢量 `.svg`）：
- **格式互转**：`WebP`（通过 `cwebp`，自动桥接 HEIC/GIF/BMP）、`HEIC`、`JPG`、`PNG`
- **开发者图标集**：`.icns`、Mac `.iconset`、iOS `.appiconset`（自动生成 `Contents.json`），统一采用**等比缩放透明留白**绘制，非 1:1 图片不再拉伸变形。

### 6. 多格式压缩与解压
- **压缩**：`ZIP`、`7z`、`tar.gz`、**加密压缩（ZIP / 7z 密码弹窗）**、压缩并删除原文件、多选分别压缩为独立 ZIP / 7z。
- **解压**：支持 `.zip` / `.7z` / `.rar` / `.tar` / `.tar.gz` / `.tgz` / `.tar.bz2` / `.tbz2` / `.tar.xz` / `.txz` / `.gz` / `.bz2` / `.xz` / `.cpio` / `.xar` / `.iso`，支持单根目录智能防套娃、密码输错重试、流式解压以及 **Zip Slip / 符号链接越界安全校验**。

### 7. 进入 36 款主流终端与编辑器（+ 任意自定义 App）
仅当本机已安装对应应用时才会在右键菜单中展示，保持菜单清爽。

| 分类 | 内置支持的应用 |
| :--- | :--- |
| **终端** | 终端、iTerm2、Warp、WezTerm *(支持新窗口 / 新标签页)*；Ghostty、Kitty、Alacritty、Tabby、Hyper |
| **代码编辑器** | Xcode、VS Code、Cursor、Windsurf、Zed、Antigravity、Fleet、Sublime Text、Sublime Merge、CotEditor、Emacs、Visual Studio、HBuilderX |
| **JetBrains 全家桶** | IntelliJ IDEA、WebStorm、PyCharm、GoLand、CLion、PhpStorm、Rider、DataGrip、RubyMine、Android Studio、AppCode |
| **文档与笔记** | Obsidian、Typora、MarkText |

---

## 安装与使用

1. 前往 [GitHub Releases](https://github.com/dzwin/righty/releases) 下载最新安装包（`.dmg` 或 `.zip`）。
2. 将 **`Righty.app`** 拖入 `/Applications`（应用程序）目录（中文系统自动显示为 **小右键**）。
3. 由于开源版目前使用本地 ad-hoc 签名（未经过 Apple 公证），首次打开前若系统提示「已损坏」，在终端执行一次以下命令移除隔离属性即可：
   ```sh
   xattr -cr /Applications/Righty.app
   ```
4. 打开 **`Righty.app`**，首次启动或覆盖升级后会静默注册并启用访达扩展，不打断当前操作；若菜单尚未出现，点击应用或菜单栏的「重启访达」即可生效。

### 可选命令行引擎
如需使用 `7z` / `RAR` / `xz` 压缩解压或 `WebP` 图片转换，通过 [Homebrew](https://brew.sh) 安装即可（未安装时访达右键自动隐藏依赖缺失项，不影响其余全部功能）：

```sh
brew install sevenzip webp
```

### 系统权限说明（按需触发，均为可选）
- **自动化（控制访达）** — 在访达空白处右键新建文件或打开终端时，用于获取当前窗口目录。
- **完全磁盘访问权限** — 操作桌面、文稿、下载等受保护目录时避免系统反复弹窗确认。
- **辅助功能权限** — 仅在开启 **iCloud / OneDrive 快捷呼出菜单** 或 **新建文件后自动重命名** 时需要。

### 彻底卸载
1. 打开小右键 → **状态与说明** → 点击 **准备卸载…**（可按需勾选「同时删除本地配置、自定义图标与运行日志」）。程序将自动注销访达扩展、移除开机自启、重启访达并退出。
2. 将「应用程序」目录中的 **小右键（`Righty.app`）** 拖入废纸篓。
3. 如已先删除应用，可在终端手动清理残留：
   ```sh
   /usr/bin/pluginkit -e ignore -i com.dzwin.righty.finder
   /usr/bin/killall Finder
   rm -rf ~/Library/Application\ Support/Righty ~/Library/Preferences/com.dzwin.righty.plist ~/Library/Containers/com.dzwin.righty.finder
   ```

---

## 常见问题

**1. 安装或更新后右键没有出现菜单？**
打开小右键 → **状态与说明**（或点击顶部菜单栏图标），选择 **重启访达**。也可以前往系统设置手动确认访达扩展开关：
- **macOS 15 Sequoia+**：**系统设置 → 通用 → 登录项与扩展 → 访达扩展**
- **macOS 14 Sonoma**：**系统设置 → 隐私与安全性 → 扩展 → 已添加的扩展**

若之前在 `/Applications` 里留有旧版不同名字的副本，请删除旧版以免系统加载过期扩展路径。

**2. iCloud 桌面/文稿或 OneDrive 目录里不弹出菜单？**
这是 macOS 14+ 对第三方访达扩展的限制。可以在 **通用设置 → 在 iCloud、OneDrive 文件夹中呼出菜单** 开启「修饰键 + 右键」或「鼠标中键」，授予辅助功能权限后，在访达中左键选中文件（或点击空白处）再触发快捷键即可呼出完整菜单。

**3. 打开时提示「已损坏」或「无法验证开发者」？**
开源发行包目前使用本地 ad-hoc 签名，未经过付费 Apple 公证。在 macOS 14+（尤其是 Apple Silicon 与取消右键「打开」绕过的 macOS 15 Sequoia）上，请在终端执行一次以下命令解除隔离属性：
```sh
xattr -cr /Applications/Righty.app
```
若系统提示「无法验证开发者」，也可在尝试打开后前往 **系统设置 → 隐私与安全性 → 仍要打开** 放行。

---

## 实现原理

macOS 要求 Finder Sync 扩展必须运行在 App Sandbox 沙盒内，受限于沙盒无法可靠启动外部应用或操作全局文件。因此小右键采用前后端分离的进程协作架构：

- **`RightyExt.appex`（沙盒访达扩展）** — 仅申请全盘只读（查元数据与图标）及 `~/Library/Application Support/Righty/` 读写权限；通过内存缓存快速渲染右键菜单，点击后将动作原子写入 `commands/` 队列。
- **`Righty`（主菜单栏程序）** — 通过内核 `kqueue`（`DispatchSourceFileSystemObject`）零轮询监听 `commands/`。轻量即时操作走快速串行队列，耗时压缩、解压、图片转换与递归授权走独立的并行 `OperationQueue`（最多 2 项并发），避免大文件任务阻塞日常右键操作。

所有配置与运行日志均保存在本地 `~/Library/Application Support/Righty/`。

---

## 从源码测试与构建

需要 **macOS 14+**、**Xcode** 与 **[XcodeGen](https://github.com/yonaskolb/XcodeGen)**。

```sh
# 1. 运行核心与安全自动化测试
RIGHTY_REPO_ROOT="$PWD" bash scripts/run_tests.sh

# 2. 构建 Release 发行包（DMG + ZIP + SHA256SUMS.txt）
bash scripts/package_release.sh ../outs

# 3. 构建并直接替换安装到 /Applications/Righty.app
bash scripts/package_release.sh --install ../outs
```

---

## 目录结构

```text
Righty/              主程序（AppKit + SwiftUI）
  Services/          压缩解压、文件操作、终端启动、图片转换、二维码、HUD、文件信息、kqueue 监听、云盘菜单
  Views/             7 个设置页、样式定义与资产缓存
  FolderIcons/       16 款 512px 内置文件夹图标
  Templates/         内置空白 RTF / DOCX / XLSX / PPTX 模板
  UIIcons/           主界面 96px 图标
  Resources/         多语言 InfoPlist.strings 与 ServicesMenu.strings
RightyExt/           访达扩展（FinderSync，沙盒）
  MenuIcons/         16px / @2x 菜单图标
  Resources/         多语言 InfoPlist.strings
Shared/              配置模型、多语言文案、菜单组装、Shell 执行器、解压边界检查、哈希计算、跨进程日志
Tests/               核心与安全回归测试
scripts/             图标生成、模板生成、测试脚本与发布打包脚本
.github/             CI 工作流、Issue 与 PR 模板
```

---

## 开源许可

基于 [MIT License](LICENSE) 开源。
