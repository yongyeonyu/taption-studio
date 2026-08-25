import Foundation
import Testing
import TaptionCoreEngine
@testable import Taption

private final class NLEClipEditManifestReplacementFailingFileManager: FileManager {
    private let rejectedURL: URL

    init(rejectedURL: URL) {
        self.rejectedURL = rejectedURL.standardizedFileURL
        super.init()
    }

    override func fileExists(atPath path: String) -> Bool {
        if URL(fileURLWithPath: path).standardizedFileURL == rejectedURL {
            return false
        }
        return super.fileExists(atPath: path)
    }

    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        if dstURL.standardizedFileURL == rejectedURL {
            throw CocoaError(.fileWriteUnknown)
        }
        try super.moveItem(at: srcURL, to: dstURL)
    }
}

struct AISSProjectNLEClipEditCacheStoreTests {
    private typealias Store = AISSProjectNLEClipEditCacheStore

    @Test func cacheRoundTripsInsideManagedProjectAssets() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }

        #expect(save(fixture))
        guard case .restored(let hydrated) = restore(fixture) else {
            Issue.record("Expected validated Clip Edit cache")
            return
        }
        #expect(hydrated.projection == fixture.projection)
        #expect(hydrated.manifest.schema == Store.schema)
        #expect(hydrated.manifest.clipCount == 2)
        #expect(hydrated.manifest.subtitleCount == 1)
        #expect(hydrated.manifest.subtitlePieceCount == 2)
        let payloadURL = Store.payloadURL(
            projectURL: fixture.projectURL,
            filename: hydrated.manifest.payloadFilename
        )
        #expect(
            payloadURL.deletingLastPathComponent().standardizedFileURL.path
                == TaptionFCPXMLProjectWriter.assetsDirectoryURL(
                    for: fixture.projectURL
                ).standardizedFileURL.path
        )
        #expect(AISSProjectCacheCompression.isGzipFile(payloadURL))
    }

    @Test func canonicalOrRuntimeMismatchFailsClosed() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        #expect(save(fixture))

        let canonicalMismatch = Store.restore(
            projectURL: fixture.projectURL,
            expectedProjectIdentity: fixture.projectURL.lastPathComponent,
            expectedFPS: fixture.fps,
            expectedTotalFrames: fixture.totalFrames,
            expectedSourceMediaFingerprint: fixture.sourceFingerprint,
            expectedAnalysisIdentity: fixture.analysisIdentity,
            canonicalFCPXMLData: Data("changed".utf8),
            canonicalSRTData: fixture.srt
        )
        #expect(canonicalMismatch == .miss(reason: "canonical_fcpxml_mismatch"))

        let runtimeMismatch = Store.restore(
            projectURL: fixture.projectURL,
            expectedProjectIdentity: fixture.projectURL.lastPathComponent,
            expectedFPS: fixture.fps,
            expectedTotalFrames: fixture.totalFrames,
            expectedSourceMediaFingerprint: fixture.sourceFingerprint,
            expectedAnalysisIdentity: .init(
                runtimeVersion: "different",
                runtimeContractTag: fixture.analysisIdentity.runtimeContractTag,
                runtimeSourceRevision: fixture.analysisIdentity.runtimeSourceRevision,
                analysisSchema: fixture.analysisIdentity.analysisSchema
            ),
            canonicalFCPXMLData: fixture.fcpxml,
            canonicalSRTData: fixture.srt
        )
        #expect(runtimeMismatch == .miss(reason: "analysis_identity_mismatch"))
    }

    @Test func corruptPayloadIsOnlyACacheMiss() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        #expect(save(fixture))
        let manifestData = try Data(
            contentsOf: Store.manifestURL(projectURL: fixture.projectURL)
        )
        let manifest = try JSONDecoder().decode(Store.Manifest.self, from: manifestData)
        let payloadURL = Store.payloadURL(
            projectURL: fixture.projectURL,
            filename: manifest.payloadFilename
        )
        try Data("corrupt".utf8).write(to: payloadURL)

        #expect(restore(fixture) == .miss(reason: "payload_hash_mismatch"))
        #expect(try Data(contentsOf: fixture.projectURL) == fixture.fcpxml)
    }

    @Test func rejectedSaveLeavesLastValidatedGenerationReadable() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        #expect(save(fixture))
        let manifestURL = Store.manifestURL(projectURL: fixture.projectURL)
        let originalManifest = try Data(contentsOf: manifestURL)

        #expect(!Store.save(
            projection: fixture.projection,
            fps: fixture.fps,
            totalFrames: fixture.totalFrames,
            sourceMediaFingerprint: fixture.sourceFingerprint,
            analysisIdentity: fixture.analysisIdentity,
            canonicalFCPXMLData: fixture.fcpxml,
            canonicalSRTData: fixture.srt,
            projectIdentity: "",
            projectURL: fixture.projectURL
        ))
        #expect(try Data(contentsOf: manifestURL) == originalManifest)
        guard case .restored = restore(fixture) else {
            Issue.record("Rejected generation damaged the last valid cache")
            return
        }
    }

    @Test func successfulReplacementKeepsOnlyCurrentPayloadGeneration() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        #expect(save(fixture))
        #expect(save(fixture))

        guard case .restored(let hydrated) = restore(fixture) else {
            Issue.record("Expected replacement generation")
            return
        }
        #expect(hydrated.manifest.saveGeneration == 2)
        let payloads = try FileManager.default.contentsOfDirectory(
            atPath: Store.assetsDirectoryURL(projectURL: fixture.projectURL).path
        ).filter {
            $0.hasPrefix(Store.payloadFilenamePrefix)
                && $0.hasSuffix(Store.payloadFilenameSuffix)
        }
        #expect(payloads == [hydrated.manifest.payloadFilename])
    }

    @Test func interruptedManifestPublicationKeepsLastValidatedGeneration() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        #expect(save(fixture))
        let manifestURL = Store.manifestURL(projectURL: fixture.projectURL)
        let originalManifestData = try Data(contentsOf: manifestURL)
        let originalManifest = try JSONDecoder().decode(
            Store.Manifest.self,
            from: originalManifestData
        )
        let failingFileManager = NLEClipEditManifestReplacementFailingFileManager(
            rejectedURL: manifestURL
        )

        #expect(!save(fixture, fileManager: failingFileManager))
        #expect(try Data(contentsOf: manifestURL) == originalManifestData)
        guard case .restored(let hydrated) = restore(fixture) else {
            Issue.record("Interrupted publication damaged the last valid cache")
            return
        }
        #expect(hydrated.manifest.saveGeneration == originalManifest.saveGeneration)
        #expect(hydrated.manifest.payloadFilename == originalManifest.payloadFilename)
    }

    private struct Fixture {
        let rootURL: URL
        let projectURL: URL
        let projection: NLEClipEditProjectionCache
        let fps: Store.RationalRate
        let totalFrames: Int
        let sourceFingerprint: String
        let analysisIdentity: Store.AnalysisIdentity
        let fcpxml: Data
        let srt: Data
    }

    private func makeFixture() throws -> Fixture {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("nle-clip-cache-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let projectURL = rootURL.appendingPathComponent("Sample.fcpxml")
        let fcpxml = Data("<fcpxml version=\"1.11\"/>".utf8)
        let srt = Data("1\n00:00:00,000 --> 00:00:00,500\nHello\n".utf8)
        try fcpxml.write(to: projectURL)
        try FileManager.default.createDirectory(
            at: TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL),
            withIntermediateDirectories: true
        )
        try srt.write(to: TaptionFCPXMLProjectWriter.srtSidecarURL(for: projectURL))
        let clips = [clip("a", 0), clip("b", 10)]
        let projection = try #require(NLEClipEditProjectionCache(
            clips: clips,
            subtitles: [NLEClipEditSubtitleSlice(
                id: UUID(),
                startFrame: 8,
                endFrame: 12
            )],
            transitions: [NLEClipTransition(
                leftClipID: "a",
                rightClipID: "b",
                durationFrames: 2
            )],
            timelineFPS: 30
        ))
        return Fixture(
            rootURL: rootURL,
            projectURL: projectURL,
            projection: projection,
            fps: .init(numerator: 30, denominator: 1),
            totalFrames: 20,
            sourceFingerprint: "source-fingerprint",
            analysisIdentity: .init(
                runtimeVersion: "1.1.0",
                runtimeContractTag: "contract",
                runtimeSourceRevision: "source",
                analysisSchema: "schema"
            ),
            fcpxml: fcpxml,
            srt: srt
        )
    }

    private func save(
        _ fixture: Fixture,
        fileManager: FileManager = .default
    ) -> Bool {
        Store.save(
            projection: fixture.projection,
            fps: fixture.fps,
            totalFrames: fixture.totalFrames,
            sourceMediaFingerprint: fixture.sourceFingerprint,
            analysisIdentity: fixture.analysisIdentity,
            canonicalFCPXMLData: fixture.fcpxml,
            canonicalSRTData: fixture.srt,
            projectIdentity: fixture.projectURL.lastPathComponent,
            projectURL: fixture.projectURL,
            fileManager: fileManager
        )
    }

    private func restore(_ fixture: Fixture) -> Store.RestoreOutcome {
        Store.restore(
            projectURL: fixture.projectURL,
            expectedProjectIdentity: fixture.projectURL.lastPathComponent,
            expectedFPS: fixture.fps,
            expectedTotalFrames: fixture.totalFrames,
            expectedSourceMediaFingerprint: fixture.sourceFingerprint,
            expectedAnalysisIdentity: fixture.analysisIdentity,
            canonicalFCPXMLData: fixture.fcpxml,
            canonicalSRTData: fixture.srt
        )
    }

    private func clip(_ id: String, _ start: Int) -> NLETimelineClip {
        NLETimelineClip(
            id: id,
            trackID: "video",
            trackType: "video",
            trackOrder: 0,
            order: start / 10,
            timelineStartFrame: start,
            timelineEndFrame: start + 10,
            sourceStartFrame: 0,
            sourceEndFrame: 10,
            sourceMediaFrameCount: 10,
            sourceFPS: 30,
            sourceInstanceID: id,
            isVideo: true
        )
    }
}
