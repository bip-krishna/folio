import XCTest

@MainActor
final class MagicPenFlow: XCTestCase {
    func testPreviewSuggestCancelApplyAndUndoTable() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["FOLIO_TEST_LIBRARY"] = UUID().uuidString
        app.launchNotebookWindow()
        let button = app.buttons["newNotebook"]
        XCTAssertTrue(button.waitForExistence(timeout: 12))
        button.activate()
        let title = app.textFields["notebookTitle"]
        title.activate()
        title.enter("Grid practice")
        app.buttons["Create"].activate()
        let page = app.descendants(matching: .any)["pageCanvas"].firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Magic Pen"].isHittable)
        // SwiftUI exposes a menu button on Mac and a button on iOS.
        XCTAssertTrue(app.descendants(matching: .any)["Page settings"].firstMatch.isHittable)
        app.buttons["Text"].activate()
        for (x, label) in [(0.21, "Planet"), (0.45, "Orbital period")] {
            app.placeText(x: x, y: 0.205)
            let editor = app.textViews["inlineText"]
            XCTAssertTrue(editor.waitForExistence(timeout: 5))
            editor.enter(label)
            app.buttons["finishTyping"].activate()
        }
        app.buttons["Pen"].activate()

        func drag(_ surface: XCUIElement, _ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat) {
            let start = surface.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
            let end = surface.coordinate(withNormalizedOffset: CGVector(dx: u, dy: v))
            #if os(macOS)
            start.click(forDuration: 0.1, thenDragTo: end)
            #else
            start.press(forDuration: 0.1, thenDragTo: end)
            #endif
        }

        drag(page, 0.17, 0.16, 0.78, 0.178)
        drag(page, 0.162, 0.296, 0.78, 0.278)
        drag(page, 0.169, 0.408, 0.78, 0.422)
        drag(page, 0.17, 0.157, 0.18, 0.416)
        drag(page, 0.398, 0.169, 0.413, 0.414)
        drag(page, 0.782, 0.16, 0.761, 0.43)
        XCTAssertEqual(page.label, "Drawing surface, 6 strokes")
        app.buttons["Magic Pen"].activate()
        let selection = app.descendants(matching: .any)["magicCanvas"].firstMatch
        XCTAssertTrue(selection.waitForExistence(timeout: 5))
        let apply = app.buttons["magicApply"]
        drag(selection, 0.09, 0.09, 0.87, 0.49)
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        let result = app.staticTexts["magicResult"]
        #if os(macOS)
        XCTAssertEqual(result.value as? String, "2 × 2 table")
        #else
        XCTAssertEqual(result.label, "2 × 2 table")
        #endif
        // On macOS an application screenshot includes the surrounding desktop.
        func editorScreenshot() -> XCUIScreenshot {
            #if os(macOS)
            app.windows.firstMatch.screenshot()
            #else
            app.screenshot()
            #endif
        }
        let capture = XCTAttachment(screenshot: editorScreenshot())
        capture.name = "Magic Pen table preview"
        capture.lifetime = .keepAlways
        add(capture)
        app.buttons["magicCompare"].activate()
        let original = XCTAttachment(screenshot: editorScreenshot())
        original.name = "Magic Pen original"
        original.lifetime = .keepAlways
        add(original)
        app.buttons["magicSuggest"].activate()
        let advice = app.descendants(matching: .any)["magicAdvice"].firstMatch
        XCTAssertTrue(advice.waitForExistence(timeout: 25))
        app.buttons["magicCancel"].activate()
        XCTAssertFalse(apply.exists)
        drag(selection, 0.09, 0.09, 0.87, 0.49)
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        apply.activate()
        XCTAssertTrue(app.buttons["Pen"].isSelected)
        XCTAssertEqual(page.label, "Drawing surface, 6 strokes")
        app.buttons["Undo"].activate()
        XCTAssertEqual(page.label, "Drawing surface, 6 strokes")
        app.buttons["Undo"].activate()
        XCTAssertEqual(page.label, "Drawing surface, 5 strokes")
        app.buttons["Redo"].activate()
        app.buttons["Redo"].activate()
        XCTAssertEqual(page.label, "Drawing surface, 6 strokes")
    }
}
