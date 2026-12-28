import Foundation
import Network

/// Triggers and checks iOS Local Network permission using Apple's public `Network.framework`
/// (`NWBrowser` for `_remotepairing-pairable-host._tcp`) so iOS displays the system prompt
/// before `NWListener` / `NetService` publishes the pairing service.
@MainActor
public final class LocalNetworkAuthorization {
    private var browser: NWBrowser?
    private var continuation: CheckedContinuation<Bool, Never>?
    private var timeoutTask: Task<Void, Never>?

    public init() {}

    public func requestAuthorization(timeoutSeconds: Double = 4.0) async -> Bool {
        if continuation != nil { return false }
        return await withCheckedContinuation { cont in
            self.continuation = cont

            let descriptor = NWBrowser.Descriptor.bonjour(type: "_remotepairing-pairable-host._tcp", domain: "local.")
            let params = NWParameters()
            params.includePeerToPeer = false
            let newBrowser = NWBrowser(for: descriptor, using: params)

            newBrowser.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.finish(granted: true)
                    case let .waiting(error):
                        if case let .dns(code) = error, code == -65570 { // kDNSServiceErr_PolicyDenied
                            self.finish(granted: false)
                        }
                    case .failed:
                        self.finish(granted: false)
                    default:
                        break
                    }
                }
            }

            self.browser = newBrowser
            newBrowser.start(queue: DispatchQueue(label: "com.wstudio.locsign.localnet"))

            self.timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
                await self?.finish(granted: true)
            }
        }
    }

    private func finish(granted: Bool) {
        timeoutTask?.cancel()
        timeoutTask = nil
        browser?.cancel()
        browser = nil
        if let cont = continuation {
            continuation = nil
            cont.resume(returning: granted)
        }
    }
}
