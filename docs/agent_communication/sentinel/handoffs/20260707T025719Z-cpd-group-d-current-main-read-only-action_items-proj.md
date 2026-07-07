DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260707T025719Z-cpd
TIMESTAMP=2026-07-07T03:00:13Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260707T025719Z-cpd.json

역할: 크피디
범위: Group D current main read-only: ACTION_ITEMS project-open/photos sections, ios/Scripts/analyze_project_open_timing.py, ios/Scripts/analyze_photos_project_reopen_log.py, run_photos_project_reopen_log_gate.sh, latest Reports/Automation
읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (L80–94 current context; L742–788 `photos-album-project-reopen-video-restore-regression`; L789–881 `project-open-time-to-interactive-and-browser-tap-feedback`)
- ios/Scripts/analyze_project_open_timing.py, analyze_photos_project_reopen_log.py, run_photos_project_reopen_log_gate.sh
- ios/Reports/Automation/20260707-090511-photos-project-reopen-after-9b6c78591-latest.jsonl + -analysis.json (latest capture), plus glob of all photos-reopen automation

결론:
- 두 Group D proof 모두 아직 **미완**이며, 스크립트/테스트 부재로 막힌 게 아니라 **current-main build를 실기기에 새로 설치한 뒤의 fresh 로그 캡처**가 없어서 열려 있음. Photos reopen은 **owner physical pre-heal BMW iX3 project reopen이 없으면 Dex가 지금 닫을 수 없음(blocked)**. Project-open TTI는 run-gate wrapper가 없고 device 로그가 0건이라 Dex가 수동 시퀀스로 지금 실행 가능.
- 가장 큰 false-confidence 위험은 디스크에 남은 **stale analysis artifact**를 재인용하는 것.

findings:
1. [stale-artifact trap / high] 최신 photos-reopen 분석 파일 `...090511...-analysis.json`은 **stale-trace fix 이전 analyzer로 생성**됨 — `latest_app_launch_timestamp_ms` / `stale_trace_ids_ignored_after_latest_app_launch` 키가 없음(grep 0건). 이 파일은 `status:failed, photos_limited_library_or_asset_missing`로 보이지만 ACTION_ITEMS L753–756이 명시한 **stale trace**다. 이 JSON을 재인용하면 stale를 current-build 실패로 오판함. → 절대 파일을 cite하지 말고 반드시 재실행.
2. [stale-guard 의존성 / high] photos analyzer의 stale 필터(select_events L296–323)는 **로그 창에 `app_launched`가 있어야만** 작동. 없으면 `latest_app_launch_timestamp=None` → 모든 trace 유지 → stale가 조용히 통과. 090511 로그엔 app_launched 56건 있어 창은 OK지만, **매 캡처마다 app_launched 포함 여부를 확인**해야 함(launch 이후에 수집 시작하면 guard 무력화).
3. [analyzer 비대칭 / high] `analyze_project_open_timing.py`에는 **app_launched stale guard가 전혀 없고**(grep 0건), photos용과 달리 **전용 run-gate wrapper도 없음**(`run_*project*open*gate*.sh` 없음). 게다가 `--max-*`는 기본 None이라 threshold 없이 돌리면 threshold_failure가 전부 None → 이벤트 존재/순서만으로 `status:pass`. 이는 ACTION_ITEMS L869–871이 금지한 existence-only proof. → TTI 실행 시 반드시 `--latest-trace` + 명시적 `--max-*` 동반, fresh trace 수동 확인.
4. [instrumentation coverage / medium] project_open_timing은 8개 REQUIRED_EVENTS 전부(특히 media_attach_ready, project_open_complete)와 그 순서를 요구. 진행형(progressive) open이 media attach를 shell/subtitle-paint 뒤로 defer(evidence #6)하므로, device build가 한 trace 안에서 8개를 다 emit하지 않으면 perceived TTI와 무관하게 `missing_*`/order 실패가 날 수 있음. fail 판정 전에 8-event chain emit 여부부터 확인.
5. [physical blocker / high] photos reopen 종결(ACTION_ITEMS L772–787)은 **owner의 pre-heal BMW iX3 album project를 project/recent 경로로 물리 iPad에서 재오픈**해야 함(heal 이후 저장/autosave된 copy 불가, direct picker 불가). KPD/Dex가 합성 불가 — owner physical reopen이 없으면 이 gate는 **blocked**. AGENTS install/launch truth는 `116` 기준이라 캡처 전 current-main 재설치 필요.

defer:
- `run_project_open_timing_gate.sh`(photos gate 미러: device collect + 강제 threshold + stale guard) 신설 권장하나, 지금 수동 실행을 막진 않으므로 Dex owner로 defer.
- per-clip 시각/timeline 정합 proof는 별도 surface(ACTION_ITEMS L784–787) — 이번 gate에서 추론 금지, defer.
- analyzer의 app_launched stale-guard를 project_open_timing에도 이식하는 것: 개선사항, defer.

덱스 확인 포인트:
- **선행(cheap)**: `cd ios && python3 -m unittest Scripts.test_analyze_project_open_timing Scripts.test_analyze_photos_project_reopen_log` (두 test 파일 존재 확인함). 실행 수는 xcresult 아닌 python이라 셀렉터 함정 무관, 하지만 `Ran N tests` 수를 눈으로 확인.
- **Photos reopen(blocked 여부 결정)**: current main을 `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`에 재설치 → pre-heal BMW copy 확보 여부 확인 → `cd ios && DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=photos-project-reopen-proof Scripts/run_photos_project_reopen_log_gate.sh`. **오직 `passed_multiclip_nle_ready` 또는 `passed_single_clip_direct_ready` + same-trace `ready_to_play`만 채택**. `blocked_no_current_reopen_attempt`면 재오픈 안 된 것. pre-heal copy 없으면 여기서 blocked 보고.
- **Project-open TTI(지금 실행 가능)**: wrapper 없음 → 수동 2단계.
  1) `cd ios && DEVICE_ID=<id> DEVICE_LABEL=project-open-tti OUTPUT_DIR=Reports/Automation STABLE_LOG_COPY=1 Scripts/collect_device_automation_log.sh` (대형 subtitle/reference project 1건 + Photos-backed 1건 각각 open 하며 캡처)
  2) `python3 Scripts/analyze_project_open_timing.py --log Reports/Automation/<ts>-project-open-tti-latest.jsonl --log Reports/Automation/<ts>-project-open-tti-input.jsonl --latest-trace --max-tap-to-shell-ms <N> --max-tap-to-first-subtitle-paint-ms <N> --max-media-attach-duration-ms <N> --max-tap-to-project-open-complete-ms <N> --require-deferred-work-after-shell --summary Reports/Automation/<ts>-project-open-tti-analysis.json`
  → `--max-*` 임계값(owner 체감 기준)을 Dex가 먼저 확정해야 함. threshold 없이 나온 `pass`는 무효.
- 확정 필요: (a) TTI `--max-*` 수치, (b) pre-heal BMW copy 존재, (c) 캡처 로그에 `app_launched` 포함 여부(stale guard 유효성).
