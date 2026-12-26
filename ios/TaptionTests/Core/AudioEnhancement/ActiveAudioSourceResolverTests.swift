import CryptoKit
import Foundation
import Testing
@testable import Taption

struct ActiveAudioSourceResolverTests {
    private typealias Store = AudioEnhancementAssetStore

    @Test func missingDerivativeResolvesCanonicalOriginal() throws {
        let fixture = try makeFixture(install: false)
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }

        var consumedURL: URL?
        let result = fixture.resolver.consumeResolvedURL(
            source: fixture.source,
            originalURL: fixture.originalURL
        ) { url in
            consumedURL = url
            return "original"
        }

        #expect(result.resolution == .original)
        #expect(result.result == "original")
        #expect(consumedURL == fixture.originalURL)
    }

    @Test func activeDerivativeBypassReactivationAndRemovalStaySourceScoped() throws {
        let fixture = try makeFixture(install: true)
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }

        let active = fixture.resolver.consumeResolvedURL(
            source: fixture.source,
            originalURL: fixture.originalURL
        ) { $0 }
        #expect(active.resolution == .enhanced)
        #expect(active.result != fixture.originalURL)

        #expect(fixture.resolver.bypass(
            source: fixture.source,
            originalURL: fixture.originalURL
        ))
        let bypassed = fixture.resolver.consumeResolvedURL(
            source: fixture.source,
            originalURL: fixture.originalURL
        ) { $0 }
        #expect(bypassed.resolution == .original)
        #expect(bypassed.result == fixture.originalURL)

        #expect(fixture.resolver.reactivate(
            source: fixture.source,
            originalURL: fixture.originalURL
        ))
        #expect(fixture.resolver.consumeResolvedURL(
            source: fixture.source,
            originalURL: fixture.originalURL
        ) { $0 }.resolution == .enhanced)

        #expect(fixture.resolver.remove(source: fixture.source))
        let removed = fixture.resolver.consumeResolvedURL(
            source: fixture.source,
            originalURL: fixture.originalURL
        ) { $0 }
        #expect(removed.resolution == .original)
        #expect(removed.result == fixture.originalURL)
    }

    @Test func matchingSourceDeliversOnlySelectedDerivativeMetadata() throws {
        let fixture = try makeFixture(install: true)
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }

        let active = fixture.resolver.consumeResolvedURL(originalURL: fixture.originalURL) { url, metadata in
            url != fixture.originalURL && metadata != nil
        }
        #expect(active.resolution == .enhanced)
        #expect(active.result == true)
        #expect(fixture.resolver.bypass(source: fixture.source, originalURL: fixture.originalURL))
        let bypassed = fixture.resolver.consumeResolvedURL(originalURL: fixture.originalURL) { url, metadata in
            url == fixture.originalURL && metadata == nil
        }
        #expect(bypassed.resolution == .original)
        #expect(bypassed.result == true)
    }

    @Test func tamperedPayloadFailsClosedWithoutConsumption() throws {
        let fixture = try makeFixture(install: true)
        defer { try? FileManager.default.removeItem(at: fixture.rootURL) }

        var consumed = false
        let restored = Store.restore(
            projectURL: fixture.projectURL,
            expectedSource: fixture.source,
            sourceMediaURL: fixture.originalURL
        )
        guard case .restored(let asset) = restored else {
            Issue.record("Expected installed derivative")
            return
        }
        let payloadURL = Store.payloadURL(
            projectURL: fixture.projectURL,
            source: fixture.source,
            filename: asset.manifest.payloadFilename
        )
        try Data("tampered".utf8).write(to: payloadURL)

        let tampered = fixture.resolver.consumeResolvedURL(
            source: fixture.source,
            originalURL: fixture.originalURL
        ) { _ in consumed = true }
        #expect(tampered.resolution == .unavailable(reason: "payload_hash_mismatch"))
        #expect(!consumed)
    }

    private struct Fixture {
        let rootURL: URL
        let projectURL: URL
        let originalURL: URL
        let source: Store.SourceIdentity
        let resolver: ActiveAudioSourceResolver
    }

    private func makeFixture(install: Bool) throws -> Fixture {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("active-audio-source-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let projectURL = rootURL.appendingPathComponent("Project.fcpxml")
        let originalURL = rootURL.appendingPathComponent("source.mov")
        let sourceData = Data("canonical original audio owner".utf8)
        try sourceData.write(to: originalURL)
        let sourceHash = SHA256.hash(data: sourceData)
            .map { String(format: "%02x", $0) }
            .joined()
        let source = Store.SourceIdentity(
            mediaIdentity: "file|source.mov|resolver",
            audioTrackIdentity: "track-main",
            projectRevision: 7,
            originalMediaSHA256: sourceHash
        )

        if install {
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
                destinationURL: rootURL.appendingPathComponent("rendered.m4a"),
                run: run
            )
            _ = try Store.install(
                derivative: derivative,
                source: source,
                run: run,
                projectURL: projectURL
            )
        }

        return Fixture(
            rootURL: rootURL,
            projectURL: projectURL,
            originalURL: originalURL,
            source: source,
            resolver: ActiveAudioSourceResolver(projectURL: projectURL)
        )
    }
}
