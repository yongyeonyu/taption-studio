DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T024501Z-cpd
TIMESTAMP=2026-07-22T03:20:56Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260722T024501Z-cpd.json

Everything is landed: source restructured, committed (`93f99d5b7`), pushed, PR body updated, handoff packet committed. The main worktree's unrelated dirty docs were untouched (I worked entirely in the PR worktree). Here is the review-ready summary.

---

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR #19 rev18 separate synthetic harness and single physical acceptance truth

읽은 파일:
- AGENTS.md
- docs/agent_communication/README.md
- docs/handoff/README.md
- docs/handoff/DEX_handoff.md (top continuity)
- /private/tmp/taption-dex-pr19-rev14-verify/…/dex-pr19-rev17-static-fail-20260722T024303Z.md (FAIL 근거)
- ios/Scripts/{run_,analyze_,test_run_,test_analyze_}project_open_waveform_ab.* , run_beta_device_test.sh (receipt 스키마)

결론:
rev17 STATIC-FAIL의 세 blocker를 **우회가 아니라 구조 분리**로 닫았습니다. 소스 전용(Scripts+tests), 버전 **01.03.91 (423)** 유지, reuse 기본 OFF. **main merge / USB / merge 없음** — USB acceptance는 Dex 소유·UNVERIFIED.

- Base(rev17 exact head): `ce2aae06cff2e1946a53aa75a572e43946a8bbb9`
- rev18 postcommit: HEAD `93f99d5b76f0cff471cfc6aa1797f4b38f0e2fad` / tree `4078904d7c588b11f981780fc141e4ae268d4072`, worktree clean, 브랜치 `kpd/project-open-waveform-reuse` push 완료, PR #19 body/handoff 갱신 완료.
- diffstat: 6 files, +1236 / −716 (production 스크립트 723→얇은 진입점).

findings:
1. **production 스크립트 synthetic 경로 완전 제거** — `run_project_open_waveform_ab.sh`는 committed runner/probe와 canonical identity를 hard literal로 pin, `AB_INTERNAL_TEST_HARNESS`·`RUN_BETA_DEVICE_TEST_BIN`·`REMOTE_NAMESPACE_PROBE_BIN`·`CANONICAL_*` 등 있으면 **시작 전 exit 2**. 어떤 env로도 fake runner/probe 선택 불가.
2. **synthetic = 별도 test-only driver** — 신규 `test_project_open_waveform_ab_harness.sh`가 공용 `lib/project_open_waveform_ab_pipeline.sh`를 직접 source(production 스크립트 비호출). analyzer 단일 성공정의: `pass == production_acceptance`, exit 0도 physical acceptance뿐. synthetic은 `shape_ok=true`지만 `pass=false`/nonzero.
3. **clean gate** — `git -c status.showUntrackedFiles=all status --porcelain=v1 --untracked-files=all`을 `GIT_CONFIG_GLOBAL/SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1`로 실행 → `status.showUntrackedFiles=no` 은닉 차단. status/submodule 실패 fail-closed. 음성테스트: hidden-untracked `Packages`/`ThirdParty`.
4. **hard pin** — hash/1000 cue/three duration/`60000/1001` override 불가(스크립트 literal + analyzer 상수).
5. **physical proof 구조화 devicectl JSON parse** — device-listing.json `connectionProperties.transportType`(USB transport, 없으면 fail-closed), per-run `device-launch.json` PID = same-run terminate PID, build launch installed-app bundle `com.taption.app`+exact version, raw build/install. nonempty text 불가, 누락 필드 fail-closed, parse 결과 `physical_provenance` evidence 보존.

검증:
- focused Python/adversarial 116/116 PASS (rev17 104 → +12); `git diff --check` clean; `validate_version.sh` 01.03.91; arm64 `build-for-testing`(EXCLUDED_ARCHS=x86_64) **PASS**.
- 전체 Scripts discovery의 26 pre-existing 실패는 pristine rev17과 동일(무관 모듈, 재현 확인) — 신규 테스트는 새 실패 0.

defer:
- USB 12-launch acceptance(실기기): Dex 소유·미실행. analyzer가 실제 devicectl JSON 스키마를 parse — 스키마 상이 시 fail-closed 방향이므로 원문 receipt와 함께 회신 요청.
- main integration / release 판단: 대표님·후속 지시 대기.

덱스 확인 포인트:
1. exact head `93f99d5b7`에서 focused Python 2종(116/116) + diff-check/validate_version/arm64 build 재현.
2. production 스크립트가 synthetic env 하나라도 있으면 exit 2 거부 + fake runner/probe 선택 불가 확인.
3. 실 USB acceptance 시 `device-launch.json`/`device-listing.json`(transportType) 구조화 parse가 실제 기기 스키마와 일치하는지, PID launch↔terminate bind 확인.
4. main/USB/merge 미진행 — 승인·머지는 별도 지시 대기.
