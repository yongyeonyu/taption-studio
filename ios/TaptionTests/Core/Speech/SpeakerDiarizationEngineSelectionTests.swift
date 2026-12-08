import Foundation
import TaptionEditorTestSupport
import Testing
@testable import Taption

/// The 화자 인식 engine picker's contract.
///
/// Owner 2026-08-05 asked for a second selectable diarization engine. The
/// license/provenance gate and the "a label is not a runtime" rule from
/// `$taption-speech-ai` are what these tests pin: an engine may only become
/// runnable after its artifacts are digest-pinned AND its runtime is actually
/// linked. Until then the picker must not offer it and a run must not silently
/// claim it executed.
struct SpeakerDiarizationEngineSelectionTests {
    @Test func catalogCarriesBothEnginesWithExplicitProvenance() {
        #expect(SpeakerDiarizationEngineID.allCases.count == 2)
        #expect(SpeakerDiarizationEngineID.fallback == .acousticWindowClusterV2)

        let builtIn = SpeakerDiarizationEngineCatalog.descriptor(for: .acousticWindowClusterV2)
        #expect(builtIn?.requiresModelDownload == false)
        #expect(builtIn?.isRuntimeBound == true)
        #expect(builtIn?.requiresAttributionNotice == false)
        #expect(builtIn?.hasPinnedArtifactManifest == true)

        let neural = SpeakerDiarizationEngineCatalog.descriptor(for: .fluidAudioPyannoteCommunity1)
        #expect(neural?.requiresModelDownload == true)
        // Verified 2026-08-05 from the primary sources.
        #expect(neural?.codeLicense == "Apache-2.0")
        #expect(neural?.modelLicense == "CC-BY-4.0")
        #expect(neural?.requiresAttributionNotice == true)
        #expect(
            neural?.artifactSourceURL
                == "https://huggingface.co/FluidInference/speaker-diarization-coreml"
        )
    }

    /// No GPL/AGPL/LGPL and no research-only term may reach the catalog: this is
    /// a paid closed-source App Store product.
    @Test func noCatalogedEngineCarriesACopyleftOrResearchOnlyTerm() {
        let blocked = ["gpl", "agpl", "lgpl", "research", "non-commercial", "noncommercial", "nc"]
        for descriptor in SpeakerDiarizationEngineCatalog.descriptors {
            for term in [descriptor.codeLicense, descriptor.modelLicense] {
                let lowered = term.lowercased()
                for marker in blocked {
                    #expect(
                        !lowered.split(whereSeparator: { !$0.isLetter }).contains(Substring(marker)),
                        "\(descriptor.id.rawValue) license '\(term)' hits blocked term '\(marker)'"
                    )
                }
            }
        }
    }

    /// Owner accepted CC-BY-4.0 on 2026-08-05, so the artifact set is pinned by
    /// revision + per-file size + per-file sha256 and the engine is offerable.
    @Test func artifactSetIsRevisionAndDigestPinned() {
        let neural = try? #require(
            SpeakerDiarizationEngineCatalog.descriptor(for: .fluidAudioPyannoteCommunity1)
        )
        #expect(neural?.hasPinnedArtifactManifest == true)
        #expect(neural?.packageVersion == "0.18.6")
        #expect(neural?.packageRevision == "c95fd7a2b744a70d6c58631093d5b6f8eabc81cd")
        #expect(SpeakerDiarizationEngineCatalog.selectableDescriptors.count == 2)

        let manifest = SpeakerDiarizationEngineArtifacts.fluidAudioPyannoteCommunity1
        #expect(manifest.repository == "FluidInference/speaker-diarization-coreml")
        #expect(manifest.revision == "1ed7a662fdc7109e36d822db793ee6eebdaf8594")
        // FluidAudio ModelHub resolves <directory>/<repo folder>/…; a wrong
        // folder name here makes the SDK fetch unpinned weights itself.
        #expect(manifest.modelSubdirectory == "speaker-diarization-coreml")
        #expect(manifest.entries.count == 21)
        #expect(manifest.totalByteCount == 21_599_417)
        #expect(manifest.totalByteCount == neural?.expectedByteCount)
        #expect(manifest.entriesAreWellFormed)
        #expect(manifest.manifestDigestIsIntact)
        #expect(
            manifest.manifestDigest
                == "587cc8183ba909f57b2c86f4349ef3f990210c255aa5e6f9ab37ae0eb83362fd"
        )
    }

    /// The runtime catalog, SwiftPM resolution and Xcode declaration must move
    /// together. Otherwise the UI can report one audited SDK while the app
    /// links another revision.
    @Test func fluidAudioDependencyPinMatchesCatalogAndXcodeProject() throws {
        let neural = try #require(
            SpeakerDiarizationEngineCatalog.descriptor(for: .fluidAudioPyannoteCommunity1)
        )
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let resolvedURL = iosRoot
            .appendingPathComponent("taption.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved")
        let resolved = try JSONDecoder().decode(
            SpeakerDiarizationResolvedPackages.self,
            from: Data(contentsOf: resolvedURL)
        )
        let fluidAudio = try #require(
            resolved.pins.first(where: { $0.identity == "fluidaudio" })
        )
        #expect(fluidAudio.state.version == neural.packageVersion)
        #expect(fluidAudio.state.revision == neural.packageRevision)

        let project = try String(
            contentsOf: iosRoot.appendingPathComponent("taption.xcodeproj/project.pbxproj"),
            encoding: .utf8
        )
        let expectedDeclaration = """
			repositoryURL = "https://github.com/FluidInference/FluidAudio.git";
			requirement = {
				kind = exactVersion;
				version = \(neural.packageVersion);
			};
"""
        #expect(project.contains(expectedDeclaration))
    }

    /// The revision, not `main`, has to be in every download URL, or the pin is
    /// decorative.
    @Test func downloadURLsArePinnedToTheRevision() throws {
        let manifest = SpeakerDiarizationEngineArtifacts.fluidAudioPyannoteCommunity1
        for entry in manifest.entries {
            let url = try #require(manifest.downloadURL(for: entry))
            #expect(url.absoluteString.contains("/resolve/\(manifest.revision)/"))
            #expect(!url.absoluteString.contains("/resolve/main/"))
            #expect(url.scheme == "https")
            #expect(url.host == "huggingface.co")
        }
    }

    /// Editing one pin in source must invalidate the manifest digest.
    @Test func tamperingWithASinglePinIsDetected() {
        let manifest = SpeakerDiarizationEngineArtifacts.fluidAudioPyannoteCommunity1
        var tampered = manifest.entries
        tampered[0] = SpeakerDiarizationEngineArtifactEntry(
            tampered[0].relativePath,
            tampered[0].byteCount + 1,
            tampered[0].sha256
        )
        let forged = SpeakerDiarizationEngineArtifactManifest(
            repository: manifest.repository,
            revision: manifest.revision,
            modelSubdirectory: manifest.modelSubdirectory,
            entries: tampered,
            manifestDigest: manifest.manifestDigest
        )
        #expect(!forged.manifestDigestIsIntact)
        #expect(
            SpeakerDiarizationEngineArtifactVerifier.verify(
                manifest: forged,
                installedAt: URL(fileURLWithPath: "/nonexistent")
            ) == .manifestTampered
        )
    }

    /// Path traversal in a pin would let a download escape the app container.
    @Test func manifestRejectsEscapingOrEmptyPaths() {
        for badPath in ["../evil.bin", "/etc/passwd", ""] {
            let bad = SpeakerDiarizationEngineArtifactManifest(
                repository: "r",
                revision: "abc",
                modelSubdirectory: "repo",
                entries: [SpeakerDiarizationEngineArtifactEntry(badPath, 1, String(repeating: "a", count: 64))],
                manifestDigest: ""
            )
            #expect(!bad.entriesAreWellFormed, "accepted bad path '\(badPath)'")
        }
    }

    /// A verified set is only verified when every pinned file is present, the
    /// right size and the right digest.
    @Test func verifierRejectsMissingWrongSizedAndWrongDigestFiles() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("diar-verify-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        let payload = Data("taption".utf8)
        let probeURL = root.appendingPathComponent("probe.bin")
        try payload.write(to: probeURL)
        let digest = try #require(
            SpeakerDiarizationEngineArtifactVerifier.sha256(of: probeURL)
        )
        let manifestEntries = [
            SpeakerDiarizationEngineArtifactEntry("model/a.bin", payload.count, digest)
        ]
        let manifest = SpeakerDiarizationEngineArtifactManifest(
            repository: "r",
            revision: "abc",
            modelSubdirectory: "repo",
            entries: manifestEntries,
            manifestDigest: SpeakerDiarizationEngineArtifactManifest.digest(of: manifestEntries)
        )
        #expect(manifest.manifestDigestIsIntact)

        let install = root.appendingPathComponent("install", isDirectory: true)
        try FileManager.default.createDirectory(
            at: install.appendingPathComponent("model", isDirectory: true),
            withIntermediateDirectories: true
        )
        #expect(
            SpeakerDiarizationEngineArtifactVerifier.verify(manifest: manifest, installedAt: install)
                == .missingFile("model/a.bin")
        )

        let target = install.appendingPathComponent("model/a.bin")
        try Data("taptionX".utf8).write(to: target)
        #expect(
            SpeakerDiarizationEngineArtifactVerifier.verify(manifest: manifest, installedAt: install)
                == .sizeMismatch(path: "model/a.bin", expected: payload.count, actual: 8)
        )

        try Data("noitpat".utf8).write(to: target)
        #expect(
            SpeakerDiarizationEngineArtifactVerifier.verify(manifest: manifest, installedAt: install)
                == .digestMismatch("model/a.bin")
        )

        try payload.write(to: target)
        #expect(
            SpeakerDiarizationEngineArtifactVerifier.verify(manifest: manifest, installedAt: install)
                == .verified
        )
    }

    /// The shipping descriptor is runtime-bound now, so its readiness is
    /// decided by the install state — and an engine whose model is absent must
    /// still never start.
    @Test func shippingNeuralEngineIsRuntimeBoundAndGatedByInstallState() throws {
        let neural = try #require(
            SpeakerDiarizationEngineCatalog.descriptor(for: .fluidAudioPyannoteCommunity1)
        )
        #expect(neural.isRuntimeBound)
        #expect(
            SpeakerDiarizationEngineStartPolicy.readiness(
                for: .fluidAudioPyannoteCommunity1,
                installState: .installed
            ) == .ready
        )
        #expect(
            SpeakerDiarizationEngineStartPolicy.readiness(
                for: .fluidAudioPyannoteCommunity1,
                installState: .missing
            ) == .needsDownload
        )
        for incomplete in [
            WhisperRecognitionModelInstallState.downloading,
            .deleting,
            .failed
        ] {
            #expect(
                !SpeakerDiarizationEngineStartPolicy.readiness(
                    for: .fluidAudioPyannoteCommunity1,
                    installState: incomplete
                ).canStart,
                "\(incomplete) must not be startable"
            )
        }
        #expect(
            SpeakerDiarizationEngineStartPolicy.readiness(
                for: .acousticWindowClusterV2,
                installState: .installed
            ) == .ready
        )
        // A picked engine whose model is gone falls back rather than failing.
        #expect(
            SpeakerDiarizationEngineStartPolicy.effectiveEngine(
                requested: .fluidAudioPyannoteCommunity1,
                installState: .missing
            ) == .acousticWindowClusterV2
        )
    }

    /// The download-state half of the rule, pinned now against a synthetic
    /// runtime-bound descriptor that reuses the real pinned manifest. Without
    /// this, `runtime_not_bound` would mask the gating until Phase 2 and it
    /// would ship unverified.
    @Test func downloadStateGatesARuntimeBoundEngine() {
        let real = SpeakerDiarizationEngineCatalog.descriptor(
            for: .fluidAudioPyannoteCommunity1
        )
        let bound = SpeakerDiarizationEngineDescriptor(
            id: .fluidAudioPyannoteCommunity1,
            displayName: real?.displayName ?? "",
            requiresModelDownload: true,
            expectedByteCount: 21_599_417,
            checksumAlgorithm: SpeakerDiarizationEngineArtifactManifest.algorithm,
            checksum: "587cc8183ba909f57b2c86f4349ef3f990210c255aa5e6f9ab37ae0eb83362fd",
            artifactSourceURL: real?.artifactSourceURL ?? "",
            upstreamModelURL: real?.upstreamModelURL ?? "",
            codeLicense: "Apache-2.0",
            modelLicense: "CC-BY-4.0",
            requiresAttributionNotice: true,
            packageVersion: "0.18.6",
            packageRevision: "c95fd7a2b744a70d6c58631093d5b6f8eabc81cd",
            isRuntimeBound: true
        )
        #expect(bound.hasPinnedArtifactManifest)
        #expect(
            SpeakerDiarizationEngineStartPolicy.readiness(for: bound, installState: .installed)
                == .ready
        )
        #expect(
            SpeakerDiarizationEngineStartPolicy.readiness(for: bound, installState: .missing)
                == .needsDownload
        )
        for incomplete in [
            WhisperRecognitionModelInstallState.downloading,
            .deleting,
            .failed
        ] {
            #expect(
                SpeakerDiarizationEngineStartPolicy.readiness(
                    for: bound,
                    installState: incomplete
                ) == .unavailable(
                    reason: SpeakerDiarizationEngineReadinessReason.downloadIncomplete
                ),
                "\(incomplete) must not be startable"
            )
        }
        // Same descriptor with an unpinned manifest is rejected before the
        // install state is even considered.
        let unpinned = SpeakerDiarizationEngineDescriptor(
            id: .fluidAudioPyannoteCommunity1,
            displayName: "",
            requiresModelDownload: true,
            expectedByteCount: 0,
            checksumAlgorithm: SpeakerDiarizationEngineArtifactManifest.algorithm,
            checksum: nil,
            artifactSourceURL: "",
            upstreamModelURL: "",
            codeLicense: "Apache-2.0",
            modelLicense: "CC-BY-4.0",
            requiresAttributionNotice: true,
            packageVersion: "",
            packageRevision: "",
            isRuntimeBound: true
        )
        #expect(
            SpeakerDiarizationEngineStartPolicy.readiness(for: unpinned, installState: .installed)
                == .unavailable(
                    reason: SpeakerDiarizationEngineReadinessReason.artifactsNotPinned
                )
        )
    }

    /// A picked-but-unusable engine must not fail the run: the owner asked for
    /// speakers, not for a model error.
    @Test func unusableSelectionFallsBackToTheBundledEngine() {
        #expect(
            SpeakerDiarizationEngineStartPolicy.effectiveEngine(
                requested: .fluidAudioPyannoteCommunity1,
                installState: .missing
            ) == .acousticWindowClusterV2
        )
        #expect(
            SpeakerDiarizationEngineStartPolicy.effectiveEngine(
                requested: .acousticWindowClusterV2,
                installState: .installed
            ) == .acousticWindowClusterV2
        )
    }

    @Test func selectionPersistsAndUnknownValuesFallBack() throws {
        let suiteName = "taption.tests.speakerEngine.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(
            SpeakerDiarizationEngineSelectionStore.loadSelectedEngine(defaults: defaults)
                == .acousticWindowClusterV2
        )
        SpeakerDiarizationEngineSelectionStore.saveSelectedEngine(
            .fluidAudioPyannoteCommunity1,
            defaults: defaults
        )
        #expect(
            SpeakerDiarizationEngineSelectionStore.loadSelectedEngine(defaults: defaults)
                == .fluidAudioPyannoteCommunity1
        )

        defaults.set("engine_that_no_longer_exists", forKey: "taption.speakerDiarization.selectedEngine")
        #expect(
            SpeakerDiarizationEngineSelectionStore.loadSelectedEngine(defaults: defaults)
                == .acousticWindowClusterV2
        )
        #expect(SpeakerDiarizationEngineID.normalized("  ") == nil)
        #expect(
            SpeakerDiarizationEngineID.normalized("on_device_acoustic_window_cluster_v2")
                == .acousticWindowClusterV2
        )
    }

    /// The free-space preflight mirrors the Whisper menu's: artifact bytes plus
    /// headroom, and an unknown sample means "proceed" rather than "full".
    @Test func downloadFreeSpacePreflightMatchesTheWhisperContract() {
        #expect(
            SpeakerDiarizationEngineStartPolicy.downloadFreeSpaceHeadroomBytes
                == 256 * 1024 * 1024
        )
        #expect(
            SpeakerDiarizationEngineStartPolicy.downloadSpaceShortfallBytes(
                for: .acousticWindowClusterV2,
                availableByteCount: 0
            ) == nil
        )
        // Unknown free space never blocks.
        #expect(
            SpeakerDiarizationEngineStartPolicy.downloadSpaceShortfallBytes(
                for: .fluidAudioPyannoteCommunity1,
                availableByteCount: nil
            ) == nil
        )
        // 21,599,417 artifact bytes + 256 MB headroom must not fit in 1 byte.
        let shortfall: Int64? = SpeakerDiarizationEngineStartPolicy.downloadSpaceShortfallBytes(
            for: .fluidAudioPyannoteCommunity1,
            availableByteCount: 1
        )
        let expectedShortfall: Int64 = 21_599_417 + (256 * 1024 * 1024) - 1
        #expect(shortfall != nil)
        #expect((shortfall ?? -1) == expectedShortfall)
        // Plenty of room -> no shortfall.
        #expect(
            SpeakerDiarizationEngineStartPolicy.downloadSpaceShortfallBytes(
                for: .fluidAudioPyannoteCommunity1,
                availableByteCount: 8_000_000_000
            ) == nil
        )
    }

    /// The installer keeps everything inside the app container and reads its
    /// state from disk rather than a cached flag.
    @Test func installerPathsStayInsideTheAppContainerAndStateIsReadFromDisk() {
        let base = SpeakerDiarizationEngineModelInstaller.baseURL()
        #expect(base.lastPathComponent == "SpeakerDiarizationModels")
        let engineDirectory = SpeakerDiarizationEngineModelInstaller.installDirectoryURL(
            for: .fluidAudioPyannoteCommunity1
        )
        #expect(engineDirectory.deletingLastPathComponent() == base)
        #expect(engineDirectory.lastPathComponent == "fluidaudio_pyannote_community_1")
        // Bundled engine needs no install directory at all.
        #expect(
            SpeakerDiarizationEngineModelInstaller.installState(for: .acousticWindowClusterV2)
                == .installed
        )
        // Nothing was downloaded in this test process.
        #expect(
            SpeakerDiarizationEngineModelInstaller.installState(for: .fluidAudioPyannoteCommunity1)
                == .missing
        )
    }

    /// The engine id is the value the run logs and the sidecar records, so it
    /// has to stay byte-stable across releases.
    @Test func engineIdentifiersAreStableForLogsAndSidecars() {
        #expect(
            SpeakerDiarizationEngineID.acousticWindowClusterV2.rawValue
                == "on_device_acoustic_window_cluster_v2"
        )
        #expect(
            SpeakerDiarizationEngineID.fluidAudioPyannoteCommunity1.rawValue
                == "fluidaudio_pyannote_community_1"
        )
    }

    @Test func betaDeviceConfigurationParsesExplicitSpeakerABLane() {
        #if DEBUG
        let supportedEngineIDs = Set(SpeakerDiarizationEngineID.allCases.map(\.rawValue))
        let configuration = BetaDeviceTestEnvironmentConfiguration.make(
            environment: [
                "TAPTION_BETA_DEVICE_TEST_PLAN": "speaker_diarization",
                "TAPTION_BETA_DEVICE_TEST_SPEAKER_ENGINE":
                    SpeakerDiarizationEngineID.fluidAudioPyannoteCommunity1.rawValue,
                "TAPTION_BETA_DEVICE_TEST_REQUIRE_SPEAKER_GROUND_TRUTH": "1"
            ],
            supportedSpeakerDiarizationEngineRawValues: supportedEngineIDs
        )
        #expect(
            configuration.speakerDiarizationEngineRawValue
                == SpeakerDiarizationEngineID.fluidAudioPyannoteCommunity1.rawValue
        )
        #expect(configuration.requiresSpeakerDiarizationGroundTruth)

        let fallback = BetaDeviceTestEnvironmentConfiguration.make(
            environment: [
                "TAPTION_BETA_DEVICE_TEST_SPEAKER_ENGINE": "unknown_engine",
                "TAPTION_BETA_DEVICE_TEST_REQUIRE_SPEAKER_GROUND_TRUTH": "0"
            ],
            supportedSpeakerDiarizationEngineRawValues: supportedEngineIDs
        )
        #expect(fallback.speakerDiarizationEngineRawValue == nil)
        #expect(!fallback.requiresSpeakerDiarizationGroundTruth)
        #endif
    }
}

private struct SpeakerDiarizationResolvedPackages: Decodable {
    struct Pin: Decodable {
        struct State: Decodable {
            let revision: String
            let version: String
        }

        let identity: String
        let state: State
    }

    let pins: [Pin]
}
