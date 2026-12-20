import CoreGraphics
import Foundation
import simd

/// Material coordinates always point toward the tab. The mesh mirrors them for a left grip.
public struct FilmShape: Equatable, Sendable {
    /// Physical grip placement in the view.
    public enum Tab: Sendable {
        /// Place the grip on the left, mirroring the material coordinates.
        case left
        /// Place the grip on the right.
        case right
    }

    /// Bounding size of the backing in points, before the film inset.
    public let size: CGSize
    /// The physical side of the grip.
    public let tab: Tab
    /// Half the inset face width and height in material coordinates.
    public let halfSize: SIMD2<Double>
    /// The grip center's x coordinate in the unfolded sheet.
    public let tabCenter: Double
    /// Half the grip width and height in points.
    public let tabHalfSize: SIMD2<Double>
    /// Corner radius of the grip, in points.
    public let radius: Double
    /// Distance over which the grip joins the sheet smoothly.
    public let blend: Double
    /// Scale relative to a face with an 84-point short side.
    public let unit: Double
    /// Scale for the grip and its ridges, bounded for small faces.
    public let grip: Double
    private let inset: Double
    private let outline: FilmOutline?

    /// Creates a circular capsule with an analytic distance function.
    public init(size: CGSize, tab: Tab = .right) {
        self.init(size: size, tab: tab, outline: nil)
    }

    /// Builds a sheet around the occupied bounds of a path in local points.
    ///
    /// Returns `nil` for a degenerate contour, a side under 12 points or a
    /// shape without room for the grip at mid-height.
    public init?(path: CGPath, tab: Tab = .right) {
        let size = path.boundingBoxOfPath.size
        guard size.width.isFinite, size.height.isFinite, min(size.width, size.height) >= 12,
              let contour = FilmOutline(path: path, tab: tab) else { return nil }
        self.init(size: size, tab: tab, outline: contour)
        guard tabCenter - 5 * grip > -halfSize.x else { return nil }
    }

    private init(size: CGSize, tab: Tab, outline: FilmOutline?) {
        self.size = size
        self.tab = tab
        self.outline = outline
        unit = min(size.width, size.height) / 84
        grip = min(max(unit, 0.62), min(size.width, size.height) / 26)
        inset = 2.5 * max(unit, 0.5)
        halfSize = SIMD2(size.width, size.height) * 0.5 - inset
        // Locate the actual side at mid-height, even on a slanted button.
        var edge = halfSize.x
        if let outline {
            while edge > -halfSize.x, outline.distance(SIMD2(edge, 0)) + inset > 0.001 {
                edge -= 0.25
            }
        }
        tabCenter = edge + 5 * grip
        tabHalfSize = SIMD2(19, 10) * grip
        radius = 8 * grip
        blend = 6 * grip
    }

    /// Signed distance in points from `p` to the inset face, excluding the tab.
    /// Negative values are inside the face.
    public func bodyDistance(_ p: SIMD2<Double>) -> Double {
        if let outline { return outline.distance(p) + inset }
        return roundedBox(p, halfSize, min(halfSize.x, halfSize.y))
    }

    func distance(_ p: SIMD2<Double>) -> Double {
        let body = bodyDistance(p)
        let tab = roundedBox(p - SIMD2(tabCenter, 0), tabHalfSize, radius)
        let h = max(blend - abs(body - tab), 0) / blend
        return min(body, tab) - h * h * blend * 0.25
    }

    private func roundedBox(_ p: SIMD2<Double>, _ extent: SIMD2<Double>, _ r: Double) -> Double {
        let q = simd_abs(p) - extent + r
        return simd_length(simd_max(q, .zero)) + min(max(q.x, q.y), 0) - r
    }

    /// The region sampled for the distance texture, including edge padding.
    public var fieldSize: SIMD2<Double> { SIMD2<Double>(size.width, size.height) + 8 * grip }

    /// Samples the body distance at texel centers for the Metal renderer.
    ///
    /// - Returns: Pixel dimensions and row-major half-float distances in points.
    public func distanceField() -> (width: Int, height: Int, values: [Float16]) {
        let extent = fieldSize
        let density = min(2, 1024 / max(extent.x, extent.y))
        let w = Int(ceil(extent.x * density)), h = Int(ceil(extent.y * density))
        let step = extent / SIMD2(Double(w), Double(h))
        var values = [Float16]()
        values.reserveCapacity(w * h)
        for y in 0..<h {
            for x in 0..<w {
                let p = (SIMD2(Double(x), Double(y)) + 0.5) * step - extent * 0.5
                values.append(Float16(bodyDistance(p)))
            }
        }
        return (w, h, values)
    }
}
