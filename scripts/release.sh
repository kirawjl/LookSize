#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROFILE="${NOTARY_PROFILE:-LookSize}"
INPUT=""
if [ "$#" = 2 ] && [ "$1" = "--app" ]; then
    INPUT="$2"
elif [ "$#" != 0 ]; then
    echo "用法：./scripts/release.sh [--app /path/LookSize.app]" >&2
    exit 64
fi

# 不允许找不到正式证书时自动退回临时签名。
IDENTITIES="$(security find-identity -v -p codesigning | awk -F'"' '$2 ~ /^Developer ID Application: / {print $2}')"
if [ -z "$IDENTITIES" ]; then
    echo "未找到可用的 Developer ID Application 证书及私钥。请在持有签名身份的 Mac 上执行。" >&2
    exit 1
fi
if [ -z "${SIGN_IDENTITY:-}" ]; then
    if [ "$(printf '%s\n' "$IDENTITIES" | wc -l)" -ne 1 ]; then
        echo "存在多张证书，请用 SIGN_IDENTITY 指定完整的 Developer ID Application 名称。" >&2
        exit 1
    fi
    SIGN_IDENTITY="$IDENTITIES"
fi
if ! grep -Fqx -- "$SIGN_IDENTITY" <<<"$IDENTITIES"; then
    echo "指定的 Developer ID Application 身份不可用。" >&2
    exit 1
fi
export SIGN_IDENTITY
xcrun --find notarytool >/dev/null
xcrun --find stapler >/dev/null
if [ -z "$INPUT" ]; then
    UNIVERSAL=1 CONFIGURATION=release "$ROOT_DIR/scripts/build-app.sh"
    INPUT="$ROOT_DIR/dist/LookSize.app"
fi

codesign --verify --deep --strict --all-architectures "$INPUT"
lipo "$INPUT/Contents/MacOS/LookSize" -verify_arch x86_64 arm64
PLIST="$INPUT/Contents/Info.plist"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$PLIST")" = "com.wangke.LookSize"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
mkdir -p "$ROOT_DIR/dist"
WORK="$(mktemp -d "$ROOT_DIR/dist/.notary.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/LookSize.app"
ditto "$INPUT" "$APP"
if [ "$#" != 0 ]; then
    "$ROOT_DIR/scripts/sign-app.sh" "$APP"
fi
codesign -dvv "$APP" 2>&1 | grep -Fx "Authority=$SIGN_IDENTITY" >/dev/null
NAME="LookSize-$VERSION-universal.dmg"
DMG="$WORK/$NAME"
APP_SOURCE="$APP" OUTPUT_DMG="$DMG" PREPARE_FOR_NOTARY=1 REBUILD=0 "$ROOT_DIR/scripts/build-dmg.sh"
codesign --force --sign "$SIGN_IDENTITY" --timestamp --identifier com.wangke.LookSize.dmg "$DMG"
codesign --verify --strict "$DMG"

printf '正在提交 Apple 公证。使用钥匙串配置 %s。\n' "$PROFILE"
if ! xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait --output-format plist > "$WORK/result.plist"; then
    echo "公证提交失败。请检查网络及钥匙串配置。首次使用请运行 xcrun notarytool store-credentials $PROFILE" >&2
    exit 1
fi
STATUS="$(plutil -extract status raw "$WORK/result.plist")"
ID="$(plutil -extract id raw "$WORK/result.plist")"
if [ "$STATUS" != "Accepted" ]; then
    echo "公证未通过（$STATUS），请查看公证日志：xcrun notarytool log $ID --keychain-profile $PROFILE" >&2
    exit 1
fi
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
hdiutil verify "$DMG" >/dev/null
codesign --verify --strict "$DMG"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
spctl --assess --type execute --verbose=2 "$APP"

# 只在票据附加和系统验证通过后生成最终校验值、输出可分发文件。
(cd "$WORK" && shasum -a 256 "$NAME" > "$NAME.sha256" && shasum -a 256 -c "$NAME.sha256")
OUT="$ROOT_DIR/dist/release/$VERSION"
mkdir -p "$OUT"
mv "$DMG" "$DMG.sha256" "$OUT/"
printf '公证通过，提交编号 %s\n正式安装包：%s/%s\n' "$ID" "$OUT" "$NAME"
