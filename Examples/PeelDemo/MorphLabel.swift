import SwiftUI

/// Both words keep their own center. New letters arrive 12 ms apart.
struct MorphLabel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title2) private var textSize: CGFloat = 24
    let saved: Bool

    var body: some View {
        ZStack {
            word("Save", visible: !saved)
            word("Saved", visible: saved)
        }
        .font(.system(size: min(textSize, 48), weight: .semibold))
        .tracking(-0.2)
        .accessibilityHidden(true)
    }

    private func word(_ title: String, visible: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(title.enumerated()), id: \.offset) { index, character in
                let delay = visible ? Double(index) * 0.012 : 0
                Text(verbatim: String(character))
                    .opacity(visible ? 1 : 0)
                    .blur(radius: visible || reduceMotion ? 0 : 5)
                    .animation(reduceMotion ? nil : .easeOut(duration: visible ? 0.22 : 0.15).delay(delay),
                               value: visible)
                    .scaleEffect(visible || reduceMotion ? 1 : 0.55)
                    .animation(reduceMotion ? nil : (visible
                        ? .spring(response: 0.26, dampingFraction: 0.72).delay(delay)
                        : .easeIn(duration: 0.2)), value: visible)
            }
        }
    }
}
