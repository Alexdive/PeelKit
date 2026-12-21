# PeelDemo

The project links [PeelKit](../Package.swift) from the repository root. The demo includes independent stamp size and spacing controls, a layered **Foil card** and an interactive **Bubble card**.

Open [PeelDemo.xcodeproj](PeelDemo.xcodeproj), choose the **PeelDemo** scheme and an iPhone simulator running iOS 17 or later, then press **⌘R**.

## Try the film

1. Tap **Save** to see the confirmation. Drag the ridged tab a short distance, release, then tap **Save** again. The button still works and the partial peel stays in place.
2. In the top-left menu, switch from **Capsule** to **Rounded rectangle**. Both have the same frame. The new corners trigger an automatic refit. **Reset** replaces the film on the same shape.
3. Select **Two views**. Peel the button from the right and the ticket from the left. Each sheet moves independently.
4. Select **Transparent image**. At the default **9 pt**, one sheet wraps the reef fish and both bubbles. Slide **Contour padding** to **0 pt** to see the rectangular fallback for disconnected shapes, then up to **16 pt** to widen the border. Changing the outline refits the sheet automatically.
5. Pull a tab toward the opposite corner until the film detaches. Pick it up again after it lands, or choose **Fall offscreen** to let it drop away.

For **Tilt to swing**, choose a signing team in the app target and run on a physical iPhone. Pull the fish’s left tab straight to the base of its tail, let go and tilt the phone. Use the switch below the fish (or in the menu for other examples) to compare the same flap with and without motion. The sample enables this option by default and includes the motion usage description. Reduce Motion disables the swing.

## Try a holographic stamp

Tap **Film** on any sample to open the settings sheet. Choose a tint or tap the rainbow ring to pick a custom color and opacity. Select **Reef fish** or **Sparkles** to add a stamp. Changes apply immediately, even during a partial peel. Tap **Done** or swipe down to return to the demo.

With a stamp selected, turn on **Checkerboard**. Try each slider while watching the film above the controls.

- **Stamp size** changes the longest side of each image from 4 to 32 pt. It starts at 18 pt. The centers stay fixed.
- **Spacing** changes the distance between centers in the same row from 32 to 96 pt. It starts at 48 pt. Reduce it to fit more copies of the same size.

Turn off **Checkerboard** to restore a single stamp. **None** removes the stamp, and the crossed circle clears the tint.

Choose **Film → Photos** to load a transparent PNG or a photo with a distinct subject. Vision cuts out opaque photos on the device. If extraction fails, the previous stamp stays selected. The demo keeps the result in memory for this session.

On an iPhone with **Tilt to swing** enabled, select **Keep on screen** and peel the film all the way off. Let it settle at the bottom, then tilt your phone. The colors keep shifting while the sheet stays put. Try picking it up again. In the simulator, bend the film to change the angle of the reflection.

## Try the new effects

Choose **Foil card** from the top-left menu. Tilt right or bend the right-hand tab to switch from a fish to its skeleton. Turn the sheet over to see the color print. Release it, then pull the left tab to reveal the card in color. The progress bar counts both sheets.

Choose **Bubble card** for a single sheet over open water. Try these gestures on the largest pocket.

- Slide slowly from clear film toward the pocket. Lift your finger and watch the dent stay in place.
- Tap its center to push the whole pocket sideways.
- Swipe briskly from outside one rim through the middle. The air separates on either side of the swipe. If a piece is large enough, you can cut it again with another swipe.
- Drag the pieces together to merge them or to the edge to let the air out.

Tilt your phone with **Tilt to swing** on to watch the reflections shift. **Reset** restores all three original bubbles. The right-hand tab still peels the film.

Open **Film → Effects** to customize the sample. The Foil card and Bubble card each keep their own settings.

- Pick a material and stamp style. Try **Embossed** with **Brushed silver**.
- Set **Films** to 1–3 on the card. Changes to the count reset the stack. Turn off **Reveal in color** to leave the card in color throughout.
- Compare **Adaptive haptics** on slow and fast peels. **Peeling sound** starts off.
- Enable **Air bubbles** to merge or vent the bubbles. Enable **Smooth back down** and guide a partial peel back to its grip.
- Try a sharp fold with **Permanent creases**. With **Tear on a fast pull**, yank the tab quickly and grab the other half at the center seam. **Leave VOID imprint** keeps the decorative print until you reset.

## Use these settings in your app

The [configuration recipes](../Sources/PeelKit/PeelKit.docc/ConfigurationRecipes.md) work as standalone SwiftUI views. The demo controls map directly to `PeelConfiguration`.

| In the demo | In your code |
| --- | --- |
| **Transparent image → Contour padding** | `contourPadding: 9` expands the fitted outline by 9 pt. |
| **Tilt to swing** | `respondsToDeviceMotion: true` enables flap motion and foil lighting. Include `NSMotionUsageDescription` in your app. |
| **Film → Tint** | `tint: .teal.opacity(0.6)` applies a translucent dye. |
| **Film → Sparkles** | `hologramImage: UIImage(systemName: "sparkles")` stamps the symbol's silhouette. |
| **Film → Checkerboard** | `hologramLayout: .checkerboard(stampSize: 18, spacing: 48)` repeats the stamp. |
| **Fall offscreen** | `dropBehavior: .fallOffscreen` discards the sheet after release. |
| **Reset** | Increment `resetID` to replace the film on an unchanged face. |

## Read and test the example

- [DemoView.swift](PeelDemo/DemoView.swift) applies the modifier to each view and handles its status. The image example passes the slider value directly to `contourPadding`.
- [SaveButton.swift](PeelDemo/SaveButton.swift) scales the film with its button during a press.
- [TicketView.swift](PeelDemo/TicketView.swift) draws a notched outline that the film follows automatically.
- [DemoControls.swift](PeelDemo/DemoControls.swift) changes the sample, contour padding, motion and drop settings.
- [FilmSettingsSheet.swift](PeelDemo/FilmSettingsSheet.swift) edits the film tint, stamp and checkerboard layout for the selected example.
- [EffectControls.swift](PeelDemo/EffectControls.swift) groups surface, feedback and interaction settings.
- [FoilCard.swift](PeelDemo/FoilCard.swift) layers sheets over a grayscale cover and reports total progress.

Press **⌘U** on an English-language iPhone simulator to run the [interaction tests](PeelDemoUITests/PeelDemoUITests.swift). The shared scheme runs and tests in Release so the physics solver is optimized. For breakpoints, choose **Edit Scheme → Run → Build Configuration → Debug**. The [package tests](../Tests) run separately from the **PeelKit** scheme.
