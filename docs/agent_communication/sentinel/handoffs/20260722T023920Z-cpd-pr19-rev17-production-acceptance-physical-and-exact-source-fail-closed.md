DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR #19 rev17 production acceptance runner physical-device and exact-source fail-closed repair

읽은 파일:
- AGENTS.md
- docs/agent_communication/README.md
- docs/handoff/README.md
- docs/handoff/DEX_handoff.md (top continuity)
- /private/tmp/taption-dex-pr19-rev14-verify/ios/Reports/Logs/dex-pr19-rev16-static-fail-20260722T022311Z.md
- ios/Scripts/run_project_open_waveform_ab.sh
- ios/Scripts/analyze_project_open_waveform_ab.py
- ios/Scripts/run_beta_device_test.sh (devicectl raw-evidence surface)
- ios/Scripts/test_run_project_open_waveform_ab.py
- ios/Scripts/test_analyze_project_open_waveform_ab.py

결론: **rev16 exact head `904e6ef4e48f1805a2694aa3e7a1b502707eb30c`의 STATIC FAIL 4개 P1을
모두 제거해 rev17을 브랜치 `kpd/project-open-waveform-reuse`에 커밋했습니다. 버전은
`01.03.91 (423)` 유지, reuse 기본 OFF 유지, rev16의 닫힌 lifecycle exact wait / exact
`(generation, requestID)` / SHA mismatch rejection / mandatory duration semantics는 전부
비접촉 보존했습니다. main/USB/merge는 하지 않았습니다.** Python focused/adversarial
`104/104 PASS`(rev16 96 + 순증 8), `git diff --check` clean, `validate_version.sh`
`01.03.91 PASS`, arm64 generic build 결과는 아래 커밋 라인에 기록합니다.

## rev16 4개 P1 → rev17 수정

### P1 #1 — dirty-source acceptance가 caller-bypassable (요청 1)
- `AB_ALLOW_DIRTY_SOURCE` 및 모든 dirty-source bypass를 러너에서 **완전 삭제**. clean-source
  게이트는 이제 무조건 실행되며 override 경로가 없다.
- git 명령 자체 실패를 clean으로 취급하지 않음: `status --porcelain ... 2>/dev/null || true`를
  `if ! dirty_source="$(git ... status --porcelain ...)"; then exit 7`로 교체하고, submodule도
  `if ! submodule_status="$(git ... submodule status --recursive)"; then exit 7`로 fail-closed.
  (submodule의 `grep '^[+U]' || true`는 git 오류가 아니라 "dirty 없음" no-match이므로 유지.)
- 테스트: dirty **success** 테스트(`test_dirty_source_override_allows_run`) 삭제. 대신
  - `test_no_dirty_source_override_exists`: `AB_ALLOW_DIRTY_SOURCE=1`을 줘도 dirty면 exit 7,
    manifest 미생성(negative).
  - `test_git_status_command_failure_fails_closed`: `git status`만 128로 실패하고 `rev-parse HEAD`는
    성공하는 git shim으로, status 명령 실패가 exit 7로 fail-closed됨을 실측.
  - `test_clean_source_gate_is_fail_closed_in_source`: 소스에 override 부재 + status/submodule에
    error-swallowing 부재 + 확장 pathspec 존재를 정적 보장.

### P1 #3 — build inputs가 clean 게이트 밖 (요청 2)
- `SOURCE_CLEAN_PATHSPECS`를 acceptance build가 링크하는 로컬 입력 전체로 확장:
  `Taption TaptionTests TaptionTestsApp TaptionUITests Scripts Packages ThirdParty Config
  taption.xcodeproj`. (rev16은 Packages/ThirdParty/Config 및 test-host/UI-test 타깃을 누락.)
- 테스트: `test_dirty_tracked_each_gated_path_class_fails_closed`,
  `test_untracked_each_gated_path_class_fails_closed`가 9개 path class 각각에 대해
  tracked/untracked dirty → exit 7을 subTest로 검증(temp repo에 각 dir tracked seed `.gate_seed`
  추가). 기존 docs/Reports 비게이트 테스트는 유지.

### P1 #2 — live USB driver가 synthetic driver로 교체 가능 (요청 3)
- 프로덕션 acceptance 명령은 `RUN_BETA_DEVICE_TEST_BIN` / `REMOTE_NAMESPACE_PROBE_BIN`을
  **읽지 않는다**. 새 `AB_INTERNAL_TEST_HARNESS` 게이트로:
  - production(`AB_INTERNAL_TEST_HARNESS` 미설정): 두 seam을 canonical `$SCRIPT_DIR`의 커밋된
    기본 실행파일로 **무조건 고정**하고, regular+executable 및 canonical path를 검증(불충족 시 exit 2).
    fake DEVICE_ID + fake runner는 선택 자체가 불가.
  - test harness(`AB_INTERNAL_TEST_HARNESS=1`): synthetic runner/probe seam 허용하되 run을
    `harness_mode="test"`로 스탬프. Synthetic 파이프라인 테스트는 이 test-only 진입점에서만 구동되며
    production 명령이 선택할 수 없다.
- analyzer는 `production_acceptance = (harness_mode=="production" and not failures)`를 산출.
  synthetic 실행은 pipeline `pass`가 참이어도 `production_acceptance=false`이므로 acceptance PASS로
  둔갑 불가.
- 테스트: `test_production_command_cannot_select_fake_runner`(정적: override 기본값이 harness
  분기 안에만 존재, production 분기는 커밋 경로 literal),
  `test_synthetic_pipeline_is_not_a_production_acceptance`(harness_mode="test",
  production_acceptance False).

### P1 #4 — production live proof에 physical USB provenance 강제 (요청 4)
- 러너가 production에서 raw `xcrun devicectl list devices`를 캡처해 `device-listing.log`로 남기고
  DEVICE_ID 포함 여부를 확인, manifest에 `harness_mode` + `device_identity{device_id, listing_log,
  listing_present}`를 불변 기록.
- analyzer 새 `check_physical_provenance`: production 모드에서
  - connected device가 raw device listing에 확인될 것,
  - 매 launch의 raw `run-<i>/device-launch.log`,
  - build launch(run-1)의 raw `device-build.log` / `device-install.log` /
    `device-installed-app.log`(build/install/readback)
  가 각각 존재·비어있지 않을 것을 **필수 검증**. 단순 JSON echo로는 통과 불가.
  (host terminate는 기존 folded devicectl terminate acknowledgement 게이트로 커버.)
  test harness에는 USB가 없으므로 `harness_mode="test"`면 이 게이트를 건너뛰고 run을 non-production으로
  표시.
- 테스트: `test_analyzer_production_mode_requires_raw_device_evidence`(runner 테스트) 및
  `test_production_mode_without_raw_device_evidence_fails_closed`(analyzer 테스트): synthetic
  manifest를 `harness_mode="production"`로 바꾸면 physical provenance 실패로 `pass=false`,
  `production_acceptance=false`.

## 보존(비접촉)
- lifecycle close/switch/exit + terminal exact `(generation, requestID)` 상관, SHA mismatch
  rejection(TAPTION_BUILD_COMMIT_SHA != HEAD → exit 2, spoof seam 부재), mandatory duration
  semantics(video-timeline vs container), rev13~rev15 게이트(no-stale-remote, host-terminate
  acceptance, launch-status, in-app completion abort, streaming host hash)는 그대로.
- 버전 `01.03.91 (423)`, reuse 기본 OFF, 제품 Swift 소스 비접촉(변경은 Scripts 3파일 + 테스트 2파일뿐).

## 검증 (KPD, 이번 rev17)
- `python3 -m unittest Scripts.test_run_project_open_waveform_ab
  Scripts.test_analyze_project_open_waveform_ab`: **104/104 PASS** (rev16 96 → +8 순증).
- `Scripts.test_probe_remote_cold_namespace` + `Scripts.test_validate_reused_beta_device_fixture`:
  12/12 PASS(회귀 없음).
- `bash -n` PASS, PLAN_ONLY 스모크 launches=12/builds=1, `git diff --check` clean,
  `validate_version.sh` `Version OK: 01.03.91`.
- arm64 generic iOS build(regression guard, Scripts만 변경): 결과는 커밋/PR body에 기록.

## 덱스 확인 포인트 (PR #19 rev17)
1. exact head는 이 커밋 SHA(아래 PR body 갱신). production 명령으로 fake DEVICE_ID+fake runner를
   줘도 acceptance analysis `production_acceptance=true`를 합성할 수 없음을 재확인.
2. 실제 연결 iPad에서 production 실행 시 `xcrun devicectl` raw 로그
   (device-listing/build/install/readback/launch)가 남고 analyzer가 이를 필수 검증하는지 확인.
3. 확장된 clean-source 게이트(9 path class)와 dirty-override 부재로, 어떤 build-linked 로컬 입력이
   dirty여도 exit 7로 fail-closed되는지 확인.
4. main/USB/merge 금지 유지. 승인은 오너/Dex 몫.
