import Foundation
import UIKit

/// Reads verified runtime information about the current device and LocSign binary.
public enum DeviceInfoProvider {
    public static func current() -> DeviceInfo {
        let device = UIDevice.current
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        let bundleID = bundle.bundleIdentifier ?? "com.wstudio.locsign"

        var storageBytes: Int64?
        if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
           let freeSize = attrs[.systemFreeSize] as? NSNumber {
            storageBytes = freeSize.int64Value
        }

        return DeviceInfo(
            modelIdentifier: machineIdentifier(),
            systemName: device.systemName,
            systemVersion: device.systemVersion,
            architecture: architectureName(),
            availableStorageBytes: storageBytes,
            appVersion: version,
            appBuild: build,
            bundleIdentifier: bundleID
        )
    }

    private static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(Character(UnicodeScalar(UInt8(value))))
        }
        return identifier.isEmpty ? "Unknown" : identifier
    }

    private static func architectureName() -> String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }
}
