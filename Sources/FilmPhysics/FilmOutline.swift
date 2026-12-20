import CoreGraphics
import simd

/// A closed outline in material coordinates. Distances are negative inside.
/// The same function cuts the mesh, tests touches, and bakes Metal's texture.
struct FilmOutline: Sendable, Equatable {
    private struct Edge: Sendable, Equatable {
        let start, end, delta: SIMD2<Double>
        let inverseSquare: Double

        init(_ a: SIMD2<Double>, _ b: SIMD2<Double>) {
            start = a
            end = b
            delta = b - a
            inverseSquare = 1 / simd_length_squared(delta)
        }
    }

    private let edges: [Edge]

    init?(path: CGPath, tab: FilmShape.Tab) {
        let bounds = path.boundingBoxOfPath
        let side = tab == .left ? -1.0 : 1.0
        var first = SIMD2<Double>.zero
        var last = first
        var segments = [Edge]()
        func line(to p: SIMD2<Double>) {
            if last != p { segments.append(Edge(last, p)) }
            last = p
        }

        path.flattened(threshold: 0.08).applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint, .addLineToPoint:
                let p = element.pointee.points[0]
                let local = SIMD2((p.x - bounds.midX) * side, p.y - bounds.midY)
                if element.pointee.type == .moveToPoint {
                    line(to: first)
                    first = local
                    last = local
                } else {
                    line(to: local)
                }
            case .closeSubpath:
                line(to: first)
            default:
                break // Curves were flattened above.
            }
        }
        line(to: first)
        guard segments.count >= 3 else { return nil }
        edges = segments
    }

    func distance(_ p: SIMD2<Double>) -> Double {
        var nearest = Double.infinity
        var winding = 0
        for edge in edges {
            let fromStart = p - edge.start
            let t = min(1, max(0, simd_dot(fromStart, edge.delta) * edge.inverseSquare))
            nearest = min(nearest, simd_length_squared(fromStart - edge.delta * t))
            if (edge.start.y > p.y) != (edge.end.y > p.y) {
                let cross = edge.delta.x * fromStart.y - edge.delta.y * fromStart.x
                if edge.delta.y > 0, cross > 0 { winding += 1 }
                if edge.delta.y < 0, cross < 0 { winding -= 1 }
            }
        }
        return winding == 0 ? nearest.squareRoot() : -nearest.squareRoot()
    }
}
