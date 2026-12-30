# 构建与发布

## 本地开发

安装 Xcode Command Line Tools 后，在仓库根目录构建并运行测试。

```bash
./scripts/build-app.sh
open dist/LookSize.app
swift test
```

默认构建当前架构，使用临时签名。构建通用版可运行 `UNIVERSAL=1 ./scripts/build-app.sh`。运行测试需要包含 Swift Testing 的工具链。

| 命令 | 用途 |
| --- | --- |
| `./scripts/install.sh` | 将本地构建安装到 `/Applications`，替换现有版本 |
| `REBUILD=1 ./scripts/install.sh` | 重新构建并安装 |
| `./scripts/uninstall.sh` | 移除已安装的 LookSize，卸载前请关闭“登录时启动” |
| `./scripts/build-dmg.sh` | 构建通用版 DMG 和 SHA-256 校验文件 |
| `REBUILD=0 ./scripts/build-dmg.sh` | 使用现有的 `dist/LookSize.app` 打包 |

安装脚本会拦截构建号降级。旧构建保存在 `dist/previous.*`。切换签名身份后，macOS 可能要求重新授权。

## 媒体与窗口诊断

```bash
./dist/bin/looksize-inspect /path/to/image.jpg
./dist/bin/looksize-inspect --details /path/to/video.mov
./dist/bin/looksize-inspect --quicklook-window
```

图片尺寸由 ImageIO 读取。视频优先使用 `ffprobe`，读取失败时回退到 AVFoundation。

- `ffprobe` 搜索顺序为 `LOOKSIZE_FFPROBE`、`/opt/homebrew/bin/ffprobe`、`/usr/local/bin/ffprobe`、`/usr/bin/ffprobe`。从 Finder 启动时，终端临时设置的环境变量不生效。
- VFR 检测参考前 150 个数据包的时间戳和帧率差异。AVFoundation 返回轨道标称帧率。
- 多选时按预览标题匹配文件。遇到同名文件且无法确定当前项时，隐藏悬浮文字。

## 签名与公证

签名机需要 Developer ID Application 证书及对应私钥，以及 `notarytool` 和 `stapler`。首次使用时检查签名身份并配置钥匙串。

```bash
security find-identity -v -p codesigning
xcrun notarytool store-credentials LookSize
```

存在多个签名身份时，用 `SIGN_IDENTITY` 指定完整证书名称。要复用其他钥匙串配置，设置 `NOTARY_PROFILE`，默认值为 `LookSize`。

### 从源码发布

在签名机的仓库根目录运行 `./scripts/release.sh`。

### 在另一台 Mac 上签名

在开发机运行 `./scripts/build-signing-kit.sh`，将 `dist/LookSize-版本号-signing-kit.zip` 复制到签名机。校验并解压后，双击 `签名并公证.command`，或在解压目录执行以下命令。

```bash
./scripts/release.sh --app ./LookSize.app
```

## 发布检查

- 核对 `Resources/Info.plist` 中的版本号、构建号及 README 下载链接。
- 在 Intel 和 Apple Silicon 上检查首次授权、图片方向、视频帧率、多选切换、窗口移动与缩放、暂停恢复和登录启动。
- 确认签名及公证流程完成，将 `dist/release/版本号/` 下的 DMG 和对应的 `.sha256` 文件上传至 GitHub Releases。
- 从发布页下载两个文件，在下载目录运行 `shasum -a 256 -c 文件名.dmg.sha256`。
