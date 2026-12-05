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
                try session.activate(package, signature: store.signature)
                report.verified += 1
                report.applied = package.id
            }

            session.restore(first)
            guard !session.isActive(first) else {
                throw Failure(message: "per-package restore left \(first.id) active")
            }
            try session.activate(first, signature: store.signature)

            let reloaded = PatchSession()
            guard reloaded.active == session.active else {
                throw Failure(message: "session did not persist across reload")
            }

            var rejectedUntrusted = false
            do {
                _ = try session.activate(first, signature: .invalid("self-test"))
            } catch is PatchLibraryError {
                rejectedUntrusted = true
            }
            guard rejectedUntrusted else {
                throw Failure(message: "untrusted manifest was accepted")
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
                _ = try session.activate(broken, signature: store.signature)
            } catch is PatchLibraryError {
                rejectedBroken = true
            }
            guard rejectedBroken else {
                throw Failure(message: "size mismatch was accepted")
            }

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
