import AppKit

/// The frontmost app's pid for the hover path, kept from NSWorkspace's
/// activation notices instead of asked for on every mouse move.
///
/// `NSWorkspace.frontmostApplication` is a LaunchServices round trip plus a
/// `sysctl` each call, and hover asked it on every mouse move it handled (up
/// to the hover rate, 120 Hz by default): the largest cost in
/// `MouseTrackingManager.handleMouseMove` in a Time Profiler run.
///
/// A notice lands a moment after the switch it reports. A click is what
/// opens a menu, often in an app it brings forward, and the popup guards
/// read the frontmost pid right then, so a press marks the value stale and
/// the next read asks NSWorkspace again.
final class FrontmostAppCache {
    static let shared = FrontmostAppCache()

    private var cached: pid_t?
    private var stale = true
    private var observer: NSObjectProtocol?

    private init() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self else { return }
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self.cached = app.processIdentifier
                self.stale = false
            } else {
                self.stale = true
            }
        }
    }

    var pid: pid_t? {
        if stale {
            cached = NSWorkspace.shared.frontmostApplication?.processIdentifier
            stale = false
        }
        return cached
    }

    /// The next read asks NSWorkspace: a mouse press may have changed the
    /// frontmost app before its notice arrives.
    func invalidate() {
        stale = true
    }
}
