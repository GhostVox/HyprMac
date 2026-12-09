import XCTest
@testable import HyprMac

final class IgnoredSizeRewriteTests: XCTestCase {
    private func ignored(read: CGRect, target: CGRect, prior: CGSize, floor: CGSize? = nil) -> Bool {
        FrameSizingAttempt.ignoredSizeWrite(read: read, target: target, prior: prior,
                                            floor: floor, tolerance: 1)
    }

    // Preview out of the park corner: on its origin, width as it was
    func testAWidthKeptFromBeforeThePassIsIgnored() {
        XCTAssertTrue(ignored(read: CGRect(x: -1912, y: 559, width: 1904, height: 513),
                              target: CGRect(x: -1912, y: 559, width: 948, height: 513),
                              prior: CGSize(width: 1904, height: 513)))
    }

    // a floor reads back at the floor, not where the window stood
    func testAFloorIsNotIgnored() {
        XCTAssertFalse(ignored(read: CGRect(x: 0, y: 0, width: 541, height: 800),
                               target: CGRect(x: 0, y: 0, width: 368, height: 800),
                               prior: CGSize(width: 1904, height: 800)))
    }

    // standing at its known floor, a window sized under it reads unchanged
    func testATargetUnderAKnownFloorIsNotIgnored() {
        XCTAssertFalse(ignored(read: CGRect(x: 0, y: 0, width: 870, height: 800),
                               target: CGRect(x: 0, y: 0, width: 775, height: 800),
                               prior: CGSize(width: 870, height: 800),
                               floor: CGSize(width: 870, height: 0)))
    }

    // off its origin: a move that has not landed, the settle judges it
    func testAWindowOffItsOriginIsNotIgnored() {
        XCTAssertFalse(ignored(read: CGRect(x: 40, y: 0, width: 1904, height: 513),
                               target: CGRect(x: 0, y: 0, width: 948, height: 513),
                               prior: CGSize(width: 1904, height: 513)))
    }

    // on target is not a miss at all
    func testOnTargetIsNotIgnored() {
        XCTAssertFalse(ignored(read: CGRect(x: 0, y: 0, width: 948, height: 513),
                               target: CGRect(x: 0, y: 0, width: 948, height: 513),
                               prior: CGSize(width: 948, height: 513)))
    }
}
