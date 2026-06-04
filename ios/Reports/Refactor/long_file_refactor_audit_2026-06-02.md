# Long File Refactor Audit - 2026-06-02

## Scope
- This is prep only. Do not start long-file refactors until the current `ACTION_ITEMS.md` queue is complete or explicitly paused by the user.
- UI layout, gesture behavior, timeline behavior, visible copy, and export semantics must not change during the refactor phase.
- Refactor proof must use focused tests first, then generic iOS build, then physical-device install/proof when available.

## Current Queue Blockers
- Premium cross-device purchase/restore proof cannot be completed without available iPad/iPhone devices and explicit user approval for delete/reinstall plus purchase/restore prompts.
- Top-banner live Free/Premium proof cannot be completed while both physical devices are `unavailable`; local policy and build proof are done, but live serving/no-fill evidence still needs fresh device logs.
- Latest read-only preflight passed local tooling and verifier regression, but it is not StoreKit entitlement proof.

## Files Over 1500 Lines
- `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift`: 8336 lines.
- `iPadSubtitleEditor/UI/Editor/VideoTimelinePanels.swift`: 5918 lines.
- `iPadSubtitleEditor/UI/Editor/EditorCanvasView.swift`: 2683 lines.
- `iPadSubtitleEditor/UI/Editor/SubtitleStylePanelView.swift`: 2042 lines.
- `iPadSubtitleEditor/UI/Editor/SharedEditorViews.swift`: 2035 lines.
- `iPadSubtitleEditor/Core/Utilities/AppUIStrings.swift`: 1748 lines.

## Safest No-UX Extraction Order
- `AppUIStrings.swift`: split string groups into domain files first because it is low-risk if names and values stay identical. Guard with `AppUIStringsTests`, `AppUILocalizationTests`, Help tests, and `rg` for removed identifiers.
- `SharedEditorViews.swift`: extract popup/panel-only views into small files, starting with import repair, speaker save, autosave recovery, and voice input panels. Keep initializers and accessibility identifiers byte-for-byte equivalent where possible.
- `SubtitleStylePanelView.swift`: separate pure style preview helpers, color selector helpers, avatar library overlay, and custom font import handling. Do not alter tab order, menu labels, picker behavior, or premium gating.
- `VideoTimelinePanels.swift`: split by existing view boundaries only: video player/info/jump popup, waveform panel, subtitle segments panel, ruler view, drag preview clock, and segment track subviews. Do not touch gesture policy, frame math, or track drawing semantics in the first pass.
- `EditorCanvasView.swift`: extract static overlay/sheet/popup composition after the above panel files are stable. This file is layout-sensitive, so refactor last among UI files.
- `ContentViewModel.swift`: defer until owner-specific state can be split behind narrow services. Good seams are import/load, SRT save/export, premium/ad flow, voice input, autosave, subtitle editing, timeline drag/session state, and FCPXML. This is the highest-risk file and should be broken up only with focused tests around each seam.

## Optimization Prep Notes
- Do not combine behavior changes with extraction. First pass should only reduce file size and improve ownership.
- Memory/performance work should follow instrumentation evidence: playback RSS/CPU logs, export memory profile, waveform cache behavior, and save/export timing.
- Candidate low-risk optimization audits after refactor: waveform cache lifetime, subtitle timeline visible block calculation, repeated style measurement, export overlay image allocation, and autosave debounce/write coalescing.

## Minimum Refactor Proof Set
- `git diff --check` on touched files.
- Focused tests for each extracted domain before broad builds.
- `xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'generic/platform=iOS' build-for-testing CODE_SIGNING_ALLOWED=NO`.
- Physical iPad install and smoke proof once the iPad is available.
