# Finishes, interaction and layered reveals

Choose the light, motion and feedback for a single sheet or a stack.

## Overview

PeelKit 1.1.0 lets you enable these effects per sheet. By default, the modifier uses clear plastic, six feedback steps and a silent peel.

### Make a two-image stamp

Pass a transparent front image and a second silhouette. The two can have different aspect ratios. Both use the same stamp box or staggered grid. The local reflection angle determines which image is visible, so a curl can display both at once.

```swift
import PeelKit
import SwiftUI

struct FlipLabel: View {
    let front: UIImage
    let alternate: UIImage

    var body: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(.indigo.gradient)
            .frame(width: 220, height: 126)
            .protectiveFilm(config: .init(
                hologramImage: front,
                material: .pearl,
                effects: [.glitter, .releaseHighlight, .adaptiveHaptics],
                stampStyle: .flip(alternate: alternate),
                backImage: front,
                respondsToDeviceMotion: true
            ))
    }
}
```

Include `NSMotionUsageDescription` when using tilt. With motion off, bending still changes the reflection. Switch to `.embossed` for a raised edge that follows the alpha of the front image. The reverse print uses color and replaces the front stamp when the film turns over.

### Use a photo or a custom grip

From an asynchronous Photos picker task, call `let stamp = try await PhotoStamp().cutout(from: data)` with the selected image data. The processor downscales to 1280 pixels on the long side, applies orientation and preserves transparent silhouettes. For an opaque image it asks Vision to cut out foreground subjects on the device. Catch errors and keep the last good image. A photo without a distinct subject may have no usable mask.

For `tabImage`, create a small print on the main actor, such as `PeelConfiguration.artwork { Image(systemName: "arrow.left") }`. Store the result and reuse it. The grip keeps its original hit region and the artwork replaces its ridges.

### Choose interaction effects

Combine options in `effects`. All are off by default.

- `.adaptiveHaptics` varies the intensity with adhesive release and finishes with a snap. The `haptics` switch still controls all tactile feedback. Enable `.sound` separately for short bundled crackles. Swinging or picking up loose film is silent.
- `.bubbles` starts with up to three pockets where the attached film has room. Taps on clear film still reach the underlying view.
  - Slide slowly toward a pocket to push the air. The near side flattens and the pocket keeps its new shape when you lift. Tap the center to shift the whole pocket toward open space.
  - Start on clear film and swipe briskly through the middle to divide a pocket. Both pieces need room on the attached film. An off-center cut gives the larger share of air to the wider side. Lift before cutting a piece again.
  - Drag a pocket directly to merge it with another or push it to an edge to vent it. Splitting and merging preserve the total area of the air pockets.
  - Set `respondsToDeviceMotion` to `true` to shift reflections with tilt. Reduce Motion keeps the gestures available and skips deformation, animated transitions and tilt.
- `.reattachment` lets a user guide the lifted flap back to the original tab. Adhesion returns behind the finger. Fully loose or torn film stays separate.
- `.creases` keeps highlights from sharp folds until reset. `.releaseHighlight` traces the active adhesive boundary.
- `.tear` lets one quick yank split the sheet along a central seam while both halves still have adhesive. The part with the grip comes away. Start the second pull at the exposed cut. The sheet reports partial progress until both parts detach.
- `.tamperSeal` leaves a decorative VOID pattern wherever adhesive has released. It survives smoothing and an offscreen drop until reset or removal of the effect. This is visual feedback only. Keep security and authorization in your own application logic.

### Reveal a view in stages

Put the final content in SwiftUI. Supply the covered version as `coverImage` with a matching aspect ratio. PeelKit maps it across the fitted body and removes it locally as the glue releases. The underlying view remains accessible and tappable.

```swift
import PeelKit
import SwiftUI

struct Collectible: View {
    let color: UIImage
    let monochrome: UIImage
    @State private var progress = 0.0

    var body: some View {
        VStack(spacing: 20) {
            Image(uiImage: color)
                .resizable()
                .scaledToFit()
                .frame(width: 220)
                .protectiveFilm(layers: [
                    .init(material: .glossy, effects: [.glitter]),
                    .init(coverImage: monochrome, tab: .left,
                          onPeelProgress: { progress = $0 })
                ])
            ProgressView(value: progress)
                .frame(width: 220)
        }
    }
}
```

List layers from the outside in. Release the first sheet to unlock the next. Each layer has its own shape, progress, status and reset counter. Keep layer indices stable while editing settings. Use different tab sides to make the order clear. A released sheet that stays onscreen is still available for pickup.

Progress measures the fraction of initially bonded mesh vertices released. It starts at zero, reaches one at full detachment and can decrease when smoothing. Updates arrive on the main actor at most once per rendered frame. Keep callbacks cheap and avoid changing the outline or reset counter from a progress callback.
