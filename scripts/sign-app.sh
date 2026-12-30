#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="${1:?请指定构建生成的 LookSize.app 路径}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
ENTITLEMENTS="$ROOT_DIR/Resources/LookSize.entitlements"
plutil -lint "$ENTITLEMENTS" >/dev/null
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_DIR/Contents/Info.plist")" = "com.wangke.LookSize"

if [ "$SIGN_IDENTITY" = "-" ]; then
    TIMESTAMP=--timestamp=none
else
    TIMESTAMP=--timestamp
fi

codesign --force --sign "$SIGN_IDENTITY" "$TIMESTAMP" --options runtime \
    --entitlements "$ENTITLEMENTS" "$APP_DIR"
codesign --verify --deep --strict --all-architectures "$APP_DIR"
for ARCH in $(lipo -archs "$APP_DIR/Contents/MacOS/LookSize"); do
    DETAILS="$(codesign -dvv --arch "$ARCH" "$APP_DIR" 2>&1)"
    grep -q 'flags=.*runtime' <<<"$DETAILS"
    codesign -d --arch "$ARCH" --entitlements - --xml "$APP_DIR" 2>/dev/null | \
        plutil -extract 'com\.apple\.security\.automation\.apple-events' raw - | grep -qx true
    if [[ "$SIGN_IDENTITY" == "Developer ID Application:"* ]]; then
        grep -q '^Timestamp=' <<<"$DETAILS"
        grep -Fqx "Authority=$SIGN_IDENTITY" <<<"$DETAILS"
    fi
done
