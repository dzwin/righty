# Changelog

All notable changes to Righty are documented here.

## [Unreleased]

### Improved
- **Onboarding, Extension Status & Clean Uninstall**: Critical setup blockers in Quick Setup Check are never suppressed by dismissing optional tips (which can be restored from About & Status), added a **Prepare for Uninstall…** workflow in About & Status, included a bilingual `Install-Guide.txt` inside release `.dmg` images, and updated macOS 14 / 15+ System Settings & Gatekeeper documentation.
- **Settings UX & Accessibility**: Added confirmation (Append Missing / Replace All) before Send To's **Copy Favorites** overwrites custom folders, canonical built-in name preservation on inline rename (keeping dynamic Finder titles and bilingual switching intact), automatic built-in template sync on inline extension edit and duplicate detection in Add File Type, `~` home-path preservation in Favorites, missing custom folder-icon indicators with one-click re-pick, disabled-menu dimming on Folder Icons & Favorites, clickable `Requires 7zz`/`cwebp` copy-install badges with in-page Re-check on Toolbox, keyboard/VoiceOver support for custom toggles/segmented controls/filter tabs, and improved WCAG AA contrast in Light & Dark modes.
- **Localization & Services Fallback**: Aligned bundle `developmentLanguage` and `NSServices` default entry to English (`Righty: Generate QR Code`) with localized `zh-Hans` Services strings so non-EN/ZH macOS locales no longer fall back to Chinese system strings, updated `newFolderByName` to *"New Folder per File"*, and clarified terminal Window/Tab support and macOS Services language behavior.

## [1.0.0]

### Added
- Native macOS Finder context-menu enhancer (`Righty.app`, localized as **小右键** on Chinese macOS and **Righty** on English macOS) supporting Apple Silicon and Intel.
- **New File & Templates**: 22 built-in file types, bundled blank Office/RTF templates (with one-click built-in template restore), structured Add Type sheet, custom template binding, drag reordering, and post-create actions (Create Only, Auto-Open, Auto-Rename).
- **Send To & Favorite Folders**: Copy To / Move To presets with optional **"Use Favorites"** live sync, one-click Copy Favorites, automatic conflict numbering, and an always-available folder picker.
- **Folder Icons**: 16 built-in 512px folder icons, custom PNG/ICNS/JPG import, and one-click restore to default.
- **File Utilities**: Cut & Paste (with optional hide-while-cut, atomic concurrent cut-state protection, and automatic restore on clipboard change or quit), context-aware Lock/Unlock (`chflags -h uchg`), Hide/Unhide (selected or entire folder with non-blocking confirmation), Dissolve Folder (`rmdir`), Desktop Shortcut, AirDrop, Copy Name, Copy Path (original or symlink-resolved), Permanent Delete (with critical-path guard), Grant Write Permission (`chmod -R -- u+w`), Toggle Extension, Set as Wallpaper, Print (with confirmation and Office/iWork direct-print guard), Fix Garbled Filenames (GB18030/Big5/Shift-JIS/UTF-8 preview), and QR Code Generator (defaults to text content when readable, plus macOS Services integration).
- **File Info Inspector**: Independent liquid-glass window with async folder sizing, image dimensions, and streaming SHA-256 / MD5 checksums.
- **Image & Icon Conversion**: Convert raster images (excluding SVG) to WebP, HEIC, JPG, PNG, `.icns`, Mac `.iconset`, and iOS `.appiconset` with single-pass bounded thumbnail decoding (EXIF-aware and OOM-safe) and aspect-fit padding.
- **Multi-Format Archive & Extract**: ZIP, 7z, tar.gz, encrypted ZIP/7z, batch separate archives, and safe extraction for `.zip`, `.7z`, `.rar`, `.tar.*`, `.gz`, `.bz2`, `.xz`, `.cpio`, `.xar`, and `.iso` with Zip Slip, symlink-escape, and single-root unwrap boundary protection; items requiring `7zz`/`cwebp` auto-hide in Finder when unavailable.
- **36 Built-in Terminals & Editors**: Support for Terminal, iTerm2, Ghostty, Warp, Tabby, Hyper, Kitty, WezTerm, Alacritty, Xcode, VS Code, Cursor, Windsurf, Zed, Antigravity, JetBrains IDEs, Sublime Text/Merge, Obsidian, Typora, and custom apps.
- **Cloud Folder Menu**: Optional modifier + right-click or middle-click shortcut menu for iCloud Drive and OneDrive directories.
- **Bilingual UI, Dual Queues & UX Polish**: Instant `System / 简体中文 / English` switcher (including alerts, panels, and Services menu localization), Quick Setup Check banner with iCloud Desktop/Documents detection and full permission status indicators (Full Disk Access, Accessibility, Finder Automation, Finder Extension), explicit Restart Finder control, hover edit cues, default Installed-Only app filtering in Toolbox, light/dark glass appearance, floating overlay scrollbars, 120Hz ProMotion scrolling optimizations, non-focus-stealing Action Feedback HUD, fast/heavy command queues, `kqueue` IPC watcher (0% idle CPU), `poll()`-based safe pipe draining, config export/import, and HTTPS-whitelisted manual GitHub Releases update check.
