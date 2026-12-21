import PeelKit
import PhotosUI
import SwiftUI

/// Shared by the examples so editing or dismissing the sheet never resets a peel.
@MainActor
struct FilmAppearance {
    enum Treatment: String, CaseIterable {
        case foil = "Holographic", flip = "Flip", relief = "Embossed"
    }
    var material = PeelConfiguration.Material.clear
    var treatment = Treatment.foil
    var effects: PeelConfiguration.Effects = [.adaptiveHaptics, .releaseHighlight]
    var customGrip = false
    var printBack = false
    var haptics = true
    var layers = 1
    var reveal = true

    enum Stamp: Equatable {
        case none, reefFish, sparkles, photo(UIImage)
    }

    var tint = Color.clear
    var stamp = Stamp.none
    var checkerboard = false
    var stampSize: CGFloat = 18
    var stampSpacing: CGFloat = 48

    // Reuse the image so changing the grid can reuse its Metal texture.
    private static let reefFish = UIImage(named: "ReefFish")
    private static let sparkles = UIImage(systemName: "sparkles")

    private static let bones = UIImage(named: "FishBones")
    private static let arrow = PeelConfiguration.artwork { GripIcon() }

    private struct GripIcon: View {
        var body: some View {
            Image(systemName: "chevron.compact.backward")
                .font(.system(size: 20, weight: .black)).foregroundStyle(.indigo)
        }
    }

    static var showcase: Self {
        var look = Self()
        look.material = .pearl
        look.stamp = .reefFish
        look.treatment = .flip
        look.effects.insert(.glitter)
        look.customGrip = true
        look.printBack = true
        look.layers = 2
        return look
    }

    func configuration(tab: PeelConfiguration.Tab = .right, frame: CGRect? = nil,
                       drop: PeelConfiguration.DropBehavior, motion: Bool, reset: Int,
                       status: @escaping @MainActor (PeelStatus) -> Void) -> PeelConfiguration {
        var style = PeelConfiguration.StampStyle.holographic
        if treatment == .relief { style = .embossed }
        if treatment == .flip, let other = stamp == .reefFish ? Self.bones : Self.reefFish {
            style = .flip(alternate: other)
        }
        return PeelConfiguration(
            tint: tint, hologramImage: hologramImage, hologramFrame: frame, hologramLayout: hologramLayout,
            material: material, effects: effects, stampStyle: style,
            backImage: printBack ? Self.reefFish : nil, tabImage: customGrip ? Self.arrow : nil,
            tab: tab, dropBehavior: drop, haptics: haptics, respondsToDeviceMotion: motion,
            resetID: reset, onStatusChange: status
        )
    }

    var hologramImage: UIImage? {
        switch stamp {
        case .none: nil
        case .reefFish: Self.reefFish
        case .sparkles: Self.sparkles
        case .photo(let image): image
        }
    }

    var hologramLayout: PeelConfiguration.HologramLayout {
        checkerboard ? .checkerboard(stampSize: stampSize, spacing: stampSpacing) : .single
    }

    var stampDescription: LocalizedStringKey {
        guard stamp != .none else { return "No stamp" }
        return checkerboard ? "Checkerboard" : "Holographic stamp"
    }
}

struct FilmSettingsSheet: View {
    static let compactHeight: CGFloat = 400

    @Environment(\.dismiss) private var dismiss
    @Binding var film: FilmAppearance
    var isCard = false
    @State private var importing = false
    @State private var pickingImage = false
    @State private var selection: PhotosPickerItem?
    @State private var importFailed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    tintPalette
                    stampPicker
                    Divider()
                    patternControls
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle("Film")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        EffectControls(film: $film, isCard: isCard)
                    } label: {
                        Label("Effects", systemImage: "slider.horizontal.3").labelStyle(.titleOnly)
                    }
                    .accessibilityIdentifier("effects")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.height(Self.compactHeight), .large])
        .presentationDragIndicator(.visible)
        .photosPicker(isPresented: $pickingImage, selection: $selection, matching: .images,
                      preferredItemEncoding: .current)
        .task(id: selection) {
            guard let selection else { return }
            importing = true
            defer {
                if !Task.isCancelled {
                    self.selection = nil
                    importing = false
                }
            }
            do {
                guard let data = try await selection.loadTransferable(type: Data.self) else {
                    throw PhotoStamp.Failure.unreadable
                }
                let cutout = try await PhotoStamp().cutout(from: data)
                try Task.checkCancellation()
                film.stamp = .photo(cutout)
            } catch {
                if !Task.isCancelled { importFailed = true }
            }
        }
        .alert("Couldn’t load the stamp", isPresented: $importFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Choose a photo with a distinct subject or a transparent PNG. Your previous stamp is unchanged.")
        }
    }

    private var tintPalette: some View {
        HStack(spacing: 0) {
            Text("Tint").font(.subheadline.weight(.semibold))
                .padding(.trailing, 8)
            swatch("Clear", .clear)
            swatch("Teal", .teal)
            swatch("Blue", .blue)
            swatch("Purple", .purple)
            swatch("Pink", .pink)
            swatch("Orange", .orange)
            ColorPicker("Custom tint", selection: customTint, supportsOpacity: true)
                .labelsHidden()
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("customTint")
        }
    }

    // Start with visible color when switching from the clear preset.
    private var customTint: Binding<Color> {
        Binding(get: { film.tint == .clear ? .white : film.tint },
                set: { film.tint = $0 })
    }

    private func swatch(_ name: LocalizedStringKey, _ color: Color) -> some View {
        Button { film.tint = color } label: {
            Circle()
                .fill(color)
                .frame(width: 28, height: 28)
                .overlay {
                    if color == .clear {
                        Image(systemName: "nosign").font(.system(size: 25)).foregroundStyle(.secondary)
                    }
                }
                .padding(4)
                .overlay {
                    if film.tint == color { Circle().strokeBorder(.primary, lineWidth: 2) }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(film.tint == color ? .isSelected : [])
    }

    private var stampPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(film.treatment == .relief ? "Embossed stamp" : "Holographic stamp")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if importing { ProgressView("Cutting out…").font(.caption) }
                else if case .photo(let stamp) = film.stamp {
                    Image(uiImage: stamp).resizable().scaledToFit().frame(width: 30, height: 20)
                        .accessibilityLabel("Cutout preview")
                }
            }
            HStack(spacing: 8) {
                Button {
                    film.stamp = .none
                    film.checkerboard = false
                } label: {
                    stampLabel("None", symbol: "nosign", selected: film.stamp == .none)
                }
                Button { film.stamp = .reefFish } label: {
                    stampLabel("Reef fish", symbol: "fish", selected: film.stamp == .reefFish)
                }
                Button { film.stamp = .sparkles } label: {
                    stampLabel("Sparkles", symbol: "sparkles", selected: film.stamp == .sparkles)
                }
                Button { pickingImage = true } label: {
                    stampLabel("Photos", symbol: "photo", selected: photoSelected)
                }
                .accessibilityHint("Choose a transparent image or automatically cut out a photo subject.")
                .disabled(importing)
            }
            .buttonStyle(.plain)
        }
    }

    private var photoSelected: Bool {
        if case .photo = film.stamp { return true }
        return false
    }

    private func stampLabel(_ title: LocalizedStringKey, symbol: String, selected: Bool) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).font(.title3).frame(height: 24)
            Text(title).font(.caption.weight(.medium))
        }
        .frame(maxWidth: .infinity, minHeight: 62)
        .foregroundStyle(selected ? Color.accentColor : .primary)
        .background(selected ? Color.accentColor.opacity(0.12) : Color(.secondarySystemFill),
                    in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var patternControls: some View {
        VStack(spacing: 12) {
            Toggle("Checkerboard", systemImage: "checkerboard.rectangle", isOn: $film.checkerboard)
                .disabled(film.stamp == .none)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                patternSlider("Stamp size", value: $film.stampSize, in: 4...32)
                patternSlider("Spacing", value: $film.stampSpacing, in: 32...96)
            }
            .font(.subheadline)
            .foregroundStyle(film.checkerboard ? .primary : .secondary)
            .disabled(!film.checkerboard)
        }
    }

    private func patternSlider(_ title: LocalizedStringKey, value: Binding<CGFloat>,
                               in range: ClosedRange<CGFloat>) -> some View {
        let points = Text("\(Int(value.wrappedValue)) pt")
        return GridRow {
            Text(title).accessibilityHidden(true)
            Slider(value: value, in: range, step: 1) { Text(title) }
                .accessibilityValue(points)
            points
                .monospacedDigit()
                .frame(minWidth: 44, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }
}

#Preview("Checkerboard") {
    FilmSettingsSheet(film: .constant(.init(tint: .purple, stamp: .sparkles, checkerboard: true)))
}

#Preview("Clear film") {
    FilmSettingsSheet(film: .constant(.init()))
}
