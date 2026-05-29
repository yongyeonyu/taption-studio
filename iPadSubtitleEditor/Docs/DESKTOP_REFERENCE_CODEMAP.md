# Desktop AI Subtitle Studio Reference Codemap

## Purpose
- Use this map before porting desktop subtitle-editor behavior into the iPad app.
- Desktop source of truth: `/Users/u_mo_c/Downloads/ai_subtitle_studio`
- Mobile target repo: `/Users/u_mo_c/Documents/ipad Subtitle Editor/iPadSubtitleEditor`
- Scope: SRT parser, subtitle list, player controls, timeline, and project model.

## Porting Rules
- Keep iPad user-facing text in English.
- Preserve Core / UX / UI separation when translating desktop Python/PyQt behavior to Swift/SwiftUI.
- Do not copy Python UI code directly into iOS. Port data rules and interaction contracts into native Swift types.
- Exclude desktop-only sidebar, queue, server-status, and macOS window/menu behavior unless a later action item explicitly adds it.
- Use `Config/local_test_fixtures.env` and `Scripts/check_local_fixtures.sh` whenever the mapped behavior touches real SRT/video import, player state, or editor display.

## Current Mobile Owners
| Area | Mobile owner | Notes |
| --- | --- | --- |
| SRT parsing | `iPadSubtitleEditor/Core/SRT/SRTParser.swift` | Core-only parser and text normalization. |
| Segment model | `iPadSubtitleEditor/Core/Models/SubtitleSegment.swift` | Keep timing/text fields stable before editor mutations. |
| File pairing | `iPadSubtitleEditor/Core/Files/PairedFileResolver.swift` | Basename match for SRT + video. |
| Editor state | `iPadSubtitleEditor/UI/Editor/ContentViewModel.swift` | View model bridge for loaded files and display state. |
| Subtitle list UI | `iPadSubtitleEditor/UI/Editor/SubtitleEditorPanelView.swift` | SwiftUI panel; keep Core parsing outside this view. |
| Player/timeline UI | `iPadSubtitleEditor/UI/Editor/VideoTimelinePanels.swift` | Lightweight 2D display and minimum player controls. |
| Help content | `iPadSubtitleEditor/Core/Help/HelpContent.swift` | Structured topic/section source of truth, modeled after desktop Help tabs. |
| Monetization policy | `Docs/MONETIZATION_AND_HELP_POLICY.md` | No runtime ads/purchases in this codemap slice. |

## SRT Parser
Desktop references:
- `core/srt_parser.py`: main direct SRT parser. Reads `utf-8-sig`, `utf-8`, `cp949`, and `euc-kr`; accepts comma or dot milliseconds; preserves multiline subtitle text after timestamp rows; strips Whisper control tokens.
- `core/project/project_srt.py`: project-facing SRT conversion and `strip_whisper_control_tokens`.
- `core/engine/srt_writer.py`: save/export rules, frame-grid normalization when FPS is known, duplicate suppression, speaker-color SRT output.

Mobile mapping:
- Keep parsing in `Core/SRT/SRTParser.swift`.
- Keep display/edit text cleanup policy in `Core/Subtitles/SubtitleTextPolicy.swift`.
- Keep formatter/export work under `Core/SRT/`, not in a SwiftUI view. `SRTFormatter.swift` now owns the Swift-side save-format shape.
- Preserve Korean fixtures and multiline speaker cues in tests.

Verification handles:
- `iPadSubtitleEditorTests/Core/SRTParserTests.swift`
- `Scripts/check_local_fixtures.sh`
- `Reports/LocalFixtures/latest.md`

## Subtitle List
Desktop references:
- `ui/editor/ux/subtitle_text_edit.py`: `SubtitleBlockData` stores speaker, start/end, gap, STT, quality, and live-preview metadata attached to editor lines.
- `ui/editor/editor_segments_runtime_cache.py`: builds subtitle memory cache for fast editor/timeline refresh.
- `ui/editor/editor_segments_text_ops.py`: updates text and timeline segment copies together.
- `ui/editor/editor_project_open_native.py`: opens direct SRT/project segments into the editor shell while preserving SRT timing/text and restoring project-only metadata.

Mobile mapping:
- Keep the display list in `UI/Editor/SubtitleEditorPanelView.swift`.
- Keep editable segment state in a UX/ViewModel layer before adding row editing.
- Do not let SwiftUI rows parse SRT files or infer project metadata directly.
- When `.aissproj` support starts, preserve `final.srt` as the editable track and keep `stt1.srt` / `stt2.srt` as reference tracks unless a later item changes that rule.

Verification handles:
- `iPadSubtitleEditorTests/UI/ContentViewModelTests.swift`
- Future Phase 1 UI test for subtitle rows.

## Player Controls
Desktop references:
- `ui/editor/video_player_widget.py`: player state, frame rate, current/total time, source metadata, subtitle context cache.
- `ui/editor/video_player_transport.py`: transport controls, seek, pause/play state, time-label updates.
- `ui/editor/ux/editor_video_controls.py`: editor-level `toggle_play`, `load_video`, deferred media probe, timeline FPS update, waveform load, and initial seek behavior.
- `ui/editor/video_player_subtitles.py`: subtitle lookup for the current video time.
- `core/runtime/multi_process.py`: desktop runtime monitor shape for CPU, process CPU, RSS, free memory, and pressure stage snapshots.
- `native/macos/AIStudioNative/Sources/AIStudioCore/MemoryPressure.swift`: Swift/Mach memory snapshot reference for process RSS, virtual memory, available memory, and pressure stage.

Mobile mapping:
- Keep AVPlayer state in Core/Media or UX before expanding the SwiftUI player.
- Minimum Phase 1 controls remain: play/pause, seek zero, current/total time, filename.
- Playback performance logging stays diagnostic-only: iOS samples Mach process CPU/RSS at a low interval during playback and writes JSONL events instead of rendering a desktop runtime monitor panel.
- Do not add desktop-only review menus, scan-cut controls, or sidebar-driven state in the first player port.

Verification handles:
- `iPadSubtitleEditorTests/Core/VideoPresentationStateTests.swift`
- Phase 1 UI test for `button.player.play_pause`, `button.player.seek_zero`, `label.player.time`, and `label.video.filename`.

## Timeline
Desktop references:
- `ui/timeline/timeline_widget.py`: signals for segment click, drag, frame stepping, smart split, edit lock, playhead, waveform, and subtitle magnet.
- `ui/timeline/timeline_waveform.py`: desktop `WaveformWorker(QThread)`/`MultiClipWaveformWorker` pattern for non-blocking waveform extraction, cancellation, cache load/save, and partial multiclip updates.
- `ui/timeline/timeline_paint.py`: draws ruler, waveform background, midline, and subtitle segments even when `_waveform` is `None`; mobile fallback follows this by keeping frame editing available without audio peaks.
- `ui/timeline/timeline_canvas.py`: subtitle visual rectangle and canvas-level interaction bridge.
- `ui/timeline/timeline_scenegraph.py`: FPS-anchored vector subtitle primitives for efficient drawing.
- `native/macos/AIStudioNative/Sources/AIStudioCore/TimelineColumns.swift`: low-resolution waveform column contract for pixel width, height, and speech flags.
- `native/macos/AIStudioNative/Sources/AIStudioMacUI/NativeTimelineView.swift`: native 2D waveform rect drawing from cached columns.
- `core/engine/subtitle_waveform.py`: Python/native facade for building waveform columns before painting.
- `ui/editor/ux/timeline_input.py`: mouse/keyboard input contracts.
- `ui/editor/ux/timeline_subtitle_segment_editing.py`: resize, inline edit, and timeline segment editing rules.
- `ui/editor/ux/editor_timeline_video.py`: click-to-seek, preview seek, resize-view preservation, and video/timeline coordination.

Mobile mapping:
- Use lightweight 2D SwiftUI/Canvas drawing only.
- Keep gesture rules in `UX/Editor/` or `UX/Gestures/`, not inside timeline drawing views.
- Anchor timeline math to FPS/frame helpers once editing begins; avoid accumulating floating-point drift in drag/resize behavior.
- Defer desktop STT preview lanes and advanced quality overlays until the mobile editor has basic segment movement and split/merge.

Verification handles:
- Future UX unit tests for drag/resize/split math.
- Future UI tests for `panel.timeline`, `panel.waveform`, and `panel.subtitle_track`.

## Project Model
Desktop references:
- `core/project/project_format.py`: current project schema, video header, primary FPS, total duration, timeline timebase, and runtime hydration.
- `core/project/project_context.py`: project media and editor context accessors.
- `core/project/project_assets.py`: project asset path resolution.
- `core/project/project_io.py`: project load/save entry points.
- `core/project/project_assets.py::externalize_project_text_assets(..., rewrite_stt_reference_tracks=False)`: manual-save rule that rewrites `final.srt` and preserves existing STT reference assets.
- `ui/editor/editor_project_open_native.py`: direct SRT sidecar lookup, `.aissproj` match, metadata merge, and editor restoration path.
- `projects/*.assets/subtitles/final.srt`, `stt1.srt`, `stt2.srt`: actual desktop output layout examples.

Mobile mapping:
- Start minimal `.aissproj` support in `Core/Project/`; `iPadSubtitleEditor/Core/Project/AISSProjectReader.swift` reads desktop project JSON metadata and resolves project-relative text asset paths.
- `iPadSubtitleEditor/Core/Project/AISSProjectFieldMapping.swift` maps the reader output into mobile load-plan values while preserving desktop's clip-first FPS/timebase behavior.
- `iPadSubtitleEditor/Core/Project/AISSProjectEditableTrackLoader.swift` opens the mapped editable `final.srt`, parses it into the mobile editor track, and stores STT1/STT2 reference track snapshots separately from editable subtitles.
- `iPadSubtitleEditor/Core/Project/AISSProjectFinalTrackSaver.swift` writes only the editable `final.srt` file from mobile edits, matching desktop's `rewrite_stt_reference_tracks=False` preservation rule.
- Read `video`, `timeline`, `subtitles`, `asset_storage`, and `editor_state` first.
- Treat `final.srt` as the editable subtitle track.
- Preserve `stt1.srt` and `stt2.srt` as reference tracks in v1 mobile save; they are imported as read-only reference snapshots and must not be rewritten by a final-only save.
- Keep project reader/writer tests fixture-backed before exposing `Open Project` as a full edit path.

Verification handles:
- `iPadSubtitleEditorTests/Core/AISSProjectReaderTests.swift`.
- `Docs/AISSPROJ_DESKTOP_REOPEN_CHECKLIST.md`: desktop eager/lazy reopen, hot-open cache risk, manual app reopen, and STT reference preservation gate before Phase 6 compatibility completion.

## Help And Monetization Impact
- Desktop reference: `ui/help/help_content.py` keeps Help as structured tabs with summary, usage steps, examples, and shortcut/situation notes.
- Mobile mapping: `HelpContent.swift` keeps English topics with `summary`, `How To Use`, `Examples`, and `Notes` sections so the later Help UI can render the same source.
- Free/Pro Help content states that SRT save may use a short ad in the free plan, future video and subtitle+video output may use a 30-second rewarded ad, and `Remove Ads` removes those gates.
- No real ads, AdMob SDK, StoreKit product, signing, release, or push action is involved.
