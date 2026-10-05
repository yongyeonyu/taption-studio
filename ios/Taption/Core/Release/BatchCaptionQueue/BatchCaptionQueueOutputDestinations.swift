import Foundation

nonisolated enum BatchCaptionQueueOutputDestinations {
    struct Directories: Equatable, Sendable {
        let subtitles: URL
        // Photos movies are delivered through PhotoKit, not a Files directory.
        let movie: URL?
    }

    static func directories(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem,
                            projectDirectory: URL = LocalAISSProjectStore.defaultProjectDirectoryURL()) throws -> Directories {
        switch item.source {
        case .file(let reference):
            let source = (try? reference.resolve()) ?? reference.url
            return Directories(subtitles: projectDirectory, movie: source.deletingLastPathComponent())
        case .photos:
            // A user-selected Photos SRT folder remains an explicit override.
            let subtitles = try job.photosOutputFolder?.resolve() ?? projectDirectory
            return Directories(subtitles: subtitles, movie: nil)
        }
    }

    static func requiresProjectDirectory(items: [BatchCaptionQueueItem], job: BatchCaptionQueueJob) -> Bool {
        items.contains {
            if case .file = $0.source { return true }
            return job.photosOutputFolder == nil
        }
    }

    static func unavailableNames(job: BatchCaptionQueueJob, item: BatchCaptionQueueItem,
                                 projectDirectory: URL = LocalAISSProjectStore.defaultProjectDirectoryURL(),
                                 fileManager: FileManager = .default) throws -> Set<String> {
        let target = try directories(job: job, item: item, projectDirectory: projectDirectory)
        var names = Set(try fileManager.contentsOfDirectory(atPath: target.subtitles.path))
        if let movie = target.movie, movie.standardizedFileURL != target.subtitles.standardizedFileURL {
            names.formUnion(try fileManager.contentsOfDirectory(atPath: movie.path))
        }
        for other in job.allItems where other.id != item.id {
            guard let reserved = other.outputNames,
                  let output = try? directories(job: job, item: other, projectDirectory: projectDirectory) else { continue }
            let srtFolder = other.srtDeliveryURL?.deletingLastPathComponent() ?? output.subtitles
            if srtFolder.standardizedFileURL == target.subtitles.standardizedFileURL {
                names.insert(reserved.srtFilename)
            }
            if output.movie?.standardizedFileURL == target.movie?.standardizedFileURL {
                names.insert(reserved.movieFilename)
            }
        }
        return names
    }
}
