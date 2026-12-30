#!/bin/bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"
if [ "${REBUILD:-1}" = 1 ]; then
    SIGN_IDENTITY=- UNIVERSAL=1 CONFIGURATION=release ./scripts/build-app.sh
fi
APP="dist/LookSize.app"
codesign --verify --deep --strict --all-architectures "$APP"
lipo "$APP/Contents/MacOS/LookSize" -verify_arch x86_64 arm64
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
test "$VERSION" = "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
NAME="LookSize-$VERSION-signing-kit"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/looksize-kit.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
KIT="$WORK/$NAME"
mkdir -p "$KIT/scripts" "$KIT/Resources"
ditto "$APP" "$KIT/LookSize.app"
cp Resources/LookSize.entitlements "$KIT/Resources/"
cp scripts/{release,sign-app,build-dmg}.sh "$KIT/scripts/"
cp LICENSE THIRD_PARTY_NOTICES.md "$KIT/"
cat > "$KIT/签名并公证.command" <<'EOF'
#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./scripts/release.sh --app "$PWD/LookSize.app"
open "$PWD/dist/release"
EOF
chmod +x "$KIT/签名并公证.command" "$KIT/scripts/"*.sh
cat > "$KIT/使用说明.txt" <<'EOF'
此包仅供开发者签名，不要作为安装包发布。

1. 在持有 Developer ID Application 证书和对应私钥的 Mac 上解压。
   请核对来源和 ZIP 校验值，确保安装了 Xcode 命令行工具（含 notarytool 和 stapler）。
2. 首次使用，在终端执行下面的命令，根据提示配置 Apple 账号、团队 ID 和 App 专用密码。
   xcrun notarytool store-credentials LookSize
   密码只在本机终端的安全提示中输入，不要写进命令、脚本或压缩包。
3. 双击“签名并公证.command”，或在本目录的终端执行下面的命令。
   ./scripts/release.sh --app ./LookSize.app
   若有多个签名身份，用 SIGN_IDENTITY 环境变量指定完整 Developer ID Application 名称。
4. 脚本会在副本上签名，制作 DMG 并提交到 Apple 公证。成功后取 dist/release/版本号/
   内的 DMG 和 SHA-256 文件发布。根目录中的 App 是未完成正式签名的输入文件。

每次换版本都用对应版本的签名包重复第 3 步。凭据有效时无需重新配置，脚本不会发布到 GitHub。
EOF
ditto -c -k --keepParent --norsrc "$KIT" "$WORK/$NAME.zip"
mv "$WORK/$NAME.zip" dist/
(cd dist && shasum -a 256 "$NAME.zip" > "$NAME.zip.sha256" && shasum -a 256 -c "$NAME.zip.sha256")
printf '签名包：%s/dist/%s.zip\n' "$ROOT_DIR" "$NAME"
