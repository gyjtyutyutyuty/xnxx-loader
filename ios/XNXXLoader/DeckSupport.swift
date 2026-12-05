import Combine
import Foundation
import UIKit

final class ToastCenter: ObservableObject {
    @Published private(set) var message: String?

    private var generation = 0

    func show(_ message: String) {
        self.message = message
        generation += 1
        let current = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            guard let self, self.generation == current else { return }
            self.message = nil
        }
    }
}

enum DeckFormat {
    static func bytes(_ value: Int) -> String {
        guard value > 0 else { return "0 B" }
        return ByteCountFormatter.string(fromByteCount: Int64(value), countStyle: .file)
    }

    static func shortHash(_ value: String) -> String {
        String(value.prefix(10)) + "…"
    }
}

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
