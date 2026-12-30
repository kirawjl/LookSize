import AppKit
import ApplicationServices

// Finder 对不同视图提供的通知不同，始终保留低频的窗口检查。
final class FinderNotifications {
    private var observer: AXObserver?
    private var pid: pid_t?
    var onChange: (() -> Void)?

    func listen(to finderPID: pid_t) {
        guard pid != finderPID else { return }
        stop()
        pid = finderPID
        var result: AXObserver?
        let status = AXObserverCreate(finderPID, { _, _, _, context in
            guard let context else { return }
            let listener = Unmanaged<FinderNotifications>.fromOpaque(context).takeUnretainedValue()
            listener.onChange?()
        }, &result)
        guard status == .success, let result else { return }
        observer = result
        let app = AXUIElementCreateApplication(finderPID)
        AXUIElementSetMessagingTimeout(app, 0.2)
        for key in [kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification,
                    kAXSelectedChildrenChangedNotification, kAXSelectedRowsChangedNotification,
                    kAXWindowMovedNotification, kAXWindowResizedNotification,
                    kAXUIElementDestroyedNotification, kAXTitleChangedNotification] {
            AXObserverAddNotification(result, app, key as CFString, Unmanaged.passUnretained(self).toOpaque())
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(result), .commonModes)
    }

    func stop() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        pid = nil
    }

    deinit { stop() }
}
