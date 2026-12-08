import XCTest
@testable import HyprMac

final class HyprGrabTapTests: XCTestCase {
    private let left = CGRect(x: 0, y: 0, width: 800, height: 1000)
    private let right = CGRect(x: 808, y: 0, width: 800, height: 1000)
    private let floater = CGRect(x: 600, y: 300, width: 400, height: 300)

    // Hypr + press anywhere on a tile takes it, title bar or not
    func testAHyprPressOnATileGrabsIt() {
        XCTAssertTrue(HyprGrabTap.grabs(at: CGPoint(x: 400, y: 500), hyprHeld: true,
                                        tiles: [left, right], floaters: []))
        XCTAssertTrue(HyprGrabTap.grabs(at: CGPoint(x: 1200, y: 10), hyprHeld: true,
                                        tiles: [left, right], floaters: []))
    }

    // with Right Command as Hypr, Left Command grabs too: either side of the
    // Hypr key's modifier counts, and other modifiers don't
    func testEitherSideOfTheHyprModifierIsAGrabKey() {
        let command = HyprKey.rightCommand.nativeModifierFlag
        XCTAssertTrue(HyprGrabTap.grabKeyHeld(hyprHeld: false, flags: .maskCommand, grabModifier: command))
        XCTAssertTrue(HyprGrabTap.grabKeyHeld(hyprHeld: true, flags: [], grabModifier: command))
        XCTAssertFalse(HyprGrabTap.grabKeyHeld(hyprHeld: false, flags: .maskAlternate, grabModifier: command))
        XCTAssertFalse(HyprGrabTap.grabKeyHeld(hyprHeld: false, flags: [], grabModifier: command))
        // Caps Lock has no modifier flag: only Hypr itself grabs
        XCTAssertFalse(HyprGrabTap.grabKeyHeld(hyprHeld: false, flags: .maskCommand,
                                               grabModifier: HyprKey.capsLock.nativeModifierFlag))
    }

    // without Hypr the press belongs to the app
    func testAPressWithoutHyprIsLeftAlone() {
        XCTAssertFalse(HyprGrabTap.grabs(at: CGPoint(x: 400, y: 500), hyprHeld: false,
                                         tiles: [left, right], floaters: []))
    }

    // the gap, the desktop and a floater over a tile are not tiles
    func testAHyprPressOffEveryTileOrOnAFloaterIsLeftAlone() {
        XCTAssertFalse(HyprGrabTap.grabs(at: CGPoint(x: 804, y: 500), hyprHeld: true,
                                         tiles: [left, right], floaters: []))
        XCTAssertFalse(HyprGrabTap.grabs(at: CGPoint(x: 700, y: 400), hyprHeld: true,
                                         tiles: [left, right], floaters: [floater]))
    }
}
