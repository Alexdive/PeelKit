@testable import FilmPhysics
import XCTest

final class FilmInteractionTests: XCTestCase {
    private let center = CGPoint(x: 220, y: 440)
    private let room = CGSize(width: 440, height: 880)

    private func sheet(_ side: FilmShape.Tab = .right) -> Film {
        let film = Film(shape: .init(size: CGSize(width: 220, height: 84), tab: side), center: center, room: room)
        for _ in 0..<60 { film.advance(by: 1.0 / 60) }
        return film
    }

    func testReturnStrokeRestoresAdhesiveAndPreservesSealHistoryOnBothSides() {
        for sign in [-1.0, 1.0] {
            let film = sheet(sign > 0 ? .right : .left)
            film.allowsReattachment = true
            let tab = CGPoint(x: center.x + sign * 122, y: center.y)
            XCTAssertTrue(film.grab(at: tab))
            for step in 1...42 {
                film.move(to: CGPoint(x: tab.x - sign * Double(step) * 2, y: tab.y))
                film.advance(by: 1.0 / 60)
            }
            XCTAssertEqual(film.phase, .partial)
            let peak = film.progress
            for step in (0..<42).reversed() {
                film.move(to: CGPoint(x: tab.x - sign * Double(step) * 2, y: tab.y))
                film.advance(by: 1.0 / 60)
            }
            film.drop()
            for _ in 0..<90 { film.advance(by: 1.0 / 60) }
            XCTAssertGreaterThan(peak, 0)
            XCTAssertEqual(film.progress, 0)
            XCTAssertTrue(film.lifted.contains(true))
            XCTAssertNil(film.pick(at: center))
            XCTAssertTrue(film.grab(at: tab))
        }
    }

    func testTearDuplicatesTheSeamAndSeparatesEveryConstraint() {
        var mesh = FilmMesh(shape: .init(size: CGSize(width: 220, height: 84)))
        let original = mesh.triangles.count
        let seam = mesh.rest.map(\.x).min { abs($0) < abs($1) }!
        let result = mesh.split(at: seam)
        let part = result.tabSide
        XCTAssertFalse(result.copies.isEmpty)
        XCTAssertEqual(original, mesh.triangles.count)
        XCTAssertTrue(mesh.links.allSatisfy { part[$0.a] == part[$0.b] })
        for (a, b, c) in mesh.triangles + mesh.bends {
            XCTAssertEqual(part[a], part[b])
            XCTAssertEqual(part[a], part[c])
        }
        for i in mesh.neighbors.indices {
            XCTAssertTrue(mesh.neighbors[i].allSatisfy { part[$0] == part[i] })
        }
    }

    func testFastPullOnlyTearsWhenEnabledAndLeavesASecondGrip() {
        for mode in [Film.DropBehavior.keepOnScreen, .fallOffscreen] {
            let film = sheet()
            film.dropBehavior = mode
            film.allowsTearing = true
            let vertices = film.rest.count
            XCTAssertTrue(film.grab(at: CGPoint(x: 342, y: 440)))
            film.move(to: CGPoint(x: 240, y: 300))
            for _ in 0..<45 { film.advance(by: 1.0 / 60) }
            XCTAssertTrue(film.hasTorn)
            XCTAssertGreaterThan(film.rest.count, vertices)
            XCTAssertEqual(film.phase, .partial)
            film.drop()
            for _ in 0..<180 { film.advance(by: 1.0 / 60) }
            XCTAssertTrue(film.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
            XCTAssertEqual(film.phase, .partial)
            XCTAssertTrue(film.grab(at: center))
            film.move(to: CGPoint(x: 390, y: 100))
            for _ in 0..<90 { film.advance(by: 1.0 / 60) }
            XCTAssertEqual(film.progress, 1)
            film.drop()
            for _ in 0..<210 { film.advance(by: 1.0 / 60) }
            XCTAssertEqual(film.isRemoved, mode == .fallOffscreen)
        }
        let original = sheet()
        original.grab(at: CGPoint(x: 342, y: 440))
        original.move(to: CGPoint(x: 240, y: 300))
        XCTAssertFalse(original.hasTorn)
    }

    func testSharpFoldsLeaveMarksButSlowPeelingDoesNotTear() {
        let film = sheet()
        film.recordsCreases = true
        film.allowsTearing = true
        XCTAssertTrue(film.grab(at: CGPoint(x: 342, y: 440)))
        for step in 1...90 {
            film.move(to: CGPoint(x: 342 - 3 * step, y: 440))
            film.advance(by: 1.0 / 60)
        }
        XCTAssertFalse(film.hasTorn)
        let folded = film.crease
        XCTAssertGreaterThan(folded.max() ?? 0, 0.05)
        film.drop()
        for _ in 0..<120 { film.advance(by: 1.0 / 60) }
        XCTAssertEqual(film.crease, folded)
        XCTAssertEqual(sheet().crease.max(), 0)
    }
}
