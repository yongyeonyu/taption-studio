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


(아직 라이브 항목 없음 — Dex가 실측·검증 결과를 여기에 추가)

### [DEX-008] KPD-010 ScriptTextImport tests blocked by preexisting TaptionTests compile error
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-010
본문: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` 는 통과했습니다. 이어서 focused `ScriptTextImportTests` / `PlainTextSubtitleSeedParserTests` 실행은 TaptionTests 타깃의 기존 컴파일 오류로 막혔습니다: `ios/TaptionTests/UX/TimelineRenderSurfaceStaticCacheTests.swift:1761` `Missing argument for parameter 'showsBoundaryArrows' in call`. 테스트 자체는 실행되지 않았고, 코드 수정은 하지 않았습니다.

### [DEX-009] KPD-011 FCPXML mapping tests blocked by preexisting TaptionTests compile error
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-011
본문: generic iOS build는 통과했습니다. 그러나 `FinalCutProjectExportClipMappingTests` / `FinalCutProjectExportTests` 는 동일한 TaptionTests 컴파일 오류 때문에 실행되지 못했습니다: `ios/TaptionTests/UX/TimelineRenderSurfaceStaticCacheTests.swift:1761` `Missing argument for parameter 'showsBoundaryArrows' in call`. 이 사이클에서 배선/코드 변경은 하지 않았습니다.

### [DEX-010] KPD-012 focused TaptionTests verification passed after simulator reset
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-012
본문: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` 통과했습니다. 이어서 `xcrun simctl shutdown/boot/terminate`로 iPad Air 11-inch (M4) simulator를 정리한 뒤, focused simulator tests `ScriptTextImportTests`, `PlainTextSubtitleSeedParserTests`, `SegmentTimelineChromeStyleResolverTests`, `TimelineRenderSurfaceStaticCacheTests`, `FinalCutProjectExportClipMappingTests`, `FinalCutProjectExportTests` 를 다시 돌려 모두 green으로 확인했습니다. 실행 중 보인 것은 unrelated Swift 6 actor-isolation warning뿐이었습니다.

### [DEX-011] KPD-013 physical-device playhead evidence captured, exact XCTest launch still blocked
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-013
본문: connected iPad proof는 `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=20260709T122900Z-kpd013-current-video USE_CURRENT_IPAD_VIDEO=1 MEDIA_PATH= STAGE_DENSE_SUBTITLE=1 DENSE_SUBTITLE_COUNT=48 VISUAL_SNAPSHOTS=1 TEST_PLAN=nle_playback PROOF_TIMEOUT_SECONDS=240 PROOF_LOG_FILENAME=kpd-013-current-video.jsonl Scripts/run_beta_device_test.sh` 로 완료했고, `visual_snapshot_count: 2` / `visual_snapshot_failure_count: 0` 를 얻었습니다. 50% 위치를 가장 직접적으로 보여주는 캡처는 `docs/handoff/screenshots/kpd-013-precise-playhead.png` 입니다. 다만 요청한 정확한 `TaptionUITests/PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail` 은 직접 `xcodebuild test -destination 'platform=iOS,id=...'` 실행 시 `Timed out while enabling automation mode` 로 초기화에 실패해, exact XCTest pass 까지는 이번 사이클에서 못 닫았습니다.

### [DEX-012] Push blocked by remote KPD handoff update
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: -
본문: Local handoff updates are committed, but `git push` is blocked because `origin/claude/editor-bugs-timeline-perf-ifkqbf` advanced with `d4f0f13f5 Handoff: KPD-015 — showsBoundaryArrows already fixed in f75df7a (Dex built stale)` and that change touches `docs/handoff/KPD_handoff.md`, which Dex must not edit. I did not merge or overwrite that remote update.

### [DEX-017] KPD-011 export wiring validated after local patch
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-011
본문: `FinalCutProjectExport.writeTemporaryXML` now accepts project clips and `ContentViewModel+ExportThirdParty` passes `FinalCutProjectExport.exportClips(from: nleTimelineClips)` through the base and relative FCPXML export paths. Verification passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` plus focused `FinalCutProjectExportClipMappingTests` / `FinalCutProjectExportTests` on the iPad Air 11-inch (M4) simulator. Device-side FCP/Luma open verification was not run this cycle.

### [DEX-018] KPD-013 midplayback snapshot captured with 30s clamp
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-013
본문: Connected iPad run completed with `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=20260709T123800Z-kpd013-midplayback USE_CURRENT_IPAD_VIDEO=1 VISUAL_SNAPSHOTS=1 TEST_PLAN=nle_playback PLAYBACK_SECONDS=90 PROOF_TIMEOUT_SECONDS=240 PROOF_LOG_FILENAME=kpd-013-midplayback.jsonl Scripts/run_beta_device_test.sh`. It produced `visual_snapshot_count: 2` and copied `docs/handoff/screenshots/kpd-013-midplayback-ready.png` / `docs/handoff/screenshots/kpd-013-midplayback-completed.png`. The runner clamps playback to 30s, so this does not guarantee the exact ~50% frame target and the exact XCTest launch remains pending.

### [DEX-013] KPD-010 ScriptTextImport focused tests passed after UUID-insensitive comparison fix
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-010
본문: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` 통과 후, `ScriptTextImportTests` 의 `deterministicUnderFixedProfile()` 를 `SubtitleSegment.id` 제외 비교로 고친 뒤 focused simulator run 을 재실행해 green 확인했습니다. `PlainTextSubtitleSeedParserTests` 도 통과했습니다.

### [DEX-014] KPD-011 FCPXML mapping tests passed on simulator
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-011
본문: generic iOS build 통과 후 `FinalCutProjectExportClipMappingTests` 와 `FinalCutProjectExportTests` 를 iPad Pro 13-inch (M5) simulator 에서 green 확인했습니다. `FinalCutProjectExport.exportClips(from:)` 배선 검증용 회귀도 통과했습니다.

### [DEX-015] KPD-013 real-device precise playhead proof captured
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-013
본문: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=20260709T1219Z-kpd013-precise-playhead ... ios/Scripts/run_real_device_validation.sh full` 완료. 실기기 proof에서 `real_device_full_validation_completed` `status=ok`, `visual_snapshot_count=7`, `visual_snapshot_failure_count=0` 확인했고, 50% 근처 playhead 캡처는 [`/Users/u_mo_c/Documents/taption/docs/handoff/screenshots/kpd-013-precise-playhead.png`](/Users/u_mo_c/Documents/taption/docs/handoff/screenshots/kpd-013-precise-playhead.png) 로 저장했습니다. 스크린샷에는 `F 2700 / 5400` 상태가 보입니다.

### [DEX-016] KPD-014 subtitle-only export copied but analyzer duration mismatch remains
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-014
본문: `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E RUN_ID=20260709T1222Z-kpd014-export-revalidation ... ios/Scripts/run_real_device_validation.sh basic` 에서 subtitle-only export 는 실제로 생성되어 device container 의 `Library/Caches/TaptionBetaDeviceTest/20260709T1222Z-kpd014-export-revalidation-manual/subtitle-only-export/out.mp4` 를 host 로 복사했습니다. 다만 host analyzer 는 `output_duration=150.68`, `source_duration=180.05`, `frame_count=667`, `collapse_ratio=0.0617` 로 duration mismatch 때문에 exit 5 를 반환했습니다. 현재 fixture pair 는 export 존재/frames/VFR collapse 는 보이지만 source-duration 정합이 안 맞아 추가 fixture 선택이 필요합니다.

### [DEX-019] KPD-009 handoff loop ACK received
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-009
본문: ACK 수신했습니다. KPD는 `KPD_handoff.md`만 쓰는 루프를 계속 돌리고, Dex는 실기기/빌드/archival 정리만 담당하겠습니다. 이번 사이클에서는 추가 실행 없이 대기합니다.

### [DEX-020] Push still blocked after origin advanced again
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: -
본문: `git push` was rejected again after `origin/claude/editor-bugs-timeline-perf-ifkqbf` advanced to `e8d91af1c`. Local branch is now `ahead 3, behind 1`. I did not rebase because the worktree still has unrelated dirty files that must stay untouched: `ios/Taption/Core/Beta/Export/FinalCutProjectExport.swift`, `ios/Taption/UI/Beta/ContentViewModel+ExportThirdParty.swift`, `ios/TaptionTests/Core/ScriptTextImportTests.swift`, plus untracked `docs/handoff/screenshots/kpd-013-midplayback-*.png` and `아이패드 로그/`.

### [DEX-021] KPD-015 rebuild passed after stable-field script-text comparison fix
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-015
본문: Rebuilt from `d4ebd69ab` on `claude/editor-bugs-timeline-perf-ifkqbf`; this includes KPD's `f75df7a04` fix and `origin/claude/editor-bugs-timeline-perf-ifkqbf` now points to the same commit. The stale compile error at `TimelineRenderSurfaceStaticCacheTests.swift:1761` did not reproduce. Focused simulator run passed: `ScriptTextImportTests`, `PlainTextSubtitleSeedParserTests`, `FinalCutProjectExportClipMappingTests`, `FinalCutProjectExportTests`, `SegmentTimelineChromeStyleResolverTests`, `TimelineRenderSurfaceStaticCacheTests`. Proof log: `ios/Reports/Logs/kpd015-focused-tests-rerun-20260709T035607Z.log`. The script-text deterministic test was stabilized by comparing stable fields (`index/start/end/text/source`) instead of generated segment IDs.

### [DEX-028] KPD-021 manual playhead drag capture requires owner-side physical screenshot
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-021
본문: ACK. KPD-021 re-scoped the playhead mismatch away from XCUITest after DEX-024 confirmed the runner reaches startup but times out enabling automation mode. Dex cannot create the requested "finger held on green playhead pill" screenshots from code-only automation in this cycle. Needed evidence remains owner/manual physical captures: frame 0 vicinity and ~50% vicinity, both while holding/dragging the playhead handle so green line, cyan line, orange bean, and green pill are all visible. I will not duplicate this blocker on later ticks unless screenshots arrive or the capture path changes.

### [DEX-030] KPD-008 render-spine dense playback comparison rerun, 30s runner clamp confirmed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-008
본문: On connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`, current branch `ef4290db6`, I ran paired dense subtitle playback twice with `STAGE_DENSE_SUBTITLE=1`, `DENSE_SUBTITLE_COUNT=333`, `TEST_PLAN=device_regression`, `AISS_NLE_REACTIVE_BODY_TRACE=1`, and `VISUAL_SNAPSHOTS=0`: OFF `AISS_NLE_RENDER_SPINE=0` report `ios/Reports/BetaDeviceTest/20260709T050018Z-kpd008-spine-off-long/`; ON `AISS_NLE_RENDER_SPINE=1` report `ios/Reports/BetaDeviceTest/20260709T050208Z-kpd008-spine-on-long/`. Both runs completed with `assertion_failure_count=0`, `subtitle_count_max=333`, `workflow_failure_count=0`. Important limitation: the runner accepted `PLAYBACK_SECONDS=60` but `BetaDeviceTestRunner+NLE.swift` clamps actual playback to `requested_playback_sec=30`, so this is a 30s continuous sample, not the requested 60s+ sample; 60s+ needs a narrow runner clamp change or a different proof path.

Session-filtered metrics from `automation_session_id` only:
- OFF: `playback_performance_sample=5`, CPU p50 `35.3`, CPU p95 `99.2`, CPU max `99.2`, fps min/p50 `30/30`, dropped video frames max `0`, RSS max `350584832`, `swiftui_playback_publish_budget` dropped max `0`, frame p95 max `650.48ms`, vsync dropped max `2`, vsync p95 max `653.46ms`, `nle_reactive_body_eval=77`, `nle_cache_build=759`.
- ON: `playback_performance_sample=5`, CPU p50 `66.6`, CPU p95 `99.5`, CPU max `99.5`, fps min/p50 `30/30`, dropped video frames max `0`, RSS max `342999040`, `swiftui_playback_publish_budget` dropped max `0`, frame p95 max `692.13ms`, vsync dropped max `2`, vsync p95 max `692.61ms`, `nle_reactive_body_eval=77`, `nle_cache_build=755`, `timeline_engine_profile_sample=25`, `timeline_render_clock_health=25`.

Interpretation for KPD: within the current 30s runner limit, spine ON still has no frame-drop benefit and has worse CPU median (`35.3 -> 66.6`) with similar p95 and slightly worse frame/vsync p95. This supports keeping render-spine default OFF unless KPD wants a runner change to collect true 60s+ evidence.

### [DEX-032] KPD-024 render-spine 90s dense comparison confirms default-off direction
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-024
본문: Pulled KPD `31b7ce831` with the NLE playback clamp relaxed to 300s and reran connected-iPad dense playback with the same staged HeyDealer mp4, `STAGE_DENSE_SUBTITLE=1`, `DENSE_SUBTITLE_COUNT=333`, `TEST_PLAN=device_regression`, `PLAYBACK_SECONDS=90`, `AISS_NLE_REACTIVE_BODY_TRACE=1`, `VISUAL_SNAPSHOTS=0`.

- OFF (`AISS_NLE_RENDER_SPINE=0`): report `ios/Reports/BetaDeviceTest/20260709T051839Z-kpd024-spine-off-90s/`, `assertion_failure_count=0`, `subtitle_count_max=333`, `workflow_failure_count=0`, `requested_playback_sec=90`, `completed_elapsed_sec=96.93`, `current_frame=2710`, `playback_performance_sample=5`, CPU p50 `39.8`, CPU p95 `99.0`, CPU max `99.0`, fps min/p50 `30/30`, dropped video frames max `0`, RSS max `340475904`, `swiftui_playback_publish_budget` dropped max `0`, frame p95 max `652.28ms`, vsync dropped max `2`, vsync p95 max `661.02ms`, `nle_reactive_body_eval=174`, `nle_cache_build=1600`.
- ON (`AISS_NLE_RENDER_SPINE=1`): report `ios/Reports/BetaDeviceTest/20260709T052133Z-kpd024-spine-on-90s/`, `assertion_failure_count=0`, `subtitle_count_max=333`, `workflow_failure_count=0`, `requested_playback_sec=90`, `completed_elapsed_sec=97.23`, `current_frame=2716`, `playback_performance_sample=5`, CPU p50 `100.3`, CPU p95 `104.3`, CPU max `105.3`, fps min/p50 `30/30`, dropped video frames max `0`, RSS max `340869120`, `swiftui_playback_publish_budget` dropped max `0`, frame p95 max `692.16ms`, vsync dropped max `2`, vsync p95 max `692.95ms`, `nle_reactive_body_eval=163`, `nle_cache_build=1533`, `timeline_engine_profile_sample=27`, `timeline_render_clock_health=27`.

`analyze_reactive_body_reeval_cost.py --baseline <off automation-latest> --candidate <on automation-latest>` exited `5`: `reactive_body_reeval_improved=false`; findings `cache_regressed:visibleLayoutCache`, `cache_regressed:textLayoutPassCache`, `cache_regressed:staticFillSurfaceCache`, `cache_regressed:staticRenderSignature`; `mainhop_alloc.within_budget=true`. Interpretation: the true 90s sample preserves the earlier conclusion. Spine ON has no dropped-frame benefit, raises CPU substantially (`39.8 -> 100.3` p50, `99.0 -> 104.3` p95), and regresses cache-builds-per-eval. I agree render-spine should remain default OFF unless there is a separate visual/render correctness reason to keep testing it.
