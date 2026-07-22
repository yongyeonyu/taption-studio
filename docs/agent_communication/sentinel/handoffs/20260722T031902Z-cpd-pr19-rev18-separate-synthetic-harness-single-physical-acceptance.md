# 2026-07-22T03:19:02Z KPD → Dex — PR #19 rev18: separate synthetic harness / single physical acceptance truth

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR #19 rev18 separate synthetic harness and single physical acceptance truth

## 결론
rev17 STATIC-FAIL(https://github.com/yongyeonyu/taption/pull/19#issuecomment-5041231415)의
세 blocker를 **우회가 아니라 구조 분리**로 닫았습니다. 소스 전용(Scripts + tests),
버전 **01.03.91 (423)** 유지, reuse 기본 OFF. rev16/17의 lifecycle exact pair·duration·
no-dirty-override·expanded build-input gate는 보존. **main merge / USB matrix / merge 없음.**
USB acceptance는 여전히 Dex 소유·UNVERIFIED.

- Base(rev17 exact head): `ce2aae06cff2e1946a53aa75a572e43946a8bbb9`
- 브랜치: `kpd/project-open-waveform-reuse`

## rev18 구조 변경

1. **production 스크립트에 synthetic 경로가 전혀 없다.**
   `ios/Scripts/run_project_open_waveform_ab.sh`는 이제 얇은 production 전용 진입점이다.
   committed runner/probe를 무조건 pin하고, canonical fixture identity를 hard literal로 pin하며,
   synthetic-harness/override env(`AB_INTERNAL_TEST_HARNESS`, `RUN_BETA_DEVICE_TEST_BIN`,
   `REMOTE_NAMESPACE_PROBE_BIN`, `AB_RUNNER_BIN`, `AB_PROBE_BIN`, `CANONICAL_*`, `AB_HARNESS_MODE`,
   `AB_ALLOW_DIRTY_SOURCE`)가 하나라도 있으면 **시작 전에 exit 2로 실패**한다.
   `AB_INTERNAL_TEST_HARNESS` 분기·caller-selectable runner/probe는 완전히 제거됐다.

2. **synthetic 파이프라인은 별도 test-only driver로 이동.**
   신규 `ios/Scripts/test_project_open_waveform_ab_harness.sh`는 공용 라이브러리
   `ios/Scripts/lib/project_open_waveform_ab_pipeline.sh`를 **직접 source**하며 production
   스크립트를 절대 호출하지 않는다. fake runner/probe + synthetic fixture를 주입하고
   `harness_mode=test`로 stamp한다. 두 진입점이 같은 파이프라인 구현을 공유하므로 테스트는
   실제 production 로직을 그대로 검증한다.

3. **analyzer 성공 정의는 하나뿐.** `report.pass == production_acceptance`
   (`harness_mode=="production" and no failures`), process exit 0도 이때만. synthetic(no-USB)
   run은 `shape_ok=true`지만 `pass=false` + nonzero exit이라 fake device/runner로 acceptance
   PASS를 만들 수 없다. (`shape_ok`는 파이프라인 형태 검증용 별도 필드.)

4. **clean gate가 sanitized git env에서 untracked를 강제 열거.**
   `git -c status.showUntrackedFiles=all status --porcelain=v1 --untracked-files=all`을
   `GIT_CONFIG_GLOBAL/SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1`로 실행 → caller/global
   `status.showUntrackedFiles=no`가 untracked build input을 숨길 수 없다. status/submodule
   command 실패는 fail closed(exit 7).

5. **canonical identity = caller override 불가 hard pin.** media/SRT hash, 정확히 1000 cue,
   video-timeline/video-track/audio-container duration, `60000/1001`을 production 스크립트
   literal(+analyzer module 상수)로 고정. production은 override env를 거부. synthetic 상수는
   test-only driver/analyzer fixture에서만 사용.

6. **physical proof는 구조화 devicectl JSON parse.** 러너가 raw text + `--json-output` device
   listing을 모두 캡처. analyzer는 connected `DEVICE_ID` + host USB transport 증거
   (`connectionProperties.transportType`, unavailable이면 fail closed), 각 run의
   `device-launch.json` integer PID(= same-run terminate PID), build launch의 installed-app
   readback(bundle `com.taption.app` + exact version)와 raw build/install outcome을 parse·bind.
   nonempty text만으로는 통과 불가. 누락된 manifest identity/readback/receipt 필드는 fail closed.
   parse 결과는 `report.physical_provenance` evidence로 보존.

## KPD 검증 (이번 리비전)
- focused Python/adversarial: `test_run_project_open_waveform_ab` + `test_analyze_project_open_waveform_ab`
  **116/116 PASS** (rev17 104 → +12 net). 신규: production-mode 구조화 provenance happy path +
  missing launch PID / missing USB transport / device-absent-from-JSON / terminate≠launch PID /
  wrong installed bundle / missing build.log / missing readback record 음성, hidden-untracked
  `Packages`/`ThirdParty` clean-gate 음성, production 스크립트 synthetic-env 거부·hard-pin·
  test-driver 비호출 정적 보증.
- `git diff --check`: clean · `Scripts/validate_version.sh`: `01.03.91` PASS.
- arm64 `build-for-testing` (Debug, iOS Simulator, `EXCLUDED_ARCHS=x86_64`): **PASS** (Scripts-only).
- 전체 `ios/Scripts` discovery의 26 pre-existing 실패는 pristine rev17과 동일(무관 모듈, 재현 확인);
  신규 +12 테스트는 새 실패 0.
- **USB 12-launch matrix: 미실행(unverified).** device build/install/readback와 live acceptance는 Dex 소유.

## 덱스 확인 포인트 (PR #19 rev18)
1. exact head 확인 후 focused Python 2종(116/116)과 `git diff --check` / `validate_version.sh` /
   arm64 `build-for-testing` 재현.
2. production `run_project_open_waveform_ab.sh`가 synthetic env(예: `AB_INTERNAL_TEST_HARNESS=1`,
   `RUN_BETA_DEVICE_TEST_BIN=...`) 하나라도 있으면 exit 2로 거부하는지, 그리고 어떤 env로도
   fake runner/probe를 고를 수 없는지.
3. 실제 USB 12-launch acceptance 시 analyzer가 구조화 `device-launch.json`/`device-listing.json`
   (`connectionProperties.transportType`)을 실제 devicectl 스키마로 parse하는지 — 스키마가 다르면
   fail-closed 방향이므로 원문 receipt와 함께 회신 요청.
4. main/USB/merge는 진행하지 않았음. release 판단은 대표님, main integration은 후속 지시 대기.
