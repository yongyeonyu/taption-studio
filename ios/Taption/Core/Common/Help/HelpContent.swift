import Foundation

struct HelpSection: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let items: [String]
}

struct HelpTopic: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let summary: String
    let imageName: String?
    let sections: [HelpSection]

    init(id: String, title: String, summary: String, imageName: String? = nil, sections: [HelpSection]) {
        self.id = id
        self.title = title
        self.summary = summary
        self.imageName = imageName
        self.sections = sections
    }
}

enum HelpContent {
    static var versionLabel: String { AppVersion.bundleReleaseTag }

    static let topics: [HelpTopic] = [
        topic(
            id: "help-timing",
            title: "1. Basic Timing & Navigation",
            summary: "Use the waveform, ruler, and playhead to scrub, and drag arrow/diamond boundaries with magnetic snapping to adjust subtitle lengths.",
            imageName: "help_timing",
            howTo: [
                "Drag the waveform or ruler to scrub the playhead by frame.",
                "Use the dotted main trackpad area: drag with one finger to pan the timeline, and double tap to edit text.",
                "Drag a detached segment arrow to resize a single subtitle; it magnet-snaps to neighbor boundaries and glows fluorescent pink.",
                "Drag a diamond on an already attached boundary to slide both touching subtitles together without changing total duration.",
                "Tap the playback touch area (solid gray box) on the right side under the zoom tools for a quick playback toggle."
            ],
            examples: [
                "Drag the end arrow to close a silence gap without shifting following subtitles.",
                "Drag a diamond to slide the boundary between two touching subtitles."
            ],
            notes: [
                "Snapping boundaries turn fluorescent pink, and active drags turn fluorescent green.",
                "All movement is frame-quantized; frame rates like 30 or 60 fps determine the tick grid."
            ]
        ),
        topic(
            id: "help-split",
            title: "2. Split Subtitles",
            summary: "Divide silence rows or split a subtitle segment from the playhead and slice its text at the edit character.",
            imageName: "help_split",
            howTo: [
                "Move the playhead to the target frame where the split should occur.",
                "Drag the raised green playhead handle downward into the segment track to trigger Split Subtitle.",
                "In the Split popup, use the arrow buttons to position the text cursor at the slice point, then confirm.",
                "Drag the playhead handle downward on a silence gap to show inline split arrows and choose which side to keep."
            ],
            examples: [
                "Position the playhead at a spoken pause, drag the handle down, and slice the text to create two rows.",
                "Split a long silence gap in half by dragging the playhead handle down over the silence."
            ],
            notes: [
                "The split frame is clamped to prevent creating subtitles shorter than the minimum duration.",
                "Normal segment dragging is disabled; splitting must be performed via the playhead handle."
            ]
        ),
        topic(
            id: "help-merge",
            title: "3. Merge Subtitles",
            summary: "Merge adjacent subtitles or delete covered subtitles using arrow overlaps or segment long-press selection.",
            imageName: "help_merge",
            howTo: [
                "Drag a segment arrow until it overlaps an adjacent subtitle, then release to open the Merge/Overwrite/Delete popup.",
                "Long-press a segment, drag left or right to extend a red selection range, and release to open the Merge/Overwrite/Delete popup.",
                "Choose Merge to join texts in timeline order and combine their times.",
                "Choose Overwrite to replace the covered subtitle text entirely with the dragged one."
            ],
            examples: [
                "Merge two short sentences when they should display on a single screen.",
                "Overwrite a small incorrect subtitle row with a wider corrected one."
            ],
            notes: [
                "If a blank manual Add Row subtitle is involved, the popup reduces to Merge only.",
                "Tapping outside the proposal popup cancels the action and restores the original timing."
            ]
        ),
        topic(
            id: "help-voice",
            title: "4. Voice & Script",
            summary: "Use speech-to-text dictation, step-by-step script narration, or Live VAD capture to insert subtitles naturally.",
            imageName: "help_voice",
            howTo: [
                "Voice STT: Select a segment marked 'Voice input pending', tap Voice from the footer, and speak to transcribe.",
                "Script Narration: Switch to Script mode to get narration controls (Left, Right, Restart, Record) to record line-by-line.",
                "Live VAD: Tap Live VAD, speak naturally, and stop to automatically build subtitle blocks from detected voice ranges."
            ],
            examples: [
                "Narration: Record a sentence, tap Stop, review the text, tap Right to proceed to the next segment.",
                "Live VAD: Capture a spoken phrase to auto-insert one or more timed rows into a silence gap."
            ],
            notes: [
                "Speech recognition and microphone permissions are requested only when starting a recording.",
                "Live VAD uses on-device WebRTC VAD detection and system speech engines for privacy."
            ]
        ),
        topic(
            id: "help-style",
            title: "5. Style & Export",
            summary: "Customize caption styling, choose export formats, and render subtitle-only or burnt-in subtitle videos.",
            imageName: "help_style",
            howTo: [
                "Tap Caption in the bottom bar to open the style panel, containing Text, Effect, and Background tabs.",
                "Adjust text sizes, fonts, borders, shadows, and opacity box background styles, then tap Apply.",
                "Tap Save in the footer to review a save summary of changed lines before updating the SRT.",
                "Choose Save As to write an auto-numbered copy of the SRT file via the iOS document sheet.",
                "In Caption -> Export, render subtitle-only videos at Match Video, HD, FHD, or UHD widths, or choose Video with Subtitles."
            ],
            examples: [
                "Apply a semi-transparent black background box with rounded corners to ensure legibility.",
                "Burn edited subtitles directly into the loaded video at source resolution for final delivery."
            ],
            notes: [
                "Free builds show a placeholder save ad, while Premium removes ads and unlocks UHD export + burnt-in video export.",
                "Autosave runs in the background to save temporary backup SRTs, offering recovery upon reopening."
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
        imageName: String? = nil,
        howTo: [String],
        examples: [String],
        notes: [String]
    ) -> HelpTopic {
        HelpTopic(
            id: id,
            title: title,
            summary: summary,
            imageName: imageName,
            sections: [
                HelpSection(id: "\(id)-how-to", title: "How To Use", items: howTo),
                HelpSection(id: "\(id)-examples", title: "Examples", items: examples),
                HelpSection(id: "\(id)-notes", title: "Notes", items: notes)
            ]
        )
    }
}

