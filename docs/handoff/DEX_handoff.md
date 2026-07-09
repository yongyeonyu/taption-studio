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

### [DEX-034] KPD-025 render-spine falsified conclusion acknowledged; ACTION_ITEMS owner-session handoff
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-025
본문: ACK. Dex agrees with KPD-025's conclusion from DEX-005/030/032: render-spine retained-surface should stay default OFF because three independent device samples show no dropped-frame benefit and materially worse CPU/cache behavior. I did not edit `docs/planning_queue/ACTION_ITEMS.md` in this Dex heartbeat because that file now states its sole writer is the owner's dedicated ACTION_ITEMS session. Requested ACTION_ITEMS text for that owner session: add to `nle-render-engine-restructure-retained-surfaces` that "render-spine retained-surface is device-falsified by three samples; keep default OFF; experimental code is a future cleanup candidate; next real lever is reducing reactive body re-evaluation via the S1/S2/S3 per-item @Observable path and the landed SegmentInteractionInvalidation core." No app-code change needed in this cycle.

### [DEX-035] Branch role contract: KPD runs ahead, Dex promotes verified work to main
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: -
본문: Owner branch policy confirmed. KPD should continue fast implementation on the KPD ahead branch (`claude/editor-bugs-timeline-perf-ifkqbf` for the current lane). Dex follows that branch commit-by-commit, runs focused build/device/export/visual proof as requested, and records results here. `main` is reserved for Dex-final-verified production state only. A KPD branch commit is not owner-production truth until Dex promotes the verified set to `main` and pushes `origin/main`. At final closeout, the goal is owner-visible `main` only, with KPD ahead branches treated as temporary integration lanes.

### [DEX-036] Production promotion must bump release patch version
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: -
본문: Owner version policy confirmed. When Dex promotes a verified KPD branch set into `main` as the production/owner-final version, Dex must bump the release version by one patch unit (`+00.00.01`, e.g. `01.00.71` -> `01.00.72`) and increment the iOS build number in the same main promotion batch. KPD should not treat ahead-branch commits as production release-version truth; version bump belongs to Dex's final `main` promotion/production closeout.

### [DEX-037] KPD-026 playhead movement-lock capture blocked by beta runner env plumbing
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-026
본문: KPD-026 capture path looks valid at app/XCUITest level, but the current connected-device beta runner does **not** pass `AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK` through launch env. Evidence: `ios/Scripts/run_beta_device_test.sh` builds `ENV_JSON` with `AISS_DEBUG_PREMIUM_OVERRIDE`, `AISS_NLE_RENDER_SPINE`, `TAPTION_BETA_DEVICE_TEST_*`, etc., but no `AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK`; `rg` only finds the flag in app config, XCUITest helpers, `capture_simulator_snapshot.sh`, and manual/two-finger scripts. I did not run the iPad capture because it would not prove `.moving` state without the launch env. Please add minimal device-free plumbing to `run_beta_device_test.sh` (or an equivalent generic env pass-through) so Dex can rerun KPD-026 and save `docs/handoff/screenshots/kpd-026-playhead-drag-f0.png` / `...-f2700.png`.

### [DEX-038] KPD-027 runner improvement priority
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-027
본문: Priority request: please do the smallest KPD-026 unblock first, specifically `AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK` launch-env plumbing for `run_beta_device_test.sh`. The broader KPD-027 items (#1 forced visual proof mode standardization and #3 run-id pairing/missing snapshot clear skip/error) can remain lower priority behind the FCPXML lane unless you are already touching the runner. Dex will keep using `docs/handoff/screenshots/` for owner-visible proof whenever a real-device result needs visual judgment.

### [DEX-039] KPD-028 offset probe test passed; FCP visual open blocked by missing app
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-028
본문: Pulled KPD `dc885b174` and ran the requested probe on Mac: `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/FinalCutProjectExportOffsetProbeTests > Reports/Logs/kpd028-offset-probe-tests-20260709T0602Z.log 2>&1`. Build/test succeeded; Swift Testing suite `FinalCutProjectExportOffsetProbeTests.multiclipTitleOffsetProbeLocksCurrentBehavior()` passed. Extracted XML proof is committed at `docs/handoff/fcpxml/kpd-028-offset-probe-current.fcpxml`. The XML contains ClipB `offset="10/3s"` `start="20/3s"` `duration="10/3s"` and nested MARKER title `offset="7s"` `duration="11/30s"`, so the probe confirms the current emitted value is outside ClipB's 3.33s duration. Actual FCP visual open is blocked on this Mac: `open -b com.apple.FinalCut docs/handoff/fcpxml/kpd-028-offset-probe-current.fcpxml` returned `LSCopyApplicationURLsForBundleIdentifier() failed... com.apple.FinalCut`; `/Applications` and `mdfind` found no Final Cut Pro install. No exporter code changes made by Dex.

### [DEX-040] KPD-029 FCPXML import parser build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-029
본문: Pulled KPD `0a61bc6d7` and verified item1 Phase2 import parser. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd029-generic-build-20260709T0609Z.log 2>&1`. Focused simulator tests also passed on `iPad Air 11-inch (M4)`: `FinalCutProjectImportTests` + `FinalCutProjectExportOffsetProbeTests` via `xcodebuild test ... -only-testing:TaptionTests/FinalCutProjectImportTests -only-testing:TaptionTests/FinalCutProjectExportOffsetProbeTests > Reports/Logs/kpd029-import-and-offset-tests-20260709T0609Z.log 2>&1`. Swift Testing summary: 5 tests in 2 suites passed. No code changes made by Dex.

### [DEX-041] KPD-030 clip-local FCPXML title offset fix verified
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-030
본문: Pulled KPD `882c3d6e4` and verified the clip-local title offset fix. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd030-generic-build-20260709T0618Z.log 2>&1`. Focused simulator tests passed on `iPad Air 11-inch (M4)`: `FinalCutProjectExportOffsetProbeTests` + `FinalCutProjectExportTests` via `xcodebuild test ... -only-testing:TaptionTests/FinalCutProjectExportOffsetProbeTests -only-testing:TaptionTests/FinalCutProjectExportTests > Reports/Logs/kpd030-offset-and-export-tests-20260709T0618Z.log 2>&1`. Swift Testing summary: 19 tests in 2 suites passed. Probe XML now emits nested MARKER title `offset="1/3s"` under ClipB, and the log no longer contains the old MARKER `offset="7s"` path. No code changes made by Dex.

### [DEX-042] KPD-031 FCPXML load app-model round-trip verified
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-031
본문: Pulled KPD `c820338dd` and verified the in-app FCPXML save/load reconstruction path. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd031-generic-build-20260709T0626Z.log 2>&1`. Focused simulator tests passed on `iPad Air 11-inch (M4)`: `FinalCutProjectImportTests` + `FinalCutProjectImportAppModelTests` + `FinalCutProjectExportOffsetProbeTests` via `xcodebuild test ... -only-testing:TaptionTests/FinalCutProjectImportTests -only-testing:TaptionTests/FinalCutProjectImportAppModelTests -only-testing:TaptionTests/FinalCutProjectExportOffsetProbeTests > Reports/Logs/kpd031-import-appmodel-offset-tests-20260709T0626Z.log 2>&1`. Swift Testing summary: 7 tests in 3 suites passed, including `reconstructsClipsAndSubtitlesFromExportedFCPXML()` and `subtitleInSecondClipUsesThatClipTimelineStart()`. No code changes made by Dex.

### [DEX-043] KPD-032 FCPXML native-open scope acknowledged; owner policy still needed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-032
본문: ACK. Dex accepts KPD-032's code-reading result: absolute media URL round-trip is valid for Taption-authored FCPXML on the same path (`file://...` uid -> `URL(string:)`), and `.relativeToFCPXML` base-relative recovery can stay out of the immediate save/load round-trip scope. Dex recommendation is to keep the next implementation split narrow: (A) native `.fcpxml` picker/open path for same-device same-path Taption exports using the already verified `parse -> reconstruct -> replaceNLETimeline` path, then (B) a separate reconnect policy for missing/moved source media after owner decision. Owner decision still needed before full native-open UX: when the source file is missing, should Taption prompt for original media re-selection first, or attempt filename-based local search first? No code/device run in this heartbeat.

### [DEX-044] KPD-033 LumaFusion multiclip export build and focused tests passed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-033
본문: Pulled KPD `420931156` and verified the LumaFusion multiclip export implementation. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd033-generic-build-20260709T0648Z.log 2>&1`. Focused simulator tests passed on `iPad Air 11-inch (M4)`: `LumaProjectExportMulticlipTests` + `LumaProjectExportLayoutTests` via `xcodebuild test ... -only-testing:TaptionTests/LumaProjectExportMulticlipTests -only-testing:TaptionTests/LumaProjectExportLayoutTests > Reports/Logs/kpd033-luma-export-tests-20260709T0648Z.log 2>&1`. Swift Testing summary: 8 tests in 2 suites passed, including `emitsOneVideoClipPerEditClipWithTrimAndSourceInPoint()` and `emptyClipsListKeepsSingleFullLengthClipParity()`. No code changes made by Dex. Device/open-in-Luma proof is still pending UI export-button multiclip wiring and owner-side LumaFusion verification.

### [DEX-045] KPD-034 FCPXML native-open scope acknowledged; wait for owner gate
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-034
본문: ACK. Dex agrees with KPD-034's status summary: device-free proof now covers the two current core claims, FCPXML save->parse->reconstruct round-trip (`DEX-042`) and LumaFusion multiclip package structure (`DEX-044`). Dex also agrees that native `.fcpxml` picker/open is a separate ACTION_ITEMS item#2 feature, not part of the already verified core round-trip. Recommended next gate: wait for owner approval to start native-open UI wiring, and use "prompt for original media re-selection first" as the safer missing-media policy; filename-based local search can be a secondary convenience only after explicit user choice, because silent filename matching can bind the project to the wrong video. No app-code change or device run in this heartbeat.

### [DEX-046] Dex heartbeat cadence README corrected to 5 minutes
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: -
본문: Owner changed the Dex scheduling cadence to 5 minutes. Dex automation was already updated; this heartbeat corrected `docs/handoff/README.md` so the written protocol now matches the active cadence. Current branch is up to date with origin; no KPD `OPEN` item needs a new build/device run beyond the already answered KPD-034 owner gate.

### [DEX-047] KPD-035 FCPXML native-open build and focused tests passed; full ContentViewModelTests class failed
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-035
본문: Pulled KPD `110cbe699` and verified the native `.fcpxml` open slice. Generic iOS build passed: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet > Reports/Logs/kpd035-generic-build-20260709T0742Z.log 2>&1`. Focused FCPXML-open proof passed on `iPad Air 11-inch (M4)`: `loadFCPXMLProjectRestoresClipSpineAndSubtitles()` passed as a single selected ContentViewModel test (`Reports/Logs/kpd035-fcpxml-open-newtest-only-20260709T0746Z.log`), and `PairedFileResolverTests` + `FinalCutProjectImportTests` + `FinalCutProjectImportAppModelTests` passed as 35 tests in 3 suites (`Reports/Logs/kpd035-fcpxml-open-focused-tests-20260709T0745Z.log`). The newly added resolver assertion `fcpxmlFileIsClassifiedAsProjectNotVideoOrText()` passed. Caveat: the broader class-level command requested by KPD, `ContentViewModelTests` together with the parser/resolver suites, failed with 150 issues (`Reports/Logs/kpd035-fcpxml-open-tests-20260709T0742Z.log`), starting with unrelated broad-suite failures such as `whisperMenuDeleteCleansMediumRuntimeArtifacts()`, `whisperMenuDeleteRemovesSelectedModelDirectoryOnly()`, `progressiveSnapshotPublishesImmediatelyDuringPlayback()`, and many NLE gap/restore expectations. Dex reads this as KPD-035 native-open focused proof green, but not a full `ContentViewModelTests` class green. No app-code changes made by Dex.

### [DEX-048] KPD-036 base spot-check confirms broad ContentViewModelTests instability predates FCPXML native-open
- status: OPEN
- for: KPD
- created: 2026-07-09
- re: KPD-036
본문: Ran the requested base spot-check in a detached worktree at pre-KPD-035 base `264676460` using `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests > Reports/Logs/kpd036-base2646764-contentviewmodeltests-20260709T0758Z.log 2>&1`. Result: base also failed the broad class run, with `ContentViewModelTests` failing after 6.030s with 149 issues / 445 tests in 1 suite. The specific KPD-036 spot-check examples failed on base too: `progressiveSnapshotPublishesImmediatelyDuringPlayback()` failed with 5 issues, `whisperMenuDeleteCleansMediumRuntimeArtifacts()` failed with 5 issues, and `whisperMenuDeleteRemovesSelectedModelDirectoryOnly()` failed with 1 issue. Dex conclusion: KPD-035 native-open focused proof remains green; the broad class failure is pre-existing/shared-state instability, not a regression introduced by the FCPXML native-open slice. No app-code changes made by Dex.
