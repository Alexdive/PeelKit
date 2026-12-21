import PeelKit
import SwiftUI

/// The examples share the film settings, but each sheet reports its own status.
struct DemoView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var sample = DemoSample.capsule
    @State private var film = FilmAppearance()
    @State private var showingFilmSettings = false
    @State private var dropBehavior: PeelConfiguration.DropBehavior = .keepOnScreen
    @State private var respondsToDeviceMotion = true
    @State private var resetID = 0
    @State private var buttonStatus = PeelStatus.attached
    @State private var ticketStatus = PeelStatus.attached
    @State private var imageStatus = PeelStatus.attached
    @State private var contourPadding: CGFloat = 9
    @State private var isSaved = false

    var body: some View {
        VStack(spacing: 56) {
            if sample.showsButton { saveButton }
            if sample.showsTicket { ticket }
            if sample == .image { transparentImage }
        }
        .padding(.bottom, showingFilmSettings && verticalSizeClass != .compact
                 ? FilmSettingsSheet.compactHeight : 0)
        .animation(reduceMotion ? nil : .smooth, value: showingFilmSettings)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.968, green: 0.972, blue: 0.982).ignoresSafeArea())
        .overlay(alignment: .top) {
            DemoControls(sample: $sample, showingFilmSettings: $showingFilmSettings,
                         stampDescription: film.stampDescription, dropBehavior: $dropBehavior,
                         respondsToDeviceMotion: $respondsToDeviceMotion, reset: resetFilm)
        }
        .overlay(alignment: .bottom) {
            if buttonStatus == .unavailable || ticketStatus == .unavailable || imageStatus == .unavailable {
                Text("Film unavailable. Check the Metal setup in Xcode.")
                    .font(.footnote)
                    .padding()
            }
        }
        .sheet(isPresented: $showingFilmSettings) {
            FilmSettingsSheet(film: $film)
        }
        .onChange(of: sample) { isSaved = false }
        .task(id: isSaved) { await clearSaveConfirmation() }
    }

    private var saveButton: some View {
        Button { isSaved = true } label: {
            SaveButtonFace(sample: sample, isSaved: isSaved)
                .protectiveFilm(config: .init(
                    tint: film.tint,
                    hologramImage: film.hologramImage,
                    hologramFrame: sample == .circle
                        ? CGRect(x: 35, y: 10, width: 26, height: 20)
                        : CGRect(x: 158, y: 19, width: 46, height: 46),
                    hologramLayout: film.hologramLayout,
                    dropBehavior: dropBehavior,
                    respondsToDeviceMotion: respondsToDeviceMotion,
                    resetID: resetID,
                    onStatusChange: { buttonStatus = $0 }
                ))
        }
        .buttonStyle(SavePressStyle(shape: sample.buttonShape))
        .accessibilityLabel(isSaved ? "Saved" : "Save")
        .accessibilityValue(Text(buttonStatus.accessibilityDescription))
        .accessibilityIdentifier("save")
        // The pull tab stays on the physical right in both layout directions.
        .overlay(alignment: layoutDirection == .leftToRight ? .trailing : .leading) {
            if buttonStatus == .attached && !sample.showsTicket && !showingFilmSettings { PullCue() }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: buttonStatus)
    }

    private var ticket: some View {
        TicketView()
            .protectiveFilm(config: .init(
                tint: film.tint,
                hologramImage: film.hologramImage,
                hologramFrame: CGRect(x: 16, y: 59, width: 44, height: 29),
                hologramLayout: film.hologramLayout,
                tab: .left,
                dropBehavior: dropBehavior,
                respondsToDeviceMotion: respondsToDeviceMotion,
                resetID: resetID,
                onStatusChange: { ticketStatus = $0 }
            ))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Admit one")
            .accessibilityValue(Text(ticketStatus.accessibilityDescription))
            .accessibilityIdentifier("ticket")
    }

    private var transparentImage: some View {
        let layout = verticalSizeClass == .compact
            ? AnyLayout(HStackLayout(spacing: 0))
            : AnyLayout(VStackLayout(spacing: 80))
        return layout {
            // Apply the film to the artwork alone so its transparent edges stay visible to PeelKit.
            Image("ReefFish")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 248)
                .protectiveFilm(config: .init(
                    contourPadding: contourPadding,
                    tint: film.tint,
                    hologramImage: film.hologramImage,
                    hologramLayout: film.hologramLayout,
                    tab: .left,
                    dropBehavior: dropBehavior,
                    respondsToDeviceMotion: respondsToDeviceMotion,
                    resetID: resetID,
                    onStatusChange: { imageStatus = $0 }
                ))
                .accessibilityLabel("Reef fish and bubbles")
                .accessibilityValue(Text(imageStatus.accessibilityDescription))
                .accessibilityIdentifier("reefFish")
                .padding(.horizontal, 56)
            if !showingFilmSettings || verticalSizeClass == .compact {
                ImageControls(contourPadding: $contourPadding, respondsToDeviceMotion: $respondsToDeviceMotion)
            }
        }
    }

    private func resetFilm() {
        isSaved = false
        // Shape changes refit automatically. Only the Reset button needs a new ID.
        resetID += 1
    }

    private func clearSaveConfirmation() async {
        guard isSaved else { return }
        do {
            try await Task.sleep(for: .milliseconds(1600))
            isSaved = false
        } catch {
            // A new sample or reset already dismissed the confirmation.
        }
    }
}
