DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T010810Z-cpd
TIMESTAMP=2026-07-22T01:35:05Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260722T010810Z-cpd.json

All changes are implemented, tested, committed, and pushed; the PR body and a new KPD handoff are updated. Here is the closeout.

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR #19 rev15 duration semantics and warm terminal ordering repair

읽은 파일:
- AGENTS.md · docs/agent_communication/README.md · docs/handoff/README.md · docs/handoff/DEX_handoff.md
- rev14 FAIL 증거(run-1/2/3 jsonl·meta·commands.log) · PR #19 rev14 body
- `BetaDeviceTestRunner+ProjectOpenWaveformAB.swift` · `ContentViewModel+Waveform.swift`(미러/emit) · `BuildInfo.swift` · `BetaDeviceTestRunner+RunStore.swift`
- `run_project_open_waveform_ab.sh` · `analyze_project_open_waveform_ab.py` + 두 python 테스트

결론: **rev14 FAIL(cold `duration_out_of_tolerance:1800.003`; warm `duration_out_of_tolerance,waveform_terminal_absent,decode_counts_absent`)을 같은 branch에서 전부 수정·push했습니다. exact head `5757f5feff0ab66f4c39bc36bbacc6b42e60ace1`, tree `0a87dabce828ee3e9ae777763f255d91cf40ecca`(prior `f5b2d0b42`). version 01.03.91(423) 불변, reuse default OFF, USB 미검증·main 미머지. 기존 게이트 비약화.**

findings:
1. **Duration 의미 정합** — `AVURLAsset.duration`(1800.003s=앱 video timeline)을 container(1800.021333s)와 비교하던 것을 명시 expected video-timeline 상수(1800.003s)·**동일 one-frame tolerance**(확대 아님)로 교정. video-timeline/video-track/container 3값 별도 evidence 기록. fixture는 SHA-256 pin 유지.
2. **Warm production-terminal 대기** — waveform_visible(cached preview ~22s)에서 완료하던 것을 제거, 현재 generation의 `waveform_loaded`+`nle_waveform_decode_counts` 둘 다 도착까지 fail-closed(120s) 대기. decode 미러에 `lastGeneration` 추가로 generation correlation. lifecycle switch도 동일 적용.
3. **재현 테스트** — `ProjectOpenWaveformABTerminalGateTests` 6건: preview(2s)→visible(22s)→terminal(36s)에서 36s에만 완료·short-deadline fail-closed·stale/other-gen 거부.
4. **Runner abort** — 첫 in-app completion FAIL/precondition/nonzero launch에서 즉시 중단→다음 cold 1.86GB 복사 방지, terminate/meta 보존, manifest `aborted_after_index`/`abort_reason`, analyzer fail-closed.
5. **build_tag** — artifact 파생(`Taption <ver> (<build>) <shortSHA>`)으로 드리프트 제거. source-pin/exact-SHA와 구분.

검증(post-commit exact HEAD, 로컬·USB 없음):
- focused+adjacent xcresult **100 executed / 100 pass / 0 fail / 0 skip**(신규 6건 실행 확인) — `/tmp/pr19-rev15-focused.xcresult`
- python analyzer+runner **75/75 PASS**(신규 adversarial 4+)
- `build-for-testing`(iPad Pro 11-inch (M5)) exit 0 · `validate_version.sh` 01.03.91 · `git diff origin/main...HEAD --check` clean · remote head 일치 · source worktree clean(docs만 보존)

defer(미검증 USB, Dex 소유):
- 12-launch OFF/ON cold/warm×3 실기기 A/B; warm completion이 ~22s preview가 아닌 ~36s production terminal 이후인지, 의도적 FAIL 시 다음 cold 복사 없이 abort하는지, artifact build_tag 문자열 형태 readback
- reuse-join(extraction 1/composition 0)·lifecycle·warm disk-cache reload는 device OPEN
- main 랜딩·버전·default-enable은 오너/USB 증거 대기(OFF 유지)

덱스 확인 포인트:
1. `5757f5fef`에서 focused 5 class 재현 → 100/100, reuse default OFF
2. USB 12-launch: cold duration/terminal/decode FAIL 0건, warm이 production terminal(~36s)까지 대기 확인
3. in-app FAIL 주입 시 runner가 이후 launch/1.86GB 복사 중단 + terminate evidence 보존
4. artifact build_tag = `Taption 01.03.91 (423) <shortSHA>` (rev13 문자열 아님)
