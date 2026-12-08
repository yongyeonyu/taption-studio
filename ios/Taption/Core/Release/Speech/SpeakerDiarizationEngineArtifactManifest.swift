import CryptoKit
import Foundation

/// One pinned file of a downloadable engine's artifact set.
nonisolated struct SpeakerDiarizationEngineArtifactEntry: Equatable, Sendable {
    let relativePath: String
    let byteCount: Int
    let sha256: String

    init(_ relativePath: String, _ byteCount: Int, _ sha256: String) {
        self.relativePath = relativePath
        self.byteCount = byteCount
        self.sha256 = sha256
    }
}

/// A revision-pinned, per-file-digest-pinned artifact set.
///
/// Why per-file rather than one directory digest: a mismatch names the exact
/// file, the pins can be produced from the host's own metadata without
/// downloading gigabytes first, and a partial download can be rejected before
/// anything is handed to CoreML. `manifestDigest` then pins the whole list, so
/// editing a single entry in source is itself detectable.
nonisolated struct SpeakerDiarizationEngineArtifactManifest: Equatable, Sendable {
    static let algorithm = "sha256-file-manifest-v1"

    /// HuggingFace repo id, pinned to `revision` — never `main`.
    let repository: String
    let revision: String
    /// Folder the artifacts must live in *inside* the engine's install
    /// directory. FluidAudio's `ModelHub` resolves `<directory>/<repo folder>/…`,
    /// so getting this wrong is the difference between "found locally, no
    /// download needed" and the SDK silently fetching unpinned weights of its
    /// own.
    let modelSubdirectory: String
    let entries: [SpeakerDiarizationEngineArtifactEntry]
    /// sha256 over `"<path>\0<size>\0<sha256>\n"` for every entry in path order.
    let manifestDigest: String

    var totalByteCount: Int {
        entries.reduce(0) { $0 + $1.byteCount }
    }

    /// Direct, revision-pinned download URL. HuggingFace serves `resolve/<sha>`
    /// without a click-through for this repository, which is why it can be the
    /// host: the click-through lives on the upstream pyannote repo, not here.
    func downloadURL(for entry: SpeakerDiarizationEngineArtifactEntry) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "huggingface.co"
        components.path = "/\(repository)/resolve/\(revision)/\(entry.relativePath)"
        return components.url
    }

    /// Recomputes the manifest digest from `entries`. A source-level edit to any
    /// pin changes this, so `manifestDigestIsIntact` fails closed.
    static func digest(of entries: [SpeakerDiarizationEngineArtifactEntry]) -> String {
        var hasher = SHA256()
        for entry in entries.sorted(by: { $0.relativePath < $1.relativePath }) {
            hasher.update(data: Data(entry.relativePath.utf8))
            hasher.update(data: Data([0]))
            hasher.update(data: Data(String(entry.byteCount).utf8))
            hasher.update(data: Data([0]))
            hasher.update(data: Data(entry.sha256.utf8))
            hasher.update(data: Data([10]))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    var manifestDigestIsIntact: Bool {
        Self.digest(of: entries) == manifestDigest
    }

    /// Every pin has to be a real sha256 and a real positive size, and the paths
    /// must stay inside the install directory.
    var entriesAreWellFormed: Bool {
        !entries.isEmpty
            && entries.allSatisfy { entry in
                entry.byteCount > 0
                    && entry.sha256.count == 64
                    && entry.sha256.allSatisfy { "0123456789abcdef".contains($0) }
                    && !entry.relativePath.isEmpty
                    && !entry.relativePath.hasPrefix("/")
                    && !entry.relativePath.split(separator: "/").contains("..")
            }
    }
}

/// The pinned artifact sets. Nothing else may be downloaded by an engine.
nonisolated enum SpeakerDiarizationEngineArtifacts {
    /// FluidAudio's offline (VBx) diarization pipeline: powerset segmentation,
    /// FBank + WeSpeaker embeddings, PLDA rho and the PLDA parameter table.
    ///
    /// Pinned 2026-08-05 against
    /// `FluidInference/speaker-diarization-coreml` revision
    /// `1ed7a662fdc7109e36d822db793ee6eebdaf8594` (license cc-by-4.0, `gated:
    /// false`). Sizes and digests come from the host's own LFS object ids;
    /// the nine non-LFS files were fetched and hashed directly.
    ///
    /// This is the file set `FluidAudio.ModelNames.OfflineDiarizer.requiredModels`
    /// declares at tag v0.18.6 — deliberately NOT the whole repository, which
    /// also carries plots, `.mlpackage` sources and the frame-based streaming
    /// models the offline route never loads (129.2 MB total vs 21.6 MB here).
    static let fluidAudioPyannoteCommunity1 = SpeakerDiarizationEngineArtifactManifest(
        repository: "FluidInference/speaker-diarization-coreml",
        revision: "1ed7a662fdc7109e36d822db793ee6eebdaf8594",
        modelSubdirectory: "speaker-diarization-coreml",
        entries: [
            .init("Embedding.mlmodelc/analytics/coremldata.bin", 243, "8d6706436639b53830b4dbe8aaf9c9a843f7f582d63e16f3cb8bb7c6ccd58682"),
            .init("Embedding.mlmodelc/coremldata.bin", 704, "4a705bac27d151d9642f37609296042a15602a42253039e0921dc9e75da7e004"),
            .init("Embedding.mlmodelc/metadata.json", 2818, "1854371eb6b438fb8aeac96afb45c999af7902581c06afdfcd7ff3cb1ce66be5"),
            .init("Embedding.mlmodelc/model.mil", 78432, "22fa958aef72a561c21f874a07cbdcd30fdf40ee961c0bc2fb67c119273b46d3"),
            .init("Embedding.mlmodelc/weights/weight.bin", 13412288, "99356b2985b8d43880a657024d941d450b38820451ccff903f76ed4e52d1868b"),
            .init("FBank.mlmodelc/analytics/coremldata.bin", 243, "0e8bd3a8b82ac123580989f490e4d9245127c535857630b543311268accc3f0a"),
            .init("FBank.mlmodelc/coremldata.bin", 853, "57ac436bb0671cbb5527a339134d695f752eb77f7a18966b93c6835335595759"),
            .init("FBank.mlmodelc/metadata.json", 3409, "2623785f5d186893b82d01e84aa33a7704ef763c3309e02055f22dc9d871ce9a"),
            .init("FBank.mlmodelc/model.mil", 15667, "27aaeb21569e81bdbe2eef87789f50a37cfea800039bd134448a9417de2f30ed"),
            .init("FBank.mlmodelc/weights/weight.bin", 1776896, "9e83fdd3ea78064b078069e4d9141603c61c47a27fd19e7e3142ff7476f8db36"),
            .init("PldaRho.mlmodelc/analytics/coremldata.bin", 243, "8940ea6044dbcbefa22da8cc41e0b485e1fb5ed89aecaf37c6e0c483a97ddcd7"),
            .init("PldaRho.mlmodelc/coremldata.bin", 763, "4d9741477f721c79b09fcdfe455110c4b7d4272e2de3496bf1729d966d3ee418"),
            .init("PldaRho.mlmodelc/metadata.json", 2749, "b314cf25a93e46b4076883a6f5a2f8848b73c3851bd9d36074d067f35a1c7945"),
            .init("PldaRho.mlmodelc/model.mil", 7613, "83aee2e5310d19b5f202aea97d07a0e12102556d1b32ef3ed08b36f7f9725041"),
            .init("PldaRho.mlmodelc/weights/weight.bin", 200192, "80f7d229202636d372428c90596f11a91545f07da77259f07153aaf225914a36"),
            .init("Segmentation.mlmodelc/analytics/coremldata.bin", 243, "64265f8e7ad41a5f68d630c15288c2499cca5892ad49e20096819cdeac004cdb"),
            .init("Segmentation.mlmodelc/coremldata.bin", 812, "ea51481b8bd3e496ad3cf16f066ddaa37f20e8772eaac76b3393c28de20e06bc"),
            .init("Segmentation.mlmodelc/metadata.json", 3410, "88dbf0b07208fe142e1729c2b4c974ad3599fcb2ae5d5f18fce782b225384124"),
            .init("Segmentation.mlmodelc/model.mil", 43063, "d37e4ce30b406a6b34f765f769b9baed3178cc0c2b2e299c641daa43a052dd3f"),
            .init("Segmentation.mlmodelc/weights/weight.bin", 5959360, "c3189a64946c75bc24fcb98afe89ad78c52bdbadfdf65e857fb1b81e2cc9fbb2"),
            .init("plda-parameters.json", 89416, "38ee28d4269c076cef254ee760bbd811f0738a92e0f01f9699ad372828c5de8f")
        ],
        manifestDigest: "587cc8183ba909f57b2c86f4349ef3f990210c255aa5e6f9ab37ae0eb83362fd"
    )

    static func manifest(
        for id: SpeakerDiarizationEngineID
    ) -> SpeakerDiarizationEngineArtifactManifest? {
        switch id {
        case .acousticWindowClusterV2:
            return nil
        case .fluidAudioPyannoteCommunity1:
            return fluidAudioPyannoteCommunity1
        }
    }
}

/// Per-file verification of an installed artifact set.
///
/// Deliberately a pure function over a directory: it is the same check whether
/// it runs right after a download, at app launch, or in a unit test against a
/// hand-built fixture directory.
nonisolated enum SpeakerDiarizationEngineArtifactVerifier {
    enum Outcome: Equatable, Sendable {
        case verified
        case missingFile(String)
        case sizeMismatch(path: String, expected: Int, actual: Int)
        case digestMismatch(String)
        case manifestTampered
    }

    static func verify(
        manifest: SpeakerDiarizationEngineArtifactManifest,
        installedAt directoryURL: URL,
        fileManager: FileManager = .default
    ) -> Outcome {
        guard manifest.entriesAreWellFormed, manifest.manifestDigestIsIntact else {
            return .manifestTampered
        }
        for entry in manifest.entries {
            let fileURL = directoryURL.appendingPathComponent(
                entry.relativePath,
                isDirectory: false
            )
            guard fileManager.fileExists(atPath: fileURL.path) else {
                return .missingFile(entry.relativePath)
            }
            let actualSize = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1
            guard actualSize == entry.byteCount else {
                return .sizeMismatch(
                    path: entry.relativePath,
                    expected: entry.byteCount,
                    actual: actualSize
                )
            }
            guard let digest = sha256(of: fileURL), digest == entry.sha256 else {
                return .digestMismatch(entry.relativePath)
            }
        }
        return .verified
    }

    static func sha256(of fileURL: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            guard let chunk = try? handle.read(upToCount: 1024 * 1024), !chunk.isEmpty else {
                break
            }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
