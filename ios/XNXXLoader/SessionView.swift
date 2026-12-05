import SwiftUI

struct SessionView: View {
    @ObservedObject var store: PatchStore
    @ObservedObject var session: PatchSession
    @Binding var tab: DeckTab
    @EnvironmentObject private var toast: ToastCenter
    @State private var confirmRestore = false

    private var applied: [PatchPackage] {
        session.activePackages(in: store.packages)
    }

    private var bytes: Int {
        session.activeBytes(in: store.packages)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                summary
                if applied.isEmpty {
                    emptyState
                } else {
                    appliedList
                    restoreAllButton
                }
                note
            }
            .padding(16)
            .padding(.bottom, 24)
            .frame(maxWidth: DeckTheme.maxContent)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .confirmationDialog(
            "Restore every staged package?",
            isPresented: $confirmRestore,
            titleVisibility: .visible
        ) {
            Button("Restore all", role: .destructive) {
                let count = applied.count
                session.restoreAll()
                Haptics.tap()
                toast.show("restored \(count) package\(count == 1 ? "" : "s")")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears the staged session. Package files stay in the app bundle.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            SectionLabel(text: "patch session")
            Text(applied.isEmpty ? "Nothing staged" : "\(applied.count) staged")
                .font(.system(size: 30, weight: .black))
                .tracking(-0.8)
                .foregroundStyle(DeckTheme.ink)
            Text("Every package is checked against the manifest size and SHA-256 before it enters the staged session.")
                .font(.system(size: 12))
                .foregroundStyle(DeckTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var summary: some View {
        DeckPanel {
            VStack(alignment: .leading, spacing: 11) {
                ProgressView(
                    value: Double(applied.count),
                    total: Double(max(store.packages.count, 1))
                )
                .tint(DeckTheme.orange)

                HStack(spacing: 12) {
                    StatTile(
                        label: "staged",
                        value: "\(applied.count)/\(store.packages.count)"
                    )
                    StatTile(label: "session bytes", value: DeckFormat.bytes(bytes))
                    StatTile(
                        label: "manifest",
                        value: store.signature.title,
                        tint: store.signature.tint
                    )
                }
            }
        }
    }

    private var emptyState: some View {
        DeckPanel {
            VStack(spacing: 10) {
                Image(systemName: "tray")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(DeckTheme.dim)

                Text("No packages staged")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(DeckTheme.ink)

                Text("Open the Patches tab and stage a sealed package. The app verifies the file before it enters the session.")
                    .font(.system(size: 11))
                    .foregroundStyle(DeckTheme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Button("Browse patches") {
                    tab = .patches
                }
                .buttonStyle(DeckPrimaryButtonStyle())
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }

    private var appliedList: some View {
        VStack(spacing: 8) {
            ForEach(applied) { package in
                HStack(spacing: 10) {
                    PatchThumbnail(
                        package: package,
                        image: store.thumbnail(for: package),
                        applied: true,
                        size: 46
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(package.name)
                            .font(.system(size: 12.5, weight: .heavy))
                            .foregroundStyle(DeckTheme.ink)
                            .lineLimit(1)
                        Text("\(package.scope) · \(package.byteCount)")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(DeckTheme.dim)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    Button("Restore") {
                        session.restore(package)
                        Haptics.tap()
                        toast.show("\(package.name) restored")
                    }
                    .buttonStyle(DeckGhostButtonStyle())
                    .accessibilityLabel("Restore \(package.name)")
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(DeckTheme.panel.opacity(0.82))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(DeckTheme.line, lineWidth: 1)
                )
            }
        }
    }

    private var restoreAllButton: some View {
        Button {
            confirmRestore = true
        } label: {
            Label("Restore all", systemImage: "arrow.counterclockwise")
        }
        .buttonStyle(DeckDangerButtonStyle())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var note: some View {
        DeckPanel {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(DeckTheme.amber)
                Text("Staging verifies a package and holds it in this app's session. Container writes require the signed SandboxAccess writer, which this build does not link.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DeckTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
