import Foundation

/// Q8 — iCloud Documents sync for Taption projects (iPad ↔ iPhone). Premised on T1:
/// a project is a single `.taptionproj` document package, so iCloud syncs it as one
/// item rather than a fragile loose folder. This owns the ubiquity-container
/// resolution and the local↔iCloud location decision.
///
/// The store default stays LOCAL (sync opt-in OFF): moving every user's projects
/// into iCloud changes where their data lives and requires on-device sync
/// verification plus an owner default-on decision. The plumbing here is exercised
/// device-free (path math, policy, preference, relocation enumeration); the live
/// switch and conflict handling are owned by device verification.
nonisolated enum TaptionICloudProjectContainer {
    /// Matches the entitlement / `NSUbiquitousContainers` identifier already
    /// declared for the app (and reused by the diagnostics log exporter).
    static let containerIdentifier = "iCloud.com.taption.app"

    /// Projects live under `<container>/Documents/project/` — the same
    /// document-scope-public `Documents` root declared in Info.plist, so the
    /// packages appear in Files under the app's iCloud folder.
    static let projectsFolderName = "project"

    /// iCloud Documents is usable only when an iCloud account is signed in.
    static func isAvailable(fileManager: FileManager = .default) -> Bool {
        fileManager.ubiquityIdentityToken != nil
    }

    /// `<ubiquityContainer>/Documents/project/`, or `nil` when iCloud is
    /// unavailable. `ubiquityContainerURL` is injectable so the path math is
    /// unit-testable without a live iCloud account.
    ///
    /// - Warning: the real `url(forUbiquityContainerIdentifier:)` performs blocking
    ///   I/O on first call and must be invoked off the main thread.
    static func projectsDirectoryURL(
        fileManager: FileManager = .default,
        ubiquityContainerURL: URL? = nil
    ) -> URL? {
        let resolvedContainerURL = ubiquityContainerURL
            ?? fileManager.url(forUbiquityContainerIdentifier: containerIdentifier)
        guard let containerURL = resolvedContainerURL else { return nil }
        return containerURL
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(projectsFolderName, isDirectory: true)
            .standardizedFileURL
    }
}

/// Pure decision of which directory backs the project store.
nonisolated enum TaptionProjectStorageLocationPolicy {
    struct Resolution: Equatable, Sendable {
        let directory: URL
        let isICloud: Bool
    }

    /// Resolves to iCloud only when the user opted in AND a container directory is
    /// available; otherwise the local Documents directory. An opted-in but
    /// signed-out device therefore degrades cleanly to local rather than losing the
    /// project directory entirely.
    static func resolve(
        preferICloud: Bool,
        iCloudProjectsDirectory: URL?,
        localProjectsDirectory: URL
    ) -> Resolution {
        if preferICloud, let cloud = iCloudProjectsDirectory {
            return Resolution(directory: cloud.standardizedFileURL, isICloud: true)
        }
        return Resolution(directory: localProjectsDirectory.standardizedFileURL, isICloud: false)
    }
}

/// Opt-in preference for iCloud project sync. Default OFF — a new, large,
/// device-verified feature ships behind an off switch (per the first-release
/// gating decision).
enum TaptionICloudProjectSyncPreference {
    private static let key = "taption.project.iCloudSyncEnabled"

    static func isEnabled(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key)
    }

    static func setEnabled(_ value: Bool, defaults: UserDefaults = .standard) {
        defaults.set(value, forKey: key)
    }
}

/// Relocation of `.taptionproj` packages between the local and iCloud project
/// directories when the sync preference flips. The *enumeration* (which packages
/// need to move) is pure and device-free; the actual move is a thin `setUbiquitous`
/// / `moveItem` call verified on device.
nonisolated enum TaptionProjectRelocation {
    struct PendingMove: Equatable, Sendable {
        let source: URL
        let destination: URL
    }

    /// Every `.taptionproj` package in `sourceDirectory` that does not already have
    /// a same-named package in `destinationDirectory`. Non-package entries and
    /// already-synced names are skipped, so a re-run after a partial move is a
    /// no-op for the completed items.
    static func pendingMoves(
        from sourceDirectory: URL,
        to destinationDirectory: URL,
        fileManager: FileManager = .default
    ) -> [PendingMove] {
        guard let entries = try? fileManager.contentsOfDirectory(
            at: sourceDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return entries
            .filter { TaptionProjectPackage.isPackageURL($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { source in
                let destination = destinationDirectory
                    .appendingPathComponent(source.lastPathComponent, isDirectory: true)
                guard !fileManager.fileExists(atPath: destination.path) else { return nil }
                return PendingMove(
                    source: source.standardizedFileURL,
                    destination: destination.standardizedFileURL
                )
            }
    }
}
