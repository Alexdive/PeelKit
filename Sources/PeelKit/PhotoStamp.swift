import CoreImage
import ImageIO
import UIKit
import Vision

/// Prepare Photos or file data for a foil stamp, entirely on device.
/// Keep a single instance if the user can pick several images in a row.
public actor PhotoStamp {
    public enum Failure: Error {
        /// The image could not be decoded.
        case unreadable
        /// The photo did not yield a usable foreground mask.
        case noSubject
    }

    public init() {}

    /// Preserve existing transparency or use Vision to cut out all detected
    /// subjects. Throws when there is no usable silhouette, so callers can
    /// retain the previous stamp instead of drawing an opaque rectangle.
    public func cutout(from data: Data) throws -> UIImage {
        try Task.checkCancellation()
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1280
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw Failure.unreadable
        }
        if Self.hasSilhouette(image) { return UIImage(cgImage: image) }

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])
        try Task.checkCancellation()
        guard let result = request.results?.first, !result.allInstances.isEmpty else { throw Failure.noSubject }
        let buffer = try result.generateMaskedImage(ofInstances: result.allInstances, from: handler,
                                                    croppedToInstancesExtent: true)
        let subject = CIImage(cvPixelBuffer: buffer)
        guard let output = CIContext().createCGImage(subject, from: subject.extent),
              Self.hasSilhouette(output) else { throw Failure.noSubject }
        try Task.checkCancellation()
        return UIImage(cgImage: output)
    }

    /// A JPEG decoded into RGBA may still be fully opaque. Inspect actual
    /// coverage rather than relying on the image's declared alpha format.
    static func hasSilhouette(_ image: CGImage) -> Bool {
        var coverage = [UInt8](repeating: 0, count: 64 * 64 * 4)
        coverage.withUnsafeMutableBytes { bytes in
            guard let mask = CGContext(data: bytes.baseAddress, width: 64, height: 64, bitsPerComponent: 8,
                                       bytesPerRow: 256, space: CGColorSpaceCreateDeviceRGB(),
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            mask.draw(image, in: CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        let alpha = stride(from: 3, to: coverage.count, by: 4).map { coverage[$0] }
        return alpha.contains { $0 < 32 } && alpha.contains { $0 > 64 }
    }
}
