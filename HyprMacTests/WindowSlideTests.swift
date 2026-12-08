import XCTest
@testable import HyprMac

final class WindowSlideTests: XCTestCase {
    // ease-out: starts fast, lands gently, and stays inside 0...1
    func testEaseOutStartsFastAndLandsExactly() {
        XCTAssertEqual(WindowSlide.easeOut(0), 0)
        XCTAssertEqual(WindowSlide.easeOut(1), 1)
        XCTAssertGreaterThan(WindowSlide.easeOut(0.25), 0.25, "ahead of linear early on")
        XCTAssertEqual(WindowSlide.easeOut(2), 1, "a late tick never overshoots")
        XCTAssertEqual(WindowSlide.easeOut(-1), 0)
    }

    func testThePathRunsFromStartToEnd() {
        let from = CGPoint(x: 0, y: 100), to = CGPoint(x: 400, y: 300)
        XCTAssertEqual(WindowSlide.point(from: from, to: to, progress: 0), from)
        XCTAssertEqual(WindowSlide.point(from: from, to: to, progress: 1), to)
        XCTAssertEqual(WindowSlide.point(from: from, to: to, progress: 0.5), CGPoint(x: 200, y: 200))
    }

    // a window that barely moves is not animated
    func testOnlyRealMovesSlide() {
        let element = AXUIElementCreateSystemWide()
        let slides = [WindowSlide.Slide(element: element, from: .zero, to: CGPoint(x: 10, y: 5)),
                      WindowSlide.Slide(element: element, from: .zero, to: CGPoint(x: 948, y: 0))]
        XCTAssertEqual(WindowSlide.worthSliding(slides).map(\.to), [CGPoint(x: 948, y: 0)])
    }
}
