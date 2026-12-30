import AppKit
import Darwin
import Foundation
import LookSizeCore

let arguments = Array(CommandLine.arguments.dropFirst())

if arguments == ["--quicklook-window"] {
    let scanner = QuickLookWindowScanner()
    guard let window = scanner.visibleWindow() else {
        fputs("未检测到可见的 Quick Look 窗口。\n", stderr)
        exit(1)
    }

    let title = window.title ?? "—"
    print(
        "windowID=\(window.windowID) pid=\(window.ownerPID) "
            + "title=\(title) frame=\(NSStringFromRect(window.frame))"
    )
    exit(0)
}

let detailed = arguments.count == 2 && arguments.first == "--details"
guard arguments.count == 1 || detailed else {
    fputs(
        "用法：\n"
            + "  looksize-inspect [--details] /path/to/image-or-video\n"
            + "  looksize-inspect --quicklook-window\n",
        stderr
    )
    exit(64)
}

let url = URL(fileURLWithPath: arguments[detailed ? 1 : 0]).standardizedFileURL
guard FileManager.default.fileExists(atPath: url.path) else {
    fputs("文件不存在：\(url.path)\n", stderr)
    exit(66)
}

guard MediaMetadataReader.supports(url) else {
    fputs("暂不支持该文件类型：\(url.pathExtension)\n", stderr)
    exit(65)
}

Task {
    let reader = MediaMetadataReader()
    guard let metadata = await reader.metadata(for: url) else {
        fputs("无法读取媒体元数据：\(url.path)\n", stderr)
        exit(1)
    }

    let fields = detailed ? DisplayPreset.detailed.fields : DisplayPreset.simple.fields
    print(url.lastPathComponent + " · " + MetadataFormatting.overlayText(metadata: metadata, fields: fields))
    exit(0)
}

dispatchMain()
