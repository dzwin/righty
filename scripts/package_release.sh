#!/usr/bin/env bash
# 构建 Release，打包干净无 xattr 的 .dmg、.zip 与 SHA256SUMS.txt 到指定输出目录
# 用法：bash scripts/package_release.sh [--install] [输出目录，默认 ../outs]
set -euo pipefail

INSTALL_APP=0
if [ "${1:-}" = "--install" ]; then
    INSTALL_APP=1
    shift
fi

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${1:-$ROOT_DIR/../outs}"
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"
LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

cd "$ROOT_DIR"

if command -v xcodegen >/dev/null 2>&1; then
    echo "==> xcodegen generate"
    xcodegen generate
elif [ "project.yml" -nt "Righty.xcodeproj/project.pbxproj" ]; then
    echo "ERROR: project.yml 已更新但未安装 xcodegen，请先安装 xcodegen 后重试。" >&2
    exit 1
fi

VERSION="$(awk -F': ' '/MARKETING_VERSION:/ { gsub(/"/, "", $2); print $2; exit }' project.yml)"
DERIVED_DIR="$(mktemp -d /tmp/righty-build.XXXXXX)"
STAGE_DIR="$(mktemp -d /tmp/righty-stage.XXXXXX)"
DMG_STAGE="$(mktemp -d /tmp/righty-dmg-stage.XXXXXX)"

cleanup() {
    local built="$DERIVED_DIR/Build/Products/Release/Righty.app"
    if [ -x "$LSREG" ]; then
        "$LSREG" -u "$built/Contents/PlugIns/RightyExt.appex" 2>/dev/null || true
        "$LSREG" -u "$built" 2>/dev/null || true
    fi
    rm -rf "$DERIVED_DIR" "$STAGE_DIR" "$DMG_STAGE"
}
trap cleanup EXIT

echo "==> xcodebuild Release (arm64 + x86_64) v${VERSION}"
xcodebuild \
    -project Righty.xcodeproj \
    -scheme Righty \
    -configuration Release \
    -derivedDataPath "$DERIVED_DIR" \
    ARCHS="arm64 x86_64" \
    ONLY_ACTIVE_ARCH=NO \
    clean build

BUILT_APP="$DERIVED_DIR/Build/Products/Release/Righty.app"
CLEAN_APP="$STAGE_DIR/Righty.app"
DMG_NAME="Righty-${VERSION}-macos.dmg"
ZIP_NAME="Righty-${VERSION}-macos.zip"

echo "==> 净化产物（剥离扩展属性 xattr，杜绝 ZIP 夹带 __MACOSX/._* 脏文件）"
ditto --norsrc "$BUILT_APP" "$CLEAN_APP"
xattr -cr "$CLEAN_APP"
# 剥离 xattr 后重新做一次规范 ad-hoc 签名（保持 RightyExt 沙盒权限清单与 Release 无 get-task-allow）
codesign --force --sign - --entitlements "$ROOT_DIR/RightyExt/RightyExt.entitlements" --timestamp=none \
    "$CLEAN_APP/Contents/PlugIns/RightyExt.appex"
codesign --force --sign - --timestamp=none "$CLEAN_APP"

echo "==> 校验多语言资源、签名、双架构与安全权限"
for lproj in \
    "$CLEAN_APP/Contents/Resources/zh-Hans.lproj/InfoPlist.strings" \
    "$CLEAN_APP/Contents/Resources/en.lproj/InfoPlist.strings" \
    "$CLEAN_APP/Contents/Resources/zh-Hans.lproj/ServicesMenu.strings" \
    "$CLEAN_APP/Contents/Resources/en.lproj/ServicesMenu.strings" \
    "$CLEAN_APP/Contents/PlugIns/RightyExt.appex/Contents/Resources/zh-Hans.lproj/InfoPlist.strings" \
    "$CLEAN_APP/Contents/PlugIns/RightyExt.appex/Contents/Resources/en.lproj/InfoPlist.strings"; do
    if [ ! -f "$lproj" ]; then
        echo "ERROR: 缺少多语言资源文件：$lproj" >&2
        exit 1
    fi
    plutil -lint "$lproj"
done

codesign --verify --deep --strict --verbose=2 "$CLEAN_APP"

MAIN_BIN="$CLEAN_APP/Contents/MacOS/Righty"
EXT_BIN="$CLEAN_APP/Contents/PlugIns/RightyExt.appex/Contents/MacOS/RightyExt"
for bin in "$MAIN_BIN" "$EXT_BIN"; do
    ARCH_LIST="$(lipo -archs "$bin")"
    echo "Architectures ($bin): $ARCH_LIST"
    if ! [[ "$ARCH_LIST" == *arm64* && "$ARCH_LIST" == *x86_64* ]]; then
        echo "ERROR: 二进制未同时包含 arm64 与 x86_64：$bin ($ARCH_LIST)" >&2
        exit 1
    fi
done

for target in "$CLEAN_APP" "$CLEAN_APP/Contents/PlugIns/RightyExt.appex"; do
    if codesign -d --entitlements - "$target" 2>/dev/null | grep -q "get-task-allow"; then
        echo "ERROR: Release 产物意外包含 com.apple.security.get-task-allow：$target" >&2
        exit 1
    fi
done
echo "安全检查通过：Release 产物不含 get-task-allow。"

echo "==> 清理旧发行文件（不保留散装 .app 防止系统重复索引）"
rm -rf "$OUT_DIR/Righty.app" "$OUT_DIR/小右键.app" "$OUT_DIR/$DMG_NAME" "$OUT_DIR/$ZIP_NAME" "$OUT_DIR/SHA256SUMS.txt"

echo "==> 生成 $ZIP_NAME"
(cd "$STAGE_DIR" && ditto -c -k --norsrc --keepParent "Righty.app" "$OUT_DIR/$ZIP_NAME")

echo "==> 生成 $DMG_NAME"
ditto --norsrc "$CLEAN_APP" "$DMG_STAGE/Righty.app"
ln -s /Applications "$DMG_STAGE/Applications"
cat <<'EOF' > "$DMG_STAGE/Install-Guide.txt"
Righty (小右键) — Installation Guide / 安装说明
================================================

[English]
1. Drag "Righty.app" into the "Applications" folder.
2. Open-source builds use ad-hoc signing (not Apple-notarized). If macOS says
   "Righty is damaged and can't be opened" or cannot verify the developer,
   open Terminal and run once:

       xattr -cr /Applications/Righty.app

   (On macOS 15 Sequoia, right-click -> Open no longer bypasses Gatekeeper.)
3. Open Righty.app. If the Finder menu does not appear immediately, click
   "Restart Finder" in Righty or check:
   - macOS 15+: System Settings -> General -> Login Items & Extensions -> Finder Extensions
   - macOS 14 : System Settings -> Privacy & Security -> Extensions -> Added Extensions
4. Optional CLI engines (requires Homebrew) for 7z/RAR/xz and WebP:
       brew install sevenzip webp

[简体中文]
1. 将「Righty.app」（中文系统显示为「小右键」）拖入「Applications（应用程序）」文件夹。
2. 开源版使用本地 ad-hoc 签名（未经 Apple 公证）。如首次打开提示「已损坏」或
   无法验证开发者，请在终端执行一次以下命令解除隔离属性：

       xattr -cr /Applications/Righty.app

   （注：macOS 15 Sequoia 已取消右键「打开」绕过 Gatekeeper，请直接使用上方命令。）
3. 打开小右键。若访达右键尚未刷新，请点击应用内的「重启访达」，或前往系统设置确认开关：
   - macOS 15+：系统设置 → 通用 → 登录项与扩展 → 访达扩展
   - macOS 14 ：系统设置 → 隐私与安全性 → 扩展 → 已添加的扩展
4. 可选命令行引擎（需先安装 Homebrew），用于 7z / RAR / xz 与 WebP 转换：
       brew install sevenzip webp
EOF
hdiutil create \
    -volname "Righty ${VERSION}" \
    -srcfolder "$DMG_STAGE" \
    -fs APFS \
    -ov \
    -format UDZO \
    "$OUT_DIR/$DMG_NAME"

echo "==> 生成并校验 SHA256SUMS.txt"
(cd "$OUT_DIR" && shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt && shasum -a 256 -c SHA256SUMS.txt)

if [ "$INSTALL_APP" -eq 1 ]; then
    echo "==> 替换安装到 /Applications/Righty.app（清理旧版 小右键.app）并刷新访达"
    killall Righty 2>/dev/null || true
    killall 小右键 2>/dev/null || true
    killall RightyExt 2>/dev/null || true
    for _ in $(seq 1 30); do
        if ! pgrep -x "Righty" >/dev/null 2>&1 && ! pgrep -x "小右键" >/dev/null 2>&1; then break; fi
        sleep 0.1
    done
    if pgrep -x "Righty" >/dev/null 2>&1; then
        pkill -9 -x "Righty" 2>/dev/null || true
        sleep 0.2
    fi
    if pgrep -x "小右键" >/dev/null 2>&1; then
        pkill -9 -x "小右键" 2>/dev/null || true
        sleep 0.2
    fi
    if [ -d "/Applications/小右键.app" ]; then
        if [ -x "$LSREG" ]; then
            "$LSREG" -u "/Applications/小右键.app/Contents/PlugIns/RightyExt.appex" 2>/dev/null || true
            "$LSREG" -u "/Applications/小右键.app" 2>/dev/null || true
        fi
        rm -rf "/Applications/小右键.app"
    fi
    rm -rf /Applications/Righty.app
    ditto --norsrc "$CLEAN_APP" /Applications/Righty.app
    xattr -cr /Applications/Righty.app
    "$LSREG" -f -R /Applications/Righty.app
    /usr/bin/pluginkit -a /Applications/Righty.app/Contents/PlugIns/RightyExt.appex
    # 先 disable 再 enable 并留出 pkd 同步时间，避免 Finder 重启早于扩展 UUID 生效
    attached=0
    for _attempt in 1 2; do
        /usr/bin/pluginkit -e ignore -i com.dzwin.righty.finder 2>/dev/null || true
        sleep 0.3
        /usr/bin/pluginkit -e use -i com.dzwin.righty.finder
        sleep 0.5
        /usr/bin/killall Finder 2>/dev/null || true
        for _ in $(seq 1 15); do
            if pgrep -x "RightyExt" >/dev/null 2>&1; then
                attached=1
                break
            fi
            sleep 0.2
        done
        [ "$attached" -eq 1 ] && break
    done
    if [ "$attached" -ne 1 ]; then
        echo "警告: 重启访达后未检测到 RightyExt 进程，请在系统设置里重新勾选扩展或重启访达。" >&2
    fi
    /usr/bin/open /Applications/Righty.app
fi

echo "==> 发行包构建完成:"
ls -lh "$OUT_DIR/$DMG_NAME" "$OUT_DIR/$ZIP_NAME" "$OUT_DIR/SHA256SUMS.txt"
