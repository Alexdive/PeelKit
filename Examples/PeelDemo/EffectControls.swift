import PeelKit
import SwiftUI

struct EffectControls: View {
    @Binding var film: FilmAppearance
    let isCard: Bool

    var body: some View {
        Form {
            Section("Surface") {
                Picker("Material", selection: $film.material) {
                    ForEach(PeelConfiguration.Material.allCases, id: \.self) { value in
                        Text(value.name).tag(value)
                    }
                }
                Picker("Stamp", selection: $film.treatment) {
                    ForEach(FilmAppearance.Treatment.allCases, id: \.self) { value in
                        Text(value.rawValue).tag(value)
                    }
                }
                .onChange(of: film.treatment) {
                    if film.stamp == .none { film.stamp = .reefFish }
                }
                if film.treatment == .flip {
                    Text("Tilt to the right or curl the sheet to switch artwork.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Toggle("Glitter", isOn: enabled(.glitter))
                Toggle("Release highlight", isOn: enabled(.releaseHighlight))
                Toggle("Fish on reverse", isOn: $film.printBack)
                Toggle("Custom pull tab", isOn: $film.customGrip)
            }
            if isCard {
                Section {
                    Stepper("Films  ·  \(film.layers)", value: $film.layers, in: 1...3)
                        .accessibilityLabel("Films").accessibilityValue(String(film.layers))
                    Toggle("Reveal in color", isOn: $film.reveal)
                } footer: {
                    Text("Changing the number of films resets the card. Peel from the right first, then alternate sides.")
                }
            }
            Section("Feedback") {
                Toggle("Haptics", isOn: $film.haptics)
                Toggle("Adaptive haptics", isOn: enabled(.adaptiveHaptics)).disabled(!film.haptics)
                Toggle("Peeling sound", isOn: enabled(.sound))
            }
            Section {
                Toggle("Air bubbles", isOn: enabled(.bubbles))
                Toggle("Smooth back down", isOn: enabled(.reattachment))
                Toggle("Permanent creases", isOn: enabled(.creases))
                Toggle("Tear on a fast pull", isOn: enabled(.tear))
                Toggle("Leave VOID imprint", isOn: enabled(.tamperSeal))
            } header: {
                Text("Interaction")
            } footer: {
                Text("Tap a bubble to nudge it. Swipe through the middle to split it, or slide slowly to push it. Drag a partial flap back to its tab to smooth it down. A quick yank splits the film once. Pick up the remaining half at the cut.")
            }
        }
        .navigationTitle("Effects")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func enabled(_ effect: PeelConfiguration.Effects) -> Binding<Bool> {
        Binding(get: { film.effects.contains(effect) }, set: { value in
            if value { film.effects.insert(effect) } else { film.effects.remove(effect) }
        })
    }
}

private extension PeelConfiguration.Material {
    var name: LocalizedStringKey {
        switch self {
        case .clear: "Clear"
        case .frosted: "Frosted"
        case .glossy: "Glossy"
        case .silver: "Brushed silver"
        case .gold: "Gold leaf"
        case .pearl: "Pearl"
        }
    }
}

#Preview {
    NavigationStack { EffectControls(film: .constant(.showcase), isCard: true) }
}
