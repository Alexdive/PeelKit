import FilmPhysics
import Metal
import UIKit

/// A single-channel stamp in the sheet's undeformed coordinates.
@MainActor
struct FilmHologram {
    let mask: MTLTexture
    let uvScale: SIMD2<Float>
    let center: SIMD2<Float>
    let spacing: Float

    init?(image: UIImage, frame: CGRect?, layout: PeelConfiguration.HologramLayout = .single,
          shape: FilmShape, device: MTLDevice, reusing cachedMask: MTLTexture? = nil) {
        let size = image.size
        guard size.width.isFinite, size.height.isFinite, min(size.width, size.height) > 0 else { return nil }

        let body = CGRect(origin: .zero, size: shape.size)
        let box: CGRect
        switch layout {
        case .single:
            spacing = 0
            box = frame ?? body.insetBy(dx: body.width * 0.15, dy: body.height * 0.15)
        case .checkerboard(let stampSize, let spacing):
            let pitch = spacing.isFinite ? min(512, max(16, spacing)) : 48
            self.spacing = Float(pitch)
            let edge = min(pitch, max(1, stampSize.isFinite ? stampSize : 18))
            box = CGRect(x: body.midX - edge / 2, y: body.midY - edge / 2, width: edge, height: edge)
        }
        guard !box.isEmpty, box.intersects(body), box.midX.isFinite, box.midY.isFinite,
              box.width.isFinite, box.height.isFinite else { return nil }

        // Material x points toward the tab. Mirror both the stamp's location
        // and its sampling direction so left-hand grips keep logos readable.
        let direction: Float = shape.tab == .left ? -1 : 1
        center = SIMD2(direction * Float(box.midX - body.midX), Float(box.midY - body.midY))
        let scale = min(box.width / size.width, box.height / size.height)
        let stampSize = SIMD2(Float(size.width * scale), Float(size.height * scale))
        guard stampSize.min() > 0, stampSize.max().isFinite else { return nil }
        uvScale = SIMD2(direction, 1) / stampSize

        // A layout change only alters sampling coordinates. Keep the original
        // mask sharp enough to switch from small tiles back to one large logo.
        if let cachedMask {
            mask = cachedMask
            return
        }
        let bodyScale = min(body.width / size.width, body.height / size.height)
        let pixels = min(512 / max(size.width, size.height), bodyScale * 3)
        let width = max(1, Int(ceil(size.width * pixels)))
        let height = max(1, Int(ceil(size.height * pixels)))
        guard let texture = FilmTexture.make(image, width: width, height: height, alphaOnly: true, device: device) else {
            return nil
        }
        mask = texture
    }
}

/// Cache prints by image identity. Like foil masks, they are rasterized just
/// once and keep their original orientation when the sheet bends.
@MainActor
final class FilmTexture {
    private var source: UIImage?
    private(set) var texture: MTLTexture?
    private(set) var aspect: Float = 1

    func update(_ image: UIImage?, device: MTLDevice) {
        guard image !== source else { return }
        source = image
        texture = nil
        guard let image else { return }
        let size = image.size
        guard min(size.width, size.height) > 0, size.width.isFinite, size.height.isFinite else { return }
        aspect = Float(size.width / size.height)
        let density = min(3, 1024 / max(size.width, size.height))
        texture = Self.make(image, width: max(1, Int(ceil(size.width * density))),
                            height: max(1, Int(ceil(size.height * density))), alphaOnly: false, device: device)
    }

    static func make(_ image: UIImage, width: Int, height: Int,
                     alphaOnly: Bool, device: MTLDevice) -> MTLTexture? {
        guard let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return nil }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .high
        UIGraphicsPushContext(context)
        image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        UIGraphicsPopContext()
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: alphaOnly ? .r8Unorm : .rgba8Unorm, width: width, height: height, mipmapped: false
        )
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        let region = MTLRegionMake2D(0, 0, width, height)
        defer { withExtendedLifetime(context) {} }
        if alphaOnly {
            let rgba = data.assumingMemoryBound(to: UInt8.self)
            let alpha = (0..<(width * height)).map { rgba[4 * $0 + 3] }
            guard alpha.contains(where: { $0 > 0 }) else { return nil }
            texture.replace(region: region, mipmapLevel: 0, withBytes: alpha, bytesPerRow: width)
        } else {
            texture.replace(region: region, mipmapLevel: 0, withBytes: data, bytesPerRow: context.bytesPerRow)
        }
        return texture
    }
}
