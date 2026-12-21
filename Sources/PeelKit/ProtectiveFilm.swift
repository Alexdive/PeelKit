import SwiftUI

public extension View {
    /// Adds an interactive sheet that follows this view's visible outline.
    ///
    /// Apply the modifier after sizing and styling the face, before an outer
    /// press scale. Leave room beside the view for the tab. Taps on attached
    /// material pass through to the underlying view.
    ///
    /// ```swift
    /// Text("Peel here")
    ///     .padding()
    ///     .background(.blue, in: Capsule())
    ///     .protectiveFilm()
    /// ```
    ///
    /// A changed outline fits a fresh sheet automatically. With the same
    /// outline, a new label or a change of position preserves a partial peel.
    /// For content that cannot render offscreen, supply an explicit shape in
    /// ``PeelConfiguration``.
    ///
    /// - Parameter config: The settings for this sheet. Defaults to automatic
    ///   fitting, a right tab, haptics and an on-screen landing.
    /// - Returns: The original view with a peelable overlay when enabled.
    func protectiveFilm(config: PeelConfiguration = .init()) -> some View {
        background {
            if config.isEnabled {
                GeometryReader { geometry in
                    FilmMarker(source: self, config: config, size: geometry.size,
                               placement: geometry.frame(in: .global))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    /// Clips the view and fits the film to the same shape in one call.
    ///
    /// This skips automatic sampling. The clip stays in place when film is
    /// disabled. Use `config.shape` with the other overload to change only the film.
    ///
    /// ```swift
    /// Image("portrait")
    ///     .resizable()
    ///     .scaledToFill()
    ///     .frame(width: 96, height: 96)
    ///     .protectiveFilm(clipping: Circle())
    /// ```
    ///
    /// - Parameters:
    ///   - shape: The clip and film outline. Takes precedence over `config.shape`.
    ///   - config: The settings for the grip, drop behavior and feedback.
    /// - Returns: The clipped view with a peelable overlay when enabled.
    func protectiveFilm(clipping shape: some Shape, config: PeelConfiguration = .init()) -> some View {
        var fitted = config
        fitted.shape = AnyShape(shape)
        return clipShape(shape).protectiveFilm(config: fitted)
    }
}

private struct FilmMarker<Source: View>: UIViewRepresentable {
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let source: Source
    let config: PeelConfiguration
    let size: CGSize
    // Observe movement while Metal is asleep. The anchor converts to its
    // actual UIKit host after layout, independent of the sampled outline.
    let placement: CGRect

    func makeCoordinator() -> OutlineObserver<Source> { OutlineObserver() }
    func makeUIView(context: Context) -> FilmAnchor { FilmAnchor(frame: .zero) }

    func updateUIView(_ view: FilmAnchor, context: Context) {
        let active = phase == .active && !placement.isEmpty
        view.configure(config: config, active: active, reduceMotion: reduceMotion,
                       environment: context.environment)
        if let shape = config.shape {
            context.coordinator.cancel()
            view.fit(shape.path(in: CGRect(origin: .zero, size: size)).cgPath)
        } else if active {
            context.coordinator.update(source: source, size: size, environment: context.environment,
                                       contourPadding: config.contourPadding) { [weak view] path in
                view?.fit(path)
            }
        } else {
            context.coordinator.cancel()
        }
    }

    static func dismantleUIView(_ view: FilmAnchor, coordinator: OutlineObserver<Source>) {
        coordinator.cancel()
        view.detach()
    }
}
