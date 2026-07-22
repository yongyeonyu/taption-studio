DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T013425Z-cpd
TIMESTAMP=2026-07-22T01:34:25Z

역할: 크피디 구현·최적화 팀원
범위: PR #19 rev15 duration semantics and warm terminal ordering repair

읽은 파일:
- AGENTS.md · docs/agent_communication/README.md · docs/handoff/README.md · docs/handoff/DEX_handoff.md
- PR #19 rev14 FAIL 증거: /private/tmp/taption-dex-pr19-rev14-verify/.../project-open-waveform-ab-dex-pr19-rev14-20260722T005719Z (run-1/2/3 jsonl·meta·commands.log)
- BetaDeviceTestRunner+ProjectOpenWaveformAB.swift · ContentViewModel+Waveform.swift(미러/emit) · BuildInfo.swift · BetaDeviceTestRunner+RunStore.swift
- run_project_open_waveform_ab.sh · analyze_project_open_waveform_ab.py (+ 두 python 테스트)

결론: **rev14 connected-USB FAIL을 같은 branch `kpd/project-open-waveform-reuse`에서 전부 수정해 push했습니다. exact head `5757f5feff0ab66f4c39bc36bbacc6b42e60ace1` (tree `0a87dabce828ee3e9ae777763f255d91cf40ecca`, prior rev14 `f5b2d0b42`). version 01.03.91 (423) 불변, reuse default OFF 유지, USB 미검증·main 미머지. remote head 일치.**

findings (수정 내용):
1. **Duration 의미 정합** — 앱 실제 video timeline = `AVURLAsset.duration`(1800.003s)인데 in-app plan/analyzer/runner가 container/audio(1800.021333s)와 비교해 한 프레임 모자라 FAIL. expected video-timeline 상수(1800.003s)를 명시하고 **동일한 tight one-frame tolerance** 유지(확대 아님). video-timeline·video-track(~1800.0023)·container/audio(~1800.021333) 세 값을 별도 evidence로 기록. fixture 정체성은 여전히 MP4/SRT SHA-256 pin.
2. **Warm production-terminal 대기** — plan이 waveform_visible(warm cached preview가 ~22s에 도달)에서 완료하던 것을 제거. 현재 load generation의 `waveform_loaded` terminal + `nle_waveform_decode_counts` 둘 다 도착할 때까지 fail-closed(120s) 대기 후 완료·기록. decode-counts 미러에 `lastGeneration` 추가해 terminal/decode를 generation으로 correlate. lifecycle switch도 동일하게 switch generation production terminal 대기.
3. **재현 테스트** — `ProjectOpenWaveformABTerminalGateTests`(6건): cached preview(~2s)→visible(~22s)→terminal(~36s) 시뮬레이션에서 완료가 ~36s에만 일어남(22s candidate 아님), 짧은 deadline fail-closed, stale/other-generation terminal·generation-mismatch decode 거부.
4. **Outer runner abort** — 첫 in-app completion FAIL(host exit 0 + status:failed) 또는 precondition/nonzero launch 시 즉시 break → 다음 cold ~1.86GB 복사 방지. per-run terminate/meta 보존, manifest `aborted_after_index`/`abort_reason` 기록, analyzer는 남은 로그로 fail-closed.
5. **build_tag** — `BuildInfo.buildTag`를 artifact 파생(`Taption <version> (<build>) <short compiledCommitSHA>`)으로 전환. hardcoded "rev13" literal 드리프트 제거. source-pin(`commitSHA`)·exact-SHA acceptance(`compiledCommitSHA`)와 구분되는 identity evidence.
6. **비약화 확인** — installed-app readback, exact/compiled-SHA binding, remote-namespace probe, host-terminate, fail-closed terminal+decode gate, 12-run topology 전부 보존.

검증 (post-commit exact HEAD, 로컬·USB 없음):
- focused+adjacent xcresult: **100 executed / 100 passed / 0 fail / 0 skip** (`/tmp/pr19-rev15-focused.xcresult`) — 신규 6 + WaveformSourceReuseDedup + NLECompositionWaveformSynthesizer + NLEPlayerReadiness + BetaDeviceTestRunStore. 신규 6건 실행 확인(0-test 아님).
- python analyzer+runner: **75/75 PASS** (신규 adversarial 4+: video-timeline≠container accepted, container-wildly-off fail, abort-on-completion-fail, abort-before-next-cold, no-abort-on-all-ok).
- `build-for-testing` (iPad Pro 11-inch (M5)) exit 0 · `validate_version.sh` → Version OK 01.03.91 · `git diff origin/main...HEAD --check` clean.
- HEAD==origin/kpd/project-open-waveform-reuse==`5757f5fef`, worktree source clean(docs만 dirty·보존).

defer / 미검증 USB (Dex 소유):
- 12-launch(OFF/ON cold/warm ×3) 실기기 A/B: cold는 이제 production terminal(~36s)에서만 완료·video-timeline duration 게이트 통과, warm은 ~22s preview를 지나 ~36s terminal까지 대기, runner는 첫 in-app FAIL에서 다음 cold 복사 전 abort.
- `AISS_NLE_WAVEFORM_SOURCE_REUSE=1` reuse-join(extraction 1/composition 0), project-switch/close-exit lifecycle, warm disk-cache reload는 device에서 OPEN.
- main 랜딩·버전 결정·default-enable은 오너/exact-SHA USB 증거 대기(rev15도 OFF 유지).

덱스 확인 포인트:
1. exact head `5757f5feff0ab66f4c39bc36bbacc6b42e60ace1`에서 focused 5 class(신규 포함) 재현 → 100/100, reuse flag default OFF.
2. USB 12-launch: cold duration_out_of_tolerance/terminal_absent/decode_absent 0건, warm completion이 waveform_visible(~22s)이 아니라 production terminal(~36s) 이후인지 per-run proof로 확인.
3. 의도적 in-app FAIL 주입 시 runner가 그 index 이후 launch/1.86GB cold 복사를 하지 않고 terminate evidence는 남기는지.
4. artifact build_tag가 rev13 문자열이 아니라 `Taption 01.03.91 (423) <shortSHA>` 형태인지 readback.
