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
/// A Taption project (`.fcpxml`, `.taptionproj`, `.aissproj`) is a document that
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
    }

    /// Documents Taption itself writes/opens as projects. Kept explicit because
    /// iOS declares no system type for them, so the type database below cannot
    /// classify them.
    static let projectDocumentExtensions: Set<String> = [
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
    ///   - hasPlayerAsset: true when the source carries a resolved `AVAsset`
    ///     (multiclip composition or Photos library item). The URL is then only
    ///     a cache token (`taption-nle://…`, `taption-photos://…`) and the asset
    ///     is the real media, so no URL classification applies.
    /// - Returns: the rejection reason, or `nil` when the source may proceed.
    ///   Unknown/undeclared extensions intentionally pass (fail open) so an
    ///   unusual but valid container is still decoded by the extractor.
    static func rejection(
        mediaURL: URL,
        hasPlayerAsset: Bool
    ) -> Rejection? {
        guard !hasPlayerAsset else { return nil }
        guard mediaURL.isFileURL else { return .unresolvedSource }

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
}
