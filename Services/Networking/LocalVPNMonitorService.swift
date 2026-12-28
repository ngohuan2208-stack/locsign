import Foundation
import CFNetwork
import Darwin

/// Verified snapshot of the device's LocalVPN / tunnel interface state.
public struct LocalVPNStatus: Equatable, Sendable {
    public let isConnected: Bool
    public let activeInterfaces: [String]
    public let checkedAt: Date
    public let detail: String

    public init(
        isConnected: Bool,
        activeInterfaces: [String],
        checkedAt: Date = Date(),
        detail: String
    ) {
        self.isConnected = isConnected
        self.activeInterfaces = activeInterfaces
        self.checkedAt = checkedAt
        self.detail = detail
    }
}

public protocol LocalVPNMonitoring: Sendable {
    func currentStatus() -> LocalVPNStatus
}

/// Real LocalVPN / loopback tunnel detector using public iOS APIs (`getifaddrs` and `CFNetworkCopySystemProxySettings`).
/// Never simulates or fakes a connected state.
public final class LocalVPNMonitorService: LocalVPNMonitoring, Sendable {
    private static let vpnPrefixes = ["utun", "tap", "tun", "ppp", "ipsec"]

    public init() {}

    public func currentStatus() -> LocalVPNStatus {
        let interfaces = Self.detectActiveTunnelInterfaces()
        let connected = !interfaces.isEmpty
        let detail: String
        if connected {
            detail = "Active tunnel interface(s): \(interfaces.joined(separator: ", "))"
        } else {
            detail = "No active LocalVPN / utun tunnel detected. Turn on your LocalVPN (e.g. StosVPN / WireGuard loopback) to enable refresh prerequisites."
        }
        return LocalVPNStatus(
            isConnected: connected,
            activeInterfaces: interfaces,
            checkedAt: Date(),
            detail: detail
        )
    }

    public static func detectActiveTunnelInterfaces() -> [String] {
        var found = Set<String>()

        // 1. Inspect scoped system proxy settings for tunnel keys
        if let cfDict = CFNetworkCopySystemProxySettings()?.takeRetainedValue() as? [String: Any],
           let scoped = cfDict["__SCOPED__"] as? [String: Any] {
            for key in scoped.keys {
                if vpnPrefixes.contains(where: { key.lowercased().hasPrefix($0) }) {
                    found.insert(key)
                }
            }
        }

        // 2. Inspect active network interfaces via POSIX getifaddrs
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        if getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr {
            defer { freeifaddrs(ifaddr) }
            var cursor: UnsafeMutablePointer<ifaddrs>? = firstAddr
            while let ptr = cursor {
                let flags = Int32(ptr.pointee.ifa_flags)
                let isUpAndRunning = (flags & IFF_UP) != 0 && (flags & IFF_RUNNING) != 0
                if isUpAndRunning, let cName = ptr.pointee.ifa_name {
                    let name = String(cString: cName)
                    if vpnPrefixes.contains(where: { name.lowercased().hasPrefix($0) }) {
                        // Only count tunnel interfaces that have a non-empty address family (IPv4/IPv6)
                        if let addr = ptr.pointee.ifa_addr {
                            let family = addr.pointee.sa_family
                            if family == UInt8(AF_INET) || family == UInt8(AF_INET6) {
                                found.insert(name)
                            }
                        }
                    }
                }
                cursor = ptr.pointee.ifa_next
            }
        }

        return found.sorted()
    }
}
