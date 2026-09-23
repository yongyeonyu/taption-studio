import AVFoundation
import CryptoKit
import Foundation
import Testing
@testable import Taption

@MainActor
struct AudioEnhancementPlaybackRouteTests {
    @Test func missingProjectDerivativeKeepsOriginalAndFeatureOff() throws {
        let rootURL = try makeRootURL()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let projectURL = rootURL.appendingPathComponent("Project.fcpxml")
        let originalURL = rootURL.appendingPathComponent("source.mov")
        try Data("original".utf8).write(to: originalURL)
        let model = ContentViewModel(previewMode: false)
        model.loadedAISSProjectURL = projectURL
        let directAsset = AVURLAsset(url: originalURL)

        let result = model.resolveAudioEnhancementPlaybackAsset(
            originalURL: originalURL,
            originalAsset: directAsset,
            directPlaybackAsset: directAsset
        )

        #expect(result.resolution == .original)
        #expect(result.asset === directAsset)
        #expect(!model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
    }

    @Test func validatedEnhancedManifestRoutesThroughCoordinatorAndComposition() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let model = ContentViewModel(previewMode: false)
        model.loadedAISSProjectURL = fixture.projectURL
        let directAsset = AVURLAsset(url: fixture.originalURL)

        let result = model.resolveAudioEnhancementPlaybackAsset(
            originalURL: fixture.originalURL,
            originalAsset: directAsset,
            directPlaybackAsset: directAsset,
            compositionBuilder: { _, _ in directAsset }
        )

        #expect(result.resolution == .enhanced)
        #expect(result.asset === directAsset)
        #expect(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
        #expect(
            model.audioEnhancementSessionOwner.featureCoordinator.state.requestedEngine
                == .webRTCAudioProcessing
        )
        #expect(
            model.audioEnhancementSessionOwner.featureCoordinator.state.activeDerivativeID
                == "derivative.g1.m4a"
        )
        guard case .applied(_, let derivativeID) =
                model.audioEnhancementSessionOwner.featureCoordinator.state.phase else {
            Issue.record("Expected the persisted enhanced selection to be applied")
            return
        }
        #expect(derivativeID == "derivative.g1.m4a")
    }

    @Test func enhancedPlaybackKeepsOriginalExportSource() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = fixture.originalURL
        model.restoreAudioEnhancementOnProjectOpen(
            projectURL: fixture.projectURL,
            sourceMediaURL: fixture.originalURL
        )
        #expect(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
        guard case .fileURL(let url) = model.burnedSubtitleVideoExportSource else {
            Issue.record("Filtered playback must retain the original file for export")
            return
        }
        #expect(url == fixture.originalURL)

        model.selectedVideoURL = nil
        model.selectedPhotoLibraryVideoIdentifier = "NSF922V001-photos"
        model.audioEnhancementSessionOwner.originalAsset = AVURLAsset(url: fixture.originalURL)
        model.audioEnhancementSessionOwner.sourceMediaURL = fixture.originalURL
        guard case .photoLibrary(let identifier, _) = model.burnedSubtitleVideoExportSource else {
            Issue.record("Filtered playback must retain the original Photos source for export")
            return
        }
        #expect(identifier == "NSF922V001-photos")
    }

    @Test func originalManifestSelectionRestoresFeatureOff() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let model = ContentViewModel(previewMode: false)
        model.loadedAISSProjectURL = fixture.projectURL
        #expect(fixture.resolver.bypass(
            source: fixture.source,
            originalURL: fixture.originalURL
        ))
        let directAsset = AVURLAsset(url: fixture.originalURL)

        let result = model.resolveAudioEnhancementPlaybackAsset(
            originalURL: fixture.originalURL,
            originalAsset: directAsset,
            directPlaybackAsset: directAsset,
            compositionBuilder: { _, _ in
                Issue.record("Original selection must not build an enhanced asset")
                return nil
            }
        )

        #expect(result.resolution == .original)
        #expect(!model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
        #expect(model.audioEnhancementSessionOwner.featureCoordinator.state.phase == .idle)
    }

    @Test func persistedEngineRestoresClearVoiceSelection() throws {
        let fixture = try makeFixture(engine: .taptionClearVoice)
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let model = ContentViewModel(previewMode: false)
        model.loadedAISSProjectURL = fixture.projectURL
        let directAsset = AVURLAsset(url: fixture.originalURL)

        let result = model.resolveAudioEnhancementPlaybackAsset(
            originalURL: fixture.originalURL,
            originalAsset: directAsset,
            directPlaybackAsset: directAsset,
            compositionBuilder: { _, _ in directAsset }
        )

        #expect(result.resolution == .enhanced)
        #expect(
            model.audioEnhancementSessionOwner.featureCoordinator.state.requestedEngine
                == .taptionClearVoice
        )
    }

    @Test func projectOpenHydratesPersistedEnhancedSelectionBeforeDirectRoute() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = fixture.originalURL

        model.restoreAudioEnhancementOnProjectOpen(
            projectURL: fixture.projectURL,
            sourceMediaURL: fixture.originalURL
        )

        #expect(model.audioEnhancementSessionOwner.sourceIdentity == fixture.source)
        #expect(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
        #expect(
            model.audioEnhancementSessionOwner.featureCoordinator.state.activeDerivativeID
                == "derivative.g1.m4a"
        )
        guard case .applied(_, let derivativeID) =
                model.audioEnhancementSessionOwner.featureCoordinator.state.phase else {
            Issue.record("Expected persisted selection to be ready for direct routing")
            return
        }
        #expect(derivativeID == "derivative.g1.m4a")
    }

    @Test func unavailableEnhancedCompositionClearsStaleFeatureState() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }
        let model = ContentViewModel(previewMode: false)
        model.loadedAISSProjectURL = fixture.projectURL
        let directAsset = AVURLAsset(url: fixture.originalURL)
        let applied = model.resolveAudioEnhancementPlaybackAsset(
            originalURL: fixture.originalURL,
            originalAsset: directAsset,
            directPlaybackAsset: directAsset,
            compositionBuilder: { _, _ in directAsset }
        )
        #expect(applied.resolution == .enhanced)

        let result = model.resolveAudioEnhancementPlaybackAsset(
            originalURL: fixture.originalURL,
            originalAsset: directAsset,
            directPlaybackAsset: directAsset,
            compositionBuilder: { _, _ in nil }
        )

        #expect(result.resolution == .unavailable(reason: "composition_unavailable"))
        #expect(!model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
        #expect(model.audioEnhancementSessionOwner.featureCoordinator.state.activeDerivativeID == nil)
        #expect(model.audioEnhancementSessionOwner.featureCoordinator.state.phase == .idle)
    }

    private struct Fixture {
        let rootURL: URL
        let projectURL: URL
        let originalURL: URL
        let source: AudioEnhancementAssetStore.SourceIdentity
        let resolver: ActiveAudioSourceResolver
    }

    private func makeFixture(
        engine: AudioEnhancementEngineID = .webRTCAudioProcessing
    ) throws -> Fixture {
        let rootURL = try makeRootURL()
        let projectURL = rootURL.appendingPathComponent("Project.fcpxml")
        let originalURL = rootURL.appendingPathComponent("source.mov")
        let sourceData = Data("canonical original audio owner".utf8)
        try sourceData.write(to: originalURL)
        let sourceHash = SHA256.hash(data: sourceData)
            .map { String(format: "%02x", $0) }
            .joined()
        let source = AudioEnhancementAssetStore.SourceIdentity(
            mediaIdentity: "file|source.mov|route",
            audioTrackIdentity: "track-main",
            projectRevision: 7,
            originalMediaSHA256: sourceHash
        )
        let samples = (0..<640).map { Int16(($0 % 160) - 80) }
        let snapshot = AudioEnhancementSourceSnapshot(
            mediaURL: originalURL,
            mediaIdentity: source.mediaIdentity,
            audioTrackIdentity: source.audioTrackIdentity,
            projectRevision: source.projectRevision,
            originalMediaSHA256: sourceHash,
            channelLayout: .init(
                channelCount: 1,
                layoutTag: 0x0064_0001,
                channelBitmap: 0,
                orderedChannelLabels: [1]
            ),
            pcm: .init(
                sampleRate: 16_000,
                channelCount: 1,
                interleavedSamples: samples
            )
        )
        let run = AudioEnhancementRunCoordinator().begin()
        let derivative = try AudioEnhancementALACDerivativeStore().render(
            source: snapshot,
            settings: AudioEnhancementSettings(engine: engine),
            destinationURL: rootURL.appendingPathComponent("rendered.m4a"),
            run: run
        )
        _ = try AudioEnhancementAssetStore.install(
            derivative: derivative,
            source: source,
            run: run,
            projectURL: projectURL
        )
        return Fixture(
            rootURL: rootURL,
            projectURL: projectURL,
            originalURL: originalURL,
            source: source,
            resolver: ActiveAudioSourceResolver(projectURL: projectURL)
        )
    }

    private func makeRootURL() throws -> URL {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("audio-enhancement-route-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: rootURL,
            withIntermediateDirectories: true
        )
        return rootURL
    }
}
