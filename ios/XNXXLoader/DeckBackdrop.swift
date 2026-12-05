import Foundation
import UIKit

/// The three photo backdrops from the browser deck, loaded from the bundled
/// `assets/bg` folder. The enum is the native equivalent of the web `.bg`
/// stack and its eye toggle.
enum DeckBackdrop: Int, CaseIterable, Identifiable {
    case one
    case two
    case three

    var id: Int { rawValue }

    var file: String {
        switch self {
        case .one: return "bg-01.jpg"
        case .two: return "bg-02.jpg"
        case .three: return "bg-03.jpg"
        }
    }

    var label: String {
        switch self {
        case .one: return "Backdrop 1"
        case .two: return "Backdrop 2"
        case .three: return "Backdrop 3"
        }
    }

    var next: DeckBackdrop {
        let all = Self.allCases
        return all[(rawValue + 1) % all.count]
    }

    var image: UIImage? {
        let key = file as NSString
        if let cached = Self.cache.object(forKey: key) {
            return cached
        }
        guard let root = Bundle.main.resourceURL else { return nil }
        let url = root.appendingPathComponent("assets/bg/\(file)")
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        Self.cache.setObject(image, forKey: key)
        return image
    }

    private static let cache = NSCache<NSString, UIImage>()
}
