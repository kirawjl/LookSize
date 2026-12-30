# LookSize

LookSize 是一个原生 macOS 菜单栏工具。在 Finder 中按空格打开 Quick Look 时，系统继续显示原文件名，LookSize 在文件名右侧补充媒体信息：

```text
4032×3024
3840×2160 · 59.94 fps
```

它采用视觉悬浮层，不修改 Finder、Quick Look、媒体文件或系统进程。

## 下载与安装

[下载 LookSize 0.2.0 通用安装包](https://github.com/kirawjl/LookSize/releases/download/v0.2.0/LookSize-0.2.0-universal.dmg) · [SHA-256 校验文件](https://github.com/kirawjl/LookSize/releases/download/v0.2.0/LookSize-0.2.0-universal.dmg.sha256) · [更新说明](https://github.com/kirawjl/LookSize/releases/tag/v0.2.0)

正式安装包已使用 Developer ID 签名并通过 Apple 公证，适用于 macOS 13 及以上版本，支持 Intel 和 Apple Silicon。

1. 如果已在使用旧版，请先从菜单栏退出 LookSize。
2. 打开 DMG，将 LookSize.app 拖到 Applications 文件夹，再从“应用程序”启动。
3. 按首次启动引导允许辅助功能和 Finder 自动化访问。旧版使用临时签名，升级后系统可能要求重新授权。
4. 在 Finder 中选中图片或视频，按空格查看尺寸和帧率。

## 当前状态

- 版本：0.2.0（构建号 10）
- 最低系统：macOS 13
- 已构建验证：macOS 15.8.1、Intel x86_64
- Apple Silicon：arm64 交叉编译通过，`dist/LookSize.app` 当前为 x86_64 + arm64 通用二进制
- 图片元数据：ImageIO
- 视频元数据：优先使用可选的 `ffprobe`，不可用时回退到 AVFoundation
- Finder 文件识别：Accessibility API
- Quick Look 窗口识别：Accessibility 事件通知和低频兜底检查，移动时用 CGWindowList 按窗口 ID 跟踪

## 功能

- 图片：显示按 EXIF 方向修正后的像素尺寸。
- 视频：显示旋转修正后的分辨率和帧率。
- 保留 23.976、29.97、59.94 等常用小数帧率，不四舍五入成整数。
- 安装了 `ffprobe` 时，可读取 MKV、WebM 等更多格式，并在采样判断为可变帧率时标记 `VFR`。跳过视频封面和纯音频。
- 默认只追加分辨率和帧率，显示设置中可选择简洁、剪辑、详细或自行勾选字段。
- 通过 Accessibility 读取系统文件名的真实位置，将无背景、无边框的悬浮文字追加在右侧。
- 标题栏空间不足时自动移到预览内容左上角，并使用无边框半透明底色保证可读性。
- Quick Look 移动期间以 30 Hz 跟随，缩放后重新锚定系统文件名。
- 仅在 Finder 位于前台时允许显示；关闭预览或切换应用后立即移除且不会被残留窗口重新触发。
- 菜单栏可以复制当前显示的媒体参数、暂停监控或暂停 10 分钟。监控暂停和 Finder 失去前台时停止窗口扫描。
- 可通过菜单栏“登录时启动”开关管理 macOS 原生登录项，在登录 Mac 后自动运行。
- 首次打开显示授权引导。点击菜单栏“完成授权…”或“权限与诊断…”可重新查看。
- 读取桌面、文稿、下载、网络磁盘或移动磁盘时，显示对应的系统文件访问用途说明。

## 构建

安装 Xcode Command Line Tools 后，在包含本版源码的项目目录中执行：

```bash
./scripts/build-app.sh
open dist/LookSize.app
```

生成 Intel + Apple Silicon 通用二进制：

```bash
UNIVERSAL=1 ./scripts/build-app.sh
```

## 制作 macOS 安装包（免费方案）

不加入付费 Apple Developer Program 也可以生成标准 DMG（Disk Image，磁盘映像）安装包：

```bash
./scripts/build-dmg.sh
```

脚本默认重新构建 Intel + Apple Silicon 通用 App，并生成：

```text
dist/LookSize-0.2.0-universal.dmg
dist/LookSize-0.2.0-universal.dmg.sha256
```

安装步骤：

1. 双击 DMG。
2. 将 `LookSize.app` 拖到 `Applications`。
3. 首次打开如果被 macOS 拦截，先尝试打开一次，再进入：
   `系统设置 → 隐私与安全性 → 安全性 → 仍要打开`。
4. 按提示授予辅助功能和 Finder 自动化权限。

免费方案采用临时签名（Ad Hoc Signing），不具备 Developer ID 签名和 Apple 公证（Notarization）。因此从浏览器或网盘下载到其他 Mac 后，首次打开会出现安全提示；这是免费方案无法消除的系统限制。只应安装来自可信来源且 SHA-256 校验值一致的安装包，不要全局关闭 Gatekeeper。

如只为当前 Mac 构建较小的单架构安装包：

```bash
UNIVERSAL=0 ./scripts/build-dmg.sh
```

如复用已有的 `dist/LookSize.app`：

```bash
REBUILD=0 ./scripts/build-dmg.sh
```

正常使用需要两项核心授权：

```text
系统设置 → 隐私与安全性 → 辅助功能 → LookSize
系统设置 → 隐私与安全性 → 自动化 → LookSize → Finder
```

- **辅助功能（Accessibility）**：读取 Finder 与 Quick Look 的窗口、选中项和文件名位置，是显示悬浮信息的必要权限。
- **Finder 自动化（Automation / Apple Events）**：在辅助功能接口暂时无法取得 Finder 选择时读取当前文件路径，是稳定识别预览文件所需的兜底权限。
- **文件与文件夹（Files and Folders）**：只有媒体位于桌面、文稿、下载、网络磁盘或移动磁盘等受保护位置时，macOS 才会按需询问；不需要预先逐项授权。
- **屏幕录制（Screen Recording）**：不需要。LookSize 不截取屏幕像素，只读取窗口元数据与辅助功能元素。

首次运行本版时会出现引导，点击“打开设置”后按系统提示允许 LookSize 的辅助功能访问。回到引导点击“允许访问”，允许 LookSize 访问 Finder。已拒绝时可以在“自动化”设置中重新打开。引导会自动刷新，也可选择“稍后设置”。只在用户主动操作时申请这两项授权。

授权后如果没有立即生效，可以退出并重新启动 LookSize。请尽量从 `/Applications/LookSize.app` 启动。首次从临时签名切换到正式签名时，macOS 可能要求重新确认权限。遇到旧授权失效时，从“权限与诊断”检查实际运行路径。

## 安装到 Applications

```bash
cd LookSize
./scripts/install.sh
```

安装脚本会优先使用 `dist/LookSize.app` 的现有版本，构建号低于已安装版本时停止。每次构建成功后，上一次的 App 和检查工具保留在 `dist/previous.*`。修改源码后需要重建并安装时：

```bash
REBUILD=1 ./scripts/install.sh
```

如重建时只需要当前机器架构：

```bash
REBUILD=1 UNIVERSAL=0 ./scripts/install.sh
```

安装完成后应用位于：

```text
/Applications/LookSize.app
```

## 使用

1. 启动 LookSize，完成引导后，菜单栏出现尺子图标。
2. 在 Finder 中选择图片或视频，按空格打开快速查看。
3. 需要复制参数时，在预览仍打开时点击尺子图标，再点“复制媒体信息”。
4. 在“显示设置…”选择简洁、剪辑或详细模式。可单独勾选分辨率、帧率、可变帧率标记、编码、色深、色彩、时长、文件大小和画面比例。缺少数据时跳过该字段，如果没有可用字段就显示分辨率。
5. 可调整字号和位置。跟随文件名时如空间不足或找不到标题，会改用内容区浮层。颜色提示可标记 HDR、VFR 和低于 23 fps 的视频。
6. “检查更新…”访问 GitHub 最新正式版。每日自动检查默认关闭，开启后仅在菜单中提示，点击下载前需要确认。不会自动替换应用或发送媒体文件。
7. 关闭预览后会清空当前显示的信息。媒体读取失败会有限重试，仍未成功时可在菜单选择重新尝试。

### 登录时启动

建议先将应用安装到 `/Applications/LookSize.app`，再从该位置启动。

- 点击菜单栏尺子图标，选择“登录时启动”；勾选表示已启用，再次点击可关闭。
- 若显示“需要系统批准”，点击该项可打开系统登录项设置，也可撤销注册。
- 在 `系统设置 → 通用 → 登录项`（部分系统版本为“登录项与扩展”）更改后，再次打开菜单会读取最新状态。
- 应用不会在首次运行时自动开启此功能；只有主动开启后，才会在后续登录时启动，不是在登录前运行系统服务。
- 关闭登录时启动不影响当前运行；退出 LookSize 也不会自动关闭登录时启动。

## 命令行验证媒体元数据

构建后可直接检查文件，不依赖辅助功能权限：

```bash
./dist/bin/looksize-inspect /path/to/image.jpg
./dist/bin/looksize-inspect /path/to/video.mov
./dist/bin/looksize-inspect --details /path/to/video.mov
./dist/bin/looksize-inspect --quicklook-window
```

输出示例：

```text
video.mov · 3840×2160 · 29.97 fps
```

## 可选：安装 ffprobe

LookSize 不强制依赖 FFmpeg。没有 `ffprobe` 时会自动使用 AVFoundation。

```bash
brew install ffmpeg
```

自动检查路径：

```text
/opt/homebrew/bin/ffprobe
/usr/local/bin/ffprobe
/usr/bin/ffprobe
```

也可以指定：

```bash
export LOOKSIZE_FFPROBE=/custom/path/ffprobe
```

注意：从 Finder 启动 App 时不会继承终端临时环境变量，正式使用建议安装到标准 Homebrew 路径。

## 在另一台 Mac 签名和公证

每个新版本都要签名。经 GitHub 分发时，每个新安装包还要单独提交 Apple 公证。有效的 Developer ID Application 证书、私钥和公证凭据可以复用。请保持同一开发团队和 `com.wangke.LookSize` 应用标识。仅有 .cer 文件无法签名。

### 本机构建，另一台 Mac 签名

在开发机生成通用签名包。默认重新构建，如刚运行过 `./scripts/build-dmg.sh` 可用 `REBUILD=0` 复用构建结果。

```bash
./scripts/build-signing-kit.sh
```

将 `dist/LookSize-0.2.0-signing-kit.zip` 传给持有证书与私钥的 Mac，核对 ZIP 的 SHA-256 后解压。签名包只含 App、签名和打包脚本、权限文件及说明，不含凭据。签名机需安装含 notarytool 和 stapler 的 Xcode 命令行工具。

首次在签名机终端交互配置钥匙串。按提示使用 Apple 账号、团队 ID 和 App 专用密码，也可以使用 App Store Connect API 密钥。不要把密码写进脚本。

```bash
security find-identity -v -p codesigning
xcrun notarytool store-credentials LookSize
```

每次发布解压对应版本的签名包，双击 **签名并公证.command**。也可在解压目录执行：

```bash
./scripts/release.sh --app ./LookSize.app
```

### 在签名机直接从源码发布

在完整的源码目录执行：

```bash
./scripts/release.sh
```

只有一个可用 Developer ID Application 身份时自动选择。如果有多个，请传入完整名称。可用 `NOTARY_PROFILE` 指定已有钥匙串配置，默认名称是 `LookSize`。

```bash
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=LookSize ./scripts/release.sh
```

正式流程会启用强化运行时、Apple Events 权限和安全时间戳，依次签名 App、制作并签名 DMG、提交最外层 DMG 进行 Apple 公证、附加并验证票据，最后通过系统分发检查后生成 SHA-256。成功产物位于 `dist/release/版本号/`，仅发布这里的 DMG 和校验文件。脚本不会推送或发布到 GitHub。

不要发布签名工作包或把本地临时签名 DMG 当作正式版。普通构建命令不会自动提交 Apple 公证。详见 [Apple 的独立分发说明](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution)。

## 测试

只安装 Xcode Command Line Tools 时可执行安装包验证：

```bash
cd LookSize
for f in scripts/*.sh; do bash -n "$f" || exit 1; done
./scripts/build-dmg.sh
hdiutil verify dist/LookSize-0.2.0-universal.dmg
(cd dist && shasum -a 256 -c LookSize-0.2.0-universal.dmg.sha256)
```

运行 Swift Testing 单元测试：

```bash
swift test
```

如果本机 `xcode-select` 指向的旧版 Command Line Tools 不包含 Swift Testing，再切换到完整 Xcode：

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
swift test
```

手动验收：

1. 新用户第一次启动时检查引导、稍后设置、再次打开及已授权状态。关闭引导后再次启动不应重复弹出。
2. 在引导窗口打开时检查权限状态刷新。缺失授权时菜单显示“完成授权…”，诊断中可展开查看 App 路径。
3. Finder 单选 JPG/PNG/HEIC，按空格后只补充分辨率，不重复文件名。
4. Finder 单选 MOV/MP4，按空格后只补充分辨率和帧率。
5. 标题栏空间足够时，悬浮信息应紧跟系统文件名右侧且无背景、边框或阴影；空间不足时显示在预览内容左上角。
6. 关闭 Quick Look 或切换到其他应用，悬浮信息应立即隐藏且不闪回。
7. 如果标题没有出现，保持 Quick Look 打开并运行：

```bash
./dist/bin/looksize-inspect --quicklook-window
```

登录项手动验收（需使用打包后的 `.app`）：

1. 开启“登录时启动”，确认菜单出现勾选，并在系统登录项中检查 LookSize。
2. 如系统要求批准，确认菜单显示“需要系统批准”，可打开设置或撤销注册。
3. 在系统设置中关闭 LookSize 登录项，重新打开应用菜单确认状态同步。
4. 重新启用并获批后，注销再登录，确认菜单栏出现 LookSize；关闭该功能后再次验证不自动启动。验证时取消系统“再次登录时重新打开窗口”，避免会话恢复影响结果。

## 卸载

建议先在菜单栏关闭“登录时启动”，再执行卸载：

```bash
./scripts/uninstall.sh
```

辅助功能授权记录需要在系统设置中手动删除。

## 已知限制

- 这是锚定在 Quick Look 系统文件名右侧的无交互透明文字层，不是真正修改 Quick Look 标题。
- 多选文件后根据标题、隐藏扩展名的文件名或标题栏文字匹配。无法唯一识别时暂时隐藏参数。不同系统和 Finder 视图提供的信息可能有差异。
- VFR 根据开头最多 150 个数据包的时间戳及帧率差异估计，不代表完整视频逐帧检测。HDR 标记来自文件标注。
- 没有 `ffprobe` 时，视频帧率来自 AVFoundation 的 `nominalFrameRate`，可变帧率文件只代表轨道标称值。
- Apple Silicon 已通过 arm64 交叉编译，但尚未在 M 系列 Mac 上完成 Quick Look 实机交互验收。
- 免费构建没有 Developer ID 和 Apple 公证，从网络下载后首次启动需要用户在“隐私与安全性”中手动确认；要消除此提示只能加入付费 Apple Developer Program 后进行 Developer ID 签名和公证。
- 默认临时签名构建在二进制更新后，macOS 可能要求重新授予辅助功能和 Finder 自动化权限。建议固定安装到 `/Applications/LookSize.app`；正式分发使用固定 Developer ID 身份。

## 工程结构

```text
Sources/LookSizeCore     元数据、Finder Accessibility、Quick Look 窗口检测
Sources/LookSizeApp      菜单栏 App、监控调度、标题悬浮层
Sources/LookSizeInspect  命令行元数据检查器
Tests                    媒体解析、格式化、选中项匹配和设置等单元测试
scripts                  构建、安装、签名、公证及卸载脚本
```

## 许可与参考

项目使用 MIT License。Finder 文件识别和媒体元数据提取思路参考并改编自 FinderHover，详见 `THIRD_PARTY_NOTICES.md`。
