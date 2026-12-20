import FilmPhysics
import XCTest

final class FilmTests: XCTestCase {
    private let room = CGSize(width: 440, height: 880)
    private let center = CGPoint(x: 220, y: 440)
    private let tab = CGPoint(x: 342, y: 440)

    private func makeFilm(tab: FilmShape.Tab = .right) -> Film {
        let shape = FilmShape(size: CGSize(width: 220, height: 84), tab: tab)
        let film = Film(shape: shape, center: center, room: room)
        advance(film, frames: 60)
        return film
    }

    private func advance(_ film: Film, frames: Int) {
        for _ in 0..<frames { film.advance(by: 1.0 / 60) }
    }

    private func drag(_ film: Film, to end: CGPoint, frames: Int) {
        XCTAssertTrue(film.grab(at: tab))
        for i in 1...frames {
            let t = Double(i) / Double(frames)
            film.move(to: CGPoint(x: tab.x + (end.x - tab.x) * t, y: tab.y + (end.y - tab.y) * t))
            film.advance(by: 1.0 / 60)
        }
    }

    func testFacePassesTapsThroughAndOnlyLooseMaterialIsGrabbable() {
        let film = makeFilm()
        XCTAssertNil(film.pick(at: center))
        XCTAssertNil(film.pick(at: CGPoint(x: 20, y: 20)))
        XCTAssertNotNil(film.pick(at: tab))
        XCTAssertNotNil(film.pick(at: CGPoint(x: 358, y: 440)), "Forgive a miss beside the small grip")
        XCTAssertFalse(film.advance(by: 0.05), "A resting sheet should stop requesting frames")
        let left = makeFilm(tab: .left)
        XCTAssertNotNil(left.pick(at: CGPoint(x: 98, y: 440)))
        XCTAssertNil(left.pick(at: tab))
        XCTAssertNil(left.pick(at: center))
    }

    func testAsymmetricPathFitsBothTabSidesWithoutMirroringTheButton() throws {
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: 25, y: 30), CGPoint(x: 185, y: 30),
                                CGPoint(x: 145, y: 110), CGPoint(x: 25, y: 110)])
        path.closeSubpath()
        let right = try XCTUnwrap(FilmShape(path: path))
        let left = try XCTUnwrap(FilmShape(path: path, tab: .left))
        XCTAssertLessThan(right.bodyDistance(SIMD2(60, -24)), 0)
        XCTAssertGreaterThan(right.bodyDistance(SIMD2(60, 24)), 0)
        XCTAssertLessThan(left.bodyDistance(SIMD2(-60, -24)), 0)
        XCTAssertGreaterThan(left.bodyDistance(SIMD2(-60, 24)), 0)
        // The straight left side is 20 points farther out than the sloped right side.
        XCTAssertEqual(left.tabCenter - right.tabCenter, 20, accuracy: 1)
        let film = Film(shape: right, center: center, room: room)
        advance(film, frames: 60)
        XCTAssertTrue(film.grab(at: CGPoint(x: center.x + 70, y: center.y)))
    }

    func testRectangularCornersAppearInTheTextureWhereACircleIsClear() throws {
        let rect = CGRect(x: 0, y: 0, width: 88, height: 88)
        let box = try XCTUnwrap(FilmShape(path: CGPath(rect: rect, transform: nil)))
        let circle = try XCTUnwrap(FilmShape(path: CGPath(ellipseIn: rect, transform: nil)))
        func corner(_ shape: FilmShape) -> Float16 {
            let field = shape.distanceField()
            return field.values[(field.height / 8) * field.width + field.width / 8]
        }
        XCTAssertLessThan(corner(box), 0)
        XCTAssertGreaterThan(corner(circle), 0)
    }

    func testTallRoundedViewPeelsAndEmptyGeometryDoesNotMakeASheet() throws {
        XCTAssertNil(FilmShape(path: CGMutablePath()))
        let path = CGPath(roundedRect: CGRect(x: 0, y: 0, width: 48, height: 118),
                          cornerWidth: 10, cornerHeight: 10, transform: nil)
        let shape = try XCTUnwrap(FilmShape(path: path))
        let film = Film(shape: shape, center: center, room: room)
        advance(film, frames: 60)
        XCTAssertEqual(film.phase, .attached)
        XCTAssertNil(film.pick(at: center))
        XCTAssertTrue(film.grab(at: CGPoint(x: center.x + 31, y: center.y)))
        film.move(to: CGPoint(x: 65, y: 100))
        advance(film, frames: 120)
        XCTAssertEqual(film.phase, .loose)
    }

    func testPressAndRotationKeepTheFilmOnTheButton() {
        let film = makeFilm()
        film.layout(center: center, scale: 0.965, room: room)
        advance(film, frames: 20)
        film.layout(center: center, scale: 1, room: room)
        advance(film, frames: 60)
        let rotated = CGPoint(x: 440, y: 220)
        film.layout(center: rotated, scale: 1, room: CGSize(width: 880, height: 440))
        advance(film, frames: 60)
        XCTAssertEqual(film.glued, film.initialGlued)
        XCTAssertNil(film.pick(at: rotated))
        XCTAssertNotNil(film.pick(at: CGPoint(x: 562, y: 220)))
    }

    // Reference counts measured by replaying these paths against the supplied
    // film.ts at 60 Hz. Allow a few boundary points for floating-point variance.
    func testShortPeelHoldsAfterRelease() {
        let film = makeFilm()
        XCTAssertEqual(film.initialGlued, 494)
        drag(film, to: CGPoint(x: 292, y: 440), frames: 45)
        XCTAssertEqual(Double(film.glued), 415, accuracy: 3)
        advance(film, frames: 15)
        XCTAssertEqual(Double(film.glued), 412, accuracy: 3)
        film.drop()
        advance(film, frames: 180)
        XCTAssertEqual(Double(film.glued), 412, accuracy: 3)
        XCTAssertEqual(film.phase, .partial)
        XCTAssertFalse(film.isHeld)
        XCTAssertNil(film.pick(at: center))
        XCTAssertTrue(film.grab(at: tab), "The released flap must remain interactive")
    }

    func testLongFoldContinuesToPeelUnderItsOwnWeight() {
        let film = makeFilm()
        drag(film, to: CGPoint(x: 72, y: 440), frames: 90)
        XCTAssertEqual(Double(film.glued), 158, accuracy: 4)
        advance(film, frames: 15)
        XCTAssertEqual(Double(film.glued), 139, accuracy: 4)
        film.drop()
        advance(film, frames: 180)
        XCTAssertEqual(Double(film.glued), 69, accuracy: 8)
        XCTAssertGreaterThan(film.positions.map(\.y).max() ?? 0, center.y + 140)
    }

    func testDetachedSheetFallsAndCanBeLiftedAgain() {
        let film = makeFilm()
        drag(film, to: CGPoint(x: 125, y: 150), frames: 62)
        advance(film, frames: 15)
        XCTAssertEqual(film.phase, .loose)
        film.drop()
        advance(film, frames: 240)
        let p = film.positions.reduce(.zero, +) / Double(film.positions.count)
        XCTAssertGreaterThan(p.y, room.height - 80)
        XCTAssertTrue(film.grab(at: CGPoint(x: p.x, y: p.y)))
        film.move(to: center)
        advance(film, frames: 60)
        XCTAssertTrue(film.isHeld)
        XCTAssertLessThan(film.positions.map(\.y).min() ?? room.height, 500)
        XCTAssertEqual(film.glued, 0, "Picking the sheet up must not reattach it")
    }

    func testLandingDampsReboundAndPutsTheSolverToSleep() {
        let film = makeFilm()
        drag(film, to: CGPoint(x: 125, y: 150), frames: 62)
        advance(film, frames: 15)
        film.drop()
        var landed = false
        var lowestCenter = 0.0
        var rebound = 0.0
        for _ in 0..<150 {
            if !film.advance(by: 1.0 / 60) { break }
            if film.positions.contains(where: { $0.y >= room.height - 6 }) { landed = true }
            if landed {
                let y = film.positions.reduce(0.0) { $0 + $1.y } / Double(film.positions.count)
                lowestCenter = max(lowestCenter, y)
                rebound = max(rebound, lowestCenter - y)
            }
        }
        XCTAssertTrue(landed)
        XCTAssertLessThan(rebound, 25, "An impact should not launch the sheet back up the screen")
        XCTAssertFalse(film.advance(by: 1.0 / 60))
        let settled = film.positions
        advance(film, frames: 60)
        XCTAssertEqual(film.positions, settled)
        XCTAssertFalse(film.isRemoved)
    }

    func testFallOffscreenWaitsForReleaseAndTheTrailingEdge() {
        let film = makeFilm()
        film.layout(center: center, scale: 1, room: room, bottomInset: 34)
        film.dropBehavior = .fallOffscreen
        drag(film, to: CGPoint(x: 125, y: 150), frames: 62)
        advance(film, frames: 30)
        XCTAssertTrue(film.isHeld)
        XCTAssertEqual(film.phase, .loose)
        XCTAssertFalse(film.isRemoved)
        film.drop()
        var crossedBottom = false
        for _ in 0..<150 {
            if !film.advance(by: 1.0 / 60) { break }
            if film.positions.contains(where: { $0.y > room.height }),
               film.positions.contains(where: { $0.y < room.height - 20 }) {
                crossedBottom = true
                XCTAssertFalse(film.isRemoved)
            }
        }
        XCTAssertTrue(crossedBottom)
        XCTAssertTrue(film.isRemoved)
        XCTAssertFalse(film.advance(by: 1.0 / 60))
        XCTAssertNil(film.pick(at: CGPoint(x: 220, y: 878)))
    }

    func testChangingDropModeWakesASettledFilm() {
        let film = makeFilm()
        film.layout(center: center, scale: 1, room: room, bottomInset: 34)
        drag(film, to: CGPoint(x: 170, y: 740), frames: 70)
        film.drop()
        advance(film, frames: 180)
        XCTAssertFalse(film.advance(by: 1.0 / 60))
        let bottom = film.positions.map(\.y).max() ?? 0
        XCTAssertGreaterThan(bottom, room.height - 50)
        XCTAssertLessThan(bottom, room.height - 18, "Leave the home indicator clear")
        film.dropBehavior = .fallOffscreen
        XCTAssertTrue(film.advance(by: 1.0 / 60))
        advance(film, frames: 90)
        XCTAssertTrue(film.isRemoved)
    }

    func testFallenFilmStaysReachableAfterRotation() {
        let film = makeFilm()
        drag(film, to: CGPoint(x: 170, y: 740), frames: 70)
        film.drop()
        advance(film, frames: 240)
        XCTAssertEqual(film.phase, .loose)
        film.layout(center: CGPoint(x: 440, y: 220), scale: 1, room: CGSize(width: 880, height: 440))
        advance(film, frames: 60)
        let p = film.positions.reduce(.zero, +) / Double(film.positions.count)
        XCTAssertTrue((360...440).contains(p.y))
        XCTAssertTrue(film.grab(at: CGPoint(x: p.x, y: p.y)))
    }
}
