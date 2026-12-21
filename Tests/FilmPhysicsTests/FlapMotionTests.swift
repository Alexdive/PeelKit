import FilmPhysics
import XCTest
import simd

final class FlapMotionTests: XCTestCase {
    private let tab = CGPoint(x: 342, y: 440)

    private func sheet() -> Film {
        let film = Film(shape: FilmShape(size: CGSize(width: 220, height: 84)),
                        center: CGPoint(x: 220, y: 440), room: CGSize(width: 440, height: 880))
        settle(film)
        return film
    }

    private func settle(_ film: Film, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<210 {
            if !film.advance(by: 1.0 / 60) { return }
        }
        XCTFail("A stationary phone should let the flap sleep", file: file, line: line)
    }

    private func pull(_ film: Film, by offset: CGPoint, frames: Int) {
        XCTAssertTrue(film.grab(at: tab))
        for frame in 1...frames {
            let t = Double(frame) / Double(frames)
            film.move(to: CGPoint(x: tab.x + offset.x * t, y: tab.y + offset.y * t))
            film.advance(by: 1.0 / 60)
        }
        for _ in 0..<12 { film.advance(by: 1.0 / 60) }
    }

    func testTiltWakesTheFlapAndSwingsItWithoutPeelingOrMovingTheBacking() throws {
        let film = sheet()
        pull(film, by: CGPoint(x: -145, y: -55), frames: 58)
        film.drop()
        XCTAssertEqual(film.phase, .partial)
        let bonded = film.glued
        let tip = try XCTUnwrap(film.rest.indices.min {
            simd_distance_squared(film.rest[$0], SIMD2(122, 0)) <
                simd_distance_squared(film.rest[$1], SIMD2(122, 0))
        })
        let fixed = try XCTUnwrap(film.rest.indices.first { film.rest[$0].x < -80 && film.pressure[$0] == 1 })
        let anchor = film.positions[fixed]
        let right = SIMD3(0.8, 0.6, 0.0)
        film.setFlapGravity(right)
        settle(film)
        let rightX = film.positions[tip].x
        film.setFlapGravity(right)
        XCTAssertFalse(film.advance(by: 1.0 / 60))
        film.setFlapGravity(SIMD3(-0.8, 0.6, 0))
        XCTAssertTrue(film.advance(by: 1.0 / 60))
        settle(film)
        XCTAssertLessThan(film.positions[tip].x, rightX - 15)
        XCTAssertEqual(film.positions[fixed], anchor)
        XCTAssertEqual(film.glued, bonded)
        XCTAssertEqual(film.phase, .partial)
        film.setFlapGravity(nil)
        XCTAssertTrue(film.advance(by: 1.0 / 60), "Disabling should restore ordinary gravity")
    }

    func testMotionLeavesIntactDraggedAndDiscardedFilmAlone() {
        let film = sheet()
        let control = sheet()
        let tilt = SIMD3(-1.0, 0, 0)
        film.setFlapGravity(tilt)
        XCTAssertFalse(film.advance(by: 1.0 / 60))
        for sheet in [film, control] {
            sheet.dropBehavior = .fallOffscreen
            pull(sheet, by: CGPoint(x: -217, y: -290), frames: 62)
        }
        XCTAssertTrue(film.isHeld)
        XCTAssertEqual(film.phase, .loose)
        film.setFlapGravity(tilt)
        for sheet in [film, control] {
            sheet.advance(by: 1.0 / 60)
            sheet.drop()
        }
        film.setFlapGravity(tilt)
        for _ in 0..<120 {
            film.advance(by: 1.0 / 60)
            control.advance(by: 1.0 / 60)
        }
        XCTAssertEqual(film.positions, control.positions)
        XCTAssertTrue(film.isRemoved)
    }
}
