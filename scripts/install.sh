#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_APP="$ROOT_DIR/dist/LookSize.app"
DESTINATION_APP="/Applications/LookSize.app"

if [ ! -x "$SOURCE_APP/Contents/MacOS/LookSize" ] || [ "${REBUILD:-0}" = "1" ]; then
    UNIVERSAL="${UNIVERSAL:-1}" "$ROOT_DIR/scripts/build-app.sh"
else
    printf '使用现有构建产物：%s\n' "$SOURCE_APP"
fi

codesign --verify --deep --strict "$SOURCE_APP"
if [ -f "$DESTINATION_APP/Contents/Info.plist" ]; then
    SOURCE_BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$SOURCE_APP/Contents/Info.plist")"
    INSTALLED_BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$DESTINATION_APP/Contents/Info.plist")"
    if [ "$SOURCE_BUILD" -lt "$INSTALLED_BUILD" ]; then
        echo "本地构建比已安装的版本旧，已停止安装。请先同步项目、重新构建。" >&2
        exit 1
    fi
fi
pkill -x LookSize 2>/dev/null || true
sleep 1

if [ -w "/Applications" ]; then
    rm -rf "$DESTINATION_APP"
    ditto "$SOURCE_APP" "$DESTINATION_APP"
else
    sudo rm -rf "$DESTINATION_APP"
    sudo ditto "$SOURCE_APP" "$DESTINATION_APP"
fi

printf '已安装：%s\n' "$DESTINATION_APP"
open "$DESTINATION_APP"
