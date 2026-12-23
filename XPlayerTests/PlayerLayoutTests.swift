// SPDX-License-Identifier: MIT
import XCTest
@testable import XPlayer

final class PlayerLayoutTests: XCTestCase {
    func testMiniPlayerResizesWithTheWindow() {
        let outer = CGRect(x: 0, y: 0, width: 390, height: 750)
        let inner = CGRect(x: 0, y: 0, width: 680, height: 750)
        let narrow = CGRect(x: 0, y: 0, width: 180, height: 340)

        let outerFrame = PlayerLayout.miniFrame(in: outer, avoiding: [])
        let innerFrame = PlayerLayout.miniFrame(in: inner, avoiding: [])
        let narrowFrame = PlayerLayout.miniFrame(in: narrow, avoiding: [])
        XCTAssertGreaterThan(innerFrame.width, outerFrame.width)
        XCTAssertGreaterThan(outerFrame.width, narrowFrame.width)
        XCTAssertGreaterThan(narrowFrame.width, 88)
        XCTAssertTrue(narrow.contains(narrowFrame))
        XCTAssertEqual(outerFrame.maxY, outer.maxY - 58)
        XCTAssertEqual(outerFrame.maxX, outer.maxX - 12)
        XCTAssertEqual(PlayerLayout.miniFrame(in: outer, avoiding: [], rightToLeft: true).minX, 12)
    }

    func testBothPlayersStayWithinOneSideOfTheFold() {
        let bounds = CGRect(x: 0, y: 0, width: 680, height: 750)
        let verticalFold = CGRect(x: 332, y: 0, width: 16, height: 750)
        let horizontalFold = CGRect(x: 0, y: 367, width: 680, height: 16)

        for fold in [verticalFold, horizontalFold] {
            let mini = PlayerLayout.miniFrame(in: bounds, avoiding: [fold])
            let full = PlayerLayout.fullFrame(in: bounds, avoiding: [fold])
            XCTAssertTrue(bounds.contains(mini))
            XCTAssertTrue(bounds.contains(full))
            XCTAssertGreaterThan(mini.width, 200)
            XCTAssertTrue(mini.intersection(fold).isEmpty)
            XCTAssertTrue(full.intersection(fold).isEmpty)
        }
    }

    func testMiniPlayerMovesClearOfTheCameraAndFold() {
        let bounds = CGRect(x: 0, y: 0, width: 680, height: 750)
        let fold = CGRect(x: 332, y: 0, width: 16, height: 750)
        let camera = CGRect(x: 600, y: 640, width: 100, height: 50)
        let frame = PlayerLayout.miniFrame(in: bounds, avoiding: [fold, camera])

        XCTAssertTrue(bounds.contains(frame))
        XCTAssertTrue(frame.intersection(fold).isEmpty)
        XCTAssertTrue(frame.intersection(camera).isEmpty)
        XCTAssertGreaterThan(frame.width, 200)
    }
}
