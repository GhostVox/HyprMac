import AppKit

/// A click on a number in the menu bar strip switches to that workspace, as
/// on a Hyprland bar. A click anywhere else on the item (the scratchpad mark,
/// the fullscreen icon, the Compact badge, the padding) opens the menu as
/// before.
///
/// `MenuBarExtra` gives no hook for where a click landed, so a local monitor
/// reads the mouse-down on the item's own status bar window first and
/// swallows it when it lands on a number. The strip is one image centred in
/// the item's button, and `MenuBarPresentation.numbersWorkspace` lays the
/// numbers out the same way `numbersImage` draws them.
final class MenuBarNumberClicks {
    private var monitor: Any?
    private let switchTo: (Int) -> Void

    init(switchTo: @escaping (Int) -> Void) {
        self.switchTo = switchTo
    }

    deinit { stop() }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self, let workspace = self.workspace(for: event) else { return event }
            self.switchTo(workspace)
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func workspace(for event: NSEvent) -> Int? {
        guard let window = event.window,
              NSStringFromClass(type(of: window)).contains("StatusBarWindow"),
              let content = window.contentView else { return nil }
        let state = MenuBarState.shared
        // the Numbers strip alone: Compact shows one badge, and the update
        // dot sits beside the strip and moves it off centre
        guard UserConfig.shared.enabled, MenuBarStyle.stored == .full, state.hasData,
              UpdateState.shared.notice == nil,
              let image = MenuBarPresentation.numbersImage(
                state.numberEntries,
                scratchpadHasWindows: state.scratchpadHasWindows,
                scratchpadVisible: state.scratchpadVisible,
                fullscreen: state.isFullscreen) else { return nil }
        let point = content.convert(event.locationInWindow, from: nil)
        let x = point.x - (content.bounds.width - image.size.width) / 2
        let workspace = MenuBarPresentation.numbersWorkspace(
            at: x, entries: state.numberEntries,
            scratchpadHasWindows: state.scratchpadHasWindows,
            fullscreen: state.isFullscreen)
        hyprLog(.debug, .ui, "menu bar click at x=\(Int(x)) of \(Int(image.size.width)) "
                + "(button \(Int(content.bounds.width))) -> \(workspace.map { "ws\($0)" } ?? "menu")")
        return workspace
    }
}
