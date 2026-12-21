import PeelKit
import SwiftUI

enum DemoSample: String, CaseIterable, Identifiable {
    case capsule = "Capsule"
    case rounded = "Rounded rectangle"
    case circle = "Circle"
    case foilCard = "Foil card"
    case bubbleCard = "Bubble card"
    case ticket = "Ticket"
    case image = "Transparent image"
    case pair = "Two views"

    var id: Self { self }
    var showsButton: Bool { self == .capsule || self == .rounded || self == .circle || self == .pair }
    var showsTicket: Bool { self == .ticket || self == .pair }

    var symbol: String {
        switch self {
        case .capsule: "capsule"
        case .rounded: "rectangle"
        case .circle: "circle"
        case .foilCard: "rectangle.portrait.on.rectangle.portrait"
        case .bubbleCard: "bubbles.and.sparkles"
        case .ticket: "ticket"
        case .image: "fish"
        case .pair: "rectangle.stack"
        }
    }
}

struct DemoControls: View {
    @Binding var sample: DemoSample
    @Binding var showingFilmSettings: Bool
    let stampDescription: LocalizedStringKey
    @Binding var dropBehavior: PeelConfiguration.DropBehavior
    @Binding var respondsToDeviceMotion: Bool
    let reset: () -> Void

    var body: some View {
        HStack {
            Menu {
                ForEach(DemoSample.allCases) { option in
                    Button(option.rawValue, systemImage: option.symbol) { sample = option }
                        .accessibilityIdentifier("sample.\(option.id)")
                }
                if sample != .image {
                    Section {
                        Toggle("Tilt to swing", systemImage: "gyroscope", isOn: $respondsToDeviceMotion)
                    }
                }
                Section("Dropped film") {
                    Picker("Dropped film", selection: $dropBehavior) {
                        Text("Keep on screen").tag(PeelConfiguration.DropBehavior.keepOnScreen)
                        Text("Fall offscreen").tag(PeelConfiguration.DropBehavior.fallOffscreen)
                    }
                    .pickerStyle(.inline)
                }
            } label: {
                HStack(spacing: 6) {
                    Label(sample.rawValue, systemImage: sample.symbol)
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .accessibilityIdentifier("samples")
            Spacer()
            Button { showingFilmSettings = true } label: {
                ViewThatFits(in: .horizontal) {
                    Label("Film", systemImage: "paintpalette")
                    Image(systemName: "paintpalette")
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.rect)
            }
            .accessibilityLabel("Film")
            .accessibilityValue(Text(stampDescription))
            .accessibilityIdentifier("film")
            Button(action: reset) {
                Label("Reset", systemImage: "arrow.counterclockwise")
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .accessibilityIdentifier("reset")
        }
        .buttonStyle(.plain)
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 22)
        .padding(.top, 6)
    }
}

struct ImageControls: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var contourPadding: CGFloat
    @Binding var respondsToDeviceMotion: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Contour padding")
                Spacer()
                Text("\(Int(contourPadding)) pt")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
            Slider(value: $contourPadding, in: 0...16, step: 1) {
                Text("Contour padding")
            }
            .accessibilityValue(Text("\(Int(contourPadding)) pt"))
            Toggle("Tilt to swing", systemImage: "gyroscope", isOn: $respondsToDeviceMotion)
                .disabled(reduceMotion)
            Text(reduceMotion ? "Turn off Reduce Motion in Settings to try tilt."
                 : "Pull the tab straight to the base of the tail. Let go and tilt your iPhone.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline.weight(.medium))
        .frame(maxWidth: 288)
        .padding(.horizontal, 24)
    }
}

extension PeelStatus {
    var accessibilityDescription: LocalizedStringKey {
        switch self {
        case .attached: "Film attached"
        case .peeling: "Peeling film"
        case .partial: "Film partly peeled"
        case .held: "Holding loose film"
        case .loose: "Film removed"
        case .removed: "Film offscreen"
        case .unavailable: "Metal unavailable"
        }
    }
}
