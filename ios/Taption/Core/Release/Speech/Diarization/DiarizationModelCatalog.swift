import Foundation

/// Speaker-diarization model identity. Currently only FluidAudio's Community-1
/// pipeline (owner-confirmed 2026-07-16: Apple-Neural-Engine CoreML, Apache-2.0).
nonisolated enum DiarizationModelID: String, CaseIterable, Codable, Sendable {
    case fluidAudioCommunity1
}

/// Declarative description of a downloadable diarization model.
///
/// Mirrors the Whisper catalog pattern: pinned `sha256-directory-v1` checksum +
/// expected byte count over the installed artifact directory, verified after a
/// mirror download. Per owner decision the artifacts are fetched from a Taption
/// self-hosted mirror (not HuggingFace auto-download), so integrity is under our
/// control exactly like the Whisper models.
nonisolated struct DiarizationModelDescriptor: Equatable, Codable, Sendable {
    let id: DiarizationModelID
    let displayName: String
    /// Inference engine that consumes the installed artifacts (e.g. "FluidAudio").
    let engine: String
    /// Taption self-mirror base URL; each `artifactRelativePaths` entry is fetched
    /// relative to this. Empty until the mirror is provisioned (gated — see
    /// `isRuntimeDownloadSupported`).
    let mirrorBaseURLString: String
    /// The complete set of files that constitute an installed model, relative to
    /// the model directory. Presence of all of these = a complete install.
    let artifactRelativePaths: [String]
    /// Pinned directory digest (`WhisperRecognitionModelChecksum.algorithm`).
    let checksum: String
    let checksumAlgorithm: String
    /// Pinned total byte count of the installed directory.
    let expectedByteCount: Int

    nonisolated init(
        id: DiarizationModelID,
        displayName: String,
        engine: String,
        mirrorBaseURLString: String,
        artifactRelativePaths: [String],
        checksum: String,
        checksumAlgorithm: String,
        expectedByteCount: Int
    ) {
        self.id = id
        self.displayName = displayName
        self.engine = engine
        self.mirrorBaseURLString = mirrorBaseURLString
        self.artifactRelativePaths = artifactRelativePaths
        self.checksum = checksum
        self.checksumAlgorithm = checksumAlgorithm
        self.expectedByteCount = expectedByteCount
    }

    var mirrorBaseURL: URL? {
        let trimmed = mirrorBaseURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : URL(string: trimmed)
    }

    /// Whether the descriptor carries everything needed to fetch + verify at
    /// runtime. Provisioning the mirror + pinned checksum flips this on.
    var isRuntimeDownloadSupported: Bool {
        mirrorBaseURL != nil
            && !artifactRelativePaths.isEmpty
            && !checksum.isEmpty
            && expectedByteCount > 0
    }

    /// Absolute mirror URL for a single artifact.
    func artifactURL(forRelativePath relativePath: String) -> URL? {
        guard let mirrorBaseURL else { return nil }
        return mirrorBaseURL.appendingPathComponent(relativePath)
    }

    /// Whether a computed digest + byte count match the pinned values.
    func matches(checksum digest: String, byteCount: Int) -> Bool {
        digest == checksum && byteCount == expectedByteCount
    }
}

nonisolated enum DiarizationModelCatalog {
    nonisolated static let installInfoFilename = "taption-diarization-install.json"

    /// Descriptors for known diarization models.
    ///
    /// The FluidAudio Community-1 entry ships un-provisioned (empty mirror /
    /// checksum) so the machinery compiles and is testable now; the mirror URL,
    /// artifact file list, pinned checksum and byte count are filled once the
    /// owner provisions the self-hosted mirror. Until then
    /// `isRuntimeDownloadSupported` is `false` and the downloader refuses.
    nonisolated static let descriptors: [DiarizationModelDescriptor] = [
        DiarizationModelDescriptor(
            id: .fluidAudioCommunity1,
            displayName: "FluidAudio Community-1",
            engine: "FluidAudio",
            mirrorBaseURLString: "",
            artifactRelativePaths: [],
            checksum: "",
            checksumAlgorithm: WhisperRecognitionModelChecksum.algorithm,
            expectedByteCount: 0
        )
    ]

    nonisolated static func descriptor(for id: DiarizationModelID) -> DiarizationModelDescriptor? {
        descriptors.first { $0.id == id }
    }

    nonisolated static func runtimeDownloadIsSupported(for id: DiarizationModelID) -> Bool {
        descriptor(for: id)?.isRuntimeDownloadSupported ?? false
    }
}

/// On-disk sidecar recording how an installed diarization model was verified.
nonisolated struct DiarizationModelInstallInfo: Codable, Equatable, Sendable {
    let modelID: DiarizationModelID
    let checksum: String
    let checksumAlgorithm: String
    let byteCount: Int
    let installedAt: Date

    nonisolated init(
        modelID: DiarizationModelID,
        checksum: String,
        checksumAlgorithm: String,
        byteCount: Int,
        installedAt: Date
    ) {
        self.modelID = modelID
        self.checksum = checksum
        self.checksumAlgorithm = checksumAlgorithm
        self.byteCount = byteCount
        self.installedAt = installedAt
    }
}
