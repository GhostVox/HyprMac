import XCTest
@testable import HyprMac

final class IgnoredWriteFloorTests: XCTestCase {
    private let stix = CGSize(width: 87, height: 33)

    // Stix kept 1674 wide when asked for 833; it declares 87: no floor
    func testAKeptSizeFarAboveTheDeclaredFloorIsNoFloor() {
        XCTAssertTrue(TilingEngine.ignoredWriteIsNoFloor(
            before: CGSize(width: 1674, height: 908), actual: CGSize(width: 1674, height: 908),
            widthConflict: true, heightConflict: false, declared: stix))
    }

    // a window that moved toward the target and stopped is at a real floor
    func testASizeThatChangedStillCounts() {
        XCTAssertFalse(TilingEngine.ignoredWriteIsNoFloor(
            before: CGSize(width: 1674, height: 908), actual: CGSize(width: 1100, height: 908),
            widthConflict: true, heightConflict: false, declared: stix))
    }

    // kept at about its declared floor: that is the floor, as before
    func testAKeptSizeAtTheDeclaredFloorStillCounts() {
        XCTAssertFalse(TilingEngine.ignoredWriteIsNoFloor(
            before: CGSize(width: 480, height: 526), actual: CGSize(width: 480, height: 526),
            widthConflict: false, heightConflict: true, declared: CGSize(width: 480, height: 526)))
    }

    // nothing declared: no evidence against the readback
    func testNoDeclaredFloorKeepsTheOldRule() {
        XCTAssertFalse(TilingEngine.ignoredWriteIsNoFloor(
            before: CGSize(width: 1674, height: 908), actual: CGSize(width: 1674, height: 908),
            widthConflict: true, heightConflict: false, declared: nil))
    }
}
