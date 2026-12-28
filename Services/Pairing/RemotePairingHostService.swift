import Foundation
import Network

/// Live status of the on-device Bonjour `_remotepairing-pairable-host._tcp` listener.
public enum RemotePairingHostState: Equatable, Sendable {
    case stopped
    case requestingPermission
    case starting
    case advertising(serviceName: String, port: UInt16, transport: String)
    case permissionDenied
    case waitingForLocalNetworkPermission(reason: String)
    case failed(reason: String)

    public var isAdvertising: Bool {
        if case .advertising = self { return true }
        return false
    }

    public var statusBadge: String {
        switch self {
        case .stopped: return "STOPPED"
        case .requestingPermission: return "CHECKING"
        case .starting: return "STARTING"
        case .advertising: return "LIVE"
        case .permissionDenied: return "DENIED"
        case .waitingForLocalNetworkPermission: return "PERMISSION"
        case .failed: return "ERROR"
        }
    }

    public func localizedDetail(language: AppLanguage) -> String {
        switch self {
        case .stopped:
            return language == .vietnamese
                ? "Host ghép nối (_remotepairing-pairable-host._tcp) đang tắt."
                : "Pairing host (_remotepairing-pairable-host._tcp) is stopped."
        case .requestingPermission:
            return language == .vietnamese
                ? "Đang kiểm tra quyền Mạng cục bộ (Local Network)..."
                : "Checking Local Network permission..."
        case .starting:
            return language == .vietnamese
                ? "Đang khởi động dịch vụ ghép nối iOS 27 (_remotepairing-pairable-host._tcp)..."
                : "Starting iOS 27 pairing host (_remotepairing-pairable-host._tcp)..."
        case let .advertising(name, port, transport):
            return language == .vietnamese
                ? "Đang phát '\(name)' (_remotepairing-pairable-host._tcp) trên cổng TCP \(port) qua \(transport). Mở Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển để xem thiết bị. (Phản hồi mã 6 số TLV8/SRP cần thư viện idevice/minimuxer — không tạo mã giả.)"
                : "Broadcasting '\(name)' (_remotepairing-pairable-host._tcp) on TCP port \(port) via \(transport). Open Settings → Privacy & Security → Developer Mode to see it. (Real 6-digit TLV8/SRP handshake requires idevice/minimuxer — no fake PIN.)"
        case .permissionDenied:
            return language == .vietnamese
                ? "Quyền Mạng cục bộ bị từ chối. Hãy vào Cài đặt → LocSign → bật 'Mạng cục bộ' rồi thử lại."
                : "Local Network permission denied. Enable Settings → LocSign → Local Network, then retry."
        case let .waitingForLocalNetworkPermission(reason):
            return language == .vietnamese
                ? "Đang chờ Mạng cục bộ / Wi-Fi. Vào Cài đặt → LocSign → bật 'Mạng cục bộ'. (\(reason))"
                : "Waiting for Local Network / Wi-Fi. Enable Settings → LocSign → Local Network. (\(reason))"
        case let .failed(reason):
            return language == .vietnamese
                ? "Lỗi khởi động host: \(reason)"
                : "RemotePairing host failed: \(reason)"
        }
    }
}

/// Real on-device `_remotepairing-pairable-host._tcp` Bonjour host for iOS 27 Developer Mode.
/// 1. Explicitly probes Local Network authorization so iOS displays the system Allow dialog.
/// 2. Advertises `_remotepairing-pairable-host._tcp` (the service type iOS 27 Developer Mode scans for).
/// 3. Falls back cleanly to `NetService` on the main RunLoop if `NWListener` drops with `-65569`.
/// Never generates fake 6-digit pairing PINs or fake pairing records.
@MainActor
public final class RemotePairingHostService: NSObject, ObservableObject {
    @Published public private(set) var state: RemotePairingHostState = .stopped
    @Published public private(set) var incomingConnectionCount: Int = 0

    /// Exact Bonjour service type scanned by iOS 27 Settings → Developer Mode.
    public static let serviceType = "_remotepairing-pairable-host._tcp"

    private let authChecker = LocalNetworkAuthorization()
    private var listener: NWListener?
    private var netService: NetService?
    private var didAttemptFallback = false
    private let queue = DispatchQueue(label: "com.wstudio.locsign.remotepairing", qos: .userInitiated)

    public override init() {
        super.init()
    }

    public func startAdvertising(serviceName: String = "LocSign") {
        stopAdvertising()
        didAttemptFallback = false
        let sanitized = String(serviceName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(32))
        let finalName = sanitized.isEmpty ? "LocSign" : sanitized

        Task {
            state = .requestingPermission
            let granted = await authChecker.requestAuthorization(timeoutSeconds: 2.5)
            guard granted else {
                state = .permissionDenied
                return
            }
            state = .starting
            startNWListener(name: finalName, attachBonjourToListener: true)
        }
    }

    public func stopAdvertising() {
        netService?.stop()
        netService?.remove(from: .main, forMode: .common)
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
                        if Self.isPolicyDenied(error) {
                            self.state = .permissionDenied
                        } else if Self.isDefunctConnection(error) && attachBonjourToListener && !self.didAttemptFallback {
                            self.switchToNetServiceFallback(name: name)
                        } else {
                            self.state = .waitingForLocalNetworkPermission(reason: Self.describe(error: error))
                        }
                    case .ready:
                        let port = newListener.port?.rawValue ?? 0
                        if attachBonjourToListener {
                            self.state = .advertising(serviceName: name, port: port, transport: "NWListener")
                        } else {
                            self.publishNetService(name: name, port: port)
                        }
                    case let .failed(error):
                        if Self.isPolicyDenied(error) {
                            self.state = .permissionDenied
                            self.listener = nil
                        } else if Self.isDefunctConnection(error) && attachBonjourToListener && !self.didAttemptFallback {
                            self.switchToNetServiceFallback(name: name)
                        } else {
                            self.state = .failed(reason: Self.describe(error: error))
                            self.listener = nil
                        }
                    case .cancelled:
                        if case .failed = self.state { break }
                        if case .permissionDenied = self.state { break }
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
        startNWListener(name: name, attachBonjourToListener: false)
    }

    private func publishNetService(name: String, port: UInt16) {
        guard port > 0 else {
            state = .failed(reason: "Could not allocate local TCP port.")
            return
        }
        let service = NetService(domain: "local.", type: "\(Self.serviceType).", name: name, port: Int32(port))
        service.delegate = self
        service.schedule(in: .main, forMode: .common)
        service.publish()
        self.netService = service
        state = .advertising(serviceName: name, port: port, transport: "NetService")
    }

    private static func isPolicyDenied(_ error: NWError) -> Bool {
        if case let .dns(code) = error {
            return code == -65570 // kDNSServiceErr_PolicyDenied
        }
        return false
    }

    private static func isDefunctConnection(_ error: NWError) -> Bool {
        if case let .dns(code) = error {
            return code == -65569 // kDNSServiceErr_DefunctConnection
        }
        return error.localizedDescription.contains("-65569") || error.localizedDescription.contains("DefunctConnection")
    }

    private static func describe(error: NWError) -> String {
        if isPolicyDenied(error) {
            return "Local Network permission denied (-65570)."
        }
        if isDefunctConnection(error) {
            return "mDNSResponder dropped (-65569). Ensure Wi-Fi & Local Network are ON, then retry."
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
            if code == -72008 || code == -72000 || code == -65569 || code == -65570 {
                self.state = .waitingForLocalNetworkPermission(
                    reason: "Bonjour code \(code). Check Settings → LocSign → Local Network, verify Wi-Fi is ON (disable LocalVPN briefly during pairing if needed)."
                )
            } else {
                self.state = .failed(reason: "NetService error \(code).")
            }
        }
    }
}
