// Slides real windows to their new spots before a layout pass writes them,
// so a swap reads as motion instead of two windows blinking places.
//
// macOS gives a window manager no compositor: the only way to move another
// app's window is an AX position write, a round trip to that app. So each
// window slides on its own thread with position-only writes along an
// ease-out path, paced by the clock rather than by frame count: a slow app
// gets fewer, larger steps and still lands on time. Size is left to the
// pass that follows, which writes and verifies the final frames as always.

import Cocoa

enum WindowSlide {
    struct Slide {
        let element: AXUIElement
        let from: CGPoint
        let to: CGPoint
    }

    static let duration: CFTimeInterval = 0.15
    static let step: useconds_t = 16_000
    /// How long the caller waits for a slow app before the pass writes anyway.
    static let maximumWait: DispatchTimeInterval = .milliseconds(350)
    /// Shorter than this is a nudge, not a move worth animating.
    static let minimumTravel: CGFloat = 24

    static func easeOut(_ t: Double) -> Double {
        let clamped = min(max(t, 0), 1)
        return 1 - pow(1 - clamped, 3)
    }

    static func point(from: CGPoint, to: CGPoint, progress t: Double) -> CGPoint {
        CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
    }

    /// The slides worth running: windows that travel at least
    /// `minimumTravel`. Pure, for tests.
    static func worthSliding(_ slides: [Slide]) -> [Slide] {
        slides.filter { hypot($0.to.x - $0.from.x, $0.to.y - $0.from.y) >= minimumTravel }
    }

    /// Runs every slide at once and returns when all have landed or
    /// `maximumWait` has passed. A slide still running then stops before
    /// its next write, so it cannot move a window after the pass has.
    static func run(_ slides: [Slide]) {
        let slides = worthSliding(slides)
        guard !slides.isEmpty else { return }
        let group = DispatchGroup()
        let cancelled = Cancelled()
        let start = CACurrentMediaTime()
        for slide in slides {
            group.enter()
            DispatchQueue.global(qos: .userInteractive).async {
                defer { group.leave() }
                while !cancelled.value {
                    let t = (CACurrentMediaTime() - start) / duration
                    var p = point(from: slide.from, to: slide.to, progress: easeOut(t))
                    if let value = AXValueCreate(.cgPoint, &p) {
                        AXUIElementSetAttributeValue(slide.element, kAXPositionAttribute as CFString, value)
                    }
                    if t >= 1 { return }
                    usleep(step)
                }
            }
        }
        if group.wait(timeout: .now() + maximumWait) == .timedOut {
            cancelled.value = true
            hyprLog(.notice, .tiling, "window slide: an app was too slow, writing the layout anyway")
        }
    }

    private final class Cancelled: @unchecked Sendable {
        private let lock = NSLock()
        private var flag = false
        var value: Bool {
            get { lock.lock(); defer { lock.unlock() }; return flag }
            set { lock.lock(); flag = newValue; lock.unlock() }
        }
    }
}
