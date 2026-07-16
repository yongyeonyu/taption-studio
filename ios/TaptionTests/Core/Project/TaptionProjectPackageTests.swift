import Foundation
import Testing
@testable import Taption

/// T1 — project document-package (bundle) conversion. Covers the package↔inner
/// mapping, the loose→package migration (moving `.fcpxml` + `.assets`), and the
/// store/recents integration. All device-free (pure file I/O).
struct TaptionProjectPackageTests {
    private func atFrame(_ frame: Int) -> TimeInterval { (Double(frame) + 0.5) / 30.0 }
    private func lengthFrames(_ frames: Int) -> TimeInterval { (Double(frames) - 0.5) / 30.0 }

    /// Writes a real, reader-valid loose project (`<dir>/<name>.fcpxml` +
    /// `<dir>/<name>.assets/`) via the production writer, so migration is exercised
    /// against genuine on-disk state whose asset hashes must survive the move.
    @discardableResult
    private func makeLooseProject(named name: String, in dir: URL) throws -> URL {
        let src = URL(fileURLWithPath: "/tmp/\(name)_source.mov")
        let video = FinalCutProjectExportVideo(
            fileURL: src, displayName: "\(name)_source.mov",
            duration: atFrame(200), fps: 30, width: 1920, height: 1080
        )
        let clips = [
            FinalCutProjectExportClip(
                fileURL: src, displayName: "A",
                timelineStart: 0, sourceStart: 0, duration: lengthFrames(200)
            )
        ]
        let subtitles = [SubtitleSegment(index: 1, start: atFrame(10), end: atFrame(30), text: "cap")]
        let env = TaptionEditEnvironment(
            editor: TaptionEditEnvironment.EditorState(
                lastPlayheadFrame: 42,
                selectedNLEClipID: "fcpxml_clip_1",
                subtitleStorage: "external_srt",
                subtitleSRTPath: "\(name).srt",
                subtitleSegmentCount: 1,
                canvasDisplay: nil
            ),
            media: TaptionEditEnvironment.MediaIdentity(
                mediaSource: "file", photoLibraryIdentifier: nil, securityScopedBookmarkBase64: nil
            ),
            sttTracks: nil,
            vad: nil
        )
        let fcpxmlURL = dir.appendingPathComponent("\(name).fcpxml")
        _ = try TaptionFCPXMLProjectWriter().write(
            to: fcpxmlURL,
            video: video,
            subtitles: subtitles,
            clips: clips,
            environment: env,
            styleSettings: SubtitleStyleSettings()
        )
        return fcpxmlURL.standardizedFileURL
    }

    private func makeTempDir() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("taptionproj-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - Pure mapping

    @Test func recognizesPackageURLs() {
        #expect(TaptionProjectPackage.isPackageURL(URL(fileURLWithPath: "/p/Foo.taptionproj")))
        #expect(TaptionProjectPackage.isPackageURL(URL(fileURLWithPath: "/p/Foo.TAPTIONPROJ")))
        #expect(!TaptionProjectPackage.isPackageURL(URL(fileURLWithPath: "/p/Foo.fcpxml")))
    }

    @Test func mintsInnerURLInsidePackage() {
        let dir = URL(fileURLWithPath: "/p/project", isDirectory: true)
        let inner = TaptionProjectPackage.newInnerFCPXMLURL(stem: "Trip Vlog", in: dir)
        #expect(inner.lastPathComponent == "Trip Vlog.fcpxml")
        #expect(inner.deletingLastPathComponent().lastPathComponent == "Trip Vlog.taptionproj")
        #expect(TaptionProjectPackage.isPackagedInnerFCPXMLURL(inner))
        #expect(
            TaptionProjectPackage.enclosingPackageURL(forInnerFCPXML: inner)?.lastPathComponent
                == "Trip Vlog.taptionproj"
        )
    }

    @Test func looseFCPXMLHasNoEnclosingPackage() {
        let loose = URL(fileURLWithPath: "/p/project/Foo.fcpxml")
        #expect(TaptionProjectPackage.enclosingPackageURL(forInnerFCPXML: loose) == nil)
        #expect(!TaptionProjectPackage.isPackagedInnerFCPXMLURL(loose))
    }

    @Test func resolvesInnerFCPXMLByStemThenScan() throws {
        let fm = FileManager.default
        let dir = makeTempDir()
        defer { try? fm.removeItem(at: dir) }

        // Preferred: `<stem>.fcpxml`.
        let pkg = dir.appendingPathComponent("Alpha.taptionproj", isDirectory: true)
        try fm.createDirectory(at: pkg, withIntermediateDirectories: true)
        let preferred = pkg.appendingPathComponent("Alpha.fcpxml")
        try "x".write(to: preferred, atomically: true, encoding: .utf8)
        #expect(
            TaptionProjectPackage.innerFCPXMLURL(forPackage: pkg)?.standardizedFileURL
                == preferred.standardizedFileURL
        )

        // Fallback: a package whose inner spine name differs from the stem (as can
        // happen after a collision-suffixed migration) still resolves by scan.
        let pkg2 = dir.appendingPathComponent("Beta 2.taptionproj", isDirectory: true)
        try fm.createDirectory(at: pkg2, withIntermediateDirectories: true)
        let scanned = pkg2.appendingPathComponent("Beta.fcpxml")
        try "x".write(to: scanned, atomically: true, encoding: .utf8)
        #expect(
            TaptionProjectPackage.innerFCPXMLURL(forPackage: pkg2)?.standardizedFileURL
                == scanned.standardizedFileURL
        )
    }

    @Test func resolvesNilForEmptyPackage() throws {
        let fm = FileManager.default
        let dir = makeTempDir()
        defer { try? fm.removeItem(at: dir) }
        let pkg = dir.appendingPathComponent("Empty.taptionproj", isDirectory: true)
        try fm.createDirectory(at: pkg, withIntermediateDirectories: true)
        #expect(TaptionProjectPackage.innerFCPXMLURL(forPackage: pkg) == nil)
    }

    // MARK: - Migration

    @Test func migratesLooseProjectIntoPackagePreservingAssets() throws {
        let fm = FileManager.default
        let dir = makeTempDir()
        defer { try? fm.removeItem(at: dir) }

        let looseURL = try makeLooseProject(named: "Holiday", in: dir)
        let looseAssets = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: looseURL)
        #expect(fm.fileExists(atPath: looseURL.path))
        #expect(fm.fileExists(atPath: looseAssets.path))

        let migration = try #require(
            TaptionProjectPackage.migrateLooseProject(fcpxmlURL: looseURL)
        )

        // Loose items are gone; a single package holds both.
        #expect(!fm.fileExists(atPath: looseURL.path))
        #expect(!fm.fileExists(atPath: looseAssets.path))
        #expect(migration.packageURL.lastPathComponent == "Holiday.taptionproj")
        #expect(migration.newInnerURL.lastPathComponent == "Holiday.fcpxml")
        #expect(TaptionProjectPackage.isPackagedInnerFCPXMLURL(migration.newInnerURL))
        #expect(fm.fileExists(atPath: migration.newInnerURL.path))

        // The moved assets tree still hash-validates through the production reader —
        // proof the package layout keeps the reader/writer contract intact.
        let state = try TaptionFCPXMLProjectAssetsReader.validatedState(for: migration.newInnerURL)
        #expect(state != nil)
        #expect(state?.editEnvironment.editor?.lastPlayheadFrame == 42)
    }

    @Test func migrationIsIdempotentForAlreadyPackagedProject() throws {
        let fm = FileManager.default
        let dir = makeTempDir()
        defer { try? fm.removeItem(at: dir) }

        let looseURL = try makeLooseProject(named: "Once", in: dir)
        let first = try #require(TaptionProjectPackage.migrateLooseProject(fcpxmlURL: looseURL))
        // Re-running on the now-inner URL is a no-op.
        let second = try TaptionProjectPackage.migrateLooseProject(fcpxmlURL: first.newInnerURL)
        #expect(second == nil)
    }

    @Test func migrationReturnsNilForMissingFile() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let missing = dir.appendingPathComponent("Ghost.fcpxml")
        #expect(try TaptionProjectPackage.migrateLooseProject(fcpxmlURL: missing) == nil)
    }

    @Test func migratesEveryLooseProjectInDirectory() throws {
        let fm = FileManager.default
        let dir = makeTempDir()
        defer { try? fm.removeItem(at: dir) }

        try makeLooseProject(named: "One", in: dir)
        try makeLooseProject(named: "Two", in: dir)
        // An already-packaged project must be left untouched by the sweep.
        let packaged = TaptionProjectPackage.newInnerFCPXMLURL(stem: "Three", in: dir)
        try fm.createDirectory(
            at: packaged.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try "spine".write(to: packaged, atomically: true, encoding: .utf8)

        let migrations = TaptionProjectPackage.migrateLooseProjects(in: dir)
        #expect(migrations.count == 2)
        #expect(migrations.map { $0.packageURL.lastPathComponent }.sorted()
            == ["One.taptionproj", "Two.taptionproj"])
        // Re-running finds nothing new.
        #expect(TaptionProjectPackage.migrateLooseProjects(in: dir).isEmpty)
    }

    // MARK: - LocalAISSProjectStore integration

    @Test func storeListsPackagesByInnerFCPXML() throws {
        let fm = FileManager.default
        let projectDir = makeTempDir().appendingPathComponent("project", isDirectory: true)
        try fm.createDirectory(at: projectDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: projectDir.deletingLastPathComponent()) }

        try makeLooseProject(named: "Listed", in: projectDir)
        let store = LocalAISSProjectStore(projectDirectoryURL: projectDir)

        // Pre-migration: listed as the loose top-level fcpxml.
        #expect(store.projectFiles().map { $0.url.lastPathComponent } == ["Listed.fcpxml"])
        #expect(store.projectFiles().first?.url.deletingLastPathComponent().lastPathComponent
            == "project")

        // After migration: still listed by inner fcpxml, now inside the package.
        let migrations = store.migrateLooseProjectsToPackages()
        #expect(migrations.count == 1)
        let listed = try #require(store.projectFiles().first)
        #expect(listed.url.lastPathComponent == "Listed.fcpxml")
        #expect(listed.url.deletingLastPathComponent().lastPathComponent == "Listed.taptionproj")
    }

    @Test func storeDeletesWholePackageFromInnerURL() throws {
        let fm = FileManager.default
        let projectDir = makeTempDir().appendingPathComponent("project", isDirectory: true)
        try fm.createDirectory(at: projectDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: projectDir.deletingLastPathComponent()) }

        try makeLooseProject(named: "Doomed", in: projectDir)
        let store = LocalAISSProjectStore(projectDirectoryURL: projectDir)
        let migration = try #require(store.migrateLooseProjectsToPackages().first)

        // Deleting via the inner fcpxml URL removes the entire package wrapper.
        let removed = try store.deleteProject(at: migration.newInnerURL)
        #expect(removed)
        #expect(!fm.fileExists(atPath: migration.packageURL.path))
        #expect(store.projectFiles().isEmpty)
    }

    @Test func storeSkipsUnmanagedDeleteTarget() throws {
        let fm = FileManager.default
        let projectDir = makeTempDir().appendingPathComponent("project", isDirectory: true)
        try fm.createDirectory(at: projectDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: projectDir.deletingLastPathComponent()) }
        let store = LocalAISSProjectStore(projectDirectoryURL: projectDir)
        let outside = URL(fileURLWithPath: "/tmp/not-managed.taptionproj/x.fcpxml")
        #expect(try store.deleteProject(at: outside) == false)
    }

    // MARK: - RecentProjectStore remap

    @Test func remapsRecentEntryToMigratedPackagePath() {
        let defaults = UserDefaults(suiteName: "taptionproj-recents-\(UUID().uuidString)")!
        let store = RecentProjectStore(defaults: defaults, storageKey: "recents.test")

        let oldURL = URL(fileURLWithPath: "/p/project/Trip.fcpxml")
        let opened = Date(timeIntervalSince1970: 1_000_000)
        _ = store.recordProject(url: oldURL, now: opened, sourceKind: .fcpxmlProject, displayName: "Trip")
        #expect(store.load().first?.path == oldURL.standardizedFileURL.path)

        let newURL = URL(fileURLWithPath: "/p/project/Trip.taptionproj/Trip.fcpxml")
        let remapped = store.remapProjectPath(from: oldURL, to: newURL)
        let entry = remapped.first
        #expect(entry?.path == newURL.standardizedFileURL.path)
        #expect(entry?.displayName == "Trip")
        // Open history survives the move.
        #expect(entry?.lastOpenedAt == opened)
        // The stale loose path no longer resolves to an entry.
        #expect(!remapped.contains { $0.path == oldURL.standardizedFileURL.path })
    }

    @Test func remapIsNoOpWhenNothingMatches() {
        let defaults = UserDefaults(suiteName: "taptionproj-recents-\(UUID().uuidString)")!
        let store = RecentProjectStore(defaults: defaults, storageKey: "recents.test")
        _ = store.recordProject(
            url: URL(fileURLWithPath: "/p/project/Keep.fcpxml"),
            sourceKind: .fcpxmlProject, displayName: "Keep"
        )
        let before = store.load()
        let after = store.remapProjectPath(
            from: URL(fileURLWithPath: "/p/project/Absent.fcpxml"),
            to: URL(fileURLWithPath: "/p/project/Absent.taptionproj/Absent.fcpxml")
        )
        #expect(after.map(\.path) == before.map(\.path))
    }
}
