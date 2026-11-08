import Foundation
import UIKit

/// Locates the bundled Help example (SMPVID1106): one example video per
/// language (English, Korean) and screen shape (16:9 960x540 for iPad, 9:16
/// 540x960 for iPhone), 30 fps constant, narrated by two provider library
/// voices, plus one canonical reference subtitle file per language.
/// Provenance: `finalier_sample.provenance.json`.
///
/// The video opens through the existing file-import path
/// (`ContentViewModel.handleImportedFiles`); Help itself never mutates the
/// project. The reference subtitles carry a name that the import pairing does
/// not treat as a companion, so opening the example gives a project without
/// subtitles, which is the start state of the "Create captions" chapter. The
/// subtitles exist for the chapter start-state generator and its tests.
nonisolated enum HelpTutorialSampleMedia {
    static let resourceDirectory = "HelpSample"
    static let videoExtension = "mp4"
    static let referenceSubtitleExtension = "srt"
    static let provenanceFileName = "finalier_sample.provenance.json"

    /// Facts of the bundled videos, compared with the files by tests.
    static let framesPerSecond = 30

    /// One bundled example video.
    struct Variant: Equatable, Hashable, Sendable {
        enum Language: String, CaseIterable, Sendable {
            case english = "en"
            case korean = "ko"
        }

        enum Shape: String, CaseIterable, Sendable {
            /// 16:9, iPad.
            case landscape = "16x9"
            /// 9:16, iPhone.
            case portrait = "9x16"
        }

        let language: Language
        let shape: Shape

        static let all: [Variant] = Language.allCases.flatMap { language in
            Shape.allCases.map { Variant(language: language, shape: $0) }
        }

        /// Korean for a Korean display language, English otherwise; 16:9 on iPad,
        /// 9:16 on iPhone.
        static func resolved(displayLanguage: HelpLanguage, isPad: Bool) -> Variant {
            Variant(
                language: displayLanguage == .korean ? .korean : .english,
                shape: isPad ? .landscape : .portrait
            )
        }

        var videoResourceName: String { "finalier_sample_\(language.rawValue)_\(shape.rawValue)" }
        var referenceSubtitleResourceName: String { "finalier_sample_\(language.rawValue)_reference" }
        var videoFileName: String { "\(videoResourceName).\(HelpTutorialSampleMedia.videoExtension)" }

        var pixelSize: CGSize {
            shape == .landscape ? CGSize(width: 960, height: 540) : CGSize(width: 540, height: 960)
        }

        var totalFrames: Int {
            switch language {
            case .english: 2136
            case .korean: 2289
            }
        }
    }

    /// The variant this device shows.
    @MainActor static var current: Variant {
        .resolved(
            displayLanguage: .resolvedForDisplay(),
            isPad: UIDevice.current.userInterfaceIdiom == .pad
        )
    }

    @MainActor static var videoResourceName: String { current.videoResourceName }

    @MainActor static func bundledVideoURL(bundle: Bundle = .main) -> URL? {
        bundledVideoURL(bundle: bundle, variant: current)
    }

    @MainActor static func bundledReferenceSubtitleURL(bundle: Bundle = .main) -> URL? {
        bundledReferenceSubtitleURL(bundle: bundle, variant: current)
    }

    static func bundledVideoURL(bundle: Bundle = .main, variant: Variant) -> URL? {
        resourceURL(variant.videoResourceName, videoExtension, in: bundle)
    }

    static func bundledReferenceSubtitleURL(bundle: Bundle = .main, variant: Variant) -> URL? {
        resourceURL(variant.referenceSubtitleResourceName, referenceSubtitleExtension, in: bundle)
    }

    /// Finds a resource whether the build kept the folder structure or
    /// flattened the synchronized-group resources.
    private static func resourceURL(_ name: String, _ ext: String, in bundle: Bundle) -> URL? {
        bundle.url(forResource: name, withExtension: ext, subdirectory: resourceDirectory)
            ?? bundle.url(forResource: name, withExtension: ext)
    }
}

/// The example project the feature tour opens: a lasting copy of the bundled sample that
/// stays in recent projects like any other work. The hands-on tutorial keeps its own
/// throwaway copy (`HelpPracticeSampleLocation`).
nonisolated enum HelpExampleProjectLocation {
    static let directoryName = "HelpExampleProject"
    static let legacySubtitleFileName = "finalier_sample_intro.srt"

    /// The staged subtitles are named after the video, so the pair opens together.
    static func subtitleFileName(for variant: HelpTutorialSampleMedia.Variant) -> String {
        "\(variant.videoResourceName).srt"
    }

    @MainActor static var subtitleFileName: String {
        subtitleFileName(for: HelpTutorialSampleMedia.current)
    }

    static func directory(in base: URL) -> URL {
        base.appendingPathComponent(directoryName, isDirectory: true)
    }

    /// Copies what is missing and leaves existing files alone, so the reader's edits stay.
    static func stage(
        video: URL,
        subtitles: URL,
        subtitleFileName: String,
        in base: URL
    ) throws -> (video: URL, subtitles: URL) {
        let directory = directory(in: base)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stagedVideo = directory.appendingPathComponent(video.lastPathComponent)
        let stagedSubtitles = directory.appendingPathComponent(subtitleFileName)
        if !FileManager.default.fileExists(atPath: stagedVideo.path) {
            try FileManager.default.copyItem(at: video, to: stagedVideo)
        }
        if !FileManager.default.fileExists(atPath: stagedSubtitles.path) {
            try FileManager.default.copyItem(at: subtitles, to: stagedSubtitles)
        }
        return (stagedVideo, stagedSubtitles)
    }

    @MainActor static func stage(video: URL, subtitles: URL, in base: URL) throws -> (video: URL, subtitles: URL) {
        try stage(video: video, subtitles: subtitles, subtitleFileName: subtitleFileName, in: base)
    }

    /// By suffix: an app update moves the container, so a stored path's prefix can be old.
    /// Any variant counts, so a language change still finds the earlier example row.
    /// The name shipped before the per-language variants keeps its recent row recognised.
    static func isExample(path: String) -> Bool {
        path.hasSuffix("/\(directoryName)/\(legacySubtitleFileName)")
            || HelpTutorialSampleMedia.Variant.all.contains {
                path.hasSuffix("/\(directoryName)/\(subtitleFileName(for: $0))")
            }
    }
}
