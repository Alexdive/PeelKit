import FilmPhysics
import SwiftUI

/// Controls the outline, interaction and lifetime of one sheet of protective film.
///
/// All settings are optional. By default the sheet follows the visible SwiftUI
/// face, has a right-hand tab and stays available to pick up after it lands.
///
/// ```swift
/// let film = PeelConfiguration(tab: .left, dropBehavior: .fallOffscreen)
/// ```
public struct PeelConfiguration {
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

    /// Whether to request selection haptics as the user peels. Defaults to `true`.
    public var haptics: Bool

    /// Lets a released, partially peeled flap swing with device tilt and movement.
    ///
    /// Defaults to `false`. Add `NSMotionUsageDescription` to the host app's
    /// Info.plist. If Reduce Motion is on or motion data is unavailable,
    /// the flap keeps its usual downward gravity. Changing this flag preserves
    /// the current peel. A held or fully detached sheet ignores device motion.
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
    ///   - tab: The physical side of the grip.
    ///   - dropBehavior: Whether a detached sheet settles or falls away.
    ///   - isEnabled: Whether the film is present.
    ///   - haptics: Whether to request tactile feedback during peeling.
    ///   - respondsToDeviceMotion: Whether the free flap follows device motion after release.
    ///   - resetID: An optional manual reset counter for an unchanged outline.
    ///   - onStatusChange: A main-actor callback for this sheet's status.
    public init(
        shape: (any Shape)? = nil,
        contourPadding: CGFloat = 0,
        tab: Tab = .right,
        dropBehavior: DropBehavior = .keepOnScreen,
        isEnabled: Bool = true,
        haptics: Bool = true,
        respondsToDeviceMotion: Bool = false,
        resetID: Int = 0,
        onStatusChange: (@MainActor (PeelStatus) -> Void)? = nil
    ) {
        self.shape = shape.map { AnyShape($0) }
        self.contourPadding = contourPadding
        self.tab = tab
        self.dropBehavior = dropBehavior
        self.isEnabled = isEnabled
        self.haptics = haptics
        self.respondsToDeviceMotion = respondsToDeviceMotion
        self.resetID = resetID
        self.onStatusChange = onStatusChange
    }
}
