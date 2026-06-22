import Foundation

nonisolated struct ProjectBrowserEntryMetadata: Equatable, Sendable {
    let updatedAtText: String
    let videoInfoText: String
    let subtitleInfoText: String
}

nonisolated enum ProjectBrowserEntryMetadataResolver {
    static func fallback(for entry: RecentProjectEntry) -> ProjectBrowserEntryMetadata {
        ProjectBrowserEntryMetadata(
            updatedAtText: AppUIStrings.projectBrowserUpdatedAt(formatDate(entry.lastOpenedAt)),
            videoInfoText: AppUIStrings.projectBrowserVideoInfo(fallbackVideoName(for: entry)),
            subtitleInfoText: AppUIStrings.projectBrowserSubtitleInfoUnavailable
        )
    }

    static func resolve(for entry: RecentProjectEntry) -> ProjectBrowserEntryMetadata {
        let projectURL = URL(fileURLWithPath: entry.path).standardizedFileURL
        let modifiedAt = projectModifiedDate(for: projectURL) ?? entry.lastOpenedAt
        guard entry.sourceKind == .aissProject,
              let document = try? AISSProjectReader.load(from: projectURL) else {
            return ProjectBrowserEntryMetadata(
                updatedAtText: AppUIStrings.projectBrowserUpdatedAt(formatDate(modifiedAt)),
                videoInfoText: AppUIStrings.projectBrowserVideoInfo(fallbackVideoName(for: entry)),
                subtitleInfoText: AppUIStrings.projectBrowserSubtitleInfoUnavailable
            )
        }

        return ProjectBrowserEntryMetadata(
            updatedAtText: AppUIStrings.projectBrowserUpdatedAt(formatDate(modifiedAt)),
            videoInfoText: AppUIStrings.projectBrowserVideoInfo(videoSummary(for: document.video, entry: entry)),
            subtitleInfoText: AppUIStrings.projectBrowserSubtitleInfo(count: subtitleCount(for: document))
        )
    }

    private static func projectModifiedDate(for url: URL) -> Date? {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        return values?.contentModificationDate
    }

    private static func videoSummary(for video: AISSProjectVideoHeader, entry: RecentProjectEntry) -> String {
        var components = [videoDisplayName(for: video, entry: entry)]

        if let resolution = nonEmpty(video.resolution) ?? resolutionText(width: video.width, height: video.height) {
            components.append(resolution)
        }
        if video.primaryFPS > 0 {
            components.append(fpsText(video.primaryFPS))
        }
        if video.duration > 0 {
            components.append(durationText(video.duration))
        }

        return components.joined(separator: " - ")
    }

    private static func videoDisplayName(for video: AISSProjectVideoHeader, entry: RecentProjectEntry) -> String {
        if let displayName = nonEmpty(video.displayName) {
            return displayName
        }
        if let pathName = pathDisplayName(video.primaryPath) {
            return pathName
        }
        return fallbackVideoName(for: entry)
    }

    private static func fallbackVideoName(for entry: RecentProjectEntry) -> String {
        if let path = nonEmpty(entry.videoPath),
           let pathName = pathDisplayName(path) {
            return pathName
        }
        if nonEmpty(entry.photoLibraryVideoIdentifier) != nil {
            return AppUIStrings.projectBrowserPhotoLibraryVideoInfo
        }
        return AppUIStrings.videoInfoUnknownValue
    }

    private static func pathDisplayName(_ path: String) -> String? {
        guard let trimmed = nonEmpty(path) else { return nil }
        guard !trimmed.lowercased().hasPrefix("ph://") else {
            return AppUIStrings.projectBrowserPhotoLibraryVideoInfo
        }
        return URL(fileURLWithPath: trimmed).lastPathComponent.nilIfEmpty
    }

    private static func subtitleCount(for document: AISSProjectDocument) -> Int {
        max(
            0,
            document.subtitles.segmentCount,
            document.editorState.subtitleSegmentCount,
            document.editableFinalTrack?.segmentCount ?? 0
        )
    }

    private static func resolutionText(width: Int, height: Int) -> String? {
        guard width > 0, height > 0 else { return nil }
        return "\(width)x\(height)"
    }

    private static func fpsText(_ fps: Double) -> String {
        if abs(fps.rounded() - fps) < 0.005 {
            return "\(Int(fps.rounded())) fps"
        }
        return String(format: "%.2f fps", fps)
    }

    private static func durationText(_ duration: TimeInterval) -> String {
        let totalSeconds = max(0, Int(duration.rounded()))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    private static func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
