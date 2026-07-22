DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T022604Z-cpd
TIMESTAMP=2026-07-22T02:42:11Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260722T022604Z-cpd.json

All four rev16 P1 blockers are repaired, committed, and pushed. Final state verified: worktree clean, PR body + handoff index updated, no main/USB/merge.

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR #19 rev17 production acceptance runner physical-device and exact-source fail-closed repair

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md, docs/handoff/DEX_handoff.md
- /private/tmp/taption-dex-pr19-rev14-verify/ios/Reports/Logs/dex-pr19-rev16-static-fail-20260722T022311Z.md
- ios/Scripts/run_project_open_waveform_ab.sh, analyze_project_open_waveform_ab.py, run_beta_device_test.sh, test_run_project_open_waveform_ab.py, test_analyze_project_open_waveform_ab.py

결론: **rev16 exact head `904e6ef4e` STATIC FAIL의 4개 P1을 모두 제거해 rev17을 `kpd/project-open-waveform-reuse`에 커밋·푸시했습니다. exact head `ce2aae06cff2e1946a53aa75a572e43946a8bbb9`, tree `1705286d3fd20096a90cbcfecb153a749ae00023`, worktree clean. 버전 `01.03.91 (423)` 유지, reuse 기본 OFF 유지, rev16의 lifecycle exact wait / exact (generation,requestID) / SHA mismatch rejection / mandatory duration semantics 비접촉 보존. main/USB/merge 안 함.**

findings:
- **P1#1 (요청1)**: `AB_ALLOW_DIRTY_SOURCE` 및 모든 dirty-source bypass 완전 삭제 → clean-source 게이트 무조건 실행. `git status/submodule 2>/dev/null || true` → `if ! ...="$(git ...)"` fail-closed(exit 7). dirty-success 테스트 삭제, git-status-실패 shim negative 테스트 추가.
- **P1#3 (요청2)**: `SOURCE_CLEAN_PATHSPECS` 확장 = Taption/TaptionTests/TaptionTestsApp/TaptionUITests/Scripts/Packages/ThirdParty/Config/taption.xcodeproj. 9개 path class 각각 tracked+untracked negative 테스트.
- **P1#2 (요청3)**: production은 `RUN_BETA_DEVICE_TEST_BIN`/`REMOTE_NAMESPACE_PROBE_BIN`을 무시하고 canonical 커밋 실행파일로 고정·검증. seam은 `AB_INTERNAL_TEST_HARNESS`에서만 열리고 run을 `harness_mode="test"`로 스탬프 → analyzer `production_acceptance=false`. fake device+runner로 production PASS 합성 불가.
- **P1#4 (요청4)**: 러너가 raw `devicectl list devices` 캡처 + device_identity 기록. analyzer `check_physical_provenance`가 production 모드에서 device listing + per-launch `device-launch.log` + run-1 build/install/readback raw 로그를 필수 검증. JSON echo로 통과 불가.
- 검증: Python focused/adversarial **104/104 PASS** (rev16 96 → +8), probe/fixture 12/12, `git diff --check` clean, `validate_version.sh` 01.03.91 PASS, arm64 generic build exit 0. PR #19 body + 인덱스 Latest 갱신.

defer:
- AGENTS.md/ACTION_ITEMS.md 체크포인트 갱신은 main 랜딩 시점 작업이므로 미수행(feature-branch fail-closed 수정, 아직 미머지). 승인/USB/main은 오너·Dex 몫.
- 실제 USB 12-launch A/B와 physical raw-evidence 통과 검증은 Dex 소유(무연결로 미실행).

덱스 확인 포인트:
1. exact head `ce2aae06c`. production 명령에 fake DEVICE_ID+fake runner를 줘도 `production_acceptance=true` 합성 불가 재확인.
2. 실기기 production 실행 시 raw devicectl 로그(listing/build/install/readback/launch)가 남고 analyzer가 필수 검증하는지.
3. 9 path class × tracked/untracked dirty가 모두 exit 7 fail-closed되는지.
4. main/USB/merge 금지 유지.
