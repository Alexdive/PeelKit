import Metal
@testable import PeelKit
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
}
