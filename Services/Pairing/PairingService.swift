import Foundation

/// Phase 1 pairing record manager.
/// Real lockdownd pairing record parsing and validation is planned for Phase 5.
public actor PairingService: PairingManaging {
    public init() {}

    public func currentPairingStatus() async -> PairingStatus {
        .unconfigured
    }

    public func importPairingFile(from url: URL) async throws -> PairingStatus {
        throw LocSignError.notImplemented(
            feature: "Pairing record import and validation",
            plannedPhase: "Phase 5"
        )
    }

    public func validateCurrentPairing() async throws -> PairingStatus {
        throw LocSignError.missingPairingRecord
    }
}
