import PeelKit
import SwiftUI

/// A single clear sheet over a quiet background makes the air pockets easy to follow.
struct BubbleCard: View {
    let film: FilmAppearance
    let drop: PeelConfiguration.DropBehavior
    let motion: Bool
    let reset: Int
    let editing: Bool

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var status = PeelStatus.attached

    var body: some View {
        GeometryReader { geometry in
            let compact = verticalSizeClass == .compact
            // Reserve a quarter of the card width for the physical right-hand grip.
            let width = min(geometry.size.width * 0.72, 340)
            let height = compact ? max(1, geometry.size.height - 84) : width * 1.22
            VStack(spacing: 24) {
                face
                    .frame(width: width, height: height)
                    .protectiveFilm(clipping: RoundedRectangle(cornerRadius: 32, style: .continuous),
                                    config: film.configuration(drop: drop, motion: motion, reset: reset,
                                                               status: { status = $0 }))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Open water")
                    .accessibilityValue(Text(status.accessibilityDescription))
                    .accessibilityIdentifier("bubbleCard")
                    .offset(x: -min(width, height) / 8)
                if !compact && !editing {
                    Text(hint)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: width)
                        .lineLimit(2, reservesSpace: true)
                }
            }
            .frame(width: geometry.size.width, height: max(height, geometry.size.height - 56))
            .padding(.top, 56)
        }
    }

    private var hint: LocalizedStringKey {
        switch status {
        case .unavailable: "Film unavailable. Check the Metal setup in Xcode."
        case .held, .loose, .removed: "Tap Reset for a fresh sheet."
        default:
            film.effects.contains(.bubbles)
                ? "Swipe across the center to split. Tap to nudge or slide slowly to push."
                : "Turn on Air bubbles in Film → Effects."
        }
    }

    private var face: some View {
        LinearGradient(colors: [Color(red: 0.02, green: 0.52, blue: 0.61),
                                Color(red: 0.02, green: 0.24, blue: 0.43),
                                Color(red: 0.02, green: 0.09, blue: 0.23)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                VStack {
                    HStack {
                        Text("REEF SERIES").tracking(2)
                        Spacer()
                        Image(systemName: "water.waves")
                    }
                    Spacer()
                    HStack(alignment: .firstTextBaseline) {
                        Text("Open water").font(.system(.title2, design: .rounded, weight: .semibold))
                        Spacer()
                        Text("02 / 03").monospacedDigit()
                    }
                }
                .font(.caption.bold())
                .foregroundStyle(.white)
                .padding(26)
            }
    }
}

#Preview {
    BubbleCard(film: .init(effects: [.bubbles]), drop: .keepOnScreen, motion: false, reset: 0, editing: false)
}
