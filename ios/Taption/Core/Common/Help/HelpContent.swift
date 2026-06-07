import Foundation

struct HelpSlide: Identifiable, Codable, Equatable {
    let id: String
    let imageName: String?
    let description: String
}

struct HelpTopic: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let summary: String
    let slides: [HelpSlide]

    init(id: String, title: String, summary: String, slides: [HelpSlide]) {
        self.id = id
        self.title = title
        self.summary = summary
        self.slides = slides
    }
}

enum HelpContent {
    static var versionLabel: String { AppVersion.bundleReleaseTag }

    // Edit guide:
    // 1. Keep one topic per help screen tab.
    // 2. Each slide is one image matched with one description.
    // 3. Add more slides by appending another `(imageName:, description:)` tuple.
    // 4. Use `imageName: nil` when the image asset will be filled later.
    //
    // Template:
    // topic(
    //     id: "help-example",
    //     title: "8. 예시 토픽",
    //     summary: "이 토픽의 한 줄 요약입니다.",
    //     slides: [
    //         (
    //             imageName: "help_example_1",
    //             description: "첫 번째 사진에 대한 설명입니다."
    //         ),
    //         (
    //             imageName: "help_example_2",
    //             description: "두 번째 사진에 대한 설명입니다."
    //         )
    //     ]
    // )

    static let topics: [HelpTopic] = [
        topic(
            id: "help-file-open",
            title: "1. Open Files",
            summary: "Import and manage video and subtitle files easily.",
            slides: [
                (
                    imageName: "help_open",
                    description: "If a video and subtitle file are in the same folder and have the same name, they will automatically open together."
                ),
                (
                    imageName: "help_open",
                    description: "You can also manually select and open video and subtitle files individually."
                )
            ]
        ),
        topic(
            id: "help-subtitle-editor",
            title: "2. Subtitle Editor",
            summary: "Manage segments, customize durations, and edit text.",
            slides: [
                (
                    imageName: "help_editor",
                    description: "The currently selected subtitle segment is highlighted in blue. Segments with time adjustments turn red, and modified text segments turn yellow."
                ),
                (
                    imageName: "help_editor",
                    description: "Use 'Row' to add a silent segment (half the current duration), 'Cap' to add a subtitle segment, and 'Del' to delete the selected segment."
                ),
                (
                    imageName: "help_editor",
                    description: "Click the time tags to edit start/end times, or double-click any subtitle segment to edit its text."
                ),
                (
                    imageName: "help_editor",
                    description: "Tap the center icon of the floating keyboard to turn it white and drag it anywhere on the screen."
                )
            ]
        ),
        topic(
            id: "help-segment-adjustment",
            title: "3. Adjust Segments",
            summary: "Resize and reposition subtitle segments directly on the waveform.",
            slides: [
                (
                    imageName: "help_timing",
                    description: "Drag the arrow handles on either end to adjust the duration of a subtitle segment."
                ),
                (
                    imageName: "help_timing",
                    description: "Press and hold the arrow handle until it turns neon yellow, then drag to reposition the entire segment without changing its length."
                ),
                (
                    imageName: "help_timing",
                    description: "Drag the diamond handles to move the boundary between adjacent segments, or double-click a segment to edit its text."
                ),
                (
                    imageName: "help_editor",
                    description: "Tap the center icon of the floating keyboard to make it white and drag the keyboard to a new position."
                ),
                (
                    imageName: "help_merge",
                    description: "Drag the arrow handle over adjacent segments to choose 'Merge' to combine, 'Overwrite' to replace, or 'Delete' to remove them. This can be applied across multiple segments."
                )
            ]
        ),
        topic(
            id: "help-playhead",
            title: "4. Playhead Features",
            summary: "Navigate through the timeline and use slice gestures to edit segments.",
            slides: [
                (
                    imageName: "help_split",
                    description: "Drag the playhead left or right to seek and navigate to different positions in the timeline."
                ),
                (
                    imageName: "help_split",
                    description: "Swipe (slice) the green handle of the playhead upward to delete the currently selected subtitle segment."
                ),
                (
                    imageName: "help_split",
                    description: "Swipe (slice) the green handle of the playhead downward to split the subtitle at the current position."
                )
            ]
        ),
        topic(
            id: "help-video-player",
            title: "5. Video Player",
            summary: "Control playback, resize the video frame, and view detailed file info.",
            slides: [
                (
                    imageName: "help_player",
                    description: "Tap the video player screen to play or pause the video playback."
                ),
                (
                    imageName: "help_player",
                    description: "Drag the 'ㄴ'-shaped handle in the bottom-left corner to resize the video frame."
                ),
                (
                    imageName: "help_player",
                    description: "Click the file name or video information in the top-right corner to view detailed video properties."
                )
            ]
        ),
        topic(
            id: "help-touch-widget",
            title: "6. Touch Widget",
            summary: "Use multi-touch gestures and long-press for rapid timeline control.",
            slides: [
                (
                    imageName: "help_trackpad",
                    description: "Pinch with two fingers to zoom in or out of the timeline, and drag to scroll left or right."
                ),
                (
                    imageName: "help_trackpad",
                    description: "Press and hold the touch widget to turn the playhead purple for precise, frame-by-frame scrubbing."
                ),
                (
                    imageName: "help_trackpad",
                    description: "Swipe down with two fingers to split (slice) the subtitle at the playhead position."
                ),
                (
                    imageName: "help_trackpad",
                    description: "Tap with two fingers to undo, or tap with three fingers to redo your last action."
                )
            ]
        ),
        topic(
            id: "help-zoom-widget",
            title: "7. Zoom Widget",
            summary: "Adjust the timeline zoom scale or fit the content to specific widths.",
            slides: [
                (
                    imageName: "help_zoom",
                    description: "Tap the + or - buttons to zoom in or out of the timeline scale."
                ),
                (
                    imageName: "help_zoom",
                    description: "Tap the triangle icon to automatically fit the timeline width to exactly 8 seconds."
                ),
                (
                    imageName: "help_zoom",
                    description: "Tap the square icon to fit the timeline content and display the current zoom ratio."
                )
            ]
        ),
        topic(
            id: "help-special-button",
            title: "8. Special Buttons",
            summary: "Navigate between segments and control repeating playback.",
            slides: [
                (
                    imageName: "help_special",
                    description: "Use the previous and next buttons to instantly jump between subtitle segments."
                ),
                (
                    imageName: "help_special",
                    description: "Use the play and loop buttons to repeatedly listen to the selected subtitle segment."
                )
            ]
        ),
        topic(
            id: "help-global-canvas",
            title: "9. Global Canvas",
            summary: "Explore the global canvas color codes and navigate the timeline.",
            slides: [
                (
                    imageName: "help_canvas",
                    description: "The global canvas displays silent segments in purple (sections without subtitles) and subtitle segments in blue."
                ),
                (
                    imageName: "help_canvas",
                    description: "Drag across the global canvas to quickly navigate and seek to any position in the video."
                )
            ]
        )
    ]

    static var topicTitles: [String] {
        topics.map(\.title)
    }

    private static func topic(
        id: String,
        title: String,
        summary: String,
        slides: [(imageName: String?, description: String)]
    ) -> HelpTopic {
        HelpTopic(
            id: id,
            title: title,
            summary: summary,
            slides: slides.enumerated().map { index, slide in
                HelpSlide(
                    id: "\(id)-slide-\(index + 1)",
                    imageName: slide.imageName,
                    description: slide.description
                )
            }
        )
    }
}
