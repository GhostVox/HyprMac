// Hypr + drag anywhere on a tiled window moves it, and the drop swaps it
// with the tile under the pointer, as Super + drag does in Hyprland.
// macOS moves a window only by its title bar, so this active tap takes the
// press, the drag and the release while the Hypr key is held over a tile and
// hands them to the main thread, which moves the window itself and runs the
// drop through the tiled drag path with the swap latched.
//
// A press with no drag is a plain Hypr click (Cmd+click on a link, a
// multi-select): the release puts the press and the release back into the
// stream unchanged, so the app sees the click it would have had.
//
// Runs on its own thread like `StandInPressTap`, so a busy main thread never
// holds up the mouse. It reads only a snapshot the main thread keeps current.

import Cocoa

final class HyprGrabTap {
    /// main thread: a grab started past the drag threshold, at the press
    /// point and the current point (CG, y down)
    var onBegin: (_ press: CGPoint, _ point: CGPoint) -> Void = { _, _ in }
    /// main thread: the pointer moved during a grab. At most about 30 a
    /// second: it only moves the drop preview. The window itself follows
    /// every move through `mover`, straight from the tap thread
    var onMove: (_ point: CGPoint) -> Void = { _ in }
    let mover = HyprGrabMover()
    private static let previewInterval: CFAbsoluteTime = 1.0 / 30
    // tap thread only
    private var lastPreview: CFAbsoluteTime = 0
    /// main thread: the button came up during a grab
    var onEnd: (_ point: CGPoint) -> Void = { _ in }

    private let lock = NSLock()
    private var hyprHeld = false
    /// The Hypr key's modifier when it is one (Command for Left or Right
    /// Command). Either side of it held at the press starts a grab, so the
    /// other hand's key grabs too while Hypr shortcuts stay on the one key.
    private var grabModifier: CGEventFlags?
    private var tiles: [CGRect] = []
    private var floaters: [CGRect] = []
    private var tap: CFMachPort?
    private var runLoop: CFRunLoop?
    private var source: CFRunLoopSource?

    private enum Gesture {
        case idle
        /// the press, held back until the drag decides
        case pressed(down: CGEvent, at: CGPoint)
        case grabbing
    }
    // tap thread only
    private var gesture: Gesture = .idle

    var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return tap != nil
    }

    func setHyprHeld(_ held: Bool) {
        lock.lock(); hyprHeld = held; lock.unlock()
    }

    func setHyprKey(_ key: HyprKey) {
        lock.lock(); grabModifier = key.nativeModifierFlag; lock.unlock()
    }

    /// Whether a press with `flags` is a grab press: the Hypr key held, or
    /// either side of the Hypr key's modifier. Pure, for tests.
    static func grabKeyHeld(hyprHeld: Bool, flags: CGEventFlags, grabModifier: CGEventFlags?) -> Bool {
        hyprHeld || grabModifier.map { flags.contains($0) } == true
    }

    /// The tiles a grab may start on and the floaters above them, from the
    /// main thread, in CG coordinates.
    func update(tiles: [CGRect], floaters: [CGRect]) {
        lock.lock()
        self.tiles = tiles
        self.floaters = floaters
        lock.unlock()
    }

    func start() {
        guard !isRunning else { return }
        let mask: CGEventMask = (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseDragged.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)
        let refcon = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                          options: .defaultTap, eventsOfInterest: mask,
                                          callback: hyprGrabCallback, userInfo: refcon) else {
            hyprLog(.notice, .mouse, "Hypr grab tap could not be created")
            return
        }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        lock.lock()
        self.tap = tap
        self.source = source
        lock.unlock()
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            self?.lock.lock()
            self?.runLoop = CFRunLoopGetCurrent()
            self?.lock.unlock()
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "HyprMac.HyprGrabTap"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        hyprLog(.notice, .mouse, "Hypr grab tap on")
    }

    func stop() {
        lock.lock()
        let tap = self.tap, source = self.source, runLoop = self.runLoop
        self.tap = nil
        self.source = nil
        self.runLoop = nil
        lock.unlock()
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        if let runLoop {
            if let source { CFRunLoopRemoveSource(runLoop, source, .commonModes) }
            CFRunLoopStop(runLoop)
        }
        CFMachPortInvalidate(tap)
        hyprLog(.notice, .mouse, "Hypr grab tap off")
    }

    /// Whether a Hypr press at `point` starts a grab: on a tile and under no
    /// floater. Pure, for tests.
    static func grabs(at point: CGPoint, hyprHeld: Bool, tiles: [CGRect], floaters: [CGRect]) -> Bool {
        hyprHeld && tiles.contains { $0.contains(point) } && !floaters.contains { $0.contains(point) }
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            lock.lock(); let tap = self.tap; lock.unlock()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            hyprLog(.notice, .mouse, "Hypr grab tap re-enabled after \(type == .tapDisabledByTimeout ? "timeout" : "user input")")
            // a gesture cut short ends as a plain release on the main thread
            if case .grabbing = gesture {
                let point = event.location
                DispatchQueue.main.async { [weak self] in self?.onEnd(point) }
            }
            gesture = .idle
            return Unmanaged.passUnretained(event)
        case .leftMouseDown:
            // our own replay of a held-back click goes through untouched
            guard event.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()) else {
                return Unmanaged.passUnretained(event)
            }
            let point = event.location
            lock.lock()
            let held = Self.grabKeyHeld(hyprHeld: hyprHeld, flags: event.flags, grabModifier: grabModifier)
            let grabs = Self.grabs(at: point, hyprHeld: held, tiles: tiles, floaters: floaters)
            let tileCount = tiles.count, onTile = tiles.contains { $0.contains(point) }
            let onFloater = floaters.contains { $0.contains(point) }
            lock.unlock()
            if held {
                hyprLog(.notice, .mouse, "Hypr grab press at (\(Int(point.x)),\(Int(point.y))): "
                        + "\(grabs ? "held for a grab" : "passed on") (tiles=\(tileCount) onTile=\(onTile) "
                        + "onFloater=\(onFloater))")
            }
            guard grabs, let copy = event.copy() else {
                gesture = .idle
                return Unmanaged.passUnretained(event)
            }
            gesture = .pressed(down: copy, at: point)
            return nil
        case .leftMouseDragged:
            switch gesture {
            case .idle:
                return Unmanaged.passUnretained(event)
            case .pressed(_, let at):
                let point = event.location
                guard hypot(point.x - at.x, point.y - at.y) >= TilingConfig.dragThresholdPx else { return nil }
                gesture = .grabbing
                DispatchQueue.main.async { [weak self] in self?.onBegin(at, point) }
                return nil
            case .grabbing:
                let point = event.location
                mover.move(to: point)
                let now = CFAbsoluteTimeGetCurrent()
                if now - lastPreview >= Self.previewInterval {
                    lastPreview = now
                    DispatchQueue.main.async { [weak self] in self?.onMove(point) }
                }
                return nil
            }
        case .leftMouseUp:
            switch gesture {
            case .idle:
                // includes our own replayed release
                return Unmanaged.passUnretained(event)
            case .pressed(let down, _):
                // a click, not a grab: the app gets the press it was owed and
                // then this release, both posted from here so they arrive in
                // order. marked as ours so this tap lets them through
                gesture = .idle
                guard let press = down.copy(), let release = event.copy() else {
                    return Unmanaged.passUnretained(event)
                }
                for replay in [press, release] {
                    replay.setIntegerValueField(.eventSourceUnixProcessID, value: Int64(getpid()))
                    replay.post(tap: .cgSessionEventTap)
                }
                return nil
            case .grabbing:
                gesture = .idle
                let point = event.location
                DispatchQueue.main.async { [weak self] in self?.onEnd(point) }
                return nil
            }
        default:
            return Unmanaged.passUnretained(event)
        }
    }
}

/// Moves a grabbed window off the main thread.
///
/// An AX position write is a round trip to the window's app, and a slow app
/// (Teams, Chrome under load) holds it for tens of milliseconds. Written
/// from the main thread once per drag event, the window lagged the pointer
/// and everything else on the main thread waited behind it. Here one serial
/// queue writes, the tap thread feeds it the pointer directly, and only the
/// newest point is ever written: a slow write skips the points that came in
/// meanwhile instead of queueing them.
final class HyprGrabMover {
    private let queue = DispatchQueue(label: "HyprMac.HyprGrabMover", qos: .userInteractive)
    private let lock = NSLock()
    private var element: AXUIElement?
    private var origin: CGPoint = .zero
    private var press: CGPoint = .zero
    private var pending: CGPoint?
    private var writing = false

    /// Main thread, at the grab: the window and where it stood at the press.
    func begin(element: AXUIElement, origin: CGPoint, press: CGPoint) {
        lock.lock()
        self.element = element
        self.origin = origin
        self.press = press
        pending = nil
        lock.unlock()
    }

    /// Any thread: the pointer is at `point`.
    func move(to point: CGPoint) {
        lock.lock()
        guard element != nil else { lock.unlock(); return }
        pending = point
        let start = !writing
        if start { writing = true }
        lock.unlock()
        if start { queue.async { [weak self] in self?.drain() } }
    }

    /// Main thread, at the release: `done` runs on the main thread once the
    /// last point is written, so the drop reads where the window ended up.
    func finish(at point: CGPoint, _ done: @escaping () -> Void) {
        move(to: point)
        queue.async { [weak self] in
            self?.lock.lock()
            self?.element = nil
            self?.pending = nil
            self?.lock.unlock()
            DispatchQueue.main.async(execute: done)
        }
    }

    private func drain() {
        while true {
            lock.lock()
            guard let element, let point = pending else {
                writing = false
                lock.unlock()
                return
            }
            pending = nil
            var target = CGPoint(x: origin.x + point.x - press.x, y: origin.y + point.y - press.y)
            lock.unlock()
            if let value = AXValueCreate(.cgPoint, &target) {
                AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
            }
        }
    }
}

private func hyprGrabCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let tap = Unmanaged<HyprGrabTap>.fromOpaque(refcon).takeUnretainedValue()
    return tap.handle(type: type, event: event)
}
