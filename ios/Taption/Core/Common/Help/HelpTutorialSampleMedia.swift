import Foundation

/// Locates the bundled Help example (HLP015G503): one English example video
/// (`HelpSample/finalier_sample_intro.mp4`, 960x540, 30 fps constant, 1692
/// frames, narrated by two provider library voices) and its canonical
/// reference subtitles. Provenance: `finalier_sample_intro.provenance.json`.
///
/// The video opens through the existing file-import path
/// (`ContentViewModel.handleImportedFiles`); Help itself never mutates the
/// project. The reference subtitles carry a name that the import pairing does
/// not treat as a companion, so opening the example gives a project without
/// subtitles, which is the start state of the "Create captions" chapter. The
/// subtitles exist for the chapter start-state generator and its tests.
nonisolated enum HelpTutorialSampleMedia {
    static let resourceDirectory = "HelpSample"
    static let videoResourceName = "finalier_sample_intro"
    static let videoExtension = "mp4"
    static let referenceSubtitleResourceName = "finalier_sample_intro_reference"
    static let referenceSubtitleExtension = "srt"

    /// Facts of the bundled video, compared with the file by tests.
    static let framesPerSecond = 30
    static let totalFrames = 1692

    static func bundledVideoURL(bundle: Bundle = .main) -> URL? {
        resourceURL(videoResourceName, videoExtension, in: bundle)
    }

    static func bundledReferenceSubtitleURL(bundle: Bundle = .main) -> URL? {
        resourceURL(referenceSubtitleResourceName, referenceSubtitleExtension, in: bundle)
    }

    /// Finds a resource whether the build kept the folder structure or
    /// flattened the synchronized-group resources.
    private static func resourceURL(_ name: String, _ ext: String, in bundle: Bundle) -> URL? {
        bundle.url(forResource: name, withExtension: ext, subdirectory: resourceDirectory)
            ?? bundle.url(forResource: name, withExtension: ext)
    }
}
