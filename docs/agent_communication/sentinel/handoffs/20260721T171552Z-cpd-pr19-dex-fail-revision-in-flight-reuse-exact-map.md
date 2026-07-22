DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T171552Z-cpd
TIMESTAMP=2026-07-21T17:37:11Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260721T171552Z-cpd.json

All verified: main HEAD unchanged (`ea61e1194`), dirty worktree preserved, PR #19 OPEN at new head `6e3682c58`, base `main`, not merged. Here is the handoff response.

---

DEX_REVIEW_READY
역할: 크피디 구현 팀원
범위: PR19 Dex FAIL revision: in-flight reuse, exact mapping, cancellation, off-main bounded synthesis

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md, docs/handoff/DEX_handoff.md
- 근거 handoff: 20260721T170549Z-cpd-423-...candidate-pr.md, 20260721T163528Z-cpd-p0-...source-sp.md
- 대상 5소스 + AISSProjectMappedClip + WaveformPeaks/FrameClockSync + 3 테스트 파일

결론: **exact head `6cb51c4df`에서 8개 Dex FAIL 지적을 모두 수정하고 새 head `6e3682c58`을 PR #19에 push했습니다. main 미머지, 버전 01.03.91 (423) 유지(범프 없음), 기존 dirty main worktree 비접촉(HEAD `ea61e1194` 그대로). build-for-testing SUCCEEDED, focused 25/25 PASS. 기기 성능·installed-app A/B는 미검증(Dex).**

findings (요청 항목별):
1. **C1 즉시 cancel + terminal 1회** — `cancelInFlightNLEMultisourceComposition(reason:superseding:supersedingGeneration:)` 신규. task/pending playback/readiness observation을 cancel-release하고 `nle_multisource_composition_superseded` **정확히 1회**(guard로 idempotent). `beginMediaLoadSession`(project switch)과 rebuild supersede 경로 양쪽이 같은 헬퍼 사용 → 이중 로그 없음.
2. **C2 in-flight reuse** — `WaveformAsyncLoader.residentOrInFlightSourcePeaks(forCacheKey:)` + memoizer `joinInFlightExtraction`. source 추출이 in-flight이면 그 추출에 **join**(composition decode 시작 안 함), 최신 waveformRequestID에만 publish. 테스트: 동일 source 동시 load 추출 1회, in-flight join 시 추출 1회·`wasInFlight=true`.
3. **C3 rational mapping** — timeline 분율을 clip의 **timeline/source span 비율**로 매핑(raw 1:1 offset 폐기). fps 상이·scaled duration 정확 일치. endpoint를 마지막 프레임으로 clamp → full-span gap 0. 테스트: 2× speed, slow-motion, 60000/1001 non-integer, endpoint gap 0.
4. **C4 overlap** — timeline 겹침 감지 시 `.overlappingClips` 거부 → composition decode fallback. 테스트: `testOverlappingClipsFallBackToDecode`.
5. **C5 off-main + O(points+clips)** — synthesis를 `Task.detached`로 main actor 밖 실행, 단조 cursor 사용. `Synthesis.complexitySteps`가 `points+clips`로 bound. 테스트: 30분(96k points)/300 clips off-main, `complexitySteps ≤ points+clips+4`.
6. **C6 stale cleanup** — 두 stale 분기가 pending playback + in-flight를 모두 generation-safe clear.
7. **C7 ready 진실화** — 1초 polling 제거, `currentItem.status` **KVO/async observation**(bounded 45s). 21.7s ready도 terminal `ready`로 기록(premature timeout 아님). 순수 `resolveNLEPlayerReadiness` reducer 유닛테스트(21.7s ready / failed / cancel-preempt / timeout-after / no-early-timeout).
8. **C8 rollback gate** — one-shot `nle_multisource_waveform_source_reuse_flag`로 `AISS_NLE_WAVEFORM_SOURCE_REUSE` ON/OFF 명시. 기본 OFF(안전) 유지, 421 `AISS_WAVEFORM_PARALLEL_DECODE` + serial fallback 비접촉.

검증:
- `git diff --check` PASS
- `Scripts/validate_version.sh` PASS (`Version OK: 01.03.91`)
- simulator **build-for-testing (iPad Pro 11" M5) SUCCEEDED (0 errors)**
- focused **25 executed / 25 PASS / 0 FAIL** — xcresult 실행수 확인:
  - `TaptionTests/NLECompositionWaveformSynthesizerTests` — **13** (single/trim/cut-gap/reorder/missing/different-source/degenerate/gate + scaled-2x/slow-motion/60000-1001/overlap-fallback/large-off-main-bound)
  - `TaptionTests/WaveformSourceReuseDedupTests` — **4** (same-source-once/bounded + concurrent-in-flight-once/resident-or-inflight-join)
  - `TaptionTests/NLEPlayerReadinessTruthTests` — **7** (ready-truth/status-map + ready-21.7s/no-early-timeout/failed/cancel-preempt/timeout-after)
  - `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` — **1**
  - xcresult: `ios/Reports/TestResults/pr19-rev-focused-023421.xcresult`, `pr19-rev-versioncheck-*.xcresult`
- full `TaptionTests`/XCUI/device 미실행(범위 밖·Dex 소유).

defer / 미검증(명시):
- 기기 open-delay 수치·installed-app A/B: 미검증. reuse decode-avoidance는 여전히 `AISS_NLE_WAVEFORM_SOURCE_REUSE` 기본 OFF.
- getenv는 릴리즈 설치본에서 항상 OFF → 순수 installed-app 토글은 scheme env(시뮬/XCUITest) 또는 후속 UserDefaults 승격 필요. ON exact-SHA PASS 후 default-enable은 이 단일 flag만 뒤집으면 되는 rollback gate.
- criterion 4 byte-parity 아님(coverage/cut-frame/duration 정합만 순수 테스트로 증명); 실기기 시각 parity는 Dex.

덱스 확인 포인트:
1. `kpd/project-open-waveform-reuse@6e3682c58` 최신에서 build/install → readback `com.taption.app 01.03.91 (423)` (버전 미범프, 새 코드 담긴 동일 423).
2. 위 4 selector(괄호 포함) 재실행 → 25/25, xcresult 실행수 확인.
3. A(기본 ON) 기기 로그: `nle_multisource_composition_superseded`(전환 시 1회·refs cleared), `nle_multisource_player_ready`의 `observation=status_kvo`·`ready_elapsed_ms`(21초+ 케이스 terminal), 빠른 프로젝트 전환 시 stale publish 0.
4. B(`AISS_NLE_WAVEFORM_SOURCE_REUSE=1`): `nle_multisource_waveform_source_reuse_flag status=on` + `nle_multisource_waveform_source_reused`(`source_awaited_in_flight` 포함, composition decode skip), 다른 source 시 `..._source_reuse_fallback`. canonical fixture 30분 HEVC/AAC `taption-perf-30m.mp4`(230239eb…) + 1000 cues SRT(24e8386e…)로 OFF vs ON `waveform_loaded elapsed_ms`·ready 도달 시각 비교.
5. main 랜딩 여부는 오너/Dex 판단(현재 OPEN·미머지).
