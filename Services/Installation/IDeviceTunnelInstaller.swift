import Foundation
import Darwin
#if canImport(IDevice)
import IDevice
#endif

/// Progress phase emitted during real on-device AFC upload & `installation_proxy` installation.
public struct NativeInstallProgress: Sendable, Equatable {
    public let fraction: Double
    public let message: String
}

/// Real on-device installer powered by `jkcoxson/idevice v0.1.68` (MIT).
/// Connects via an encrypted RemotePairing tunnel (`tunnel_create_rppairing`) using the
/// real `RpPairingFile` stored in Keychain, uploads the IPA via `afc` to `PublicStaging/`,
/// and installs/uninstalls via `installation_proxy` with live progress callbacks.
public actor IDeviceTunnelInstaller {
    public static let defaultLoopbackIP = "10.7.0.1"
    public static let remotePairingPort: UInt16 = 49152
    private static let uploadChunkSize = 1024 * 1024 // 1 MB chunks

    private let keychain: KeychainStoring

    public init(keychain: KeychainStoring = KeychainStore()) {
        self.keychain = keychain
    }

    public func hasPairingFile() -> Bool {
        guard let data = try? keychain.data(forKey: RemotePairingHostService.rpPairingKeychainKey) else {
            return false
        }
        return !data.isEmpty
    }

    /// Uploads a signed `.ipa` into `PublicStaging/` via AFC and invokes `installation_proxy_install_with_callback`.
    public func installIPA(
        at ipaURL: URL,
        hostIP: String = IDeviceTunnelInstaller.defaultLoopbackIP,
        onProgress: @escaping @Sendable (NativeInstallProgress) -> Void
    ) async throws {
        guard let pairingData = try? keychain.data(forKey: RemotePairingHostService.rpPairingKeychainKey),
              !pairingData.isEmpty else {
            throw LocSignError.missingPairingRecord
        }

        let didAccess = ipaURL.startAccessingSecurityScopedResource()
        defer { if didAccess { ipaURL.stopAccessingSecurityScopedResource() } }

        let fileSize = (try? FileManager.default.attributesOfItem(atPath: ipaURL.path)[.size] as? NSNumber)?.int64Value ?? 0
        guard fileSize > 0 else {
            throw LocSignError.invalidArchive(reason: "IPA file is empty or unreadable.")
        }

        #if canImport(IDevice)
        try await Task.detached(priority: .userInitiated) {
            onProgress(.init(fraction: 0.05, message: "Opening encrypted RemotePairing tunnel (\(hostIP))..."))

            var pairingHandle: OpaquePointer?
            let parseErr = pairingData.withUnsafeBytes { rawBuf -> UnsafeMutablePointer<IdeviceFfiError>? in
                let ptr = rawBuf.bindMemory(to: UInt8.self).baseAddress
                return rp_pairing_file_from_bytes(ptr, UInt(pairingData.count), &pairingHandle)
            }
            if let parseErr {
                throw Self.consumeError(parseErr)
            }
            guard let pairingHandle else {
                throw LocSignError.invalidPairingRecord(reason: "Failed to load RpPairingFile from Keychain.")
            }
            defer { rp_pairing_file_free(pairingHandle) }

            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = Self.remotePairingPort.bigEndian
            guard inet_pton(AF_INET, hostIP, &addr.sin_addr) == 1 else {
                throw LocSignError.invalidURL("Invalid loopback IP address: \(hostIP)")
            }

            var adapter: OpaquePointer?
            var handshake: OpaquePointer?
            let tunnelErr = withUnsafePointer(to: &addr) { inPtr in
                inPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    "LocSign".withCString { hostC in
                        tunnel_create_rppairing(
                            sockPtr,
                            socklen_t(MemoryLayout<sockaddr_in>.size),
                            hostC,
                            pairingHandle,
                            nil,
                            nil,
                            &adapter,
                            &handshake
                        )
                    }
                }
            }
            if let tunnelErr {
                throw Self.consumeError(tunnelErr)
            }
            guard let adapter, let handshake else {
                throw LocSignError.installationServiceUnavailable(reason: "Tunnel failed to initialize adapter/RSD handshake.")
            }
            defer {
                rsd_handshake_free(handshake)
                if let closeErr = adapter_close(adapter) {
                    idevice_error_free(closeErr)
                }
            }

            // Step 1: Connect AFC & stream IPA into PublicStaging/
            onProgress(.init(fraction: 0.15, message: "Connecting to AFC file staging..."))
            var afcClient: OpaquePointer?
            if let err = afc_client_connect_rsd(adapter, handshake, &afcClient) {
                throw Self.consumeError(err)
            }
            guard let afcClient else {
                throw LocSignError.installationServiceUnavailable(reason: "AFC client unavailable.")
            }
            defer { afc_client_free(afcClient) }

            // Ensure PublicStaging exists (ignore error if already exists)
            if let dirErr = "PublicStaging".withCString({ afc_make_directory(afcClient, $0) }) {
                idevice_error_free(dirErr)
            }

            let safeFileName = ipaURL.lastPathComponent
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "..", with: "_")
            let remotePath = "PublicStaging/\(safeFileName)"

            var fileHandle: OpaquePointer?
            if let openErr = remotePath.withCString({ afc_file_open(afcClient, $0, AfcWrOnly, &fileHandle) }) {
                throw Self.consumeError(openErr)
            }
            guard let fileHandle else {
                throw LocSignError.installationFailed(reason: "Could not open \(remotePath) on device.")
            }

            let reader = try FileHandle(forReadingFrom: ipaURL)
            defer { try? reader.close() }

            var uploaded: Int64 = 0
            while true {
                let chunk = try reader.read(upToCount: Self.uploadChunkSize) ?? Data()
                if chunk.isEmpty { break }
                let writeErr = chunk.withUnsafeBytes { rawBuf -> UnsafeMutablePointer<IdeviceFfiError>? in
                    let ptr = rawBuf.bindMemory(to: UInt8.self).baseAddress
                    return afc_file_write(fileHandle, ptr, chunk.count)
                }
                if let writeErr {
                    _ = afc_file_close(fileHandle)
                    throw Self.consumeError(writeErr)
                }
                uploaded += Int64(chunk.count)
                let ratio = min(1.0, Double(uploaded) / Double(max(1, fileSize)))
                onProgress(.init(fraction: 0.15 + 0.45 * ratio, message: "Uploading IPA (\(Int(ratio * 100))%)..."))
            }
            if let closeErr = afc_file_close(fileHandle) {
                throw Self.consumeError(closeErr)
            }

            // Step 2: Connect installation_proxy & install with live progress callback
            onProgress(.init(fraction: 0.62, message: "Starting installation_proxy..."))
            var installClient: OpaquePointer?
            if let err = installation_proxy_connect_rsd(adapter, handshake, &installClient) {
                throw Self.consumeError(err)
            }
            guard let installClient else {
                throw LocSignError.installationServiceUnavailable(reason: "installation_proxy unavailable.")
            }
            defer { installation_proxy_client_free(installClient) }

            final class ProgressBox {
                let onProgress: @Sendable (NativeInstallProgress) -> Void
                init(_ onProgress: @escaping @Sendable (NativeInstallProgress) -> Void) { self.onProgress = onProgress }
            }
            let pBox = ProgressBox(onProgress)
            let pPtr = Unmanaged.passRetained(pBox).toOpaque()
            defer { Unmanaged<ProgressBox>.fromOpaque(pPtr).release() }

            let cProgress: @convention(c) (UInt64, UnsafeMutableRawPointer?) -> Void = { pct, ctx in
                guard let ctx else { return }
                let box = Unmanaged<ProgressBox>.fromOpaque(ctx).takeUnretainedValue()
                let clamped = min(100, Int(pct))
                box.onProgress(.init(
                    fraction: 0.62 + 0.38 * (Double(clamped) / 100.0),
                    message: "Installing on device (\(clamped)%)..."
                ))
            }

            let installErr = remotePath.withCString { pathC in
                installation_proxy_install_with_callback(installClient, pathC, nil, cProgress, pPtr)
            }
            if let installErr {
                throw Self.consumeError(installErr)
            }

            onProgress(.init(fraction: 1.0, message: "Installed successfully!"))
        }.value
        #else
        throw LocSignError.notImplemented(feature: "IDevice.xcframework (installation_proxy)", plannedPhase: "v2.0.0")
        #endif
    }

    #if canImport(IDevice)
    private static func consumeError(_ errPtr: UnsafeMutablePointer<IdeviceFfiError>) -> LocSignError {
        let msg = errPtr.pointee.message.map { String(cString: $0) } ?? "idevice error \(errPtr.pointee.code)"
        idevice_error_free(errPtr)
        return .installationFailed(reason: Redactor.sanitize(msg))
    }
    #endif
}
