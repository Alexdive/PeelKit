# ``PeelKit``

Add peelable protective film to SwiftUI views on iOS 17 and later.

## Overview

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
        .padding(.trailing, 28)
    }
}
```

Drag the ridged tab to start peeling. Release a short pull to leave a flap or pull farther to detach the sheet. A detached sheet can be picked up again until it leaves the screen.

### Choose how to fit the film

- Use `.protectiveFilm()` for one filled SwiftUI silhouette. Changes to its outline refit the film automatically, even at the same size.
- Use `.protectiveFilm(config: .init(contourPadding: 9))` for transparent artwork. PeelKit expands the mask by 9 points, fills holes and joins nearby pieces. If the pieces remain separate, the sheet follows the view bounds.
- Use `.protectiveFilm(clipping: Circle())` to apply one path to the content and film together.
- Use `.protectiveFilm(config: .init(shape: Circle()))` to supply just the film outline. This is useful when the view contains video, UIKit content or complex transparency.

Each modifier owns its own sheet. To replace one on an unchanged face, change ``PeelConfiguration/resetID``. To let the sheet drop away entirely, use `.fallOffscreen` for ``PeelConfiguration/dropBehavior``.

### Let the free flap swing

Set ``PeelConfiguration/respondsToDeviceMotion`` to `true` and include a nonempty `NSMotionUsageDescription` in the app's Info.plist. Peel about halfway, release the tab, then tilt the device or turn your wrist. Device motion swings the free material without breaking the remaining adhesive. Grab the flap again to keep peeling.

```swift
Text("Lift the edge")
    .frame(width: 220, height: 84)
    .background(.blue, in: Capsule())
    .protectiveFilm(config: .init(respondsToDeviceMotion: true))
```

The option defaults to `false`. Reduce Motion, missing hardware or a missing usage description leaves the usual gravity in effect. The two drop modes work the same way with either setting.

## Topics

### Apply the film

- ``SwiftUICore/View/protectiveFilm(config:)``
- ``SwiftUICore/View/protectiveFilm(clipping:config:)``

### Configure a sheet

- ``PeelConfiguration``
- ``PeelConfiguration/contourPadding``
- ``PeelConfiguration/Tab-swift.enum``
- ``PeelConfiguration/DropBehavior-swift.typealias``
- ``PeelConfiguration/respondsToDeviceMotion``

### Observe interaction

- ``PeelStatus``
- ``PeelConfiguration/onStatusChange``
