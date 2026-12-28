import Foundation

/// Persists LocSign's tracked application library locally in Application Support.
/// Never invents signing dates, certificates, or expiration dates.
public actor ManagedAppRepository: ManagedAppRepositoryManaging {
    private var apps: [ManagedApp]
    private let storageURL: URL?

    public init(storageURL: URL? = nil) {
        if let storageURL {
            self.storageURL = storageURL
        } else if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let dir = appSupport.appendingPathComponent("LocSign", isDirectory: true)
            self.storageURL = dir.appendingPathComponent("managed_apps.json")
        } else {
            self.storageURL = nil
        }

        if let url = self.storageURL,
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([ManagedApp].self, from: data) {
            self.apps = decoded
        } else {
            self.apps = []
        }
    }

    public func loadApps() async -> [ManagedApp] {
        apps
    }

    public func saveApp(_ app: ManagedApp) async {
        apps.removeAll { $0.id == app.id }
        apps.append(app)
        apps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        persist()
    }

    public func removeApp(id: String) async {
        apps.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        guard let storageURL else { return }
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(apps) {
            try? data.write(to: storageURL, options: [.atomic, .completeFileProtection])
        }
    }
}
