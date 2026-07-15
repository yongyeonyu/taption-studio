import Foundation
import Testing
@testable import Taption

/// Q8 — iCloud Documents project sync foundation. Device-free coverage of the
/// container path math, the local↔iCloud location policy, the opt-in preference,
/// and the relocation enumeration. (Live cross-device sync is verified on device.)
struct TaptionICloudProjectContainerTests {
    private func makeTempDir() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("q8-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - Container path

    @Test func buildsProjectsDirectoryUnderDocuments() {
        let container = URL(fileURLWithPath: "/private/mobile/iCloud~com~taption~app", isDirectory: true)
        let projects = TaptionICloudProjectContainer.projectsDirectoryURL(
            ubiquityContainerURL: container
        )
        #expect(projects?.lastPathComponent == "project")
        #expect(projects?.deletingLastPathComponent().lastPathComponent == "Documents")
        #expect(projects?.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent
            == "iCloud~com~taption~app")
    }

    // MARK: - Location policy

    @Test func policyPrefersICloudWhenOptedInAndAvailable() {
        let local = URL(fileURLWithPath: "/Documents/project", isDirectory: true)
        let cloud = URL(fileURLWithPath: "/iCloud/Documents/project", isDirectory: true)
        let resolution = TaptionProjectStorageLocationPolicy.resolve(
            preferICloud: true,
            iCloudProjectsDirectory: cloud,
            localProjectsDirectory: local
        )
        #expect(resolution.isICloud)
        #expect(resolution.directory == cloud.standardizedFileURL)
    }

    @Test func policyFallsBackToLocalWhenOptedInButSignedOut() {
        let local = URL(fileURLWithPath: "/Documents/project", isDirectory: true)
        let resolution = TaptionProjectStorageLocationPolicy.resolve(
            preferICloud: true,
            iCloudProjectsDirectory: nil,
            localProjectsDirectory: local
        )
        #expect(!resolution.isICloud)
        #expect(resolution.directory == local.standardizedFileURL)
    }

    @Test func policyUsesLocalWhenOptedOut() {
        let local = URL(fileURLWithPath: "/Documents/project", isDirectory: true)
        let cloud = URL(fileURLWithPath: "/iCloud/Documents/project", isDirectory: true)
        let resolution = TaptionProjectStorageLocationPolicy.resolve(
            preferICloud: false,
            iCloudProjectsDirectory: cloud,
            localProjectsDirectory: local
        )
        #expect(!resolution.isICloud)
        #expect(resolution.directory == local.standardizedFileURL)
    }

    // MARK: - Preference

    @Test func preferenceDefaultsOffAndRoundTrips() {
        let defaults = UserDefaults(suiteName: "q8-pref-\(UUID().uuidString)")!
        #expect(!TaptionICloudProjectSyncPreference.isEnabled(defaults: defaults))
        TaptionICloudProjectSyncPreference.setEnabled(true, defaults: defaults)
        #expect(TaptionICloudProjectSyncPreference.isEnabled(defaults: defaults))
        TaptionICloudProjectSyncPreference.setEnabled(false, defaults: defaults)
        #expect(!TaptionICloudProjectSyncPreference.isEnabled(defaults: defaults))
    }

    // MARK: - Relocation enumeration

    @Test func enumeratesUnsyncedPackagesOnly() throws {
        let fm = FileManager.default
        let source = makeTempDir()
        let destination = makeTempDir()
        defer {
            try? fm.removeItem(at: source)
            try? fm.removeItem(at: destination)
        }

        // Two packages in source; one already present in destination; one loose
        // (non-package) file that must be ignored.
        for name in ["A.taptionproj", "B.taptionproj"] {
            try fm.createDirectory(
                at: source.appendingPathComponent(name, isDirectory: true),
                withIntermediateDirectories: true
            )
        }
        try "x".write(
            to: source.appendingPathComponent("loose.fcpxml"), atomically: true, encoding: .utf8
        )
        try fm.createDirectory(
            at: destination.appendingPathComponent("A.taptionproj", isDirectory: true),
            withIntermediateDirectories: true
        )

        let pending = TaptionProjectRelocation.pendingMoves(from: source, to: destination)
        #expect(pending.count == 1)
        #expect(pending.first?.source.lastPathComponent == "B.taptionproj")
        #expect(pending.first?.destination.lastPathComponent == "B.taptionproj")
        #expect(pending.first?.destination.deletingLastPathComponent().standardizedFileURL
            == destination.standardizedFileURL)
    }

    @Test func enumerationIsEmptyForMissingSource() {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("q8-missing-\(UUID().uuidString)", isDirectory: true)
        let destination = makeTempDir()
        defer { try? FileManager.default.removeItem(at: destination) }
        #expect(TaptionProjectRelocation.pendingMoves(from: missing, to: destination).isEmpty)
    }
}
