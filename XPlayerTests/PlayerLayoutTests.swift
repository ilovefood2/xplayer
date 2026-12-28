// SPDX-License-Identifier: MIT
import SwiftUI
import XCTest
@testable import XPlayer

final class PlayerLayoutTests: XCTestCase {
    func testMiniPlayerFollowsDragAndSnapsToAllFourCorners() {
        let bounds = CGRect(x: 0, y: 0, width: 951, height: 669)
        let layout = PlayerLayout(bounds: bounds)
        let start = layout.miniFrame(at: .bottomTrailing)
        let moved = layout.draggedFrame(from: start, by: CGSize(width: -41, height: -24))
        XCTAssertEqual(moved, start.offsetBy(dx: -41, dy: -24))
        XCTAssertEqual(layout.draggedFrame(from: start, by: nil), start)

        for corner: UnitPoint in [.topLeading, .topTrailing, .bottomLeading, .bottomTrailing] {
            let offset = CGSize(width: corner.x == 0 ? -1200 : 1200, height: corner.y == 0 ? -900 : 900)
            let snapped = PlayerLayout.nearestCorner(from: start, by: offset, in: bounds)
            XCTAssertEqual(snapped, corner)
            let frame = layout.miniFrame(at: snapped)
            XCTAssertEqual(layout.draggedFrame(from: start, by: offset), frame)
            XCTAssertEqual(frame.size, start.size)
            XCTAssertEqual(corner.x == 0 ? frame.minX : bounds.maxX - frame.maxX, 12)
            XCTAssertEqual(corner.y == 0 ? frame.minY : bounds.maxY - frame.maxY, 58)
        }
    }

    func testMiniPlayerResizesWithTheWindow() {
        let outer = CGRect(x: 0, y: 0, width: 390, height: 750)
        let inner = CGRect(x: 0, y: 0, width: 680, height: 750)
        let narrow = CGRect(x: 0, y: 0, width: 180, height: 340)

        let outerFrame = PlayerLayout(bounds: outer).miniFrame(at: .bottomTrailing)
        let innerFrame = PlayerLayout(bounds: inner).miniFrame(at: .bottomTrailing)
        let narrowFrame = PlayerLayout(bounds: narrow).miniFrame(at: .bottomTrailing)
        XCTAssertGreaterThan(innerFrame.width, outerFrame.width)
        XCTAssertGreaterThan(outerFrame.width, narrowFrame.width)
        XCTAssertGreaterThan(narrowFrame.width, 88)
        XCTAssertTrue(narrow.contains(narrowFrame))
        XCTAssertEqual(outerFrame.maxY, outer.maxY - 58)
        XCTAssertEqual(outerFrame.maxX, outer.maxX - 12)
        XCTAssertEqual(PlayerLayout(bounds: outer).miniFrame(at: .bottomLeading).minX, 12)
    }

    func testBothPlayersStayWithinOneSideOfTheFold() {
        let bounds = CGRect(x: 0, y: 0, width: 680, height: 750)
        let verticalFold = CGRect(x: 332, y: 0, width: 16, height: 750)
        let horizontalFold = CGRect(x: 0, y: 367, width: 680, height: 16)

        for fold in [verticalFold, horizontalFold] {
            let layout = PlayerLayout(bounds: bounds, folds: [fold])
            let mini = layout.miniFrame(at: .bottomTrailing)
            let full = layout.fullFrame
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
        let layout = PlayerLayout(bounds: bounds, folds: [fold], occlusions: [camera])
        let start = layout.miniFrame(at: .bottomTrailing)
        for offset in stride(from: 0, through: -600, by: -20) {
            let frame = layout.draggedFrame(from: start, by: CGSize(width: offset, height: offset / 2))
            XCTAssertTrue(bounds.contains(frame))
            XCTAssertTrue(frame.intersection(fold).isEmpty)
            XCTAssertTrue(frame.intersection(camera).isEmpty)
            XCTAssertGreaterThan(frame.width, 200)
        }
    }
}
