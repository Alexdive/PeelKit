import Accelerate

extension FilmSilhouette {
    /// Grow the mask with a disk so nearby details share a smooth, rounded edge.
    /// Only the temporary alpha mask changes. The original view stays untouched.
    static func expandContour(_ alpha: inout [UInt8], width: Int, height: Int,
                              radius: Int, cutoff: UInt8) -> Bool {
        let diameter = 2 * radius + 1
        // vImage dilation subtracts the kernel value from each source sample.
        let disk: [UInt8] = (0..<(diameter * diameter)).map { index in
            let x = index % diameter - radius, y = index / diameter - radius
            return x * x + y * y <= radius * radius ? 0 : 255
        }
        let side = vImagePixelCount(diameter)
        guard var grown = try? vImage_Buffer(width: width, height: height, bitsPerPixel: 8) else { return false }
        defer { grown.free() }

        return alpha.withUnsafeMutableBufferPointer { pixels in
            var mask = vImage_Buffer(data: pixels.baseAddress, height: vImagePixelCount(height),
                                     width: vImagePixelCount(width), rowBytes: width)
            guard vImageDilate_Planar8(&mask, &grown, 0, 0, disk, side, side, 0) == kvImageNoError else {
                return false
            }

            // The transparent border connects all exterior pixels. Mark them
            // with 1, then keep both the artwork and its enclosed holes solid.
            let binary: [UInt8] = (0...255).map { $0 < Int(cutoff) ? 0 : 255 }
            var filled = [UInt8](repeating: 255, count: 256)
            filled[1] = 0
            guard vImageTableLookUp_Planar8(&grown, &mask, binary, 0) == kvImageNoError,
                  vImageFloodFill_Planar8(&mask, nil, 0, 0, 1, 4, 0) == kvImageNoError,
                  vImageTableLookUp_Planar8(&mask, &grown, filled, 0) == kvImageNoError else { return false }

            // Smooth pixel steps before the existing subpixel contour walk.
            let kernel = UInt32(2 * max(1, radius / 2) + 1)
            return vImageTentConvolve_Planar8(&grown, &mask, nil, 0, 0, kernel, kernel,
                                               0, vImage_Flags(kvImageBackgroundColorFill)) == kvImageNoError
        }
    }
}
