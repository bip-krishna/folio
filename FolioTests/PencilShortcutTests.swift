#if os(iOS)
import SwiftUI
import UIKit
import XCTest
@testable import Folio

final class PencilShortcutTests: XCTestCase {
    func testToolRingFollowsHoverAndStaysInsideSplitView() {
        let size = CGSize(width: 340, height: 500)
        let diameter: CGFloat = 272
        XCTAssertEqual(PencilToolWheel.center(for: .center, in: size, diameter: diameter),
                       CGPoint(x: 170, y: 250))
        XCTAssertEqual(PencilToolWheel.center(for: UnitPoint(x: 0.5, y: 0.6), in: size, diameter: diameter),
                       CGPoint(x: 170, y: 300))
        for anchor in [UnitPoint.topLeading, .topTrailing, .bottomLeading, .bottomTrailing] {
            let center = PencilToolWheel.center(for: anchor, in: size, diameter: diameter)
            let ring = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
            XCTAssertTrue(CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4).contains(ring))
        }
    }

    func testEraserRestoresTheToolUsedBeforeIt() {
        XCTAssertEqual(PencilCommand(preference: .switchEraser, tool: .highlight, previous: .hand), .select(.erase))
        XCTAssertEqual(PencilCommand(preference: .switchEraser, tool: .erase, previous: .highlight), .select(.highlight))
        XCTAssertEqual(PencilCommand(preference: .switchEraser, tool: .erase, previous: nil), .select(.pen))
    }

    func testPreviousToolRequiresARealSelection() {
        XCTAssertEqual(PencilCommand(preference: .switchPrevious, tool: .pen, previous: nil), .none)
        XCTAssertEqual(PencilCommand(preference: .switchPrevious, tool: .pen, previous: .text), .select(.text))
    }

    func testAppAndSystemPalettePreferences() {
        XCTAssertEqual(PencilCommand(preference: .showColorPalette, tool: .pen, previous: nil), .palette(.colors))
        XCTAssertEqual(PencilCommand(preference: .showInkAttributes, tool: .pen, previous: nil), .palette(.attributes))
        XCTAssertEqual(PencilCommand(preference: .ignore, tool: .pen, previous: nil), .none)
        if #available(iOS 17.5, *) {
            XCTAssertEqual(PencilCommand(preference: .showContextualPalette, tool: .pen, previous: nil), .palette(.tools))
            XCTAssertEqual(PencilCommand(preference: .runSystemShortcut, tool: .pen, previous: nil), .none)
        }
    }

    func testHoldingSqueezeRestoresTheExactTipAndQuickSqueezePersists() {
        var handler = PencilSwitch()
        let fountain = PencilSelection(.pen, tip: .fountain)
        let erase = PencilSelection(.erase)
        XCTAssertEqual(handler.command(for: .began(5), preference: .switchEraser,
                                       current: fountain, previous: nil), .select(.erase))
        XCTAssertEqual(handler.command(for: .ended(5.8), preference: .switchEraser,
                                       current: erase, previous: fountain), .select(.pen, tip: .fountain))
        XCTAssertEqual(handler.command(for: .began(6), preference: .switchEraser,
                                       current: fountain, previous: nil), .select(.erase))
        XCTAssertEqual(handler.command(for: .ended(6.1), preference: .switchEraser,
                                       current: erase, previous: fountain), .none)
        XCTAssertEqual(handler.command(for: .doubleTap, preference: .switchEraser,
                                       current: erase, previous: fountain), .select(.pen, tip: .fountain))
    }

    func testHoldingPreviousToolCanSwitchTipsAndCancelWithoutClobberingManualChanges() {
        var handler = PencilSwitch()
        let pen = PencilSelection(.pen, tip: .monoline)
        let pencil = PencilSelection(.pen, tip: .pencil)
        XCTAssertEqual(handler.command(for: .began(1), preference: .switchPrevious,
                                       current: pen, previous: pencil), .select(.pen, tip: .pencil))
        XCTAssertEqual(handler.command(for: .cancelled, preference: .ignore,
                                       current: pencil, previous: pen), .select(.pen, tip: .monoline))
        XCTAssertEqual(handler.command(for: .began(2), preference: .switchPrevious,
                                       current: pen, previous: pencil), .select(.pen, tip: .pencil))
        XCTAssertEqual(handler.command(for: .ended(3), preference: .switchPrevious,
                                       current: PencilSelection(.lasso), previous: pencil), .none)
    }

    func testPaletteOpensOnlyOnceForDiscreteOrContinuousSqueeze() {
        guard #available(iOS 17.5, *) else { return }
        var handler = PencilSwitch()
        let pencil = PencilSelection(.pen, tip: .pencil)
        func squeeze(_ event: PencilEvent) -> PencilCommand {
            handler.command(for: event, preference: .showContextualPalette, current: pencil, previous: nil)
        }
        XCTAssertEqual(squeeze(.began(1)), .none)
        XCTAssertEqual(squeeze(.cancelled), .none)
        XCTAssertEqual(squeeze(.began(2)), .none)
        XCTAssertEqual(squeeze(.ended(3)), .palette(.tools))
        XCTAssertEqual(squeeze(.ended(4)), .palette(.tools))
    }
}
#endif
