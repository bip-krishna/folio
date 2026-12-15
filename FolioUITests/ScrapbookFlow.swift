import XCTest

@MainActor
final class ScrapbookFlow: XCTestCase {
    func testPaperTrayCreatesGridNotebookOnBookshelf() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FOLIO_TEST_LIBRARY"] = UUID().uuidString
        app.launchNotebookWindow()
        func capture(_ name: String) {
            #if os(macOS)
            let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
            #else
            let shot = XCTAttachment(screenshot: app.screenshot())
            #endif
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }

        let paperTray = app.descendants(matching: .any)["shelf-paper"].firstMatch
        XCTAssertTrue(paperTray.waitForExistence(timeout: 12))
        #if os(iOS)
        let cloud = app.descendants(matching: .any)["shelf-cloud"].firstMatch
        XCTAssertTrue(cloud.isHittable)
        XCTAssertLessThanOrEqual(cloud.frame.maxX, app.frame.maxX - 8,
                                 "All four shelf destinations should fit before the first tap.")
        #endif
        paperTray.activate()
        let grid = app.buttons["paper-grid"]
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        capture("Paper tray")
        grid.activate()

        let title = app.textFields["notebookTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        capture("Cover and paper chooser")
        title.activate()
        title.enter("paper trail")
        app.buttons["Create"].activate()
        let surface = app.descendants(matching: .any)["pageCanvas"].firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 8))

        app.terminate()
        app.launchNotebookWindow()
        let linked = app.descendants(matching: .any)["shelf-linked"].firstMatch
        XCTAssertTrue(linked.waitForExistence(timeout: 10))
        linked.activate()
        XCTAssertTrue(app.staticTexts["Link your first PDF"].waitForExistence(timeout: 5))
        let notebook = app.descendants(matching: .any)["book-paper trail"].firstMatch
        XCTAssertFalse(notebook.exists)
        app.descendants(matching: .any)["shelf-library"].firstMatch.activate()
        XCTAssertTrue(notebook.waitForExistence(timeout: 5))
        capture("Notebook shelf")
        notebook.activate()
        XCTAssertTrue(surface.waitForExistence(timeout: 8))
        XCTAssertEqual(surface.value as? String, "Grid paper")
    }
}
