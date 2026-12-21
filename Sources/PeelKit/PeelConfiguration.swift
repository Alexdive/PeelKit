import FilmPhysics
import SwiftUI
import UIKit

/// Controls the outline, interaction and lifetime of one sheet of protective film.
///
/// All settings are optional. By default the sheet follows the visible SwiftUI
/// face, has a right-hand tab and stays available to pick up after it lands.
///
/// ```swift
/// let film = PeelConfiguration(tab: .left, dropBehavior: .fallOffscreen)
/// ```
public struct PeelConfiguration {
    /// How the foil artwork is arranged on the film.
    public enum HologramLayout: Equatable, Sendable {
        /// Fit one copy into the hologram frame.
        case single

        /// Repeat the stamp in staggered rows, leaving the tab clear.
        ///
        /// - Parameters:
        ///   - stampSize: Longest side of the aspect-fitted image in points, including
        ///     transparent margins. Limited to 1 point through the spacing. Defaults
        ///     to 18 points for nonfinite input.
        ///   - spacing: Center-to-center distance in points between stamps in the
        ///     same row. Adjacent rows shift by half this distance. Limited to
        ///     16...512 points, with 48 points for nonfinite input.
        case checkerboard(stampSize: CGFloat, spacing: CGFloat)

        /// Repeat stamps at the original proportions. The longest side fills 76%
        /// of a cell and same-row centers are two cells apart. The cell side is
        /// limited to 8...256 points and defaults to 24.
        public static func checkerboard(cellSize: CGFloat = 24) -> Self {
            let cell = cellSize.isFinite ? min(256, max(8, cellSize)) : 24
            return .checkerboard(stampSize: cell * 0.76, spacing: cell * 2)
        }
    }

    /// The physical side of the face where the user starts peeling.
    ///
    /// These positions stay fixed when the layout direction changes.
    public enum Tab: Sendable {
        /// Place the grip at the left edge.
        case left
        /// Place the grip at the right edge.
        case right
    }

    /// How a fully detached sheet behaves after the user lets go.
    ///
    /// Use `.keepOnScreen` to allow pickup or `.fallOffscreen` to discard it.
    public typealias DropBehavior = Film.DropBehavior

    /// The film outline in the view's local bounds, or `nil` for automatic fitting.
    ///
    /// An explicit shape skips offscreen rendering and leaves the view's own
    /// clipping unchanged. The `clipping:` overload overrides this property.
    public var shape: AnyShape?

    /// Expands the automatic outline in points to fit a single sheet around artwork.
    ///
    /// A positive value fills enclosed holes and joins nearby details across
    /// gaps smaller than roughly twice the padding. It can extend the film
    /// beyond the view without changing its layout or clipping the artwork.
    /// Values above 16 use 16 points. Zero (the default), negative and
    /// nonfinite values keep standard fitting. An explicit shape takes priority.
    public var contourPadding: CGFloat

    /// A translucent dye for the film. The default, `.clear`, keeps the original finish.
    ///
    /// Use a SwiftUI color's opacity to adjust its strength. Even at full strength
    /// the view shows through. Changing the tint preserves the current peel.
    public var tint: Color

    /// An optional image whose alpha channel shapes a holographic foil stamp.
    ///
    /// Use a transparent logo or cutout. The stamp ignores the image's colors,
    /// follows the sheet's folds and comes off with it. Opaque images make
    /// rectangular stamps. Pass `nil` to remove the stamp without resetting the film.
    public var hologramImage: UIImage?

    /// Optional aspect-fit box for the stamp, in points from the top-left of
    /// the fitted film body, excluding the tab. By default the stamp fits in
    /// the central 70% of the body. Checkerboard layout ignores this frame.
    public var hologramFrame: CGRect?

    /// Draw one stamp or repeat the same image in a checkerboard pattern.
    /// Changing the layout preserves the current peel.
    public var hologramLayout: HologramLayout

    /// The film's optical finish and flexibility. Defaults to clear plastic.
    public var material: Material

    /// Additional optical, tactile and physical effects. All are off by default.
    public var effects: Effects

    /// How to render the front hologram image.
    public var stampStyle: StampStyle

    /// Full-color print fitted to the reverse side. Visible when the film turns over.
    public var backImage: UIImage?

    /// Artwork on the grip in place of the ridges. Use a small icon with clear margins.
    public var tabImage: UIImage?

    /// Cover the fitted body with an image that disappears where adhesive releases.
    /// Supply the covered version here and put the revealed content in the SwiftUI view.
    public var coverImage: UIImage?

    /// Fraction of initially bonded vertices now released, from zero to one.
    /// Delivered at most once per frame. Smoothing the sheet down can decrease this value.
    public var onPeelProgress: (@MainActor (Double) -> Void)?

    /// The pull tab's side. The default is `.right`.
    public var tab: Tab

    /// How the sheet falls. The default is `.keepOnScreen`.
    ///
    /// Switching to `.fallOffscreen` also releases a sheet resting at the bottom.
    /// Changing this setting after removal cannot bring that sheet back.
    public var dropBehavior: DropBehavior

    /// Whether to install the overlay. Defaults to `true`.
    ///
    /// Disabling discards the sheet. Re-enabling fits a fresh one.
    public var isEnabled: Bool

    /// Whether to request tactile feedback as the user peels. Defaults to `true`.
    public var haptics: Bool

    /// Lets motion swing a released flap and shift reflections on foil and air pockets.
    ///
    /// Defaults to `false`. Add `NSMotionUsageDescription` to the host app's
    /// Info.plist. If Reduce Motion is on or motion data is unavailable,
    /// the flap keeps its usual downward gravity. With a ``hologramImage``, tilt
    /// also shifts the foil colors after the sheet detaches, even at rest.
    /// Changing this flag preserves the current peel. Motion never drives a drag or drop.
    public var respondsToDeviceMotion: Bool

    /// Change this value to replace the sheet on an unchanged face. Defaults to `0`.
    ///
    /// Keep it stable across ordinary view updates. A changed outline already
    /// triggers a refit, including when the layout size stays the same.
    public var resetID: Int

    /// Receives this sheet's initial status and subsequent status changes on the main actor.
    ///
    /// Duplicate states are suppressed, even across a manual reset. To
    /// detect complete detachment while the user is still holding the film,
    /// watch for ``PeelStatus/held``. A released, fully detached sheet reports ``PeelStatus/loose``.
    public var onStatusChange: (@MainActor (PeelStatus) -> Void)?

    /// Creates settings for a single application of the film modifier.
    ///
    /// - Parameters:
    ///   - shape: A film-only outline. Leave it `nil` to follow visible content.
    ///   - contourPadding: Extra space in points around automatically fitted artwork.
    ///   - tint: A translucent film color. Use opacity to vary its strength.
    ///   - hologramImage: An optional alpha mask for an iridescent stamp on the film.
    ///   - hologramFrame: Optional stamp placement in the fitted film body's local points.
    ///   - hologramLayout: A single stamp (default) or alternating copies across the film.
    ///   - material: Optical finish and flexibility of the film.
    ///   - effects: Independent features such as glitter, bubbles or sound.
    ///   - stampStyle: Rainbow, angle-dependent or embossed stamp.
    ///   - backImage: Full-color artwork on the reverse.
    ///   - tabImage: Custom grip artwork.
    ///   - coverImage: Temporary artwork over the backing.
    ///   - tab: The physical side of the grip.
    ///   - dropBehavior: Whether a detached sheet settles or falls away.
    ///   - isEnabled: Whether the film is present.
    ///   - haptics: Whether to request tactile feedback during peeling.
    ///   - respondsToDeviceMotion: Whether motion swings a free flap and shifts reflections on the film.
    ///   - resetID: An optional manual reset counter for an unchanged outline.
    ///   - onStatusChange: A main-actor callback for this sheet's status.
    ///   - onPeelProgress: Reports the fraction of adhesive released.
    public init(
        shape: (any Shape)? = nil,
        contourPadding: CGFloat = 0,
        tint: Color = .clear,
        hologramImage: UIImage? = nil,
        hologramFrame: CGRect? = nil,
        hologramLayout: HologramLayout = .single,
        material: Material = .clear,
        effects: Effects = [],
        stampStyle: StampStyle = .holographic,
        backImage: UIImage? = nil,
        tabImage: UIImage? = nil,
        coverImage: UIImage? = nil,
        tab: Tab = .right,
        dropBehavior: DropBehavior = .keepOnScreen,
        isEnabled: Bool = true,
        haptics: Bool = true,
        respondsToDeviceMotion: Bool = false,
        resetID: Int = 0,
        onStatusChange: (@MainActor (PeelStatus) -> Void)? = nil,
        onPeelProgress: (@MainActor (Double) -> Void)? = nil
    ) {
        self.shape = shape.map { AnyShape($0) }
        self.contourPadding = contourPadding
        self.tint = tint
        self.hologramImage = hologramImage
        self.hologramFrame = hologramFrame
        self.hologramLayout = hologramLayout
        self.material = material
        self.effects = effects
        self.stampStyle = stampStyle
        self.backImage = backImage
        self.tabImage = tabImage
        self.coverImage = coverImage
        self.onPeelProgress = onPeelProgress
        self.tab = tab
        self.dropBehavior = dropBehavior
        self.isEnabled = isEnabled
        self.haptics = haptics
        self.respondsToDeviceMotion = respondsToDeviceMotion
        self.resetID = resetID
        self.onStatusChange = onStatusChange
    }
}
