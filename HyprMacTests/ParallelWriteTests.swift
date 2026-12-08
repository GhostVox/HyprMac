import XCTest
@testable import HyprMac

final class ParallelWriteTests: XCTestCase {
    // each app's windows stay together in target order; apps in order of
    // first appearance
    func testWritesGroupByAppInTargetOrder() {
        let owner: [CGWindowID: pid_t] = [1: 10, 2: 20, 3: 10, 4: 30, 5: 20]
        XCTAssertEqual(FrameSizingAttempt.writeGroups([1, 2, 3, 4, 5], pid: { owner[$0]! }),
                       [[1, 3], [2, 5], [4]])
    }

    // one app: one group, which takes the old ordered loop
    func testOneAppIsOneGroup() {
        XCTAssertEqual(FrameSizingAttempt.writeGroups([7, 8, 9], pid: { _ in 42 }), [[7, 8, 9]])
    }

    // what two apps' writes learned is all kept
    func testProgressFromEachAppMerges() {
        var a = FrameSizingAttempt.Progress()
        a.possiblyWritten = [1]; a.writesCompleted = [1]; a.refusedSizes = [1]
        var b = FrameSizingAttempt.Progress()
        b.possiblyWritten = [2]; b.serverJudged = [2]; b.refusedPositions = [2]
        b.timeoutShapedCannotComplete = true
        a.merge(b)
        XCTAssertEqual(a.possiblyWritten, [1, 2])
        XCTAssertEqual(a.writesCompleted, [1])
        XCTAssertEqual(a.serverJudged, [2])
        XCTAssertEqual(a.refusedSizes, [1])
        XCTAssertEqual(a.refusedPositions, [2])
        XCTAssertTrue(a.timeoutShapedCannotComplete)
    }
}
