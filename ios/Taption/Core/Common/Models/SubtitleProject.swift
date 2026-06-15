import CoreGraphics
import Foundation

nonisolated struct SubtitleProject: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var title: String
    var mediaAsset: MediaAsset?
    var subtitles: [SubtitleSegment]
    var timelineState: TimelineState
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String = "",
        mediaAsset: MediaAsset? = nil,
        subtitles: [SubtitleSegment] = [],
        timelineState: TimelineState = .empty,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.mediaAsset = mediaAsset
        self.subtitles = subtitles
        self.timelineState = timelineState
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var isEmpty: Bool {
        mediaAsset == nil && subtitles.isEmpty
    }
}

nonisolated struct MediaAsset: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var kind: MediaAssetKind
    var url: URL
    var displayName: String
    var duration: TimeInterval?
    var sourceSize: CGSize?

    init(
        id: UUID = UUID(),
        kind: MediaAssetKind,
        url: URL,
        displayName: String,
        duration: TimeInterval? = nil,
        sourceSize: CGSize? = nil
    ) {
        self.id = id
        self.kind = kind
        self.url = url
        self.displayName = displayName
        self.duration = duration
        self.sourceSize = sourceSize
    }

    static func video(
        url: URL,
        displayName: String,
        duration: TimeInterval? = nil,
        sourceSize: CGSize? = nil
    ) -> MediaAsset {
        MediaAsset(
            kind: .video,
            url: url,
            displayName: displayName,
            duration: duration,
            sourceSize: sourceSize
        )
    }

    static func subtitle(url: URL, displayName: String) -> MediaAsset {
        MediaAsset(kind: .subtitle, url: url, displayName: displayName)
    }
}

nonisolated enum MediaAssetKind: String, Codable, Sendable {
    case video
    case audio
    case subtitle
    case unknown
}

nonisolated struct TimelineState: Equatable, Codable, Sendable {
    var playheadTime: TimeInterval
    var visibleStartTime: TimeInterval
    var visibleDuration: TimeInterval
    var zoomScale: Double
    var selectedSegmentIDs: [UUID]

    init(
        playheadTime: TimeInterval = 0,
        visibleStartTime: TimeInterval = 0,
        visibleDuration: TimeInterval = 0,
        zoomScale: Double = 1,
        selectedSegmentIDs: [UUID] = []
    ) {
        self.playheadTime = playheadTime
        self.visibleStartTime = visibleStartTime
        self.visibleDuration = visibleDuration
        self.zoomScale = zoomScale
        self.selectedSegmentIDs = selectedSegmentIDs
    }

    static let empty = TimelineState()

    var hasSelection: Bool {
        !selectedSegmentIDs.isEmpty
    }
}
