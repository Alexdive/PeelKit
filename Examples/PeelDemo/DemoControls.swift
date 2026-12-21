import PeelKit
import SwiftUI

enum DemoSample: String, CaseIterable, Identifiable {
    case capsule = "Capsule"
    case rounded = "Rounded rectangle"
    case circle = "Circle"
    case ticket = "Ticket"
    case pair = "Two views"

    var id: Self { self }
    var showsButton: Bool { self != .ticket }
    var showsTicket: Bool { self == .ticket || self == .pair }

    var symbol: String {
        switch self {
        case .capsule: "capsule"
        case .rounded: "rectangle"
        case .circle: "circle"
        case .ticket: "ticket"
        case .pair: "rectangle.stack"
        }
    }
}

struct DemoControls: View {
    @Binding var sample: DemoSample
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
                Section {
                    Toggle("Tilt to swing", systemImage: "gyroscope", isOn: $respondsToDeviceMotion)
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
