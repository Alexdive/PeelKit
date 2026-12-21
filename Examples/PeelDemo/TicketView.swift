import SwiftUI

/// The stub, perforation and notches share one measurement.
struct TicketView: View {
    private let stubWidth: CGFloat = 70

    var body: some View {
        HStack(spacing: 0) {
            Text("ADMIT ONE")
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .tracking(1)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            Path { path in
                path.move(to: CGPoint(x: 0, y: 16))
                path.addLine(to: CGPoint(x: 0, y: 80))
            }
            .stroke(.white.opacity(0.65), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            .frame(width: 0)
            Image(systemName: "star.fill")
                .font(.title2)
                .frame(width: stubWidth)
        }
        .foregroundStyle(.white)
        .frame(width: 236, height: 96)
        .background(LinearGradient(colors: [
            Color(red: 1, green: 0.47, blue: 0.21), Color(red: 0.95, green: 0.19, blue: 0.16)
        ], startPoint: .topLeading, endPoint: .bottomTrailing), in: TicketOutline(stubWidth: stubWidth))
        .shadow(color: .red.opacity(0.16), radius: 9, y: 6)
    }

    private struct TicketOutline: Shape {
        let stubWidth: CGFloat

        func path(in rect: CGRect) -> Path {
            let ticket = Path(roundedRect: rect, cornerRadius: 15, style: .circular)
            let perforationX = rect.maxX - stubWidth

            func notch(at y: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: perforationX - 10, y: y - 10, width: 20, height: 20))
            }

            return ticket
                .subtracting(notch(at: rect.minY))
                .subtracting(notch(at: rect.maxY))
        }
    }
}
