import XCTest

@MainActor
final class PeelDemoUITests: XCTestCase {
    func testChangingMotionSettingPreservesPartialPeel() {
        let app = XCUIApplication()
        app.launch()
        let button = app.buttons["save"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        let grip = button.coordinate(withNormalizedOffset: CGVector(dx: 1.055, dy: 0.5))
        grip.press(forDuration: 0.08, thenDragTo: grip.withOffset(CGVector(dx: -55, dy: -12)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
        expect(button, value: "Film partly peeled")
        for expectedSelection in [true, false] {
            app.buttons["samples"].tap()
            let motion = app.buttons["Tilt to swing"]
            XCTAssertEqual(motion.isSelected, expectedSelection)
            motion.tap()
            expect(button, value: "Film partly peeled")
        }
        button.tap()
        expect(button, label: "Saved")
    }

    func testSameSizeShapeChangeRefitsButButtonPressKeepsPartialPeel() {
        let app = XCUIApplication()
        app.launch()
        let button = app.buttons["save"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        let size = button.frame.size
        let grip = button.coordinate(withNormalizedOffset: CGVector(dx: 1.055, dy: 0.5))
        grip.press(forDuration: 0.08, thenDragTo: grip.withOffset(CGVector(dx: -55, dy: -12)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
        expect(button, value: "Film partly peeled")
        button.tap()
        expect(button, label: "Saved")
        expect(button, value: "Film partly peeled")
        app.buttons["samples"].tap()
        app.buttons["Rounded rectangle"].tap()
        expect(button, value: "Film attached")
        XCTAssertEqual(button.frame.size, size)
    }

    func testFallOffscreenReleasesSheetUntilShapeChangesOrReset() {
        let app = XCUIApplication()
        app.launch()
        let menu = app.buttons["samples"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        app.buttons["Fall offscreen"].tap()
        let button = app.buttons["save"]
        let grip = button.coordinate(withNormalizedOffset: CGVector(dx: 1.055, dy: 0.5))
        grip.press(forDuration: 0.08, thenDragTo: grip.withOffset(CGVector(dx: -210, dy: -265)),
                   withVelocity: .slow, thenHoldForDuration: 0.3)
        expect(button, value: "Film offscreen")
        button.tap()
        expect(button, label: "Saved")
        expect(button, value: "Film offscreen")
        menu.tap()
        app.buttons["Rounded rectangle"].tap()
        expect(button, value: "Film attached")
    }

    func testIndependentFilmsOnAButtonAndCustomTicket() {
        let app = XCUIApplication()
        app.launch()
        let menu = app.buttons["samples"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        app.buttons["Two views"].tap()
        let ticket = app.descendants(matching: .any)["ticket"]
        let button = app.buttons["save"]
        XCTAssertTrue(ticket.waitForExistence(timeout: 4))

        let tab = ticket.coordinate(withNormalizedOffset: CGVector(dx: -0.06, dy: 0.5))
        tab.press(forDuration: 0.08, thenDragTo: tab.withOffset(CGVector(dx: 216, dy: -270)),
                  withVelocity: .slow, thenHoldForDuration: 0.3)
        expect(ticket, value: "Film removed")
        expect(button, value: "Film attached")
        button.tap()
        expect(button, label: "Saved")
        let grip = button.coordinate(withNormalizedOffset: CGVector(dx: 1.055, dy: 0.5))
        grip.press(forDuration: 0.08, thenDragTo: grip.withOffset(CGVector(dx: -56, dy: 10)),
                   withVelocity: .slow, thenHoldForDuration: 0.2)
        expect(button, value: "Film partly peeled")
        expect(ticket, value: "Film removed")
        app.buttons["reset"].tap()
        expect(ticket, value: "Film attached")
        expect(button, value: "Film attached")
    }

    func testCircleCanBePeeledAndTapped() {
        let app = XCUIApplication()
        app.launch()
        let menu = app.buttons["samples"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        app.buttons["Circle"].tap()
        let button = app.buttons["save"]
        expect(button, value: "Film attached")
        let grip = button.coordinate(withNormalizedOffset: CGVector(dx: 1.14, dy: 0.5))
        grip.press(forDuration: 0.12, thenDragTo: grip.withOffset(CGVector(dx: -136, dy: -142)),
                   withVelocity: .slow, thenHoldForDuration: 0.25)
        expect(button, value: "Film removed")
        button.tap()
        expect(button, label: "Saved")
    }

    func testButtonAndFilmUseDifferentTouches() {
        let app = XCUIApplication()
        app.launch()
        let button = app.buttons["save"]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        expect(button, label: "Saved")
        expect(button, label: "Save")
        expect(button, value: "Film attached")

        let grip = button.coordinate(withNormalizedOffset: CGVector(dx: 1.055, dy: 0.5))
        let short = grip.withOffset(CGVector(dx: -55, dy: -12))
        grip.press(forDuration: 0.08, thenDragTo: short, withVelocity: .slow, thenHoldForDuration: 0.2)
        expect(button, value: "Film partly peeled")
        XCTAssertEqual(button.label, "Save")
        app.buttons["reset"].tap()
        expect(button, value: "Film attached")

        let end = grip.withOffset(CGVector(dx: -210, dy: -265))
        grip.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        expect(button, value: "Film removed")
        XCTAssertEqual(button.label, "Save")
        button.tap()
        expect(button, label: "Saved")
        app.buttons["reset"].tap()
        expect(button, value: "Film attached")
    }

    private func expect(_ button: XCUIElement, label: String) {
        // Saved lasts only 1.6 seconds. Check it immediately, before XCTest's
        // first scheduled predicate poll can miss the entire confirmation.
        if button.label == label { return }
        let condition = NSPredicate(format: "label == %@", label)
        let match = XCTNSPredicateExpectation(predicate: condition, object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [match], timeout: 4), .completed, button.debugDescription)
    }

    private func expect(_ button: XCUIElement, value: String) {
        let condition = NSPredicate(format: "value == %@", value)
        let match = XCTNSPredicateExpectation(predicate: condition, object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [match], timeout: 4), .completed, button.debugDescription)
    }
}
