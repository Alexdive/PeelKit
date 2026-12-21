import CoreMotion
import FilmPhysics
@testable import PeelKit
import SwiftUI
import UIKit
import XCTest
import simd

final class FilmMotionTests: XCTestCase {
    func testDeviceMotionIsOptIn() {
        XCTAssertFalse(PeelConfiguration().respondsToDeviceMotion)
        XCTAssertTrue(PeelConfiguration(respondsToDeviceMotion: true).respondsToDeviceMotion)
    }

    @MainActor
    func testOnlyAVisibleReleasedFlapRequestsMotionAndOptingOutKeepsTheSheet() throws {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 440, height: 880))
        let surface = FilmSurface.shared(in: host)
        surface.frame = host.bounds
        let anchor = FilmAnchor(frame: CGRect(x: 110, y: 398, width: 220, height: 84))
        host.addSubview(anchor)
        let config = PeelConfiguration(respondsToDeviceMotion: true)
        anchor.configure(config: config, active: true, reduceMotion: false)
        anchor.fit(Capsule().path(in: anchor.bounds).cgPath)
        let sheet = try XCTUnwrap(anchor.prepare(in: surface))
        XCTAssertFalse(anchor.followsMotion)
        XCTAssertTrue(sheet.film.grab(at: CGPoint(x: 342, y: 440)))
        sheet.film.move(to: CGPoint(x: 292, y: 440))
        for _ in 0..<45 { sheet.film.advance(by: 1.0 / 60) }
        XCTAssertEqual(sheet.film.phase, .partial)
        _ = anchor.prepare(in: surface)
        XCTAssertFalse(anchor.followsMotion)
        sheet.film.drop()
        _ = anchor.prepare(in: surface)
        XCTAssertTrue(anchor.followsMotion)

        anchor.configure(config: config, active: true, reduceMotion: true)
        _ = anchor.prepare(in: surface)
        XCTAssertFalse(anchor.followsMotion)
        anchor.configure(config: config, active: false, reduceMotion: false)
        XCTAssertNil(anchor.prepare(in: surface))
        XCTAssertFalse(anchor.followsMotion)
        anchor.configure(config: .init(), active: true, reduceMotion: false)
        XCTAssertTrue(anchor.prepare(in: surface) === sheet)
        XCTAssertFalse(anchor.followsMotion)
        anchor.configure(config: config, active: true, reduceMotion: false)
        anchor.center.y = -100
        _ = anchor.prepare(in: surface)
        XCTAssertFalse(anchor.followsMotion)
    }

    @MainActor
    func testDetachedFoilKeepsTiltUntilTheSheetLeavesTheScreen() throws {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 440, height: 880))
        let surface = FilmSurface.shared(in: host)
        guard surface.device != nil else { throw XCTSkip("Requires Metal") }
        surface.frame = host.bounds
        let anchor = FilmAnchor(frame: CGRect(x: 110, y: 398, width: 220, height: 84))
        host.addSubview(anchor)
        anchor.fit(Capsule().path(in: anchor.bounds).cgPath)
        let logo = try XCTUnwrap(UIImage(systemName: "sparkles"))
        var config = PeelConfiguration(hologramImage: logo, respondsToDeviceMotion: true)
        func prepare(reduceMotion: Bool = false) throws -> FilmRenderer.Sheet {
            anchor.configure(config: config, active: true, reduceMotion: reduceMotion)
            return try XCTUnwrap(anchor.prepare(in: surface))
        }

        let sheet = try prepare()
        let film = sheet.film
        XCTAssertTrue(film.grab(at: CGPoint(x: 342, y: 440)))
        for frame in 1...62 {
            let t = Double(frame) / 62
            film.move(to: CGPoint(x: 342 - 217 * t, y: 440 - 290 * t))
            film.advance(by: 1.0 / 60)
        }
        for _ in 0..<15 { film.advance(by: 1.0 / 60) }
        XCTAssertEqual(film.phase, .loose)
        XCTAssertTrue(try prepare() === sheet)
        XCTAssertTrue(anchor.followsMotion, "A detached sheet can still be held")

        film.drop()
        for _ in 0..<240 { film.advance(by: 1.0 / 60) }
        XCTAssertFalse(film.advance(by: 1.0 / 60))
        anchor.center.y = -100
        XCTAssertTrue(try prepare() === sheet)
        XCTAssertTrue(anchor.followsMotion, "The sheet stays visible when the original view scrolls away")

        _ = try prepare(reduceMotion: true)
        XCTAssertFalse(anchor.followsMotion)
        config.hologramImage = nil
        _ = try prepare()
        XCTAssertFalse(anchor.followsMotion)
        config.hologramImage = logo
        config.hologramLayout = .checkerboard()
        config.dropBehavior = .fallOffscreen
        _ = try prepare()
        XCTAssertTrue(anchor.followsMotion)
        for _ in 0..<120 where !film.isRemoved { film.advance(by: 1.0 / 60) }
        XCTAssertTrue(film.isRemoved)
        XCTAssertFalse(anchor.followsMotion)
    }

    func testGravityTracksTheInterfaceInAllOrientations() {
        var filter = FlapMotionFilter()
        XCTAssertNil(filter.gravity(in: .portrait))
        XCTAssertTrue(filter.update(gravity: .init(x: 0.36, y: -0.8, z: -0.48),
                                    userAcceleration: .init()))
        XCTAssertEqual(filter.gravity(in: .portrait), SIMD3(0.36, 0.8, -0.48))
        XCTAssertEqual(filter.gravity(in: .portraitUpsideDown), SIMD3(-0.36, -0.8, -0.48))
        XCTAssertEqual(filter.gravity(in: .landscapeLeft), SIMD3(-0.8, 0.36, -0.48))
        XCTAssertEqual(filter.gravity(in: .landscapeRight), SIMD3(0.8, -0.36, -0.48))
    }

    func testSlowTiltAccumulatesWhileNoiseAndInvalidSamplesAreIgnored() {
        var filter = FlapMotionFilter()
        let upright = CMAcceleration(x: 0, y: -1, z: 0)
        XCTAssertTrue(filter.update(gravity: upright, userAcceleration: .init()))
        for _ in 0..<30 {
            XCTAssertFalse(filter.update(gravity: upright, userAcceleration: .init(x: 0.002, y: 0, z: 0)))
        }
        XCTAssertFalse(filter.update(gravity: .init(x: .nan, y: 0, z: 0), userAcceleration: .init()))
        XCTAssertEqual(filter.gravity(in: .portrait), SIMD3(0, 1, 0))
        for i in 1...20 {
            _ = filter.update(gravity: .init(x: 0.005 * Double(i), y: -0.99, z: 0), userAcceleration: .init())
        }
        XCTAssertGreaterThan(filter.gravity(in: .portrait)?.x ?? 0, 0.06)
    }

    func testTwistingAFlatPhoneMovesOppositeTabsInOppositeDirections() throws {
        var filter = FlapMotionFilter()
        let flat = CMAcceleration(x: 0, y: 0, z: -1)
        _ = filter.update(gravity: flat, userAcceleration: .init())
        XCTAssertTrue(filter.update(gravity: flat, userAcceleration: .init(), twistRate: 3))
        let left = try XCTUnwrap(filter.gravity(in: .portrait, tab: .left))
        let right = try XCTUnwrap(filter.gravity(in: .portrait, tab: .right))
        XCTAssertLessThan(left.y, 0)
        XCTAssertEqual(left.y, -right.y)
        XCTAssertEqual(right.z, -1)
    }

    func testBriefMovementIsBoundedAndDamped() throws {
        var filter = FlapMotionFilter()
        let upright = CMAcceleration(x: 0, y: -1, z: 0)
        _ = filter.update(gravity: upright, userAcceleration: .init())
        XCTAssertTrue(filter.update(gravity: upright, userAcceleration: .init(x: 12, y: 0, z: 0)))
        let impulse = try XCTUnwrap(filter.gravity(in: .portrait))
        XCTAssertGreaterThan(impulse.x, 0.1)
        XCTAssertLessThan(simd_length(impulse), 1.5)
        for _ in 0..<30 { _ = filter.update(gravity: upright, userAcceleration: .init()) }
        XCTAssertEqual(try XCTUnwrap(filter.gravity(in: .portrait)).x, 0, accuracy: 0.03)
    }
}
