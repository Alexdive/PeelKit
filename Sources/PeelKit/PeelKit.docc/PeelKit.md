# ``PeelKit``

Add peelable protective film to SwiftUI views on iOS 17 and later.

## Overview

PeelKit 1.1.0 adds contour padding for transparent images, film tint, holographic stamps and optional device motion. See <doc:FilmEffects> for layered reveals, interactive air bubbles, sound and adaptive haptics.

Import `PeelKit` and apply the modifier to the finished face of a button, image or other SwiftUI view. PeelKit fits the film to the visible silhouette and leaves the original action in place.

```swift
import SwiftUI
import PeelKit

struct SaveButton: View {
    let save: () -> Void

    var body: some View {
        Button(action: save) {
            Label("Save", systemImage: "bookmark")
                .padding()
                .foregroundStyle(.white)
                .background(.blue, in: Capsule())
                .protectiveFilm()
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 28)
    }
}
```

Drag the ridged tab to start peeling. Release a short pull to leave a flap or pull farther to detach the sheet. A detached sheet can be picked up again until it leaves the screen.

In <doc:ConfigurationRecipes>, start with the ticket pair to share a preset, or try the foil editor to change a pattern during a peel.

### Choose how to fit the film

- Use `.protectiveFilm()` for one filled SwiftUI silhouette. Changes to its outline refit the film automatically, even at the same size.
- Use `.protectiveFilm(config: .init(contourPadding: 9))` for transparent artwork. PeelKit expands the mask by 9 points, fills holes and joins nearby pieces. If the pieces remain separate, the sheet follows the view bounds.
- Use `.protectiveFilm(clipping: Circle())` to apply one path to the content and film together.
- Use `.protectiveFilm(config: .init(shape: Circle()))` to supply just the film outline. This is useful when the view contains video, UIKit content or complex transparency.

Each single-film modifier owns its own sheet. For a stack, see <doc:FilmEffects>. To replace one on an unchanged face, change ``PeelConfiguration/resetID``. To let the sheet drop away entirely, use `.fallOffscreen` for ``PeelConfiguration/dropBehavior``.

### Tint the film and stamp a logo

Pass a SwiftUI color to ``PeelConfiguration/tint``. Use its opacity to adjust the strength. For a foil stamp, provide a transparent image to ``PeelConfiguration/hologramImage``. The stamp follows the image's alpha and changes color as the film bends. Opaque images create a rectangular stamp.

```swift
Text("Open")
    .frame(width: 220, height: 84)
    .background(.blue, in: Capsule())
    .protectiveFilm(config: .init(
        tint: .purple.opacity(0.6),
        hologramImage: UIImage(named: "Logo"),
        hologramFrame: CGRect(x: 158, y: 19, width: 46, height: 46)
    ))
```

Use ``PeelConfiguration/hologramFrame`` to place the stamp beside a label. By default the image fits the central 70% of the film body. Changing the appearance preserves the existing peel. With motion enabled, tilting the phone shifts the colors for as long as the stamp is visible, even after the film lands.

Set ``PeelConfiguration/hologramLayout-swift.property`` to `.checkerboard(stampSize: 18, spacing: 48)` for 18 pt stamps spaced 48 pt apart, measured between centers in the same row. The next row is offset by half that distance. Changing the size keeps the grid fixed. The pattern ignores the single stamp's frame and stays clear of the tab. Switching back to `.single` restores the frame without replacing the sheet.

The `.checkerboard(cellSize:)` shorthand fits the stamp into 76% of a cell and places copies in alternating cells.

### Let the free flap swing

Set ``PeelConfiguration/respondsToDeviceMotion`` to `true` and include a nonempty `NSMotionUsageDescription` in the app's Info.plist. Peel about halfway, release the tab, then tilt the device or turn your wrist. Device motion swings the free material without breaking the remaining adhesive. Grab the flap again to keep peeling.

```swift
Text("Lift the edge")
    .frame(width: 220, height: 84)
    .background(.blue, in: Capsule())
    .protectiveFilm(config: .init(respondsToDeviceMotion: true))
```

The option defaults to `false`. The flap uses normal gravity if Reduce Motion is on, the sensors are unavailable or the app has no motion usage description. The two drop modes work the same way with either setting.

### Choose when to replace the sheet

Keep ``PeelConfiguration/resetID`` stable when adjusting the tint, stamp, pattern or motion. Changing the fitted outline already replaces the sheet. Increment the counter to replay the effect on the same face.

Use ``PeelConfiguration/onStatusChange`` to react to a full peel. A detached sheet can first appear as ``PeelStatus/held`` while the user holds it or ``PeelStatus/loose`` after release. Wait for ``PeelStatus/removed`` if you need the whole sheet to leave the screen. Only `.fallOffscreen` reaches this state.

## Topics

### Recipes

- <doc:ConfigurationRecipes>
- <doc:FilmEffects>

### Apply the film

- ``SwiftUICore/View/protectiveFilm(config:)``
- ``SwiftUICore/View/protectiveFilm(layers:)``
- ``SwiftUICore/View/protectiveFilm(clipping:config:)``

### Configure a sheet

- ``PeelConfiguration``
- ``PeelConfiguration/shape``
- ``PeelConfiguration/contourPadding``
- ``PeelConfiguration/tint``
- ``PeelConfiguration/hologramImage``
- ``PeelConfiguration/hologramFrame``
- ``PeelConfiguration/HologramLayout-swift.enum``
- ``PeelConfiguration/hologramLayout-swift.property``
- ``PeelConfiguration/Tab-swift.enum``
- ``PeelConfiguration/DropBehavior-swift.typealias``
- ``PeelConfiguration/isEnabled``
- ``PeelConfiguration/haptics``
- ``PeelConfiguration/respondsToDeviceMotion``
- ``PeelConfiguration/resetID``

### Finish and artwork

- ``PeelConfiguration/Material-swift.enum``
- ``PeelConfiguration/Effects-swift.struct``
- ``PeelConfiguration/StampStyle-swift.enum``
- ``PeelConfiguration/tabImage``
- ``PeelConfiguration/backImage``
- ``PeelConfiguration/coverImage``
- ``PhotoStamp``

### Observe interaction

- ``PeelStatus``
- ``PeelConfiguration/onStatusChange``
- ``PeelConfiguration/onPeelProgress``
