import Foundation
import Network

/// Live status of the on-device Bonjour `_remotepairing._tcp` listener.
public enum RemotePairingHostState: Equatable, Sendable {
    case stopped
    case starting
    case advertising(serviceName: String, port: UInt16)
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
        case .advertising: return "ADVERTISING"
        case .waitingForLocalNetworkPermission: return "PERMISSION"
        case .failed: return "ERROR"
        }
    }

    public var detailText: String {
        switch self {
        case .stopped:
            return "Bonjour _remotepairing._tcp listener is stopped."
        case .starting:
            return "Starting local Network.framework listener for _remotepairing._tcp..."
        case let .advertising(name, port):
            return "Broadcasting '\(name)' (_remotepairing._tcp) on TCP port \(port). Note: completing the encrypted iOS 27 TLV8/SRP/Curve25519 handshake requires a RemotePairing responder library (e.g. idevice/SideInstaller) — no fake 6-digit PIN is generated."
        case let .waitingForLocalNetworkPermission(reason):
            return "Waiting for Local Network permission: \(reason)"
        case let .failed(reason):
            return "RemotePairing host failed: \(reason)"
        }
    }
}

/// Real `Network.framework` (`NWListener`) host for advertising `_remotepairing._tcp` over Bonjour.
/// Uses only public Apple frameworks and never generates fake 6-digit pairing codes or fake pairing records.
/// Any incoming TCP connection is logged with connection count only (zero payload/secret logging) and
/// cleanly closed until a verified RemotePairing TLV8/SRP responder staticlib is integrated.
@MainActor
public final class RemotePairingHostService: ObservableObject {
    @Published public private(set) var state: RemotePairingHostState = .stopped
    @Published public private(set) var incomingConnectionCount: Int = 0

    public static let serviceType = "_remotepairing._tcp"

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.wstudio.locsign.remotepairing", qos: .userInitiated)

    public init() {}

    public func startAdvertising(serviceName: String = "LocSign Host") {
        stopAdvertising()
        state = .starting

        let tcpOptions = NWProtocolTCP.Options()
        let params = NWParameters(tls: nil, tcp: tcpOptions)
        params.includePeerToPeer = true
        params.allowLocalEndpointReuse = true

        do {
            let newListener = try NWListener(using: params)
            let sanitizedName = String(serviceName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(32))
            let finalName = sanitizedName.isEmpty ? "LocSign Host" : sanitizedName
            newListener.service = NWListener.Service(name: finalName, type: Self.serviceType)

            newListener.stateUpdateHandler = { [weak self] newState in
                Task { @MainActor in
                    guard let self else { return }
                    switch newState {
                    case .setup:
                        self.state = .starting
                    case let .waiting(error):
                        self.state = .waitingForLocalNetworkPermission(reason: error.localizedDescription)
                    case .ready:
                        let port = newListener.port?.rawValue ?? 0
                        self.state = .advertising(serviceName: finalName, port: port)
                    case let .failed(error):
                        self.state = .failed(reason: error.localizedDescription)
                        self.listener = nil
                    case .cancelled:
                        if case .failed = self.state { break }
                        self.state = .stopped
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

    public func stopAdvertising() {
        listener?.cancel()
        listener = nil
        state = .stopped
    }
}
