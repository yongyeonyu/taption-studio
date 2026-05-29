# Long File Ownership Map

Generated: 2026-05-25

Purpose: keep large Swift/UI files visible before they become hard to maintain.
This mirrors the desktop app's ownership map but uses the mobile app's current
UI / UX / Core split.

## Guardrails

- Keep runtime Swift files below 1500 lines.
- Split files by ownership before broad feature additions.
- Do not change UI/UX behavior just to reduce line count.
- Do not move Core parsing, formatting, or frame math into SwiftUI view files.
- Any behavior-preserving split must keep build, unit tests, and relevant snapshots passing.

## Current Long Owners

Measured with Swift, Objective-C, shell scripts, app tests, and UI tests included.

| File | Lines | Ownership |
| --- | ---: | --- |
| `iPadSubtitleEditor/UI/Editor/VideoTimelinePanels.swift` | 1078 | Video player panel, waveform panel, subtitle segment track, segment tools, diamond/arrow handles. First split candidate. |
| `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift` | 974 | Editor state, file load, playback, subtitle mutation, undo/redo, export, automation logging. Move pure UX/Core rules out as they grow. |
| `iPadSubtitleEditorTests/UI/ContentViewModelTests.swift` | 411 | ViewModel behavior tests. Split by feature once test navigation becomes slow. |
| `iPadSubtitleEditor/UI/Editor/SubtitleEditorPanelView.swift` | 352 | Top subtitle editor list and inline text editing. Keep parser/export logic out. |
| `iPadSubtitleEditor/UI/Editor/EditorCanvasView.swift` | 269 | Widget layout host and keyboard focus routing. Avoid adding edit rules here. |
| `iPadSubtitleEditor/UI/Editor/TimelineViewportCanvas.swift` | 242 | Timeline viewport layout, playhead overlay, scrub mapping. |
| `iPadSubtitleEditor/UX/Editor/TimelineViewportState.swift` | 241 | Manual pan, playback follow, natural center lock, fit behavior. |
| `iPadSubtitleEditor/UI/Editor/SharedEditorViews.swift` | 221 | Shared buttons, borders, bottom menu, keyboard edit bar. |
| `iPadSubtitleEditor/Core/Utilities/AppUIStrings.swift` | 186 | English user-visible string registry and string coverage tests. |
| `iPadSubtitleEditorUITests/iPadSubtitleEditorUITests.swift` | 165 | UI smoke tests and fixture launch helpers. |

## Split Candidates

### `VideoTimelinePanels.swift`

Potential split:

- `VideoPlayerPanelView.swift`
- `WaveformPanelView.swift`
- `SubtitleSegmentsPanelView.swift`
- `SegmentTimelineBlockView.swift`
- `TimelineHandleViews.swift`
- `DetailedWaveformView.swift`

Guard tests:

- `iPadSubtitleEditorTests/UX/TimelineViewportLayoutTests.swift`
- `iPadSubtitleEditorTests/UX/TimelineZoomStateTests.swift`
- `iPadSubtitleEditorTests/UI/ContentViewModelTests.swift`
- Simulator snapshot with loaded SRT/video.

### `ContentViewModel.swift`

Potential split:

- File import / pairing orchestration.
- Playback commands and time observer ownership.
- Subtitle edit mutations and undo registration.
- Export flow.
- Fixture preload and automation logging helpers.

Guard tests:

- `iPadSubtitleEditorTests/UI/ContentViewModelTests.swift`
- `iPadSubtitleEditorTests/Core/PairedFileResolverTests.swift`
- `iPadSubtitleEditorTests/Core/SRTExportTests.swift`
- Snapshot preload flow.

## Verification Command

```bash
find iPadSubtitleEditor iPadSubtitleEditorTests iPadSubtitleEditorUITests Scripts -type f \( -name '*.swift' -o -name '*.m' -o -name '*.h' -o -name '*.sh' \) -print0 | xargs -0 wc -l | sort -nr | head -30
```

## Maintenance Rule

Update this file whenever a file crosses a new ownership threshold, when a large
file is split, or when a new long-file exception is intentionally accepted.
