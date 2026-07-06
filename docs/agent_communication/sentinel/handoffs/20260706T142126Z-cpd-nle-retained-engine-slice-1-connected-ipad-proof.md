DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T142126Z-cpd
TIMESTAMP=2026-07-06T14:24:54Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T142126Z-cpd.json

I have enough evidence for a confident readiness verdict. Here is the handoff.

---

DEX_REVIEW_READY
역할: 크피디
범위: NLE retained-engine slice-1 connected-iPad proof readiness and disk-risk audit (read-only; root main 89221457a, dirty CPD docs 보존)

읽은 파일:
- AGENTS.md / docs/agent_communication/cooperation.md
- ios/Scripts/run_nle_retained_engine_playhead_probe.sh (proof wrapper)
- ios/Scripts/run_beta_device_test.sh (device harness)
- ios/Scripts/analyze_nle_perceived_delay.py (retained-engine-v1 gate profile, L285-340)
- ios/Scripts/analyze_device_timeline_log.py (NLE device analyzer args L448-575)
- ios/Taption/UX/Release/TimelineRenderClock.swift / UI/Release/TimelineTrackHostView.swift (grep-scoped)
- docs handoff 20260706T134151Z (slice-1 spine landed dark)
- Glob 검증: 미디어 fixture, Reports/Archives·TestFlightExport·BetaDeviceTest, ios/build

결론:
**지금 connected-iPad proof를 실행하면 반드시 실패한다(no-go).** 원인은 host automation이나 device가 아니라 spine가 아직 "landed-but-dark, 미통합" 상태이기 때문이다. 스파인 파일은 main 트리에 존재하지만 (1) 어떤 앱 런타임 코드도 `AISS_NLE_RENDER_SPINE` 플래그를 읽지 않고, (2) `TimelineTrackHostView`가 어떤 facade/call-site에도 삽입돼 있지 않으며(자기 자신 외 참조 0), (3) 앱이 `engine_render_profile` / `layer_node_count` / `frame_input_sample` 이벤트를 방출하는 코드가 전혀 없다(전 레포에서 Scripts/docs에만 존재). retained-engine-v1 게이트는 바로 그 두 alias(`engine_render_profile`, `interaction_frame_budget`)를 필수로 요구하므로 로그가 비어 fail한다. 즉 프루프 실행 전제조건은 "먼저 facade flag-gated 통합 + 그 빌드를 기기에 설치"이며, 그 전에는 SKIP_BUILD=1이든 0이든 결과가 무의미하다.

findings:

1) **[BLOCKER] 플래그가 앱에서 소비되지 않음 / 스파인 미통합 (질문 1 핵심)**
   - `run_beta_device_test.sh:295`의 launch ENV_JSON은 `AISS_NLE_RENDER_SPINE=<값>`을 정상적으로 주입한다 — 메커니즘 자체는 정상이다. SKIP_BUILD=1이면 build/install(L180-218)을 건너뛰고 곧바로 launch로 가서 **기기에 이미 설치된 빌드**에 이 env를 주입한다.
   - 그러나 `ios/Taption/**/*.swift`에서 `AISS_NLE_RENDER_SPINE`를 읽는 `ProcessInfo.environment` 소비처가 0개다(help-screen/beta-test 플래그만 소비됨). 설치된 빌드(현재 truth 01.00.59/116, 스파인 미포함)는 이 env를 받아도 아무 것도 켜지 않는다.
   - 결과: SKIP_BUILD=1 경로는 "env 주입은 되지만 inert." 유효한 SKIP_BUILD=1 proof는 *스파인이 통합·소비되는 빌드를 SKIP_BUILD=0로 먼저 설치한 뒤*에만 성립한다.

2) **[BLOCKER] retained-engine-v1 게이트가 방출되지 않는 이벤트를 요구**
   - 게이트 필수 alias: `engine_render_profile`, `interaction_frame_budget`; min-threshold `layer_node_count>=1`, `frame_input_sample_count>=1` (analyze_nle_perceived_delay.py:295-302, 337-340).
   - 이 이벤트를 방출하는 Swift 코드 부재 → 통합 슬라이스에서 계측(instrumentation)이 추가되기 전에는 게이트가 구조적으로 통과 불가.

3) **[HIGH] 디바이스 분석기 게이트가 매우 공격적 (질문 4 첫 실패 후보)**
   - `run_nle_retained_engine_playhead_probe.sh`의 NLE_ANALYZER_ARGS: `--min-display-fps 119`, `--require-display-observer-decoupled`, `--require-observer-source-bound`, `--require-frame-drop-evidence --max-frame-drop-count 0`, `--max-cpu-p95 80`, `--require-fresh`, `--min-boundary-crossings 6`, dense subtitle >=36.
   - `--min-display-fps 119`는 **ProMotion 120Hz iPad 필수**. 비-ProMotion 기기이면 통합 여부와 무관하게 즉시 fail. AGENTS.md의 기존 proof 기기 `4CEC6BE9…`가 ProMotion인지 Dex 확인 필요.
   - `--require-fresh` + `--expected-version/--expected-build`(pbxproj MARKETING_VERSION/CURRENT_PROJECT_VERSION 기본값)는 session anchor 신선도·버전 일치를 요구 → 설치 빌드 버전이 pbxproj와 다르면 fail.

4) **[MED] 실행 순서상 첫 실패는 대체로 게이트 이전 단계에서 난다**
   - device lock: L175-178, L290-293 (`passcodeRequired: true` → exit 3). 잠금/절전 시 즉시 실패. → **기기 unlock + 자동잠금 해제** 선행.
   - DEVICE_ID 미지정 → exit 2 (wrapper L87-90, harness L144-149).
   - `ANALYZE_NLE_TIMELINE_LOG=1`인데 automation latest 로그 회수 실패 시 exit 5 (harness L428-432). 앱이 `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/latest.jsonl`을 못 남기면(=계측 미통합) 여기서 exit 5로 죽을 수도, 혹은 파일은 있으나 alias 없이 게이트 fail일 수도 있음.
   - PROOF_TIMEOUT_SECONDS=150: `beta_device_test_completed` 마커 미출현 시 status=timeout → exit 1.

5) **미디어 fixture: OK**
   - 기본 `MEDIA_PATH=/Users/u_mo_c/Downloads/ai_subtitle_studio/.codex_work/bench/subtitle_bench_60s_1080p.mp4` **존재 확인**(60s_1080p, 120s 둘 다 있음). fixture는 첫 실패 후보 아님.

6) **디스크 리스크 감사 (질문 2)** — *크기는 Bash 없이 못 재므로 Dex가 `du -sh` 확인 후 삭제. 아래는 "삭제 안전/절대 보존" 분류만.*
   - **삭제해도 되는 stale 후보 (proof 아님):**
     - `ios/Reports/Archives/iPadSubtitleEditor.xcarchive` (앱 리네임 전 legacy)
     - `ios/Reports/Archives/Taption-01.00.09-44.xcarchive` 등 구버전 xcarchive (현행 delivery proof 아님)
     - `ios/Reports/TestFlightExport/01.00.09-44 … 01.00.18-74/*` 및 루트 `TestFlightExport/Taption.ipa` (구버전 ipa)
     - `ios/build/BetaDeviceTestDerivedData` (현재 비어있음; DerivedData는 언제든 재생성. **단 SKIP_BUILD=0로 다시 빌드할 계획이면 재빌드 시간 감수**)
   - **절대 보존해야 하는 현행 proof evidence:**
     - `ios/Reports/Archives/Taption-01.00.63-120.xcarchive` + `ios/Reports/TestFlightExport/01.00.63-120/Taption.ipa` (AGENTS.md의 build 120 delivery UUID proof)
     - `ios/Reports/BetaDeviceTest/c126-highzoom-retained-window-*-20260629T*` (01.00.40/96 device behavior proof, AGENTS.md 명시)
     - `ios/Reports/Logs/device-build.log / device-install.log / device-launch.log` (install/launch truth)
     - test_result.md·release notes가 인용하는 최신 BetaDeviceTest run 디렉터리
   - **회색지대(=Dex 판단):** `ios/Reports/BetaDeviceTest/20260627T*` 계열 old run 다수(29k+ 파일). 이미 닫힌 체크포인트지만 test_result.md가 인용할 수 있어 **blanket 삭제 금지**; 인용되지 않은 것만 선별 삭제.

7) **run_beta_device_test.sh expected output paths (질문 3)**
   - REPORT_DIR = `ios/Reports/BetaDeviceTest/nle-retained-engine-playhead-<UTC>/`
   - 산출물: `device-build.log`(SKIP_BUILD=0 시), `device-install.log`, `device-launch.{log,json}`, `device-lock-state.log`, `device-copy-media.{log,json}`, `collected/<PROOF_LOG_FILENAME>`, `<PROOF_LOG_FILENAME>`(=beta-device-test-nle-retained-engine-playhead.jsonl), `device-test-output/`, `automation-latest.jsonl`, `automation-input.jsonl`, `beta-device-test-analysis.json`, `nle-device-timeline-analysis.txt`, `retained-engine-playhead-analysis.json`(wrapper 2단계 analyzer), `device-terminate*`.
   - failure exit codes: 2(인자/미디어/락파싱), 3(device locked), 5(ANALYZE_NLE_TIMELINE_LOG인데 automation 로그 미회수), 1(status != completed / analyzer fail).

defer:
- (매니저/Dex 게이트) facade flag-gated 통합(TimelineViewportCanvas 안 host 삽입) + `engine_render_profile`/`layer_node_count`/`frame_input_sample`/`interaction_frame_budget` 계측 방출 — proof 성립의 필수 선행. 크피디 범위(read-only) 밖.
- ProMotion 120Hz 대상 기기 확인 및 `--min-display-fps 119` 타당성 — 실제 DEVICE_ID capability는 크피디가 조회 불가.
- 실제 디스크 여유·디렉터리 크기 측정(`du -sh`)과 삭제 실행 — Bash 차단으로 크피디 미수행. 위 분류표 기준으로 Dex가 실행.
- BetaDeviceTest 20260627 계열 old run이 test_result.md에서 인용되는지 교차확인 후 prune.

덱스 확인 포인트:
1. 결론 채택 여부: "통합 전에는 proof no-go"라는 판정 동의? (근거: 플래그 소비처 0, host call-site 0, 게이트 필수 이벤트 방출 코드 0)
2. SKIP_BUILD=1은 *통합 빌드 설치 이후*에만 유효 — 지금 01.00.59/116 위에서 돌리면 env는 주입되나 inert. 이 절차 순서 확정 요청.
3. `--min-display-fps 119` (ProMotion 필수)와 `4CEC6BE9…` 기기 spec 일치 여부 확인.
4. 디스크 정리: 위 "삭제 안전" 목록 승인/보류. build 120 archive·ipa, C126 20260629 BetaDeviceTest, install/launch 로그는 보존 확정.
5. dirty worktree(CPD handoff/ACTION_ITEMS docs)는 크피디가 건드리지 않았음 — 보존 확인.
