import Foundation
import SwiftUI

enum DeckTheme {
    static let ink = Color(red: 0.96, green: 0.95, blue: 0.93)
    static let muted = Color(red: 0.63, green: 0.60, blue: 0.65)
    static let dim = Color(red: 0.43, green: 0.41, blue: 0.45)
    static let line = Color.white.opacity(0.10)
    static let lineStrong = Color.white.opacity(0.18)
    static let panel = Color(red: 0.055, green: 0.055, blue: 0.070)
    static let orange = Color(red: 1.00, green: 0.416, blue: 0.000)
    static let orangeSoft = Color(red: 1.00, green: 0.541, blue: 0.239)
    static let pink = Color(red: 1.00, green: 0.180, blue: 0.494)
    static let green = Color(red: 0.322, green: 0.878, blue: 0.627)
    static let amber = Color(red: 1.00, green: 0.761, blue: 0.294)
    static let red = Color(red: 1.00, green: 0.361, blue: 0.423)

    static let corner: CGFloat = 18
    static let maxContent: CGFloat = 760
}

/// Native atmosphere: black glass, two radial pools, a faint orbital field and
/// a top-to-bottom veil. Everything is drawn once, so the app does not keep a
/// display link alive just for the background.
struct DeckBackground: View {
    var body: some View {
        GeometryReader { geometry in
            let longest = max(geometry.size.width, geometry.size.height)
            ZStack {
                Color(red: 0.031, green: 0.031, blue: 0.039)
                RadialGradient(
                    colors: [DeckTheme.pink.opacity(0.20), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: longest * 0.75
                )
                RadialGradient(
                    colors: [DeckTheme.orange.opacity(0.16), .clear],
                    center: .bottomLeading,
                    startRadius: 10,
                    endRadius: longest * 0.65
                )
                RingField().opacity(0.58)
                LinearGradient(
                    colors: [.black.opacity(0.16), .clear, .black.opacity(0.56)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private struct RingField: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.32)
            let base = min(size.width, size.height) * 0.22

            for index in 0..<4 {
                let radius = base * (1 + CGFloat(index) * 0.34)
                var path = Path()
                path.addEllipse(
                    in: CGRect(
                        x: center.x - radius,
                        y: center.y - radius * 0.30,
                        width: radius * 2,
                        height: radius * 0.60
                    )
                )
                context.stroke(
                    path,
                    with: .color(Color.white.opacity(0.05 - Double(index) * 0.01)),
                    lineWidth: 1
                )
            }

            for index in 0..<46 {
                let angle = Double(index) * 2.399963
                let radius = base * (1.15 + CGFloat(index % 7) * 0.16)
                let x = center.x + CGFloat(cos(angle)) * radius
                let y = center.y + CGFloat(sin(angle)) * radius * 0.30
                let rect = CGRect(x: x, y: y, width: 1.5, height: 1.5)
                context.fill(
                    Path(ellipseIn: rect),
                    with: .color(index % 6 == 0 ? DeckTheme.orange.opacity(0.45) : Color.white.opacity(0.10))
                )
            }
        }
        .allowsHitTesting(false)
    }
}

struct DeckPanel<Content: View>: View {
    private let padding: CGFloat
    private let content: () -> Content

    init(padding: CGFloat = 16, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: DeckTheme.corner, style: .continuous)
                    .fill(DeckTheme.panel.opacity(0.90))
            )
            .overlay(
                RoundedRectangle(cornerRadius: DeckTheme.corner, style: .continuous)
                    .strokeBorder(DeckTheme.line, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.38), radius: 22, x: 0, y: 14)
    }
}

struct DeckPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .heavy))
            .tracking(0.8)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .foregroundStyle(Color(red: 0.10, green: 0.04, blue: 0.01))
            .background(
                LinearGradient(
                    colors: [DeckTheme.orangeSoft, DeckTheme.orange],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: Capsule()
            )
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
            .shadow(color: DeckTheme.orange.opacity(0.22), radius: 8, y: 4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct DeckGhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .heavy))
            .tracking(0.8)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .foregroundStyle(DeckTheme.ink)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            .overlay(Capsule().strokeBorder(DeckTheme.lineStrong, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct DeckDangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .heavy))
            .tracking(0.8)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .foregroundStyle(DeckTheme.red)
            .background(Capsule().fill(DeckTheme.red.opacity(0.09)))
            .overlay(Capsule().strokeBorder(DeckTheme.red.opacity(0.32), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}
