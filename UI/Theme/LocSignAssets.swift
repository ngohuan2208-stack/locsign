import SwiftUI

/// Typed accessors for LocSign's 3D PNG hero assets and existing catalog items.
/// Note: All new v0.2.0 assets are raster PNGs (no new SVGs).
public enum LocSignAssets {
    // Branding
    public static let logo = Image("LocSignLogo")
    public static let logoMonochrome = Image("LocSignLogoMonochrome")

    // v0.2.0 3D PNG Hero Illustrations
    public enum Heroes {
        public static let brandCube = Image("HeroBrandCube")
        public static let accountAuth = Image("HeroAccountAuth")
        public static let appSlots0 = Image("HeroAppSlots0")
        public static let appSlots = Image("HeroAppSlots")
        public static let appSlots2 = Image("HeroAppSlots2")
        public static let appSlots3 = Image("HeroAppSlots3")
        public static let ipaPackage = Image("HeroIPAPackage")
        public static let securityShield = Image("HeroSecurityShield")
        public static let sourceCatalog = Image("HeroSourceCatalog")
        public static let activityRefresh = Image("HeroActivityRefresh")
        public static let localVPN = Image("HeroLocalVPN")
        public static let reinstallBootstrap = Image("HeroReinstallBootstrap")
        public static let anisetteNode = Image("HeroAnisetteNode")
        public static let certManager = Image("HeroCertManager")

        /// Returns the sequential 3D slot illustration matching the exact count of used slots (0...3).
        public static func appSlots(usedCount: Int) -> Image {
            switch max(0, min(3, usedCount)) {
            case 0: return appSlots0
            case 1: return appSlots
            case 2: return appSlots2
            default: return appSlots3
            }
        }
    }

    // Legacy feature icons (from v0.1.0)
    public enum Icons {
        public static let myApps = Image("icon-my-apps")
        public static let installIPA = Image("icon-install-ipa")
        public static let signedApps = Image("icon-signed-apps")
        public static let certificates = Image("icon-certificates")
        public static let provisioning = Image("icon-provisioning")
        public static let sources = Image("icon-sources")
        public static let signing = Image("icon-signing")
        public static let deviceInfo = Image("icon-device-info")
        public static let anisette = Image("icon-anisette")
        public static let refresh = Image("icon-refresh")
        public static let verify = Image("icon-verify")
        public static let settings = Image("icon-settings")
        public static let security = Image("icon-security")
        public static let releaseInfo = Image("icon-release-info")
        public static let activityHistory = Image("icon-activity-history")
    }

    // Legacy state vectors (from v0.1.0)
    public enum States {
        public static let noApps = Image("state-no-apps")
        public static let noCerts = Image("state-no-certs")
        public static let noIPA = Image("state-no-ipa")
        public static let analyzing = Image("state-analyzing")
        public static let signing = Image("state-signing")
        public static let installing = Image("state-installing")
        public static let signSuccess = Image("state-sign-success")
        public static let signFailed = Image("state-sign-failed")
        public static let certExpired = Image("state-cert-expired")
        public static let profileExpired = Image("state-profile-expired")
        public static let noConnection = Image("state-no-connection")
        public static let incompatible = Image("state-incompatible")
        public static let refreshing = Image("state-refreshing")
    }
}
