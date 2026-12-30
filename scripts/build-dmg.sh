#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="LookSize"
APP_DIR="${APP_SOURCE:-$ROOT_DIR/dist/$APP_NAME.app}"
APP_BINARY="$APP_DIR/Contents/MacOS/$APP_NAME"
INFO_PLIST="$APP_DIR/Contents/Info.plist"
REBUILD="${REBUILD:-1}"
UNIVERSAL="${UNIVERSAL:-1}"

if [ -n "${APP_SOURCE:-}" ]; then
    test -x "$APP_BINARY" || { echo "找不到预构建的 LookSize.app" >&2; exit 1; }
elif [ "$REBUILD" = "1" ] || [ ! -x "$APP_BINARY" ]; then
    UNIVERSAL="$UNIVERSAL" "$ROOT_DIR/scripts/build-app.sh"
fi

codesign --verify --deep --strict "$APP_DIR"
plutil -lint "$INFO_PLIST" >/dev/null

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO_PLIST")"
ARCHS="$(lipo -archs "$APP_BINARY")"
if [[ " $ARCHS " == *" x86_64 "* ]] && [[ " $ARCHS " == *" arm64 "* ]]; then
    ARCH_LABEL="universal"
else
    ARCH_LABEL="${ARCHS// /-}"
fi

OUTPUT_DMG="${OUTPUT_DMG:-$ROOT_DIR/dist/$APP_NAME-$VERSION-$ARCH_LABEL.dmg}"
CHECKSUM_FILE="$OUTPUT_DMG.sha256"
TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/looksize-dmg.XXXXXX")"
STAGING_DIR="$TEMP_DIR/staging"
MOUNT_DIR="$TEMP_DIR/mount"
MOUNTED=0

cleanup() {
    if [ "$MOUNTED" = "1" ]; then
        hdiutil detach "$MOUNT_DIR" -quiet >/dev/null 2>&1 || true
    fi
    rm -rf "$TEMP_DIR"
}
trap cleanup EXIT

mkdir -p "$STAGING_DIR" "$MOUNT_DIR" "$(dirname "$OUTPUT_DMG")"
ditto "$APP_DIR" "$STAGING_DIR/$APP_NAME.app"
ln -s /Applications "$STAGING_DIR/Applications"

cat > "$STAGING_DIR/安装说明.txt" <<EOF
LookSize $VERSION

1. 退出正在运行的旧版，将 LookSize.app 拖到旁边的 Applications 文件夹。
2. 从“应用程序”打开 LookSize，点击引导中的“打开设置”，允许辅助功能访问。
3. 回到引导，点击“允许访问”，按系统提示允许访问 Finder。
4. 在 Finder 中选中图片或视频，按空格预览。

通过菜单栏尺子图标可继续授权、调整显示、临时暂停或勾选“登录时启动”。
如果替换版本后权限失效，请在“权限与诊断”中检查授权和运行位置。
EOF
if ! codesign -dvv "$APP_DIR" 2>&1 | grep '^Authority=Developer ID Application:' >/dev/null; then
    cat >> "$STAGING_DIR/安装说明.txt" <<'EOF'

此测试版未经过 Developer ID 签名和 Apple 公证。请核实来源及校验值。
如果首次打开被拦截，请前往“系统设置 → 隐私与安全性”确认，无需关闭系统安全保护。
EOF
fi


printf '制作 DMG（%s，%s）…\n' "$VERSION" "$ARCH_LABEL"
hdiutil create \
    -volname "$APP_NAME" \
    -fs HFS+ \
    -format UDZO \
    -imagekey zlib-level=9 \
    -srcfolder "$STAGING_DIR" \
    -ov \
    "$OUTPUT_DMG" >/dev/null

hdiutil verify "$OUTPUT_DMG" >/dev/null
hdiutil attach "$OUTPUT_DMG" \
    -readonly \
    -nobrowse \
    -mountpoint "$MOUNT_DIR" >/dev/null
MOUNTED=1

test -x "$MOUNT_DIR/$APP_NAME.app/Contents/MacOS/$APP_NAME"
test -L "$MOUNT_DIR/Applications"
codesign --verify --deep --strict "$MOUNT_DIR/$APP_NAME.app"

hdiutil detach "$MOUNT_DIR" -quiet >/dev/null
MOUNTED=0

if [ "${PREPARE_FOR_NOTARY:-0}" != "1" ]; then
    CHECKSUM="$(shasum -a 256 "$OUTPUT_DMG" | awk '{print $1}')"
    printf '%s  %s\n' "$CHECKSUM" "$(basename "$OUTPUT_DMG")" > "$CHECKSUM_FILE"
    printf '\n安装包已生成：%s\nSHA-256: %s\n架构：%s\n' "$OUTPUT_DMG" "$CHECKSUM" "$ARCHS"
fi
