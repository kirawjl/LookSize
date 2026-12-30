import SwiftUI
import LookSizeCore

@MainActor
final class AppSettings: ObservableObject {
    @Published var accessibility = false
    @Published var automation: FinderAutomationPermissionStatus?
    @Published var requesting = false
    @Published var preferences: DisplayPreferences {
        didSet {
            guard preferences != oldValue else { return }
            if let data = try? JSONEncoder().encode(preferences) {
                UserDefaults.standard.set(data, forKey: "displayPreferences")
            }
            onChange?(preferences)
        }
    }
    var onChange: ((DisplayPreferences) -> Void)?

    init() {
        preferences = UserDefaults.standard.data(forKey: "displayPreferences").flatMap {
            try? JSONDecoder().decode(DisplayPreferences.self, from: $0)
        } ?? DisplayPreferences()
    }

    var ready: Bool { accessibility && automation == .authorized }

    var automationAction: String {
        if requesting { return "等待确认…" }
        switch automation {
        case .authorized: return "已允许"
        case .denied: return "打开设置"
        case .targetNotRunning: return "打开 Finder"
        case .unavailable: return "重新检测"
        case .notDetermined: return "允许访问"
        case nil: return "检测中…"
        }
    }
}

struct PermissionGuide: View {
    @ObservedObject var settings: AppSettings
    let welcome: Bool
    let requestAccessibility: () -> Void
    let requestAutomation: () -> Void
    let close: () -> Void
    @State private var details = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 5) {
                    Text(welcome ? "欢迎使用 LookSize" : "权限与诊断").font(.title.bold())
                    Text("在 Finder 中选中图片或视频，按空格即可查看尺寸和帧率。")
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 9) {
                Image(systemName: "film").foregroundStyle(.secondary)
                Text("海边日落.mov").fontWeight(.medium)
                Text("3840×2160 · 59.94 fps").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 12)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 9))

            VStack(spacing: 14) {
                permission(icon: "accessibility", title: "辅助功能", description: "定位快速查看窗口，让参数跟随文件名。\n在系统设置中打开 LookSize 的开关。",
                           granted: settings.accessibility, action: "打开设置", perform: requestAccessibility)
                Divider()
                permission(icon: "folder", title: "Finder 自动化",
                           description: automationDescription, granted: settings.automation == .authorized,
                           action: settings.automationAction, perform: requestAutomation)
                    .disabled(settings.requesting || settings.automation == nil)
            }
            .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 12))
            Text("只读取所选文件的信息，不修改原文件，无需屏幕录制权限。访问受保护的文件夹时，系统可能另行询问。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            DisclosureGroup("授权后仍然没有显示？", isExpanded: $details) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("请从“应用程序”启动。若替换版本后授权失效，请退出并重新打开 LookSize，再检查系统设置中的旧授权条目。")
                    Text("运行位置  " + Bundle.main.bundlePath).textSelection(.enabled)
                    Text("ffprobe  " + (MediaMetadataReader.ffprobeURL?.path ?? "未找到，使用系统解析"))
                        .textSelection(.enabled)
                }
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            }
            Divider()
            HStack {
                if settings.ready {
                    Label("已就绪，回到 Finder 试试空格预览", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Text("可随时从菜单栏的尺子图标返回这里。").foregroundStyle(.secondary)
                }
                Spacer()
                Button(settings.ready ? "完成" : "稍后设置", action: close)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 524).fixedSize(horizontal: false, vertical: true)
    }

    private var automationDescription: String {
        switch settings.automation {
        case .denied: return "在“自动化”中展开 LookSize，允许访问 Finder。"
        case .targetNotRunning: return "Finder 尚未运行，请先打开 Finder。"
        case .unavailable(let code): return "未能检测权限（\(code)），请重试。"
        default: return "当辅助功能无法识别文件时，读取 Finder 选中的文件路径。"
        }
    }

    private func permission(icon: String, title: String, description: String, granted: Bool,
                            action: String, perform: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title2).foregroundStyle(Color.accentColor).frame(width: 26)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(description).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if granted {
                Label("已允许", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button(action: perform) { Text(action).frame(minWidth: 75) }
            }
        }
    }
}

struct DisplaySettingsView: View {
    @ObservedObject var settings: AppSettings
    let close: () -> Void
    private let sample = MediaDisplayMetadata(
        kind: .video, width: 3840, height: 2160, frameRate: 59.94, codec: "HEVC",
        bitDepth: 10, color: "HDR HLG", duration: 155, fileSize: 1_260_000_000
    )

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("显示设置").font(.title2.bold())
            VStack(spacing: 7) {
                Text("预览示例").font(.caption).foregroundStyle(.secondary)
                example.font(.system(size: CGFloat(settings.preferences.fontSize)))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 86)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 9))
            Picker("显示预设", selection: Binding<DisplayPreset?>(
                get: { settings.preferences.preset },
                set: { if let preset = $0 { settings.preferences.fields = preset.fields } }
            )) {
                ForEach(DisplayPreset.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                if settings.preferences.preset == nil { Text("自定义").tag(DisplayPreset?.none) }
            }.pickerStyle(.segmented)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), spacing: 12) {
                ForEach(DisplayField.allCases, id: \.self) { field in
                    Toggle(field.title, isOn: Binding(
                        get: { settings.preferences.fields.contains(field) },
                        set: { enabled in
                            var fields = settings.preferences.fields
                            if enabled { fields.insert(field) } else { fields.remove(field) }
                            if field == .frameRate && !enabled { fields.remove(.variableRate) }
                            settings.preferences.fields = fields.isEmpty ? [.resolution] : fields
                        }
                    ))
                    .disabled(field == .variableRate && !settings.preferences.fields.contains(.frameRate))
                }
            }
            HStack {
                Picker("显示位置", selection: $settings.preferences.position) {
                    ForEach(DisplayPreferences.Position.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.frame(width: 230)
                Spacer()
                Stepper("字号  \(settings.preferences.fontSize) pt", value: $settings.preferences.fontSize, in: 11...20)
                    .fixedSize()
            }
            Toggle("用颜色标记 HDR、可变帧率和低于 23 fps 的视频", isOn: $settings.preferences.highlights)
            Divider()
            VStack(alignment: .leading, spacing: 7) {
                Text(MediaMetadataReader.ffprobeURL != nil ? "已检测到 ffprobe，可读取更多视频格式。" : "使用系统解析。安装 ffprobe 可扩展格式并检测可变帧率。")
                    .foregroundStyle(.secondary).font(.callout)
                Toggle("每天在 GitHub 检查一次新版本，仅提醒我", isOn: $settings.preferences.checkAutomatically)
            }
            HStack {
                Button("恢复默认显示") {
                    var defaults = DisplayPreferences()
                    defaults.checkAutomatically = settings.preferences.checkAutomatically
                    settings.preferences = defaults
                }
                Spacer()
                Button("完成", action: close).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24).frame(width: 510).fixedSize(horizontal: false, vertical: true)
    }

    private var example: Text {
        var text = AttributedString(MetadataFormatting.overlayText(metadata: sample, fields: settings.preferences.fields))
        if settings.preferences.highlights, let range = text.range(of: "HDR HLG") {
            text[range].foregroundColor = .teal
        }
        return Text(text)
    }
}
