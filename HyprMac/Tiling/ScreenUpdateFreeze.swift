// Holds the screen still while a layout pass writes several windows, so the
// half-written states between setters (one window grown over its neighbour,
// then moved, then the next) are never drawn: the new layout appears in one
// step. Fork-only, opt in with the `HyprMacFreezeLayoutWrites` default.
//
// SLSDisableUpdate is the window server's own freeze; it ends by itself
// after about a second, so a pass that hangs cannot leave the screen stuck.
// The hold lasts through the writes and the apps' first redraw: it ends at
// the first stable readback, or `redrawAllowance` after the writes.

import Foundation

enum ScreenUpdateFreeze {
    static let enabled = UserDefaults.standard.bool(forKey: "HyprMacFreezeLayoutWrites")

    private typealias MainConnectionID = @convention(c) () -> Int32
    fileprivate typealias UpdateCall = @convention(c) (Int32) -> Int32

    private static let calls: (MainConnectionID, UpdateCall, UpdateCall)? = {
        // RTLD_DEFAULT: SkyLight is already linked
        let handle = UnsafeMutableRawPointer(bitPattern: -2)
        guard let main = dlsym(handle, "SLSMainConnectionID"),
              let disable = dlsym(handle, "SLSDisableUpdate"),
              let reenable = dlsym(handle, "SLSReenableUpdate") else { return nil }
        return (unsafeBitCast(main, to: MainConnectionID.self),
                unsafeBitCast(disable, to: UpdateCall.self),
                unsafeBitCast(reenable, to: UpdateCall.self))
    }()

    /// How long the hold may outlast the writes while the apps redraw.
    static let redrawAllowance: TimeInterval = 0.2
    /// The least it outlasts them, stable or not: an app reads back its new
    /// frame before it has drawn into it, and the uncovered part shows the
    /// wallpaper. `HyprMacFreezeHoldMs` (0 to 200) tunes it.
    static let minimumRedraw: TimeInterval = {
        let ms = UserDefaults.standard.object(forKey: "HyprMacFreezeHoldMs") as? Double ?? 80
        return min(max(ms, 0), 200) / 1000
    }()

    /// A hold on screen updates. `end` is idempotent; a hold not ended by
    /// its owner ends when released.
    final class Hold {
        private let connection: Int32
        private let reenable: UpdateCall
        private(set) var active = true
        fileprivate init(connection: Int32, reenable: @escaping UpdateCall) {
            self.connection = connection
            self.reenable = reenable
        }
        func end() {
            guard active else { return }
            active = false
            _ = reenable(connection)
        }
        deinit { end() }
    }

    /// Holds screen updates, when on and for more than one window. A single
    /// window has no in-between state worth hiding.
    static func begin(windowCount: Int) -> Hold? {
        guard enabled, windowCount > 1, let (main, disable, reenable) = calls else { return nil }
        let connection = main()
        _ = disable(connection)
        return Hold(connection: connection, reenable: reenable)
    }
}
