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
- Use `.protectiveFilm(clipping: Circle())` to apply one path to the content and film together.
- Use `.protectiveFilm(config: .init(shape: Circle()))` to supply just the film outline. This is useful when the view contains video, UIKit content or complex transparency.

Each modifier owns its own sheet. To replace one on an unchanged face, change ``PeelConfiguration/resetID``. To let the sheet drop away entirely, use `.fallOffscreen` for ``PeelConfiguration/dropBehavior``.

## Topics

### Apply the film

- ``SwiftUICore/View/protectiveFilm(config:)``
- ``SwiftUICore/View/protectiveFilm(clipping:config:)``

### Configure a sheet

- ``PeelConfiguration``
- ``PeelConfiguration/Tab-swift.enum``
- ``PeelConfiguration/DropBehavior-swift.typealias``

### Observe interaction

- ``PeelStatus``
- ``PeelConfiguration/onStatusChange``
