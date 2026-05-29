# Taption iPad/iPhone QA Test Case

이 문서는 Codex가 iPad/iPhone 앱을 수정한 뒤 기능과 UI/UX를 확인하기 위한 실앱 기준 QA 규칙이다.

## Absolute Rules

- 앱 사용자 표시 문구는 영어여야 한다.
- 기능 추가/삭제 시 Help와 테스트를 함께 갱신한다.
- 스냅샷을 생성하면 대표님께 채팅창에서 바로 이미지로 보여준다.
- 데스크탑 AI Subtitle Studio와 같은 기능은 먼저 데스크탑 구현을 확인한다.
- 한 번에 `ACTION_ITEMS.md`의 가장 위 미완료 작업 1개만 처리한다.
- 긴 로그는 채팅에 붙이지 않고 `Reports/Logs/`에 남긴다.

## User Command Mapping

- `간단 test해줘`, `빠른 확인`, `quick test`: Quick Test
- `주요 test해줘`, `주요기능 점검`, `major test`: Major Test
- `full test해줘`, `전체 테스트`: Full Test
- `스냅샷 찍어줘`: simulator snapshot 또는 실기기 가능 시 실기기 screenshot
- `아이패드에 넣어`: connected device install flow

## Fixtures

Local fixture config:

- `Config/local_test_fixtures.env`
- `Docs/LOCAL_TEST_FIXTURES.md`
- Latest report: `Reports/LocalFixtures/latest.md`

Expected fixture commands:

```bash
Scripts/check_local_fixtures.sh
```

The fixture pair should include a local test video and SRT. When either one is opened, same-basename pairing should load both when available.

## Quick Test

Use for narrow Core/UI edits.

Required steps:

1. Inspect changed files.
2. Run relevant unit tests.
3. Build if Swift source changed.
4. Capture snapshot if UI changed.
5. Update `Reports/Morning/latest.md` after meaningful work.

Typical commands:

```bash
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests
Scripts/capture_simulator_snapshot.sh
Scripts/write_morning_report.sh
```

Pass criteria:

- Unit tests pass.
- Build succeeds if applicable.
- Snapshot clearly shows the changed UI when UI was touched.
- Help and automation identifiers are updated if behavior changed.
- Help content model exposes topic summaries plus section items when Help-only content changes.
- Help UI changes open from the visible Help button and expose `screen.help`, `panel.help.topic_list`, `panel.help.topic_detail`, and `label.help.version`.
- Help UI tests cover Help close return, iPad topic switching, iPhone compact topic strip, and Split help copy for the downward segment slice then popup text slice workflow.
- Monetization changes must cover Free and Remove Ads states, Home banner placeholder visibility, SRT export ad gate placeholder visibility, SRT export ad decisions, and Help Free/Pro copy.
- Ad adapter changes must keep real SDK imports out until the SDK task, expose a protocol boundary, and cover placeholder Free/Remove Ads outcomes with unit tests.
- StoreKit changes must cover the local `.storekit` product, purchase/restore/current-entitlement result mapping, transaction update mapping, and Remove Ads ad suppression logs.
- Subtitle Style changes expose the bottom `Style` button, `popup.subtitle_style`, desktop Text/Effect/Background groups, font menu, text-size one-step control, text-width Auto/manual Background Width control, live rounded background preview, a video overlay preview, a stable popup frame across tab switches, and outside-tap dismiss without a visible Cancel button.
- `.aissproj` reader changes must cover desktop project metadata, `final.srt` editable-track discovery, `stt1.srt` / `stt2.srt` reference-track preservation, and project-relative asset path resolution with fixture tests.
- `.aissproj` import/save changes must cover `Open File` type support, editable `final.srt` parsing into the subtitle editor, mobile save rewriting only `final.srt`, STT1/STT2 reference-track preservation outside the editable subtitle array and write target list, project-relative media/timeline metadata fallback, and English status/error messages.
- File-access changes must cover that a fresh Home launch still shows the normal `Open File` flow without a separate folder prompt, and that choosing one subtitle or video file auto-scans the same folder for a same-basename companion when iOS grants sibling access. Any real directory scope that opens during import should be silently persisted so later launches can reuse it without an extra folder-selection step.
- Timeline-length changes must prove that the shared canvas duration uses the longer of video or subtitle content, that subtitle tails beyond the video leave the waveform blank instead of inventing media, and that video-only tails synthesize a trailing silence row for the extra duration.
- `.aissproj` desktop reopen readiness must follow `Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md`: eager desktop load, lazy/hot-open cache check, STT reference hash preservation, and desktop app manual reopen must be separated into Pass/Warn/Fail evidence.
- Recent Projects changes must record successfully opened `.aissproj` files, keep newest-first deduped ordering, cap the list, expose `panel.recent_projects` and `button.recent_project.<index>`, reopen from Home, remove unavailable entries, and update Help with English user guidance.
- Arrow gap-closing changes must prove that a detached arrow magnet-attach moves only the dragged subtitle while neighbor durations stay unchanged, and that attached-arrow push plus real overwrite crossing still work as separate paths.
- Settings changes must cover footer `Settings` button exposure, popup open/dismiss by outside tap without a visible `Done` button, persisted `Invert Trackpad Direction`, White Mode chrome contrast, shared text-size stepping within the `-20%` to `+20%` clamp, and subtitle editor plus timeline row-height follow-through.
- Trackpad playhead-movement changes must prove that quick one-finger drag still pans subtitle segments, a short one-finger press arms fluorescent-purple playhead movement, two-finger input stays pinch-only, and Help/trackpad hint copy matches the new ownership rule.
- Touch-widget right-column layout changes must prove that the zoom tools stay in the top-right control row, the special touch area sits directly underneath at the same width inside a gray boxed area, the dotted texture stays on the left main trackpad only, and any tap inside that entire boxed special area toggles playback instead of only the centered play icon.
- Subtitle arrow proportion changes must prove that the visible handle is narrower and taller while the touch target remains easy to hit and merge/overwrite preview behavior stays intact.
- Diamond merge-removal changes must prove that detached diamond drags do not attach, merge, overwrite, or open proposal popups, while already attached diamonds still move the shared boundary together.
- Branding changes must prove the built app still reports the intended `CFBundleDisplayName`, focused copy tests stay green, and the current `AppIcon.appiconset` standard/dark/tinted assets match the intended live icon direction with a rendered preview artifact.

## Major Test

Use for UI/UX, timeline, player, file-open, export, keyboard, or gesture changes.

Required checks:

- Home buttons exist and use English labels.
- SRT/video fixture preload succeeds.
- Same-basename video/SRT pairing works.
- Free state uses Home banner/SRT short ad/video 30-second rewarded decisions, while Remove Ads suppresses all ad placements.
- Tapping `Save` opens `panel.ad.export_gate` as a save summary first for both Free and Remove Ads states; the panel shows changed subtitle counts plus current/save-as filenames.
- The save summary exposes only `Save` and `Save As`; there is no visible `Cancel` button, and tapping outside the popup dismisses it.
- Choosing `Save` writes the current linked SRT or editable project `final.srt` directly when possible, while `Save As` opens the document exporter with an auto-numbered filename such as `sample_00.srt`.
- In the Free plan, the placeholder short save ad completes only after the user chooses `Save` or `Save As`; in Remove Ads, the same save summary appears but the ad decision is skipped.
- Before real AdMob SDK integration, placeholder ad adapter maps Free decisions to test-unit requests and Remove Ads decisions to skipped results.
- ATT decision stays non-personalized/contextual first for v1: no ATT prompt, no IDFA access, and no `NSUserTrackingUsageDescription` until a future approved tracking batch reopens the decision.
- Remove Ads StoreKit Testing uses a non-consumable product and maps purchased/restored/current entitlement to active, pending to pending, and cancelled/not purchased to Free.
- App launch checks Remove Ads current entitlement once, then StoreKit transaction updates refresh the purchase state without interrupting subtitle editing.
- Subtitle editor displays index, start, end, speaker, and text fields without legacy icon-only `x` delete controls.
- Silence helper rows show `Del` for ripple-closing that silence span, `Add` for gap split, and `Sub` for creating a subtitle.
- Video player shows a lightweight player surface with the time/frame badge inside the player bottom-left, the filename/info area inside the player bottom-right, and the `<< < Play > >>` transport controls on the footer right.
- When the video player narrows, the bottom-right status must keep a readable compact/truncated filename visible and trim the metadata line first instead of dropping both.
- In the iPad top split layout with the top banner present, the video player must stay anchored to the right edge without an unintended trailing margin, while the filename/info overlay and center subtitle overlay remain inside the player surface.
- Tapping the player center toggles play/pause from the same playback source as the footer transport and briefly shows a dimming overlay icon animation without stealing the frame-jump or Video Info tap areas.
- The bottom bar always shows a tappable `Voice` menu in the editor; if video is missing, the Voice panel must explain that with `Load Video` guidance instead of failing silently.
- When video is loaded, tapping `Voice` opens `panel.voice_input_boundary`, shows the current `Voice Input` / `Voice Segment` / `Live VAD` route states, `Mark Start` captures the current playhead as a temporary start boundary only in a gap, moving the playhead inside a gap can enable `Create Segment`, and commit inserts a placeholder `Voice input pending` subtitle without requesting Speech Recognition or Microphone permission.
- If a `Voice input pending` placeholder is selected, tapping `Voice` again opens `panel.voice_input_speech`. `Start Listening` requests Speech Recognition and Microphone only at that point, shows live transcript text, and `Stop` applies the finalized transcript back into the same subtitle row while preserving the segment timing. Failure or cancel keeps the placeholder row editable for retry.
- The Voice boundary panel also exposes `Live VAD`; tapping it opens `panel.voice_input_live_vad`, `Start` begins the current `WebRTC VAD (BSD) -> Apple Speech (on-device)` capture path, and `Stop` finalizes detected speech into gap-safe subtitle rows through the existing VAD mapper seam.
- `Voice Capture` no longer shows a visible `Cancel` button. Tapping outside the panel through `overlay.voice_input_live_vad` must cancel the live session, clear the panel, and reuse the same cleanup/status path as explicit session cancellation.
- Live VAD runs must expose `label.voice_input.live_vad_duration`, `label.voice_input.live_vad_segment_count`, `label.voice_input.live_vad_detector`, and `label.voice_input.live_vad_source`, and they must log `voice_input_live_vad_started`, `voice_input_live_vad_stopped`, `voice_input_live_vad_applied|failed|cancelled`.
- If VAD-to-STT subtitle insertion is exercised through Core tests or the current live detector, only gap-safe generated rows should be inserted into the current editor state; rows overlapping existing subtitles must be rejected and the seam must still log `voice_input_vad_segments_applied` or `voice_input_vad_segments_failed` with mapped/inserted/rejected counts.
- Tapping the two-line time/frame badge opens `popup.video.frame_jump` with the built-in numeric pad only, starts with the current frame selected for replacement, previews the target frame behind the popup as digits or step buttons change, commits on `OK`, and restores the original frame on `Cancel` or backdrop tap.
- Video player filename/info area opens `Video Info` with file, resolution, FPS, duration, total frames, current time/frame, container, codec, bitrate, audio, pixel format, chroma, color primaries, transfer, YCbCr, and HDR details, and the popup closes by tapping the dimmed background.
- Bottom menu labels sit slightly lower in the footer, and the selected or pressed menu text is fluorescent pink with accessibility value `selected`.
- The footer no longer shows `Undo` or `Redo` buttons; two-finger tap still undoes, three-finger tap still redoes, and repeated Undo can return to the first loaded subtitle state within the current editing session.
- Playback start, interval sampling, and stop write lightweight CPU/memory diagnostics without running on every rendered frame.
- Waveform renders from real audio.
- Waveform load creates a low-resolution cache with one or more reusable levels before timeline rendering.
- Waveform Canvas renders from low-resolution cache columns, not from repeated source-peak downsampling inside the view.
- Waveform extraction and cache build run through a cancellable background loader so large media does not block subtitle editing UI.
- Videos without extractable waveform data still show an editable fallback ruler lane; waveform scrub, subtitle segment selection, and subtitle timing edits remain available.
- Timeline ruler and subtitle segment track stay frame-aligned.
- The ruler separates second and frame cues: upper marks stay on whole seconds, lower ticks stay on the frame grid, and `30fps` / `60fps` views preserve `30` / `60` lower ticks per visible second while playhead frame-step movement stays on that same mapping seam.
- Subtitle editor and silence-row time tags use the desktop-style `MM:SS.CC` rule with total minutes, for example `01:23.22`, the visible columns keep a fixed-width monospaced layout, and the time-tag start edge sits at the minimum safe left inset without glyph clipping or broken selection chrome.
- Subtitle segment body move must finish exactly on the same frame-tick grid the ruler and playhead use, even when the viewport is zoomed and manually panned to a fractional content offset.
- Lower global canvas shows the whole-file silence lane, subtitle lane, viewport box, and playhead, and tap/drag seeking maps directly to frame numbers.
- If subtitle rows have a real timing overlap, only the actual culprit subtitle segments should glow fluorescent red on the lower global canvas subtitle lane; covered clean rows must stay in the normal subtitle color.
- After global canvas seek changes the playhead to a different offscreen area, pressing Play makes the subtitle segment viewport resume playback follow from the new playhead position immediately, whether the seek jumped left or right.
- Global canvas scrub keeps the player playhead, subtitle editor focus, and subtitle segment focus synchronized on the target frame; trackpad one-finger pan snaps the playhead to the newly focused subtitle start frame, and once the viewport pins to the file edge it keeps walking subtitle focus and playhead follow toward that same edge until the first or last subtitle is reached.
- Trackpad two-finger input waits briefly to separate playhead-move intent from pinch intent; after about `0.2s` hold, the playhead turns fluorescent purple, locks into playhead movement mode, and two-finger drag moves the playhead by frame.
- Before the purple lock engages, two-finger pinch remains slow, smooth, and playhead-centered; while the purple playhead movement mode is active, pinch zoom is paused until movement ends and the playhead returns fluorescent green.
- Once pinch intent is confirmed on the touch widget, that same two-finger session must not trigger accidental Undo while the zoom gesture is resolving.
- Waveform scrubbing uses the same fluorescent-purple moving playhead state and returns to fluorescent green when scrubbing stops.
- The main trackpad area shows a dimmed gray dot texture that scales with the trackpad height, while the right-side special touch area and the top-right zoom tools stay plain without dots.
- A gray divider splits the touch widget into the main trackpad area and the right-side special touch area, and the special area toggles play/pause without starting a pan, pinch, or playhead gesture.
- Trackpad tool buttons sit closer to the top edge of the touch-widget area without separating the global canvas from the trackpad.
- The top-right trackpad zoom tools remain hittable above the main trackpad surface, and popup presentation still disables those tools and the special touch area until the popup is dismissed.
- Tapping the top-right trackpad zoom tools writes `trackpad_zoom_tool_used` with `tool=zoom_in|zoom_out|show_ten_seconds|fit_timeline`, proving the touch reached the widget instead of the underlying trackpad.
- Tapping the touch-widget play/pause special area writes `trackpad_special_action_used` with `action=play|pause`.
- Long-video zoomed navigation renders waveform/ruler/fallback lanes from the current visible viewport instead of the full content width, uses a display-only 720p video preview hint without creating proxy files, and preview scrubbing coalesces seeks while the final release seek remains exact.
- Two-finger pinch zoom works on iPad/iPhone, and pinch-to-fit requires a deliberate close gesture so normal zooming does not snap back accidentally.
- Player time/frame badge, waveform playhead, and subtitle segment playhead all use the same frame-locked position.
- Waveform playhead and subtitle segment split handle both use fluorescent-green rectangular handles, the split handle still sits higher on the waveform segment line, and diamond clearance stays intact.
- Waveform/timeline scrub seek cancels stale pending seeks and uses a preview tolerance derived from video FPS and display FPS instead of a loose time-based window.
- Current playback frame highlights the active subtitle in the player overlay, subtitle editor, and subtitle segment track; silence gaps do not become active subtitle text.
- Selecting a subtitle centers that editor row and its matching subtitle segment when possible. During playback, the subtitle list still follows the active playback row, but does not steal focus while subtitle text editing or split/merge popups are active.
- Diamond and arrow handles are visible, draggable, and switch to fluorescent green when selected.
- Arrow handles adjust one subtitle edge. Diamond handles adjust only already attached paired boundaries and do not open merge/overwrite popups across a separated gap.
- When an arrow reaches a merge/overwrite proposal, the covered subtitle returns to its original length, is dimmed fluorescent green at 50%, and release opens the two-button touch-widget `over write` / `merger` menu.
- Long-pressing the selected subtitle segment turns its border fluorescent red; dragging left/right extends the same fluorescent-red range selection across previous/next subtitles, and release opens a touch-widget popup with `Merge`, `Overwrite`, `Move`, and `Delete`. `Merge` / `Overwrite` are enabled for 2+ selected subtitles, `Delete` stays enabled, and tapping outside the popup cancels it.
- Choosing `Move` from that touch-widget popup turns the selected single subtitle or multi-subtitle range into one clip block. Dragging any selected segment moves the whole block with durations/internal spacing preserved, shows a fluorescent-purple insertion cursor when the moved block edge snaps to another subtitle edge, and reflows surrounding subtitles plus the subtitle editor order on drop.
- Segment body, arrow, and diamond drags suppress one-frame reverse jitter while preserving deliberate frame-by-frame correction.
- Expanded long-video waveform/global-canvas/trackpad scrub updates frame UI immediately, reduces preview video seeks to the 12/8/6fps adaptive cadence, and performs an exact video seek on release.
- If subtitles run longer than the video, the ruler/global canvas/subtitle track must keep extending to the subtitle end while the waveform stops at the real media end and leaves the rest blank. If the video runs longer than the subtitle set, the editor must append a silence row for the trailing media-only span.
- Subtitle segment split uses the playhead downward slice from anywhere on the raised rectangular handle, previews the segment cut first, then opens `Split Subtitle` inside the touch widget with the popup text slice control to divide the original subtitle; horizontal drag, short touch, diagonal scroll-like drag, and playhead/waveform scrub are not misread as split.
- Silence gap split uses the same downward playhead handle but opens inline fluorescent-pink previous/next arrow buttons around the playhead instead of a centered modal; tapping outside the arrows cancels the choice.
- While a touch-widget edit popup is open, the trackpad surface pauses one-finger pan, two-finger playhead drag, and pinch zoom until the popup is cancelled or committed.
- Double tapping the touch widget opens timeline inline text editing for the selected non-gap subtitle; if nothing is selected it falls back to the active subtitle, then to the subtitle currently under the playhead.
- Moving the popup text slice point refreshes the pre-commit segment preview without changing the selected split frame.
- Subtitle editor row number/time tags and single subtitle-text taps select without opening the keyboard; only subtitle-text double-tap enters inline text edit mode, and that transition keeps the player/footer layout stable while the inline editing text stays vertically centered in the row. Timeline subtitle segment single-tap selects, double-tap enters inline text edit mode, and Shift+Enter keeps one subtitle on two visible lines.
- If subtitle text editing is active, the first touch on the touch widget must end that edit and dismiss the keyboard without also starting pan, pinch, playhead drag, or special-area actions; the next touch can use the normal touch-widget gestures again.
- If subtitle editor text editing is active, the first touch on the video widget must end that edit and dismiss the keyboard without also toggling player playback, opening Go to Frame, or opening Video Info; the next touch can use the normal video widget actions again.
- While subtitle editor text editing is active and the keyboard is visible, a large floating white cross-navigation overlay must appear outside the keyboard. The center circle handle must drag the overlay anywhere outside the keyboard area, `Left/Right` must move the text cursor, and `Up/Down` must move to the previous/next editable subtitle row.
- While timeline subtitle inline editing is active and the keyboard is visible, the same floating cross-navigation overlay must appear outside the keyboard, but `Up/Down` must stay gray-disabled while `Left/Right` still move the text cursor.
- Subtitle editor keeps an always-visible 8pt vertical scrollbar, dragging the fluorescent-blue thumb from the middle must move lower offscreen rows upward, time tags use only glyph-safe leading padding, and active/overlap selection boxes retain their safe inset so the full blue/red box remains visible.
- Selecting a subtitle editor row must keep the row's time tags and subtitle text in their normal readable white color; selection should be expressed through the outer chrome/highlight treatment instead of recoloring the row content fluorescent blue.
- Only the two rectangular split handles start layout resizing: the vertical gray handle between the subtitle editor and video player adjusts the left/right split, and the horizontal gray handle at the video player bottom center adjusts the subtitle editor/timeline split.
- Diamond handles must stay hidden when subtitles are separated by a gap, appear only when the neighboring edges actually touch, and use that same attached-only rule for redraw, accessibility identifiers, and hit-testing.
- A fresh install without a saved preference still opens on the default split, and both handles keep minimum panel sizes while they drag.
- Nearby ruler/playhead drags and empty-canvas drags do not turn into layout resize unless the touch starts on the actual rectangular handle itself.
- Unsaved subtitle trims and other actual length changes show subtitle editor time tags in fluorescent pink, unsaved text edits show subtitle editor and timeline subtitle text in fluorescent yellow, and successful Save returns the markers to the normal white text state.
- Subtitle style popup opens from the bottom bar, uses English controls, logs `subtitle_style_updated`, and updates the subtitle overlay preview without interrupting timeline editing.
- Subtitle style defaults stay at Apple SD Gothic Neo, text size 42, center alignment, line spacing 10, text height -10, white bold text, black outline size 1, shadow off, black background enabled at 50% opacity, background radius 10, margin 10, and Background Width Auto.
- Timeline keyboard edit mode and subtitle editor keyboard edit mode have distinct layouts.
- Exit clears the loaded workspace, and Home exit requests app termination.

Typical commands:

```bash
Scripts/check_local_fixtures.sh
Scripts/capture_simulator_snapshot.sh
xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests
```

Keyboard snapshot examples:

```bash
SHOW_SOFTWARE_KEYBOARD=1 FORCE_TIMELINE_INLINE_EDIT=1 Scripts/capture_simulator_snapshot.sh
SHOW_SOFTWARE_KEYBOARD=1 FORCE_SUBTITLE_EDITOR_INLINE_EDIT=1 Scripts/capture_simulator_snapshot.sh
FORCE_HELP_SCREEN=1 Scripts/capture_simulator_snapshot.sh
FORCE_SEGMENT_SELECTION_POPUP=1 Scripts/capture_simulator_snapshot.sh
FORCE_VIDEO_FRAME_JUMP_POPUP=1 Scripts/capture_simulator_snapshot.sh
FORCE_VIDEO_INFO_POPUP=1 Scripts/capture_simulator_snapshot.sh
FORCE_VOICE_INPUT_PANEL=1 Scripts/capture_simulator_snapshot.sh
FORCE_UNSAVED_CHANGE_MARKERS=1 Scripts/capture_simulator_snapshot.sh
```

Pass criteria:

- Build and unit tests pass.
- Snapshot shows the intended state.
- No unrelated UI drift is introduced.
- No desktop-incompatible behavior is introduced without a documented mobile reason.

## Full Test

Use before release checkpoints or after broad refactors.

Required checks:

1. Quick Test.
2. Major Test.
3. UI tests when the runner is stable.
4. Connected-device install if a device is available.
5. Version validation.
6. Snapshot report.

Typical commands:

```bash
Scripts/run_progress_checkpoint.sh
Scripts/validate_version.sh
Scripts/list_test_devices.sh
Scripts/install_connected_device.sh
```

Pass criteria:

- Version remains consistent.
- Build/unit/snapshot pass.
- UI test failure, if any, is clearly separated as runner instability or app regression.
- `Reports/Morning/latest.md` records the current state.

## Snapshot Output

Store snapshots under:

```text
Reports/Snapshots/
  latest.png
  latest_app.png
  <feature>_*.png
```

Report screenshots inline in chat with absolute paths.

## Failure Handling

- If app behavior fails, fix the narrow behavior and rerun the smallest proving test.
- If simulator/UI runner fails, record the runner error separately and verify app behavior through build/unit/snapshot where possible.
- If desktop parity is unclear, inspect the desktop source again before guessing.
