import XCTest
@testable import HyprMac

final class SiblingSwapTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 1000)

    private func frames(_ tree: BSPTree) -> [CGWindowID: CGRect] {
        Dictionary(uniqueKeysWithValues: tree.layout(in: screen, gap: 0, padding: 0).map { ($0.0.windowID, $0.1) })
    }

    // Teams over Rex, the split moved down so Rex gets its minimum height:
    // a swap puts each at its own size in the other's place, instead of
    // handing Rex Teams' shorter slot
    func testSiblingsTradePlacesAtTheirOwnSizes() throws {
        let tree = BSPTree()
        for id: CGWindowID in [1, 2] { tree.insert(makeWindow(id: id)) }
        let parent = try XCTUnwrap(tree.root.find(tree.allWindows[0])?.parent)
        parent.splitRatio = 0.3
        let before = frames(tree)

        tree.swap(tree.allWindows[0], tree.allWindows[1])
        let after = frames(tree)

        XCTAssertEqual(after[1]?.size, before[1]?.size, "window 1 keeps its size")
        XCTAssertEqual(after[2]?.size, before[2]?.size, "window 2 keeps its size")
        XCTAssertNotEqual(after[1]?.origin, before[1]?.origin, "and they changed places")
        XCTAssertEqual(parent.splitRatio, 0.7, accuracy: 0.0001)
    }

    // windows in different splits keep every ratio as it was
    func testNonSiblingsKeepTheRatios() throws {
        let tree = BSPTree()
        for id: CGWindowID in [1, 2, 3] { tree.insert(makeWindow(id: id)) }
        let ratios = { [tree] in
            tree.allWindows.compactMap { tree.root.find($0)?.parent?.splitRatio }
        }
        let first = try XCTUnwrap(tree.root.find(tree.allWindows[0])?.parent)
        first.splitRatio = 0.3
        let window1 = try XCTUnwrap(tree.allWindows.first { $0.windowID == 1 })
        let window3 = try XCTUnwrap(tree.allWindows.first { $0.windowID == 3 })
        guard tree.root.find(window1)?.parent !== tree.root.find(window3)?.parent else {
            throw XCTSkip("1 and 3 share a split in this tree shape")
        }
        let before = ratios()
        tree.swap(window1, window3)
        XCTAssertEqual(Set(ratios()), Set(before))
    }
}
