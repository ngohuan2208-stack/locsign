import Foundation

/// Computes Free App Slot usage and LocSign Self-Slot Accounting strictly from
/// verified/tracked entries without inventing Apple-side numbers or mixing accounts.
public enum AppSlotCalculator {
    public static let locSignBundleID = "com.wstudio.locsign"

    public static func calculate(
        account: AppleAccountProfile?,
        apps: [ManagedApp],
        trackedAppIDCount: Int = 0,
        includeLocSignSelfSlot: Bool = true
    ) -> AppSlotSummary {
        let tier = account?.tier ?? .freePersonal
        let policy = account?.policy ?? .defaultPolicy(for: tier)
        let targetAccountID = account?.id
        let targetTeamID = account?.teamIdentifier

        var entries: [AppSlotEntry] = []
        var locSignIncluded = false

        for app in apps {
            // Do not mix data between distinct accounts
            if let targetAccountID, let appTeam = app.teamIdentifier, let targetTeamID, appTeam != targetTeamID {
                continue
            }

            let isSelf = app.isSelfApp || app.bundleIdentifier == locSignBundleID
            if isSelf { locSignIncluded = true }

            let attribution: SlotAttribution
            if isSelf {
                attribution = .locSignSelfDetected
            } else if let appTeam = app.teamIdentifier, let targetTeamID, appTeam == targetTeamID {
                attribution = .verifiedAccountMatch
            } else {
                attribution = .unverifiedTeam
            }

            let consumes = (app.installationStatus == .installed || app.signingStatus == .installed || app.signingStatus == .signed || app.signingStatus == .expiringSoon || app.signingStatus == .refreshRequired)
            entries.append(
                AppSlotEntry(
                    id: app.id,
                    appName: app.name,
                    bundleIdentifier: app.bundleIdentifier,
                    accountID: targetAccountID,
                    teamIdentifier: app.teamIdentifier,
                    attribution: attribution,
                    expirationDate: app.provisioningExpirationDate,
                    consumesSlot: consumes
                )
            )
        }

        // LocSign Self-Slot Accounting: explicitly account for LocSign itself when installed
        // under the same free account so users don't mistakenly think they have 3 free slots left.
        if includeLocSignSelfSlot && !locSignIncluded {
            entries.insert(
                AppSlotEntry(
                    id: "self-\(locSignBundleID)",
                    appName: "LocSign",
                    bundleIdentifier: locSignBundleID,
                    accountID: targetAccountID,
                    teamIdentifier: targetTeamID,
                    attribution: .locSignSelfDetected,
                    expirationDate: nil,
                    consumesSlot: true
                ),
                at: 0
            )
        }

        let usedSlots = entries.filter(\.consumesSlot).count
        let effectiveAppIDs = max(trackedAppIDCount, usedSlots)

        var warnings: [String] = []
        if let maxSlots = policy.maxActiveAppSlots {
            let remaining = maxSlots - usedSlots
            if remaining <= 0 {
                warnings.append("All \(maxSlots) tracked app slots are currently occupied.")
            } else if remaining == 1 {
                warnings.append("Only 1 app slot remaining on this account policy.")
            }
        }
        if let maxIDs = policy.maxAppIDsPerWindow {
            if effectiveAppIDs >= maxIDs {
                warnings.append("Tracked App ID limit reached (\(effectiveAppIDs)/\(maxIDs)). Cannot register new App IDs until the window resets.")
            } else if maxIDs - effectiveAppIDs <= 2 {
                warnings.append("Approaching App ID limit (\(effectiveAppIDs)/\(maxIDs) tracked locally).")
            }
        }

        let now = Date()
        for entry in entries {
            if let exp = entry.expirationDate {
                let level = ExpirationEvaluator.warningLevel(expirationDate: exp, relativeTo: now)
                if level == .expired {
                    warnings.append("\(entry.appName) provisioning profile has expired.")
                } else if level == .within1Day || level == .within3Days {
                    warnings.append("\(entry.appName) provisioning profile expires soon (\(level.displayName)).")
                }
            }
        }

        return AppSlotSummary(
            accountID: targetAccountID,
            tier: tier,
            policy: policy,
            entries: entries,
            usedAppSlots: usedSlots,
            trackedAppIDsUsed: effectiveAppIDs,
            isLocalTrackingOnly: !(account?.isVerifiedByApple ?? false),
            warnings: warnings
        )
    }
}
