import Foundation
import TaptionFileSupportKit

/// Owner (build 670): the Home "Recent Projects" thumbnail must always show
/// the frame the project was last *edited* at — including after a cold start
/// (media may be Photos-backed and only restored while the project is open)
/// and after leaving the editor **without** an explicit save (a playhead move
/// is deliberately not an edit, so no durable project save runs on exit).
///
/// This store persists a tiny pre-rendered poster JPEG plus a metadata record
/// in the project's derived cache directory (`FinalierProjectPaths.derivedDirectory`). The Home screen reads only
/// these two files, so the edit-point thumbnail survives media absence,
/// missing Photos permission and cold starts, and can be refreshed on editor
/// exit without saving any project content.
///
/// Minimal-write contract: writing a poster touches ONLY
/// `home-poster.json` + `home-poster-f<frame>.jpg` inside the assets
/// directory. It never rewrites `taption-project.json`, the `.fcpxml` spine,
/// the `.srt`, or any other sidecar asset — leaving the editor without saving
/// must not silently persist project content.
///
/// Fail-closed: any missing/corrupt/mismatched state resolves to `nil` and the
/// Home row falls back to the pre-existing resolution chain (sidecar frame →
/// live media decode → document-icon placeholder).
nonisolated enum HomeProjectPosterStore {
    static let formatVersion = 1
    static let metadataFilename = "home-poster.json"
    /// The frame number is part of the image filename so a torn write (new
    /// image committed, old metadata still on disk — e.g. suspended mid-write
    /// on app background) can never pair an old frame label with a new image:
    /// the old metadata keeps referencing the old, still-present image until
    /// the metadata commit lands, and stale images are only deleted after it.
    static func posterImageFilename(frame: Int) -> String {
        "home-poster-f\(max(0, frame)).jpg"
    }

    struct PosterRecord: Equatable, Sendable {
        /// Absolute path of the committed poster JPEG (verified to exist).
        let imagePath: String
        /// The timeline frame the poster was rendered at — the edit point.
        let frame: Int
    }

    /// Why a read did (or did not) produce a poster — surfaced so the Home
    /// thumbnail instrumentation can name the exact failure instead of falling
    /// back silently (the build-670 reports were undiagnosable from logs).
    enum ReadResolution: String, Sendable {
        case posterUsed = "poster_used"
        case metadataMissing = "poster_metadata_missing"
        case metadataCorrupt = "poster_metadata_corrupt"
        case imageMissing = "poster_image_missing"
    }

    private struct Metadata: Codable {
        let formatVersion: Int
        let frame: Int
        let imageFilename: String
        let generatedAtMS: Int64

        enum CodingKeys: String, CodingKey {
            case formatVersion = "format_version"
            case frame
            case imageFilename = "image_filename"
            case generatedAtMS = "generated_at_ms"
        }
    }

    static func metadataURL(forProjectAt projectURL: URL) -> URL {
        FinalierProjectPaths.derivedDirectory(for: projectURL)
            .appendingPathComponent(metadataFilename)
    }

    // MARK: - Read

    static func readPoster(
        forProjectAt projectPath: String,
        fileManager: FileManager = .default
    ) -> PosterRecord? {
        readPosterResolution(forProjectAt: projectPath, fileManager: fileManager).record
    }

    /// The unit-testable core: returns the record plus the reason, fail-closed.
    static func readPosterResolution(
        forProjectAt projectPath: String,
        fileManager: FileManager = .default
    ) -> (record: PosterRecord?, resolution: ReadResolution) {
        let projectURL = URL(fileURLWithPath: projectPath)
        let metadataURL = metadataURL(forProjectAt: projectURL)
        guard fileManager.fileExists(atPath: metadataURL.path) else {
            return (nil, .metadataMissing)
        }
        guard let data = try? Data(contentsOf: metadataURL),
              let metadata = try? JSONDecoder().decode(Metadata.self, from: data),
              metadata.formatVersion == formatVersion,
              metadata.frame >= 0,
              !metadata.imageFilename.isEmpty,
              !metadata.imageFilename.contains("/") else {
            return (nil, .metadataCorrupt)
        }
        let imageURL = metadataURL
            .deletingLastPathComponent()
            .appendingPathComponent(metadata.imageFilename)
        guard fileManager.fileExists(atPath: imageURL.path) else {
            return (nil, .imageMissing)
        }
        return (
            PosterRecord(imagePath: imageURL.standardizedFileURL.path, frame: metadata.frame),
            .posterUsed
        )
    }

    // MARK: - Write

    /// Commits a poster: image payload first (atomic), metadata last (atomic),
    /// stale poster images removed only after the metadata commit. Writes
    /// nothing else — see the minimal-write contract above.
    @discardableResult
    static func writePoster(
        jpegData: Data,
        frame: Int,
        forProjectAt projectPath: String,
        generatedAt: Date = Date(),
        fileManager: FileManager = .default
    ) throws -> PosterRecord {
        let projectURL = URL(fileURLWithPath: projectPath)
        let assetsDirectory = FinalierProjectPaths.derivedDirectory(for: projectURL)
        try fileManager.createDirectory(at: assetsDirectory, withIntermediateDirectories: true)

        let imageFilename = posterImageFilename(frame: frame)
        let imageURL = assetsDirectory.appendingPathComponent(imageFilename)
        try jpegData.write(to: imageURL, options: .atomic)

        let metadata = Metadata(
            formatVersion: formatVersion,
            frame: max(0, frame),
            imageFilename: imageFilename,
            generatedAtMS: Int64(generatedAt.timeIntervalSince1970 * 1000)
        )
        let encoder = TaptionJSONFileStore.makeEncoder(.compactSorted)
        try encoder.encode(metadata).write(
            to: metadataURL(forProjectAt: projectURL),
            options: .atomic
        )

        // Only after the metadata commit: sweep poster images from earlier
        // frames so the assets directory holds exactly one poster.
        if let contents = try? fileManager.contentsOfDirectory(atPath: assetsDirectory.path) {
            for name in contents where name.hasPrefix("home-poster-f")
                && name.hasSuffix(".jpg")
                && name != imageFilename {
                try? fileManager.removeItem(
                    at: assetsDirectory.appendingPathComponent(name)
                )
            }
        }

        return PosterRecord(
            imagePath: imageURL.standardizedFileURL.path,
            frame: max(0, frame)
        )
    }

    // MARK: - Change notification

    /// Posted (on the main queue) after a poster commit so already-visible
    /// Home rows re-resolve; `userInfo[projectPathUserInfoKey]` carries the
    /// project path.
    static let posterUpdatedNotification = Notification.Name(
        "TaptionHomeProjectPosterUpdated"
    )
    static let projectPathUserInfoKey = "project_path"
}
