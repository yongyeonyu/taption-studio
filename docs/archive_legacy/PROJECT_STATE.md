# Project State (Archived)

## Current purpose

This repo currently houses an iPad/iPhone subtitle editor called Taption.
Its documented goal is to port the core subtitle editing workflow of the
desktop AI Subtitle Studio into a touch-first iOS app for SRT-plus-video
editing.

Confirmed from the repo:

- the app is SwiftUI/Xcode based
- the main user flow centers on opening subtitle/video files, editing subtitle
  timing and text, previewing against video, and saving/exporting SRT
- the mobile app uses the desktop product as a behavioral reference, but it is
  not the desktop codebase itself

## Implemented areas

Visible in current docs, source layout, and release notes:

- app startup and a single-window editor shell
- file open for subtitles/video, including same-basename pairing
- subtitle editor list with text/timing editing, add/delete, and undo/redo
- footer `Settings` with persisted trackpad direction inversion, White Mode,
  and shared subtitle text scaling
- lightweight video player with frame/time controls
- waveform, ruler, subtitle segment track, global canvas, and touch gesture UX
- SRT parsing, formatting, export helpers, direct-save flows, and numbered
  `Save As`
- partial desktop `.aissproj` compatibility focused on reading project data and
  writing editable `final.srt`
- Help content, automation identifiers, JSONL diagnostics, and morning-report artifacts
- Remove Ads / monetization boundary docs, placeholder ad adapter, and StoreKit boundary
- Apple Speech planning plus current Voice placeholder/live speech/live VAD
  input flows
- live `WebRTC VAD (BSD)` microphone capture and VAD-to-subtitle mapping seams
- export feasibility helpers for future subtitle burn-in/video export work

## Current development direction

Based on `ACTION_ITEMS.md`, `Docs/MOBILE_RELEASE_ROADMAP.md`, and release notes:

- the short-term direction is back on the Phase 10 store-preparation blocker,
  with ad hoc UX/product hotfixes landing only when the owner explicitly
  redirects the run
- the current top unchecked queue item is now the Phase 10
  `Apple Developer Program` activation check
- the latest batch rechecked that export path from a fresh current-version archive and confirmed it is still externally blocked: `ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh` succeeds, but `ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh` still fails with `No Accounts` and missing profiles
- the just-completed subtitle-editor scrollbar batch replaced the old visual-only drag path with a touch-backed fluorescent-blue thumb that now drives the real subtitle list again
- the just-completed ad hoc silence-row batch added `Del` ahead of `Add Row` in subtitle-editor gap rows and now ripple-closes that silence span by shifting later subtitle timing earlier through `ContentViewModel.deleteSilenceSegment(_:)`
- the just-completed touch-widget batch replaced the old two-finger hold-to-lock playhead path with a one-finger `press-to-arm` flow: quick drags still pan subtitle segments, a short hold turns the playhead fluorescent purple, and the same finger then scrubs by frame while two-finger input stays pinch-only
- the just-completed ad hoc split-handle batch widened the subtitle-split start area so the full raised rectangular playhead handle now owns the downward split gesture instead of behaving like a center-only legacy hotspot
- the just-completed silence-playhead cancel hotfix now lets the inline previous/next arrows dismiss from any tap outside the subtitle-segments timeline panel, including player/editor/footer taps
- the just-completed touch-widget layout hotfix now uses a right control column: the zoom tools sit at the top, and a widened gray boxed special touch area with the centered play shortcut sits directly underneath it
- the just-completed diamond-visibility hotfix now requires the adjacent row to be a real subtitle instead of a silence gap before a boundary counts as attached, so diamonds only render on truly attached subtitle boundaries
- the just-completed silence-row relabel hotfix shortens the visible gap-row action copy to `Del / Add / Sub` while keeping the same delete/split/create behavior
- the just-completed keyboard handoff hotfix now keeps the software keyboard alive while floating `Up / Down` arrows move between subtitle-editor rows, so row-to-row text editing can continue without dropping out of edit mode
- the just-completed detached-arrow merge-growth hotfix now treats the first magnetic attach as a gap-close stop, keeps resize on the attached continuation drag, and grows a release-only `Merge / Overwrite / Delete` proposal across 2, 3, or more fully covered subtitles when the drag reaches farther outer boundaries
- the just-completed file-open hotfix removed the separate startup folder chooser again and restored the intended one-file import path: fresh Home launch stays on `Open File`, and selecting one subtitle or video file immediately auto-scans that file's folder for a same-basename companion when iOS grants sibling access while still silently reusing any real directory scope gained during import
- the just-completed blank-manual-add-row merge-policy hotfix keeps `Add Row` empty subtitles on the same segment drag/resize/merge-growth path as normal subtitles, but any merge proposal involving those blank manual rows now collapses to `Merge` only and defensively blocks overwrite/delete commit paths
- the just-completed subtitle-style popup hotfix now keeps one fixed panel frame across Text, Effect, and Background tabs by using a fixed popup size and a fixed tab-content viewport; the visible `Cancel` button is gone and outside-tap dismiss is now the only close path
- the just-completed settings-popup hotfix removes the visible `Done` button from `EditorSettingsPopupView`, leaving outside-tap dismiss as the only close path because those settings already apply live
- the just-completed save-summary hotfix removes the visible `Cancel` button from `panel.ad.export_gate`, leaving outside-tap dismiss as the only cancel path while preserving the existing `Save` and `Save As` export actions
- the just-completed subtitle-editor icon hotfix removes the legacy silence-row `+` button and the normal-row `x` delete icon, so subtitle editor rows now rely on the surviving text-button and popup actions instead of icon-only duplicates
- the just-completed timeline-segment touch hotfix splits touch-only selection from the settled tap playhead-sync path, so touching a subtitle segment immediately restores `selectedSubtitleID` even when `SpatialTapGesture` is flaky on direct touch input
- the just-completed split-handle relocation hotfix moves the horizontal editor/timeline handle to the bottom center of the video player while keeping the same top-vs-bottom resize behavior
- the just-completed top-row spacing hotfix now reserves a dedicated column for the left/right split handle, so the subtitle editor scrollbar stays entirely inside the editor frame and no longer overlaps the gray handle before the video player
- the just-completed `Go to Frame` hotfix removes the visible `Cancel` button from the popup and keeps dimmed-background tap as the only cancel/dismiss route while still restoring the original preview frame
- the just-completed `Video Info` metadata hotfix now reads tagged creation date, camera, and location metadata from `AVAsset` and surfaces them as `Recorded`, `Camera`, and `Location` rows before the existing probe details
- the just-completed timeline-duration hotfix now routes the global canvas, ruler, waveform panel, subtitle track, and trackpad through one longer-of-video/subtitle total-frame seam; subtitle-only tails stay visible after video end without fake waveform data, and video-only tails now append a trailing silence row
- the just-completed special-touch playback hotfix now treats the whole boxed special area under the zoom tools as one play/pause control instead of requiring taps near the centered icon
- the just-completed Taption branding apply batch moved the live app icon from the earlier exploration phase into the actual asset catalog, so the current home-screen/app-switcher identity is now the black rounded-square wordmark direction documented in `Docs/TAPTION_BRANDING.md`
- the just-completed global-canvas overlap batch now uses the same culprit-only ownership as the subtitle editor list, so only true conflicting subtitle segments glow fluorescent red on the lower subtitle lane while covered clean rows stay normal
- the just-completed ruler batch now separates upper second marks from lower frame ticks through a shared `TimelineRulerTickPolicy`, and both the main ruler and fallback ruler share the same frame-to-screen mapping seam as playhead movement
- the just-completed narrow-player status batch keeps the filename visible even when the video player shrinks by trimming the metadata line first and then switching to compact/truncated filename-only states through `VideoSourceStatusDisplayPolicy`
- the just-completed selected-row readability batch moved active subtitle editor emphasis away from text recoloring: selected rows now keep white readable content and use outer selection chrome instead
- the just-completed video-widget dismiss batch now consumes the first player touch while subtitle-editor text editing is active, ends the edit, dismisses the keyboard, and lets the next touch resume normal player behavior
- the just-completed keyboard-navigation batch now shows a movable white cross-navigation overlay outside the keyboard while subtitle-editor or timeline inline text editing is active; subtitle-editor mode enables row up/down traversal, while timeline mode keeps up/down gray-disabled and still allows left/right cursor motion
- the just-completed Voice menu clarity batch made the footer `Voice` surface
  always tappable in the editor and added route guidance for `Voice Input`,
  `Voice Segment`, and `Live VAD`
- the current open queue has moved past the UX priority list and back to the externally blocked Phase 10 release-prep items
- the medium-term roadmap continues from the current SRT-first editor plus
  Voice workflows toward broader Apple Speech auto-caption and later export
  readiness
- export/video burn-in work exists as feasibility and design surface, not as a
  clearly finished primary shipping flow

Roughcut/PHASE2 note:

- `PHASE2` appears in `.aissproj` reader tests and compatibility docs, but no
  standalone mobile roughcut module is visible in this repo
- treat roughcut/PHASE2 as a compatibility concept, not a confirmed user-facing
  mobile feature area

## Known constraints

- app-visible UI and Help strings must stay in English
- this repo expects one bounded action-item slice at a time
- future mobile behavior should be checked against the desktop reference before editing
- reports, logs, and snapshots are part of the normal workflow
- the current repo config has no Git remote, so release push steps are blocked
  until a remote destination is added or confirmed
- TestFlight/App Store upload is documented as future/preparation work, not the
  default validation path
- generated artifacts under `Reports/` are important for review but should not
  be treated as long-lived source files

## Must not break

High-signal areas to protect in future work:

- SRT open/edit/save round trip
- same-basename SRT/video pairing
- frame-locked sync between player time, waveform, and subtitle segment timeline
- subtitle editor row editing, split/merge/move interactions, and undo history
- Voice placeholder creation, live speech fill, and live `WebRTC VAD (BSD)`
  capture-to-subtitle insertion
- Help content and automation identifiers when behavior changes
- `.aissproj` editable `final.srt` handling and STT reference-track preservation
- version consistency between `AppVersion.current` and Xcode `MARKETING_VERSION`
- the documented rule that UI strings remain English even when developer docs are Korean

## Version/release notes

- current version baseline is `00.00.01`
- version format is desktop-style `XX.XX.XX`
- release notes currently visible: `RELEASE_v00.00.00.md` and `RELEASE_v00.00.01.md`
- version policy is documented in `iPadSubtitleEditor/Docs/VERSIONING.md`
- `iPadSubtitleEditor/Scripts/validate_version.sh` is the main consistency check

## Open action items

Top visible open items in `iPadSubtitleEditor/ACTION_ITEMS.md`:

- (Apple Developer Program activation is complete. Next is App Store Connect app creation and TestFlight setup.)

## Unverified assumptions

- no Python/PyQt application entrypoints are visible in this repo; any prompt
  assuming a desktop Python app conflicts with the current repo layout
- no dedicated OpenAI or generic LLM provider layer is visible in the current
  mobile codebase
- Whisper is mentioned only as something explicitly excluded from v1; there is
  no confirmed local Whisper pipeline here
- VAD is now visible in `Core/Speech/` as the current live Voice detector path,
  but broader automatic subtitle segmentation outside the Voice flow is not
  separately confirmed here
- some feature status is inferred from file names, roadmap docs, and release
  notes rather than from end-to-end runtime proof in this documentation task
