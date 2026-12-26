// DEMO: simplified. The production version also smoke-tests the companion yard and additional games.
//
//  GameSmokeTests.swift
//  KidsGamesAppUITests
//

import UIKit
import XCTest

final class GameSmokeTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor override func setUp() async throws {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
    }

    @MainActor func testPuzzleMenuTileOpensAndReturns() throws {
        let tile = app.buttons["menu.tile.puzzle"]
        XCTAssertTrue(tile.waitForExistence(timeout: 15), "Puzzle menu tile should appear")
        tile.tap()
        let back = app.buttons["game.back"]
        XCTAssertTrue(back.waitForExistence(timeout: 15), "Game back button should appear")
        back.tap()
        XCTAssertTrue(tile.waitForExistence(timeout: 15), "Back button should return to the menu")
    }
}
