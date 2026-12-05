import Combine
import CryptoKit
import Foundation

/// Validates a package against the manifest before it enters the session.
/// The set is persisted under the same key the web deck uses in localStorage,
/// but in `UserDefaults`: the two surfaces are separate, the rule is the same.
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

    func activePackages(in packages: [PatchPackage]) -> [PatchPackage] {
        packages.filter(isActive)
    }

    func activeBytes(in packages: [PatchPackage]) -> Int {
        activePackages(in: packages).reduce(0) { $0 + $1.size }
    }

    /// Verifies the package bytes against the manifest before staging it.
    /// Throws on a missing file, a size mismatch or a digest mismatch.
    @discardableResult
    func activate(
        _ package: PatchPackage,
        signature: ManifestSignature,
        bundle: Bundle = .main
    ) throws -> Bool {
        guard signature.isVerified else {
            throw PatchLibraryError.untrustedManifest(signature.detail)
        }
        guard let url = PatchLibrary.url(for: package, bundle: bundle) else {
            throw PatchLibraryError.packageMissing(package.file)
        }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard data.count == package.size else {
            throw PatchLibraryError.verificationFailed(
                "size \(data.count) ≠ \(package.size)"
            )
        }
        let digest = SHA256.hash(data: data)
            .map { String(format: "%02x", Int($0)) }
            .joined()
        guard digest == package.sha256 else {
            throw PatchLibraryError.verificationFailed("sha256 mismatch")
        }
        active.insert(package.id)
        persist()
        return true
    }

    func restore(_ package: PatchPackage) {
        guard active.remove(package.id) != nil else { return }
        persist()
    }

    func restoreAll() {
        guard !active.isEmpty else { return }
        active.removeAll()
        persist()
    }

    /// Drops persisted IDs that are no longer in the bundled manifest.
    func prune(known: Set<String>) {
        let filtered = active.intersection(known)
        guard filtered != active else { return }
        active = filtered
        persist()
    }

    private func persist() {
        defaults.set(active.sorted(), forKey: storageKey)
    }
}
