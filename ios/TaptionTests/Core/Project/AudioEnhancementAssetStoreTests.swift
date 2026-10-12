import CryptoKit
import Foundation
import Testing
@testable import Taption

private func canonicalAudioEnhancementTestPath(_ url: URL) -> String {
    var existingAncestor = url.standardizedFileURL
    var missingComponents: [String] = []
    while existingAncestor.pathComponents.count > 1,
          !FileManager.default.fileExists(atPath: existingAncestor.path) {
        missingComponents.append(existingAncestor.lastPathComponent)
        existingAncestor.deleteLastPathComponent()
    }
    var resolved = existingAncestor.resolvingSymlinksInPath().standardizedFileURL
    for component in missingComponents.reversed() {
        resolved.appendPathComponent(component)
    }
    return resolved.standardizedFileURL.path
}

private final class AudioEnhancementManifestPublicationFailingFileManager: FileManager {
    private let rejectedPath: String

    init(rejectedURL: URL) {
        self.rejectedPath = canonicalAudioEnhancementTestPath(rejectedURL)
        super.init()
    }

    override func fileExists(atPath path: String) -> Bool {
        if canonicalAudioEnhancementTestPath(URL(fileURLWithPath: path)) == rejectedPath {
            return false
        }
        return super.fileExists(atPath: path)
    }

    override func moveItem(at sourceURL: URL, to destinationURL: URL) throws {
        if canonicalAudioEnhancementTestPath(destinationURL) == rejectedPath {
            throw CocoaError(.fileWriteUnknown)
        }
        try super.moveItem(at: sourceURL, to: destinationURL)
    }
}

private final class AudioEnhancementSourceMutatingFileManager: FileManager {
    private let manifestPath: String
    private let sourceURL: URL

    init(manifestURL: URL, sourceURL: URL) {
        self.manifestPath = canonicalAudioEnhancementTestPath(manifestURL)
        self.sourceURL = sourceURL
        super.init()
    }

    override func moveItem(at sourceURL: URL, to destinationURL: URL) throws {
        try super.moveItem(at: sourceURL, to: destinationURL)
        if canonicalAudioEnhancementTestPath(destinationURL) == manifestPath {
            try Data("source replaced during publication".utf8).write(to: self.sourceURL)
        }
    }
}

struct AudioEnhancementAssetStoreTests {
    private typealias Store = AudioEnhancementAssetStore

    @Test func queueProjectWithoutAudioManifestDoesNotReadSourceDigest() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        var digestReads = 0
        let unreadDigest: (URL) throws -> String = { _ in
            digestReads += 1
            return fixture.sourceIdentity.originalMediaSHA256
        }

        let missingRoot = Store.restoreMatchingSource(
            projectURL: fixture.projectURL,
            sourceMediaURL: fixture.sourceURL,
            sourceDigest: unreadDigest
        )
        #expect(missingRoot == .miss(reason: "manifest_missing"))
        #expect(digestReads == 0)

        try FileManager.default.createDirectory(
            at: Store.rootDirectoryURL(projectURL: fixture.projectURL),
            withIntermediateDirectories: true
        )
        let emptyRoot = Store.restoreMatchingSource(
            projectURL: fixture.projectURL,
            sourceMediaURL: fixture.sourceURL,
            sourceDigest: unreadDigest
        )
        #expect(emptyRoot == .miss(reason: "manifest_missing"))
        #expect(digestReads == 0)
    }

    @Test func persistedAudioManifestStillValidatesLiveSourceAfterDigestScreening() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        _ = try install(fixture.derivative, fixture: fixture)
        var digestReads = 0
        let sourceDigest: (URL) throws -> String = { _ in
            digestReads += 1
            return fixture.sourceIdentity.originalMediaSHA256
        }

        let restored = Store.restoreMatchingSource(
            projectURL: fixture.projectURL,
            sourceMediaURL: fixture.sourceURL,
            sourceDigest: sourceDigest
        )
        guard case .restored = restored else {
            Issue.record("Persisted audio derivative did not restore")
            return
        }
        #expect(digestReads == 1)

        try Data("modified source media".utf8).write(to: fixture.sourceURL)
        let changed = Store.restoreMatchingSource(
            projectURL: fixture.projectURL,
            sourceMediaURL: fixture.sourceURL,
            sourceDigest: sourceDigest
        )
        #expect(changed == .miss(reason: "source_hash_mismatch"))
        #expect(digestReads == 2)
    }

    @Test func readyDerivativePublishesOriginalSelectionAtomically() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let installed = try Store.install(
            derivative: fixture.derivative,
            source: fixture.sourceIdentity,
            run: fixture.run,
            projectURL: fixture.projectURL,
            initialSelection: .original
        )
        #expect(installed.manifest.selection == .original)
        guard case .restored(let restored) = restore(fixture) else {
            Issue.record("Expected prepared original selection")
            return
        }
        #expect(restored.manifest.selection == .original)
        #expect(!restored.consumeSelectedEnhancedURL { _ in })
    }

    @Test func validatedDerivativeRoundTripsWithoutChangingOriginalMedia() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }

        let installed = try install(fixture.derivative, fixture: fixture)
        #expect(installed.manifest.schema == Store.schema)
        #expect(installed.manifest.role == Store.role)
        #expect(installed.manifest.selection == .enhanced)
        #expect(installed.manifest.channelLayout == fixture.channelLayout)
        #expect(installed.manifest.algorithmicDelayFrames == 0)
        #expect(installed.manifest.derivativeMetadata.settings == fixture.settings)
        #expect(try Data(contentsOf: fixture.sourceURL) == fixture.sourceData)

        guard case .restored(let restored) = restore(fixture) else {
            Issue.record("Expected a validated project audio derivative")
            return
        }
        #expect(restored == installed)
        var selectedURL: URL?
        #expect(restored.consumeSelectedEnhancedURL { selectedURL = $0 })
        #expect(selectedURL == payloadURL(for: installed, fixture: fixture))
    }

    @Test func photoLibrarySourcePersistsAndCopiesWithItsDerivative() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        _ = try install(fixture.derivative, fixture: fixture)

        let persistedSource = try Store.persistPhotoLibrarySource(
            from: fixture.sourceURL,
            projectURL: fixture.projectURL
        )
        #expect(try Data(contentsOf: persistedSource) == fixture.sourceData)
        guard case .restored = Store.restoreMatchingSource(
            projectURL: fixture.projectURL,
            sourceMediaURL: persistedSource
        ) else {
            Issue.record("Persisted Photos audio source did not restore its derivative")
            return
        }

        let copiedProjectURL = fixture.rootURL.appendingPathComponent("Copy.fcpxml")
        #expect(Store.copyToProject(
            from: fixture.projectURL,
            to: copiedProjectURL,
            source: fixture.sourceIdentity,
            sourceMediaURL: persistedSource
        ))
        let copiedSource = Store.photoLibrarySourceURL(projectURL: copiedProjectURL)
        #expect(try Data(contentsOf: copiedSource) == fixture.sourceData)
        guard case .restored = Store.restoreMatchingSource(
            projectURL: copiedProjectURL,
            sourceMediaURL: copiedSource
        ) else {
            Issue.record("Save As copy did not preserve the Photos audio route")
            return
        }
    }

    @Test func bypassKeepsDerivativeAndCanBeReactivated() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let activeBeforeBypass = try install(fixture.derivative, fixture: fixture)

        #expect(Store.setSelection(
            .original,
            projectURL: fixture.projectURL,
            expectedSource: fixture.sourceIdentity,
            sourceMediaURL: fixture.sourceURL
        ))
        #expect(!activeBeforeBypass.consumeSelectedEnhancedURL { _ in })
        guard case .restored(let bypassed) = restore(fixture) else {
            Issue.record("Expected bypassed derivative to remain restorable")
            return
        }
        #expect(bypassed.manifest.selection == .original)
        #expect(bypassed.manifest.stateRevision == 2)
        #expect(!bypassed.consumeSelectedEnhancedURL { _ in })
        #expect(FileManager.default.fileExists(
            atPath: payloadURL(for: bypassed, fixture: fixture).path
        ))

        #expect(Store.setSelection(
            .enhanced,
            projectURL: fixture.projectURL,
            expectedSource: fixture.sourceIdentity,
            sourceMediaURL: fixture.sourceURL
        ))
        guard case .restored(let reactivated) = restore(fixture) else {
            Issue.record("Expected reactivated derivative")
            return
        }
        #expect(reactivated.manifest.selection == .enhanced)
        #expect(reactivated.manifest.stateRevision == 3)
        var selectedURL: URL?
        #expect(reactivated.consumeSelectedEnhancedURL { selectedURL = $0 })
        #expect(selectedURL == payloadURL(for: reactivated, fixture: fixture))
    }

    @Test func replacementPublishesOneNewGeneration() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let first = try install(fixture.derivative, fixture: fixture)
        let firstURL = payloadURL(for: first, fixture: fixture)
        let replacementSettings = AudioEnhancementSettings(suppressionLevel: 1)
        let replacement = try renderDerivative(
            fixture: fixture,
            settings: replacementSettings,
            filename: "replacement.m4a"
        )

        let second = try install(
            replacement.derivative,
            run: replacement.run,
            fixture: fixture
        )
        #expect(first.manifest.saveGeneration == 1)
        #expect(second.manifest.saveGeneration == 2)
        #expect(second.manifest.derivativeMetadata.settings == replacementSettings)
        #expect(!FileManager.default.fileExists(atPath: firstURL.path))
        let payloads = try FileManager.default.contentsOfDirectory(
            atPath: Store.sourceDirectoryURL(
                projectURL: fixture.projectURL,
                source: fixture.sourceIdentity
            ).path
        ).filter {
            $0.hasPrefix(Store.payloadFilenamePrefix)
                && $0.hasSuffix(Store.payloadFilenameSuffix)
        }
        #expect(payloads == [second.manifest.payloadFilename])
    }

    @Test func failedManifestPublicationLeavesPreviousGenerationActive() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let first = try install(fixture.derivative, fixture: fixture)
        let replacement = try renderDerivative(
            fixture: fixture,
            settings: AudioEnhancementSettings(suppressionLevel: 1),
            filename: "rejected.m4a"
        )
        let manifestURL = Store.manifestURL(
            projectURL: fixture.projectURL,
            source: fixture.sourceIdentity
        )
        let failingFileManager = AudioEnhancementManifestPublicationFailingFileManager(
            rejectedURL: manifestURL
        )

        #expect(throws: Store.StoreError.publicationFailed) {
            try install(
                replacement.derivative,
                run: replacement.run,
                fixture: fixture,
                fileManager: failingFileManager
            )
        }
        guard case .restored(let restored) = restore(fixture) else {
            Issue.record("Failed publication damaged the previous generation")
            return
        }
        #expect(restored.manifest.saveGeneration == first.manifest.saveGeneration)
        #expect(restored.manifest.payloadFilename == first.manifest.payloadFilename)
        #expect(restored.manifest.selection == .enhanced)
    }

    @Test func staleRunCannotReplaceTheActiveGeneration() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let first = try install(fixture.derivative, fixture: fixture)
        let coordinator = AudioEnhancementRunCoordinator()
        let staleRun = coordinator.begin()
        let staleDerivative = try AudioEnhancementALACDerivativeStore().render(
            source: fixture.sourceSnapshot,
            settings: AudioEnhancementSettings(suppressionLevel: 1),
            destinationURL: fixture.rootURL.appendingPathComponent("stale.m4a"),
            run: staleRun
        )
        _ = coordinator.begin()

        #expect(throws: AudioEnhancementError.staleGeneration) {
            try Store.install(
                derivative: staleDerivative,
                source: fixture.sourceIdentity,
                run: staleRun,
                projectURL: fixture.projectURL
            )
        }
        guard case .restored(let restored) = restore(fixture) else {
            Issue.record("A stale install damaged the active generation")
            return
        }
        #expect(restored.manifest.saveGeneration == first.manifest.saveGeneration)
        #expect(restored.manifest.payloadSHA256 == first.manifest.payloadSHA256)
    }

    @Test func cancelledRunCannotInstallADerivative() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        fixture.run.cancel()

        #expect(throws: AudioEnhancementError.cancelled) {
            try install(fixture.derivative, fixture: fixture)
        }
        #expect(restore(fixture) == .miss(reason: "manifest_missing"))
    }

    @Test func sourceMutationBeforeInstallPublishesNothing() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        try Data("source replaced after render".utf8).write(to: fixture.sourceURL)

        #expect(throws: Store.StoreError.sourceMediaChanged) {
            try install(fixture.derivative, fixture: fixture)
        }
        #expect(restore(fixture) == .miss(reason: "manifest_missing"))
    }

    @Test func restoreAndSelectionRejectSourceMutationAfterInstall() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let installed = try install(fixture.derivative, fixture: fixture)
        #expect(installed.consumeSelectedEnhancedURL { _ in })
        try Data("source replaced after install".utf8).write(to: fixture.sourceURL)

        #expect(!installed.consumeSelectedEnhancedURL { _ in })
        #expect(restore(fixture) == .miss(reason: "source_hash_mismatch"))
        #expect(!Store.setSelection(
            .original,
            projectURL: fixture.projectURL,
            expectedSource: fixture.sourceIdentity,
            sourceMediaURL: fixture.sourceURL
        ))
    }

    @Test func sourceMutationDuringManifestPublicationRollsBack() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let manifestURL = Store.manifestURL(
            projectURL: fixture.projectURL,
            source: fixture.sourceIdentity
        )
        let mutatingFileManager = AudioEnhancementSourceMutatingFileManager(
            manifestURL: manifestURL,
            sourceURL: fixture.sourceURL
        )

        #expect(throws: Store.StoreError.sourceMediaChanged) {
            try install(
                fixture.derivative,
                fixture: fixture,
                fileManager: mutatingFileManager
            )
        }
        #expect(!FileManager.default.fileExists(atPath: manifestURL.path))
        #expect(restore(fixture) == .miss(reason: "manifest_missing"))
        let payloads = try FileManager.default.contentsOfDirectory(
            atPath: Store.sourceDirectoryURL(
                projectURL: fixture.projectURL,
                source: fixture.sourceIdentity
            ).path
        ).filter { $0.hasPrefix(Store.payloadFilenamePrefix) }
        #expect(payloads.isEmpty)
    }

    @Test func corruptOrMissingManifestPreservesPayloadUntilRecovery() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let installed = try install(fixture.derivative, fixture: fixture)
        let installedURL = payloadURL(for: installed, fixture: fixture)
        let manifestURL = Store.manifestURL(
            projectURL: fixture.projectURL,
            source: fixture.sourceIdentity
        )
        try Data("{".utf8).write(to: manifestURL)

        #expect(restore(fixture) == .miss(reason: "manifest_corrupt"))
        #expect(FileManager.default.fileExists(atPath: installedURL.path))
        try FileManager.default.removeItem(at: manifestURL)
        #expect(restore(fixture) == .miss(reason: "manifest_missing"))
        #expect(FileManager.default.fileExists(atPath: installedURL.path))

        let recovered = try install(fixture.derivative, fixture: fixture)
        #expect(recovered.manifest.saveGeneration == 2)
        #expect(!FileManager.default.fileExists(atPath: installedURL.path))
        guard case .restored(let restored) = restore(fixture) else {
            Issue.record("Expected reinstall to recover the missing manifest")
            return
        }
        #expect(restored == recovered)
    }

    @Test func symbolicLinkProjectRootIsRejected() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let externalDirectory = fixture.rootURL.appendingPathComponent("external")
        try FileManager.default.createDirectory(
            at: externalDirectory,
            withIntermediateDirectories: true
        )
        let managedRoot = Store.rootDirectoryURL(projectURL: fixture.projectURL)
        try FileManager.default.createDirectory(
            at: managedRoot.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try FileManager.default.createSymbolicLink(
            at: managedRoot,
            withDestinationURL: externalDirectory
        )

        #expect(throws: Store.StoreError.unsafeProjectPath) {
            try install(fixture.derivative, fixture: fixture)
        }
        #expect(try FileManager.default.contentsOfDirectory(
            atPath: externalDirectory.path
        ).isEmpty)
    }

    @Test func symbolicLinkPayloadIsRejectedOnRestore() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let installed = try install(fixture.derivative, fixture: fixture)
        let installedURL = payloadURL(for: installed, fixture: fixture)
        try FileManager.default.removeItem(at: installedURL)
        try FileManager.default.createSymbolicLink(
            at: installedURL,
            withDestinationURL: fixture.derivative.url
        )

        #expect(restore(fixture) == .miss(reason: "payload_path_invalid"))
    }

    @Test func staleSourceAndTamperedPayloadFailClosed() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let installed = try install(fixture.derivative, fixture: fixture)
        let installedURL = payloadURL(for: installed, fixture: fixture)
        let staleSource = Store.SourceIdentity(
            mediaIdentity: fixture.sourceIdentity.mediaIdentity,
            audioTrackIdentity: fixture.sourceIdentity.audioTrackIdentity,
            projectRevision: fixture.sourceIdentity.projectRevision + 1,
            originalMediaSHA256: fixture.sourceIdentity.originalMediaSHA256
        )
        #expect(Store.restore(
            projectURL: fixture.projectURL,
            expectedSource: staleSource,
            sourceMediaURL: fixture.sourceURL
        ) == .miss(reason: "manifest_missing"))

        var payload = try Data(contentsOf: installedURL)
        payload.append(0xFF)
        try payload.write(to: installedURL)
        #expect(restore(fixture) == .miss(reason: "payload_hash_mismatch"))
    }

    @Test func invalidLayoutOrDelayPublishesNothing() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let invalidLayout = Store.ChannelLayout(
            channelCount: 2,
            layoutTag: fixture.channelLayout.layoutTag,
            channelBitmap: 0,
            orderedChannelLabels: [1]
        )
        let invalidLayoutDerivative = replacingMetadata(
            in: fixture.derivative,
            channelLayout: invalidLayout
        )
        let invalidDelayDerivative = replacingMetadata(
            in: fixture.derivative,
            algorithmicDelayFrames: -1
        )

        #expect(throws: Store.StoreError.invalidChannelLayout) {
            try Store.install(
                derivative: invalidLayoutDerivative,
                source: fixture.sourceIdentity,
                run: fixture.run,
                projectURL: fixture.projectURL
            )
        }
        #expect(throws: Store.StoreError.invalidAlgorithmicDelay) {
            try Store.install(
                derivative: invalidDelayDerivative,
                source: fixture.sourceIdentity,
                run: fixture.run,
                projectURL: fixture.projectURL
            )
        }
        #expect(restore(fixture) == .miss(reason: "manifest_missing"))
    }

    @Test func removeIsScopedToOneSourceIdentity() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        _ = try install(fixture.derivative, fixture: fixture)
        let otherSource = Store.SourceIdentity(
            mediaIdentity: "file|other-source.mov|same-content",
            audioTrackIdentity: fixture.sourceIdentity.audioTrackIdentity,
            projectRevision: fixture.sourceIdentity.projectRevision,
            originalMediaSHA256: fixture.sourceIdentity.originalMediaSHA256
        )
        let otherSnapshot = AudioEnhancementSourceSnapshot(
            mediaURL: fixture.sourceSnapshot.mediaURL,
            mediaIdentity: otherSource.mediaIdentity,
            audioTrackIdentity: fixture.sourceSnapshot.audioTrackIdentity,
            projectRevision: fixture.sourceSnapshot.projectRevision,
            originalMediaSHA256: fixture.sourceSnapshot.originalMediaSHA256,
            channelLayout: fixture.sourceSnapshot.channelLayout,
            pcm: fixture.sourceSnapshot.pcm
        )
        let otherRun = AudioEnhancementRunCoordinator().begin()
        let otherDerivative = try AudioEnhancementALACDerivativeStore().render(
            source: otherSnapshot,
            settings: fixture.settings,
            destinationURL: fixture.rootURL.appendingPathComponent("other-rendered.m4a"),
            run: otherRun
        )
        _ = try Store.install(
            derivative: otherDerivative,
            source: otherSource,
            run: otherRun,
            projectURL: fixture.projectURL
        )

        #expect(Store.remove(
            projectURL: fixture.projectURL,
            source: fixture.sourceIdentity
        ))
        #expect(restore(fixture) == .miss(reason: "manifest_missing"))
        guard case .restored = Store.restore(
            projectURL: fixture.projectURL,
            expectedSource: otherSource,
            sourceMediaURL: fixture.sourceURL
        ) else {
            Issue.record("Removing one source deleted another source's derivative")
            return
        }
    }

    @Test func copyToProjectCarriesOnlyValidatedDerivative() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let installed = try install(fixture.derivative, fixture: fixture)
        let destinationProjectURL = fixture.rootURL.appendingPathComponent("Saved.fcpxml")

        #expect(Store.copyToProject(
            from: fixture.projectURL,
            to: destinationProjectURL,
            source: fixture.sourceIdentity,
            sourceMediaURL: fixture.sourceURL
        ))
        guard case .restored(let copied) = Store.restore(
            projectURL: destinationProjectURL,
            expectedSource: fixture.sourceIdentity,
            sourceMediaURL: fixture.sourceURL
        ) else {
            Issue.record("The validated derivative was not restored in the saved project")
            return
        }
        #expect(copied.manifest.selection == installed.manifest.selection)
        #expect(copied.manifest.payloadSHA256 == installed.manifest.payloadSHA256)
        #expect(copied.manifest.payloadByteSize == installed.manifest.payloadByteSize)
        #expect(try Data(contentsOf: fixture.sourceURL) == fixture.sourceData)
    }

    private struct Fixture {
        let rootURL: URL
        let projectURL: URL
        let sourceURL: URL
        let sourceData: Data
        let sourceSnapshot: AudioEnhancementSourceSnapshot
        let sourceIdentity: Store.SourceIdentity
        let channelLayout: Store.ChannelLayout
        let settings: AudioEnhancementSettings
        let run: AudioEnhancementRunToken
        let derivative: AudioEnhancementDerivative
    }

    private func makeFixture() throws -> Fixture {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("audio-enhancement-project-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let projectURL = rootURL.appendingPathComponent("Project.fcpxml")
        let sourceURL = rootURL.appendingPathComponent("source.mov")
        let sourceData = Data("immutable source media".utf8)
        try sourceData.write(to: sourceURL)
        let sourceSHA256 = SHA256.hash(data: sourceData)
            .map { String(format: "%02x", $0) }
            .joined()
        let samples: [Int16] = (0..<1_280).map { index in
            Int16((index % 320) - 160)
        }
        let channelLayout = Store.ChannelLayout(
            channelCount: 2,
            layoutTag: 0x0065_0002,
            channelBitmap: 0,
            orderedChannelLabels: [1, 2]
        )
        let sourceSnapshot = AudioEnhancementSourceSnapshot(
            mediaURL: sourceURL,
            mediaIdentity: "file|source.mov|fixture",
            audioTrackIdentity: "track-stereo-main",
            projectRevision: 41,
            originalMediaSHA256: sourceSHA256,
            channelLayout: channelLayout,
            pcm: AudioEnhancementPCM(
                sampleRate: 16_000,
                channelCount: 2,
                interleavedSamples: samples
            )
        )
        let settings = AudioEnhancementSettings(suppressionLevel: 2)
        let run = AudioEnhancementRunCoordinator().begin()
        let derivative = try AudioEnhancementALACDerivativeStore().render(
            source: sourceSnapshot,
            settings: settings,
            destinationURL: rootURL.appendingPathComponent("rendered.m4a"),
            run: run
        )
        return Fixture(
            rootURL: rootURL,
            projectURL: projectURL,
            sourceURL: sourceURL,
            sourceData: sourceData,
            sourceSnapshot: sourceSnapshot,
            sourceIdentity: Store.SourceIdentity(
                mediaIdentity: sourceSnapshot.mediaIdentity,
                audioTrackIdentity: sourceSnapshot.audioTrackIdentity,
                projectRevision: sourceSnapshot.projectRevision,
                originalMediaSHA256: derivative.metadata.originalMediaSHA256
            ),
            channelLayout: channelLayout,
            settings: settings,
            run: run,
            derivative: derivative
        )
    }

    private struct RenderedDerivative {
        let derivative: AudioEnhancementDerivative
        let run: AudioEnhancementRunToken
    }

    private func renderDerivative(
        fixture: Fixture,
        settings: AudioEnhancementSettings,
        filename: String
    ) throws -> RenderedDerivative {
        let run = AudioEnhancementRunCoordinator().begin()
        let derivative = try AudioEnhancementALACDerivativeStore().render(
            source: fixture.sourceSnapshot,
            settings: settings,
            destinationURL: fixture.rootURL.appendingPathComponent(filename),
            run: run
        )
        return RenderedDerivative(derivative: derivative, run: run)
    }

    private func replacingMetadata(
        in derivative: AudioEnhancementDerivative,
        channelLayout: Store.ChannelLayout? = nil,
        algorithmicDelayFrames: Int? = nil
    ) -> AudioEnhancementDerivative {
        let old = derivative.metadata
        return AudioEnhancementDerivative(
            url: derivative.url,
            sourceMediaURL: derivative.sourceMediaURL,
            metadata: AudioEnhancementDerivativeMetadata(
                schema: old.schema,
                runGeneration: old.runGeneration,
                mediaIdentity: old.mediaIdentity,
                audioTrackIdentity: old.audioTrackIdentity,
                projectRevision: old.projectRevision,
                engineID: old.engineID,
                engineVersion: old.engineVersion,
                settings: old.settings,
                outputCodec: old.outputCodec,
                outputContainer: old.outputContainer,
                sampleRate: old.sampleRate,
                channelCount: old.channelCount,
                channelLayout: channelLayout ?? old.channelLayout,
                algorithmicDelayFrames: algorithmicDelayFrames
                    ?? old.algorithmicDelayFrames,
                input: old.input,
                output: old.output,
                changedSampleCount: old.changedSampleCount,
                processedFrameCount: old.processedFrameCount,
                processingElapsedMilliseconds: old.processingElapsedMilliseconds,
                originalMediaSHA256: old.originalMediaSHA256,
                derivativeSHA256: old.derivativeSHA256
            )
        )
    }

    private func install(
        _ derivative: AudioEnhancementDerivative,
        run: AudioEnhancementRunToken? = nil,
        fixture: Fixture,
        fileManager: FileManager = .default
    ) throws -> Store.RestoredAsset {
        try Store.install(
            derivative: derivative,
            source: fixture.sourceIdentity,
            run: run ?? fixture.run,
            projectURL: fixture.projectURL,
            fileManager: fileManager
        )
    }

    private func restore(_ fixture: Fixture) -> Store.RestoreOutcome {
        Store.restore(
            projectURL: fixture.projectURL,
            expectedSource: fixture.sourceIdentity,
            sourceMediaURL: fixture.sourceURL
        )
    }

    private func payloadURL(
        for asset: Store.RestoredAsset,
        fixture: Fixture
    ) -> URL {
        Store.payloadURL(
            projectURL: fixture.projectURL,
            source: fixture.sourceIdentity,
            filename: asset.manifest.payloadFilename
        )
    }
}
