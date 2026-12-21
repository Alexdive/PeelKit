# Configuration recipes

Try six standalone SwiftUI views that show how to fit, style and replace a sheet of film.

All six examples work with PeelKit 1.1.0. Each lists the earliest compatible version and uses system symbols so you can try it without adding assets.

## Reuse a preset on two views

**PeelKit 1.0.0 or later.** Define a preset on `PeelConfiguration` and pass in the tab position. Both sheets fall offscreen without haptic feedback.

```swift
import SwiftUI
import PeelKit

extension PeelConfiguration {
    static func tearOff(tab: Tab) -> Self {
        .init(tab: tab, dropBehavior: .fallOffscreen, haptics: false)
    }
}

struct TicketPair: View {
    var body: some View {
        VStack(spacing: 36) {
            ticket("Outbound", tab: .left)
            ticket("Return", tab: .right)
        }
        .padding(.horizontal, 32)
    }

    private func ticket(_ title: String, tab: PeelConfiguration.Tab) -> some View {
        Text(title)
            .frame(width: 200, height: 72)
            .foregroundStyle(.white)
            .background(.indigo, in: RoundedRectangle(cornerRadius: 16))
            .protectiveFilm(config: .tearOff(tab: tab))
    }
}
```

Peel one ticket halfway, then pull the other sheet off. Each modifier owns its own simulation. The tab stays on the specified physical side in either layout direction.

## Keep an avatar round when film is off

**PeelKit 1.0.0 or later.** Use `clipping:` when the content and the film should share a shape. Here, enabling Reduce Motion turns off the film and keeps the circular crop.

```swift
import SwiftUI
import PeelKit

struct ProfileBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: "person.fill")
            .font(.system(size: 48))
            .foregroundStyle(.white)
            .frame(width: 96, height: 96)
            .background(.blue)
            .protectiveFilm(
                clipping: Circle(),
                config: .init(isEnabled: !reduceMotion)
            )
            .padding(.horizontal, 32)
    }
}
```

Turning the film back on fits a fresh sheet. To leave the content uncut and change only the film, use `.protectiveFilm(config: .init(shape: Circle()))`.

## Fit a logo and light the foil with tilt

**PeelKit 1.1.0 or later.** The visible logo sets the film outline. A second image supplies the shape of the reflective stamp. Put the page background outside the modifier so it stays out of the outline.

```swift
import SwiftUI
import UIKit
import PeelKit

struct LoginLogo: View {
    var body: some View {
        Image(systemName: "fish.fill")
            .resizable()
            .scaledToFit()
            .foregroundStyle(.teal)
            .frame(width: 180)
            .protectiveFilm(config: .init(
                contourPadding: 9,
                hologramImage: UIImage(systemName: "sparkles"),
                tab: .left,
                dropBehavior: .keepOnScreen,
                respondsToDeviceMotion: true
            ))
            .padding(.horizontal, 56)
    }
}
```

Add a motion usage description to the **host app's** Info.plist. Use wording that describes the interaction in your app.

```xml
<key>NSMotionUsageDescription</key>
<string>Tilt your phone to swing the loose film and change the foil colors.</string>
```

On an iPhone, pull from the left, stop halfway, release and tilt. The free flap swings. Pull the film all the way off, let it land and tilt again. The foil changes color while the sheet stays put. Reduce Motion, unavailable sensors or a missing usage description disable the tilt response.

To try your own art, replace `Image(systemName: "fish.fill")` with `Image("Logo")`. Use a transparent background. Increase `contourPadding` to join nearby details, up to 16 pt. If pieces remain disconnected, the film falls back to a rectangle around the view.

## Edit the tint and pattern live

**PeelKit 1.1.0 or later.** Bind the tint, layout and cell size to SwiftUI state. Keep the same image and modifier in place so you can adjust a partly peeled sheet.

```swift
import SwiftUI
import UIKit
import PeelKit

struct FoilEditor: View {
    @State private var tint = Color.purple.opacity(0.6)
    @State private var repeating = true
    @State private var cellSize: CGFloat = 24
    private static let stamp = UIImage(systemName: "sparkles")

    var body: some View {
        VStack(spacing: 24) {
            Text("Admit one")
                .frame(width: 220, height: 84)
                .foregroundStyle(.white)
                .background(.indigo, in: Capsule())
                .protectiveFilm(config: .init(
                    tint: tint,
                    hologramImage: Self.stamp,
                    hologramFrame: CGRect(x: 166, y: 24, width: 36, height: 36),
                    hologramLayout: repeating ? .checkerboard(cellSize: cellSize) : .single
                ))

            ColorPicker("Tint", selection: $tint, supportsOpacity: true)
            Toggle("Checkerboard", isOn: $repeating)
            if repeating {
                LabeledContent("Cell size", value: "\(Int(cellSize)) pt")
                Slider(value: $cellSize, in: 8...48, step: 1) {
                    Text("Cell size")
                }
                .accessibilityValue("\(Int(cellSize)) pt")
            }
        }
        .padding(32)
    }
}
```

Drag toward 8 pt for more copies or 48 pt for larger ones. The package accepts 8–256 pt. Turn off **Checkerboard** to see one stamp beside the text. Only `.single` uses `hologramFrame`, measured in points from the top left of the fitted body, excluding the tab.

For independent controls in the current checkout, replace `.checkerboard(cellSize: cellSize)` with `.checkerboard(stampSize: stampSize, spacing: spacing)`. The demo uses two sliders starting at 18 pt for the longest side and 48 pt for the distance between centers in one row.

If your logo turns into a rainbow rectangle, check the image's alpha channel. Opaque pixels receive foil, transparent pixels stay clear and partial alpha softens the edges. A white background still counts as opaque. Pass `nil` for `hologramImage` to remove the stamp and keep the tint.

## Respond to the first full peel

**PeelKit 1.0.0 or later.** A user can pull a sheet free and keep holding it, or release a flap that finishes peeling under gravity. Handle both paths and guard against repeat pickups.

```swift
import SwiftUI
import PeelKit

struct TicketSeal: View {
    @State private var opened = false
    let onOpen: () -> Void

    var body: some View {
        Button(action: openOnce) {
            Text(opened ? "Opened" : "Open ticket")
                .frame(width: 200, height: 72)
                .foregroundStyle(.white)
                .background(.blue, in: Capsule())
                .protectiveFilm(config: .init(onStatusChange: { status in
                    if status == .held || status == .loose {
                        openOnce()
                    }
                }))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 32)
    }

    private func openOnce() {
        guard !opened else { return }
        opened = true
        onOpen()
    }
}
```

The button gives people a way to open the ticket without dragging. The fixed capsule keeps its outline when the text changes. With `.keepOnScreen`, picking up the sheet can move it from `.loose` back to `.held`. The guard lets `onOpen` run only once during the view's lifetime.

## Show a seal once across launches

**PeelKit 1.0.0 or later.** Save a completion flag after the last edge of the film leaves the screen. This lets the drop finish before SwiftUI removes the overlay.

```swift
import SwiftUI
import PeelKit

struct WelcomeSeal: View {
    @AppStorage("welcomeSealDismissed") private var dismissed = false

    var body: some View {
        VStack(spacing: 24) {
            Text("Welcome")
                .frame(width: 200, height: 72)
                .foregroundStyle(.white)
                .background(.teal, in: Capsule())
                .protectiveFilm(config: .init(
                    dropBehavior: .fallOffscreen,
                    isEnabled: !dismissed,
                    onStatusChange: { status in
                        if status == .removed { dismissed = true }
                    }
                ))

            Button(dismissed ? "Show film again" : "Skip film") {
                dismissed.toggle()
            }
        }
        .padding(.horizontal, 32)
    }
}
```

`.removed` requires `.fallOffscreen`. A sheet kept on screen can rest at the bottom indefinitely in `.loose`. The **Skip film** button disables the overlay immediately. **Show film again** clears the saved flag and creates a fresh sheet. Give each independent welcome screen its own storage key.
