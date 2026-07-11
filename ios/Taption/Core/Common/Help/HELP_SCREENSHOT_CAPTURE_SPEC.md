# Help Screenshot Capture Spec (for Dex)

Turnkey checklist for capturing the illustrative screenshots that the in-app Help
shows for each topic. Every feature-topic slide already carries a stable
`imageName` in `HelpContent.swift`; this doc maps each name to the exact screen and
UI state to reproduce, and to the imageset you add under `Assets.xcassets`.

Owner directive (KO): "도움말에 필요한 화면을 덱스한테 정확하게 캡쳐해달라고 한 다음 도움말을
설명하기 위한 화면으로 전부 추가해줘" — capture these screens precisely, then they
become the explanatory images for every Help topic.

---

## 0. How the Help consumes these images (read first)

- Names live in `ios/Taption/Core/Common/Help/HelpContent.swift` only. They are
  **language-independent** — one screenshot illustrates the slide in every
  language. Do **not** duplicate per language.
- The renderer (`HelpScreenView.swift`) shows the image **only when the asset
  actually exists**. The gate is `UIImage(named:)` inside
  `HelpScreenView.resolvedSlideImageName(for:assetExists:)`:
  - asset present  → image card (rounded corners, aspect-fit, subtle border,
    caption below, `accessibilityLabel` from the slide text);
  - asset absent   → the slide falls back to the text-only gradient card, i.e.
    **exactly today's look**. No broken box, no layout jump.
- Therefore you can add imagesets **one at a time, in any order**. Each PNG you
  drop in lights up its slide; the rest stay text-only until you get to them.
- No `project.pbxproj` edit is needed — `Assets.xcassets` is a
  file-system-synchronized resource; new `*.imageset` folders are picked up
  automatically.

## 1. Where each image goes

For an `imageName` of `help_getting_started_open_file`, create:

```
ios/Taption/Assets.xcassets/help_getting_started_open_file.imageset/
  Contents.json
  help_getting_started_open_file@2x.png      (and optionally @3x)
```

`Contents.json` (universal, @2x/@3x — recommended):

```json
{
  "images" : [
    { "idiom" : "universal", "scale" : "1x" },
    { "idiom" : "universal", "filename" : "help_getting_started_open_file@2x.png", "scale" : "2x" },
    { "idiom" : "universal", "filename" : "help_getting_started_open_file@3x.png", "scale" : "3x" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
```

Single-scale is also fine — put one PNG at `"scale" : "2x"` and omit the 1x/3x
rows (leave those entries without a `filename`, or drop them).

CRITICAL: never list a `filename` whose PNG is not actually in the folder — an
imageset that references a missing file fails the asset compile. An imageset with
an **empty** `"images": []` array is safe (compiles, returns nil) if you want a
placeholder folder, but the simplest path is: only create the folder when you have
the PNG.

## 2. Global capture setup

- **Device / orientation:** iPad, **landscape**, in the editor. (No slide here is
  portrait-specific.) Use a device or the simulator at a clean 2x/3x scale.
- **Load a representative project first** (most shots need it): open a real video
  **with audio** plus a handful of subtitles so the waveform, segments, and
  colors are visible. A 20–60s clip with 4–8 cues is ideal.
- **Useful launch flags** (`ProcessInfo` env; set in the scheme or the beta
  runner). Each is an accelerator — the manual UI path in the tables also works:
  - `AISS_FORCE_HELP_SCREEN=1` — open the Help screen straight away (only needed
    if you also want to shoot Help itself; not required for feature shots).
  - `AISS_FORCE_NLE_MULTICLIP_FIXTURE=1` — load a multi-clip timeline fixture
    (needed for Topic 4 clip/cut shots).
  - `AISS_NLE_CLIP_TRIM_HANDLES=1` — enables the clip trim handles (dark flag,
    default OFF) if you shoot the trim/length-adjust affordance.
  - Popup/panel forcers (bool, `=1`), parsed in
    `EditorCanvasDebugOverrides.swift`: `AISS_FORCE_SUBTITLE_STYLE_POPUP`,
    `AISS_FORCE_SUBTITLE_SPLIT_POPUP`, `AISS_FORCE_SUBTITLE_MERGE_POPUP`,
    `AISS_FORCE_NLE_CLIP_MERGE_POPUP`, `AISS_FORCE_VOICE_INPUT_PANEL`,
    `AISS_FORCE_VOICE_SPEECH_PANEL`, `AISS_FORCE_VOICE_LIVE_VAD_PANEL`,
    `AISS_FORCE_VIDEO_INFO_POPUP`, `AISS_FORCE_VIDEO_FRAME_JUMP_POPUP`,
    `AISS_FORCE_KEYBOARD_LAYOUT`, `AISS_FORCE_EDITOR_SETTINGS_POPUP`,
    `AISS_FORCE_SEGMENT_SELECTION_POPUP`, `AISS_FORCE_SILENCE_PLAYHEAD_ADD_POPUP`.
- **Framing:** crop tight to the feature the slide describes (see "must show").
  Landscape screenshots read best; keep the subject large. Consistent aspect
  ratio across a topic looks best but is not required (renderer aspect-fits).
- **Gesture shots:** where a slide describes a drag/swipe/long-press, capture the
  mid-gesture state (handle highlighted, ghost/overlay visible) rather than an
  idle frame, so the affordance is legible.

---

## 2.5 Automated capture — `HelpScreenshotScenarioRunner` (DEX-171)

The manual UI paths in the per-topic tables still work, but the turnkey path is
the scenario runner (`ios/Taption/test/HelpScreenshotScenarioRunner.swift`).
It is `#if DEBUG` + internal-channel gated (release never exposes it) and keyed
by the 36 stable `imageName`s.

**How Dex uses it (launch → wait → capture → crop → name):**

1. Launch the internal DEBUG build with `TAPTION_HELP_SHOT=<imageName>` **plus**
   the scenario's launch flags from the table below (all are existing,
   additive `AISS_FORCE_*` / preload seams — the runner does not invent new
   injection). `TAPTION_HELP_SHOT=all` stages nothing on screen but emits one
   `help_screenshot_scenario_ready` catalog row per shot so you can fetch the
   whole plan.
2. **Wait on the marker.** The runner stamps the root view's
   **accessibility identifier** `help.shot.ready.<imageName>` (crop region in the
   accessibility *value*) once the scene is staged, and emits an automation JSONL
   row `help_screenshot_scenario_ready` carrying `image_name`, `marker_id`,
   `crop_region`, `target_screen`, `launch_environment`,
   `launch_environment_satisfied`, `reachability`, and (when applicable)
   `follow_up_seam`. Wait on either the a11y id or the JSONL row.
3. **Capture**, then **crop** to `crop_region`, then save the PNG as
   `<imageName>@2x.png` per §1.
4. If `reachability` is `needs_follow_up_seam` / `partial_needs_follow_up_seam`,
   the base surface is captured but one detail of the slide still needs the
   named follow-up seam. **Do not** substitute an unrelated screen — capture the
   partial or defer until the seam lands.

**Runner invocation table** (marker id is always `help.shot.ready.<imageName>`):

| imageName | Extra launch flags (with `TAPTION_HELP_SHOT=<imageName>`) | Crop region | Reachability |
| --- | --- | --- | --- |
| help_getting_started_open_file | (none) | homeMenu | auto |
| help_getting_started_open_sources | (none) | homeMenu | auto |
| help_getting_started_waveform_loaded | `AISS_PRELOAD_LOCAL_FIXTURE=1 AISS_FORCE_SEEK_TO_FIRST_SUBTITLE=1` | timelineStrip | auto |
| help_getting_started_video_playback | fixture + `AISS_FORCE_VIDEO_PLAYBACK_TAP_OVERLAY=1` | videoPreview | auto |
| help_getting_started_resize_handle | fixture | videoPreview | auto |
| help_getting_started_media_info | fixture + `AISS_FORCE_VIDEO_INFO_POPUP=1` | centerPopup | auto |
| help_timeline_global_canvas | fixture + `AISS_FORCE_GLOBAL_CANVAS_OVERLAP=1` | topGlobalCanvas | auto |
| help_timeline_zoom_buttons | fixture | timelineStrip | auto |
| help_timeline_fit_presets | fixture | timelineStrip | auto |
| help_timeline_touch_zoom | fixture | timelineStrip | auto |
| help_timeline_frame_scrub | fixture | timelineStrip | **follow-up**: purple fine-scrub playhead seam (`AISS_FORCE_FINE_SCRUB_PLAYHEAD`) |
| help_timeline_nav_loop_buttons | fixture | bottomEditMenu | auto |
| help_subtitle_state_colors | fixture | timelineStrip | **follow-up**: 3-state color fixture seam (`AISS_FORCE_SUBTITLE_STATE_COLOR_FIXTURE`) |
| help_subtitle_edit_buttons | fixture | bottomEditMenu | auto |
| help_subtitle_resize_handles | fixture | timelineStrip | partial: arrows auto; neon move state seam (`AISS_FORCE_SUBTITLE_HANDLE_MOVE_HIGHLIGHT`) |
| help_subtitle_diamond_handle | fixture + `AISS_FORCE_SUBTITLE_MERGE_POPUP=1` | timelineStrip | auto |
| help_subtitle_playhead_split | fixture + `AISS_FORCE_SUBTITLE_SPLIT_POPUP=1` | centerPopup | auto |
| help_subtitle_floating_keyboard | fixture + `AISS_FORCE_KEYBOARD_LAYOUT=1` | floatingKeyboard | partial: keyboard auto; active move-button seam (`AISS_FORCE_KEYBOARD_MOVE_BUTTON_ACTIVE`) |
| help_subtitle_keyboard_shortcuts | fixture + `AISS_FORCE_KEYBOARD_NAVIGATION_OVERLAY_MODE=shortcuts` | fullScreen | auto |
| help_subtitle_undo_redo | fixture | bottomEditMenu | auto |
| help_clip_select_box | `AISS_PRELOAD_LOCAL_FIXTURE=1 AISS_FORCE_NLE_MULTICLIP_FIXTURE=1 AISS_FORCE_NLE_MULTICLIP_FIXTURE_FOCUS_SELECTED_MIDPOINT=1` | timelineStrip | auto |
| help_clip_split_merge | multiclip + `AISS_FORCE_NLE_CLIP_MERGE_POPUP=1` | centerPopup | auto |
| help_clip_delete_and_cut_analysis | multiclip | videoPreview | auto |
| help_clip_ruler_cut_pins | multiclip + `AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING=1 AISS_PLAYHEAD_CUT_BOUNDARY_ARROWS=1` | timelineStrip | partial: pins auto; mid-drag highlight seam (`AISS_FORCE_CUT_PIN_DRAG_HIGHLIGHT`) |
| help_clip_magnetic_snap | multiclip + `AISS_FORCE_SUBTITLE_SNAP_FEEDBACK=1 AISS_FORCE_SUBTITLE_SNAP_FEEDBACK_KIND=cut_boundary` | timelineStrip | auto |
| help_speech_stt_start | fixture + `AISS_FORCE_VOICE_SPEECH_PANEL=1` | rightPanel | auto |
| help_speech_recognition_progress | fixture + `AISS_FORCE_VOICE_SPEECH_PANEL=1` | bottomEditMenu | **follow-up**: live-progress pin seam (`AISS_FORCE_STT_PROGRESS_STATE`) |
| help_speech_model_storage | fixture + `AISS_FORCE_MODEL_STORAGE_FIXTURE=1 AISS_FORCE_EDITOR_SETTINGS_POPUP=1` | settingsPanel | auto |
| help_speech_video_analysis_tabs | fixture + `AISS_FORCE_VIDEO_ANALYSIS_POPUP=1` | centerPopup | partial: tabs auto; red VAD bands seam (`AISS_FORCE_VAD_RESULT_BANDS_FIXTURE`) |
| help_speech_cut_precision | fixture + `AISS_FORCE_VIDEO_ANALYSIS_POPUP=1` | centerPopup | auto |
| help_speech_vad_options | fixture + `AISS_FORCE_VIDEO_ANALYSIS_POPUP=1` | centerPopup | auto |
| help_style_text_tab | fixture + `AISS_FORCE_SUBTITLE_STYLE_POPUP=1` | centerPopup | auto |
| help_style_background_effect_tabs | fixture + `AISS_FORCE_SUBTITLE_STYLE_POPUP=1` | centerPopup | **follow-up**: style-popup tab pin seam (`AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB=background\|effect`) |
| help_style_save_srt | fixture | bottomEditMenu | **follow-up**: save-menu launch seam (`AISS_FORCE_SAVE_MENU`) |
| help_style_export_video | fixture + `AISS_FORCE_SUBTITLE_STYLE_POPUP=1` | centerPopup | **follow-up**: style-popup tab pin seam (`AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB=export`) |
| help_style_export_fcpxml | fixture + `AISS_FORCE_FCPXML_EXPORT=menu` | centerPopup | partial: verify `menu` mode surfaces options vs exporting |

`fixture` = `AISS_PRELOAD_LOCAL_FIXTURE=1 AISS_FORCE_SEEK_TO_FIRST_SUBTITLE=1`;
`multiclip` = `AISS_PRELOAD_LOCAL_FIXTURE=1 AISS_FORCE_NLE_MULTICLIP_FIXTURE=1`.
Both preload seams also require Dex to point the local fixture at real media:
`AISS_PRELOAD_VIDEO_PATH=<video>` (a 20–60s clip with audio) and, ideally,
`AISS_PRELOAD_SRT_PATH=<srt>` (4–8 cues). Supplying an owner-free fixture clip
keeps the whole flow deterministic and owner-free — the runner only forces the
UI state, it does not fabricate media.

**Reachability tally (honest):** 28 of 36 are fully launch-reproducible today;
8 still need a small additive follow-up force-state seam (the exact `AISS_FORCE_*`
flag is named per row and in the runner's `reachability` note). The 8 are:
frame_scrub, subtitle_state_colors, subtitle_resize_handles (neon move only),
subtitle_floating_keyboard (active button only), clip_ruler_cut_pins (drag
highlight only), speech_recognition_progress, speech_video_analysis_tabs (red
bands only), style_background_effect_tabs, style_save_srt, style_export_video,
style_export_fcpxml (needs verification). The registry (`scenarios`) is the
single source of truth; `HelpScreenshotScenarioRegistryTests` fails if a Help
image is added without a scenario.

---

## 2.6 Capture host usage — `capture_help_screenshots.sh` (DEX-176)

The Mac-side host that actually captures the shots is
`ios/Scripts/capture_help_screenshots.sh`, driving the
`HelpScreenshotCaptureUITests` XCUITest in the `TaptionUITests` target. It waits
on the real `help.shot.ready.<imageName>` accessibility marker (never a fixed
sleep), reads the crop region from the marker's accessibility value, crops,
validates, and writes staged PNGs. It **fails closed** (no PNG emitted) on marker
timeout, a blank / near-uniform frame, a zero-area or out-of-bounds crop, or a
duplicate-content (md5) capture.

Dex invocation (owner-free — supply a real fixture clip + SRT):

```
DEVICE_ID=<ipad-udid> \
ios/Scripts/capture_help_screenshots.sh --all-immediate \
  --video-path /path/to/owner_free_20_60s_with_audio.mp4 \
  --srt-path   /path/to/owner_free_4_8_cues.srt
```

- Single shot: `--image <imageName>` (any reachability; a follow-up scenario
  captures its base surface and is flagged).
- Dry-run (no device/Xcode): add `--print-commands` to print the resolved
  per-image command + launch-env contract as JSON.
- Staging-first: PNGs land in `ios/Reports/HelpScreenshots/staging/`
  (`--output-dir` to override). Each shot writes both `<imageName>.png` and a
  ready-to-move `<imageName>.imageset/` (Contents.json + `<imageName>@2x.png`).
  The script **never** writes into `Assets.xcassets`; Dex visually inspects, then
  copies the imageset folder into the catalog (per §1).

**28 / 8 split — honest count from the registry.** The host reads the
28-immediate vs follow-up split from a device-free mirror of the registry
(`ios/Scripts/lib/help_screenshot_registry.py`). Deriving strictly from the
registry's `reachability`, `--all-immediate` captures the **25**
`launch_reproducible` scenarios and **skips 11** follow-up-seam scenarios (logged
"follow-up seam pending", never placeholdered): the 6 `needs_follow_up_seam`
(`help_timeline_frame_scrub`, `help_subtitle_state_colors`,
`help_speech_recognition_progress`, `help_style_background_effect_tabs`,
`help_style_save_srt`, `help_style_export_video`) plus the 5
`partial_needs_follow_up_seam` (`help_subtitle_resize_handles`,
`help_subtitle_floating_keyboard`, `help_clip_ruler_cut_pins`,
`help_speech_video_analysis_tabs`, `help_style_export_fcpxml`). This supersedes
the older "28 / 8" headline in §2.5, which pre-dates the registry's current
partial/needs classification. When KPD lands a missing seam, flip that
scenario's `reachability` to `launchReproducible` in the registry (and the mirror)
and the same host captures it with no new orchestration.

---

## Topic 1 — 시작하기: 열고 재생하기 (Get Started: Open and Play)

| imageName | Screen + state to reproduce | Must clearly show |
| --- | --- | --- |
| `help_getting_started_open_file` | Home/open menu with the **File** open source. Optionally the Files picker with a matching video+subtitle pair in one folder. | The File open button; the idea that same-name video+subtitle auto-pair. |
| `help_getting_started_open_sources` | Same open menu emphasizing **Video** (Photos), **Project**, and subtitle-only open. | Video (Photos) + Project entries + subtitle-only option. |
| `help_getting_started_waveform_loaded` | Editor right after loading a video — waveform freshly drawn under the player. | The auto-drawn waveform + ruler + subtitle segments. |
| `help_getting_started_video_playback` | Video player area; tap to toggle play/pause (capture with the play or pause affordance visible). | The video preview and its tap-to-play/pause behavior. |
| `help_getting_started_resize_handle` | Video player showing the **L-shaped ("니은") handle** at the bottom-left corner. | The L-shaped resize handle in the bottom-left of the preview. |
| `help_getting_started_media_info` | Video info popup — tap the filename/format text at top-right. Force: `AISS_FORCE_VIDEO_INFO_POPUP=1`. | Detailed media info (resolution, format/규격). |

## Topic 2 — 타임라인 이동과 확대 (Navigate and Zoom the Timeline)

| imageName | Screen + state to reproduce | Must clearly show |
| --- | --- | --- |
| `help_timeline_global_canvas` | Top **global canvas** strip with subtitles present. | Purple (empty) vs blue (subtitle) regions spanning the whole clip. |
| `help_timeline_zoom_buttons` | Zoom panel with the **+ / −** buttons. | The plus/minus waveform zoom buttons. |
| `help_timeline_fit_presets` | The **triangle** (fit to 8s) and **square** (fit all) preset icons in the zoom area. | Both fit-preset icons, ideally labeled by context. |
| `help_timeline_touch_zoom` | Touch widget over the waveform, mid two-finger pinch/spread (or horizontal scrub). | The touch widget + pinch-to-zoom / scrub-to-scroll affordance. |
| `help_timeline_frame_scrub` | Long-press the touch widget so the **playhead turns purple** (fine frame-scrub mode). | The purple playhead in frame-precise scrub mode. |
| `help_timeline_nav_loop_buttons` | The **prev / next** subtitle buttons and the **loop** button beside the trackpad. | Prev/next + loop controls. |

## Topic 3 — 자막 편집과 단축키 (Edit Subtitles and Shortcuts)

| imageName | Screen + state to reproduce | Must clearly show |
| --- | --- | --- |
| `help_subtitle_state_colors` | Timeline with several subtitles in different states: one selected (blue), one with adjusted timing (red), one with edited text (yellow). | The three state colors side by side. |
| `help_subtitle_edit_buttons` | Bottom menu showing **Cap / Row / Del**, plus a segment with a tappable timestamp / double-tap-to-edit text. | Cap/Row/Del buttons and the timestamp + text edit entry points. |
| `help_subtitle_resize_handles` | A segment with the **arrow handles** on both sides; ideally a second frame where a long-pressed handle is **neon yellow** (move-without-resize). | Left/right arrow resize handles (+ the neon-yellow move state if possible). |
| `help_subtitle_diamond_handle` | The **diamond handle** between two adjacent subtitles. Optionally the merge/overwrite popup (`AISS_FORCE_SUBTITLE_MERGE_POPUP=1`). | The shared-boundary diamond handle between two cues. |
| `help_subtitle_playhead_split` | The **green playhead**, mid two-finger-down split; or the split popup (`AISS_FORCE_SUBTITLE_SPLIT_POPUP=1`). | The green playhead and the split-at-playhead affordance. |
| `help_subtitle_floating_keyboard` | The **floating keyboard** with its center **move button** (long-pressed → white/active). Force: `AISS_FORCE_KEYBOARD_LAYOUT=1`. | The floating keyboard + the white move/reposition button. |
| `help_subtitle_keyboard_shortcuts` | External-keyboard state: the keyboard navigation overlay / shortcut hints if surfaced, else a clean editor with an external keyboard attached. | The keyboard shortcut set (Space, F2, arrows, Control/Shift, Option/Alt, Tab). |
| `help_subtitle_undo_redo` | The **touch widget** where undo (two-finger tap) / redo (three-finger tap) happen. Capture the widget clearly; annotate the multi-finger tap if possible. | The touch widget as the undo/redo (and Control+Delete) surface. |

## Topic 4 — 클립과 컷 편집 (Edit Clips and Cuts)

Load `AISS_FORCE_NLE_MULTICLIP_FIXTURE=1` (multi-clip timeline) for all of these.

| imageName | Screen + state to reproduce | Must clearly show |
| --- | --- | --- |
| `help_clip_select_box` | A **clip box selected** (yellow border) on the timeline; the `<<` `>>` buttons turned **yellow**. | Yellow-bordered selected clip + yellow first/last-frame jump buttons. |
| `help_clip_split_merge` | Mid two-finger swipe-up over the clip area (split), or the clip merge popup (`AISS_FORCE_NLE_CLIP_MERGE_POPUP=1`); optionally a clip mid-reorder drag. | Split-at-playhead / merge / reorder affordance on clips. |
| `help_clip_delete_and_cut_analysis` | Video frame showing the **✕ delete-clip** button; optionally the Cut Analysis result splitting clips at detected boundaries. | The ✕ clip-delete button (and auto-split boundaries if shown). |
| `help_clip_ruler_cut_pins` | The **ruler** with **triangle cut-boundary pins**; ideally one mid-drag. | Triangle pins on the ruler marking cut boundaries. |
| `help_clip_magnetic_snap` | A playhead scrub or subtitle-boundary drag **snapping** to a cut boundary; or the Cut Analysis "자막 자동 스냅 (Subtitle Auto Snap)" toggle. | The magnetic snap to cut boundaries / the auto-snap toggle. |

## Topic 5 — 음성 인식과 영상 분석 (Speech Recognition and Video Analysis)

| imageName | Screen + state to reproduce | Must clearly show |
| --- | --- | --- |
| `help_speech_stt_start` | The **Auto Caption (STT)** panel: model picker + download + **Start**. | Model selection, download, and the Start button. |
| `help_speech_recognition_progress` | Recognition running — the **menu button is blue** with a progress indicator. | The blue in-progress menu button + progress readout. |
| `help_speech_model_storage` | **Settings › System › Recognition Model Storage** listing downloaded models and their sizes, with delete. | Per-model storage usage + delete-to-free-space control. |
| `help_speech_video_analysis_tabs` | **Video Analysis** panel with the **VAD** and **Cut Analysis** tabs; VAD result showing **red speech bands** on the waveform. | Both tabs + red VAD speech bands. |
| `help_speech_cut_precision` | The **Cut Analysis precision** control (−10 … +10). | The precision slider/stepper and its range. |
| `help_speech_vad_options` | VAD options: **"자동 컷 경계" (Auto Cut Boundaries)** and **"자막 자동 스냅" (Subtitle Auto Snap)** toggles. | Both VAD toggles. |

## Topic 6 — 스타일과 내보내기 (Style and Export)

| imageName | Screen + state to reproduce | Must clearly show |
| --- | --- | --- |
| `help_style_text_tab` | Caption panel **Text tab** (`AISS_FORCE_SUBTITLE_STYLE_POPUP=1`): font, size, alignment, line spacing, weight, color. | Font/size + alignment/spacing/weight/color controls. |
| `help_style_background_effect_tabs` | Caption panel **Background** tab (box visibility, color, opacity) and **Effect** tab (border, shadow). | Background box + effect (border/shadow) controls. |
| `help_style_save_srt` | The **Save** menu saving/sharing an **SRT**; note the plain-text vs speaker-color option in Settings. | The SRT save/share entry point. |
| `help_style_export_video` | Caption panel **Export** tab — subtitles-only video vs burn-in video (MP4/MOV). | The video export options. |
| `help_style_export_fcpxml` | The **FCPXML** menu: For iPad / For Mac + exclude-video mode. | The Final Cut export options. |

---

## 2.6 Follow-up force-state seams — implementation status (DEX-171/173/176)

The 8 follow-up seams named in the runner registry are being landed incrementally.
All seams route through `HelpScreenshotForceState` (DEBUG-oriented + internal-channel
gated) and are `#if DEBUG` at every call site, so release builds are provably inert.

**IMPLEMENTED (seam live — flip registry reachability to `launchReproducible`):**

| imageName | Flag | Forced state | View file |
| --- | --- | --- | --- |
| `help_timeline_frame_scrub` | `AISS_FORCE_FINE_SCRUB_PLAYHEAD=1` | Waveform playhead rendered statically in its `.moving` (purple, frame-precise) appearance. | `TimelinePlayheadView.swift` (`TimelineViewportPlayheadView`) |
| `help_style_background_effect_tabs` | `AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB=background` (or `effect`) | Style popup opens pre-selected on the Background / Effect tab. | `SubtitleStylePanelView.swift` |
| `help_style_export_video` | `AISS_FORCE_SUBTITLE_STYLE_POPUP_TAB=export` | Style popup opens pre-selected on the Export tab. | `SubtitleStylePanelView.swift` |

For the two style-tab shots the launch flag `AISS_FORCE_SUBTITLE_STYLE_POPUP=1`
(opens the popup) must still be set alongside the new `..._TAB=` pin.

**STILL DEFERRED (seam NOT yet landed — leave reachability as-is):** these live in
large / entangled / Metal-rendered surfaces where a minimal additive static force
was judged too risky to land blind (no local compiler), per the DEX-171 "stop and
report rather than ship a wrong/risky state" directive:

- `help_subtitle_state_colors` (`AISS_FORCE_SUBTITLE_STATE_COLOR_FIXTURE`) — the
  three state colors are Metal-rendered from per-segment edit state
  (`SegmentTimelineChromeStyleResolver`); seeding dirty states needs a data-model
  change.
- `help_subtitle_resize_handles` neon move (`AISS_FORCE_SUBTITLE_HANDLE_MOVE_HIGHLIGHT`).
- `help_subtitle_floating_keyboard` active button (`AISS_FORCE_KEYBOARD_MOVE_BUTTON_ACTIVE`).
- `help_clip_ruler_cut_pins` mid-drag highlight (`AISS_FORCE_CUT_PIN_DRAG_HIGHLIGHT`).
- `help_speech_recognition_progress` (`AISS_FORCE_STT_PROGRESS_STATE`) — needs
  pinning `ContentViewModel` whisper-recognition live state to a fixed fraction.
- `help_speech_video_analysis_tabs` red bands (`AISS_FORCE_VAD_RESULT_BANDS_FIXTURE`)
  — red speech bands render on the Metal waveform from completed analysis results.
- `help_style_save_srt` (`AISS_FORCE_SAVE_MENU`) — the SRT save entry is a SwiftUI
  `Menu` in the bottom bar and cannot be opened programmatically at launch without
  a UI refactor.
- `help_style_export_fcpxml` `menu` mode — `AISS_FORCE_FCPXML_EXPORT=menu` is
  currently unrecognized (`ContentViewModel+ForcedExports` logs `unsupported` and
  neither exports nor presents a menu); a menu-only presentation surface is a
  larger follow-up.

---

## Legal topics — NO screenshots

`Privacy Policy` (`help-privacy-policy`, 10 slides) and `Open Source Notices`
(`help-open-source-licenses`, 5 slides) are purely textual. Their slides keep
`imageName: nil` and render as text-only cards. **Do not** create imagesets for
them.

## Summary

- 36 feature-topic slides illustrated (Topic 1: 6, Topic 2: 6, Topic 3: 8,
  Topic 4: 5, Topic 5: 6, Topic 6: 5).
- 15 legal slides left `nil` (no image).
- Add imagesets incrementally; each missing one is safe and simply stays
  text-only until its PNG lands.
