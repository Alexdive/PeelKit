import FilmPhysics
import MetalKit

/// One transparent draw surface. Shadow passes use a single channel at one
/// texel per point, equivalent to the reference's half-resolution 2x canvas.
@MainActor
final class FilmRenderer {
    enum SetupError: Error {
        case missingResource, missingFunction(String), missingQueue
    }

    private struct Vertex {
        let point: SIMD4<Float>
        let normal: SIMD4<Float>
        let rest: SIMD2<Float>
    }

    private struct Uniforms {
        let viewBody: SIMD4<Float>
        let tab: SIMD4<Float>
        let finish: SIMD4<Float>
        let tint: SIMD4<Float>
        let stamp: SIMD4<Float>
        let tilt: SIMD2<Float>
        let cellSize: Float

        @MainActor init(size: CGSize, sheet: Sheet) {
            let shape = sheet.film.shape
            viewBody = SIMD4(Float(size.width), Float(size.height),
                             Float(shape.fieldSize.x), Float(shape.fieldSize.y))
            tab = SIMD4(Float(shape.tabCenter), Float(shape.tabHalfSize.x),
                        Float(shape.tabHalfSize.y), Float(shape.radius))
            finish = SIMD4(Float(shape.blend), Float(shape.unit), Float(shape.grip), sheet.fade)
            tint = sheet.tint
            let scale = sheet.hologram?.uvScale ?? .zero
            let center = sheet.hologram?.center ?? .zero
            stamp = SIMD4(scale.x, scale.y, center.x, center.y)
            tilt = sheet.tilt
            cellSize = sheet.hologram?.cellSize ?? 0
        }
    }

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let plastic: MTLRenderPipelineState
    private let shadow: MTLRenderPipelineState
    private let blur: MTLRenderPipelineState
    private let composite: MTLRenderPipelineState
    private var masks = [MTLTexture]()

    @MainActor
    final class Sheet {
        let film: Film
        var fade: Float
        var tint = SIMD4<Float>.zero
        var tilt = SIMD2<Float>.zero
        private var hologramImage: UIImage?
        private var hologramFrame: CGRect?
        private var hologramLayout = PeelConfiguration.HologramLayout.single
        private(set) var hologram: FilmHologram?
        fileprivate var field: MTLTexture?
        fileprivate var streams = [(vertices: MTLBuffer, indices: MTLBuffer)]()

        init(film: Film, fade: Float) {
            self.film = film
            self.fade = fade
        }

        func setHologram(_ image: UIImage?, frame: CGRect?, layout: PeelConfiguration.HologramLayout,
                         device: MTLDevice) {
            guard image !== hologramImage || frame != hologramFrame || layout != hologramLayout else { return }
            let mask = image === hologramImage ? hologram?.mask : nil
            hologramImage = image
            hologramFrame = frame
            hologramLayout = layout
            hologram = image.flatMap {
                FilmHologram(image: $0, frame: frame, layout: layout, shape: film.shape,
                             device: device, reusing: mask)
            }
        }
    }

    private let available = DispatchSemaphore(value: 3)
    private var slot = 0

    init(device: MTLDevice) throws {
        self.device = device
        guard let queue = device.makeCommandQueue() else { throw SetupError.missingQueue }
        self.queue = queue
        // Film.metal is copied as source. No offline Metal toolchain is required.
        guard let url = Bundle.module.url(forResource: "Film", withExtension: "metal", subdirectory: "Shaders") else {
            throw SetupError.missingResource
        }
        let source = try String(contentsOf: url, encoding: .utf8)
        let library = try device.makeLibrary(source: source, options: nil)
        func pipeline(_ vertex: String, _ fragment: String, _ format: MTLPixelFormat,
                      blend: Bool) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = fragment
            guard let vs = library.makeFunction(name: vertex) else { throw SetupError.missingFunction(vertex) }
            guard let fs = library.makeFunction(name: fragment) else { throw SetupError.missingFunction(fragment) }
            descriptor.vertexFunction = vs
            descriptor.fragmentFunction = fs
            let color = descriptor.colorAttachments[0]!
            color.pixelFormat = format
            color.isBlendingEnabled = blend
            color.sourceRGBBlendFactor = .one
            color.sourceAlphaBlendFactor = .one
            color.destinationRGBBlendFactor = .oneMinusSourceAlpha
            color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        plastic = try pipeline("filmVertex", "plastic", .bgra8Unorm, blend: true)
        shadow = try pipeline("shadowVertex", "shadowMask", .r8Unorm, blend: true)
        blur = try pipeline("screenVertex", "blurMask", .r8Unorm, blend: false)
        composite = try pipeline("screenVertex", "shadowColor", .bgra8Unorm, blend: false)
    }

    private func prepare(size: CGSize, sheets: [Sheet]) -> Bool {
        let width = Int(size.width.rounded()), height = Int(size.height.rounded())
        guard width > 0, height > 0 else { return false }
        if masks.count != 2 || masks[0].width != width || masks[0].height != height {
            let description = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r8Unorm, width: width, height: height, mipmapped: false
            )
            description.usage = [.renderTarget, .shaderRead]
            description.storageMode = .private
            masks = (0..<2).compactMap { _ in device.makeTexture(descriptor: description) }
            guard masks.count == 2 else { return false }
        }
        return sheets.allSatisfy { prepareBuffers(for: $0) }
    }

    private func prepareBuffers(for sheet: Sheet) -> Bool {
        let film = sheet.film
        if sheet.field == nil {
            let map = film.shape.distanceField()
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .r16Float, width: map.width, height: map.height, mipmapped: false
            )
            descriptor.usage = .shaderRead
            descriptor.storageMode = .shared
            guard let texture = device.makeTexture(descriptor: descriptor) else { return false }
            map.values.withUnsafeBytes { bytes in
                texture.replace(region: MTLRegionMake2D(0, 0, map.width, map.height), mipmapLevel: 0,
                                withBytes: bytes.baseAddress!, bytesPerRow: map.width * MemoryLayout<Float16>.stride)
            }
            sheet.field = texture
        }
        let vertexSize = MemoryLayout<Vertex>.stride * film.positions.count
        let indexSize = MemoryLayout<UInt16>.stride * 3 * film.triangles.count
        if sheet.streams.count != 3 || sheet.streams[0].vertices.length < vertexSize || sheet.streams[0].indices.length < indexSize {
            sheet.streams.removeAll()
            for _ in 0..<3 {
                guard let v = device.makeBuffer(length: vertexSize, options: .storageModeShared),
                      let i = device.makeBuffer(length: indexSize, options: .storageModeShared) else { return false }
                sheet.streams.append((v, i))
            }
        }
        return true
    }

    private func upload(_ film: Film, vertices: MTLBuffer, indices: MTLBuffer) {
        let p = film.positions, n = film.normals, adhesion = film.pressure, rest = film.rest
        let output = vertices.contents().bindMemory(to: Vertex.self, capacity: p.count)
        for i in p.indices {
            output[i] = Vertex(point: SIMD4(SIMD3<Float>(p[i]), adhesion[i]),
                               normal: SIMD4(n[i], 0), rest: SIMD2<Float>(rest[i]))
        }
        let faces = film.triangles
        let destination = indices.contents().bindMemory(to: UInt16.self, capacity: faces.count * 3)
        // Back to front with no depth writes. The adhesive side remains visible
        // through the outer layer even when the material folds over itself.
        let depth = faces.map { a, b, c in p[a].z + p[b].z + p[c].z }
        let sorted = faces.indices.sorted { depth[$0] < depth[$1] }
        for (i, index) in sorted.enumerated() {
            let (a, b, c) = faces[index]
            destination[3 * i] = UInt16(a)
            destination[3 * i + 1] = UInt16(b)
            destination[3 * i + 2] = UInt16(c)
        }
    }

    /// Returns false when the drawable or an upload buffer is temporarily busy.
    func draw(_ sheets: [Sheet], in view: MTKView) -> Bool {
        let size = view.bounds.size
        guard prepare(size: size, sheets: sheets),
              let commands = queue.makeCommandBuffer(),
              available.wait(timeout: .now()) == .success else { return false }
        var committed = false
        defer { if !committed { available.signal() } }


        for sheet in sheets {
            let buffers = sheet.streams[slot]
            upload(sheet.film, vertices: buffers.vertices, indices: buffers.indices)
        }
        func surface(_ encoder: MTLRenderCommandEncoder, _ pipeline: MTLRenderPipelineState) {
            encoder.setRenderPipelineState(pipeline)
            encoder.setCullMode(.none)
            for sheet in sheets {
                let buffers = sheet.streams[slot]
                var uniforms = Uniforms(size: size, sheet: sheet)
                encoder.setVertexBuffer(buffers.vertices, offset: 0, index: 0)
                encoder.setFragmentTexture(sheet.field, index: 1)
                // Metal requires a valid binding even when the stamp branch is off.
                if pipeline === plastic {
                    encoder.setFragmentTexture(sheet.hologram?.mask ?? sheet.field, index: 2)
                }
                encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: sheet.film.triangles.count * 3,
                                              indexType: .uint16, indexBuffer: buffers.indices, indexBufferOffset: 0)
            }
        }
        func renderToMask(_ index: Int, clear: Bool = false) -> MTLRenderCommandEncoder? {
            let pass = MTLRenderPassDescriptor()
            let color = pass.colorAttachments[0]!
            color.texture = masks[index]
            color.loadAction = clear ? .clear : .dontCare
            color.clearColor = MTLClearColorMake(0, 0, 0, 0)
            color.storeAction = .store
            return commands.makeRenderCommandEncoder(descriptor: pass)
        }
        guard let mask = renderToMask(0, clear: true) else { return false }
        surface(mask, shadow)
        mask.endEncoding()

        for pass in 0..<4 {
            let from = masks[pass % 2]
            guard let encoder = renderToMask((pass + 1) % 2) else { return false }
            let reach: Float = pass < 2 ? 1 : 2
            var step = pass.isMultiple(of: 2)
                ? SIMD2(reach / Float(from.width), 0)
                : SIMD2(0, reach / Float(from.height))
            encoder.setRenderPipelineState(blur)
            encoder.setFragmentTexture(from, index: 0)
            encoder.setFragmentBytes(&step, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }

        guard let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return false }
        encoder.setRenderPipelineState(composite)
        encoder.setFragmentTexture(masks[0], index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        surface(encoder, plastic)
        encoder.endEncoding()
        commands.present(drawable)
        commands.addCompletedHandler { [available] _ in available.signal() }
        slot = (slot + 1) % 3
        committed = true
        commands.commit()
        return true
    }
}
