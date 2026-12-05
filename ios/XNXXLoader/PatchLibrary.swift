import Foundation
import CryptoKit

struct PatchPackage: Decodable, Identifiable {
    let id: String
    let name: String
    let scope: String
    let file: String
    let size: Int
    let sha256: String
    let tags: [String]
    let notes: String
    let preview: String?

    var byteCount: String {
        ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}

struct PatchManifest: Decodable {
    let generated: String
    let format: String
    let schema: Int
    let game: String
    let bundle: String
    let packages: [PatchPackage]
}

enum PatchLibraryError: Error, LocalizedError {
    case manifestMissing
    case packageMissing(String)
    case verificationFailed(String)
    case untrustedManifest(String)

    var errorDescription: String? {
        switch self {
        case .manifestMissing:
            return "patches/manifest.json is not in the app bundle. Run bash ios/stage-resources.sh before generating the project."
        case .packageMissing(let name):
            return "Patch package \(name) is not in the app bundle."
        case .verificationFailed(let reason):
            return "Package verification failed: \(reason)."
        case .untrustedManifest(let reason):
            return "Manifest signature is not trusted: \(reason)"
        }
    }
}

enum PatchLibrary {
    static func load(bundle: Bundle = .main) throws -> PatchManifest {
        guard let url = resourceURL("patches/manifest.json", bundle: bundle) else {
            throw PatchLibraryError.manifestMissing
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(PatchManifest.self, from: data)
    }

    static func url(for package: PatchPackage, bundle: Bundle = .main) -> URL? {
        resourceURL("patches/\(package.file)", bundle: bundle)
    }

    static func previewURL(for package: PatchPackage, bundle: Bundle = .main) -> URL? {
        guard let preview = package.preview else { return nil }
        return resourceURL(preview, bundle: bundle)
    }

    /// Verifies the bundled manifest with the same Ed25519 key the web deck
    /// embeds. The signature covers the exact bytes of manifest.json.
    static func verifySignature(bundle: Bundle = .main) -> ManifestSignature {
        guard
            let manifestURL = resourceURL("patches/manifest.json", bundle: bundle),
            let signatureURL = resourceURL("patches/manifest.sig", bundle: bundle),
            let publicKeyURL = resourceURL("patches/manifest.pub", bundle: bundle)
        else {
            return .unsigned("signature files missing")
        }

        do {
            let manifest = try Data(contentsOf: manifestURL)
            let signatureText = try String(contentsOf: signatureURL, encoding: .utf8)
            let publicKeyText = try String(contentsOf: publicKeyURL, encoding: .utf8)
            return verify(
                manifest: manifest,
                signatureText: signatureText,
                publicKeyText: publicKeyText
            )
        } catch {
            return .invalid(error.localizedDescription)
        }
    }

    /// Pure Ed25519 check over the exact manifest bytes. Exposed so the runtime
    /// self-test can prove that altered manifest bytes are rejected.
    static func verify(
        manifest: Data,
        signatureText: String,
        publicKeyText: String
    ) -> ManifestSignature {
        let signatureText = signatureText.trimmingCharacters(in: .whitespacesAndNewlines)
        let publicKeyText = publicKeyText.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let signature = Data(base64Encoded: signatureText, options: .ignoreUnknownCharacters) else {
            return .invalid("signature is not base64")
        }
        guard let publicKey = Data(base64Encoded: publicKeyText, options: .ignoreUnknownCharacters) else {
            return .invalid("public key is not base64")
        }

        do {
            let key = try Curve25519.Signing.PublicKey(rawRepresentation: publicKey)
            guard key.isValidSignature(signature, for: manifest) else {
                return .invalid("Ed25519 check failed")
            }
            return .verified
        } catch {
            return .invalid(error.localizedDescription)
        }
    }

    /// Checks one package file against its manifest size and SHA-256.
    /// Throws on a missing file, a size mismatch or a digest mismatch.
    static func verifyPackage(_ package: PatchPackage, bundle: Bundle = .main) throws {
        guard let url = url(for: package, bundle: bundle) else {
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
    }

    private static func resourceURL(_ path: String, bundle: Bundle) -> URL? {
        guard let root = bundle.resourceURL else { return nil }
        let url = root.appendingPathComponent(path)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
}
