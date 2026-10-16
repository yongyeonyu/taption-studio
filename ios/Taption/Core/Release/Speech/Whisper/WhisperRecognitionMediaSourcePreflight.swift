import Foundation
import UniformTypeIdentifiers

/// 665 — fail-closed media preflight for Auto Caption (both the WhisperKit and
/// the Apple SpeechAnalyzer entries share it).
///
/// Device evidence (build 665, `apple_speechtranscriber_recognition_failed`):
/// recognition ran against a media-less project whose *document* URL
/// (`…-mp4.fcpxml`) reached AVFoundation, which failed 0.5 s later with
/// `AVFoundationErrorDomain -11828 / AVErrorFailedDependenciesKey=
/// (assetProperty_Tracks)`. By then the menu had already flipped to
/// `.recognizing`, published 12 % progress and installed a placeholder row
/// (`removed_temporary_row_count: 1`), so the user saw a run that "started and
/// then died". The media resolution itself is NOT broken: with the media
/// present, the same project opens and recognizes normally.
///
/// A Taption project (`.finalier`, plus the removed legacy `.fcpxml`, `.taptionproj`, `.aissproj`) is a document that
/// *references* media; the recognition target for such a project is already
/// defined by `applyOpenedFCPXMLProject` (the primary clip source, or the
/// multiclip / Photos player asset). This policy invents no resolution — it only
/// refuses to hand a non-audiovisual document to AVFoundation, before any
/// recognition UI state is published.
///
/// Deliberately structural and synchronous so the refusal happens *before* the
/// recognizing phase; the real asset-level truth still comes from the audio
/// extractor further down the pipeline.
nonisolated enum WhisperRecognitionMediaSourcePreflight {
    enum Rejection: String, Equatable, Sendable {
        /// A Taption/NLE project document was handed in as media.
        case projectDocument = "media_url_is_project_document"
        /// A declared, non-audiovisual file type (subtitle/text/image/…).
        case nonMediaDocument = "media_url_is_not_media"
        /// No player asset and no file URL — nothing resolvable to decode.
        case unresolvedSource = "media_source_unresolved"
        /// D-7: decodable media, but it is not one of the OPEN project's
        /// declared sources and that project has no attached runtime media —
        /// i.e. the selection is left over from the previously opened project.
        case foreignProjectMedia = "media_url_not_in_open_project"
    }

    /// D-7 — the open document's media identity, as the recognition entries see
    /// it. `applyOpenedFCPXMLProject` records the primary source
    /// (`replaceSelectedVideoURL`) only when the referenced file exists, so a
    /// project opened without its media leaves the PREVIOUS session's
    /// `selectedVideoURL` in place and Auto Caption would transcribe the
    /// previous project's video into the currently open project.
    ///
    /// The check is deliberately a pure path-membership test over the open
    /// timeline's declared clip sources; it never probes the filesystem.
    /// `applyOpenedFCPXMLProject`'s own `mediaExists` is a bare
    /// `FileManager.fileExists` on the freshly parsed URL, which is a
    /// false negative for a security-scoped / bookmarked source that
    /// `reconcileNLERuntimeAssets` can still resolve, so existence is NOT a
    /// safe basis for refusing (or for clearing the selection).
    ///
    /// `hasAttachedRuntimeMedia` is the fail-open escape: whenever the open
    /// timeline resolved any runtime media, the session is a working editing
    /// session (clip deleted/split/reordered, media just reconnected) and the
    /// selection is never refused.
    struct OpenProjectMedia: Equatable, Sendable {
        /// Standardized, symlink-resolved paths of every FILE source the open
        /// timeline declares.
        var declaredFileSourcePaths: Set<String>
        /// True when the open timeline declares a non-file source (a `ph://`
        /// Photos clip), whose media resolves through the runtime registry.
        var declaresNonFileSources: Bool
        /// True when at least one open clip currently has runtime media.
        var hasAttachedRuntimeMedia: Bool

        init(
            declaredFileSourcePaths: Set<String> = [],
            declaresNonFileSources: Bool = false,
            hasAttachedRuntimeMedia: Bool = false
        ) {
            self.declaredFileSourcePaths = declaredFileSourcePaths
            self.declaresNonFileSources = declaresNonFileSources
            self.hasAttachedRuntimeMedia = hasAttachedRuntimeMedia
        }

        init(clipSourceURLs: [URL?], hasAttachedRuntimeMedia: Bool) {
            var filePaths: Set<String> = []
            var nonFileSources = false
            for url in clipSourceURLs.compactMap({ $0 }) {
                if url.isFileURL {
                    filePaths.insert(Self.identityPath(for: url))
                } else {
                    nonFileSources = true
                }
            }
            self.init(
                declaredFileSourcePaths: filePaths,
                declaresNonFileSources: nonFileSources,
                hasAttachedRuntimeMedia: hasAttachedRuntimeMedia
            )
        }

        /// No declared source at all = no open project timeline to compare
        /// against (a plain media session, or a media open still in flight).
        var declaresAnySource: Bool {
            !declaredFileSourcePaths.isEmpty || declaresNonFileSources
        }

        var declaredSourceCount: Int {
            declaredFileSourcePaths.count + (declaresNonFileSources ? 1 : 0)
        }

        func declares(_ url: URL) -> Bool {
            guard url.isFileURL else { return false }
            return declaredFileSourcePaths.contains(Self.identityPath(for: url))
        }

        static func identityPath(for url: URL) -> String {
            url.standardizedFileURL.resolvingSymlinksInPath().path
        }
    }

    /// Documents Taption itself writes/opens as projects. Kept explicit because
    /// iOS declares no system type for them, so the type database below cannot
    /// classify them.
    static let projectDocumentExtensions: Set<String> = [
        "finalier",
        "fcpxml",
        "fcpxmld",
        "taptionproj",
        "aissproj"
    ]

    /// Sidecar/text documents that iOS may leave undeclared but that are never
    /// decodable media.
    static let nonMediaDocumentExtensions: Set<String> = [
        "srt",
        "vtt",
        "webvtt",
        "ass",
        "ssa",
        "smi",
        "sami",
        "sbv",
        "sub",
        "itt",
        "ttml"
    ]

    /// - Parameters:
    ///   - mediaURL: the URL the recognition pipeline would decode.
    ///   - hasPlayerAsset: true when the source carries a resolved `AVAsset`.
    ///     For a non-file cache token (`taption-nle://…`,
    ///     `taption-photos://…`) the asset is the real media. File URLs still
    ///     pass document and open-project ownership checks because AVFoundation
    ///     can construct an `AVURLAsset` for a non-media document.
    ///   - openProjectMedia: the open timeline's declared media identity, or
    ///     `nil` to skip the D-7 ownership check entirely.
    /// - Returns: the rejection reason, or `nil` when the source may proceed.
    ///   Unknown/undeclared extensions intentionally pass (fail open) so an
    ///   unusual but valid container is still decoded by the extractor.
    static func rejection(
        mediaURL: URL,
        hasPlayerAsset: Bool,
        openProjectMedia: OpenProjectMedia? = nil
    ) -> Rejection? {
        guard mediaURL.isFileURL else {
            return hasPlayerAsset ? nil : .unresolvedSource
        }
        if let documentRejection = documentRejection(for: mediaURL) {
            return documentRejection
        }
        if let openProjectMedia,
           isForeignToOpenProject(mediaURL, openProjectMedia: openProjectMedia) {
            return .foreignProjectMedia
        }
        return nil
    }

    private static func documentRejection(for mediaURL: URL) -> Rejection? {
        let fileExtension = mediaURL.pathExtension.lowercased()
        guard !fileExtension.isEmpty else { return nil }
        if projectDocumentExtensions.contains(fileExtension) {
            return .projectDocument
        }
        if nonMediaDocumentExtensions.contains(fileExtension) {
            return .nonMediaDocument
        }
        if let type = UTType(filenameExtension: fileExtension), !type.isDynamic {
            return type.conforms(to: .audiovisualContent) ? nil : .nonMediaDocument
        }
        return nil
    }

    /// D-7. Fails OPEN unless all three hold:
    /// 1. the open timeline declares at least one media source (otherwise there
    ///    is no project identity to compare against),
    /// 2. no declared source resolved to runtime media (a working session's
    ///    selection is never refused),
    /// 3. the recognition URL is not one of the declared file sources.
    static func isForeignToOpenProject(
        _ mediaURL: URL,
        openProjectMedia: OpenProjectMedia
    ) -> Bool {
        guard openProjectMedia.declaresAnySource,
              !openProjectMedia.hasAttachedRuntimeMedia else {
            return false
        }
        return !openProjectMedia.declares(mediaURL)
    }
}
