import Foundation
#if canImport(IDevice)
import IDevice
#endif

/// Result returned after a real iOS 27 device-initiated RemotePairing completes
/// via `jkcoxson/idevice` (`pairable_host_accept`).
public struct NativePairingResult: Sendable, Equatable {
    public let pairingFileData: Data
    public let hostAltIRK: Data
    public let peerName: String?
    public let peerModel: String?
    public let peerUDID: String?
}

/// Real Rust/C FFI bridge wrapping `jkcoxson/idevice` (`v0.1.68`, MIT license)
/// for iOS 27+ device-initiated `_remotepairing-pairable-host._tcp` pairing.
///
/// Generates a real setup PIN via Apple's TLV8/SRP/Curve25519 responder inside `idevice`,
/// delivers the PIN live through `onPIN`, and returns the serialized `RpPairingFile` bytes
/// for secure storage in Keychain.
public final class IDevicePairingHostBridge: @unchecked Sendable {
    public static var isLinked: Bool {
        #if canImport(IDevice)
        return true
        #else
        return false
        #endif
    }

    #if canImport(IDevice)
    private var cancelToken: OpaquePointer?
    private let lock = NSLock()
    #endif

    public init() {}

    deinit {
        cancel()
    }

    public func cancel() {
        #if canImport(IDevice)
        lock.lock()
        let token = cancelToken
        lock.unlock()
        if let token {
            pairable_host_cancel_signal(token)
        }
        #endif
    }

    /// Blocks on a background queue until the iPhone pairs via Settings → Developer Mode,
    /// returns an error, or `cancel()` is called.
    public func acceptPairing(
        hostName: String = "LocSign",
        model: String = "Mac17,7",
        onPIN: @escaping @Sendable (String) -> Void
    ) async throws -> NativePairingResult {
        #if canImport(IDevice)
        final class CallbackBox {
            let onPIN: @Sendable (String) -> Void
            init(_ onPIN: @escaping @Sendable (String) -> Void) { self.onPIN = onPIN }
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: LocSignError.invalidPairingRecord(reason: "Pairing bridge released."))
                    return
                }

                let token = pairable_host_cancel_new()
                self.lock.lock()
                self.cancelToken = token
                self.lock.unlock()
                defer {
                    self.lock.lock()
                    self.cancelToken = nil
                    self.lock.unlock()
                    if let token {
                        pairable_host_cancel_free(token)
                    }
                }

                let box = CallbackBox(onPIN)
                let boxPtr = Unmanaged.passRetained(box).toOpaque()
                defer {
                    Unmanaged<CallbackBox>.fromOpaque(boxPtr).release()
                }

                let cCallback: @convention(c) (UnsafePointer<CChar>?, UnsafeMutableRawPointer?) -> Void = { pinPtr, ctxPtr in
                    guard let pinPtr, let ctxPtr else { return }
                    let pin = String(cString: pinPtr)
                    let cbBox = Unmanaged<CallbackBox>.fromOpaque(ctxPtr).takeUnretainedValue()
                    cbBox.onPIN(pin)
                }

                var altIRK = [UInt8](repeating: 0, count: 16)
                var peerDevicePtr: UnsafeMutablePointer<RpPairingPeerDeviceC>?
                var pairingFilePtr: OpaquePointer?

                let errPtr = hostName.withCString { nameC in
                    model.withCString { modelC in
                        altIRK.withUnsafeMutableBufferPointer { irkBuf in
                            pairable_host_accept(
                                nameC,
                                modelC,
                                0,
                                cCallback,
                                boxPtr,
                                token,
                                irkBuf.baseAddress,
                                &peerDevicePtr,
                                &pairingFilePtr
                            )
                        }
                    }
                }

                if let errPtr {
                    let message = errPtr.pointee.message.map { String(cString: $0) } ?? "idevice error \(errPtr.pointee.code)"
                    idevice_error_free(errPtr)
                    if let peerDevicePtr { rppairing_peer_device_free(peerDevicePtr) }
                    if let pairingFilePtr { rp_pairing_file_free(pairingFilePtr) }
                    continuation.resume(throwing: LocSignError.invalidPairingRecord(reason: Redactor.sanitize(message)))
                    return
                }

                var peerName: String?
                var peerModel: String?
                var peerUDID: String?
                if let peerPtr = peerDevicePtr {
                    let peer = peerPtr.pointee
                    peerName = peer.name.map { String(cString: $0) }
                    peerModel = peer.model.map { String(cString: $0) }
                    peerUDID = peer.udid.map { String(cString: $0) }
                    rppairing_peer_device_free(peerPtr)
                }

                guard let pairingFilePtr else {
                    continuation.resume(throwing: LocSignError.invalidPairingRecord(reason: "idevice returned empty pairing file."))
                    return
                }
                defer { rp_pairing_file_free(pairingFilePtr) }

                var outBytes: UnsafeMutablePointer<UInt8>?
                var outLen: Int = 0
                let serErr = rp_pairing_file_to_bytes(pairingFilePtr, &outBytes, &outLen)
                if let serErr {
                    let msg = serErr.pointee.message.map { String(cString: $0) } ?? "serialization error \(serErr.pointee.code)"
                    idevice_error_free(serErr)
                    continuation.resume(throwing: LocSignError.invalidPairingRecord(reason: Redactor.sanitize(msg)))
                    return
                }
                guard let outBytes, outLen > 0 else {
                    continuation.resume(throwing: LocSignError.invalidPairingRecord(reason: "Failed to serialize RpPairingFile bytes."))
                    return
                }
                let data = Data(bytes: outBytes, count: outLen)
                idevice_data_free(outBytes, UInt(outLen))

                continuation.resume(
                    returning: NativePairingResult(
                        pairingFileData: data,
                        hostAltIRK: Data(altIRK),
                        peerName: peerName,
                        peerModel: peerModel,
                        peerUDID: peerUDID
                    )
                )
            }
        }
        #else
        throw LocSignError.notImplemented(feature: "IDevice.xcframework (jkcoxson/idevice)", plannedPhase: "v2.0.0")
        #endif
    }
}
