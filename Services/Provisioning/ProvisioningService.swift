import Foundation

/// Phase 1 provisioning and certificate metadata repository.
/// Never invents certificates, profiles, or expiration dates.
public actor ProvisioningService: CertificateManaging, ProvisioningManaging {
    public init() {}

    public func listCertificates() async -> [SigningCertificateInfo] {
        []
    }

    public func listProfiles() async -> [ProvisioningProfileInfo] {
        []
    }
}
