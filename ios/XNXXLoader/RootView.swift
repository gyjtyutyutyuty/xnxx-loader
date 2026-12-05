import SwiftUI
import UIKit

enum DeckTab: String, Identifiable {
    case patches
    case session
    case device
    case routes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .patches: return "Patches"
        case .session: return "Session"
        case .device: return "Device"
        case .routes: return "Routes"
        }
    }

    var icon: String {
        switch self {
        case .patches: return "square.stack.3d.up.fill"
        case .session: return "checkmark.seal.fill"
        case .device: return "iphone"
        case .routes: return "arrow.triangle.branch"
        }
    }

    static var launchDefault: DeckTab {
        guard
            let raw = UserDefaults.standard.string(forKey: "deckTab"),
            let tab = DeckTab(rawValue: raw)
        else {
            return .patches
        }
        return tab
    }
}

struct RootView: View {
    @StateObject private var store = PatchStore()
    @StateObject private var session = PatchSession()
    @StateObject private var toast = ToastCenter()
    @State private var tab: DeckTab = .launchDefault
    @State private var backdrop: DeckBackdrop = .one

    var body: some View {
        ZStack(alignment: .bottom) {
            DeckBackground()

            VStack(spacing: 0) {
                AppHeader(store: store, session: session, backdrop: $backdrop)

                TabView(selection: $tab) {
                    PatchesView(
                        store: store,
                        session: session,
                        tab: $tab,
                        backdrop: $backdrop
                    )
                        .tag(DeckTab.patches)
                        .tabItem { Label(DeckTab.patches.title, systemImage: DeckTab.patches.icon) }

                    SessionView(store: store, session: session, tab: $tab)
                        .tag(DeckTab.session)
                        .tabItem { Label(DeckTab.session.title, systemImage: DeckTab.session.icon) }

                    DeviceView(store: store, session: session)
                        .tag(DeckTab.device)
                        .tabItem { Label(DeckTab.device.title, systemImage: DeckTab.device.icon) }

                    RoutesView()
                        .tag(DeckTab.routes)
                        .tabItem { Label(DeckTab.routes.title, systemImage: DeckTab.routes.icon) }
                }
                .tint(DeckTheme.orange)
            }

            if let message = toast.message {
                ToastView(message: message)
                    .padding(.bottom, 82)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
        .environmentObject(toast)
        .animation(.easeOut(duration: 0.22), value: toast.message)
        .task {
            store.load()
            session.reconcile()

            #if DEBUG
            if UserDefaults.standard.bool(forKey: "resetSession") {
                session.restoreAll()
            }
            if UserDefaults.standard.bool(forKey: "selftest") {
                SelfTest.run(store: store, session: session)
            }
            if UserDefaults.standard.bool(forKey: "seedSession"),
               store.signature.isVerified,
               let first = store.packages.first,
               !session.isActive(first) {
                try? session.activate(first)
            }
            #endif
        }
    }
}

struct AppHeader: View {
    @ObservedObject var store: PatchStore
    @ObservedObject var session: PatchSession
    @Binding var backdrop: DeckBackdrop

    var body: some View {
        HStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("XNXX")
                    .font(.system(size: 23, weight: .black))
                    .foregroundStyle(DeckTheme.ink)
                Text(".")
                    .font(.system(size: 23, weight: .black))
                    .foregroundStyle(DeckTheme.orange)
                Text("LOADER")
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(2.2)
                    .foregroundStyle(DeckTheme.orange)
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Image(systemName: session.active.isEmpty ? "circle.dashed" : "checkmark.seal.fill")
                    .font(.system(size: 11, weight: .bold))
                Text("\(session.active.count) staged")
                    .font(.system(size: 10, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(session.active.isEmpty ? DeckTheme.muted : DeckTheme.green)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(DeckTheme.panel.opacity(0.92)))
            .overlay(Capsule().strokeBorder(DeckTheme.line, lineWidth: 1))

            HStack(spacing: 6) {
                StatusDot(color: store.signature.tint)
                Text("iOS \(UIDevice.current.systemVersion)")
                    .font(.system(size: 10, weight: .bold))
                    .lineLimit(1)
                    .foregroundStyle(DeckTheme.muted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(DeckTheme.panel.opacity(0.92)))
            .overlay(Capsule().strokeBorder(DeckTheme.line, lineWidth: 1))

            Button {
                withAnimation(.easeInOut(duration: 0.45)) {
                    backdrop = backdrop.next
                }
            } label: {
                Image(systemName: "eye")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(DeckTheme.muted)
                    .frame(width: 29, height: 29)
                    .background(Circle().fill(DeckTheme.panel.opacity(0.92)))
                    .overlay(Circle().strokeBorder(DeckTheme.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Change backdrop")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            LinearGradient(
                colors: [Color.black.opacity(0.88), Color.black.opacity(0.48), .clear],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

struct ToastView: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(DeckTheme.orange)
            Text(message)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DeckTheme.ink)
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(DeckTheme.lineStrong, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
        .padding(.horizontal, 20)
    }
}
