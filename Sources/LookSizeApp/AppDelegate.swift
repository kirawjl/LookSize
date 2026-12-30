import AppKit
import LookSizeCore
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let monitor = QuickLookMonitor()
    private let settings = AppSettings()
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private let launchAtLoginItem = NSMenuItem()
    private var guide: NSWindow?
    private var displayWindow: NSWindow?
    private var guideTimer: Timer?
    private var resumeTimer: Timer?
    private var updateTimer: Timer?
    private var promptedAccessibility = false
    private var checking = false
    private var availableVersion: String?
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        menu.delegate = self
        statusItem.menu = menu
        launchAtLoginItem.target = self
        launchAtLoginItem.action = #selector(toggleLaunchAtLogin)
        settings.onChange = { [weak self] prefs in
            guard let self else { return }
            let changed = self.monitor.preferences.checkAutomatically != prefs.checkAutomatically
            self.monitor.preferences = prefs
            if changed { self.configureUpdates() }
        }
        monitor.preferences = settings.preferences
        monitor.onStateChange = { [weak self] in self?.refreshStatus() }
        monitor.start()
        refreshStatus()
        if !UserDefaults.standard.bool(forKey: "hasSeenPermissionGuide") {
            showGuide(welcome: true)
        }
        configureUpdates()
    }

    func applicationWillTerminate(_ notification: Notification) {
        guideTimer?.invalidate()
        resumeTimer?.invalidate()
        updateTimer?.invalidate()
        monitor.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let guide { guide.makeKeyAndOrderFront(nil) }
        else if let displayWindow { displayWindow.makeKeyAndOrderFront(nil) }
        else if !settings.ready { showPermissions() }
        else { showDisplay() }
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        monitor.refreshPermissions()
        menu.removeAllItems()
        func item(_ title: String, _ action: Selector? = nil, key: String = "") {
            let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
            entry.target = self
            entry.isEnabled = action != nil
            menu.addItem(entry)
        }
        if !settings.ready { item("完成授权…", #selector(showPermissions)) }
        item(statusTitle)
        if let name = monitor.currentFileName {
            item(name.count > 44 ? String(name.prefix(22)) + "…" + String(name.suffix(20)) : name)
            if let info = monitor.info {
                item(info)
                item("复制媒体信息", #selector(copyInfo(_:)), key: "c")
                menu.items.last?.representedObject = info
            } else if monitor.readFailed {
                item("读取失败，重新尝试", #selector(retry))
            } else { item("正在读取媒体信息…") }
        } else if monitor.isQuickLookVisible { item("未识别到唯一的图片或视频") }
        menu.addItem(.separator())
        item(monitor.isEnabled ? "暂停监控" : "恢复监控", #selector(toggleMonitoring), key: "e")
        if monitor.isEnabled { item("暂停 10 分钟", #selector(pauseBriefly)) }
        refreshLaunchAtLoginStatus()
        menu.addItem(launchAtLoginItem)
        menu.addItem(.separator())
        item("显示设置…", #selector(showDisplay), key: ",")
        if settings.ready { item("权限与诊断…", #selector(showPermissions)) }
        if let availableVersion { item("下载新版本 \(availableVersion)…", #selector(downloadUpdate)) }
        else if checking { item("正在检查更新…") }
        else { item("检查更新…", #selector(checkForUpdates)) }
        menu.addItem(.separator())
        item("关于 LookSize", #selector(showAbout))
        item("退出 LookSize", #selector(quit), key: "q")
    }

    private var statusTitle: String {
        if !monitor.isEnabled {
            if let date = resumeTimer?.fireDate {
                return "已暂停，" + DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .short) + " 恢复"
            }
            return "已暂停"
        }
        if !settings.accessibility { return "等待辅助功能授权" }
        if !settings.ready { return "Finder 自动化尚未就绪" }
        return monitor.isQuickLookVisible ? "正在预览" : "运行中 · 在 Finder 按空格预览"
    }

    private func refreshStatus() {
        if settings.accessibility != monitor.permissionGranted { settings.accessibility = monitor.permissionGranted }
        if settings.automation != monitor.automationPermissionStatus { settings.automation = monitor.automationPermissionStatus }
        let symbol = monitor.isEnabled ? "ruler" : "pause.circle"
        statusItem.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "LookSize")
        statusItem.button?.image?.isTemplate = true
        statusItem.button?.contentTintColor = settings.ready || !monitor.isEnabled ? nil : .systemOrange
        statusItem.button?.toolTip = "LookSize · " + statusTitle
    }

    @objc private func copyInfo(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(info, forType: .string)
    }

    @objc private func retry() { monitor.retry() }

    @objc private func toggleMonitoring() {
        resumeTimer?.invalidate()
        resumeTimer = nil
        monitor.setEnabled(!monitor.isEnabled)
    }

    @objc private func pauseBriefly() {
        resumeTimer?.invalidate()
        resumeTimer = Timer.scheduledTimer(withTimeInterval: 600, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.resumeTimer = nil
                self?.monitor.setEnabled(true)
            }
        }
        monitor.setEnabled(false)
    }

    private func window<Content: View>(_ title: String, content: Content) -> NSWindow {
        let controller = NSHostingController(rootView: content)
        controller.sizingOptions = [.preferredContentSize, .minSize, .maxSize]
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.title = title
        window.isReleasedWhenClosed = false
        window.delegate = self
        // 首次展示前先完成 SwiftUI 布局，避免窗口按初始的 1 点宽度居中。
        window.setContentSize(controller.view.fittingSize)
        window.center()
        return window
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === guide {
            guideTimer?.invalidate()
            guideTimer = nil
            guide = nil
        } else if notification.object as? NSWindow === displayWindow {
            displayWindow = nil
        }
    }

    @objc private func showDisplay() {
        if displayWindow == nil {
            displayWindow = window("LookSize", content: DisplaySettingsView(settings: settings) { [weak self] in
                self?.displayWindow?.close()
            })
        }
        NSApp.activate(ignoringOtherApps: true)
        displayWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func showPermissions() { showGuide(welcome: false) }

    private func showGuide(welcome: Bool) {
        if guide == nil {
            guide = window("LookSize", content: PermissionGuide(
                settings: settings, welcome: welcome,
                requestAccessibility: { [weak self] in
                    guard let self, !AccessibilityPermission.isGranted else { return }
                    if !self.promptedAccessibility {
                        self.promptedAccessibility = true
                        _ = AccessibilityPermission.request(prompt: true)
                    }
                    self.openPrivacy("Accessibility")
                },
                requestAutomation: { [weak self] in self?.requestAutomation() },
                close: { [weak self] in self?.guide?.close() }
            ))
            guideTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.monitor.refreshPermissions() }
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        guide?.makeKeyAndOrderFront(nil)
        if welcome { UserDefaults.standard.set(true, forKey: "hasSeenPermissionGuide") }
    }

    private func requestAutomation() {
        switch settings.automation {
        case .authorized, nil: return
        case .denied: openPrivacy("Automation")
        case .targetNotRunning: NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser)
        case .unavailable: monitor.refreshPermissions()
        case .notDetermined:
            settings.requesting = true
            Task {
                await monitor.checkAutomation(prompt: true)
                settings.requesting = false
            }
        }
    }

    private func openPrivacy(_ section: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(section)") {
            NSWorkspace.shared.open(url)
        }
    }

    private func configureUpdates() {
        updateTimer?.invalidate()
        guard settings.preferences.checkAutomatically else { return }
        checkIfDue()
        updateTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
        updateTimer?.tolerance = 300
    }

    private func checkIfDue() {
        let last = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        if Date().timeIntervalSince(last) >= 86400 { fetchRelease(manual: false) }
    }

    @objc private func checkForUpdates() { fetchRelease(manual: true) }

    private func fetchRelease(manual: Bool) {
        guard !checking else { return }
        checking = true
        Task {
            defer { checking = false }
            do {
                let endpoint = URL(string: "https://api.github.com/repos/kirawjl/LookSize/releases/latest")!
                var request = URLRequest(url: endpoint, timeoutInterval: 12)
                request.setValue("LookSize", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                struct Release: Decodable { let tag_name: String }
                let tag = try JSONDecoder().decode(Release.self, from: data).tag_name
                UserDefaults.standard.set(Date(), forKey: "lastUpdateCheck")
                if ReleaseVersion.isNewer(tag, than: version) {
                    availableVersion = tag
                    if manual { downloadUpdate() }
                } else if manual {
                    message("没有可用更新", "本机版本为 \(version)，GitHub 最新正式版为 \(tag)。")
                }
            } catch {
                if manual { message("无法检查更新", "暂时无法连接 GitHub，请稍后重试。") }
            }
        }
    }

    @objc private func downloadUpdate() {
        guard let availableVersion else { return }
        let alert = NSAlert()
        alert.messageText = "发现 LookSize \(availableVersion)"
        alert.informativeText = "当前版本为 \(version)。可在 GitHub 查看更新内容并下载安装包。"
        alert.addButton(withTitle: "前往下载")
        alert.addButton(withTitle: "稍后")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(string: "https://github.com/kirawjl/LookSize/releases/latest")!)
        }
    }

    private func message(_ title: String, _ body: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = body
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func showAbout() {
        message("LookSize \(version)", "在 Finder 快速查看时显示图片和视频参数。悬浮文字不会修改原文件。")
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func refreshLaunchAtLoginStatus() {
        // 系统设置也能更改登录项，始终读取系统状态，不用本地偏好伪造开关状态。
        switch SMAppService.mainApp.status {
        case .enabled:
            launchAtLoginItem.title = "登录时启动"
            launchAtLoginItem.state = .on
        case .requiresApproval:
            launchAtLoginItem.title = "登录时启动（需要系统批准）…"
            launchAtLoginItem.state = .mixed
        case .notRegistered:
            launchAtLoginItem.title = "登录时启动"
            launchAtLoginItem.state = .off
        case .notFound:
            launchAtLoginItem.title = "登录时启动（应用不可用）…"
            launchAtLoginItem.state = .off
        @unknown default:
            launchAtLoginItem.title = "登录时启动（状态未知）…"
            launchAtLoginItem.state = .off
        }
    }

    @objc private func toggleLaunchAtLogin() {
        defer { refreshLaunchAtLoginStatus() }

        do {
            switch SMAppService.mainApp.status {
            case .enabled:
                try SMAppService.mainApp.unregister()
            case .notRegistered:
                try SMAppService.mainApp.register()
                if SMAppService.mainApp.status == .requiresApproval {
                    showLaunchAtLoginApproval()
                }
            case .requiresApproval:
                // 等待批准不等于已开启；允许前往设置批准，也允许撤销注册。
                showLaunchAtLoginApproval()
            case .notFound:
                showLaunchAtLoginError("请将 LookSize.app 安装到“应用程序”文件夹，从该位置启动后重试。")
            @unknown default:
                showLaunchAtLoginError("无法识别当前登录项状态，请在系统设置的“登录项”中检查 LookSize。")
            }
        } catch {
            showLaunchAtLoginError(error.localizedDescription)
        }
    }

    private func showLaunchAtLoginApproval() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "登录时启动需要批准"
        alert.informativeText = "请在系统设置的“登录项”中允许 LookSize。批准后，LookSize 会在你登录 Mac 时自动运行。"
        alert.addButton(withTitle: "打开登录项设置")
        alert.addButton(withTitle: "关闭登录时启动")
        alert.addButton(withTitle: "稍后")

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            SMAppService.openSystemSettingsLoginItems()
        case .alertSecondButtonReturn:
            do {
                try SMAppService.mainApp.unregister()
            } catch {
                showLaunchAtLoginError(error.localizedDescription)
            }
        default:
            break
        }
    }

    private func showLaunchAtLoginError(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "无法更改登录时启动"
        alert.informativeText = message
        alert.addButton(withTitle: "确定")
        alert.addButton(withTitle: "打开登录项设置")
        if alert.runModal() == .alertSecondButtonReturn {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

}
