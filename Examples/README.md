# PeelDemo

Open [PeelDemo.xcodeproj](PeelDemo.xcodeproj), choose the **PeelDemo** scheme and an iPhone simulator running iOS 17 or later, then press **⌘R**. Keep the project inside this checkout. Its only package dependency is [PeelKit](../Package.swift), one directory up.

## Try the film

1. Tap **Save** to see the confirmation. Drag the ridged tab a short distance, release, then tap **Save** again. The button still works and the partial peel stays in place.
2. In the top-left menu, switch from **Capsule** to **Rounded rectangle**. Both have the same frame. The new corners trigger an automatic refit. **Reset** replaces the film on the same shape.
3. Select **Two views**. Peel the button from the right and the ticket from the left. Each sheet moves independently.
4. Select **Transparent image**. At the default **9 pt**, one sheet wraps the reef fish and both bubbles. Slide **Contour padding** to **0 pt** to see the rectangular fallback for disconnected shapes, then up to **16 pt** to widen the border. Changing the outline refits the sheet automatically.
5. Pull a tab toward the opposite corner until the film detaches. Pick it up again after it lands, or choose **Fall offscreen** to let it drop away.

For **Tilt to swing**, choose a signing team in the app target and run on a physical iPhone. Pull the fish’s left tab straight to the base of its tail, let go and tilt the phone. Use the switch below the fish (or in the menu for other examples) to compare the same flap with and without motion. The sample enables this option by default and includes the motion usage description. Reduce Motion disables the swing.

## Read and test the example

- [DemoView.swift](PeelDemo/DemoView.swift) applies the modifier to each view and handles its status. The image example passes the slider value directly to `contourPadding`.
- [SaveButton.swift](PeelDemo/SaveButton.swift) scales the film with its button during a press.
- [TicketView.swift](PeelDemo/TicketView.swift) draws a notched outline that the film follows automatically.
- [DemoControls.swift](PeelDemo/DemoControls.swift) changes the sample, contour padding, motion and drop settings.

Press **⌘U** on an English-language iPhone simulator to run the [interaction tests](PeelDemoUITests/PeelDemoUITests.swift). The shared scheme runs and tests in Release so the physics solver is optimized. For breakpoints, choose **Edit Scheme → Run → Build Configuration → Debug**. The [package tests](../Tests) run separately from the **PeelKit** scheme.
