# LookSize

LookSize 为 macOS 的快速查看（Quick Look）添加媒体信息。在 Finder 中按空格预览，文件名旁就能看到图片尺寸或视频的分辨率和帧率。

**[下载 LookSize 0.2.0](https://github.com/kirawjl/LookSize/releases/download/v0.2.0/LookSize-0.2.0-universal.dmg)** · [更新日志](https://github.com/kirawjl/LookSize/releases) · [SHA-256](https://github.com/kirawjl/LookSize/releases/download/v0.2.0/LookSize-0.2.0-universal.dmg.sha256)

macOS 13 及以上 · Intel / Apple Silicon · Developer ID 签名 · Apple 公证

## 安装

1. 打开 DMG，将 `LookSize.app` 拖入“应用程序”文件夹。
2. 启动 LookSize，按引导开启“辅助功能”，并允许 LookSize 访问 Finder。

如需重新授权，点击菜单栏的尺子图标，选择“完成授权”或“权限与诊断”。

## 显示设置

点击菜单栏的尺子图标，选择“显示设置”，即可切换预设、自选显示项或调整字号和位置。

| 预设 | 显示示例 |
| --- | --- |
| 简洁 | 3840×2160 · 59.94 fps |
| 剪辑 | 3840×2160 · 59.94 fps · HEVC · 10-bit · HDR HLG |
| 详细 | 3840×2160 · 59.94 fps · HEVC · 10-bit · HDR HLG · 02:35 · 1.26 GB · 16:9 |

- 开启颜色提示，突出显示 HDR、可变帧率和低于 23 fps 的视频。
- 预览时，选择“复制媒体信息”将当前参数复制到剪贴板。

## 可选依赖

安装 [FFmpeg](https://ffmpeg.org/) 后，LookSize 会自动调用 `ffprobe` 读取 MKV、WebM 等格式的媒体信息，并检测可变帧率（VFR）。

```bash
brew install ffmpeg
```

## 开发

安装 Xcode Command Line Tools 后，在项目根目录构建并启动应用。

```bash
./scripts/build-app.sh
open dist/LookSize.app
```

[构建、测试与发布](docs/DEVELOPMENT.md) · [MIT 许可证](LICENSE) · [第三方声明](THIRD_PARTY_NOTICES.md)
