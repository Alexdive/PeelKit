import FilmPhysics
import Metal
@testable import PeelKit
import SwiftUI
import XCTest

@MainActor
final class FilmRendererTests: XCTestCase {
    func testBundledShaderBuildsAllRenderPipelines() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("This test requires a Metal device.")
        }

        // Exercises Bundle.module lookup, shader compilation and every entry point.
        _ = try FilmRenderer(device: device)
    }

    func testFoilUsesOrientedAlphaAndKeepsLeftTabArtworkUpright() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 20))
        let source = renderer.image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 20, height: 10))
            UIColor.white.withAlphaComponent(0.5).setFill()
            context.fill(CGRect(x: 20, y: 0, width: 20, height: 10))
        }
        let image = UIImage(cgImage: try XCTUnwrap(source.cgImage), scale: source.scale, orientation: .right)
        let shape = FilmShape(size: CGSize(width: 200, height: 100), tab: .left)
        let box = CGRect(x: 10, y: 10, width: 40, height: 60)
        let stamp = try XCTUnwrap(FilmHologram(image: image, frame: box, shape: shape, device: device))
        // The grip faces left. The stamp must still land at (30, 40) in view coordinates.
        XCTAssertEqual(stamp.center, SIMD2(70, -10))
        XCTAssertEqual(stamp.uvScale.x, -1 / 30, accuracy: 0.0001)
        XCTAssertEqual(stamp.uvScale.y, 1 / 60, accuracy: 0.0001)
        let mask = stamp.mask
        func alpha(_ x: Int, _ y: Int) -> UInt8 {
            var value: UInt8 = 0
            mask.getBytes(&value, bytesPerRow: 1, from: MTLRegionMake2D(x, y, 1, 1), mipmapLevel: 0)
            return value
        }
        XCTAssertEqual(alpha(mask.width / 4, mask.height / 4), 0)
        XCTAssertEqual(alpha(3 * mask.width / 4, mask.height / 4), 255)
        XCTAssertEqual(Int(alpha(3 * mask.width / 4, 3 * mask.height / 4)), 128, accuracy: 1)
    }

    func testCheckerboardReusesMaskAndRestoresSingleStampPlacement() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Requires Metal") }
        let shape = FilmShape(size: CGSize(width: 220, height: 84), tab: .left)
        let film = Film(shape: shape, center: CGPoint(x: 180, y: 240), room: CGSize(width: 360, height: 480))
        let sheet = FilmRenderer.Sheet(film: film, fade: 1)
        let logo = try XCTUnwrap(UIImage(systemName: "sparkles"))
        let frame = CGRect(x: 158, y: 19, width: 46, height: 46)
        func apply(_ layout: PeelConfiguration.HologramLayout) throws -> FilmHologram {
            sheet.setHologram(logo, frame: frame, layout: layout, device: device)
            return try XCTUnwrap(sheet.hologram)
        }

        let original = try apply(PeelConfiguration().hologramLayout)
        let grid = try apply(.checkerboard(cellSize: 20))
        XCTAssertEqual(grid.center, .zero)
        XCTAssertTrue(grid.mask === original.mask)
        XCTAssertLessThan(grid.uvScale.x, 0)
        let larger = try apply(.checkerboard(cellSize: 40))
        XCTAssertEqual(larger.uvScale.x, grid.uvScale.x / 2, accuracy: 0.0001)
        XCTAssertEqual(try apply(.checkerboard(cellSize: .nan)).cellSize, 24)
        XCTAssertEqual(try apply(.checkerboard(cellSize: 0)).cellSize, 8)
        let restored = try apply(.single)
        XCTAssertEqual(restored.center, SIMD2(-71, 0))
        XCTAssertEqual(restored.cellSize, 0)
        XCTAssertTrue(restored.mask === original.mask)
    }

    func testChangingFinishReusesSheetAndOnlyRequestsTiltForOptedInFoil() throws {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let surface = FilmSurface.shared(in: host)
        guard surface.device != nil else { throw XCTSkip("Requires Metal") }
        surface.frame = host.bounds
        let anchor = FilmAnchor(frame: CGRect(x: 85, y: 380, width: 220, height: 84))
        host.addSubview(anchor)
        var config = PeelConfiguration(respondsToDeviceMotion: true)
        anchor.fit(Capsule().path(in: anchor.bounds).cgPath)
        func prepare(reduceMotion: Bool = false) throws -> FilmRenderer.Sheet {
            anchor.configure(config: config, active: true, reduceMotion: reduceMotion)
            return try XCTUnwrap(anchor.prepare(in: surface))
        }
        let sheet = try prepare()
        XCTAssertEqual(sheet.tint.w, 0)
        XCTAssertNil(sheet.hologram)
        XCTAssertFalse(anchor.followsMotion)

        config.hologramImage = try XCTUnwrap(UIImage(systemName: "sparkles"))
        XCTAssertTrue(try prepare() === sheet)
        let mask = try XCTUnwrap(sheet.hologram?.mask)
        XCTAssertTrue(anchor.followsMotion)
        config.tint = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 0.35)
        XCTAssertTrue(try prepare(reduceMotion: true) === sheet)
        XCTAssertFalse(anchor.followsMotion)
        XCTAssertEqual(sheet.tint.w, 0.35, accuracy: 0.001)
        XCTAssertTrue(sheet.hologram?.mask === mask)
        config.hologramFrame = .zero
        XCTAssertTrue(try prepare() === sheet)
        XCTAssertNil(sheet.hologram)
        XCTAssertFalse(anchor.followsMotion)
        config.hologramFrame = CGRect(x: 158, y: 19, width: 46, height: 46)
        config.respondsToDeviceMotion = false
        XCTAssertTrue(try prepare() === sheet)
        XCTAssertEqual(sheet.hologram?.center, SIMD2(71, 0))
        XCTAssertFalse(anchor.followsMotion)
        config.hologramImage = nil
        XCTAssertTrue(try prepare() === sheet)
        XCTAssertNil(sheet.hologram)
    }
}
