import XCTest
@testable import HyprMac

final class DragDeclaredFloorTests: XCTestCase {
    // Rex declares 480x526 and has nothing recorded: a drop must plan it at
    // 526 tall at least, or the split gives it 513 and the drop is refused
    func testADeclaredFloorRaisesANothingRecorded() {
        XCTAssertEqual(TilingEngine.withDeclaredFloor(.zero, declared: CGSize(width: 480, height: 526)),
                       CGSize(width: 480, height: 526))
    }

    // the larger of the two wins on each axis
    func testTheLargerFloorWinsPerAxis() {
        XCTAssertEqual(TilingEngine.withDeclaredFloor(CGSize(width: 600, height: 300),
                                                      declared: CGSize(width: 480, height: 526)),
                       CGSize(width: 600, height: 526))
    }

    // no declaration, or the 1 pt a window with no floor reports, keeps the record
    func testAnAxisDeclaringNothingKeepsTheRecord() {
        let recorded = CGSize(width: 500, height: 340)
        XCTAssertEqual(TilingEngine.withDeclaredFloor(recorded, declared: nil), recorded)
        XCTAssertEqual(TilingEngine.withDeclaredFloor(recorded, declared: CGSize(width: 1, height: 0)), recorded)
    }
}
