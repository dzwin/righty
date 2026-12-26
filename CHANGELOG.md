# Changelog

All notable changes to Righty are documented here.

## [1.0.0]

### Added
- Native macOS Finder context-menu enhancer (`Righty.app`, localized as **小右键** on Chinese macOS and **Righty** on English macOS) supporting Apple Silicon and Intel.
- **New File & Templates**: 22 built-in file types, bundled blank Office/RTF templates, custom template binding, drag reordering, and post-create actions (Create Only, Auto-Open, Auto-Rename).
- **Send To & Favorite Folders**: Copy To / Move To presets with automatic conflict numbering and an always-available folder picker.
- **Folder Icons**: 16 built-in 512px folder icons, custom PNG/ICNS/JPG import, and one-click restore to default.
- **File Utilities**: Cut & Paste (with optional hide-while-cut and automatic restore on clipboard change or quit), context-aware Lock/Unlock (`chflags -h uchg`), Hide/Unhide (selected or entire folder with confirmation), Dissolve Folder (`rmdir`), Desktop Shortcut, AirDrop, Copy Name, Copy Path (original or symlink-resolved), Permanent Delete (with critical-path guard), Grant Write Permission, Toggle Extension, Set as Wallpaper, Print, Fix Garbled Filenames (GB18030/Big5/Shift-JIS/UTF-8 preview), and QR Code Generator (plus macOS Services integration).
- **File Info Inspector**: Independent liquid-glass window with async folder sizing, image dimensions, and streaming SHA-256 / MD5 checksums.
- **Image & Icon Conversion**: Convert raster images (excluding SVG) to WebP, HEIC, JPG, PNG, `.icns`, Mac `.iconset`, and iOS `.appiconset` with aspect-fit padding.
- **Multi-Format Archive & Extract**: ZIP, 7z, tar.gz, encrypted ZIP/7z, batch separate archives, and safe extraction for `.zip`, `.7z`, `.rar`, `.tar.*`, `.gz`, `.bz2`, `.xz`, `.cpio`, `.xar`, and `.iso` with Zip Slip and symlink-escape protection.
- **36 Built-in Terminals & Editors**: Support for Terminal, iTerm2, Ghostty, Warp, Tabby, Hyper, Kitty, WezTerm, Alacritty, Xcode, VS Code, Cursor, Windsurf, Zed, Antigravity, JetBrains IDEs, Sublime Text/Merge, Obsidian, Typora, and custom apps.
- **Cloud Folder Menu**: Optional modifier + right-click or middle-click shortcut menu for iCloud Drive and OneDrive directories.
- **Bilingual UI, Dual Queues & UX Polish**: Instant `System / 简体中文 / English` switcher (including alerts, panels, and Services menu localization), light/dark glass appearance, floating overlay scrollbars, 120Hz ProMotion scrolling optimizations, non-focus-stealing Action Feedback HUD, fast/heavy command queues, `kqueue` IPC watcher (0% idle CPU), config export/import, and manual GitHub Releases update check.
