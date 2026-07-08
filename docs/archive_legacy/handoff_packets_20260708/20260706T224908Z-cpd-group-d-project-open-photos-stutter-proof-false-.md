DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T224908Z-cpd
TIMESTAMP=2026-07-06T22:52:21Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T224908Z-cpd.json

역할: 크피디(KPD)
범위: Group D project-open / photos stutter proof false-confidence review (read-only, main 415e5b8f4)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (§project-open-time-to-interactive-and-browser-tap-feedback, §photos-album-project-reopen-video-restore-regression)
- ios/Taption/UI/Release/ContentViewModel+Waveform.swift
- ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift
- ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift (해당 seams: reattach / attach / rebuild / player-ready probe)
- ios/Scripts/analyze_project_open_timing.py, ios/Scripts/analyze_photos_project_reopen_log.py

결론:
두 analyzer의 게이트 하드닝(explicit `project_open_trace_id` 요구, `player != nil` 대신 `AVPlayerItem.status=ready_to_play` 요구, direct-picker를 control로만 분류)은 의도대로 false pass 대부분을 막고 있음. 그러나 **single-clip(비‑NLE) album 프로젝트 reopen 경로에 강한 player-ready 증거 이벤트가 아예 없음**이 가장 큰 false-confidence 구멍이고, perf 게이트 green이 reopen 정확성 green으로 오독될 여지가 남아 있음. 소스 수정 없이 다음 최소 proof/guard만 추가하면 경계가 닫힘.

findings (false-confidence risks, severity 순):

1. [HIGH] single-clip 직접 restore에 post-ready player 증거 부재 / 잘못된 proof-status 라벨
   - `attachPhotoLibraryProjectVideo` (ProjectImports.swift:753-837)는 항상 `project_reopen_proof_status: "requires_nle_multisource_player_ready"`를 찍지만, `scheduleNLEMultisourcePlayerRebuild`는 `clips.count > 1` guard(NLEMulticlip.swift:2424)로 single clip에서 즉시 return → `nle_multisource_composition_rebuild_completed`도 `nle_multisource_player_ready`도 발생하지 않음.
   - 이 경로가 남기는 유일한 readiness 필드는 동기 샘플 `is_player_ready: player != nil` / `item_status`(대개 `unknown`)뿐. 게이트가 거부하도록 만든 바로 그 약한 신호임.
   - 결과: (a) single-clip album reopen이 실제로 성공해도 `analyze_photos_project_reopen_log.py`는 REQUIRED_PROJECT_REOPEN_CHAIN의 `composition_rebuild_completed`/`player_ready` 부재로 `composition_rebuild_missing`→failed 판정, (b) 반대로 owner의 실제 회귀(single-clip)에는 성공을 입증할 same-trace ready 이벤트 자체가 없음. proof-status 라벨은 오지 않을 이벤트를 요구한다고 거짓 주장.
   - owner 리포트("Photos/album 비디오로 만든 프로젝트")는 single-clip일 수 있어 실제 커버리지 공백.

2. [HIGH] perf 게이트 통과가 reopen 정확성으로 오독될 수 있음 (동일 trace_id 공유)
   - 두 analyzer 모두 `project_open_trace_id` 하나에 keyed. `completeProjectOpenTimingIfReady`(ProjectImports.swift:230)는 7개 마커(…waveform_deferred_started 포함)만 모이면 `project_open_complete` 후 `projectOpenTimingTrace=nil`. Photos restore의 강한 증거(`nle_multisource_player_ready`)는 그 이후 async로 도착.
   - 즉 `analyze_project_open_timing.py`는 video 복원 성공 여부와 무관하게 pass 가능. 스코프 문서에 분리는 명시돼 있으나, 같은 trace_id라 로그만 보면 두 게이트가 결합된 것처럼 보임 → "timing green = reopen green" 오판 위험.

3. [MED] media_attach_ready 상태는 동기 unknown 샘플 — 재사용 시 false-confidence
   - `markProjectOpenMediaAttachReadyIfNeeded(status: projectPhotoPlayerItemStatus(...))`(ProjectImports.swift:782)는 `prepareLoadedMediaPlayerIfNeeded` 직후 동기 샘플이라 거의 `unknown`. perf analyzer는 event 존재/순서만 보고 item_status 문자열은 검사하지 않으므로 perf엔 무해하지만, 이 필드를 playability 증거로 재사용하면 안 됨(라벨상 "ready"로 보임).

4. [MED] superseded/abandoned trace 종료 이벤트 부재 (요청한 "superseded/abandon" 로그 실재하지 않음)
   - grep 결과 `superseded`/`abandon`/terminal trace 이벤트 없음. `beginProjectOpenTimingTrace`가 `projectOpenTimingTrace`를 덮어쓰면(재탭, TTL 만료 fallback) 이전 trace는 `project_open_complete` 없이 조용히 폐기되고 orphan partial 이벤트만 남음.
   - `projectOpenTimingPendingTraceTTL = 3s`(ProjectImports.swift:5)는 owner가 호소하는 "느린 open"과 정확히 충돌: open이 3s를 넘겨 다음 상호작용이 오면 새 trace가 발급되어 orphan/mixed trace 발생. analyzer의 `trace_counts`엔 잡히나 종결 이벤트가 없어 silent under-count. → 최소 `project_open_trace_superseded`(old id) terminal 로그가 있으면 게이트가 orphan을 명시 실패로 잡을 수 있음.

5. [MED] waveform surface 보존이 시각적 false-confidence를 만들 수 있음
   - `shouldPreserveProjectOpenWaveformSurfaceForMediaLoad`(Waveform.swift:690)는 shell+subtitles painted && !openComplete일 때 이전 media의 waveform peaks/cache를 유지("preserved_until_deferred_start"). reopen이 video attach에 실패(=owner 회귀)해도 직전 프로젝트의 waveform이 그대로 보여 "타임라인 로드됨"처럼 오인될 수 있음. project-open 창으로 guard돼 있으나, 실패 분기에서 preserved surface를 명시적으로 무효화/로깅하지 않으면 stutter/no-video 상태를 가릴 수 있음.

6. [LOW] player-ready 판정에 `first_event` 사용 — 다세대 rebuild에서 over-strict false-negative
   - `chain_step_events`(analyze_photos_project_reopen_log.py:398-399)는 `first_event(nle_multisource_player_ready)`만 검사. reattach→rebuild, playback→rebuild 등 다세대에서 이른 세대의 `not_ready`/`timeout` 샘플이 먼저 찍히면, 이후 동일 trace에 `ready_to_play`가 있어도 `player_not_ready_after_composition_rebuild`로 fail. false-confidence는 아니고 안전 방향(false-negative)이나 device proof 반복 churn 유발. 최종 세대(최대 generation) 또는 "same-trace 내 ready 존재"로 판정하는 편이 정확.

Dex 구현 슬라이스 제안 (최소, 소스 게이트 우선):
- (finding 1) single-clip Photos direct-restore 전용 same-trace deferred player-ready probe 추가: `attachPhotoLibraryProjectVideo`에서 multisource rebuild가 트리거되지 않는 경우 `logNLEMultisourcePlayerReadyWhenAvailable`에 상응하는 `player_ready`(status→ready_to_play 도달 후) 이벤트를 별도 emit하고, analyzer의 REQUIRED_PROJECT_REOPEN_CHAIN을 "single-clip 경로에서는 composition_rebuild_completed 없이 direct player-ready 이벤트로 대체 가능"하도록 분기(현재 chain은 multiclip 가정 하드코딩). 이벤트 없을 때만 proof-status 라벨을 조건부로 찍기.
- (finding 4) `beginProjectOpenTimingTrace`가 미완 trace를 덮어쓸 때 old trace id로 `project_open_trace_superseded` terminal 이벤트 1줄 추가 → analyzer가 orphan을 명시 실패로 분류 가능하게.
- (finding 6) `chain_step_events`/`classify_failure`를 last-or-any-ready-in-trace 판정으로 조정하고 focused test 추가.
- 모든 슬라이스는 focused unittest(analyzer 테스트 + ProjectImports/NLEMulticlip 소스 테스트)로 먼저 증명, 실제 close는 connected-iPad current-session 로그로만.

검증 명령 (제안, Dex가 실행):
```
python3 -m unittest ios/Scripts/test_analyze_photos_project_reopen_log.py
python3 -m unittest ios/Scripts/test_analyze_project_open_timing.py
python3 ios/Scripts/analyze_photos_project_reopen_log.py --log <ipad_appcontainer.jsonl> --latest-trace
python3 ios/Scripts/analyze_project_open_timing.py --log <ipad_appcontainer.jsonl> --latest-trace \
  --max-tap-to-shell-ms <T> --max-tap-to-first-subtitle-paint-ms <T> --max-tap-to-project-open-complete-ms <T>
```
(단, 위 두 analyzer는 single-clip 경로 분기 반영 전까지는 multiclip album 로그로만 신뢰. single-clip은 currently miscategorized.)

proof boundary:
- analyzer/unittest/build/simulator = source-gate proof only. reopen 정확성(video 실제 복원)은 **connected iPad current-session 로그**로만 닫힘 — same `project_open_trace_id` + post-ready `AVPlayerItem.status=ready_to_play` 필수(ACTION_ITEMS 2026-07-07 note 일치).
- direct Photos picker success = pipeline control only, reopen closure 아님 (analyzer가 이미 `control_only_not_project_reopen`으로 강제 — 유지 정확).
- perf(`analyze_project_open_timing`) green ≠ Photos reopen(`analyze_photos_project_reopen_log`) green. 같은 trace_id를 공유하므로 반드시 두 게이트를 분리 보고.
- single-clip album reopen은 현재 어느 게이트로도 강한 player-ready 증거를 못 만든다 = 미해결 경계. 이번 턴 소스 미수정(read-only 범위 준수), dirty worktree 없음.

defer:
- PhotoLibraryVideoPlaybackPipeline.swift / AISSProjectFieldMapping.swift의 ph:// 매핑 연속성(hypothesis 3)은 이번 범위 밖 — Dex가 fresh 로그 확보 후 별도 확인.
- waveform preserved-surface 실패분기 무효화(finding 5)는 UX 영향 있어 owner 승인 후 Dex 직접.

덱스 확인 포인트:
1. owner 회귀 시나리오가 single-clip album 프로젝트인지 multiclip/split인지 먼저 확정 — finding 1의 커버리지 공백 심각도가 여기서 갈림.
2. 위 findings를 채택/수정채택/보류/폐기로 판정하고, 소스 게이트 슬라이스는 focused test로만 선증명 후 connected-iPad로 close.
3. finding 2/perf-green 오독 방지 위해 보고 시 두 analyzer 결과를 항상 분리 표기.
