import Foundation

enum ServicePhase: String {
    case idle, probing, starting, sharing, stopping, unavailable
}

struct HotspotSnapshot {
    let phase: ServicePhase
    let detail: String
    let wifiIPv4: String
    let bridgeIPv4: String
    let external: [String]

    init(_ reply: [String: Any] = [:]) {
        phase = ServicePhase(rawValue: reply["phase"] as? String ?? "") ?? .unavailable
        detail = reply["detail"] as? String ?? "Checking the SevenSeas companion."
        wifiIPv4 = reply["wifiIPv4"] as? String ?? ""
        bridgeIPv4 = reply["bridgeIPv4"] as? String ?? ""
        external = reply["external"] as? [String] ?? []
    }

    var title: String {
        switch phase {
        case .idle: return "Idle"
        case .probing: return "Checking Wi-Fi policy"
        case .starting: return "Starting hotspot"
        case .sharing: return "Sharing from Wi-Fi"
        case .stopping: return "Stopping hotspot"
        case .unavailable: return "Companion unavailable"
        }
    }
}

enum HotspotService {
    private static let queue = DispatchQueue(label: "sevenseas.app.control", qos: .userInitiated)

    static func request(_ command: String) async -> HotspotSnapshot {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: HotspotSnapshot(SSHotspotCommand(command)))
            }
        }
    }
}
