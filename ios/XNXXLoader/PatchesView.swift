import SwiftUI
import UIKit

struct PatchesView: View {
    @ObservedObject var store: PatchStore
    @ObservedObject var session: PatchSession
    @Binding var tab: DeckTab
    @State private var filter: PatchFilter = .all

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
            LazyVStack(spacing: 12) {
                hero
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
            .padding(.top, 10)
            .padding(.bottom, 28)
            .frame(maxWidth: DeckTheme.maxContent)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Color.clear)
    }

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            DeckTheme.orange.opacity(0.24),
                            DeckTheme.pink.opacity(0.13),
                            DeckTheme.panel,
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Text("XNXX")
                .font(.system(size: 116, weight: .black))
                .tracking(-6)
                .foregroundStyle(Color.white.opacity(0.035))
                .rotationEffect(.degrees(-10))
                .offset(x: 118, y: 6)
                .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    StatusDot(color: DeckTheme.pink)
                    Text("SEALED PATCH DECK")
                        .font(.system(size: 9, weight: .heavy))
                        .tracking(2.2)
                        .foregroundStyle(DeckTheme.muted)
                    DeckPill(text: "18+", tint: DeckTheme.dim)
                }

                VStack(alignment: .leading, spacing: -7) {
                    Text("XNXX")
                        .font(.system(size: 42, weight: .black))
                        .tracking(-2.4)
                        .foregroundStyle(DeckTheme.ink)
                    Text("LOADER")
                        .font(.system(size: 25, weight: .black))
                        .tracking(2.6)
                        .foregroundStyle(DeckTheme.orange)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("\(store.packages.count) sealed · \(store.maxCount) MAX · \(store.normalCount) NORMAL · \(store.holoCount) holo")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(DeckTheme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(DeckFormat.bytes(store.totalBytes)) · iOS \(UIDevice.current.systemVersion)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(DeckTheme.dim)
                        .lineLimit(1)
                }
            }
            .padding(18)
        }
        .frame(minHeight: 184)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(DeckTheme.line, lineWidth: 1)
        )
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

struct PatchCard: View {
    let package: PatchPackage
    @ObservedObject var store: PatchStore
    @ObservedObject var session: PatchSession
    @EnvironmentObject private var toast: ToastCenter

    @State private var busy = false
    @State private var error: String?

    private var applied: Bool {
        session.isActive(package)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PatchThumbnail(
                package: package,
                image: store.thumbnail(for: package),
                applied: applied
            )

            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(package.name)
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(DeckTheme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(package.byteCount)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(DeckTheme.dim)
                        .lineLimit(1)
                }

                HStack(spacing: 5) {
                    DeckPill(
                        text: package.scope,
                        tint: package.scope == "FF MAX" ? DeckTheme.orange : DeckTheme.pink
                    )
                    ForEach(package.tags.prefix(1), id: \.self) { tag in
                        DeckPill(text: tag)
                    }
                    if applied {
                        DeckPill(text: "staged", tint: DeckTheme.green)
                    }
                }

                Text(package.notes)
                    .font(.system(size: 11))
                    .foregroundStyle(DeckTheme.muted)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    toggleButton

                    Menu {
                        Button {
                            UIPasteboard.general.string = package.sha256
                            toast.show("SHA-256 copied")
                        } label: {
                            Label("Copy SHA-256", systemImage: "doc.on.doc")
                        }

                        if let url = PatchLibrary.url(for: package) {
                            ShareLink(item: url) {
                                Label("Share package", systemImage: "square.and.arrow.up")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(DeckTheme.muted)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color.white.opacity(0.05)))
                            .overlay(Circle().strokeBorder(DeckTheme.line, lineWidth: 1))
                    }

                    Spacer(minLength: 4)

                    Text(DeckFormat.shortHash(package.sha256))
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(DeckTheme.dim)
                        .lineLimit(1)
                }

                if let error {
                    Text(error)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(DeckTheme.red)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !applied && !store.signature.isVerified {
                    Text("Manifest signature failed. Staging is locked.")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(DeckTheme.red)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(applied ? DeckTheme.green.opacity(0.07) : DeckTheme.panel.opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(applied ? DeckTheme.green.opacity(0.30) : DeckTheme.line, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var toggleButton: some View {
        if applied {
            Button(action: toggle) { applyLabel }
                .buttonStyle(DeckGhostButtonStyle())
                .disabled(busy)
                .accessibilityLabel("Restore \(package.name)")
        } else {
            Button(action: toggle) { applyLabel }
                .buttonStyle(DeckPrimaryButtonStyle())
                .disabled(busy || !store.signature.isVerified)
                .accessibilityLabel("Stage \(package.name)")
        }
    }

    private var applyLabel: some View {
        HStack(spacing: 5) {
            if busy {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.black.opacity(0.72))
            } else {
                Image(systemName: applied ? "arrow.counterclockwise" : "checkmark.shield.fill")
            }
            Text(busy ? "VERIFYING" : applied ? "RESTORE" : "STAGE")
        }
    }

    private func toggle() {
        if applied {
            session.restore(package)
            Haptics.tap()
            toast.show("\(package.name) restored")
            return
        }

        guard store.signature.isVerified else {
            error = "Manifest signature failed. Staging is locked."
            Haptics.warning()
            toast.show("Signature check failed")
            return
        }

        busy = true
        error = nil

        DispatchQueue.main.async {
            do {
                try session.activate(package)
                Haptics.success()
                toast.show("\(package.name) staged in session · sha ok")
            } catch {
                self.error = error.localizedDescription
                Haptics.warning()
                toast.show("\(package.name) refused")
            }
            busy = false
        }
    }
}
