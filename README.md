# PeelKit

Add a peelable sheet to a SwiftUI view with `.protectiveFilm()`. Drag the tab to lift the film. Taps on the covered face still reach the original view. Each modifier manages its own sheet.

**New in [PeelKit 1.1.0](https://github.com/Alexdive/PeelKit/tree/1.1.0)** — Fit film around transparent artwork, add holographic stamps and shift reflections with tilt. Try layered reveals, interactive air bubbles, sound and adaptive haptics.

[Install](#install-with-swift-package-manager) · [First button](#start-with-a-button) · [Configuration recipes](#configuration-recipes) · [API defaults](#configure-a-sheet) · [Troubleshooting](#placement-and-troubleshooting)

<p align="center">
  <a href="Examples/Media/PeelDemo.mp4?raw=true">
    <img src="Examples/Media/PeelDemo.webp" width="340" alt="Two sheets of film peel from a Save button and an Admit One ticket, swing independently and fall away.">
  </a>
  <br>
  <a href="Examples/Media/PeelDemo.mp4?raw=true">Full iPhone recording (MP4, 20 seconds)</a>
</p>

## Run the sample

Clone the repository and open [Examples/PeelDemo.xcodeproj](Examples/PeelDemo.xcodeproj) in Xcode. Select **PeelDemo** and an iPhone simulator, then press **⌘R**. The project links the local package at the repository root, so you can edit PeelKit and run again.

Start in [DemoView.swift](Examples/PeelDemo/DemoView.swift) to see how to fit film to a button, a custom ticket or a transparent image. Choose **Transparent image** to adjust contour padding and try device motion. Tap **Film** to change the tint, choose a foil stamp and adjust the checkerboard while the sheet is partly peeled. The [sample guide](Examples/README.md) maps each control to its configuration argument.

Try **Foil card** to tilt between a fish and its skeleton. Peel the right tab and then the left to reveal the card in color. Choose **Bubble card** to push trapped air, split a pocket with a brisk swipe or merge two pockets. Open **Film → Effects** to try the [materials and interactions](#customize-the-finish-and-interaction).

## Install with Swift Package Manager

PeelKit supports **iOS 17 and later** and requires a **Swift 6** toolchain. It has no third-party dependencies. The package includes the Metal shader and compiles it at runtime.

In Xcode, choose **File → Add Package Dependencies** and paste the repository URL.

```text
https://github.com/Alexdive/PeelKit.git
```

Choose **Up to Next Major Version** starting at **1.1.0** and add the **PeelKit** product to your app target. This release includes all six [configuration recipes](#configuration-recipes).

**Already using 1.1.0?** The tag moved from [the original revision](https://github.com/Alexdive/PeelKit/commit/a115d5bc2e815c19ade62fdbcc4559c9394aff1c). If your project still pins that revision in `Package.resolved`, it has the original feature set.

If you use `Package.swift`, add the package to `dependencies`.

```swift
.package(url: "https://github.com/Alexdive/PeelKit.git", from: "1.1.0")
```

Add the product to the target that uses the modifier.

```swift
.product(name: "PeelKit", package: "PeelKit")
```

## Start with a button

Apply the modifier to the finished label, after its frame, background or clip. Keep the button's action and style as usual. Leave space for the tab outside the label.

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

## Configuration recipes

Copy any of these [six standalone SwiftUI views](Sources/PeelKit/PeelKit.docc/ConfigurationRecipes.md) into your app. They use system symbols and need no image assets.

| Recipe | Key settings | Minimum version |
| --- | --- | --- |
| [Share a preset across two tickets](Sources/PeelKit/PeelKit.docc/ConfigurationRecipes.md#reuse-a-preset-on-two-views) | `tab`, `dropBehavior`, `haptics` | `1.0.0` |
| [Keep an avatar round with film disabled](Sources/PeelKit/PeelKit.docc/ConfigurationRecipes.md#keep-an-avatar-round-when-film-is-off) | `clipping:`, `isEnabled` | `1.0.0` |
| [Fit a logo with a left tab and tilt-sensitive foil](Sources/PeelKit/PeelKit.docc/ConfigurationRecipes.md#fit-a-logo-and-light-the-foil-with-tilt) | `contourPadding`, `respondsToDeviceMotion` | `1.1.0` |
| [Change the tint and checkerboard size live](Sources/PeelKit/PeelKit.docc/ConfigurationRecipes.md#edit-the-tint-and-pattern-live) | `tint`, `hologramImage`, `hologramLayout` | `1.1.0` |
| [Run an action once on full detachment](Sources/PeelKit/PeelKit.docc/ConfigurationRecipes.md#respond-to-the-first-full-peel) | `onStatusChange`, `.held`, `.loose` | `1.0.0` |
| [Remember a dismissed welcome seal](Sources/PeelKit/PeelKit.docc/ConfigurationRecipes.md#show-a-seal-once-across-launches) | `.fallOffscreen`, `.removed`, `isEnabled` | `1.0.0` |

## Choose how the film fits

| Goal | Modifier |
| --- | --- |
| Follow a visible background or an existing clip | `.protectiveFilm()` |
| Wrap nearby parts of a transparent illustration together | `.protectiveFilm(config: .init(contourPadding: 9))` |
| Clip the view and fit the film with one shape | `.protectiveFilm(clipping: Circle())` |
| Override only the film outline | `.protectiveFilm(config: .init(shape: Circle()))` |

Automatic fitting follows changes to the silhouette, even when the frame stays the same. Changing a label, moving the view or pressing the button preserves a partial peel if the outline and view identity stay the same. Apply a uniform press scale **after** the film modifier.

Both explicit forms skip automatic sampling. The `clipping:` argument takes precedence over `config.shape` and keeps the view clipped even when the film is disabled.

### Follow a transparent image

Use `contourPadding` to fit one sheet around nearby details, such as a fish and its bubbles. Apply the modifier before adding an opaque background.

```swift
Image("Illustration")
    .resizable()
    .scaledToFit()
    .protectiveFilm(config: .init(contourPadding: 9, dropBehavior: .fallOffscreen))
```

PeelKit expands the visible artwork in a temporary mask, fills enclosed holes and traces the outside edge. With 9 points of padding, details separated by less than about 18 points can share one sheet. The film can extend past the view. The image and layout stay unchanged.

Use artwork with a transparent background. An opaque background counts as part of the image. If separate pieces remain, PeelKit falls back to the view bounds. Pass an explicit `shape` when you need a specific outline.

## Tint the film and add foil

Use `tint` to color the whole sheet and `hologramImage` to add a reflective mark.

```swift
import PeelKit
import SwiftUI
import UIKit

struct FoilLabel: View {
    var body: some View {
        Text("Open")
            .frame(width: 220, height: 84)
            .background(.indigo, in: Capsule())
            .foregroundStyle(.white)
            .protectiveFilm(config: .init(
                tint: .teal.opacity(0.6),
                hologramImage: UIImage(systemName: "sparkles"),
                hologramFrame: CGRect(x: 158, y: 19, width: 46, height: 46)
            ))
    }
}
```

Use either option on its own. The tint stays translucent even at full strength. Replace the symbol with `UIImage(named: "Logo")` to stamp your artwork. The image's alpha controls the foil coverage. A transparent PNG preserves cutouts and soft edges, while an opaque photo produces a rectangle.

The stamp fits inside `hologramFrame` without stretching. Measure the frame in points from the top left of the fitted film body, excluding the tab. Omit it to use the central 70% of the body. A left-hand tab keeps the image upright. The stamp bends, turns over and falls with the film. Change or clear the tint and stamp at any time without replacing the sheet.

The colors shift with the viewing angle as you peel. Enable `respondsToDeviceMotion` with a motion usage description to shift them by tilting the phone. The foil keeps reacting while you hold, drop or pick up the detached sheet. Once it lands, tilting changes the colors without moving the sheet.

### Repeat a stamp across the film

Use `.checkerboard(stampSize: 18, spacing: 48)` to adjust the stamp size and spacing separately. The grid follows the film through folds and drops, leaving the grip clear.

```swift
Text("Open")
    .frame(width: 220, height: 84)
    .background(.indigo, in: Capsule())
    .foregroundStyle(.white)
    .protectiveFilm(config: .init(
        hologramImage: UIImage(systemName: "sparkles"),
        hologramLayout: .checkerboard(stampSize: 18, spacing: 48)
    ))
```

- `stampSize` is the image's longest side in points, including transparent margins. Each stamp keeps its aspect ratio. Increasing the size keeps the centers fixed.
- `spacing` is the distance in points between centers in the same row. With 48 pt spacing, the next row sits 24 pt lower and shifts sideways by 24 pt. Changing spacing keeps the stamp size fixed up to the spacing limit.
- Spacing is limited to 16–512 pt and stamp size to 1 pt through the chosen spacing. Stamps wider than half the spacing can overlap across rows. Overlapping foil uses the stronger alpha.

The checkerboard ignores `hologramFrame`. Switch back to `.single` to restore the original placement without resetting the peel.

The shorthand `.checkerboard(cellSize: 24)` gives 18.24 pt stamps at 48 pt spacing. The cell side is limited to 8–256 pt. If you switch over the layout enum, match the two values with `case let .checkerboard(stampSize, spacing)`.

## Change the outline and replace a discarded sheet

This example uses a left-hand tab and lets the sheet fall away. The toggle changes the corners without changing the frame. PeelKit refits the film automatically. Only **Replace film** needs a manual reset.

```swift
import SwiftUI
import PeelKit

struct BoardingPass: View {
    @State private var rounded = false
    @State private var status = PeelStatus.attached
    @State private var resetID = 0

    var body: some View {
        VStack(spacing: 32) {
            Label("Boarding pass", systemImage: "airplane")
                .frame(width: 220, height: 84)
                .foregroundStyle(.white)
                .background(.blue, in: RoundedRectangle(cornerRadius: rounded ? 36 : 8))
                .protectiveFilm(config: .init(
                    tab: .left,
                    dropBehavior: .fallOffscreen,
                    resetID: resetID,
                    onStatusChange: { status = $0 }
                ))

            Toggle("Round corners", isOn: $rounded)
            Button("Replace film") { resetID += 1 }
                .disabled(status != .removed)
        }
        .padding(32)
    }
}
```

## Customize the finish and interaction

Use `material` for clear, frosted, glossy, silver, gold or pearl film. The finish controls both the reflections and the bending stiffness. Effects can be combined independently.

```swift
Text("Open")
    .frame(width: 220, height: 84)
    .background(.indigo, in: Capsule())
    .protectiveFilm(config: .init(
        hologramImage: UIImage(systemName: "sparkles"),
        material: .pearl,
        effects: [.glitter, .releaseHighlight, .adaptiveHaptics, .reattachment],
        stampStyle: .embossed
    ))
```

Try `.flip(alternate: secondImage)` to switch the stamp by tilting or bending the sheet. Add `.sound` for crackles, `.bubbles` for air pockets that merge on contact, `.creases` for lasting fold marks, `.tear` for a single center split on a fast pull or `.tamperSeal` for a decorative VOID print. A fully detached sheet cannot be smoothed back down.

With `.bubbles`, slide slowly across clear film to push air ahead of your finger. A pocket keeps its new outline when you lift. Tap its center to nudge it toward open space. A brisk swipe through the middle divides a large enough pocket in two. Drag the pieces together to merge them or to an edge to let the air out. Taps on clear film still reach the view underneath.

See [finishes, interaction and layered reveals](Sources/PeelKit/PeelKit.docc/FilmEffects.md) for the photo cutout helper, two-image foil, SwiftUI grip artwork and `.protectiveFilm(layers:)`. The [Foil Card example](Examples/PeelDemo/FoilCard.swift) tracks progress across multiple sheets.

## Make a partly peeled flap swing

Set `respondsToDeviceMotion` to `true` on the views that should react. Add a nonempty [`NSMotionUsageDescription`](https://developer.apple.com/documentation/bundleresources/information-property-list/nsmotionusagedescription) to the **app target's** Info.plist. The [logo recipe](Sources/PeelKit/PeelKit.docc/ConfigurationRecipes.md#fit-a-logo-and-light-the-foil-with-tilt) includes a sample entry.

```swift
Text("Lift the edge")
    .frame(width: 220, height: 84)
    .background(.blue, in: Capsule())
    .protectiveFilm(config: .init(respondsToDeviceMotion: true))
```

On a physical device, peel about halfway and let go. Tilt the phone, move it sideways or twist your wrist. Only the free material swings. When motion is driving the flap, the bonded area stays put until the next pull. You can toggle the flag without resetting the sheet. Finger drags and both drop modes keep their usual behavior.

PeelKit uses one shared [Core Motion](https://developer.apple.com/documentation/coremotion/getting-processed-device-motion-data) stream for active views that opt in and have a visible released flap, air pocket, hologram, glitter or light-sensitive finish. A detached hologram remains eligible until the sheet leaves the screen. Samples stay on the device. Updates stop when the last eligible sheet goes away. With Reduce Motion, missing hardware or a missing usage description, the film uses normal gravity and the stamp still changes color as you peel.

## Configure a sheet

Every [`PeelConfiguration`](Sources/PeelKit/PeelConfiguration.swift) argument is optional.

| Argument | Default | Behavior |
| --- | --- | --- |
| `shape` | `nil` | Follow the visible silhouette, or pass a SwiftUI `Shape` for an exact path. |
| `contourPadding` | `0` | Expand the automatic outline by up to 16 points and fill holes. Zero keeps standard fitting. Explicit shapes take priority. |
| `tint` | `.clear` | Dye the film with a SwiftUI color. Its opacity adjusts the strength. |
| `hologramImage` | `nil` | Use the alpha of a `UIImage` as a foil stamp. |
| `hologramFrame` | `nil` | Fit the stamp into a local rectangle in points. Defaults to the central 70% of the body. |
| `hologramLayout` | `.single` | Use one stamp or a [checkerboard](#repeat-a-stamp-across-the-film) with adjustable size and spacing. |
| `material` | `.clear` | Select the surface finish and bending stiffness. |
| `effects` | `[]` | Combine independent optical, feedback and interaction options. |
| `stampStyle` | `.holographic` | Select rainbow foil, flip artwork or a raised stamp. |
| `backImage` | `nil` | Print full-color artwork on the reverse side. |
| `tabImage` | `nil` | Replace the grip ridges with a small image. |
| `coverImage` | `nil` | Cover the attached region with an image while peeling. |
| `onPeelProgress` | `nil` | Track the fraction of released bonds from 0 to 1. Smoothing can reverse progress. |
| `tab` | `.right` | Place the grip on the physical right or left edge, independent of layout direction. |
| `dropBehavior` | `.keepOnScreen` | Settle above the bottom safe area for pickup. Use `.fallOffscreen` to discard the sheet. |
| `isEnabled` | `true` | Disabling discards the simulation. Re-enabling fits fresh film. |
| `haptics` | `true` | Request selection feedback while peeling. |
| `respondsToDeviceMotion` | `false` | Swing a released flap and shift the colors of any visible stamp, including on a detached sheet. Requires an app motion usage description. |
| `resetID` | `0` | Change this integer to replace a sheet on an unchanged face. Keep it stable during other updates. |
| `onStatusChange` | `nil` | Receive the initial status and subsequent changes on the main actor. Consecutive identical states are suppressed. |

### Which changes replace the film?

| Change | Result |
| --- | --- |
| Edit the tint, stamp, pattern, haptics or motion | The current peel stays in place. |
| Change the fitted outline | PeelKit fits a fresh sheet, even on a same-size view or after the last sheet fell away. |
| Switch the tab side | PeelKit replaces an attached or partly peeled sheet. A detached sheet stays detached. |
| Switch a resting sheet to `.fallOffscreen` | The same sheet falls away. Changing back after removal leaves it gone. |
| Increment `resetID` | A new sheet appears even if the outline stayed the same. |
| Set `isEnabled` to `false` | The sheet disappears immediately. Re-enabling fits a new one. |

Keep the view's SwiftUI identity stable between updates. For a replay button, change `resetID` only when the user requests fresh film.

### Interpret the status

| [`PeelStatus`](Sources/PeelKit/PeelStatus.swift) | What the user sees |
| --- | --- |
| `.attached` | The film is in place and the tab is ready. |
| `.peeling` | The user is pulling and some material is still attached. |
| `.partial` | A released flap is still attached. It can swing with device motion or, with ordinary gravity, peel further under its own weight. |
| `.held` | The user is holding a fully detached sheet, including after picking it up. |
| `.loose` | A detached sheet is falling or resting. |
| `.removed` | The entire sheet passed the bottom edge in `.fallOffscreen` mode. By default the simulation is discarded. A decorative seal retains its backing until reset. |
| `.unavailable` | Metal could not start. The original view remains usable. |

A full peel can reach `.held` while the user is still pulling or `.loose` if the flap detaches under gravity. Picking up a loose sheet can produce `.held` again. [Guard a one-time action](Sources/PeelKit/PeelKit.docc/ConfigurationRecipes.md#respond-to-the-first-full-peel) if it should run only once.

## Placement and troubleshooting

- **Missing tab or film** — Leave about 28 points beside an 84-point-tall face. The outline must be at least 12 points wide and high. Rotation and skew of the source view are unsupported.
- **Unexpected rectangle** — Automatic fitting looks for a single filled silhouette crossing its horizontal midline. Empty, disconnected, hollow or overly detailed silhouettes can fall back to the view's bounds. Strong shadows can also affect the contour. Use an explicit shape for video, UIKit-backed views or content that renders differently offscreen.
- **Rainbow rectangle instead of a logo** — Use a transparent PNG, a symbol or `try await PhotoStamp().cutout(from: data)`. The foil follows alpha. A solid white background fills the whole stamp, just like any other opaque color.
- **New configuration argument missing** — Motion, contour padding, tint and holograms require [PeelKit 1.1.0 or later](#install-with-swift-package-manager). If Xcode still shows `1.0.0` under Package Dependencies, update the dependency rule and resolve the package again.
- **Small differences at the edge** — The film sits slightly inside the outline. Fine details can be smoothed by the simulation grid. SwiftUI `ImageRenderer` samples at up to 2× with a 512-pixel limit on the longest side. Same-size updates are grouped over 100 ms. Edge movement within about 0.75 points is ignored.
- **Accessibility** — Keep the underlying action accessible without requiring a drag. Reduce Motion skips the fade-in and turns off the response to device tilt. The foil still changes color as you bend it. To turn off the simulation entirely, set `isEnabled` to `false`.

## Package structure

[PeelKit](Sources/PeelKit) provides the SwiftUI modifiers, gesture handling and Metal rendering. Sheets in the same host share a drawing surface that sleeps once they settle. The [FilmPhysics](Sources/FilmPhysics) target handles the mesh, hit testing and motion. Apps only need to import `PeelKit`.

Option-click a modifier or configuration property in Xcode for Quick Help. Use **Product → Build Documentation** to open the [DocC guide](Sources/PeelKit/PeelKit.docc/PeelKit.md) and API reference.

## Develop and test

Open [Package.swift](Package.swift) in Xcode, select the **PeelKit** scheme and an iPhone simulator, then press **⌘U**. The tests exercise fitting, drag and drop behavior, and loading the packaged shader on a Metal device.

Use a Release build on a physical device when assessing motion or frame rate. Debug builds run the same 600 Hz solver without compiler optimizations.
