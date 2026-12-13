import Foundation

enum AppStoreSubmissionMetadata {
    static let displayName = "FINALiER"
    static let bundleIdentifier = "com.taption.studio"
    static let sku = "taption-ios-001"
    static let publicReleaseDeviceFamily = "iPad"
    static let publicReleaseOrientation = "Landscape and portrait integrated edit mode"
    static let primaryCategory = "Photo & Video"
    static let ageRating = "4+"
    static let priceTier = "Paid upfront"
    static let inAppPurchase = "None for first public release"
    static let privacyLabel = "Data Not Collected"

    static let marketingURL = "https://bokkiyaw.com/finalier/"
    static let supportURL = "https://bokkiyaw.com/finalier/"
    static let privacyPolicyURL = "https://bokkiyaw.com/finalier/privacy/"
}

enum AppStoreMetadataLimits {
    static let appName = 30
    static let subtitle = 30
    static let promotionalText = 170
    static let keywords = 100
    static let description = 4000
}

enum AppStoreProductPageCopy {
    static let appName = AppStoreSubmissionMetadata.displayName
    static let subtitle = "Create and Edit Captions"
    static let promotionalText = "Edit SRT subtitles and create on-device Auto Caption drafts with a touch-first iPad timeline, video preview, waveform, split, merge, and snap tools."
    static let keywords = "subtitles,srt,caption,video editor,subtitle editor,timeline,waveform,iPad"

    static let description = """
FINALiER is a touch-first subtitle editor for creators who need to repair SRT timing quickly on iPad.

The first public release is for iPad. It includes an integrated edit mode that keeps the software keyboard, touchpad, player, waveform, and segment timeline in one editing surface.

Open a subtitle file, a video file, or a matching SRT and video pair. FINALiER keeps the subtitle editor, video preview, waveform, ruler, playhead, and segment timeline synced by frame so timing edits feel like a lightweight video editing tool.

Create automatic subtitle drafts with on-device Auto Caption. Media stays on the device. Recognition models download only when you choose one, and downloaded models can be removed in Settings when storage needs to be reclaimed.

Built for touch and Apple Pencil:
- Pan and pinch the timeline from a dedicated trackpad area.
- Drag arrows to trim start and end frames.
- Use diamond handles for connected subtitle boundaries.
- Snap subtitle edits to nearby segment edges.
- Split a subtitle from the playhead, then divide the original text in the popup.
- Merge subtitles or delete a covered subtitle with explicit proposal actions.
- Double-tap text when keyboard editing is needed.

The black neon interface is designed for long editing sessions, fast scanning, and precise frame-based corrections. Style controls let you preview subtitle text, border, shadow, and background settings before export. Save edited subtitles as SRT, or export a video with the subtitles burned in.

FINALiER's first public release is a paid upfront app with no ads and no in-app purchases. It contains no advertising and no ad tracking.

FINALiER keeps user-selected subtitle and video files on device unless the user shares or saves output through iOS.
"""

    static let reviewNotes = [
        "The current build is an on-device SRT subtitle editor for iPad.",
        "Open File accepts SRT, supported video files, matching same-basename SRT/video pairs, and .finalier project packages saved by FINALiER.",
        "Export saves edited SRT through the iOS document exporter and can also save a video with subtitles burned in, a transparent subtitle video, or a cut video to Photos or a folder the user chooses.",
        "First public release is a paid upfront app with no in-app purchases.",
        "On-device Auto Caption is included in the paid app; recognition models are downloaded only when the user chooses one; they are local ML resource files, not executable code, and are removable in Settings.",
        "Auto Caption and editing must not interrupt playback, dragging, playhead timing adjustment, text editing, or active rendering.",
        "The app does not upload user media, subtitle text, waveform data, or Auto Caption drafts. Diagnostics stay on the device unless the user chooses to send a problem report: a sanitized text report with app and device diagnostics only (no media or subtitle text), sent under a random report ID that is not linked to the user, or a file the user shares with the share sheet."
    ]

    /// One caption per store screenshot, in file order
    /// (`AppStoreScreenshotCaptureUITests`, `app-store-01` ... `06`). The
    /// first three show what the user gets (captions, style, export); the
    /// editing tools follow (owner, 2026-12-13, ASOCAP1213).
    static let screenshotCaptions = [
        "Turn speech into captions on your iPad.",
        "Style captions with fonts, colors, and outlines.",
        "Export a video with captions burned in, or save SRT.",
        "Fix timing frame by frame with touch.",
        "Put a background behind captions for easy reading.",
        "Work faster with keyboard shortcuts."
    ]

    /// Authored Korean for the Korean store page, same order as
    /// `screenshotCaptions`.
    static let screenshotCaptionsKorean = [
        "말소리를 아이패드에서 바로 자막으로",
        "글꼴, 색, 테두리로 자막 꾸미기",
        "자막 입힌 영상이나 SRT로 내보내기",
        "터치로 프레임 단위 싱크 조정",
        "배경을 깔아 더 잘 읽히는 자막",
        "키보드 단축키로 더 빠르게"
    ]
}
