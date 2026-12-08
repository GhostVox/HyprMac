// Smoothness measurement, off unless the `HyprMacPerfLog` default is set.
//
// - ActionTiming: how long a user action held the main thread, from
//   dispatch to the end of its synchronous work (`sync`), and to the first
//   idle turn after it, which takes in the work it queued (`idle`).
// - MainThreadStallMonitor: a watchdog thread that pings the main thread
//   every few milliseconds and logs every stall longer than a frame. A
//   stall is time nothing HyprMac draws can move: borders, dim, hover.
//
// Both log at .notice under the "perf" prefix so a benchmark can read
// them back with `log show`.

import Foundation
import QuartzCore

enum ActionTiming {
    static let enabled = UserDefaults.standard.bool(forKey: "HyprMacPerfLog")

    static func record(_ name: String, started: CFTimeInterval) {
        guard enabled else { return }
        let sync = (CACurrentMediaTime() - started) * 1000
        DispatchQueue.main.async {
            let idle = (CACurrentMediaTime() - started) * 1000
            hyprLog(.notice, .lifecycle, String(format: "perf action=%@ sync=%.1fms idle=%.1fms", name, sync, idle))
        }
    }
}

final class MainThreadStallMonitor {
    static let shared = MainThreadStallMonitor()
    /// A frame at 60 Hz. Shorter waits are not visible.
    static let threshold: CFTimeInterval = 0.016
    private static let interval: useconds_t = 4_000

    private var thread: Thread?

    func start() {
        guard ActionTiming.enabled, thread == nil else { return }
        let thread = Thread {
            let lock = NSLock()
            var answered = true
            var sentAt = CACurrentMediaTime()
            while !Thread.current.isCancelled {
                lock.lock()
                let waiting = !answered
                let since = CACurrentMediaTime() - sentAt
                lock.unlock()
                if waiting {
                    usleep(Self.interval)
                    continue
                }
                lock.lock()
                answered = false
                sentAt = CACurrentMediaTime()
                let sent = sentAt
                lock.unlock()
                _ = since
                DispatchQueue.main.async {
                    let waited = CACurrentMediaTime() - sent
                    lock.lock()
                    answered = true
                    lock.unlock()
                    if waited >= Self.threshold {
                        hyprLog(.notice, .lifecycle, String(format: "perf stall=%.1fms", waited * 1000))
                    }
                }
                usleep(Self.interval)
            }
        }
        thread.name = "HyprMac.StallMonitor"
        thread.qualityOfService = .utility
        thread.start()
        self.thread = thread
        hyprLog(.notice, .lifecycle, "perf stall monitor on")
    }
}
