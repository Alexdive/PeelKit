import XCTest

@MainActor
final class PeelDemoUITests: XCTestCase {
    func testFilmAppearancePreservesPartialPeel() throws {
        let app = XCUIApplication()
        app.launch()
        let save = app.buttons["save"]
        let film = app.buttons["film"]
        expect(save, value: "Film attached")
        let tab = save.coordinate(withNormalizedOffset: CGVector(dx: 1.055, dy: 0.5))
        tab.press(forDuration: 0.08, thenDragTo: tab.withOffset(CGVector(dx: -126, dy: -24)),
                  withVelocity: .slow, thenHoldForDuration: 0.25)
        expect(save, value: "Film partly peeled")

        let pattern = app.switches["Checkerboard"]
        let size = app.sliders["Stamp size"]
        let spacing = app.sliders["Spacing"]
        let done = app.buttons["Done"]
        film.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 4))
        XCTAssertFalse(pattern.isEnabled)
        XCTAssertFalse(size.isEnabled)
        XCTAssertFalse(spacing.isEnabled)
        let tintPicker = app.buttons["customTint"]
        XCTAssertTrue(tintPicker.isHittable)
        let initialTint = tintPicker.value as? String
        app.buttons["Purple"].tap()
        XCTAssertNotEqual(tintPicker.value as? String, initialTint)
        app.buttons["Reef fish"].tap()
        XCTAssertTrue(pattern.isEnabled)
        done.tap()
        expect(film, value: "Holographic stamp")
        expect(save, value: "Film partly peeled")

        film.tap()
        XCTAssertTrue(app.buttons["Purple"].isSelected)
        XCTAssertTrue(app.buttons["Reef fish"].isSelected)
        pattern.tap()
        expect(size, value: "18 pt")
        expect(spacing, value: "48 pt")
        // UIKit can round a drag to a nearby step. Check that each edit is independent.
        size.adjust(toNormalizedSliderPosition: 1)
        let enlarged = try XCTUnwrap(size.value as? String)
        XCTAssertNotEqual(enlarged, "18 pt")
        expect(spacing, value: "48 pt")
        spacing.adjust(toNormalizedSliderPosition: 1)
        let spread = try XCTUnwrap(spacing.value as? String)
        XCTAssertNotEqual(spread, "48 pt")
        expect(size, value: enlarged)
        done.tap()
        expect(film, value: "Checkerboard")
        expect(save, value: "Film partly peeled")

        film.tap()
        expect(size, value: enlarged)
        expect(spacing, value: spread)
        size.adjust(toNormalizedSliderPosition: 0)
        XCTAssertNotEqual(size.value as? String, enlarged)
        expect(spacing, value: spread)
        pattern.tap()
        XCTAssertFalse(size.isEnabled)
        XCTAssertFalse(spacing.isEnabled)
        done.tap()
        expect(film, value: "Holographic stamp")
        expect(save, value: "Film partly peeled")

        film.tap()
        app.buttons["None"].tap()
        XCTAssertFalse(pattern.isEnabled)
        done.tap()
        expect(film, value: "No stamp")
        expect(save, value: "Film partly peeled")
        save.tap()
        expect(save, label: "Saved")
    }

    func testImageRefitsForPaddingButKeepsPartialPeelWhenTiltChanges() {
        let app = XCUIApplication()
        app.launch()
        app.buttons["samples"].tap()
        app.buttons["Transparent image"].tap()

        let fish = app.images["reefFish"]
        let padding = app.sliders["Contour padding"]
        let motion = app.switches["Tilt to swing"]
        expect(fish, value: "Film attached")
        expect(padding, value: "9 pt")

        let tab = fish.coordinate(withNormalizedOffset: CGVector(dx: -0.06, dy: 0.5))
        let tail = fish.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.5))
        tab.press(forDuration: 0.08, thenDragTo: tail,
                  withVelocity: .slow, thenHoldForDuration: 0.25)
        expect(fish, value: "Film partly peeled")
        // The accessible switch frame spans the entire row. Tap the switch itself.
        motion.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        expect(motion, value: "0")
        expect(fish, value: "Film partly peeled")

        padding.adjust(toNormalizedSliderPosition: 0)
        expect(padding, value: "0 pt")
        expect(fish, value: "Film attached")
        padding.adjust(toNormalizedSliderPosition: 1)
        expect(padding, value: "16 pt")
    }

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
