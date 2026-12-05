import SwiftUI
import UIKit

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
                try session.activate(package, signature: store.signature)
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
