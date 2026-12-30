import AppKit
import LookSizeCore
import OSLog

@MainActor
final class QuickLookMonitor {
    private struct Entry: Sendable {
        let date: Date?
        let size: Int?
        let metadata: MediaDisplayMetadata

        // 网络卷上的属性查询也可能阻塞，缓存命中检查和实际读取都放在后台。
        nonisolated static func read(_ url: URL, cached: Entry?) async -> Entry? {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            guard !Task.isCancelled else { return nil }
            if let cached, let date = values?.contentModificationDate,
               cached.date == date, cached.size == values?.fileSize { return cached }
            guard let metadata = await MediaMetadataReader().metadata(for: url) else { return nil }
            return Entry(date: values?.contentModificationDate, size: values?.fileSize, metadata: metadata)
        }
    }

    var onStateChange: (() -> Void)?
    var preferences = DisplayPreferences() {
        didSet { if preferences != oldValue { display() } }
    }
    private(set) var isEnabled = true
    private(set) var permissionGranted = AccessibilityPermission.isGranted
    private(set) var automationPermissionStatus: FinderAutomationPermissionStatus?
    private(set) var metadata: MediaDisplayMetadata?
    private(set) var readFailed = false
    var currentFileName: String? { url?.lastPathComponent }
    var isQuickLookVisible: Bool { window != nil }
    var info: String? {
        metadata.map { MetadataFormatting.overlayText(metadata: $0, fields: preferences.fields) }
    }

    private let selectionReader = FinderSelectionReader()
    private let scanner = QuickLookWindowScanner()
    private let overlay = TitleOverlayController()
    private let notifications = FinderNotifications()
    private let logger = Logger(subsystem: "com.wangke.LookSize", category: "monitor")
    private var timer: Timer?
    private var activation: NSObjectProtocol?
    private var event: DispatchWorkItem?
    private var window: QuickLookWindowSnapshot?
    private var selection: [URL] = []
    private var url: URL?
    private var job: Task<Void, Never>?
    private var cache: [URL: Entry] = [:]
    private var permissionJob: Task<FinderAutomationPermissionStatus, Never>?
    private var lastPermissionProbe = Date.distantPast
    private var lastSelectionProbe = Date.distantPast
    private var lastTitleProbe = Date.distantPast
    private var lastMovement = Date.distantPast
    private var lastFileProbe = Date.distantPast
    private var selectionPending = false
    private var generation = 0
    private var failures = 0
    private var lastNonEmpty = Date.distantPast

    func start() {
        notifications.onChange = { [weak self] in self?.scheduleEvent() }
        activation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateActivity() }
        }
        refreshPermissions()
        updateActivity()
    }

    func stop() {
        if let activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
        activation = nil
        suspend()
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        updateActivity()
        onStateChange?()
    }

    func refreshPermissions() {
        let trusted = AccessibilityPermission.isGranted
        if trusted != permissionGranted {
            permissionGranted = trusted
            onStateChange?()
            updateActivity()
        }
        guard permissionJob == nil else { return }
        lastPermissionProbe = Date()
        Task { await checkAutomation(prompt: false) }
    }

    func checkAutomation(prompt: Bool) async {
        if let permissionJob {
            let status = await permissionJob.value
            if !prompt || status.isAuthorized { return }
        }
        let task = Task.detached(priority: .userInitiated) {
            FinderAutomationPermission.status(prompt: prompt)
        }
        permissionJob = task
        let status = await task.value
        permissionJob = nil
        if status != automationPermissionStatus {
            automationPermissionStatus = status
            onStateChange?()
        }
    }

    private var finder: NSRunningApplication? {
        let app = NSWorkspace.shared.frontmostApplication
        return app?.bundleIdentifier == "com.apple.finder" ? app : nil
    }

    private func updateActivity() {
        guard isEnabled, let finder else { suspend(); return }
        if permissionGranted { notifications.listen(to: finder.processIdentifier) }
        else { notifications.stop(); closePreview() }
        lastSelectionProbe = .distantPast
        tick()
    }

    private func suspend() {
        timer?.invalidate()
        timer = nil
        event?.cancel()
        event = nil
        notifications.stop()
        closePreview()
        selection = []
    }

    private func scheduleEvent() {
        guard event == nil, isEnabled else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.event = nil
            if self.window == nil { self.lastSelectionProbe = .distantPast }
            self.tick()
        }
        event = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025, execute: work)
    }

    private func schedule(_ interval: TimeInterval) {
        guard timer?.timeInterval != interval else { return }
        timer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = interval * 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard isEnabled, finder != nil else { suspend(); return }
        let now = Date()
        if now.timeIntervalSince(lastPermissionProbe) > 2 {
            lastPermissionProbe = now
            refreshPermissions()
        }
        guard permissionGranted else { schedule(2); return }
        let previous = window
        guard let snapshot = scanner.visibleWindow() else {
            if previous != nil { closePreview() }
            schedule(0.55)
            if now.timeIntervalSince(lastSelectionProbe) > 0.8 { probeSelection() }
            return
        }
        let changed = previous?.windowID != snapshot.windowID
        window = snapshot
        if changed {
            clearFile()
            lastTitleProbe = .distantPast
            lastSelectionProbe = .distantPast
            onStateChange?()
        }
        if snapshot.frame != previous?.frame {
            lastMovement = now
            if previous?.frame.size != snapshot.frame.size { display() }
            else { overlay.reposition(within: snapshot.frame) }
        }
        schedule(now.timeIntervalSince(lastMovement) < 0.3 ? 1.0 / 30 : 0.15)
        let interval = metadata == nil ? 0.35 : 0.55
        if now.timeIntervalSince(lastSelectionProbe) > interval { probeSelection() }
        if previous?.title != snapshot.title || now.timeIntervalSince(lastTitleProbe) > 0.25 {
            resolve()
        }
    }

    private func probeSelection() {
        guard !selectionPending else { return }
        selectionPending = true
        lastSelectionProbe = Date()
        let session = generation
        selectionReader.selectedFileURLs { [weak self] urls in
            guard let self else { return }
            self.selectionPending = false
            guard session == self.generation, self.isEnabled, self.finder != nil,
                  self.permissionGranted else { return }
            var files = urls
            if files.isEmpty, self.window != nil, self.automationPermissionStatus?.isAuthorized == true {
                files = FinderSelectionReader.automationSelection()
            }
            if !files.isEmpty { self.lastNonEmpty = Date() }
            // 预览刚弹出时选择可能短暂为空，只允许很短的保留期。
            if files.isEmpty, self.window != nil, Date().timeIntervalSince(self.lastNonEmpty) < 0.8 { return }
            if files != self.selection {
                self.selection = files
                self.resolve()
            }
        }
    }

    private func resolve() {
        guard let window else { return }
        lastTitleProbe = Date()
        let title = scanner.previewTitle(in: window, candidates: selection)
        guard let file = PreviewSelection.choose(selection, title: title),
              MediaMetadataReader.supports(file) else {
            if url != nil { clearFile(); onStateChange?() }
            return
        }
        if file != url {
            clearFile()
            url = file
            onStateChange?()
        }
        guard job == nil, failures < 3 else { return }
        let delay: TimeInterval = failures > 0 ? Double(failures) * 0.65 : 3
        guard Date().timeIntervalSince(lastFileProbe) >= delay else { return }
        lastFileProbe = Date()
        let cached = cache[file]
        job = Task { [weak self] in
            let result = await Entry.read(file, cached: cached)
            guard !Task.isCancelled, let self, self.url == file else { return }
            self.job = nil
            guard let result else {
                self.failures += 1
                self.metadata = nil
                self.overlay.hide()
                self.readFailed = self.failures >= 3
                self.logger.debug("媒体读取失败，尝试次数 \(self.failures)")
                self.onStateChange?()
                return
            }
            self.failures = 0
            self.readFailed = false
            if self.cache.count >= 256, let first = self.cache.keys.first { self.cache.removeValue(forKey: first) }
            self.cache[file] = result
            if result.metadata != self.metadata {
                self.metadata = result.metadata
                self.display()
                self.onStateChange?()
            }
        }
    }

    func retry() {
        failures = 0
        readFailed = false
        lastFileProbe = .distantPast
        resolve()
        onStateChange?()
    }

    private func display() {
        guard let window, let url, let info else { return }
        let name = url.lastPathComponent
        let anchor = scanner.overlayAnchor(fileName: name, in: window)
        overlay.show(text: info, preferences: preferences, anchor: anchor, within: window.frame)
    }

    private func clearFile() {
        job?.cancel()
        job = nil
        url = nil
        metadata = nil
        readFailed = false
        failures = 0
        lastFileProbe = .distantPast
        overlay.hide()
    }

    private func closePreview() {
        generation &+= 1
        let wasVisible = window != nil
        window = nil
        scanner.reset()
        clearFile()
        if wasVisible { onStateChange?() }
    }
}
