import FilmPhysics
@testable import PeelKit
import SwiftUI
import XCTest

@MainActor
final class AutomaticOutlineTests: XCTestCase {
    @Observable fileprivate final class Corners {
        var radius: CGFloat = 2
    }

    private struct Card: View {
        let corners: Corners

        var body: some View {
            Color.blue.clipShape(RoundedRectangle(cornerRadius: corners.radius, style: .circular))
        }
    }

    func testObservesNestedShapeChangesWithoutANewSizeOrRoot() async throws {
        let corners = Corners()
        let observer = OutlineObserver<Card>()
        defer { observer.cancel() }
        var current: CGPath?
        observer.update(source: Card(corners: corners), size: CGSize(width: 140, height: 72),
                        environment: EnvironmentValues()) { current = $0 }
        let point = CGPoint(x: 4, y: 4)
        for _ in 0..<100 where current == nil { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertTrue(try XCTUnwrap(current).contains(point))

        corners.radius = 36
        for _ in 0..<100 where current?.contains(point) == true {
            try await Task.sleep(for: .milliseconds(15))
        }
        XCTAssertFalse(try XCTUnwrap(current).contains(point))
    }

    func testSubpixelEdgeNoiseKeepsFilmButChangedCornersReplaceIt() {
        let rect = CGRect(x: 0, y: 0, width: 220, height: 84)
        let previous = CGPath(roundedRect: rect, cornerWidth: 16, cornerHeight: 16, transform: nil)
        let shifted = CGPath(roundedRect: rect.offsetBy(dx: 0.25, dy: 0.25),
                             cornerWidth: 16, cornerHeight: 16, transform: nil)
        let capsule = Capsule().path(in: rect).cgPath
        XCTAssertTrue(AutomaticOutline.matches(shifted, previous: previous))
        XCTAssertFalse(AutomaticOutline.matches(capsule, previous: previous))
    }

    private func outline<Source: View>(of source: Source, size: CGSize) -> CGPath {
        let face = OutlineObserver<Source>.Face(source: source, size: size, environment: EnvironmentValues())
        let renderer = OutlineObserver<Source>.makeRenderer(for: face)
        return AutomaticOutline.path(from: renderer.cgImage, size: size)
    }

    func testClippedCircleRetainsItsOffsetInsideTheView() {
        let photo = Color.blue.clipShape(Circle()).padding(.leading, 20)
        let path = outline(of: photo, size: CGSize(width: 140, height: 80))
        let box = path.boundingBoxOfPath
        XCTAssertEqual(box.minX, 40, accuracy: 0.5)
        XCTAssertEqual(box.midY, 40, accuracy: 0.5)
        XCTAssertEqual(box.width, 80, accuracy: 0.5)
        XCTAssertFalse(path.contains(CGPoint(x: 45, y: 5)))
        XCTAssertTrue(path.contains(CGPoint(x: 80, y: 5)))
    }

    func testButtonBackgroundKeepsTheOriginalAnalyticCapsuleDespiteShadow() {
        let size = CGSize(width: 220, height: 84)
        let view = Text("Save")
            .frame(width: size.width, height: size.height)
            .background(.blue, in: Capsule(style: .circular))
            .shadow(color: .blue.opacity(0.25), radius: 9, y: 8)
        let path = outline(of: view, size: size)
        XCTAssertEqual(path, Capsule(style: .circular).path(in: CGRect(origin: .zero, size: size)).cgPath)
    }

    func testRoundedRectangleRetainsItsCornersAtBoundedResolution() {
        let view = Color.blue.clipShape(RoundedRectangle(cornerRadius: 32))
        let path = outline(of: view, size: CGSize(width: 800, height: 140))
        XCTAssertFalse(path.contains(CGPoint(x: 3, y: 3)))
        XCTAssertTrue(path.contains(CGPoint(x: 33, y: 3)))
        XCTAssertTrue(path.contains(CGPoint(x: 797, y: 33)))
    }

    func testOpaqueLabelOnTranslucentButtonDoesNotBecomeTheCutout() {
        let size = CGSize(width: 200, height: 64)
        let button = Button("Subscribe") {}
            .buttonStyle(.plain)
            .frame(width: size.width, height: size.height)
            .background(.blue.opacity(0.22), in: Capsule(style: .circular))
        let path = outline(of: button, size: size)
        XCTAssertTrue(path.contains(CGPoint(x: 8, y: 32)))
        XCTAssertTrue(path.contains(CGPoint(x: 180, y: 32)))
        XCTAssertFalse(path.contains(CGPoint(x: 3, y: 3)))
    }

    func testAsymmetricNotchSurvivesInBothPathAndLeftTabFilm() throws {
        let size = CGSize(width: 160, height: 80)
        let ticket = Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: 105, y: 0))
            path.addLine(to: CGPoint(x: 120, y: 18))
            path.addLine(to: CGPoint(x: 135, y: 0))
            path.addLine(to: CGPoint(x: 160, y: 0))
            path.addLine(to: CGPoint(x: 160, y: 80))
            path.addLine(to: CGPoint(x: 0, y: 80))
            path.closeSubpath()
        }
        let view = Color.clear.background(.orange, in: ticket)
            .shadow(color: .red.opacity(0.16), radius: 9, y: 6)
        let path = outline(of: view, size: size)
        XCTAssertFalse(path.contains(CGPoint(x: 120, y: 6)))
        XCTAssertTrue(path.contains(CGPoint(x: 120, y: 74)))
        XCTAssertTrue(path.contains(CGPoint(x: 40, y: 6)))
        let sheet = try XCTUnwrap(FilmShape(path: path, tab: .left))
        XCTAssertGreaterThan(sheet.bodyDistance(SIMD2(-40, -34)), 0)
        XCTAssertLessThan(sheet.bodyDistance(SIMD2(-40, 34)), 0)
    }

    func testEmptyOrDisconnectedArtworkFallsBackToLayoutBounds() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 40)
        let islands = HStack(spacing: 20) { Circle(); Circle() }
        let expected = CGPath(rect: rect, transform: nil)
        XCTAssertEqual(outline(of: Color.clear, size: rect.size), expected)
        XCTAssertEqual(outline(of: islands, size: rect.size), expected)
    }

    func testClippingOverloadKeepsVisibleClipWhenFilmIsDisabled() {
        let view = Color.blue.protectiveFilm(clipping: Circle(), config: .init(isEnabled: false))
        let path = outline(of: view, size: CGSize(width: 72, height: 72))
        XCTAssertFalse(path.contains(CGPoint(x: 5, y: 5)))
        XCTAssertTrue(path.contains(CGPoint(x: 36, y: 36)))
    }
}
