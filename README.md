<div align="center">

<img src="docs/screenshots/app-icon.png" width="104" height="104" alt="Righty App Icon" />

# Righty (小右键)

**A fast, native, open-source Finder context-menu enhancer for macOS.**

[![CI](https://github.com/dzwin/righty/actions/workflows/ci.yml/badge.svg)](https://github.com/dzwin/righty/actions/workflows/ci.yml)
[![macOS](https://img.shields.io/badge/macOS-14.0%2B-007AFF?style=flat-square&logo=apple&logoColor=white)](https://github.com/dzwin/righty/releases)
[![Architecture](https://img.shields.io/badge/Arch-Apple%20Silicon%20%26%20Intel-34C759?style=flat-square)](https://github.com/dzwin/righty/releases)
[![Swift](https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
[![License](https://img.shields.io/badge/License-MIT-5856D6?style=flat-square)](LICENSE)

**English** · [简体中文](README.zh-CN.md)

<br />

<img src="docs/screenshots/en/toolbox.png" width="840" alt="Righty Toolbox Settings" />

</div>

---

## Why Righty?

macOS Finder's context menu is missing everyday essentials—creating new files, opening a folder in your favorite terminal or IDE, copying paths, batch-converting images, or extracting `.7z`/`.rar` archives. Existing tools are often paid, closed-source, bloated with screenshot/disk-cleaner upsells, or heavy on background CPU.

**Righty** focuses purely on Finder right-click workflows:

- **100% Native & Lightweight** — Written in Swift, AppKit, and SwiftUI. Lives quietly in the menu bar with **0% idle CPU** (kernel `kqueue` event watcher, no polling timers). Fast actions and heavy archive/image jobs run on separate queues so long compressions never block everyday clicks.
- **Zero Bloat, Zero Telemetry** — No accounts, no ads, no analytics, no automatic network requests (only a manual **Check for Updates** button in About & Status / menu bar). All settings live in a plain local JSON file with one-click **Export / Import**.
- **Bilingual (English & 简体中文)** — Physical bundle name `Righty.app` (displays as **小右键** on Chinese macOS and **Righty** on English macOS), with an in-app language switcher (`System / 简体中文 / English`) applying immediately to the UI, dialogs, and Finder context menu (macOS Services menu entries follow your macOS system language).
- **Works Everywhere** — Local disks, external drives, and **iCloud Drive / OneDrive** (via optional modifier + right-click or middle-click shortcut menu).
- **Safe by Default & Crisp Feedback** — Clean folded submenus on fresh installs, a dismissible Quick Setup Check banner (auto-detecting iCloud Desktop/Documents sync with live permission status indicators), automatic hiding of menu items missing optional CLI engines (`7zz`/`cwebp`), confirmation guards before hiding all files or printing (with Office/iWork direct-print protection), Zip Slip / symlink-escape / single-root unwrap extraction guards, protected critical-path checks, and an optional non-focus-stealing **Action Feedback HUD**.

---

## Screenshots

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/en/general.png" alt="General Settings (Dark Mode)" />
      <br />
      <sub><b>General Settings</b> — Language, appearance, Action HUD, iCloud/OneDrive menu & blacklist</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/en/new-files-light.png" alt="New Files (Light Mode)" />
      <br />
      <sub><b>New Files (Light Mode)</b> — 22 built-in types, custom templates & post-create actions</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/en/file-icons.png" alt="Folder Icon Gallery" />
      <br />
      <sub><b>Folder Icons</b> — 16 built-in icons + custom PNG/ICNS/JPG import</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/en/toolbox.png" alt="Toolbox" />
      <br />
      <sub><b>Toolbox</b> — Category filters, submenu folding & 36 built-in terminals/editors</sub>
    </td>
  </tr>
</table>

---

## Righty vs Typical Paid Context-Menu Tools

| | Righty | Typical Paid Alternatives |
| :--- | :--- | :--- |
| **Price & License** | Free, MIT open-source | Subscription or paid license |
| **Bundle Focus** | Pure Finder context menu only | Bundled screenshot / disk-cleaner upsells |
| **Privacy & Network** | 100% local, manual update check only | Login gates, analytics, auto-updaters |
| **Idle CPU / IPC** | Kernel `kqueue` watcher (0% idle CPU) | Background polling or helper daemons |
| **Archive Security** | Zip Slip + symlink-escape audit | Rarely documented |
| **Localization** | Native English + 简体中文 (UI, dialogs, menu) | Often single-language or partial |
| **Config Portability** | Plain local JSON + Export / Import | Proprietary sync or locked preferences |

---

## Features

### 1. New File & Templates
- Create files right inside the current Finder directory with automatic numbering (`Untitled.txt`, `Untitled 2.txt`, …).
- **22 built-in types** (TXT, RTF, XML, DOCX, XLSX, PPTX, Markdown, CSV, JSON, YAML, HTML, CSS, JS, TS, Python, Swift, Shell, etc.) with valid blank Office/RTF templates.
- Bind any local file as a custom template, drag to reorder, and choose what happens after creation: **Create Only**, **Auto-Open**, or **Auto-Rename** in Finder.

### 2. Send To & Favorite Folders
- **Copy to… / Move to…** — Preset frequent destination folders, toggle **"Use Favorites"** to stay automatically synced with Favorite Folders (or copy from Favorites in one click), plus an always-available *"Choose Folder…"* picker. Never overwrites existing files.
- **Favorite Folders** — Jump straight to favorite folders from anywhere in Finder, or add the current folder in one click.

### 3. Folder & File Icons
- **16 built-in 512px folder icons** (Code, Design, Work, Cloud, Private, Downloads, etc.) plus custom PNG / ICNS / JPG import.
- One-click **"Remove Custom Icon"** to restore the default macOS icon.

### 4. Everyday File Utilities
- **Cut & Paste (Move)** — True cut-and-move workflow in Finder with optional *"Hide items when cut"* (paste via Righty's **Paste** menu item so hidden flags are cleared; automatically unhides files if clipboard is overwritten or the app quits).
- **Smart Lock / Unlock** — Single context-aware menu item on selected items that flips between Lock and Unlock (`chflags -h uchg`).
- **Hide / Unhide** — Toggle hidden flags on selected items or everything in the current directory without restarting Finder.
- **Dissolve Folder** — Hoist folder contents up to the parent directory and safely remove the empty folder (`rmdir`, skips `.DS_Store` & `Icon\r`).
- **More Utilities** — **File Info Inspector** (async folder size, image dimensions, streaming **SHA-256 / MD5** checksums), New Folder per File, Copy Name, Copy Path (original or symlink-resolved), Send Shortcut to Desktop, AirDrop, Delete Permanently (with confirmation & critical-path guards), Grant Write Permission, Show / Hide Extension, Set as Wallpaper, Print Selected Files (with confirmation and Office/iWork direct-print guard), **Fix Garbled Filenames** (GB18030/Big5/Shift-JIS/UTF-8 preview & batch rename), and **Generate QR Code** (defaults to text file content when readable, plus macOS global Services: *Services → Righty: Generate QR Code*).

### 5. Image & Icon Conversion
Appears automatically when raster images are selected (excludes vector `.svg`):
- **Formats**: `WebP` (via `cwebp`, auto-bridges HEIC/GIF/BMP), `HEIC`, `JPG`, `PNG`
- **App Icons**: `.icns`, Mac `.iconset`, and iOS `.appiconset` (with `Contents.json`), all rendered with **aspect-fit transparent padding** so non-square images never stretch.

### 6. Multi-Format Archive & Extract
- **Compress**: `ZIP`, `7z`, `tar.gz`, **Encrypted Archive (ZIP / 7z)**, Compress & Delete, and Compress Each to ZIP / 7z for multi-selection.
- **Extract**: `.zip`, `.7z`, `.rar`, `.tar`, `.tar.gz`, `.tgz`, `.tar.bz2`, `.tbz2`, `.tar.xz`, `.txz`, `.gz`, `.bz2`, `.xz`, `.cpio`, `.xar`, `.iso` — with smart single-root unwrapping, password retry dialog, streaming decompression, and **Zip Slip / symlink escape protection**.

### 7. Open With 36 Terminals & Editors (+ Any Custom App)
Only installed apps appear in your Finder menu—zero clutter.

| Category | Built-in Apps |
| :--- | :--- |
| **Terminals** | Terminal, iTerm2, Warp, WezTerm *(New Window / New Tab)*; Ghostty, Kitty, Alacritty, Tabby, Hyper |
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
4. Open **`Righty.app`**. On first launch (or after upgrading), it silently registers and enables the Finder Sync extension without forcibly restarting Finder. If the menu does not appear right away, click **Restart Finder** in the app or menu bar.

### Optional CLI Engines
For `7z` / `RAR` / `xz` archive support and `WebP` conversion, install via [Homebrew](https://brew.sh) (items whose CLI engine is not installed are automatically hidden in Finder's menu):

```sh
brew install sevenzip webp
```

### System Permissions (All Optional, Prompted Only When Used)
- **Automation (Finder)** — Lets Righty detect the active directory when right-clicking blank space or opening a terminal.
- **Full Disk Access** — Needed only if you operate on protected folders (Desktop, Documents, Downloads) without repeated macOS prompts.
- **Accessibility** — Needed only if you enable **Cloud Folder Shortcut Menu** or **Auto-Rename** after creating a file.

### Uninstall
1. Open Righty → **About & Status** → click **Prepare for Uninstall…** (optionally check *"Also remove settings, custom icons, and logs"*). This cleanly unregisters the Finder extension, removes Launch at Login, restarts Finder, and quits Righty.
2. Drag `/Applications/Righty.app` to the Trash.
3. For manual cleanup in Terminal (if you already deleted the app):
   ```sh
   /usr/bin/pluginkit -e ignore -i com.dzwin.righty.finder
   /usr/bin/killall Finder
   rm -rf ~/Library/Application\ Support/Righty ~/Library/Preferences/com.dzwin.righty.plist ~/Library/Containers/com.dzwin.righty.finder
   ```

---

## FAQ

**1. Right-click menu doesn't appear after installing or updating?**
Open Righty → **About & Status** (or the menu bar icon) and click **Restart Finder**. You can also verify the extension toggle in System Settings:
- **macOS 15 Sequoia+**: **System Settings → General → Login Items & Extensions → Finder Extensions**
- **macOS 14 Sonoma**: **System Settings → Privacy & Security → Extensions → Added Extensions**

If you previously installed an older copy under a different name, remove the old copy from `/Applications` so Finder doesn't load a stale path.

**2. Why don't Finder menu items appear in iCloud Drive or OneDrive folders?**
macOS 14+ restricts third-party Finder Sync extensions inside cloud-synced folders. Enable **Modifier + Right-Click** or **Middle-Click** in **General → Cloud Folder Shortcut Menu**, grant Accessibility permission, then left-click to select files (or blank space) in Finder before invoking the shortcut to open the full Righty menu there.

**3. macOS says the app is "damaged" or "cannot be verified"?**
This project uses ad-hoc signing instead of paid Apple notarization. On macOS 14+ (especially Apple Silicon and macOS 15 Sequoia, where right-click → Open no longer bypasses Gatekeeper), clear the quarantine flag once in Terminal:
```sh
xattr -cr /Applications/Righty.app
```
If macOS instead blocks launch with an "unidentified developer" warning, you can also allow it under **System Settings → Privacy & Security → Open Anyway**.

---

## How It Works

Finder Sync extensions on macOS must run inside an App Sandbox, which restricts launching external apps or scripting Finder reliably. Righty splits responsibilities cleanly:

- **`RightyExt.appex` (Sandboxed Finder Sync Extension)** — Holds read-only access for file metadata/icons and write access strictly to `~/Library/Application Support/Righty/`. Builds the menu in milliseconds using cached metadata and writes clicked actions atomically to `commands/`.
- **`Righty` (Main Menu-Bar App)** — Watches `commands/` via macOS `kqueue` (`DispatchSourceFileSystemObject`) with zero polling. Lightweight actions execute immediately on a fast serial queue while heavy compressions, extractions, and image conversions run concurrently on a separate `OperationQueue` (max 2 parallel jobs) so everyday clicks stay responsive.

All configuration and logs stay locally in `~/Library/Application Support/Righty/`.

---

## Build & Test from Source

Requires **macOS 14+**, **Xcode**, and **[XcodeGen](https://github.com/yonaskolb/XcodeGen)**.

```sh
# 1. Run core & security test suite
RIGHTY_REPO_ROOT="$PWD" bash scripts/run_tests.sh

# 2. Build Release (.dmg, .zip, SHA256SUMS.txt)
bash scripts/package_release.sh ../outs

# 3. Build and install directly into /Applications/Righty.app
bash scripts/package_release.sh --install ../outs
```

---

## Project Structure

```text
Righty/              Main menu-bar app (AppKit + SwiftUI)
  Services/          Archive, file ops, terminal launcher, image convert, QR code, HUD, file info, kqueue watcher
  Views/             Settings UI, design system, bounded asset cache
  FolderIcons/       16 built-in 512px folder icons
  Templates/         Blank RTF / DOCX / XLSX / PPTX templates
  UIIcons/           96px UI icons
  Resources/         Localized InfoPlist.strings & ServicesMenu.strings
RightyExt/           Sandboxed FinderSync extension
  MenuIcons/         16px / @2x context-menu icons
  Resources/         Localized InfoPlist.strings
Shared/              Config model, L10n, menu builder, shell runner, archive security, hashing, cross-process log
Tests/               Core & security regression tests
scripts/             Icon generator, template generator, test runner, release packager
.github/             CI workflow, issue forms & PR template
```

---

## License

Released under the [MIT License](LICENSE).
