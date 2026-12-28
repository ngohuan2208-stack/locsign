import Foundation
import Network

/// Live status of the on-device Bonjour `_remotepairing._tcp` listener.
public enum RemotePairingHostState: Equatable, Sendable {
    case stopped
    case starting
    case advertising(serviceName: String, port: UInt16, transport: String)
    case waitingForLocalNetworkPermission(reason: String)
    case failed(reason: String)

    public var isAdvertising: Bool {
        if case .advertising = self { return true }
        return false
    }

    public var statusBadge: String {
        switch self {
        case .stopped: return "STOPPED"
        case .starting: return "STARTING"
        case .advertising: return "LIVE"
        case .waitingForLocalNetworkPermission: return "PERMISSION"
        case .failed: return "ERROR"
        }
    }

    public func localizedDetail(language: AppLanguage) -> String {
        switch self {
        case .stopped:
            return language == .vietnamese
                ? "Host Bonjour _remotepairing._tcp đang tắt."
                : "Bonjour _remotepairing._tcp host is stopped."
        case .starting:
            return language == .vietnamese
                ? "Đang khởi động dịch vụ ghép nối cục bộ (_remotepairing._tcp)..."
                : "Starting local _remotepairing._tcp pairing host..."
        case let .advertising(name, port, transport):
            return language == .vietnamese
                ? "Đang phát '\(name)' (_remotepairing._tcp) tại cổng TCP \(port) qua \(transport). Lưu ý: bước xác thực TLV8/SRP mã 6 số của iOS 27 cần thư viện RemotePairing responder — app không tạo mã giả."
                : "Broadcasting '\(name)' (_remotepairing._tcp) on TCP port \(port) via \(transport). Note: completing the iOS 27 TLV8/SRP 6-digit handshake requires a RemotePairing responder library — no fake PIN is generated."
        case let .waitingForLocalNetworkPermission(reason):
            return language == .vietnamese
                ? "Đang chờ quyền Mạng cục bộ (Local Network). Vào Cài đặt → LocSign → bật Mạng cục bộ. (\(reason))"
                : "Waiting for Local Network permission. Enable Settings → LocSign → Local Network. (\(reason))"
        case let .failed(reason):
            return language == .vietnamese
                ? "Không thể khởi động host ghép nối: \(reason)"
                : "RemotePairing host failed: \(reason)"
        }
    }
}

/// Real on-device `_remotepairing._tcp` Bonjour host with dual-strategy resilience:
/// 1. Primary: clean `NWListener` using `NWParameters.tcp` (avoids `includePeerToPeer` -65569 crashes on LocalVPN).
/// 2. Automatic Fallback: plain TCP `NWListener` + `Foundation.NetService` Bonjour registration if
///    `mDNSResponder` returns `kDNSServiceErr_DefunctConnection` (`-65569`).
/// Never generates fake 6-digit pairing PINs or fake pairing records.
@MainActor
public final class RemotePairingHostService: NSObject, ObservableObject {
    @Published public private(set) var state: RemotePairingHostState = .stopped
    @Published public private(set) var incomingConnectionCount: Int = 0

    public static let serviceType = "_remotepairing._tcp"

    private var listener: NWListener?
    private var netService: NetService?
    private var didAttemptFallback = false
    private let queue = DispatchQueue(label: "com.wstudio.locsign.remotepairing", qos: .userInitiated)

    public override init() {
        super.init()
    }

    public func startAdvertising(serviceName: String = "LocSign Host") {
        stopAdvertising()
        didAttemptFallback = false
        let sanitized = String(serviceName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(32))
        let finalName = sanitized.isEmpty ? "LocSign Host" : sanitized
        state = .starting
        startNWListener(name: finalName, attachBonjourToListener: true)
    }

    public func stopAdvertising() {
        netService?.stop()
        netService?.delegate = nil
        netService = nil
        listener?.cancel()
        listener = nil
        state = .stopped
    }

    private func startNWListener(name: String, attachBonjourToListener: Bool) {
        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.enableKeepalive = true
        let params = NWParameters(tls: nil, tcp: tcpOptions)
        params.allowLocalEndpointReuse = true
        // Do NOT force includePeerToPeer = true: triggers -65569 DefunctConnection on iOS with LocalVPN/utun.
        params.includePeerToPeer = false

        do {
            let newListener = try NWListener(using: params)
            if attachBonjourToListener {
                newListener.service = NWListener.Service(name: name, type: Self.serviceType, domain: "local.")
            }

            newListener.stateUpdateHandler = { [weak self] newState in
                Task { @MainActor in
                    guard let self else { return }
                    switch newState {
                    case .setup:
                        self.state = .starting
                    case let .waiting(error):
                        let desc = Self.describe(error: error)
                        if Self.isDefunctConnection(error) && attachBonjourToListener && !self.didAttemptFallback {
                            self.switchToNetServiceFallback(name: name)
                        } else {
                            self.state = .waitingForLocalNetworkPermission(reason: desc)
                        }
                    case .ready:
                        let port = newListener.port?.rawValue ?? 0
                        if attachBonjourToListener {
                            self.state = .advertising(serviceName: name, port: port, transport: "NWListener")
                        } else {
                            self.publishNetService(name: name, port: port)
                        }
                    case let .failed(error):
                        if Self.isDefunctConnection(error) && attachBonjourToListener && !self.didAttemptFallback {
                            self.switchToNetServiceFallback(name: name)
                        } else {
                            self.state = .failed(reason: Self.describe(error: error))
                            self.listener = nil
                        }
                    case .cancelled:
                        if case .failed = self.state { break }
                        if !self.didAttemptFallback {
                            self.state = .stopped
                        }
                    @unknown default:
                        break
                    }
                }
            }

            newListener.newConnectionHandler = { [weak self] connection in
                // Count real incoming probes from iOS Settings without faking TLV8/SRP pairing replies.
                Task { @MainActor in
                    self?.incomingConnectionCount += 1
                }
                connection.cancel()
            }

            listener = newListener
            newListener.start(queue: queue)
        } catch {
            state = .failed(reason: error.localizedDescription)
        }
    }

    private func switchToNetServiceFallback(name: String) {
        didAttemptFallback = true
        listener?.cancel()
        listener = nil
        state = .starting
        // Start plain TCP socket listener, then register Bonjour separately via NetService
        startNWListener(name: name, attachBonjourToListener: false)
    }

    private func publishNetService(name: String, port: UInt16) {
        guard port > 0 else {
            state = .failed(reason: "Could not allocate local TCP port.")
            return
        }
        let service = NetService(domain: "local.", type: "\(Self.serviceType).", name: name, port: Int32(port))
        service.delegate = self
        service.publish()
        self.netService = service
        state = .advertising(serviceName: name, port: port, transport: "NetService")
    }

    private static func isDefunctConnection(_ error: NWError) -> Bool {
        if case let .dns(code) = error {
            return code == -65569 // kDNSServiceErr_DefunctConnection
        }
        return error.localizedDescription.contains("-65569") || error.localizedDescription.contains("DefunctConnection")
    }

    private static func describe(error: NWError) -> String {
        if isDefunctConnection(error) {
            return "mDNSResponder connection dropped (-65569). Turn on Settings → LocSign → Local Network, verify Wi-Fi is active, then tap Start Host again."
        }
        return error.localizedDescription
    }
}

extension RemotePairingHostService: NetServiceDelegate {
    nonisolated public func netServiceDidPublish(_ sender: NetService) {
        Task { @MainActor in
            let port = UInt16(max(0, sender.port))
            self.state = .advertising(serviceName: sender.name, port: port, transport: "NetService")
        }
    }

    nonisolated public func netService(_ sender: NetService, didNotPublish errorDict: [String: NSNumber]) {
        let code = errorDict[NetService.errorCode]?.intValue ?? -1
        Task { @MainActor in
            if code == -72008 || code == -65569 {
                self.state = .waitingForLocalNetworkPermission(
                    reason: "Bonjour registration blocked (code \(code)). Enable Settings → LocSign → Local Network and ensure Wi-Fi is on."
                )
            } else {
                self.state = .failed(reason: "NetService error \(code). Check Local Network permission & Wi-Fi.")
            }
        }
    }
}
