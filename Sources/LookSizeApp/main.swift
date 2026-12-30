import AppKit

let application = NSApplication.shared
if let identifier = Bundle.main.bundleIdentifier,
   let existing = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
    .filter({ !$0.isTerminated && $0.processIdentifier != getpid() })
    .first(where: { ($0.launchDate ?? .distantPast) <= (NSRunningApplication.current.launchDate ?? Date()) }) {
    existing.activate(options: [.activateIgnoringOtherApps])
    exit(0)
}
let delegate = MainActor.assumeIsolated { AppDelegate() }
application.delegate = delegate
application.run()
