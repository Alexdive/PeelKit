import SwiftUI

struct PullCue: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Text("Pull to peel")
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .fixedSize()
            Path { path in
                path.move(to: CGPoint(x: 67, y: 25))
                path.addCurve(to: CGPoint(x: 101, y: 68),
                              control1: CGPoint(x: 97, y: 27),
                              control2: CGPoint(x: 107, y: 45))
                path.move(to: CGPoint(x: 95, y: 59))
                path.addLine(to: CGPoint(x: 101, y: 68))
                path.addLine(to: CGPoint(x: 110, y: 61))
            }
            .stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
        .foregroundStyle(Color(red: 0.41, green: 0.45, blue: 0.54))
        .frame(width: 124, height: 80)
        // Align the arrow tip with the tab, relative to the button's right edge.
        .offset(x: 36, y: -59)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
