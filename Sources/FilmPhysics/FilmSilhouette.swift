import CoreGraphics
import simd

/// Convert a small SwiftUI alpha mask to one closed contour in view coordinates.
/// The solver needs a single solid sheet. Ambiguous masks use the caller's fallback.
package enum FilmSilhouette {
    case capsule(CGRect)
    case path(CGPath)

    package static let maximumDimension: CGFloat = 512

    package static func trace(_ image: CGImage, size: CGSize, contourPadding: CGFloat = 0) -> FilmSilhouette? {
        guard image.width > 0, image.height > 0, max(image.width, image.height) <= Int(maximumDimension) + 1,
              size.width.isFinite, size.height.isFinite, min(size.width, size.height) > 0 else { return nil }
        let step = SIMD2(size.width / Double(image.width), size.height / Double(image.height))
        let padding = contourPadding.isFinite ? min(16, max(0, contourPadding)) : 0
        // Match the renderer's 2x cap and keep the dilation kernel bounded.
        let scale = min(2, 1 / max(step.x, step.y))
        let paddingPixels = padding > 0 ? max(1, Int((padding * scale).rounded())) : 0
        // Keep an empty perimeter even when the artwork touches every edge.
        let border = paddingPixels > 0 ? paddingPixels + 2 : 0
        let width = image.width + 2 * border, height = image.height + 2 * border
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return nil }
        // Normalize RGBA layout, regardless of the renderer's color format.
        context.draw(image, in: CGRect(x: border, y: border, width: image.width, height: image.height))
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        var alpha = withExtendedLifetime(context) {
            (0..<(width * height)).map { pixels[4 * $0 + 3] }
        }
        // Use the upper quartile of visible alpha to estimate the face opacity.
        // A small opaque title on translucent fill shouldn't set the threshold.
        var histogram = [Int](repeating: 0, count: 256)
        for value in alpha { histogram[Int(value)] += 1 }
        let visible = alpha.count - histogram[0]
        guard visible > 0 else { return nil }
        var opacity = 255, total = histogram[255]
        while total * 4 < visible {
            opacity -= 1
            total += histogram[opacity]
        }
        if paddingPixels > 0 {
            guard expandContour(&alpha, width: width, height: height, radius: paddingPixels,
                                cutoff: UInt8((opacity + 1) / 2)) else { return nil }
            opacity = 255
        }
        let threshold = Double(opacity) * 0.5
        let cutoff = UInt8(threshold.rounded(.up))
        guard let first = alpha.firstIndex(where: { $0 >= cutoff }) else { return nil }
        let count = paddingPixels > 0 ? alpha.count { $0 >= cutoff } : histogram[Int(cutoff)...].reduce(0, +)
        if count == alpha.count {
            return .path(CGPath(rect: CGRect(origin: .zero, size: size), transform: nil))
        }

        func sample(_ x: Int, _ y: Int) -> UInt8 {
            guard x >= 0, y >= 0, x < width, y < height else { return 0 }
            return alpha[y * width + x]
        }

        // Walk the pixel boundary clockwise, with filled pixels on the right.
        // Interpolate across each edge to recover the antialiased subpixel curve.
        let startX = first % width, startY = first / width
        var x = startX, y = startY, area = 0
        let origin = SIMD2<Double>(repeating: Double(border))
        var points: [SIMD2<Double>] = []
        repeat {
            guard points.count < 8 * (width + height) else { return nil }
            let nw = sample(x - 1, y - 1), ne = sample(x, y - 1)
            let sw = sample(x - 1, y), se = sample(x, y)
            let dx: Int, dy: Int
            let inside: UInt8, outside: UInt8
            if se >= cutoff && ne < cutoff {
                (dx, dy, inside, outside) = (1, 0, se, ne)
            } else if sw >= cutoff && se < cutoff {
                (dx, dy, inside, outside) = (0, 1, sw, se)
            } else if nw >= cutoff && sw < cutoff {
                (dx, dy, inside, outside) = (-1, 0, nw, sw)
            } else if ne >= cutoff && nw < cutoff {
                (dx, dy, inside, outside) = (0, -1, ne, nw)
            } else {
                return nil
            }
            let shift = (threshold - Double(outside)) / Double(inside - outside) - 0.5
            let midpoint = SIMD2(Double(x) + 0.5 * Double(dx), Double(y) + 0.5 * Double(dy))
            points.append((midpoint - origin + shift * SIMD2(Double(-dy), Double(dx))) * step)
            area += x * dy
            x += dx
            y += dy
        } while x != startX || y != startY

        // A second island or a hole means the enclosed area and ink disagree.
        guard area == count, points.count >= 4 else { return nil }
        let lo = points.reduce(points[0], simd_min)
        let hi = points.reduce(points[0], simd_max)
        let extent = hi - lo
        guard min(extent.x, extent.y) >= 12,
              Double(count) * step.x * step.y > 0.25 * extent.x * extent.y else { return nil }

        // Keep the exact distance function (and original peel behavior) for
        // circles and capsules, including faces inset within larger views.
        let center = (lo + hi) * 0.5
        let radius = min(extent.x, extent.y) * 0.5
        let spine = extent * 0.5 - radius
        let pixel = max(step.x, step.y)
        if points.allSatisfy({
            let distance = simd_length(simd_max(simd_abs($0 - center) - spine, .zero))
            return abs(distance - radius) <= pixel
        }) {
            return .capsule(CGRect(x: lo.x, y: lo.y, width: extent.x, height: extent.y))
        }

        points.append(points[0])
        guard let vertices = simplified(points, tolerance: max(0.2, pixel * 0.5)) else { return nil }
        let path = CGMutablePath()
        path.addLines(between: vertices)
        path.closeSubpath()
        return .path(path)
    }

    /// Douglas–Peucker keeps long edges straight and bounds the cost of
    /// sampling the signed distance field for very detailed artwork.
    private static func simplified(_ points: [SIMD2<Double>], tolerance: Double) -> [CGPoint]? {
        var vertices = [CGPoint]()
        var pending = [(0, points.count - 1)]
        while let (start, end) = pending.popLast() {
            guard vertices.count + pending.count < 192 else { return nil }
            let a = points[start], delta = points[end] - a
            let lengthSquared = max(simd_length_squared(delta), .ulpOfOne)
            var farthest = start, error = tolerance * tolerance
            for i in (start + 1)..<end {
                let p = points[i] - a
                let t = min(1, max(0, simd_dot(p, delta) / lengthSquared))
                let squared = simd_length_squared(p - t * delta)
                if squared > error { farthest = i; error = squared }
            }
            if farthest == start {
                vertices.append(CGPoint(x: a.x, y: a.y))
            } else {
                pending.append((farthest, end))
                pending.append((start, farthest))
            }
        }
        return vertices.count >= 3 ? vertices : nil
    }
}
