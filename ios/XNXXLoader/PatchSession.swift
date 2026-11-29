import Combine
import CryptoKit
import Foundation

/// Arms packages after the same size + SHA-256 check the web deck performs.
/// The set is persisted under the same key the deck uses in localStorage, but
/// in `UserDefaults`: the two surfaces are separate, the rule is the same.
@MainActor
final class PatchSession: ObservableObject {
    @Published private(set) var active: Set<String> = []

    private let storageKey = "xnxx.loader.active.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        active = Set(defaults.stringArray(forKey: storageKey) ?? [])
    }

    func isActive(_ package: PatchPackage) -> Bool {
        active.contains(package.id)
    }

    /// Verifies the package bytes against the manifest before arming it.
    /// Throws on a missing file, a size mismatch or a digest mismatch.
    @discardableResult
    func activate(_ package: PatchPackage, bundle: Bundle = .main) throws -> Bool {
        guard let url = PatchLibrary.url(for: package, bundle: bundle) else {
            throw PatchLibraryError.packageMissing(package.file)
        }
        let data = try Data(contentsOf: url)
        guard data.count == package.size else {
            throw PatchLibraryError.verificationFailed(
                "size \(data.count) ≠ \(package.size)"
            )
        }
        let digest = SHA256.hash(data: data)
            .map { String(format: "%02x", $0) }
            .joined()
        guard digest == package.sha256 else {
            throw PatchLibraryError.verificationFailed("sha256 mismatch")
        }
        active.insert(package.id)
        persist()
        return true
    }

    func deactivate(_ package: PatchPackage) {
        active.remove(package.id)
        persist()
    }

    func restoreAll() {
        active.removeAll()
        persist()
    }

    private func persist() {
        defaults.set(active.sorted(), forKey: storageKey)
    }
}
