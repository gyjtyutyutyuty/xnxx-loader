import Combine
import Foundation

/// Validates a package against the manifest before it enters the session.
/// The set is persisted under the same key the web deck uses in localStorage,
/// but in `UserDefaults`: the two surfaces are separate, the rule is the same.
final class PatchSession: ObservableObject {
    @Published private(set) var active: Set<String> = []

    static let storageKey = "xnxx.loader.active.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        active = Set(defaults.stringArray(forKey: Self.storageKey) ?? [])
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

    /// Verifies the bundled manifest and the package bytes before staging.
    /// Throws on a missing file, a size mismatch or a digest mismatch.
    /// The caller cannot supply a trusted signature: the session reads and
    /// verifies `manifest.sig` against `manifest.pub` itself.
    func activate(_ package: PatchPackage, bundle: Bundle = .main) throws {
        let signature = PatchLibrary.verifySignature(bundle: bundle)
        guard signature.isVerified else {
            throw PatchLibraryError.untrustedManifest(signature.detail)
        }

        let manifest = try PatchLibrary.load(bundle: bundle)
        guard let canonical = manifest.packages.first(where: { $0.id == package.id }),
              canonical.file == package.file,
              canonical.size == package.size,
              canonical.sha256 == package.sha256
        else {
            throw PatchLibraryError.verificationFailed(
                "\(package.id) does not match the signed manifest"
            )
        }

        try PatchLibrary.verifyPackage(canonical, bundle: bundle)
        active.insert(canonical.id)
        persist()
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

    /// Re-checks every persisted id against the currently signed manifest and
    /// package bytes. A package removed or replaced by an app update is dropped
    /// instead of being reported as staged. A missing or untrusted manifest
    /// leaves the persisted set untouched, so a transient load failure does not
    /// wipe the session.
    func reconcile(bundle: Bundle = .main) {
        guard !active.isEmpty else { return }
        guard PatchLibrary.verifySignature(bundle: bundle).isVerified else { return }
        guard let manifest = try? PatchLibrary.load(bundle: bundle) else { return }

        let canonical = manifest.packages.reduce(into: [String: PatchPackage]()) {
            $0[$1.id] = $1
        }
        let verified = Set(active.filter { id in
            guard let package = canonical[id] else { return false }
            return (try? PatchLibrary.verifyPackage(package, bundle: bundle)) != nil
        })
        guard verified != active else { return }
        active = verified
        persist()
    }

    private func persist() {
        defaults.set(active.sorted(), forKey: Self.storageKey)
    }
}
