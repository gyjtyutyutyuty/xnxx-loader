import Combine
import Foundation
import ImageIO
import SwiftUI
import UIKit

enum ManifestSignature: Equatable {
    case verified
    case unsigned(String)
    case invalid(String)

    var isVerified: Bool {
        if case .verified = self { return true }
        return false
    }

    var title: String {
        switch self {
        case .verified:
            return "signed"
        case .unsigned:
            return "unsigned"
        case .invalid:
            return "bad signature"
        }
    }

    var detail: String {
        switch self {
        case .verified:
            return "Ed25519 manifest verified against manifest.pub."
        case .unsigned(let reason):
            return reason
        case .invalid(let reason):
            return reason
        }
    }

    var tint: Color {
        switch self {
        case .verified:
            return DeckTheme.green
        case .unsigned:
            return DeckTheme.amber
        case .invalid:
            return DeckTheme.red
        }
    }
}

final class PatchStore: ObservableObject {
    @Published private(set) var manifest: PatchManifest?
    @Published private(set) var signature: ManifestSignature = .unsigned("not checked")
    @Published private(set) var loadError: String?

    private var previews: [String: UIImage] = [:]

    var packages: [PatchPackage] {
        manifest?.packages ?? []
    }

    var totalBytes: Int {
        packages.reduce(0) { $0 + $1.size }
    }

    var maxCount: Int {
        packages.filter { $0.scope == "FF MAX" }.count
    }

    var normalCount: Int {
        packages.filter { $0.scope == "FF NORMAL" }.count
    }

    var holoCount: Int {
        packages.filter { $0.tags.contains("holo") }.count
    }

    func load() {
        do {
            let loaded = try PatchLibrary.load()
            loadPreviews(for: loaded.packages)
            signature = PatchLibrary.verifySignature()
            loadError = nil
            manifest = loaded
        } catch {
            previews.removeAll()
            manifest = nil
            signature = .unsigned("manifest unavailable")
            loadError = error.localizedDescription
        }
    }

    func thumbnail(for package: PatchPackage) -> UIImage? {
        previews[package.id]
    }

    private func loadPreviews(for packages: [PatchPackage]) {
        previews.removeAll(keepingCapacity: true)
        for package in packages {
            guard let url = PatchLibrary.previewURL(for: package) else { continue }
            if let image = Self.downsample(url: url, maxPixel: 180) {
                previews[package.id] = image
            }
        }
    }

    private static func downsample(url: URL, maxPixel: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: image)
    }
}
