DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T221046Z-cpd
TIMESTAMP=2026-07-21T22:37:38Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260721T221046Z-cpd.json

Everything is committed, pushed, verified, and the PR body is updated. Final handoff:

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR19 revision 10: canonical 30m/1000 Files source-reuse device A/B instrumentation

읽은 파일:
- AGENTS.md · docs/agent_communication/README.md · docs/handoff/README.md · docs/handoff/DEX_handoff.md
- Dex 게이트 코멘트 5039536558 (STATIC PASS / DEVICE A/B BLOCKED)
- WaveformAsyncLoader.swift · ContentViewModel+Waveform.swift · run_beta_device_test.sh · WaveformSourceReuseDedupTests.swift (+ 인접 provenance/transfer/flag 경로)

결론: **Dex가 지목한 device-gate blocker(Files 소스가 `nlePrimarySourceWaveformCacheKey`를 안 잡음 + 스크립트가 reuse 플래그 미전달)를 rev10에서 bounded seam으로 닫아 같은 브랜치 `kpd/project-open-waveform-reuse`에 push했습니다. 새 head `3d1998b689c9c39168f0110705b32dc4bd9fe2dc` (prior `b26438766`). version `01.03.91 (423)` 불변, reuse default OFF 유지, USB/main merge 없음.**

findings:
1. **파일 캐시 정체성(#1, 제품)** — 파일-URL primary 소스가 `WaveformAsyncLoader.fileCacheKeyBase`(standardized path+size+mtime, 공유 memoization 네임스페이스)를 그대로 `nlePrimarySourceWaveformCacheKey` + `.primarySource` provenance로 채택. 이제 composition reuse가 동일 in-flight 디코드에 join. reuse는 여전히 `isNLESourceReuseEnabled`(OFF 기본) 게이트 — OFF일 때 완전 무동작. Photos 정체성·wrong-task/wrong-key 거부 보존. 샘플/FPS/시간매핑/스키마/컷/자막/undo/export/STT 불변.
2. **디코드/재사용 카운터(#3 핵심)** — 실제 디코더 경계(메모이저 extraction 클로저 + 비캐시 분기 4곳)에서 `WaveformDecodeCounters`가 source/composition별 started/completed를 bump. media-load 세션마다 reset(run-scoped), waveform-visible에서 `nle_waveform_decode_counts`로 emit(플래그 raw/effective, source cache identity hash, point count/PPS, clip/subtitle count). test-runner intent 추론 아님.
3. **스크립트 tri-state(#4)** — `run_beta_device_test.sh`가 `AISS_NLE_WAVEFORM_SOURCE_REUSE`·`AISS_WAVEFORM_PARALLEL_DECODE`를 DEX-105 계약대로 전달(unset→ENV_JSON에서 생략, explicit 0/1→검증+forward). 기존 plan/default byte-identical.
4. **12-launch A/B 러너+분석기(#5)** — `run_project_open_waveform_ab.sh`(OFF cold/warm+ON cold/warm ×3, plan-only가 12런치·빌드1회·warm이 paired cold 미디어 재사용·ON lifecycle 1건을 device 없이 증명) + `analyze_project_open_waveform_ab.py`(MP4/SRT SHA-256·1000큐·zero-execution·decode 모순·matrix shape에 fail-closed, JSON+TSV, per-run/grouped p50/p95/max·RSS/thermal/heartbeat/cache provenance).
5. **테스트(#6)** — Swift 2건 신규(file-key equality/size-mtime invalidation, decode-counter boundary+role) → focused3+adjacent2 **96/96 PASS**. python 신규/갱신 32건 PASS. 기존 production-order/placeholder-transfer/mismatch-refusal 테스트는 이미 존재·보존.

검증(로컬, USB 없음):
- `git diff --check` clean, `validate_version.sh` → `Version OK: 01.03.91`
- `build-for-testing` (iPad Pro 11-inch (M5)) → PASS exit 0
- focused 3 + adjacent 2 xcresult: **96 executed / 96 passed / 0 fail / 0 skip** (rev9 94 + 신규 2)
- python: flags 19 + runner 7 + analyzer 6 = 32 PASS
- manifest: `ios/Reports/TestResults/pr19-rev10-manifest-20260721T223659Z.json`
- HEAD==origin/kpd/project-open-waveform-reuse==`3d1998b68`, origin/main `4230b0182`, worktree clean

defer:
- **USB 기기 A/B(30m/1000 OFF/ON cold/warm 12런치) 전체 미실행** — Dex 소유. 러너 plan-only가 12런치·재빌드 없음을 이미 증명하므로 `PLAN_ONLY=1`로 확인 후 실기기 구동.
- **in-app DEBUG Swift beta plan의 canonical MP4/SRT staging + harness측 RSS/thermal/heartbeat covariate emission(#2, #3 device-side)** — 기존 `BetaDeviceTestRunner` staging 경로 + 이번 러너/분석기 위에 얹히는 device-only 조각이라 이월. immutable-fixture hash/cue 게이트는 분석기(host-side)에 이미 fail-closed로 구현됨.
- 제품 default 승격은 exact-SHA USB 증거 전까지 금지(rev10도 OFF 유지).

덱스 확인 포인트:
1. PR head `3d1998b68`에서 focused 3(신규 2 포함)+adjacent 2 재현 → 96/96, reuse flag default OFF 확인.
2. `PLAN_ONLY=1 bash ios/Scripts/run_project_open_waveform_ab.sh` → 12런치/빌드1회/warm 재사용/ON lifecycle 1건 검증 후 USB로 실런 → `analyze_project_open_waveform_ab.py`로 fixture SHA·1000큐·decode(ON→composition 0, OFF cold→composition≥1) 게이트.
3. `run_beta_device_test.sh`에 `AISS_NLE_WAVEFORM_SOURCE_REUSE=1` 전달 시 ON 경로가 실제로 exercise되는지(파일 정체성 채택 + reuse join) 실기기 로그로 확인.
