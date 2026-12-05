import SwiftUI

struct RoutesView: View {
    private var current: SandboxRoute {
        ExploitCompatibility.resolveCurrent()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                header
                legend
                ForEach(ExploitCompatibility.routes, id: \.id) { route in
                    RouteCard(route: route, isCurrent: route.id == current.id)
                }
                footer
            }
            .padding(16)
            .padding(.bottom, 24)
            .frame(maxWidth: DeckTheme.maxContent)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            SectionLabel(text: "sandbox routes")
            Text("iOS 12 → 27.4+")
                .font(.system(size: 30, weight: .black))
                .tracking(-0.8)
                .foregroundStyle(DeckTheme.ink)
            Text("The native resolver returns the same six chains as the web deck. This build is on \(current.chain).")
                .font(.system(size: 12))
                .foregroundStyle(DeckTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem(color: DeckTheme.green, label: "verified")
            legendItem(color: DeckTheme.amber, label: "edge / legacy")
            legendItem(color: DeckTheme.red, label: "blocked")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
    }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            StatusDot(color: color)
            Text(label.uppercased())
                .font(.system(size: 8, weight: .heavy))
                .tracking(1.0)
                .foregroundStyle(DeckTheme.dim)
        }
    }

    private var footer: some View {
        DeckPanel {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(DeckTheme.orange)
                Text("The deck never writes to a game container. SandboxRouter returns a fail-closed NullSandboxAccess; the writer is a separate signed capability.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DeckTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
