import Foundation

enum AppStoreSubmissionMetadata {
    static let displayName = "taption editor"
    static let bundleIdentifier = "com.taption.app"
    static let sku = "taption-ios-001"
    static let publicReleaseDeviceFamily = "iPad"
    static let publicReleaseOrientation = "Landscape and portrait integrated edit mode"
    static let primaryCategory = "Photo & Video"
    static let ageRating = "4+"
    static let priceTier = "Paid upfront"
    static let inAppPurchase = "None for first public release"
    static let privacyLabel = "Data Not Collected"

    static let marketingURL = "https://github.com/yongyeonyu/taption-support"
    static let supportURL = "https://github.com/yongyeonyu/taption-support"
    static let privacyPolicyURL = "https://amenable-pizza-5d4.notion.site/Privacy-Policy-37b046cfee7f8115bc65c4121bb11aaf"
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
    static let keywords = "subtitles,srt,caption,video editor,subtitle editor,timeline,waveform,iPad,auto caption"

    static let description = """
taption is a touch-first subtitle editor for creators who need to repair SRT timing quickly on iPad.

The first public release is optimized for iPad landscape and includes a portrait integrated edit mode that keeps the software keyboard, touchpad, player, waveform, and segment timeline in one editing surface.

Open a subtitle file, a video file, or a matching SRT and video pair. taption keeps the subtitle editor, video preview, waveform, ruler, playhead, and segment timeline synced by frame so timing edits feel like a lightweight video editing tool.

Create automatic subtitle drafts with on-device Auto Caption. Media stays on the device, model resources are static app-container files, and model files can be removed from the Auto Caption menu when storage needs to be reclaimed.

Built for touch and Apple Pencil:
- Pan and pinch the timeline from a dedicated trackpad area.
- Drag arrows to trim start and end frames.
- Use diamond handles for connected subtitle boundaries.
- Snap subtitle edits to nearby segment edges.
- Split a subtitle from the playhead, then divide the original text in the popup.
- Merge subtitles or delete a covered subtitle with explicit proposal actions.
- Double-tap text when keyboard editing is needed.

The black neon interface is designed for long editing sessions, fast scanning, and precise frame-based corrections. Style controls let you preview subtitle text, border, shadow, and background settings before export.

taption's first public release is a paid upfront app with no ads and no in-app purchases. It contains no advertising and no ad tracking.

taption keeps user-selected subtitle and video files on device unless the user shares or saves output through iOS.
"""

    static let reviewNotes = [
        "The current build is an on-device SRT subtitle editor for iPad. Public release scope is iPad only, landscape plus portrait integrated edit mode.",
        "Open File accepts SRT, supported video files, matching same-basename SRT/video pairs, and staged desktop .aissproj editable final.srt tracks.",
        "Current user-visible export saves edited SRT through the iOS document exporter.",
        "First public release is a paid upfront app with no in-app purchases.",
        "The app contains no advertising: it integrates no advertising SDK, shows no ads, and does no ad tracking (no banner, interstitial, rewarded, export-gate, ATT, or ad-consent surfaces exist in the build).",
        "On-device Auto Caption is included in the paid app; model resources are static, checksum-oriented local ML resource files, not executable code, and are removable from the Auto Caption menu.",
        "Auto Caption and editing must not interrupt playback, dragging, playhead timing adjustment, text editing, or active rendering.",
        "The app does not upload user media, subtitle text, waveform data, Auto Caption drafts, or local diagnostics in the current build."
    ]

    static let screenshotCaptions = [
        "Edit SRT subtitles on a frame-based timeline.",
        "Trim segments with arrows, diamonds, snap points, and trackpad zoom.",
        "Pull the playhead down to align the nearest subtitle timing edge.",
        "Keep video preview, waveform, editor, and playhead in sync.",
        "Style subtitle overlays with touch-friendly controls.",
        "Open matching subtitle and video files together."
    ]
}
