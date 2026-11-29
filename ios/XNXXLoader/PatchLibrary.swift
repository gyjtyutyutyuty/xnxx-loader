import Foundation

struct PatchPackage: Decodable, Identifiable {
    let id: String
    let collection: String
    let name: String
    let scope: String
    let file: String
    let size: Int
    let sha256: String
    let targets: [String]
    let tags: [String]
    let notes: String
    let keyMode: String
    let preview: String?
    let packageID: String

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

    var errorDescription: String? {
        switch self {
        case .manifestMissing:
            return "Web/patches/manifest.json is not in the app bundle. Run the web build and copy public/ into ios/XNXXLoader/Web."
        case .packageMissing(let name):
            return "Patch package \(name) is not in the app bundle."
        case .verificationFailed(let reason):
            return "Package verification failed: \(reason)."
        }
    }
}

enum PatchLibrary {
    static func load(bundle: Bundle = .main) throws -> PatchManifest {
        guard let url = bundle.url(
            forResource: "manifest",
            withExtension: "json",
            subdirectory: "Web/patches"
        ) else {
            throw PatchLibraryError.manifestMissing
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(PatchManifest.self, from: data)
    }

    static func url(for package: PatchPackage, bundle: Bundle = .main) -> URL? {
        bundle.url(
            forResource: package.file,
            withExtension: nil,
            subdirectory: "Web/patches"
        )
    }
}
