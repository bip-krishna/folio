import XCTest
#if os(iOS)
import UIKit
#endif

@MainActor
final class ScrapbookFlow: XCTestCase {
    private func capture(_ name: String, in app: XCUIApplication) {
        #if os(macOS)
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        #else
        let shot = XCTAttachment(screenshot: app.screenshot())
        #endif
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testIllustratedShelfRetainsAllCovers() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FOLIO_TEST_LIBRARY"] = UUID().uuidString
        app.launchNotebookWindow()
        var notebooks = [("Astronomy", "Night sky"), ("Postcards", "Postcard"),
                         ("Recipes", "Citrus"), ("Field journal", "Fern")]
        #if os(iOS)
        if UIDevice.current.userInterfaceIdiom == .pad {
            notebooks.insert(contentsOf: [("Ideas", "Citrus"), ("Travel plans", "Fern")], at: 0)
        }
        #endif
        for (name, cover) in notebooks {
            let newBook = app.buttons["newNotebook"]
            XCTAssertTrue(newBook.waitForExistence(timeout: 10))
            newBook.activate()
            let choice = app.buttons[cover + " cover"]
            XCTAssertTrue(choice.waitForExistence(timeout: 5))
            choice.activate()
            XCTAssertTrue(choice.isSelected)
            let title = app.textFields["notebookTitle"]
            title.activate()
            title.enter(name)
            app.buttons["Create"].activate()
            let back = app.buttons["Notebooks"]
            XCTAssertTrue(back.waitForExistence(timeout: 8))
            back.activate()
        }
        for (name, _) in notebooks {
            let book = app.descendants(matching: .any)["book-" + name].firstMatch
            XCTAssertTrue(book.waitForExistence(timeout: 5))
        }
        capture("Illustrated shelf", in: app)
    }

    func testPaperTrayCreatesGridNotebookOnBookshelf() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FOLIO_TEST_LIBRARY"] = UUID().uuidString
        app.launchNotebookWindow()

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
        capture("Paper tray", in: app)
        grid.activate()

        let title = app.textFields["notebookTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        capture("Cover and paper chooser", in: app)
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
        capture("Notebook shelf", in: app)
        notebook.activate()
        XCTAssertTrue(surface.waitForExistence(timeout: 8))
        XCTAssertEqual(surface.value as? String, "Grid paper")
    }
}
