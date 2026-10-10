import Foundation
import Testing
@testable import Taption

/// Bundle persistence for the raw source-caption layer and the revision overlay.
/// Save must be all-or-nothing and restore must fail closed, exactly like the
/// source waveform asset it sits next to — a caption asset that half-restores
/// would put text on the wrong words.
struct AISSProjectSourceSubtitleAssetStoreTests {
    @Test func photoFrameRoundingAliasRejectsOtherSourcesAndAmbiguity() {
        let raw = "photos|asset/L0/001|107669|1796272|59940"
        let grid = "photos|asset/L0/001|107669|1796278|59940"
        #expect(AISSProjectSourceSubtitleAssetStore.matchingPhotoSourceKey(grid, among: [raw]) == raw)
        #expect(AISSProjectSourceSubtitleAssetStore.matchingPhotoSourceKey(raw, among: [grid]) == grid)
        #expect(AISSProjectSourceSubtitleAssetStore.matchingPhotoSourceKey(grid, among: [raw, grid]) == grid)
        for milliseconds in [1_796_269, 1_796_286] {
            let roundedEdge = "photos|asset/L0/001|107669|\(milliseconds)|59940"
            #expect(AISSProjectSourceSubtitleAssetStore.matchingPhotoSourceKey(grid, among: [roundedEdge]) == roundedEdge)
        }
        for other in [
            "photos|other/L0/001|107669|1796272|59940",
            "photos|asset/L0/001|107668|1796272|59940",
            "photos|asset/L0/001|107669|1796272|60000",
            "photos|asset/L0/001|107669|1796250|59940",
            "photos|asset/L0/001|107669|1796268|59940",
            "photos|asset/L0/001|107669|1796287|59940",
            "canonical|asset/L0/001|107669|1796272|59940"
        ] {
            #expect(AISSProjectSourceSubtitleAssetStore.matchingPhotoSourceKey(grid, among: [other]) == nil)
        }
        let secondRaw = "photos|asset/L0/001|107669|1796273|59940"
        #expect(AISSProjectSourceSubtitleAssetStore.matchingPhotoSourceKey(grid, among: [raw, secondRaw]) == nil)
        #expect(AISSProjectSourceSubtitleAssetStore.matchingPhotoSourceKey(raw, among: [secondRaw]) == nil)
    }

    @Test func photoFrameRoundingRestoresOriginalDomainAndOverlayWithoutRewriting() throws {
        let projectURL = try Self.makeProjectURL()
        defer { try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent()) }
        let raw = "photos|asset/L0/001|107669|1796272|59940"
        let grid = "photos|asset/L0/001|107669|1796278|59940"
        let domain = try #require(NLESourceSubtitleDomain(
            fps: 60_000.0 / 1_001,
            mediaFrameCount: 107_669,
            entries: [Self.entry(3_000, 3_100, "Preserved")]
        ))
        let overlay = NLESourceSubtitleOverlay.empty
            .applyingInsertion(Self.entry(30, 60, "Inserted", origin: .userInserted))
        #expect(AISSProjectSourceSubtitleAssetStore.save(domain: domain, sourceKey: raw, projectURL: projectURL))
        #expect(AISSProjectSourceSubtitleAssetStore.save(overlay: overlay, sourceKey: raw, projectURL: projectURL))
        let payloadURL = AISSProjectSourceSubtitleAssetStore.domainURL(projectURL: projectURL, sourceKey: raw)
        let before = try Data(contentsOf: payloadURL)
        let restoredKey = AISSProjectSourceSubtitleAssetStore.restorationSourceKey(projectURL: projectURL, requested: grid)
        #expect(restoredKey == raw)
        #expect(AISSProjectSourceSubtitleAssetStore.restoreDomain(projectURL: projectURL, sourceKey: restoredKey) == .restored(domain))
        #expect(AISSProjectSourceSubtitleAssetStore.restoreOverlay(projectURL: projectURL, sourceKey: restoredKey) == .restored(overlay))
        #expect(try Data(contentsOf: payloadURL) == before)
        #expect(!FileManager.default.fileExists(atPath: AISSProjectSourceSubtitleAssetStore.domainURL(projectURL: projectURL, sourceKey: grid).path))

        try Data("corrupt".utf8).write(to: payloadURL)
        guard case .miss = AISSProjectSourceSubtitleAssetStore.restoreDomain(projectURL: projectURL, sourceKey: restoredKey) else {
            Issue.record("An alias must not bypass the stored payload hash")
            return
        }
        #expect(AISSProjectSourceSubtitleAssetStore.save(
            domain: try Self.makeDomain(), sourceKey: raw, projectURL: projectURL
        ))
        #expect(AISSProjectSourceSubtitleAssetStore.restorationSourceKey(
            projectURL: projectURL, requested: grid
        ) == grid)
    }

    private static let sourceKey = "canonical|source.mov|4096|1700000000"
    private static let otherSourceKey = "canonical|other.mov|2048|1700000001"

    private static func makeProjectURL() throws -> URL {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("source-subtitle-asset-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("project.fcpxml")
    }

    private static func entry(
        id: UUID = UUID(),
        _ startFrame: Int,
        _ endFrame: Int,
        _ text: String,
        origin: NLESourceSubtitleOrigin = .automaticRecognition
    ) -> NLESourceSubtitleEntry {
        NLESourceSubtitleEntry(
            id: id,
            startFrame: startFrame,
            endFrame: endFrame,
            text: text,
            origin: origin
        )
    }

    private static func makeDomain(
        recognizedRanges: [Range<Int>] = [0..<900]
    ) throws -> NLESourceSubtitleDomain {
        try #require(
            NLESourceSubtitleDomain(
                fps: 30_000.0 / 1_001.0,
                mediaFrameCount: 900,
                entries: [
                    Self.entry(0, 30, "첫 줄", origin: .importedFile),
                    Self.entry(60, 120, "second line")
                ],
                recognizedRanges: recognizedRanges
            )
        )
    }

    @Test("A source caption asset round-trips through the project bundle")
    func domainRoundTrips() throws {
        let projectURL = try Self.makeProjectURL()
        let domain = try Self.makeDomain()
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        let outcome = AISSProjectSourceSubtitleAssetStore.restoreDomain(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        #expect(outcome == .restored(domain))
    }

    @Test("Partial recognition coverage is persisted so a background pass can resume")
    func partialCoverageIsPersisted() throws {
        let projectURL = try Self.makeProjectURL()
        let partial = try Self.makeDomain(recognizedRanges: [0..<300, 500..<600])
        #expect(!partial.isFullyRecognized)
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                domain: partial,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        guard case .restored(let restored) = AISSProjectSourceSubtitleAssetStore.restoreDomain(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        ) else {
            Issue.record("Expected a restored domain")
            return
        }
        #expect(restored.recognizedRanges == [0..<300, 500..<600])
        #expect(restored.unrecognizedRanges(within: 0..<900) == [300..<500, 600..<900])
    }

    @Test("The revision overlay round-trips with its edits, removals and insertions")
    func overlayRoundTrips() throws {
        let projectURL = try Self.makeProjectURL()
        let editedID = UUID()
        let removedID = UUID()
        let overlay = NLESourceSubtitleOverlay.empty
            .applyingEdit(Self.entry(id: editedID, 0, 45, "고친 자막"))
            .applyingRemoval(entryID: removedID)
            .applyingInsertion(Self.entry(200, 240, "새 줄", origin: .userInserted))
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                overlay: overlay,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        let outcome = AISSProjectSourceSubtitleAssetStore.restoreOverlay(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        #expect(outcome == .restored(overlay))

        guard case .restored(let restored) = outcome else { return }
        #expect(restored.revision(for: editedID)?.entry?.text == "고친 자막")
        #expect(restored.revision(for: removedID)?.kind == .removed)
        #expect(restored.insertions.map(\.text) == ["새 줄"])
    }

    @Test("Assets are keyed per source, so one source never answers for another")
    func assetsAreKeyedPerSource() throws {
        let projectURL = try Self.makeProjectURL()
        let domain = try Self.makeDomain()
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        #expect(
            AISSProjectSourceSubtitleAssetStore.restoreDomain(
                projectURL: projectURL,
                sourceKey: Self.otherSourceKey
            ) == .miss(reason: "manifest_missing")
        )
        #expect(
            AISSProjectSourceSubtitleAssetStore.restoreDomain(
                projectURL: projectURL,
                sourceKey: ""
            ) == .miss(reason: "source_identity_missing")
        )
    }

    @Test("A tampered payload fails closed instead of restoring wrong captions")
    func tamperedPayloadFailsClosed() throws {
        let projectURL = try Self.makeProjectURL()
        let domain = try Self.makeDomain()
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        let payloadURL = AISSProjectSourceSubtitleAssetStore.domainURL(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        var payload = try String(contentsOf: payloadURL, encoding: .utf8)
        payload = payload.replacingOccurrences(of: "second line", with: "TAMPERED LINE")
        try payload.write(to: payloadURL, atomically: true, encoding: .utf8)

        #expect(
            AISSProjectSourceSubtitleAssetStore.restoreDomain(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ) == .miss(reason: "hash_mismatch")
        )
    }

    @Test("A missing payload and a corrupt manifest both fail closed")
    func missingAndCorruptAssetsFailClosed() throws {
        let projectURL = try Self.makeProjectURL()
        let domain = try Self.makeDomain()
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        let payloadURL = AISSProjectSourceSubtitleAssetStore.domainURL(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        try FileManager.default.removeItem(at: payloadURL)
        #expect(
            AISSProjectSourceSubtitleAssetStore.restoreDomain(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ) == .miss(reason: "payload_missing")
        )

        let manifestURL = AISSProjectSourceSubtitleAssetStore.domainManifestURL(
            projectURL: projectURL,
            sourceKey: Self.sourceKey
        )
        try Data("not json".utf8).write(to: manifestURL)
        #expect(
            AISSProjectSourceSubtitleAssetStore.restoreDomain(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ) == .miss(reason: "manifest_corrupt")
        )
    }

    @Test("A domain manifest cannot restore as an overlay and vice versa")
    func rolesAreNotInterchangeable() throws {
        let projectURL = try Self.makeProjectURL()
        let domain = try Self.makeDomain()
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        // The overlay asset has its own filename, so a domain-only bundle simply
        // has no overlay to restore.
        #expect(
            AISSProjectSourceSubtitleAssetStore.restoreOverlay(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ) == .miss(reason: "manifest_missing")
        )

        // Cross-wiring the manifests must be rejected on role, not accepted.
        let domainManifest = try Data(
            contentsOf: AISSProjectSourceSubtitleAssetStore.domainManifestURL(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            )
        )
        try domainManifest.write(
            to: AISSProjectSourceSubtitleAssetStore.overlayManifestURL(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            )
        )
        #expect(
            AISSProjectSourceSubtitleAssetStore.restoreOverlay(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            ) == .miss(reason: "manifest_mismatch")
        )
    }

    @Test("Saving twice is idempotent and leaves one committed generation")
    func repeatedSavesAreIdempotent() throws {
        let projectURL = try Self.makeProjectURL()
        let domain = try Self.makeDomain()
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        let firstBytes = try Data(
            contentsOf: AISSProjectSourceSubtitleAssetStore.domainURL(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            )
        )
        #expect(
            AISSProjectSourceSubtitleAssetStore.save(
                domain: domain,
                sourceKey: Self.sourceKey,
                projectURL: projectURL
            )
        )
        let secondBytes = try Data(
            contentsOf: AISSProjectSourceSubtitleAssetStore.domainURL(
                projectURL: projectURL,
                sourceKey: Self.sourceKey
            )
        )
        #expect(firstBytes == secondBytes)

        let assetsDirectory = AISSProjectSourceSubtitleAssetStore.assetsDirectoryURL(
            projectURL: projectURL
        )
        let leftovers = try FileManager.default
            .contentsOfDirectory(atPath: assetsDirectory.path)
            .filter { $0.contains(".tmp-") }
        #expect(leftovers.isEmpty)
    }

    @Test("An empty source key writes nothing durable")
    func emptySourceKeyIsRejected() throws {
        let projectURL = try Self.makeProjectURL()
        let domain = try Self.makeDomain()
        #expect(
            !AISSProjectSourceSubtitleAssetStore.save(
                domain: domain,
                sourceKey: "",
                projectURL: projectURL
            )
        )
        #expect(
            !AISSProjectSourceSubtitleAssetStore.save(
                overlay: .empty,
                sourceKey: "",
                projectURL: projectURL
            )
        )
    }
}
