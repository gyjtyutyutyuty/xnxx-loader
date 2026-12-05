import SwiftUI
import UIKit

struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .heavy))
            .tracking(2.2)
            .foregroundStyle(DeckTheme.dim)
    }
}

struct StatusDot: View {
    let color: Color

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .shadow(color: color.opacity(0.65), radius: 4)
            .accessibilityHidden(true)
    }
}

struct DeckPill: View {
    let text: String
    var tint: Color = DeckTheme.muted

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9, weight: .heavy))
            .tracking(1.0)
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(tint.opacity(0.10)))
            .overlay(Capsule().strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }
}

struct StatTile: View {
    let label: String
    let value: String
    var tint: Color = DeckTheme.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 17, weight: .black))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label.uppercased())
                .font(.system(size: 8, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(DeckTheme.dim)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct InfoCell: View {
    let label: String
    let value: String
    var monospaced: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 8.5, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(DeckTheme.dim)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: monospaced ? .monospaced : .default))
                .foregroundStyle(DeckTheme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.78)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.035)))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(DeckTheme.line, lineWidth: 1)
        )
    }
}

struct PatchThumbnail: View {
    let package: PatchPackage
    let image: UIImage?
    var applied: Bool = false
    var size: CGFloat = 58

    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [DeckTheme.orange.opacity(0.26), DeckTheme.pink.opacity(0.18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
            } else {
                Image(systemName: package.tags.contains("holo") ? "sparkles" : "square.stack.3d.up.fill")
                    .font(.system(size: size * 0.34, weight: .light))
                    .foregroundStyle(DeckTheme.ink.opacity(0.62))
            }

            if applied {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(DeckTheme.green)
                    .background(Circle().fill(Color.black.opacity(0.55)))
                    .padding(3)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(DeckTheme.line, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }
}

struct RouteFact: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 8, weight: .heavy))
                .tracking(1.1)
                .foregroundStyle(DeckTheme.dim)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DeckTheme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct RouteCard: View {
    let route: SandboxRoute
    var isCurrent: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                StatusDot(color: route.status.tint)
                Text(route.status.label.uppercased())
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(route.status.tint)
                if isCurrent {
                    DeckPill(text: "current", tint: DeckTheme.orange)
                }
                Spacer(minLength: 6)
                Text(route.range)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(DeckTheme.muted)
                    .lineLimit(1)
            }

            Text(route.chain)
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(DeckTheme.ink)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                spacing: 8
            ) {
                RouteFact(label: "sandbox", value: route.sandbox)
                RouteFact(label: "container", value: route.container)
                RouteFact(label: "app group", value: route.appGroup)
                RouteFact(label: "builds", value: route.builds)
            }

            Text(route.note)
                .font(.system(size: 11))
                .foregroundStyle(DeckTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isCurrent ? DeckTheme.orange.opacity(0.07) : DeckTheme.panel.opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isCurrent ? DeckTheme.orange.opacity(0.32) : DeckTheme.line, lineWidth: 1)
        )
    }
}

extension RouteStatus {
    var tint: Color {
        switch self {
        case .verified:
            return DeckTheme.green
        case .experimental, .unverified, .legacy:
            return DeckTheme.amber
        case .unsupported:
            return DeckTheme.red
        }
    }
}
