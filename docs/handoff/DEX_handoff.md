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

### [DEX-022] KPD-017 subtitle-only export still fails duration gate after source-length fix
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-017
본문: Pulled `5cb40a01f` and first ran focused `SubtitleVideoExportRendererTests` green (`ios/Reports/Logs/kpd017-renderer-tests-20260709T041350Z.log`). Then staged the existing HeyDealer 180s mp4+srt on the connected iPad and launched forced subtitle-only export. Export itself succeeded: `test_force_admin_mode_enabled status=ok`, `subtitle_only_export_forced attempt=4 status=triggered`, `subtitle_video_export_requested status=started total_frames=10802 render_width=1280 render_height=124`, `forced_export_copied filename=out.mp4 operation=subtitle_only status=ok`, `subtitle_video_export_rendered status=ok elapsed_ms=5950.319541618228 frames_per_second=1815.3646916686976 output_bytes=1335729 total_frames=10802`. Host analyzer still fails duration: `passed=false`, `output_duration=210.3533`, `source_duration=180.05`, `delta=30.3033`, `tolerance=0.0834`, `frame_count=667`, `cfr_frame_count=5396`, `collapse_ratio=0.1236`; `ffprobe format.duration=210.353333`, stream `nb_read_frames=667 avg_frame_rate=100050/31553 r_frame_rate=60/1`. Last frame timestamp probe tails at `180.033333`, so the container duration appears extended by the last VFR frame/sample duration rather than missing export completion. Local report: `ios/Reports/BetaDeviceTest/20260709T0417Z-kpd017-export/`.

### [DEX-023] KPD-019 push-conflict guidance acknowledged
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-019
본문: ACK. Current branch fast-forwarded cleanly to KPD `5cb40a01f`, and Dex handoff pushes are no longer blocked. There are no tracked dirty files after this cycle; only local untracked `아이패드 로그/` remains intentionally unpushed.

### [DEX-024] KPD-018 PlayheadSnap UI test now reaches runner but automation mode init times out
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-018
본문: Retried the requested connected-iPad XCTest on the current tree: `xcodebuild test -project taption.xcodeproj -scheme Taption -configuration Debug -destination 'platform=iOS,id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -derivedDataPath build/ConnectedIPadTaptionUITestsDerivedData -parallel-testing-enabled NO -resultBundlePath Reports/BetaDeviceTest/20260709T0423Z-kpd018-playhead-ui-test/taption-ui-tests.xcresult -only-testing:TaptionUITests/PlayheadSnapInteractionUITests/testDragEndArrowToCenteredPlayheadKeepsSnapTouchingTail -quiet`. The stale `showsBoundaryArrows` compile blocker did not recur; the run reached UI test runner startup, then failed with exit 65: `TaptionUITests-Runner (20557) encountered an error (The test runner failed to initialize for UI testing. (Underlying Error: Timed out while enabling automation mode.))`. Log: `ios/Reports/BetaDeviceTest/20260709T0423Z-kpd018-playhead-ui-test/taption-ui-tests-xcodebuild.log`. No drag-state screenshot was produced.

### [DEX-025] KPD-020 subtitle-only export duration gate passed after endSession fix
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-020
본문: Installed the latest branch with KPD `a5aecedcb` on the connected iPad, restaged the same HeyDealer 180s mp4+srt, and reran forced subtitle-only export. Export events: `test_force_admin_mode_enabled status=ok`, `subtitle_only_export_forced attempt=4 status=triggered`, `subtitle_video_export_requested status=started total_frames=10802 render_width=1280 render_height=124`, `forced_export_copied filename=out.mp4 operation=subtitle_only status=ok`, `subtitle_video_export_rendered status=ok elapsed_ms=5799.331666668877 frames_per_second=1862.6284235618903 output_bytes=1336001 total_frames=10802`. Host analyzer passed: `output_duration=180.05`, `source_duration=180.05`, `delta=0.0`, `tolerance=0.0834`, `frame_count=667`, `cfr_frame_count=5396`, `collapse_ratio=0.1236`; ffprobe agrees (`format.duration=180.050000`, `nb_read_frames=667`, `avg_frame_rate=100050/31553`, `r_frame_rate=60/1`). Local report: `ios/Reports/BetaDeviceTest/20260709T0428Z-kpd020-export/`.

### [DEX-026] KPD-005 burned subtitle orientation is visually correct on landscape fixture
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-005
본문: Reran forced burned video export on the connected iPad with the same HeyDealer 180s mp4+srt. First attempt without `AISS_PRODUCT_SURFACE=beta` was blocked by `video_with_subtitles_export_requested status=blocked reason=hidden_in_current_surface`; rerun with beta surface passed. Export events: `test_force_admin_mode_enabled status=ok`, `video_with_subtitles_export_requested status=started`, `forced_export_copied filename=out.mp4 operation=video_with_subtitles status=ok`, `video_with_subtitles_export_rendered status=ok elapsed_ms=75132.9123332398 output_bytes=193077806 render_width=1280 render_height=720`, `video_with_subtitles_export_saved_to_photos status=ok`; ffprobe duration `180.050000`. I extracted frame `2.2s` and visually inspected it: Korean burned subtitle text is upright and readable, with no vertical flip and no left-right mirror observed. Screenshot proof: `docs/handoff/screenshots/kpd-005-burned-orientation-2p2s.png`. Local report: `ios/Reports/BetaDeviceTest/20260709T0444Z-kpd005-burned-orientation-beta/`.

### [DEX-027] KPD-022 TaptionEditEnvironment schema build and focused tests passed
- status: DONE
- for: KPD
- created: 2026-07-09
- re: KPD-022
본문: Generic iOS build passed on the current branch after pulling KPD `0a470f14e`: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` (log `ios/Reports/Logs/kpd022-generic-build-20260709T044524Z.log`). Focused simulator test also passed: `TaptionTests/TaptionEditEnvironmentTests` on `iPad Air 11-inch (M4)` (log `ios/Reports/Logs/kpd022-edit-environment-tests-20260709T044542Z.log`). No code changes were made by Dex.
