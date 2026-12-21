import FilmPhysics
import Metal
import simd
@testable import PeelKit
import SwiftUI
import XCTest

@MainActor
final class BubbleMergeTests: XCTestCase {
    private let center = CGPoint(x: 212, y: 400)

    private func makeFilm(_ tab: FilmShape.Tab = .right) throws -> Film {
        let bounds = CGRect(x: 0, y: 0, width: 308, height: 376)
        let path = RoundedRectangle(cornerRadius: 32).path(in: bounds)
        return Film(shape: try XCTUnwrap(FilmShape(path: path.cgPath, tab: tab)),
                    center: center, room: CGSize(width: 428, height: 926))
    }

    private func position(_ pocket: SIMD4<Float>, film: Film) -> CGPoint {
        let box = film.backing
        return CGPoint(x: CGFloat(box.x + pocket.x * box.z), y: CGFloat(box.y + pocket.y * box.w))
    }

    private func area(_ pockets: [SIMD4<Float>]) -> Float {
        pockets.reduce(0) { $0 + .pi * $1.z * $1.z }
    }

    func testOneSwipeCollectsTwoPocketsAndPreservesAreaAndTouchOnEitherTab() throws {
        for tab in [FilmShape.Tab.left, .right] {
            let film = try makeFilm(tab)
            var bubbles = FilmBubbles()
            bubbles.update(enabled: true, film: film)
            let initial = bubbles.pockets
            let start = position(initial[0], film: film)
            let small = position(initial[2], film: film)
            XCTAssertTrue(bubbles.grab(start, film: film))
            // Both endpoints miss the small pocket. It lies along the segment.
            let beyond = CGPoint(x: small.x + (small.x - start.x) * 0.5, y: small.y + (small.y - start.y) * 0.5)
            bubbles.move(beyond, film: film)
            XCTAssertEqual(bubbles.pockets.filter { $0.z > 0 }.count, 2)
            XCTAssertEqual(bubbles.hit(beyond, film: film), 0)
            XCTAssertEqual(area(bubbles.pockets), area(initial), accuracy: 0.01)
            XCTAssertTrue(bubbles.advance(by: 0.06, reduceMotion: false))
            XCTAssertEqual(bubbles.renderedPockets.filter { $0.z > 0 }.count, 3)
            XCTAssertEqual(area(bubbles.renderedPockets), area(initial), accuracy: 0.01)

            // A second collision before the first merge settles keeps a single grip.
            bubbles.move(position(initial[1], film: film), film: film)
            bubbles.move(center, film: film)
            XCTAssertTrue(bubbles.isDragging)
            XCTAssertEqual(bubbles.pockets.filter { $0.z > 0 }.count, 1)
            XCTAssertEqual(area(bubbles.pockets), area(initial), accuracy: 0.01)
            bubbles.release()
            for _ in 0..<25 {
                _ = bubbles.advance(by: 1.0 / 60, reduceMotion: false)
                XCTAssertEqual(area(bubbles.renderedPockets), area(initial), accuracy: 0.01)
            }
            XCTAssertFalse(bubbles.advance(by: 1.0 / 60, reduceMotion: false))
            XCTAssertEqual(bubbles.renderedPockets, bubbles.pockets)
            XCTAssertNotEqual(bubbles.transform(0), bubbles.transform(0, atRest: true))
            XCTAssertTrue(bubbles.grab(center, film: film))
            bubbles.move(CGPoint(x: center.x, y: 180), film: film)
            bubbles.release()
            XCTAssertFalse(bubbles.hasAir)
            XCTAssertNil(bubbles.hit(center, film: film))
            XCTAssertTrue(bubbles.advance(by: 0.03, reduceMotion: false))
            XCTAssertFalse(bubbles.advance(by: 0.4, reduceMotion: false))
            XCTAssertEqual(area(bubbles.renderedPockets), 0)
            XCTAssertEqual(film.phase, .attached)
        }
    }

    func testDragFromWideRimMergesAndVentsInOneMotionWithoutLeavingAGhost() throws {
        let film = try makeFilm()
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        let large = position(bubbles.pockets[0], film: film)
        let small = position(bubbles.pockets[2], film: film)
        let rim = CGPoint(x: large.x - 29, y: large.y + 11)
        XCTAssertTrue(bubbles.grab(rim, film: film))
        // Pass through the small pocket and leave the sheet in one event.
        let end = CGPoint(x: rim.x + 3 * (small.x - large.x), y: rim.y + 3 * (small.y - large.y))
        bubbles.move(end, film: film)
        bubbles.release()
        XCTAssertEqual(bubbles.pockets.filter { $0.z > 0 }.count, 1)
        XCTAssertNil(bubbles.hit(small, film: film))
        for _ in 0..<20 { _ = bubbles.advance(by: 1.0 / 60, reduceMotion: false) }
        XCTAssertEqual(bubbles.renderedPockets, bubbles.pockets)
        XCTAssertGreaterThan(bubbles.pockets[1].z, 0)
    }

    func testReduceMotionKeepsTheMergeAndSkipsTheAnimation() throws {
        let film = try makeFilm()
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        let original = bubbles.pockets
        let large = position(original[0], film: film)
        XCTAssertTrue(bubbles.grab(position(original[2], film: film), film: film))
        bubbles.move(large, film: film)
        XCTAssertFalse(bubbles.advance(by: 0.01, reduceMotion: true))
        XCTAssertEqual(bubbles.renderedPockets, bubbles.pockets)
        XCTAssertEqual(bubbles.transform(2), bubbles.transform(2, atRest: true))
        XCTAssertEqual(bubbles.hit(large, film: film), 2)
        XCTAssertGreaterThan(bubbles.pockets[2].z, original[0].z)
        bubbles.update(enabled: true, film: film)
        XCTAssertEqual(bubbles.pockets.filter { $0.z > 0 }.count, 2)
        bubbles.update(enabled: false, film: film)
        XCTAssertFalse(bubbles.isDragging)
        XCTAssertFalse(bubbles.hasAir)
        bubbles.update(enabled: true, film: film)
        XCTAssertEqual(bubbles.renderedPockets, original)
    }

    func testApproachPushesAndDentsBeforeContactAndKeepsTheImprint() throws {
        for tab in [FilmShape.Tab.left, .right] {
            let film = try makeFilm(tab)
            var bubbles = FilmBubbles()
            bubbles.update(enabled: true, film: film)
            let initial = bubbles.pockets
            let large = position(initial[0], film: film)
            let side = CGFloat(film.backing.z)
            let start = CGPoint(x: large.x + side * 90, y: large.y)
            let near = CGPoint(x: large.x + side * 36, y: large.y)
            XCTAssertNil(bubbles.hit(near, film: film))
            bubbles.sweep(from: start, to: near, contactRadius: 17, film: film)
            XCTAssertTrue(bubbles.advance(by: 1.0 / 60, reduceMotion: false))
            let moved = bubbles.pockets
            XCTAssertLessThan(moved[0].x, initial[0].x - 2)
            XCTAssertEqual(moved[0].y, initial[0].y, accuracy: 0.01)
            XCTAssertEqual(moved[1...], initial[1...])
            XCTAssertFalse(bubbles.isDragging)

            // Held pressure stays visible but stops requesting redraws.
            for _ in 0..<20 { _ = bubbles.advance(by: 1.0 / 60, reduceMotion: false) }
            XCTAssertFalse(bubbles.advance(by: 1.0 / 60, reduceMotion: false))
            XCTAssertLessThan(bubbles.pressure(0).x, -0.25)
            XCTAssertEqual(simd_determinant(bubbles.transform(0)), 1, accuracy: 0.001)
            XCTAssertEqual(bubbles.pockets, moved)
            let impression = bubbles.transform(0)
            let dent = bubbles.pressure(0)
            bubbles.sweep(from: near, to: start, contactRadius: 17, film: film)
            bubbles.endSweep()
            XCTAssertFalse(bubbles.advance(by: 1, reduceMotion: false))
            XCTAssertEqual(bubbles.pressure(0), dent)
            XCTAssertEqual(bubbles.transform(0), impression)
            XCTAssertEqual(bubbles.pockets, moved)
            XCTAssertEqual(film.phase, .attached)
        }
    }

    func testGlancingSwipeDeflectsAirAndReduceMotionKeepsTheDisplacement() throws {
        let film = try makeFilm()
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        let initial = bubbles.pockets
        let large = position(initial[0], film: film)
        let start = CGPoint(x: large.x + 90, y: large.y + 30)
        let end = CGPoint(x: large.x - 38, y: start.y)
        bubbles.sweep(from: start, to: end, contactRadius: 17, film: film)
        XCTAssertLessThan(bubbles.pockets[0].y, initial[0].y - 4)
        XCTAssertGreaterThan(bubbles.pockets[0].x, initial[0].x - 38)
        XCTAssertEqual(area(bubbles.pockets), area(initial), accuracy: 0.01)
        XCTAssertFalse(bubbles.advance(by: 1.0 / 60, reduceMotion: true))
        XCTAssertEqual(bubbles.pressure(0), .zero)
        XCTAssertEqual(film.phase, .attached)
    }

    func testPressureVentsAtFirstRimContactAndAirDrainsTowardTheEdge() throws {
        let film = try makeFilm()
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        let large = position(bubbles.pockets[0], film: film)
        let start = CGPoint(x: large.x + 75, y: large.y)
        // The fingertip stays well inside the film as the leading rim reaches the left edge.
        let end = CGPoint(x: center.x - CGFloat(film.shape.halfSize.x) + 52, y: large.y)
        bubbles.sweep(from: start, to: end, contactRadius: 17, film: film)
        XCTAssertEqual(bubbles.pockets[0].z, 0)
        let before = bubbles.renderedPockets[0]
        XCTAssertTrue(bubbles.advance(by: 0.06, reduceMotion: false))
        let draining = bubbles.renderedPockets[0]
        XCTAssertLessThan(draining.x, before.x)
        XCTAssertLessThan(draining.z, before.z)
        _ = bubbles.advance(by: 0.08, reduceMotion: false)
        XCTAssertEqual(bubbles.renderedPockets[0].z, 0)
        XCTAssertEqual(bubbles.pockets.filter { $0.z > 0 }.count, 2)
    }

    func testFastSweepCanMergeAndVentWithoutTakingOverADirectGrab() throws {
        let film = try makeFilm()
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        let initial = bubbles.pockets
        let large = position(initial[0], film: film)
        let small = position(initial[2], film: film)
        let dx = small.x - large.x, dy = small.y - large.y
        let start = CGPoint(x: large.x - dx * 0.56, y: large.y - dy * 0.56)
        XCTAssertTrue(bubbles.grab(large, film: film))
        bubbles.sweep(from: start, to: small, contactRadius: 17, film: film)
        XCTAssertEqual(initial, bubbles.pockets)
        bubbles.release()
        bubbles.sweep(from: start, to: small, contactRadius: 17, film: film)
        XCTAssertEqual(bubbles.pockets.filter { $0.z > 0 }.count, 2)
        XCTAssertEqual(area(bubbles.pockets), area(initial), accuracy: 0.01)
        bubbles.sweep(from: small, to: CGPoint(x: small.x + 2 * dx, y: small.y + 2 * dy),
                      contactRadius: 17, film: film)
        bubbles.endSweep()
        XCTAssertEqual(bubbles.pockets.filter { $0.z > 0 }.count, 1)
        XCTAssertEqual(bubbles.pockets[1], initial[1])
        bubbles.update(enabled: false, film: film)
        XCTAssertFalse(bubbles.canSweep(at: start, film: film))
        XCTAssertFalse(bubbles.advance(by: 1.0 / 60, reduceMotion: false))
    }

    func testCenteredSplitWorksOnBothTabsAndKeepsAreaThroughPinchAndRejoin() throws {
        for side in [FilmShape.Tab.left, .right] {
            let film = try makeFilm(side)
            var bubbles = FilmBubbles()
            bubbles.update(enabled: true, film: film)
            let initial = bubbles.pockets
            let origin = position(initial[0], film: film)
            let a = CGPoint(x: origin.x - 58, y: origin.y)
            let b = CGPoint(x: origin.x + 58, y: origin.y)
            // One input sample spans both rims.
            bubbles.sweep(from: a, to: b, contactRadius: 17, film: film, speed: 500)
            bubbles.endSweep()
            let parts = bubbles.pockets
            guard parts.count == 4 else { return XCTFail("Expected two children and two untouched pockets") }
            XCTAssertEqual(parts[0].z, parts[3].z, accuracy: 0.01)
            XCTAssertEqual(parts[0].x, parts[3].x, accuracy: 0.01)
            XCTAssertGreaterThan(abs(parts[0].y - parts[3].y), parts[0].z + parts[3].z)
            XCTAssertEqual(parts[1...2], initial[1...2])
            for _ in 0..<25 {
                _ = bubbles.advance(by: 1.0 / 60, reduceMotion: false)
                XCTAssertEqual(area(bubbles.renderedPockets), area(initial), accuracy: 0.02)
            }
            XCTAssertEqual(bubbles.renderedPockets, parts)
            XCTAssertFalse(bubbles.advance(by: 1, reduceMotion: false))
            XCTAssertTrue(bubbles.grab(position(parts[3], film: film), film: film))
            bubbles.move(position(parts[0], film: film), film: film)
            bubbles.release()
            XCTAssertEqual(bubbles.pockets.filter { $0.z > 0 }.count, 3)
            XCTAssertEqual(area(bubbles.pockets), area(initial), accuracy: 0.02)
            XCTAssertEqual(film.phase, .attached)
        }
    }

    func testOffsetSwipeDividesUnequallyAndDoesNotRecutUntilLift() throws {
        let film = try makeFilm()
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        let initial = bubbles.pockets
        let origin = position(initial[0], film: film)
        let a = CGPoint(x: origin.x - 59, y: origin.y + 7)
        let b = CGPoint(x: origin.x + 68, y: a.y)
        for step in 0..<24 {
            let from = CGPoint(x: a.x + (b.x - a.x) * CGFloat(step) / 24, y: a.y)
            let to = CGPoint(x: a.x + (b.x - a.x) * CGFloat(step + 1) / 24, y: a.y)
            bubbles.sweep(from: from, to: to, contactRadius: 16, film: film, speed: 380)
            _ = bubbles.advance(by: 1.0 / 60, reduceMotion: false)
        }
        guard bubbles.pockets.count == 4 else { return XCTFail("Expected one cut") }
        XCTAssertLessThan(bubbles.pockets[0].z, bubbles.pockets[3].z)
        let child = position(bubbles.pockets[0], film: film)
        let c = CGPoint(x: child.x - 54, y: child.y)
        let d = CGPoint(x: child.x + 54, y: child.y)
        bubbles.sweep(from: c, to: d, contactRadius: 16, film: film, speed: 500)
        XCTAssertEqual(bubbles.pockets.count, 4)
        bubbles.endSweep()
        bubbles.sweep(from: c, to: d, contactRadius: 16, film: film, speed: 500)
        bubbles.endSweep()
        XCTAssertEqual(bubbles.pockets.count, 5)
        XCTAssertEqual(area(bubbles.pockets), area(initial), accuracy: 0.02)
        XCTAssertFalse(bubbles.advance(by: 1.0 / 60, reduceMotion: true))
        XCTAssertEqual(bubbles.renderedPockets, bubbles.pockets)
    }

    func testCenterTapMovesWholePocketTowardRoomAndPinsItsOutline() throws {
        let film = try makeFilm()
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        let initial = bubbles.pockets
        XCTAssertTrue(bubbles.grab(position(initial[0], film: film), film: film))
        XCTAssertTrue(bubbles.tap(film: film))
        bubbles.release()
        XCTAssertTrue(bubbles.advance(by: 0.05, reduceMotion: false))
        XCTAssertGreaterThan(bubbles.renderedPockets[0].x, initial[0].x)
        XCTAssertLessThan(bubbles.renderedPockets[0].x, bubbles.pockets[0].x)
        _ = bubbles.advance(by: 0.5, reduceMotion: false)
        XCTAssertGreaterThan(bubbles.pockets[0].x, initial[0].x + initial[0].z)
        XCTAssertEqual(bubbles.pockets[0].z, initial[0].z)
        XCTAssertEqual(bubbles.pockets[1...], initial[1...])
        let marked = bubbles.transform(0)
        XCTAssertNotEqual(marked, bubbles.transform(0, atRest: true))
        XCTAssertFalse(bubbles.advance(by: 5, reduceMotion: false))
        XCTAssertEqual(bubbles.transform(0), marked)
        XCTAssertEqual(bubbles.renderedPockets, bubbles.pockets)
        XCTAssertEqual(film.phase, .attached)
    }

    func testTapNearEdgeUsesOpenSideAndDragKeepsItsShapeAfterRelease() throws {
        let film = try makeFilm()
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        let initial = bubbles.pockets
        let start = position(initial[0], film: film)
        let nearEdge = CGPoint(x: center.x - CGFloat(film.shape.halfSize.x) + 32, y: start.y)
        XCTAssertTrue(bubbles.grab(start, film: film))
        bubbles.move(nearEdge, film: film)
        let imprint = bubbles.transform(0)
        XCTAssertFalse(bubbles.tap(film: film))
        bubbles.release()
        _ = bubbles.advance(by: 2, reduceMotion: false)
        XCTAssertEqual(bubbles.transform(0), imprint)
        XCTAssertNotEqual(imprint, bubbles.transform(0, atRest: true))
        XCTAssertTrue(bubbles.grab(nearEdge, film: film))
        let x = bubbles.pockets[0].x
        XCTAssertTrue(bubbles.tap(film: film))
        bubbles.release()
        XCTAssertGreaterThan(bubbles.pockets[0].x, x)
        XCTAssertEqual(bubbles.pockets[0].z, initial[0].z)
        XCTAssertEqual(bubbles.pockets.count, 3)
    }

    func testFastGlanceAndSlowCenterPushDoNotCutAir() throws {
        let film = try makeFilm()
        for (y, speed): (CGFloat, CGFloat) in [(22, 560), (0, 110)] {
            var bubbles = FilmBubbles()
            bubbles.update(enabled: true, film: film)
            let initial = bubbles.pockets
            let center = position(initial[0], film: film)
            let start = CGPoint(x: center.x - 56, y: center.y + y)
            let end = CGPoint(x: center.x + 40, y: start.y)
            bubbles.sweep(from: start, to: end, contactRadius: 17, film: film, speed: speed)
            bubbles.endSweep()
            XCTAssertEqual(bubbles.pockets.count, 3)
            XCTAssertNotEqual(initial[0], bubbles.pockets[0])
            XCTAssertEqual(initial[0].z, bubbles.pockets[0].z)
        }
    }

    func testRimSwipeCanSplitAndResetClearsEveryExtraPocket() throws {
        let film = try makeFilm()
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        let initial = bubbles.pockets
        let center = position(initial[0], film: film)
        XCTAssertTrue(bubbles.grab(CGPoint(x: center.x, y: center.y - 18), film: film))
        bubbles.move(CGPoint(x: center.x, y: center.y + 46), film: film, speed: 490)
        bubbles.release()
        XCTAssertEqual(bubbles.pockets.count, 4)
        XCTAssertEqual(area(bubbles.pockets), area(initial), accuracy: 0.01)
        bubbles.update(enabled: false, film: film)
        bubbles.update(enabled: true, film: film)
        XCTAssertEqual(bubbles.renderedPockets, initial)
        XCTAssertFalse(bubbles.advance(by: 1.0 / 60, reduceMotion: false))
    }

    func testOnlyVisiblePocketsRequestTiltAndDetachedFilmStaysClear() throws {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 428, height: 926))
        let surface = FilmSurface.shared(in: host)
        guard surface.device != nil else { throw XCTSkip("Requires Metal") }
        surface.frame = host.bounds
        let anchor = FilmAnchor(frame: CGRect(x: 102, y: 358, width: 220, height: 84))
        host.addSubview(anchor)
        anchor.fit(Capsule().path(in: anchor.bounds).cgPath)
        let config = PeelConfiguration(effects: [.bubbles], respondsToDeviceMotion: true)
        anchor.configure(config: config, active: true, reduceMotion: false)
        let sheet = try XCTUnwrap(anchor.prepare(in: surface))
        XCTAssertTrue(anchor.followsMotion)
        anchor.configure(config: config, active: true, reduceMotion: true)
        XCTAssertFalse(anchor.followsMotion)
        anchor.configure(config: config, active: true, reduceMotion: false)
        let film = sheet.film
        XCTAssertTrue(film.grab(at: CGPoint(x: 334, y: 400)))
        film.move(to: CGPoint(x: 42, y: 28))
        for _ in 0..<90 { film.advance(by: 1.0 / 60) }
        XCTAssertEqual(film.phase, .loose)
        XCTAssertFalse(anchor.followsMotion)
        _ = anchor.prepare(in: surface)
        XCTAssertFalse(sheet.bubbles.hasAir)
    }
}
