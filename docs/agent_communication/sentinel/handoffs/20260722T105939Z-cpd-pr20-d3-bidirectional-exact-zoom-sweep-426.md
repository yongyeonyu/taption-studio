DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T105939Z-cpd
TIMESTAMP=2026-07-22T10:59:39Z

Everything is committed and verified. Here is the handoff.

DEX_REVIEW_READY
역할: implementer
범위: PR20 D3 bidirectional exact zoom sweep and device version checkpoint

읽은 파일:
- AGENTS.md · docs/agent_communication/README.md · docs/handoff/README.md · docs/handoff/DEX_handoff.md
- TimelineScrubPlayheadRoutePolicy.swift · TimelineViewportCanvas.swift · TimelinePlayheadView.swift(TimelineViewportPlayheadView) · TimelineZoomState.swift(zoomIn/zoomOut/displayPercent/clampedScale) · BetaDeviceTestRunner+InteractionPerformance.swift · TimelineZoomStateTests.swift · TaptionTests.swift(versionMatchesCurrentReleaseCheckpoint) · AppVersion.swift · Scripts/validate_version.sh · RELEASE_v01.03.93.md

결론: **깨끗한 후보 커밋 `ac190a810`(codex/kpd-pr20-d3-retained-playhead)에서 이어받아 revision을 같은 격리 브랜치에 커밋했습니다. (1) 물리 벤치를 실제 툴바 양방향으로 확장 — `zoomIn()` fit→max 22스텝 + `zoomOut()` max→fit 22스텝, 스텝마다 direction·step index·scale·displayed percent + 기존 D3 필드 전부 로깅, 두 방향 시퀀스·카운트가 정확하지 않으면 fail-closed. (2) `zoomOut()` 역시퀀스 포커스 테스트 추가. (3) 소스 확인: `showsMarker`-only 오버레이는 별도 가시 마커를 그리지 않음 → 스테일 마커 수용 요청을 코드 주석·핸드오프에서 제거(UI 변경 없음). (4) 01.03.93 (425)→01.03.94 (426) 단일 범프, 전 버전 표면 갱신+validate PASS. (5) git diff --check · validate · 포커스 테스트 23/23(신규 zoomOut 포함, xcresult 실행수 확인) · simulator build-for-testing · generic build 전부 EXIT=0. 물리 PASS는 주장하지 않음 — USB build/install/readback·A/B는 Dex 소유.**

**(1) 양방향 정확 스윕 (fail-closed):**
`runD3RetainedPlayheadZoomSweepBenchmark`가 이제 두 lane을 순회 —
- `.zoomIn`: `interactionPerformanceZoomInButtonScales()` (실제 `zoomIn()` fit→max), 기대 displayed percents `[0,5,10,14,19,24,29,33,38,43,48,53,57,62,67,72,77,81,86,91,96,100]` (22).
- `.zoomOut`: 신규 `interactionPerformanceZoomOutButtonScales()` (실제 `zoomOut()`을 maximumScale 앵커에서 fit까지), 기대 displayed percents `[100,95,90,86,81,76,71,67,62,57,52,47,43,38,33,28,23,19,14,9,4,0]` (22). **zoomIn의 미러가 아님** — zoomOut은 4_800에서 나누고 zoomIn은 1.0에서 곱하므로 중간 로그 퍼센트가 다릅니다(둘 다 실 버튼 진리).
- 스텝별 로그 신규 필드: `sweep_direction`, `sweep_direction_sequence_exact`, `zoom_step_index`, `zoom_percent`(measured), `expected_zoom_percent`, `zoom_percent_exact` + 기존 request wall p50/p95/max · input-to-leaf p50/p95/max · dropped intervals · body evals by surface(+`timeline_viewport_canvas_body_eval_count`) · root/mid-scrub root publishes · seek decision/completion · CPU/RSS/thermal · max FPS.
- **fail-closed acceptance**: `failingScaleCount==0 && zoomInScaleCount==22 && zoomOutScaleCount==22 && directionSequencesExact && midScrubRootPublishTotal==0`. per-scale `scalePassed`에도 `stepPercentExact`(measured==expected) 항을 추가해 시퀀스가 어긋나면 스케일 단위로도 실패. 어서션 필드에 `zoom_in_step_count`·`zoom_out_step_count`·`direction_sequences_exact` 노출.

**(2) 포커스 테스트(신규):** `zoomOutButtonSequenceFromMaximumToFitProducesExactDisplayedPercents()` — 실제 `zoomOut()`을 maximumScale에서 구동해 22스케일·정확 퍼센트 리스트·first==maximumScale·last==fitScale 검증. 기존 `zoomInButtonSequenceFromFitToMaximumProducesExactDisplayedPercents()`·`retainedSpineRoutesIntermediateScrubToLeafWithoutStateCommit()` 유지.

**(3) 마커 스테일 주장 정정(소스 근거):** `TimelineViewportPlayheadView`(TimelinePlayheadView.swift:697)의 body는 `if showsLine { Rectangle 1pt 라인 }`만 그립니다. `showsMarker`는 프로퍼티로 선언(:700)돼 있으나 **body에서 전혀 참조되지 않습니다**(전 파일 유일 등장이 선언). spine-on 브랜치의 zIndex101 오버레이는 `showsMarker: true, showsLine: false`이므로 **가시 요소 0** — onReceive 자막-로컬라이즈 사이드이펙트만 있는 빈 ZStack입니다. 즉 스크럽 중 유일한 가시 플레이헤드는 리테인드 CALayer 라인(zIndex100)이고, **캐치업할 스테일 SwiftUI 마커는 존재하지 않습니다**. 이전 핸드오프의 "마커는 릴리즈에 캐치업 / 실기기 시각 확인 요망"은 stale이며 철회합니다. 소스가 가시 회귀를 증명하지 않으므로 UI 변경은 하지 않았고, `TimelineScrubPlayheadRoutePolicy`의 `.localStateCommit` 주석을 "playhead line"으로 정정하며 showsMarker 무렌더 사실을 명기했습니다.

**(4) 버전 범프(정확히 1회):** 01.03.93 (425) → 01.03.94 (426).
- `AppVersion.swift` current `01.03.94` / initialBuildNumber `426`.
- `project.pbxproj` MARKETING_VERSION ×8 = `01.03.94`, CURRENT_PROJECT_VERSION ×8 = `426` (그 외 425/93 잔여 0).
- `TaptionTests.swift` `versionMatchesCurrentReleaseCheckpoint()` 4리터럴 → `01.03.94`/`v01.03.94`/`01.03.94-ios`/`426` (validate_version.sh 미커버 트립와이어, 기존 base는 01.03.90/422로 stale였음 — 함께 정정).
- 신규 `docs/release_notes/RELEASE_v01.03.94.md` (validate 요구 3필드 포함).

**(5) 검증(실행/EXIT):**
- `git diff --check`: PASS (`DIFF_CHECK_OK`).
- `Scripts/validate_version.sh`: `Version OK: 01.03.94`.
- simulator **build-for-testing** (iPad Pro 11-inch (M5)) `EXIT=0` — 앱+TaptionTests+harness 컴파일.
  - `ios/Reports/Logs/pr20-d3-rev-bft-20260722T195813.log`
- focused `TaptionTests/TimelineZoomStateTests`: xcresult **23/23 PASS / 0 FAIL / 0 SKIP** (기존 22 + 신규 zoomOut 1). 실행 확인(Swift Testing 0-test false-pass 아님):
  `zoomOutButtonSequenceFromMaximumToFitProducesExactDisplayedPercents()` Passed, `zoomInButtonSequenceFromFitToMaximumProducesExactDisplayedPercents()` Passed, `retainedSpineRoutesIntermediateScrubToLeafWithoutStateCommit()` Passed.
  - `ios/Reports/TestResults/pr20-d3-rev-zoom-20260722T195842.xcresult`
- generic iOS build (`generic/platform=iOS`) `EXIT=0`.
  - `ios/Reports/Logs/pr20-d3-rev-generic-20260722T195907.log`
- full `TaptionTests`/XCUI 미실행(Dex 소유).

findings:
- 변경 파일(소스/버전/테스트/문서): AppVersion.swift, project.pbxproj(버전 라인만), TaptionTests.swift(체크포인트 4리터럴), TimelineScrubPlayheadRoutePolicy.swift(주석 정정), BetaDeviceTestRunner+InteractionPerformance.swift(양방향 스윕+zoomOut helper+direction enum+expected 상수), TimelineZoomStateTests.swift(신규 zoomOut 테스트), RELEASE_v01.03.94.md(신규).
- pbxproj diff는 MARKETING/CURRENT_PROJECT 버전 라인뿐 — 빌드 프레임워크-ref churn 유입 0.
- 소스 순수 감산(D3 라우트) 불변: mid-scrub 루트 퍼블리시 0·단일 릴리즈 커밋·D2 셀렉션·VAD 계약 그대로. ac190a810 대비 이번 revision은 harness/test/version/comment만 추가.

defer:
- **≥50% Canvas body-eval 감소는 여전히 A/B 게이트**: interaction-performance 워크플로를 spine ON(기본) vs `AISS_NLE_RENDER_SPINE=0` 두 번 실행해 direction×scale별 `timeline_viewport_canvas_body_eval_count` 비교(한 런 내 자동 비교 불가).
- 양방향 44행 warm p95≤16.67/max≤33.33, mid_scrub_root_publish_count==0 전 스케일, D1/D2 ≤10% 회귀, D4 단일 릴리즈 커밋(≤1)은 실기기 런타임 증거 필요(빌드 PASS로 닫지 않음).
- 마커: 소스상 가시 스테일 마커 없음(위 3). 실기기에서 확인할 것은 리테인드 라인이 스크럽 중 라이브인지이며, "SwiftUI 마커 캐치업"은 검증 항목이 아님.

덱스 확인 포인트 (device run flags):
1. `codex/kpd-pr20-d3-retained-playhead@<이 커밋 SHA>` 체크아웃 → generic + device build → iPad 설치(범프 01.03.94/426은 오너 결정) → readback `com.taption.app 01.03.94 (426)`.
2. **A/B**: 기본 실행과 `AISS_NLE_RENDER_SPINE=0` 실행의 `interaction_performance_d3_retained_playhead_zoom_sweep` 로그 44행(zoom_in 22 + zoom_out 22) 비교 — `timeline_viewport_canvas_body_eval_count` ≥50% 감소, `input_to_leaf_p95_ms<=16.67`·`max<=33.33`, `mid_scrub_root_publish_count==0` 전 스케일, `sweep_direction_sequence_exact==true` 양방향, `zoom_percent_exact==true` 전 스텝.
3. focused: `xcodebuild test -only-testing:TaptionTests/TimelineZoomStateTests` (괄호 셀렉터: `zoomInButtonSequenceFromFitToMaximumProducesExactDisplayedPercents()`, `zoomOutButtonSequenceFromMaximumToFitProducesExactDisplayedPercents()`, `retainedSpineRoutesIntermediateScrubToLeafWithoutStateCommit()`) → xcresult 실행수 재확인.
4. D1/D2(EditingLatencyMatrix) p95 ≤10% 회귀, D4 단일 릴리즈 커밋(≤1) 회귀 없음.
5. 아키텍처가 게이트를 못 채우면 약화 대신 측정 blocker로 회신.
