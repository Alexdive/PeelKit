import PeelKit
import SwiftUI

/// The first sheet carries the flip stamp. Subsequent sheets alternate grips.
/// Only the innermost layer covers the colorful SwiftUI card.
struct FoilCard: View {
    let film: FilmAppearance
    let drop: PeelConfiguration.DropBehavior
    let motion: Bool
    let reset: Int
    @State private var released = [Int: Double]()
    @State private var finished = Set<Int>()
    @Environment(\.verticalSizeClass) private var height

    private struct Cover: View {
        var body: some View { ReefCard().saturation(0) }
    }
    private static let monochrome = PeelConfiguration.artwork { Cover() }
    private var progress: Double { released.values.reduce(0, +) / Double(film.layers) }
    private var next: Int { min(finished.count + 1, film.layers) }

    var body: some View {
        VStack(spacing: 26) {
            ReefCard()
                .protectiveFilm(layers: (0..<film.layers).map(layer))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Reef collection")
                .accessibilityValue(Text("\(finished.count) of \(film.layers) removed"))
                .accessibilityIdentifier("foilCard")
            if height != .compact {
                VStack(spacing: 10) {
                    HStack {
                        Text(finished.count == film.layers ? "Revealed" : "Film \(next) of \(film.layers)")
                            .fontWeight(.medium)
                        Spacer()
                        Text(progress, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                    }
                    ProgressView(value: progress).tint(.teal)
                    Text(hint).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.footnote)
                .frame(width: 248)
            }
        }
        .onChange(of: reset) {
            released = [:]
            finished = []
        }
    }

    private var hint: LocalizedStringKey {
        if finished.count == film.layers { return "Reset to try another peel." }
        if next.isMultiple(of: 2) { return "Now pull the tab on the left." }
        if next == 1 && motion && film.treatment == .flip {
            return "Tilt to switch the stamp. Pull the right tab to start."
        }
        return "Pull the tab on the right."
    }

    private func layer(_ index: Int) -> PeelConfiguration {
        let side: PeelConfiguration.Tab = index.isMultiple(of: 2) ? .right : .left
        var config = film.configuration(tab: side, drop: drop, motion: motion, reset: reset) { status in
            switch status {
            case .loose, .removed: finished.insert(index)
            case .attached: finished.remove(index)
            default: break
            }
        }
        config.shape = AnyShape(ReefCard.shape)
        if index > 0 {
            config.material = index == 1 ? .glossy : .frosted
            config.hologramImage = nil
            config.effects.subtract([.glitter, .bubbles, .tamperSeal])
            config.tabImage = nil
        }
        if index == film.layers - 1 && film.reveal { config.coverImage = Self.monochrome }
        config.onPeelProgress = { released[index] = $0 }
        return config
    }
}

private struct ReefCard: View {
    static let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.02, green: 0.16, blue: 0.29), .teal],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Path { path in
                for line in 0..<7 {
                    let radius = 77 + CGFloat(line * 8)
                    path.addEllipse(in: CGRect(x: 185 - radius, y: 175 - radius,
                                               width: radius * 2, height: radius * 2))
                }
            }
            .stroke(.white.opacity(0.14), lineWidth: 0.7)
            .accessibilityHidden(true)
            Image("ReefFish").resizable().scaledToFit().frame(width: 157)
            VStack {
                HStack {
                    Text("REEF SERIES").tracking(2)
                    Spacer()
                    Image(systemName: "water.waves")
                }
                Spacer()
                HStack {
                    Text("Butterflyfish").font(.system(.headline, design: .rounded))
                    Spacer()
                    Text("01 / 03").monospacedDigit()
                }
            }
            .foregroundStyle(.white).font(.caption2.bold()).padding(18)
        }
        .frame(width: 244, height: 168)
        .clipShape(Self.shape)
        .contentShape(Self.shape)
    }
}

#Preview {
    FoilCard(film: .showcase, drop: .keepOnScreen, motion: false, reset: 0)
}
