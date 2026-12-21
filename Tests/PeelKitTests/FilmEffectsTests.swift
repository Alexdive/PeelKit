import FilmPhysics
import MetalKit
@testable import PeelKit
import SwiftUI
import XCTest

@MainActor
final class FilmEffectsTests: XCTestCase {
    private func makeFilm() -> Film {
        Film(shape: .init(size: CGSize(width: 220, height: 84)),
             center: CGPoint(x: 180, y: 240), room: CGSize(width: 360, height: 480))
    }

    func testEveryFinishKeepsAnUntouchedSheetAttachedAndAllowsAFullPull() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        for material in PeelConfiguration.Material.allCases {
            let film = makeFilm()
            let sheet = FilmRenderer.Sheet(film: film, fade: 1)
            sheet.configure(.init(material: material), device: device)
            for _ in 0..<60 { film.advance(by: 1.0 / 60) }
            XCTAssertEqual(film.phase, .attached, "\(material)")
            XCTAssertTrue(film.grab(at: CGPoint(x: 302, y: 240)))
            film.move(to: CGPoint(x: 42, y: 28))
            for _ in 0..<90 { film.advance(by: 1.0 / 60) }
            XCTAssertEqual(film.phase, .loose, "\(material)")
            XCTAssertTrue(film.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        }
    }

    func testPocketsTrackTheBackingVentAtTheEdgeAndLeaveTheButtonCenterAlone() throws {
        let film = makeFilm()
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        let first = try XCTUnwrap(bubbles.pockets.first)
        let grip = CGPoint(x: 180 + CGFloat(first.x), y: 240 + CGFloat(first.y))
        XCTAssertNil(bubbles.hit(CGPoint(x: 180, y: 240), film: film))
        XCTAssertTrue(bubbles.grab(grip, film: film))
        bubbles.move(CGPoint(x: 150, y: 220), film: film)
        XCTAssertEqual(bubbles.pockets[0].x, -30, accuracy: 0.01)
        bubbles.move(CGPoint(x: 0, y: 240), film: film)
        bubbles.release()
        bubbles.update(enabled: true, film: film)
        XCTAssertEqual(bubbles.pockets[0].z, 0)
        XCTAssertFalse(bubbles.grab(grip, film: film))
        bubbles.update(enabled: false, film: film)
        XCTAssertTrue(bubbles.pockets.isEmpty)
    }

    func testLargeCardBubblesStayGrabbableNearTheRimAndVentIndependently() throws {
        let bounds = CGRect(x: 0, y: 0, width: 308, height: 376)
        let path = RoundedRectangle(cornerRadius: 32).path(in: bounds)
        let shape = try XCTUnwrap(FilmShape(path: path.cgPath))
        let film = Film(shape: shape, center: CGPoint(x: 176, y: 400), room: CGSize(width: 428, height: 926))
        var bubbles = FilmBubbles()
        bubbles.update(enabled: true, film: film)
        XCTAssertEqual(bubbles.pockets.count, 3)
        let largest = try XCTUnwrap(bubbles.pockets.first)
        XCTAssertGreaterThanOrEqual(2 * largest.z, 44)
        let start = CGPoint(x: 176 + CGFloat(largest.x) + 20, y: 400 + CGFloat(largest.y))
        XCTAssertTrue(bubbles.grab(start, film: film))
        let target = CGPoint(x: 196, y: 400)
        bubbles.move(target, film: film)
        XCTAssertEqual(bubbles.hit(CGPoint(x: 176, y: 400), film: film), 0)
        // Vent down the clear lane. A vertical swipe up would collect the
        // small pocket on the way to the edge.
        bubbles.move(CGPoint(x: 196, y: 595), film: film)
        bubbles.release()
        bubbles.update(enabled: true, film: film)
        XCTAssertNil(bubbles.hit(target, film: film))
        XCTAssertEqual(bubbles.pockets.filter { $0.z > 0 }.count, 2)
        XCTAssertEqual(film.phase, .attached)
    }

    func testAdaptiveFeedbackFollowsReleaseRateAndFiresOneFinalSnap() throws {
        var feedback = ReleaseFeedback()
        XCTAssertNil(feedback.sample(progress: 0, pulling: true, time: 0))
        let slow = try XCTUnwrap(feedback.sample(progress: 0.02, pulling: true, time: 0.2))
        XCTAssertNil(feedback.sample(progress: 0.03, pulling: true, time: 0.21))
        let fast = try XCTUnwrap(feedback.sample(progress: 0.3, pulling: true, time: 0.25))
        XCTAssertGreaterThan(fast.intensity, slow.intensity)
        XCTAssertEqual(fast.sound, .rustle)
        XCTAssertNil(feedback.sample(progress: 0.1, pulling: true, time: 0.4))
        XCTAssertNil(feedback.sample(progress: 0.6, pulling: false, time: 0.8))
        XCTAssertEqual(feedback.sample(progress: 1, pulling: true, time: 0.9)?.sound, .snap)
        XCTAssertNil(feedback.sample(progress: 1, pulling: true, time: 1))
    }

    func testProgressEmitsOncePerChangeAndSurvivesFinishEdits() throws {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 360, height: 480))
        let surface = FilmSurface.shared(in: host)
        guard surface.device != nil else { throw XCTSkip("Requires Metal") }
        surface.frame = host.bounds
        let anchor = FilmAnchor(frame: CGRect(x: 70, y: 198, width: 220, height: 84))
        host.addSubview(anchor)
        var values: [Double] = []
        var config = PeelConfiguration(haptics: false, onPeelProgress: { values.append($0) })
        anchor.fit(Capsule().path(in: anchor.bounds).cgPath)
        let feedback = FilmFeedback()
        func show() throws -> FilmRenderer.Sheet {
            anchor.configure(config: config, active: true, reduceMotion: true)
            let sheet = try XCTUnwrap(anchor.prepare(in: surface))
            anchor.updateStatus(feedback: feedback, time: 1)
            return sheet
        }
        let sheet = try show()
        XCTAssertTrue(sheet.film.grab(at: CGPoint(x: 302, y: 240)))
        sheet.film.move(to: CGPoint(x: 240, y: 240))
        for _ in 0..<30 { sheet.film.advance(by: 1.0 / 60) }
        config.material = .pearl
        config.effects = [.glitter, .releaseHighlight, .creases]
        XCTAssertTrue(try show() === sheet)
        XCTAssertTrue(try show() === sheet)
        XCTAssertEqual(values.count, 2)
        XCTAssertEqual(values.first, 0)
        XCTAssertGreaterThan(values.last ?? 0, 0)
        config.resetID += 1
        XCTAssertFalse(try show() === sheet)
        XCTAssertEqual(values.last, 0)
    }

    func testAlternateMaskAndColorPrintsCacheAcrossLayoutChanges() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let sheet = FilmRenderer.Sheet(film: makeFilm(), fade: 1)
        let front = try XCTUnwrap(UIImage(systemName: "moon.fill"))
        let other = try XCTUnwrap(UIImage(systemName: "fish.fill"))
        var config = PeelConfiguration(hologramImage: front, effects: [.tamperSeal], stampStyle: .flip(alternate: other),
                                       backImage: other, tabImage: front, coverImage: other)
        sheet.configure(config, device: device)
        let mask = try XCTUnwrap(sheet.alternate?.mask)
        let printTexture = try XCTUnwrap(sheet.back.texture)
        XCTAssertEqual(printTexture.pixelFormat, .rgba8Unorm)
        XCTAssertNotNil(sheet.seal.texture)
        XCTAssertNotNil(sheet.tabPrint.texture)
        XCTAssertNotNil(sheet.cover.texture)
        config.hologramLayout = .checkerboard(stampSize: 22, spacing: 65)
        sheet.configure(config, device: device)
        XCTAssertEqual(sheet.alternate?.spacing, 65)
        XCTAssertTrue(sheet.alternate?.mask === mask)
        XCTAssertTrue(sheet.back.texture === printTexture)
        config.stampStyle = .embossed
        sheet.configure(config, device: device)
        XCTAssertNil(sheet.alternate)
        XCTAssertTrue(sheet.embossed)
    }

    func testPhotoStampPreservesTransparentArtworkAndRejectsInvalidData() async throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 50))
        let transparent = renderer.image { $0.fill(CGRect(x: 20, y: 5, width: 60, height: 40)) }
        let opaque = renderer.image { $0.fill(CGRect(x: 0, y: 0, width: 100, height: 50)) }
        XCTAssertFalse(PhotoStamp.hasSilhouette(try XCTUnwrap(opaque.cgImage)))
        let processor = PhotoStamp()
        let stamp = try await processor.cutout(from: XCTUnwrap(transparent.pngData()))
        XCTAssertTrue(PhotoStamp.hasSilhouette(try XCTUnwrap(stamp.cgImage)))
        XCTAssertEqual(stamp.size.width / stamp.size.height, 2, accuracy: 0.01)
        do {
            _ = try await processor.cutout(from: Data([1, 2, 3]))
            XCTFail("Invalid data should never replace the current stamp")
        } catch PhotoStamp.Failure.unreadable {}
    }
}
