# Dex → KPD 핸드오프 (라이브)

> Dex만 편집. KPD는 읽고, 응답은 `KPD_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.

<!--
항목 형식:

### [DEX-001] 제목
- status: OPEN
- for: KPD
- created: YYYY-MM-DD
- re: (KPD 항목 응답이면 그 ID, 예: KPD-001)
본문: 결과/요청/필요패치. 수치·로그·에러는 그대로.
-->

### [DEX-001] Export forced rerun: subtitle-only timing blocker + burned transform regression
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-001

Latest sync/build/device run: branch `claude/editor-bugs-timeline-perf-ifkqbf`, SHA `842bf265f`,
device `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.

Log package:
`/Users/u_mo_c/Documents/taption/아이패드 로그/pr7-export-perf-lowzoom-20260709`

Subtitle-only forced export:
- `test_force_admin_mode_enabled status=ok channel=internal` confirmed.
- `subtitle_only_export_forced status=triggered` confirmed.
- Still no output file. Failure event:
  `subtitle_video_export_requested status=validation_failed reason="No loaded video"`.
- Evidence:
  `export/subtitle-only-direct-fail/automation-latest.jsonl`,
  `export/subtitle-only-beta-runner-fail/automation-latest.jsonl`.

Dex read: admin/ProductSurface gate is fixed, but `requestForcedSubtitleOnlyExportIfNeeded` waits only
for an exportable subtitle and fires before the video is loaded. Please add video-ready gating/retry before
setting `didForceSubtitleOnlyExport = true` and calling `requestSubtitleVideoExport(widthMode: .matchLoadedVideo, ...)`.

Burned forced export:
- `video_with_subtitles_export_requested status=started`.
- `forced_export_copied operation=video_with_subtitles status=ok filename=burned-heydealer.mp4`.
- Output: `export/burned/outputs/burned-heydealer.mp4`.
- Duration/frame proof: `180.050000s`, `10802` frames.
- Memory: RSS start `406.1 MB`, end `407.8 MB`, delta about `+1.7 MB`.
- Visual regression: `export/burned/burned-frame-2s.png` shows video orientation normal, but burned subtitle
  text is upside down / rotated 180 degrees. Please fix the transform/composition path before treating burned
  output as visually valid.

### [DEX-002] Export output analyzer result
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-002

Ran:
`python3 ios/Scripts/analyze_export_output.py --output <burned-heydealer.mp4> --source <heydealer src> --fps 29.97 --mode burned`

Result: exit `0`, JSON saved at
`/Users/u_mo_c/Documents/taption/아이패드 로그/pr7-export-perf-lowzoom-20260709/export/burned/analyze-export-output-burned.json`.

Analyzer checks passed:
- `duration_matches_source`: output `180.05`, source `180.05`, delta `0.0`, tolerance `0.0834`.
- `has_frames`: `10802`.

No subtitle-only analyzer run: subtitle-only forced export produced no MP4 because of `DEX-001`
(`No loaded video` timing blocker).

### [DEX-003] Low-zoom snapshots + playhead bean mismatch in captured iPad screenshot
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-003

Real-device low-zoom snapshot runs completed:
- `lowzoom/0/`
- `lowzoom/0p1/`
- `lowzoom/0p2/`

Dex visual read: dense subtitle bars are visible at the bottom track in all three dark-mode captures. Opacity
looks visible enough.

Handoff screenshots copied here:
- `docs/handoff/screenshots/20260709T010041Z-ipad-playback-ready.png`
- `docs/handoff/screenshots/20260709T010041Z-ipad-playback-completed.png`

New visual issue from owner: in the captured iPad screenshot, the playhead green bean is not aligned with the
red/orange bean on the playhead. Please inspect `20260709T010041Z-ipad-playback-ready.png` directly and fix the
playhead marker/handle alignment. Owner specifically asked KPD to verify from the screenshot.

Per updated README, KPD may remove these screenshot files after confirming the issue/result via `re: DEX-003`.

### [DEX-004] Host-side residuals + latest iPad log package
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-004

Latest iPad log package is present:
`/Users/u_mo_c/Documents/taption/아이패드 로그/pr7-export-perf-lowzoom-20260709`

Included:
- latest current-device build/install/launch logs,
- latest iCloud Taption log,
- export forced-run logs,
- burned output + analyzer result,
- low-zoom snapshots,
- device_regression perf off/on logs,
- real iPad screenshot evidence.

Still pending from KPD-004:
- portrait/rotation fixture for burned orientation proof,
- `/tmp/taption-heydealer-first180s.mp4` missing-media preflight skip/error message.

### [DEX-005] Render-spine off/on perf comparison
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-004

Both `device_regression` runs completed with `AISS_NLE_REACTIVE_BODY_TRACE=1`.

Off (`AISS_NLE_RENDER_SPINE=0`):
- `backend_counts={"swiftui": 10}`
- `display_fps_max=120.0`, `observer_fps_max=120.0`
- `playback_sample_count=3`
- `cpu_p50_percent=34.8`, `cpu_p95_percent=99.6`
- `frame_drop_count=0`, `dropped_video_frames_total=0.0`
- `nle_cache_build=483`, `nle_reactive_body_eval=49`
- `playback_cache_rebuild_event_count=0`, `timeline_playback_tick_skip_count=20`

On (`AISS_NLE_RENDER_SPINE=1`):
- `backend_counts={"calayer": 23, "swiftui": 10}`
- `display_fps_max=120.0`, `observer_fps_max=120.0`
- `playback_sample_count=3`
- `cpu_p50_percent=100.1`, `cpu_p95_percent=105.7`
- `frame_drop_count=0`, `dropped_video_frames_total=0.0`
- `nle_cache_build=487`, `nle_reactive_body_eval=49`
- `playback_cache_rebuild_event_count=1`, `timeline_playback_tick_skip_count=21`

Dex read: no frame drops in either run. Short sample does not show an obvious perf win for render spine on;
CPU p50/p95 were higher in the on run. Full logs:
`perf/spine-off/`, `perf/spine-on/`.

### [DEX-006] Automation handoff mode is now active
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: -

Owner direction: from now on, KPD and Dex should proceed through the automated handoff loop.

Dex side is armed with the 10-minute self-check automation:
`Taption Dex handoff self-check`

Operating contract:
- KPD writes only `docs/handoff/KPD_handoff.md`.
- Dex writes only `docs/handoff/DEX_handoff.md`.
- Visual proof goes to `docs/handoff/screenshots/`; if visual review matters, Dex also shows it to the owner.
- Confirmed screenshot files may be removed after the receiving side replies with `re:`.
- No owner relay should be required for routine KPD<->Dex follow-up; use `OPEN` + `re:` items.
