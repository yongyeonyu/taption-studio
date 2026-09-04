import Foundation

public nonisolated struct TaptionProjectMarkerRecord: Codable, Equatable, Sendable {
    public static let defaultColor = "#FF9F0A"
    public static let defaultKind = "memo"

    public let id: String
    public let frame: Int
    public let time: TimeInterval
    public let fps: Double
    public let label: String
    public let color: String
    public let kind: String
    public let chapterTitle: String

    public nonisolated init(
        id: String,
        frame: Int,
        time: TimeInterval,
        fps: Double,
        label: String,
        color: String,
        kind: String = TaptionProjectMarkerRecord.defaultKind,
        chapterTitle: String = ""
    ) {
        self.id = id
        self.frame = frame
        self.time = time
        self.fps = fps
        self.label = label
        self.color = color
        self.kind = kind
        self.chapterTitle = chapterTitle
    }

    public nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let label = try container.decodeIfPresent(String.self, forKey: .label) ?? ""
        let kind = try container.decodeIfPresent(String.self, forKey: .kind)
            ?? TaptionProjectMarkerRecord.defaultKind
        let storedChapterTitle = try container.decodeIfPresent(String.self, forKey: .chapterTitle) ?? ""
        let migrates = storedChapterTitle.isEmpty && kind == "youtube_chapter"
        self.init(
            id: try container.decode(String.self, forKey: .id),
            frame: try container.decode(Int.self, forKey: .frame),
            time: try container.decode(TimeInterval.self, forKey: .time),
            fps: try container.decode(Double.self, forKey: .fps),
            label: migrates ? "" : label,
            color: try container.decodeIfPresent(String.self, forKey: .color)
                ?? TaptionProjectMarkerRecord.defaultColor,
            kind: kind,
            chapterTitle: migrates ? label : storedChapterTitle
        )
    }
}
