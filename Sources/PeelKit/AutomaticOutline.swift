import Combine
import FilmPhysics
import SwiftUI

/// Keep one offscreen SwiftUI tree per automatic film. Updating its root
/// catches new view values. Its publisher also catches changes to observed
/// dependencies inside that tree, even when the layout size stays constant.
@MainActor
final class OutlineObserver<Source: View> {
    struct Face: View {
        let source: Source
        let size: CGSize
        let environment: EnvironmentValues

        var body: some View {
            source.frame(width: size.width, height: size.height)
                .environment(\.self, environment)
        }
    }

    private var renderer: ImageRenderer<Face>?
    private var subscription: AnyCancellable?
    private var pending: Task<Void, Never>?
    private var contourPadding: CGFloat = 0
    private var apply: ((CGPath) -> Void)?

    func update(source: Source, size: CGSize, environment: EnvironmentValues, contourPadding: CGFloat = 0,
                apply: @escaping (CGPath) -> Void) {
        guard size.width.isFinite, size.height.isFinite, min(size.width, size.height) >= 12 else {
            cancel()
            apply(CGMutablePath())
            return
        }
        self.contourPadding = contourPadding
        let face = Face(source: source, size: size, environment: environment)
        if let renderer, renderer.content.size == size {
            self.apply = apply
            renderer.content = face
            schedule()
            return
        }

        cancel()
        self.apply = apply
        let renderer = Self.makeRenderer(for: face)
        self.renderer = renderer
        subscription = renderer.objectWillChange.sink { [weak self] in self?.schedule() }
        schedule(immediately: true)
    }

    static func makeRenderer(for face: Face) -> ImageRenderer<Face> {
        let renderer = ImageRenderer(content: face)
        renderer.proposedSize = ProposedViewSize(face.size)
        renderer.scale = min(2, FilmSilhouette.maximumDimension / max(face.size.width, face.size.height))
        return renderer
    }

    func cancel() {
        pending?.cancel()
        pending = nil
        subscription = nil
        renderer = nil
        apply = nil
    }

    // Coalesce bursts (animations, scrolling) and always sample the latest
    // value. With no incoming changes there is no timer or display link.
    private func schedule(immediately: Bool = false) {
        guard pending == nil else { return }
        pending = Task { @MainActor [weak self] in
            if !immediately { try? await Task.sleep(for: .milliseconds(100)) }
            guard !Task.isCancelled, let self, let renderer = self.renderer else { return }
            let path = AutomaticOutline.path(from: renderer.cgImage, size: renderer.content.size,
                                             contourPadding: self.contourPadding)
            self.apply?(path)
            self.pending = nil
        }
    }
}

enum AutomaticOutline {
    static func path(from image: CGImage?, size: CGSize, contourPadding: CGFloat = 0) -> CGPath {
        guard let image, let outline = FilmSilhouette.trace(image, size: size, contourPadding: contourPadding) else {
            return CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
        }
        switch outline {
        case .capsule(let box):
            return Capsule(style: .circular).path(in: box).cgPath
        case .path(let path):
            return path
        }
    }

    /// Sampling a shadow or antialiased edge can move the contour a fraction
    /// of a point. Only recut when the difference leaves that narrow band.
    static func matches(_ next: CGPath, previous: CGPath) -> Bool {
        if next == previous { return true }
        if next.isEmpty || previous.isEmpty { return false }
        let band = previous.copy(strokingWithWidth: 1.5, lineCap: .round, lineJoin: .round, miterLimit: 1)
        return previous.symmetricDifference(next).subtracting(band).isEmpty
    }
}
