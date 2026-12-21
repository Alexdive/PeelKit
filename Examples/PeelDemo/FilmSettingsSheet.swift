import PeelKit
import PhotosUI
import SwiftUI

/// Shared by the examples so editing or dismissing the sheet never resets a peel.
struct FilmAppearance {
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
            let data = try? await selection.loadTransferable(type: Data.self)
            guard !Task.isCancelled else { return }
            self.selection = nil
            if let data, let image = UIImage(data: data) {
                film.stamp = .photo(image)
            } else {
                importFailed = true
            }
        }
        .alert("Couldn’t load the stamp", isPresented: $importFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Try a PNG with a transparent background.")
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
            Text("Holographic stamp").font(.subheadline.weight(.semibold))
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
                .accessibilityHint("Choose an image with a transparent background.")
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
