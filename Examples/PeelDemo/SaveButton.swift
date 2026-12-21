import SwiftUI

extension DemoSample {
    // The capsule and rounded rectangle keep the same frame and view identity.
    var buttonShape: RoundedRectangle {
        switch self {
        case .circle: RoundedRectangle(cornerRadius: 48, style: .circular)
        case .capsule: RoundedRectangle(cornerRadius: 42, style: .circular)
        default: RoundedRectangle(cornerRadius: 16, style: .continuous)
        }
    }
}

/// Just the visible button. PeelKit can sample this face without its press shadow.
struct SaveButtonFace: View {
    let sample: DemoSample
    let isSaved: Bool

    private var shape: RoundedRectangle { sample.buttonShape }

    var body: some View {
        Group {
            if sample == .circle {
                Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                    .font(.title.weight(.semibold))
                    .frame(width: 96, height: 96)
            } else {
                MorphLabel(saved: isSaved)
                    .frame(width: 220, height: 84)
            }
        }
        .foregroundStyle(.white)
        .background {
            shape.fill(LinearGradient(colors: [
                Color(red: 79/255, green: 123/255, blue: 1),
                Color(red: 43/255, green: 89/255, blue: 234/255)
            ], startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.strokeBorder(Color(red: 36/255, green: 67/255, blue: 181/255), lineWidth: 1.5)
                shape.inset(by: 1.5).strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.22), .clear],
                                   startPoint: .top, endPoint: .center), lineWidth: 1
                )
            }
            .shadow(color: Color(red: 20/255, green: 30/255, blue: 80/255).opacity(0.14),
                    radius: 0.5, y: 1)
        }
        .contentShape(shape)
    }
}

/// Scale the whole label so the film follows the button during a press.
struct SavePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let shape: RoundedRectangle

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let animation: Animation = pressed
            ? .easeOut(duration: 0.12)
            : .spring(response: 0.34, dampingFraction: 0.62)

        configuration.label
            .background {
                shape.inset(by: pressed ? 5 : 8)
                    .fill(Color(red: 42/255, green: 88/255, blue: 233/255).opacity(0.55))
                    .blur(radius: pressed ? 4.5 : 9)
                    .offset(y: pressed ? 4 : 8)
            }
            .scaleEffect(pressed && !reduceMotion ? 0.965 : 1)
            .animation(reduceMotion ? nil : animation, value: pressed)
    }
}
