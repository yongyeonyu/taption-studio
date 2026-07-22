DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T212656Z-cpd
TIMESTAMP=2026-07-21T21:48:52Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260721T212656Z-cpd.json

역할: 크피디 구현 팀원
범위: PR19 Dex STATIC FAIL revision 8 — real NTSC frame/sample oracle, isolated deinit, rounded monotonic timing

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md, docs/handoff/DEX_handoff.md
- rev8 authoritative FAIL (#issuecomment-5039209033)
- ContentViewModel.swift, ContentViewModel+Waveform.swift, ContentViewModel+NLERuntimeMedia.swift, NLECompositionWaveformSynthesizer.swift, WaveformPeaks.swift, 3 target test files

결론: prior head `d0ec501a`의 rev7 STATIC FAIL 3건 + PR body를 같은 branch에서 수정하고 새 head **`2a5fa5dc1e5a799c0b2401f76662b6c0c2c7f062`**로 push했습니다. version **01.03.91 (423)** 유지, reuse feature **default OFF** 유지. 최종 commit 이후에만 exact 증거 수집, worktree 전·후 clean, local == remote == PR head. USB/device/main merge 없음.

findings (수정):
- **P1 (real NTSC PCM oracle)**: 두 NTSC 테스트를 real 48 kHz PCM + video-frame 좌표계로 재작성. fabricated 20-samples/bucket·default 2 kHz reducer·forced duration·frames-as-peaks·`sourceMediaFrameCount==peakCount` 전부 제거. 1875 real NTSC frames, distinct A/B 48 kHz PCM, sample-domain composition(gap+trim B+reorder trim A) 별도 downsample, FULL count/every bucket/final endpoint parity, `min()` 없음. `625/fps`가 48 kHz/96 pps에서 정수(unitSamples 1001000/500500, unitBuckets 2002/1001)임을 독립 증명. speed는 real time-stretch full-decode oracle로 aggregate-peak exact parity 불가(impulse source-peak 800 vs decode bucket 500) → deterministic `conservativeBucketsPresent` → decode fallback. synthesizer 식 미복사.
- **P2 (isolated deinit)**: `isolated deinit`(SE-0371)로 main/off-main 어느 executor 마지막 해제든 MainActor에서 shared terminal-aware teardown 정확히 1회. `Thread.isMainThread`·off-main direct-cancel·`assumeIsolated` 제거. main + off-main 마지막 해제 test 둘 다 통과(composition terminal 1 / source-reuse terminal 1 / retained release 1 / 전 handle cancel / late duplicate 0).
- **P2 (rounded timing)**: 모든 monotonic delta→ms를 `monotonicElapsedMilliseconds(from:to:)` 하나로 통일(nearest rounding, finite/nonnegative). `Int(delta*1000)` 제거. 100.02−100.0==20ms·sub-ms·negative·nonfinite·recorded/in-progress stage·stage≤endToEnd test 복원. 기존 4ms real-clock test 유지, exactly-one terminal 보존.

증거 (post-commit, exact `2a5fa5dc1`, clean): git diff --check PASS · validate_version PASS(01.03.91) · build-for-testing exit 0(iPad Pro 11" M5 / iOS 26.5 / UDID D911DDC7…) · focused **71/71**(27+26+18) · adjacent **22/22** · 0 fail/0 skip. suite-level selector + xcresulttool executed readback. manifest `ios/Reports/TestResults/pr19-rev8-manifest-20260721T214607Z.json`, handoff `docs/agent_communication/sentinel/handoffs/20260721T214815Z-cpd-pr19-dex-fail-revision-8.md`. PR body rev8 갱신(exact head/current base 4230b0182/exact counts/USB unverified).

defer: physical open-delay 측정(reuse ON, USB iPad build/install/readback + 30m/1000 A/B) — 남은 유일 gate, KPD 범위 밖. 연결 iPad 여전히 01.03.88 (420).

덱스 확인 포인트:
1. `git ls-remote origin kpd/project-open-waveform-reuse` == `2a5fa5dc1` 재확인.
2. focused 3 suites 71/71 + adjacent 2 suites 22/22 재현, flag default OFF.
3. isolated deinit off-main 경로 + reuse ON physical open-delay 측정.
