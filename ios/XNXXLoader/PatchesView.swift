import SwiftUI
import UIKit

struct PatchesView: View {
    @ObservedObject var store: PatchStore
    @ObservedObject var session: PatchSession
    @Binding var tab: DeckTab
    @Binding var backdrop: DeckBackdrop
    @State private var filter: PatchFilter = .all
    @StateObject private var model = HeidiModelStore()

    enum PatchFilter: String, CaseIterable, Identifiable {
        case all
        case max
        case normal
        case holo

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "All"
            case .max: return "MAX"
            case .normal: return "Normal"
            case .holo: return "Holo"
            }
        }

        func matches(_ package: PatchPackage) -> Bool {
            switch self {
            case .all:
                return true
            case .max:
                return package.scope == "FF MAX"
            case .normal:
                return package.scope == "FF NORMAL"
            case .holo:
                return package.tags.contains("holo")
            }
        }
    }

    private var filtered: [PatchPackage] {
        store.packages.filter { filter.matches($0) }
    }

    private var sessionBytes: Int {
        session.activeBytes(in: store.packages)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero

                VStack(spacing: 12) {
                    sessionNote

                    if let error = store.loadError {
                        errorPanel(error)
                    }

                    sessionPanel
                    filterBar

                    if store.packages.isEmpty && store.loadError == nil {
                        loadingPanel
                    } else {
                        ForEach(filtered) { package in
                            PatchCard(package: package, store: store, session: session)
                        }
                    }

                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
            }
            .padding(.bottom, 28)
            .frame(maxWidth: DeckTheme.maxContent)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.clear)
        .task { model.loadIfNeeded() }
    }

    private var hero: some View {
        ZStack(alignment: .top) {
            heroBackdrop

            VStack(spacing: 0) {
                ZStack {
                    VStack(spacing: -22) {
                        Text("PATCH")
                            .font(.system(size: 86, weight: .black))
                            .tracking(-6)
                            .foregroundStyle(Color.white.opacity(0.055))
                        Text("DECK")
                            .font(.system(size: 86, weight: .black))
                            .tracking(-6)
                            .foregroundStyle(DeckTheme.orange.opacity(0.10))
                    }
                    .rotationEffect(.degrees(-5))
                    .offset(y: 18)
                    .allowsHitTesting(false)

                    HeidiModelView(store: model)
                        .frame(maxWidth: .infinity)
                        .frame(height: 392)
                }
                .frame(height: 400)

                heroCopy
            }
            .padding(.top, 4)
        }
        .frame(height: 552)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(alignment: .topTrailing) {
            Button {
                withAnimation(.easeInOut(duration: 0.45)) {
                    backdrop = backdrop.next
                }
            } label: {
                Image(systemName: "eye")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(DeckTheme.ink.opacity(0.82))
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(DeckTheme.panel.opacity(0.76)))
                    .overlay(Circle().strokeBorder(DeckTheme.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Change backdrop")
            .accessibilityValue("Backdrop \(backdrop.rawValue + 1)")
            .padding(.top, 12)
            .padding(.trailing, 14)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(DeckTheme.line, lineWidth: 1)
                .allowsHitTesting(false)
        )
    }

    private var heroBackdrop: some View {
        GeometryReader { geometry in
            ZStack {
                if let image = backdrop.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                        .saturation(0.95)
                        .contrast(1.03)
                        .brightness(-0.04)
                } else {
                    LinearGradient(
                        colors: [DeckTheme.panel, Color.black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.30),
                        Color.black.opacity(0.03),
                        Color.black.opacity(0.82),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                RadialGradient(
                    colors: [DeckTheme.pink.opacity(0.18), .clear],
                    center: .center,
                    startRadius: 10,
                    endRadius: geometry.size.width * 0.72
                )
                .blendMode(.screen)
            }
        }
        .accessibilityHidden(true)
    }

    private var heroCopy: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                StatusDot(color: DeckTheme.pink)
                Text("SANDBOX DECK")
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(2.1)
                Text("/")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(DeckTheme.dim)
                Text("18+")
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(DeckTheme.dim)
            }
            .foregroundStyle(DeckTheme.muted)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(DeckTheme.line, lineWidth: 1))

            Text("Sealed packages. Sandbox routes for iOS 12 → 27.4+.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DeckTheme.ink.opacity(0.84))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)

            HStack(spacing: 5) {
                heroStat("\(store.packages.count) sealed")
                heroStat("\(store.maxCount) MAX")
                heroStat("\(store.normalCount) NORMAL · \(store.holoCount) holo")
            }

            modelStatus
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 16)
    }

    private func heroStat(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 8.5, weight: .heavy))
            .tracking(0.7)
            .foregroundStyle(DeckTheme.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.white.opacity(0.055)))
            .overlay(Capsule().strokeBorder(DeckTheme.line, lineWidth: 1))
    }

    private var modelStatus: some View {
        HStack(spacing: 6) {
            StatusDot(color: modelTint)
            Text(modelLabel)
                .font(.system(size: 8.5, weight: .heavy))
                .tracking(1.7)
                .foregroundStyle(DeckTheme.dim)
        }
        .padding(.top, 2)
    }

    private var modelTint: Color {
        switch model.state {
        case .ready:
            return DeckTheme.green
        case .failed:
            return DeckTheme.red
        case .idle, .loading:
            return DeckTheme.amber
        }
    }

    private var modelLabel: String {
        switch model.state {
        case .ready:
            return "MODEL · READY"
        case .failed:
            return "MODEL · OFFLINE"
        case .idle:
            return "MODEL · STANDBY"
        case .loading:
            return "MODEL · LOADING"
        }
    }

    private var sessionNote: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(DeckTheme.amber)
            Text("Staging is session-only: packages are verified and held in this app, not written into the game container.")
                .font(.system(size: 10))
                .foregroundStyle(DeckTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
    }

    private func errorPanel(_ message: String) -> some View {
        DeckPanel {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(DeckTheme.red)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Library unavailable")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(DeckTheme.ink)
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundStyle(DeckTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var sessionPanel: some View {
        Button {
            tab = .session
        } label: {
            DeckPanel(padding: 12) {
                HStack(spacing: 11) {
                    ZStack {
                        Circle().fill(DeckTheme.orange.opacity(0.14))
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(DeckTheme.orange)
                    }
                    .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("PATCH SESSION")
                            .font(.system(size: 9, weight: .heavy))
                            .tracking(1.6)
                            .foregroundStyle(DeckTheme.dim)
                        Text(
                            session.active.isEmpty
                                ? "No packages staged"
                                : "\(session.active.count) staged · \(DeckFormat.bytes(sessionBytes))"
                        )
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(session.active.isEmpty ? DeckTheme.muted : DeckTheme.ink)
                    }

                    Spacer(minLength: 6)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(DeckTheme.dim)
                }
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
    }

    private var filterBar: some View {
        HStack(spacing: 6) {
            ForEach(PatchFilter.allCases) { item in
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { filter = item }
                } label: {
                    Text(item.title)
                        .font(.system(size: 10, weight: .heavy))
                        .tracking(1.0)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(
                                filter == item
                                    ? DeckTheme.orange.opacity(0.18)
                                    : Color.white.opacity(0.04)
                            )
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                filter == item
                                    ? DeckTheme.orange.opacity(0.45)
                                    : DeckTheme.line,
                                lineWidth: 1
                            )
                        )
                        .foregroundStyle(filter == item ? DeckTheme.orangeSoft : DeckTheme.muted)
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 4)

            Text("\(filtered.count)")
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .foregroundStyle(DeckTheme.dim)
        }
        .padding(.horizontal, 2)
    }

    private var loadingPanel: some View {
        DeckPanel {
            HStack(spacing: 10) {
                ProgressView().tint(DeckTheme.orange)
                Text("Opening sealed library…")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DeckTheme.muted)
                Spacer(minLength: 0)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            StatusDot(color: store.signature.tint)
            Text(
                store.signature.isVerified
                    ? "manifest signed · packages verified"
                    : "manifest \(store.signature.title)"
            )
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(DeckTheme.dim)
            .lineLimit(1)
            Spacer(minLength: 4)
            Text("XNXXPATCH v2")
                .font(.system(size: 9, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(DeckTheme.dim)
        }
        .padding(.top, 2)
    }
}
