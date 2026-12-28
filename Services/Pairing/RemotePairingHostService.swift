import Foundation
import Network

/// Live status of the on-device iOS 27+ RemotePairing host (`_remotepairing-pairable-host._tcp`).
public enum RemotePairingHostState: Equatable, Sendable {
    case stopped
    case requestingPermission
    case starting
    case waitingForDevice(engine: String)
    case awaitingPIN(pin: String)
    case paired(peerName: String, peerModel: String?, maskedUDID: String?)
    case permissionDenied
    case failed(reason: String)

    public var isAdvertising: Bool {
        switch self {
        case .waitingForDevice, .awaitingPIN, .requestingPermission, .starting:
            return true
        default:
            return false
        }
    }

    public var statusBadge: String {
        switch self {
        case .stopped: return "STOPPED"
        case .requestingPermission: return "CHECKING"
        case .starting: return "STARTING"
        case .waitingForDevice: return "WAITING"
        case .awaitingPIN: return "ENTER PIN"
        case .paired: return "PAIRED"
        case .permissionDenied: return "DENIED"
        case .failed: return "ERROR"
        }
    }

    public var currentPIN: String? {
        if case let .awaitingPIN(pin) = self { return pin }
        return nil
    }

    public func localizedDetail(language: AppLanguage) -> String {
        switch self {
        case .stopped:
            return language == .vietnamese
                ? "Host ghép nối iOS 27 (_remotepairing-pairable-host._tcp) đang tắt."
                : "iOS 27 pairing host (_remotepairing-pairable-host._tcp) is stopped."
        case .requestingPermission:
            return language == .vietnamese
                ? "Đang kiểm tra quyền Mạng cục bộ (Local Network)..."
                : "Checking Local Network permission..."
        case .starting:
            return language == .vietnamese
                ? "Đang khởi động lõi ghép nối native (idevice v0.1.68)..."
                : "Starting native idevice v0.1.68 pairable host..."
        case let .waitingForDevice(engine):
            return language == .vietnamese
                ? "Đang phát LocSign qua \(engine). Hãy mở Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển và chọn LocSign để nhận mã 6 số thật!"
                : "Advertising LocSign via \(engine). Open Settings → Privacy & Security → Developer Mode and select LocSign to receive your real 6-digit PIN!"
        case .awaitingPIN:
            return language == .vietnamese
                ? "Nhập mã 6 số bên dưới vào hộp thoại ghép nối trong Cài đặt iOS."
                : "Enter the 6-digit PIN below into the pairing prompt in iOS Settings."
        case let .paired(name, model, _):
            let modelText = model.map { " (\($0))" } ?? ""
            return language == .vietnamese
                ? "Ghép nối thành công với \(name)\(modelText)! File ghép nối đã lưu an toàn trong Keychain."
                : "Paired with \(name)\(modelText)! Real RpPairingFile saved securely in Keychain."
        case .permissionDenied:
            return language == .vietnamese
                ? "Quyền Mạng cục bộ bị từ chối. Vào Cài đặt → LocSign → bật 'Mạng cục bộ' rồi thử lại."
                : "Local Network permission denied. Enable Settings → LocSign → Local Network, then retry."
        case let .failed(reason):
            return language == .vietnamese
                ? "Lỗi ghép nối: \(reason)"
                : "Pairing failed: \(reason)"
        }
    }
}

/// Real on-device `_remotepairing-pairable-host._tcp` pairing host powered by `jkcoxson/idevice` (MIT).
/// - Requests Local Network authorization first so iOS displays the system Allow prompt.
/// - Invokes `pairable_host_accept` in Rust to advertise `_remotepairing-pairable-host._tcp` via mDNS,
///   execute Apple's TLV8/SRP/Curve25519 responder, emit the **real 6-digit PIN**, and store the
///   resulting `RpPairingFile` securely inside `KeychainStore`.
@MainActor
public final class RemotePairingHostService: NSObject, ObservableObject {
    @Published public private(set) var state: RemotePairingHostState = .stopped
    @Published public private(set) var incomingConnectionCount: Int = 0

    public static let serviceType = "_remotepairing-pairable-host._tcp"
    public static let rpPairingKeychainKey = "com.wstudio.locsign.rppairing.v1"
    public static let hostAltIRKKeychainKey = "com.wstudio.locsign.hostaltirk.v1"

    private let authChecker = LocalNetworkAuthorization()
    private let bridge = IDevicePairingHostBridge()
    private let keepAlive = PairingKeepAlive()
    private let keychain: KeychainStoring
    private var pairingTask: Task<Void, Never>?

    public init(keychain: KeychainStoring = KeychainStore()) {
        self.keychain = keychain
        super.init()
    }

    public func hasStoredRpPairing() -> Bool {
        guard let data = try? keychain.data(forKey: Self.rpPairingKeychainKey) else { return false }
        return !data.isEmpty
    }

    public func clearStoredRpPairing() {
        try? keychain.deleteValue(forKey: Self.rpPairingKeychainKey)
        try? keychain.deleteValue(forKey: Self.hostAltIRKKeychainKey)
    }

    public func startAdvertising(serviceName: String = "LocSign", language: AppLanguage = .vietnamese) {
        stopAdvertising()
        let sanitized = String(serviceName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(32))
        let finalName = sanitized.isEmpty ? "LocSign" : sanitized

        pairingTask = Task {
            state = .requestingPermission
            await keepAlive.requestNotificationPermission()
            let granted = await authChecker.requestAuthorization(timeoutSeconds: 2.5)
            guard !Task.isCancelled else { return }
            guard granted else {
                state = .permissionDenied
                return
            }

            guard IDevicePairingHostBridge.isLinked else {
                state = .failed(reason: "IDevice.xcframework is not linked in this build.")
                return
            }

            // Keep LocSign alive while user switches to Settings → Developer Mode
            keepAlive.start()
            state = .waitingForDevice(engine: "idevice v0.1.68 (background active)")
            do {
                let result = try await bridge.acceptPairing(
                    hostName: finalName,
                    model: "Mac17,7",
                    onPIN: { [weak self] pin in
                        Task { @MainActor in
                            self?.incomingConnectionCount += 1
                            self?.state = .awaitingPIN(pin: pin)
                            self?.keepAlive.postPINNotification(pin: pin, language: language)
                        }
                    }
                )
                keepAlive.stop()
                guard !Task.isCancelled else { return }

                // Store real RpPairingFile + altIRK strictly in Keychain
                try keychain.setData(result.pairingFileData, forKey: Self.rpPairingKeychainKey)
                try keychain.setData(result.hostAltIRK, forKey: Self.hostAltIRKKeychainKey)

                let maskedUDID = result.peerUDID.map { id -> String in
                    guard id.count > 8 else { return id }
                    return "\(id.prefix(4))…\(id.suffix(4))"
                }
                let peerName = result.peerName ?? "iPhone"
                state = .paired(
                    peerName: peerName,
                    peerModel: result.peerModel,
                    maskedUDID: maskedUDID
                )
                keepAlive.postPairedNotification(deviceName: peerName, language: language)
            } catch {
                keepAlive.stop()
                guard !Task.isCancelled else { return }
                let msg = error.localizedDescription
                if msg.lowercased().contains("cancel") {
                    state = .stopped
                } else {
                    state = .failed(reason: Redactor.sanitize(msg))
                }
            }
        }
    }

    public func stopAdvertising() {
        keepAlive.stop()
        bridge.cancel()
        pairingTask?.cancel()
        pairingTask = nil
        if case .paired = state { return }
        state = .stopped
    }
}
