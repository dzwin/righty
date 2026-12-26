<div align="center">

<img src="docs/screenshots/app-icon.png" width="104" height="104" alt="Righty App Icon" />

# Righty (小右键)

**A fast, native, open-source Finder context-menu enhancer for macOS.**

[![macOS](https://img.shields.io/badge/macOS-14.0%2B-007AFF?style=flat-square&logo=apple&logoColor=white)](https://github.com/dzwin/righty/releases)
[![Architecture](https://img.shields.io/badge/Arch-Apple%20Silicon%20%26%20Intel-34C759?style=flat-square)](https://github.com/dzwin/righty/releases)
[![Swift](https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
[![License](https://img.shields.io/badge/License-MIT-5856D6?style=flat-square)](LICENSE)

**English** · [简体中文](README.zh-CN.md)

<br />

<img src="docs/screenshots/toolbox.png" width="840" alt="Righty Toolbox Settings" />

</div>

---

## Why Righty?

macOS Finder's context menu is missing everyday essentials—creating new files, opening a folder in your favorite terminal or IDE, copying paths, batch-converting images, or extracting `.7z`/`.rar` archives. Existing tools are often paid, closed-source, bloated with screenshot/disk-cleaner upsells, or heavy on background CPU.

**Righty** is built to be the opposite:

- **100% Native & Lightweight** — Written in Swift, AppKit, and SwiftUI. Lives quietly in the menu bar with **0% idle CPU** (kernel `kqueue` event watcher, no polling timers). Fast actions and heavy archive/image jobs run on separate queues so long compressions never block everyday clicks.
- **Zero Bloat, Zero Telemetry** — No accounts, no ads, no analytics, no automatic network requests (only a manual **Check for Updates** button in About & Status / menu bar). All settings live in a plain local JSON file with one-click **Export / Import**.
- **Bilingual (English & 简体中文)** — Physical bundle name `Righty.app` (displays as **小右键** on Chinese macOS and **Righty** on English macOS), with an in-app language switcher (`System / 简体中文 / English`) applying immediately to both UI and Finder context menu.
- **Works Everywhere** — Local disks, external drives, and **iCloud Drive / OneDrive** (via optional modifier + right-click or middle-click shortcut menu).
- **Safe by Default & Crisp Feedback** — Clean folded submenus on fresh installs, confirmation before hiding all files, Zip Slip / symlink-escape extraction guards, protected critical-path checks, and an optional non-focus-stealing **Action Feedback HUD**.

---

## Screenshots

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/general.png" alt="General Settings (Dark Mode)" />
      <br />
      <sub><b>General Settings</b> — Appearance, disk scope, iCloud/OneDrive menu & blacklist</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/new-files-light.png" alt="New Files (Light Mode)" />
      <br />
      <sub><b>New Files (Light Mode)</b> — 22 built-in types, custom templates & post-create actions</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/file-icons.png" alt="Folder Icon Gallery" />
      <br />
      <sub><b>Folder Icons</b> — 16 built-in icons + custom PNG/ICNS/JPG import</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/toolbox.png" alt="Toolbox" />
      <br />
      <sub><b>Toolbox</b> — Category filters, submenu folding & 36 built-in terminals/editors</sub>
    </td>
  </tr>
</table>

---

## Features

### 1. New File & Templates
- Create files right inside the current Finder directory with automatic numbering (`Untitled.txt`, `Untitled 2.txt`, …).
- **22 built-in types** (TXT, RTF, XML, DOCX, XLSX, PPTX, Markdown, CSV, JSON, YAML, HTML, CSS, JS, TS, Python, Swift, Shell, etc.) with valid blank Office/RTF templates.
- Bind any local file as a custom template, drag to reorder, and choose what happens after creation: **Create only**, **Auto-open**, or **Auto-rename** in Finder.

### 2. Send To & Common Directories
- **Copy To… / Move To…** — Preset frequent destination folders plus a built-in *"Choose Folder…"* picker. Never overwrites existing files.
- **Common Directories** — Jump straight to favorite folders from anywhere in Finder, or add the current folder in one click.

### 3. Folder & File Icons
- **16 built-in 512px folder icons** (Code, Design, Work, Cloud, Private, Downloads, etc.) plus custom PNG / ICNS / JPG import.
- One-click **"Clear Custom Icon"** to restore the default macOS icon.

### 4. Everyday File Utilities
- **Cut & Paste (Move)** — True cut-and-move workflow in Finder with optional *"Hide cut files"* (automatically unhides files if clipboard is overwritten or the app quits).
- **Smart Lock / Unlock** — Single context-aware menu item that flips between Lock and Unlock (`chflags -h uchg`).
- **Hide / Unhide** — Toggle hidden flags on selected items or everything in the current directory without restarting Finder.
- **Dissolve Folder** — Hoist folder contents up to the parent directory and safely remove the empty folder (`rmdir`, skips `.DS_Store` & `Icon\r`).
- **More Utilities** — **File Info Inspector** (async folder size, image dimensions, streaming **SHA-256 / MD5** checksums), New Folder from Filename, Copy Name, Copy Path (raw or symlink-resolved), Desktop Shortcut, AirDrop, Permanent Delete (with confirmation & critical-path guards), Grant Write Permission, Toggle File Extension, Set as Wallpaper, Print, **Fix Garbled Filenames** (GBK/Big5/Shift-JIS preview & batch rename), and **QR Code Generator** (plus macOS global Services: *Services → Righty: Generate QR Code*).

### 5. Image & Icon Conversion
Appears automatically when raster images are selected (excludes vector `.svg`):
- **Formats**: `WebP` (via `cwebp`, auto-bridges HEIC/GIF/BMP), `HEIC`, `JPG`, `PNG`
- **App Icons**: `.icns`, macOS `.iconset`, and iOS `.appiconset` (with `Contents.json`), all rendered with **aspect-fit transparent padding** so non-square images never stretch.

### 6. Multi-Format Archive & Extract
- **Compress**: `ZIP`, `7z`, `tar.gz`, **Password-Protected ZIP / 7z**, Compress & Delete Original, and Separate ZIP / 7z for multi-selection.
- **Extract**: `.zip`, `.7z`, `.rar`, `.tar`, `.tar.gz`, `.tgz`, `.tar.bz2`, `.tbz2`, `.tar.xz`, `.txz`, `.gz`, `.bz2`, `.xz`, `.cpio`, `.xar`, `.iso` — with smart single-root unwrapping, password retry dialog, streaming decompression, and **Zip Slip / symlink escape protection**.

### 7. Open in 36 Terminals & Editors (+ Any Custom App)
Only installed apps appear in your Finder menu—zero clutter.

| Category | Built-in Apps |
| :--- | :--- |
| **Terminals** *(New Window / New Tab)* | Terminal, iTerm2, Ghostty, Warp, Tabby, Hyper, Kitty, WezTerm, Alacritty |
| **Code Editors** | Xcode, VS Code, Cursor, Windsurf, Zed, Antigravity, Fleet, Sublime Text, Sublime Merge, CotEditor, Emacs, Visual Studio, HBuilderX |
| **JetBrains IDEs** | IntelliJ IDEA, WebStorm, PyCharm, GoLand, CLion, PhpStorm, Rider, DataGrip, RubyMine, Android Studio, AppCode |
| **Notes & Docs** | Obsidian, Typora, MarkText |

---

## Installation

1. Download the latest release (`.dmg` or `.zip`) from [GitHub Releases](https://github.com/dzwin/righty/releases).
2. Drag **`Righty.app`** into `/Applications` (displays as **小右键** on Chinese macOS).
3. Because release builds are currently ad-hoc signed (not Apple-notarized), clear the macOS quarantine attribute once in Terminal before first launch:
   ```sh
   xattr -cr /Applications/Righty.app
   ```
4. Open **`Righty.app`**. On first launch, it silently registers and enables the Finder Sync extension (without forcibly restarting Finder). If the menu does not appear right away, click **Restart Finder** in the app or menu bar.

### Optional CLI Engines
For `7z` / `RAR` / `xz` archive support and `WebP` conversion, install via [Homebrew](https://brew.sh):

```sh
brew install sevenzip webp
```

### System Permissions (All Optional, Prompted Only When Used)
- **Automation (Finder)** — Lets Righty detect the active directory when right-clicking blank space or opening a terminal.
- **Full Disk Access** — Needed only if you operate on protected folders (Desktop, Documents, Downloads) without repeated macOS prompts.
- **Accessibility** — Needed only if you enable **iCloud/OneDrive shortcut menu** or **Auto-rename after creating a file**.

---

## How It Works

Finder Sync extensions on macOS must run inside an App Sandbox, which restricts launching external apps or scripting Finder reliably. Righty splits responsibilities cleanly:

- **`RightyExt.appex` (Sandboxed Finder Sync Extension)** — Holds read-only access for file metadata/icons and write access strictly to `~/Library/Application Support/Righty/`. Builds the menu in milliseconds using cached metadata and writes clicked actions atomically to `commands/`.
- **`Righty` (Main Menu-Bar App)** — Watches `commands/` via macOS `kqueue` (`DispatchSourceFileSystemObject`) with zero polling, executes actions serially off the main thread, and handles UI/dialogs.

All configuration and logs stay locally in `~/Library/Application Support/Righty/`.

---

## Build & Test from Source

Requires **macOS 14+**, **Xcode**, and **[XcodeGen](https://github.com/yonaskolb/XcodeGen)**.

```sh
# 1. Run core & security test suite
bash scripts/run_tests.sh

# 2. Build Release (.dmg, .zip, SHA256SUMS)
bash scripts/package_release.sh ../outs

# 3. Build and install directly into /Applications/Righty.app
bash scripts/package_release.sh --install ../outs
```

---

## Project Structure

```text
Righty/              Main menu-bar app (AppKit + SwiftUI)
  Services/          Archive, file ops, terminal launcher, image convert, QR code, kqueue watcher
  Views/             Settings UI, design system, bounded asset cache
  FolderIcons/       16 built-in 512px folder icons
  Templates/         Blank RTF / DOCX / XLSX / PPTX templates
  UIIcons/           96px UI icons
RightyExt/           Sandboxed FinderSync extension
  MenuIcons/         16px / @2x context-menu icons
Shared/              Config model, menu builder, shell runner, archive security, cross-process log
Tests/               Core & security regression tests
scripts/             Icon generator, template generator, test runner, release packager
```

---

## License

Released under the [MIT License](LICENSE).
