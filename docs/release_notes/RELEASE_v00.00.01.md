# RELEASE v00.00.01

Release date: 2026-05-27
Phase: IOS_EDITOR_RELEASE_PREP_v00_00_01
Base branch: `main`
Immediately previous release: `v00.00.00`
Release app version: `00.00.01`
Document version: `00.00.01-ios`
TestFlight build number: `1`

## Summary

v00.00.01 is the first broad iPad/iPhone editor checkpoint that turns the early
subtitle editor skeleton into a touch-first editing surface with desktop-like
timeline rules, mobile save behavior, richer video metadata, and the first
working Voice subtitle flows.

This release keeps the file-based SRT workflow central, but it now includes the
completed UX priority backlog, keyboard-free frame jump, direct-save and
numbered Save As behavior, staged `.aissproj` editable-track support, Apple
Speech planning and monetization boundaries, placeholder-to-speech Voice input,
and the current `WebRTC VAD (BSD)` live capture path that inserts only
gap-safe subtitle rows.

## Changes Since v00.00.00

- Completed the touch-widget and timeline UX hardening backlog.
  - Pinch zoom is slower, smoother, and anchored on the current playhead.
  - Global canvas, subtitle focus, and playhead navigation now stay in sync.
  - Trackpad focus updates can move the playhead to the selected subtitle start.
  - Popup routing, merge previews, silence inline arrows, and selected/moving
    playhead colors were tightened for touch editing.
- Improved long-video navigation without proxy media.
  - Visible-only timeline rendering and scrub coalescing reduce drag cost.
  - Expanded preview seek cadence uses lighter 12/8/6fps behavior while zoomed.
  - The player preview can use a display-only 720p hint without changing source
    files or export quality.
- Expanded player inspection and frame-first navigation.
  - `Video Info` now shows container, codec, bitrate, audio, pixel format,
    chroma, color primaries, transfer, YCbCr, and HDR details when available.
  - `Go to Frame` now uses an in-panel numeric pad, live preview, `OK`, and
    rollback-on-cancel instead of a system keyboard field.
- Tightened editor state and save behavior.
  - Unsaved timing rows turn fluorescent pink, unsaved text rows turn
    fluorescent yellow, and saving resets the baseline.
  - Footer `Undo`/`Redo` buttons were removed in favor of the existing
    two-finger undo and three-finger redo gestures.
  - `Save` now opens a summary panel with changed-subtitle counts and offers
    `Save` and `Save As`, while outside tap handles cancel/dismiss.
  - `Save As` auto-suggests incrementing names such as `sample_00.srt`.
- Added layout and style polish for touch editing.
  - The editor/player/ruler corner now has a compact gray resize handle that
    arms fluorescent pink before drag and returns to gray on release.
  - Subtitle editor text entry now uses single-tap select and double-tap edit
    intent, with centered inline editing text and an always-visible scrollbar.
  - Style controls now include font selection, 1pt text-size steps, text-width
    Auto background, manual background width, and owner-default values.
- Added staged desktop-project and metadata support.
  - The app can load desktop `.aissproj` metadata and edit the `final.srt`
    track while preserving STT1/STT2 reference tracks.
  - `Video Info` and save/export flows now carry the extra file-state context
    needed for file-backed mobile editing.
- Fixed Apple Speech planning and current monetization boundaries.
  - Auto-caption beta remains hidden in the current build for both Free and
    Remove Ads.
  - Future auto-caption is documented as a separate `Pro` feature instead of a
    Remove Ads entitlement.
- Added the first end-to-end Voice subtitle creation flow.
  - `Voice` can create a temporary `Voice input pending` segment inside a gap.
  - Selecting that placeholder and invoking `Voice` again opens a live speech
    panel that fills the same timing with on-device Apple Speech.
  - `Voice Capture` can record microphone audio, detect spoken regions, and
    insert only overlap-safe generated subtitle rows.
- Replaced the first live detector with a standalone BSD WebRTC-family backend.
  - `Core/Speech/ThirdParty/libfvad/` is vendored with `AUTHORS`, `LICENSE`,
    and `PATENTS`.
  - `VoiceInputWebRTCVADBridge.h/.c` and `VoiceInputWebRTCVAD.swift` now drive
    the current `WebRTC VAD (BSD)` detector path.
  - The existing VAD-to-subtitle mapper seam and automation event names stayed
    stable through the backend swap.

## Code Review Notes

- Release review focused on the highest-risk ownership surfaces:
  - touch timeline/editor interaction rules
  - direct-save and numbered Save As file ownership
  - Voice placeholder, speech, and live VAD insertion seams
  - release and handoff documents matching the real worktree
- The main release blocker found during review was documentation drift, not a
  new runtime regression.
  - `RELEASE_v00.00.01.md` and `README.md` were behind the current worktree and
    still described an earlier UX-only checkpoint.
  - They have been synced so the release narrative, current feature list, and
    latest verification no longer under-report Voice, save, metadata, and
    monetization work already present in the app.
- App Store/TestFlight submission and remote push are still environment-gated.
  - Phase 10 developer-account work is not complete in the repo queue.
  - This workspace currently has no configured git remote, so push is a later
    environment step even after the local release review is clean.

## Verification

Completed verification for the current release worktree:

- Version and whitespace validation
  - `Scripts/validate_version.sh`
  - `git diff --check`
  - Result: `Version OK: 00.00.01` and diff whitespace check passed
- Current live VAD backend validation
  - `xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorTests/VoiceInputLiveVADCaptureTests -only-testing:iPadSubtitleEditorTests/VoiceInputVADSegmentMapperTests -only-testing:iPadSubtitleEditorTests/ContentViewModelTests -only-testing:iPadSubtitleEditorTests/HelpContentTests -only-testing:iPadSubtitleEditorTests/AppUIStringsTests`
  - Result: `TEST SUCCEEDED`; `126 tests in 5 suites`
  - Log: `Reports/Logs/test-voice-webrtc-vad-focused.log`
- Current live VAD UI smoke
  - `xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:iPadSubtitleEditorUITests/iPadSubtitleEditorUITests/testVoiceLiveVADPanelAppliesMockDetectedSegments`
  - Result: `TEST SUCCEEDED`; `1 UI test`
  - Log: `Reports/Logs/ui-test-voice-webrtc-vad-single.log`
- Current live VAD snapshot
  - `FORCE_VOICE_LIVE_VAD_PANEL=1 DISABLE_PLAYER_FOR_SNAPSHOT=0 SNAPSHOT_PATH=Reports/Snapshots/latest_voice_live_vad_panel.png APP_SNAPSHOT_PATH=Reports/Snapshots/latest_voice_live_vad_panel_app.png SNAPSHOT_DELAY=3 Scripts/capture_simulator_snapshot.sh`
  - Result: snapshot refreshed with `WebRTC VAD (BSD)` label
  - Artifacts:
    - `Reports/Snapshots/latest_voice_live_vad_panel_app.png`
    - `Reports/Logs/snapshot-voice-webrtc-vad-panel.log`
- Detailed earlier-batch evidence kept for the same release worktree
  - `test_result.md` records the earlier focused validation for:
    - save summary and numbered Save As
    - expanded `Video Info` and keyboard-free `Go to Frame`
    - Apple Speech monetization policy
    - Voice boundary placeholder creation
    - Voice placeholder speech fill
    - VAD segment to subtitle mapping
  - `Reports/Morning/new_chat_handoff_2026-05-27.md` keeps the latest queue,
    snapshot, and artifact routing summary.

## Remaining Risk

- Phase 10 App Store readiness items are still open in `ACTION_ITEMS.md`,
  starting with `Apple Developer Program 유료 계정 활성화 확인`.
- No git remote is configured in this workspace, so a local commit can be made
  but `git push` cannot succeed until the remote is configured.
- Existing Swift actor-isolation warnings and iOS future-orientation warnings
  remain non-blocking and were not reopened in this release-prep slice.
- Connected iPad install was not rerun for this release-review follow-up. The
  freshest proof for the current live VAD backend is focused tests, UI smoke,
  and refreshed simulator snapshot.
