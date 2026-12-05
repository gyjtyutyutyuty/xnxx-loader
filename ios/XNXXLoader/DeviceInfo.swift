import Darwin
import Foundation
import UIKit

struct DeviceInfo {
    let deviceName: String
    let model: String
    let machine: String
    let systemName: String
    let systemVersion: String
    let osBuild: String
    let idiom: String
    let screenPoints: String
    let screenPixels: String
    let scale: String
    let refreshRate: String
    let processorCount: String
    let physicalMemory: String
    let diskTotal: String
    let diskFree: String
    let thermal: String
    let lowPower: String
    let battery: String
    let locale: String
    let timeZone: String
    let appVersion: String

    static func current() -> DeviceInfo {
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true

        let screen = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.screen

        let screenPoints = screen.map { "\(Int($0.bounds.width)) × \(Int($0.bounds.height)) pt" } ?? "—"
        let screenPixels = screen.map { "\(Int($0.nativeBounds.width)) × \(Int($0.nativeBounds.height)) px" } ?? "—"
        let scale = screen.map { String(format: "%.0f×", $0.scale) } ?? "—"
        let refresh = screen.map { "\($0.maximumFramesPerSecond) Hz" } ?? "—"

        let home = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? home.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ])
        let total = values?.volumeTotalCapacity ?? 0
        let free = values?.volumeAvailableCapacityForImportantUsage ?? 0

        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let appBuild = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"

        return DeviceInfo(
            deviceName: device.name,
            model: device.model,
            machine: machineIdentifier(),
            systemName: device.systemName,
            systemVersion: device.systemVersion,
            osBuild: ProcessInfo.processInfo.operatingSystemVersionString,
            idiom: idiomName(device.userInterfaceIdiom),
            screenPoints: screenPoints,
            screenPixels: screenPixels,
            scale: scale,
            refreshRate: refresh,
            processorCount: "\(ProcessInfo.processInfo.processorCount) cores",
            physicalMemory: ByteCountFormatter.string(
                fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory),
                countStyle: .memory
            ),
            diskTotal: total > 0 ? ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .file) : "—",
            diskFree: free > 0 ? ByteCountFormatter.string(fromByteCount: free, countStyle: .file) : "—",
            thermal: thermalName(ProcessInfo.processInfo.thermalState),
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off",
            battery: batteryText(device),
            locale: Locale.current.identifier,
            timeZone: TimeZone.current.identifier,
            appVersion: "\(appVersion) (\(appBuild))"
        )
    }

    private static func machineIdentifier() -> String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"],
           !simulated.isEmpty {
            return simulated
        }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: info.machine) { raw in
            guard let base = raw.bindMemory(to: CChar.self).baseAddress else { return "—" }
            return String(cString: base)
        }
    }

    private static func idiomName(_ idiom: UIUserInterfaceIdiom) -> String {
        switch idiom {
        case .phone:
            return "iPhone"
        case .pad:
            return "iPad"
        case .tv:
            return "Apple TV"
        case .carPlay:
            return "CarPlay"
        case .mac:
            return "Mac"
        default:
            return "unknown"
        }
    }

    private static func thermalName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal:
            return "nominal"
        case .fair:
            return "fair"
        case .serious:
            return "serious"
        case .critical:
            return "critical"
        @unknown default:
            return "unknown"
        }
    }

    private static func batteryText(_ device: UIDevice) -> String {
        let state: String
        switch device.batteryState {
        case .charging:
            state = "charging"
        case .full:
            state = "full"
        case .unplugged:
            state = "on battery"
        default:
            state = "unknown"
        }
        guard device.batteryLevel >= 0 else { return state }
        return "\(Int((device.batteryLevel * 100).rounded()))% · \(state)"
    }
}
