# Project Plan: Playhead snapping, Trackpad inversion, Silence segment parity, Help snapshots/WebView update, and Settings/Admin Reset

## Architecture
- Target components:
  - Playhead visualization: `PlayheadVisualState.swift`, timeline views.
  - Trackpad interaction: `TimelineTrackpadView.swift`, `TimelineViewportState.swift` or related.
  - Silence segment drawing & interactions: `SubtitleTimelineRows.swift`, timeline panels, delete actions in `ContentViewModel+SubtitleEdit.swift` / `ContentViewModel+SubtitleMerge.swift`.
  - Help content: `HelpContent.swift`, Assets catalog `help_*.imageset`, `sync_notion_help.py` script, `HelpTopicDetailView.swift`.
  - Settings & Admin Reset: `EditorSettingsPopupView+Release.swift`, `EditorInterfaceSettings.swift`, `ContentViewModel.swift` (initialization).
  - Editing Dismiss: `TimelineTrackpadGesturePolicy.swift`, `EditorCanvasView+Keyboard.swift`, `EditorCanvasView.swift` (TouchDismissDetectionView).
- Requirements mapping:
  - Playhead Snap: Track when snapping occurs, update the line color of the playhead.
  - Trackpad Inversion: Ensure playhead fine-tuning mode respects the `invertsTrackpadDirection` setting.
  - Silence Segment: Support selecting/drawing silence segments, dragging their boundaries, and deleting them (merging silence segments).
  - Help Snapshots: Set unnecessary images to nil in `HelpContent.swift`, clean assets, and recapture remaining images.
  - Help WebView: Add `notionPageURL: String?` to `HelpTopic`, update `sync_notion_help.py`, and implement `WKWebView` in `HelpTopicDetailView` with fallback.
  - Settings/Admin Reset: Move locale setting, change default voice locale to nil, reset admin modes on startup.
  - Editing Dismiss: Dismiss text editing on tapping outside.

## Milestones
| # | Name | Scope | Dependencies | Status |
|---|------|-------|-------------|--------|
| 1 | Exploration & Baseline | Explore codebase, identify key files/logic, run baseline tests | None | DONE |
| 2 | Playhead Snap Red Line | Implement playhead snapping red line color (R1) | M1 | DONE |
| 3 | Trackpad Inversion | Fix trackpad inversion in fine-tuning mode (R2) | M1 | DONE |
| 4 | Silence Segment UI/UX | Render borders, enable selection/dragging for gap segments (R3) | M1 | DONE |
| 5 | Silence Segment Deletion | Implement delete/merge action for silence segments (R3) | M4 | DONE |
| 6 | Help WebView & Snapshots | Help WebView, `sync_notion_help.py`, clean assets, update descriptions (R5, R7) | M1 | DONE |
| 7 | Settings & Admin Reset | Move locale settings, reset admin mode on launch, default locale is nil (R6) | M1 | DONE |
| 8 | Subtitle Editor Touch Dismiss | TouchDismissDetectionView, touchpad/video widget dismiss policies | M1 | DONE |
| 9 | Testing & Verification | Run unit tests and perform final verification | M2-M8 | DONE |
| 10 | Gap Presentation Policy Fix | Fix supportsDirectBoundaryEditing and showsBoundaryArrows for gap segments | M9 | DONE |

## Interface Contracts
- Playhead Snap: Playhead views must receive a boolean flag or state indicating if they are currently snapped.
- Trackpad Inversion: Fine-tuning mode in UIKit touch surface must receive and apply the `invertsTrackpadDirection` setting.
- Silence Segments: Render/interaction properties should treat gap segments (where `isGap == true`) with layout and interactions similar to non-gap segments.
- Delete Action: When `delete` is called on a gap segment, merge it with adjacent gap segments.
- Help WebView: `HelpTopic` model has `notionPageURL: String?`. `sync_notion_help.py` handles Notion URL mapping. `HelpTopicDetailView` shows `WKWebView`.
- Admin Reset: `AppEnvironment.adminModeOverride` reset to `nil` and `ProductManager` / `MonetizationManager` reset on app start.
- Subtitle Editor Dismiss: Tapping outside editor dismisses keyboard/editing state via TouchDismissDetectionView or policy consumption.


