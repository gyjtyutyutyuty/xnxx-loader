import SwiftUI

struct DeviceView: View {
    @ObservedObject var store: PatchStore
    @ObservedObject var session: PatchSession
    @State private var info = DeviceInfo.current()
    @State private var showPreflight = false

    private var route: SandboxRoute {
        ExploitCompatibility.resolveCurrent()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                hero
                RouteCard(route: route, isCurrent: true)
                systemSection
                screenSection
                hardwareSection
                manifestSection
                preflightSection
            }
            .padding(16)
            .padding(.bottom, 24)
            .frame(maxWidth: DeckTheme.maxContent)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .onAppear {
            info = .current()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            SectionLabel(text: "device info")
            Text(info.idiom == "iPad" ? "This iPad" : "This iPhone")
                .font(.system(size: 30, weight: .black))
                .tracking(-0.8)
                .foregroundStyle(DeckTheme.ink)
            Text("Native resolver · \(info.systemName) \(info.systemVersion)")
                .font(.system(size: 12))
                .foregroundStyle(DeckTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hero: some View {
        DeckPanel {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(info.deviceName)
                        .font(.system(size: 22, weight: .black))
                        .tracking(-0.4)
                        .foregroundStyle(DeckTheme.ink)
                        .lineLimit(1)
                    Text("\(info.model) · \(info.machine)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(DeckTheme.muted)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        DeckPill(text: "iOS \(info.systemVersion)", tint: DeckTheme.orange)
                        DeckPill(text: route.status.label, tint: route.status.tint)
                    }
                }

                Spacer(minLength: 4)

                Button {
                    info = .current()
                    Haptics.tap()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.white.opacity(0.05)))
                        .overlay(Circle().strokeBorder(DeckTheme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .foregroundStyle(DeckTheme.muted)
                .accessibilityLabel("Refresh device info")
            }
        }
    }

    private var systemSection: some View {
        section("system") {
            cells([
                ("device", info.deviceName),
                ("model", info.model),
                ("identifier", info.machine),
                ("system", "\(info.systemName) \(info.systemVersion)"),
                ("build", info.osBuild),
                ("idiom", info.idiom),
                ("locale", info.locale),
                ("time zone", info.timeZone),
                ("app", info.appVersion),
            ], monospaced: true)
        }
    }

    private var screenSection: some View {
        section("screen") {
            cells([
                ("points", info.screenPoints),
                ("pixels", info.screenPixels),
                ("scale", info.scale),
                ("refresh", info.refreshRate),
            ])
        }
    }

    private var hardwareSection: some View {
        section("hardware") {
            cells([
                ("cpu", info.processorCount),
                ("memory", info.physicalMemory),
                ("storage total", info.diskTotal),
                ("storage free", info.diskFree),
                ("thermal", info.thermal),
                ("low power", info.lowPower),
                ("battery", info.battery),
                ("session", "\(session.active.count) staged"),
            ])
        }
    }

    private var manifestSection: some View {
        section("manifest") {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    DeckPill(text: store.signature.title, tint: store.signature.tint)
                    Spacer(minLength: 4)
                    Text("\(store.packages.count) packages · \(DeckFormat.bytes(store.totalBytes))")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(DeckTheme.dim)
                }

                cells([
                    ("format", store.manifest?.format ?? "—"),
                    ("schema", store.manifest.map { String($0.schema) } ?? "—"),
                    ("game", store.manifest?.game ?? "—"),
                    ("bundle", store.manifest?.bundle ?? "—"),
                    ("generated", store.manifest?.generated ?? "—"),
                    ("feed", "bundled"),
                ], monospaced: true)

                Text(store.signature.detail)
                    .font(.system(size: 10))
                    .foregroundStyle(store.signature.isVerified ? DeckTheme.green : DeckTheme.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var preflightSection: some View {
        DeckPanel {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    withAnimation(.easeOut(duration: 0.18)) {
                        showPreflight.toggle()
                    }
                } label: {
                    HStack {
                        SectionLabel(text: "sandbox preflight")
                        Spacer(minLength: 6)
                        Image(systemName: showPreflight ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(DeckTheme.dim)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if showPreflight {
                    Text(SandboxRouter.preflight())
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(DeckTheme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionLabel(text: title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cells(_ items: [(String, String)], monospaced: Bool = false) -> some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
            spacing: 8
        ) {
            ForEach(items.indices, id: \.self) { index in
                InfoCell(label: items[index].0, value: items[index].1, monospaced: monospaced)
            }
        }
    }
}
