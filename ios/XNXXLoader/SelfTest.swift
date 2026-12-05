#if DEBUG
import Foundation

enum SelfTest {
    struct Report: Codable {
        var ok: Bool
        var packages: Int
        var verified: Int
        var signature: String
        var applied: String?
        var restored: Bool
        var routeChecks: Int
        var error: String?
        var finishedAt: String
    }

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func run(store: PatchStore, session: PatchSession) {
        var report = Report(
            ok: false,
            packages: store.packages.count,
            verified: 0,
            signature: store.signature.title,
            applied: nil,
            restored: false,
            routeChecks: 0,
            error: nil,
            finishedAt: ISO8601DateFormatter().string(from: Date())
        )

        do {
            guard !store.packages.isEmpty else {
                throw PatchLibraryError.manifestMissing
            }
            guard store.signature.isVerified else {
                report.error = "manifest signature: \(store.signature.detail)"
                write(report)
                return
            }
            guard let first = store.packages.first else {
                throw PatchLibraryError.manifestMissing
            }

            for package in store.packages {
                try session.activate(package)
                report.verified += 1
                report.applied = package.id
            }

            session.restore(first)
            guard !session.isActive(first) else {
                throw Failure(message: "per-package restore left \(first.id) active")
            }
            try session.activate(first)

            let reloaded = PatchSession()
            guard reloaded.active == session.active else {
                throw Failure(message: "session did not persist across reload")
            }

            let suiteName = "xnxx.selftest.reconcile"
            guard let suite = UserDefaults(suiteName: suiteName) else {
                throw Failure(message: "could not open reconciliation defaults")
            }
            suite.removePersistentDomain(forName: suiteName)
            suite.set([first.id, "ghost-package"], forKey: PatchSession.storageKey)
            let stale = PatchSession(defaults: suite)
            stale.reconcile()
            guard stale.active == Set([first.id]) else {
                throw Failure(
                    message: "reconcile kept a package that is not in the signed manifest"
                )
            }
            suite.removePersistentDomain(forName: suiteName)

            guard
                let manifestURL = Bundle.main.url(
                    forResource: "manifest",
                    withExtension: "json",
                    subdirectory: "patches"
                ),
                let signatureURL = Bundle.main.url(
                    forResource: "manifest",
                    withExtension: "sig",
                    subdirectory: "patches"
                ),
                let keyURL = Bundle.main.url(
                    forResource: "manifest",
                    withExtension: "pub",
                    subdirectory: "patches"
                )
            else {
                throw Failure(message: "manifest signature fixtures are missing")
            }

            let manifestData = try Data(contentsOf: manifestURL)
            let signatureText = try String(contentsOf: signatureURL, encoding: .utf8)
            let keyText = try String(contentsOf: keyURL, encoding: .utf8)
            let valid = PatchLibrary.verify(
                manifest: manifestData,
                signatureText: signatureText,
                publicKeyText: keyText
            )
            guard valid.isVerified else {
                throw Failure(message: "bundled manifest fixture did not verify")
            }

            guard !manifestData.isEmpty else {
                throw Failure(message: "manifest fixture is empty")
            }
            var tampered = manifestData
            tampered[0] ^= 0xFF
            let altered = PatchLibrary.verify(
                manifest: tampered,
                signatureText: signatureText,
                publicKeyText: keyText
            )
            guard !altered.isVerified else {
                throw Failure(message: "a tampered manifest was accepted")
            }

            let broken = PatchPackage(
                id: first.id,
                name: first.name,
                scope: first.scope,
                file: first.file,
                size: first.size + 1,
                sha256: first.sha256,
                tags: first.tags,
                notes: first.notes,
                preview: first.preview
            )
            var rejectedBroken = false
            do {
                try PatchLibrary.verifyPackage(broken)
            } catch is PatchLibraryError {
                rejectedBroken = true
            }
            guard rejectedBroken else {
                throw Failure(message: "size mismatch was accepted")
            }

            let routeChecks: [(IOSVersion, SandboxBackend, RouteStatus)] = [
                (IOSVersion(major: 11, minor: 3, patch: 0), SandboxBackend.none, .unsupported),
                (IOSVersion(major: 12, minor: 0, patch: 0), .checkm8, .legacy),
                (IOSVersion(major: 14, minor: 8, patch: 1), .checkm8, .legacy),
                (IOSVersion(major: 15, minor: 0, patch: 0), .dopamine, .legacy),
                (IOSVersion(major: 16, minor: 7, patch: 10), .dopamine, .legacy),
                (IOSVersion(major: 17, minor: 0, patch: 0), .kernel, .verified),
                (IOSVersion(major: 18, minor: 7, patch: 2), .kernel, .unverified),
                (IOSVersion(major: 26, minor: 0, patch: 0), .badQuery, .verified),
                (IOSVersion(major: 26, minor: 7, patch: 0), .worseQuery, .verified),
                (IOSVersion(major: 27, minor: 3, patch: 0), .worseQuery, .experimental),
                (IOSVersion(major: 27, minor: 4, patch: 0), SandboxBackend.none, .unsupported),
            ]
            for (version, backend, status) in routeChecks {
                let route = ExploitCompatibility.resolve(version)
                guard route.id == backend, route.status == status else {
                    throw Failure(
                        message: "route mismatch at \(version): "
                            + "\(route.id.rawValue)/\(route.status.rawValue)"
                    )
                }
            }
            report.routeChecks = routeChecks.count

            let allApplied = store.packages.allSatisfy { session.isActive($0) }
            session.restoreAll()
            report.restored = session.active.isEmpty
            report.ok = allApplied && report.restored
        } catch {
            report.error = error.localizedDescription
            session.restoreAll()
        }

        write(report)
    }

    private static func write(_ report: Report) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(report) else { return }

        let directory = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let url = directory.appendingPathComponent("selftest.json")
        try? data.write(to: url, options: .atomic)

        if let text = String(data: data, encoding: .utf8) {
            print("XNXXSELFTEST \(text)")
        }
    }
}
#endif
