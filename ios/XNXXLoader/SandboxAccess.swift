import Foundation

enum SandboxAccessError: Error, LocalizedError {
    case noChain(IOSVersion)
    case notIntegrated(SandboxBackend)

    var errorDescription: String? {
        switch self {
        case .noChain(let version):
            return "iOS \(version) has no local sandbox chain."
        case .notIntegrated(let backend):
            return "\(backend.displayName) is not linked into this target. The routing layer selected it; the writer lives in the Xiter access sources."
        }
    }
}

/// The contract the writer implements. The deck only resolves the route and
/// reports it; granting a container is a separate, signed capability.
protocol SandboxAccess {
    var backend: SandboxBackend { get }
    var isAvailable: Bool { get }
    func grantContainer(for bundleID: String) throws -> URL
}

/// The default target ships without a kernel primitive. It fails closed and
/// reports which backend the route table selected.
struct NullSandboxAccess: SandboxAccess {
    let backend: SandboxBackend

    var isAvailable: Bool { false }

    func grantContainer(for bundleID: String) throws -> URL {
        throw SandboxAccessError.notIntegrated(backend)
    }
}

enum SandboxRouter {
    static func access(for version: IOSVersion = .current) -> SandboxAccess {
        let route = ExploitCompatibility.resolve(version)
        guard route.status != .unsupported else {
            return NullSandboxAccess(backend: SandboxBackend.none)
        }
        return NullSandboxAccess(backend: route.id)
    }

    /// Preflight report for the native console. It never claims a write.
    static func preflight(for version: IOSVersion = .current) -> String {
        let route = ExploitCompatibility.resolve(version)
        return [
            "iOS \(version) · \(route.status.rawValue)",
            "chain: \(route.chain)",
            "sandbox: \(route.sandbox)",
            "container: \(route.container)",
            "app group: \(route.appGroup)",
            "builds: \(route.builds)",
            route.note,
        ].joined(separator: "\n")
    }
}
