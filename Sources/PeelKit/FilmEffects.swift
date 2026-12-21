import SwiftUI
import UIKit

public extension PeelConfiguration {
    /// A finish pairs its reflection model with a bending stiffness.
    enum Material: Int, CaseIterable, Sendable {
        // Raw values correspond to finishColor in Film.metal.
        /// Original clear plastic.
        case clear = 0
        /// Diffuse, milky film with fine surface grain.
        case frosted = 1
        /// Flexible, transparent film with strong window reflections.
        case glossy = 2
        /// Stiffer silver foil with directional brushing.
        case silver = 3
        /// Warm metallic leaf.
        case gold = 4
        /// Iridescent, translucent coating.
        case pearl = 5

        var bendResistance: Double {
            switch self {
            case .clear: 1
            case .frosted: 0.84
            case .glossy: 0.68
            case .silver: 1.08
            case .gold: 0.76
            case .pearl: 0.9
            }
        }
    }

    /// Treatment of the front stamp. All styles use the alpha of ``hologramImage``.
    enum StampStyle {
        /// The original rainbow diffraction effect.
        case holographic
        /// Switch between two alpha masks as the viewing angle changes.
        case flip(alternate: UIImage)
        /// A relief lit along the artwork's edges.
        case embossed
    }

    /// Independent options, combined using array literal syntax.
    struct Effects: OptionSet, Sendable {
        public let rawValue: UInt16

        public init(rawValue: UInt16) { self.rawValue = rawValue }

        /// Reflective flecks fixed in material space.
        public static let glitter = Self(rawValue: 1 << 0)
        /// A fine highlight along the separation between glued and free film.
        public static let releaseHighlight = Self(rawValue: 1 << 1)
        /// Vary feedback with the rate of release. Respects ``PeelConfiguration/haptics``.
        public static let adaptiveHaptics = Self(rawValue: 1 << 2)
        /// Play short, synthesized crackles as glue releases during a pull.
        public static let sound = Self(rawValue: 1 << 3)
        /// Slide slowly to push trapped air and leave an impression in the film.
        /// Tap a pocket to nudge it or swipe briskly across its middle to split it.
        /// Drag pockets together to merge them or to an edge to vent them.
        /// With device motion enabled, tilting the device moves the reflections.
        public static let bubbles = Self(rawValue: 1 << 4)
        /// Smooth a partial peel back down by dragging the flap toward its original grip.
        public static let reattachment = Self(rawValue: 1 << 5)
        /// Keep visible fold marks after a sharp bend.
        public static let creases = Self(rawValue: 1 << 6)
        /// A fast yank can split the sheet once along a central seam.
        public static let tear = Self(rawValue: 1 << 7)
        /// Leave a decorative VOID print where the film has lifted, until reset.
        public static let tamperSeal = Self(rawValue: 1 << 8)
    }

    /// Rasterize a small SwiftUI design once for ``tabImage`` or other artwork.
    /// Use explicit foreground colors and reuse the returned image across updates.
    @MainActor static func artwork<Content: View>(@ViewBuilder _ content: @MainActor () -> Content) -> UIImage? {
        let renderer = ImageRenderer(content: content())
        renderer.scale = 3
        return renderer.uiImage
    }
}
