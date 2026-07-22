DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T204931Z-cpd
TIMESTAMP=2026-07-21T21:25:39Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260721T204931Z-cpd.json

All four findings resolved, evidence collected post-commit at the exact SHA, and the PR body + handoff updated.

DEX_REVIEW_READY
역할: 크피디 구현 팀원
범위: PR19 Dex STATIC FAIL revision 7 — synchronous timing, independent NTSC composition PCM oracle, deinit terminal, exact-SHA evidence and PR body

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md, docs/handoff/DEX_handoff.md
- rev6 authoritative comment (#issuecomment-5038899917)
- `ContentViewModel+Waveform.swift`, `ContentViewModel.swift`, `ContentViewModel+NLERuntimeMedia.swift`, `NLECompositionWaveformSynthesizer.swift`, `WaveformPeaks.swift`, and the three target test files

결론: rev6의 4개 blocking finding을 같은 branch에서 수정하고 새 head **`d0ec501a085a041b4afa9d065d9fda5d4ea4c899`**로 push했습니다. version **01.03.91 (423)** 유지, reuse feature **default OFF** 유지. 최종 commit 이후에만 exact 증거를 수집했고 worktree는 전·후 모두 clean, local == remote == PR head == d0ec501a입니다. USB/device/main merge는 하지 않았습니다.

findings (수정):
- **P1-1**: per-generation `NLEReuseTimingState`(lock-guarded)를 arm 시 생성·task가 stage마다 stamp → synchronous supersede winner(in-arm + `cancelInFlightNLESourceReuse`)가 real `source_await_elapsed_ms`/`synthesis_elapsed_ms`(미시작=0+`stage_started=false`)/`end_to_end_elapsed_ms`를 terminal에 기록, late finalizer double-log 없음. pure seam + production supersede test.
- **P1-2**: 동일-PCM oracle 대체 → 구분되는 source PCM 2개 + trim/reorder/gap을 sample domain에서 독립 구성한 composition PCM을 별도 downsample한 expected와 FULL count/every bucket/final endpoint 비교, 30000/1001·60000/1001, mapping 복사·min(count) 없음. speed는 deterministic reject→decode fallback 별도 증명.
- **P2**: deinit이 `performNLEDeinitTerminalTeardown`(clear/close/exit와 동일 path)로 composition terminal 1 / source-reuse terminal 1 / retained release / readiness cancel / 모든 handle nil.

증거 (post-commit, exact): git diff --check PASS, validate_version PASS(01.03.91), build-for-testing exit 0(iPad Pro 11" M5 / iOS 26.5 / UDID D911DDC7…), focused **68/68**, adjacent **22/22**, 0 fail/0 skip. manifest: `ios/Reports/TestResults/pr19-rev7-manifest-20260721T212323Z.json`. handoff: `docs/agent_communication/sentinel/handoffs/20260721T212457Z-cpd-pr19-dex-fail-revision-7.md`. PR body는 rev7로 갱신(exact head/current base/authoritative acceptance/exact evidence/USB unverified).

defer: physical open-delay 측정(reuse ON, USB iPad build/install/readback + 30m/1000 A/B) — 남은 유일한 gate, KPD 범위 밖.

덱스 확인 포인트:
1. `git ls-remote origin kpd/project-open-waveform-reuse` == d0ec501a (PR head exact) 재확인.
2. focused 3 suites 68/68(괄호 selector) + adjacent 2 suites 22/22 재현, flag default OFF.
3. reuse ON에서 physical open-delay 측정.

참고: 진행 중 `/tmp` ENOSPC로 stale Xcode DerivedData 54개(~49G)를 정리해 최근 4개만 남겼습니다(동시 세션의 활성 빌드는 mtime 기준 보존).
