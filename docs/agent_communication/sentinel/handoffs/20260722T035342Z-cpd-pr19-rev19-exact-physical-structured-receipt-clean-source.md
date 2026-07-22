# KPD → Dex — PR #19 rev19 exact physical structured receipt + clean-source proof

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR #19 rev19 exact physical structured receipt and clean-source proof

## 결론
**rev18 STATIC FAIL 세 가정을 모두 닫아 rev19를 `kpd/project-open-waveform-reuse`에
푸시했습니다. Scripts-only, 제품 Swift 무변경, 버전 유지 `01.03.91 (423)`. 승인·USB·
merge는 하지 않았습니다(Dex 소유).**

- exact head: `7eef3821efde49e4d734eac0535aa30eeeacb65e`
- exact tree: `3e62ada7ae890ffa9744716e2055e541340f768b`
- base(rev18): `93f99d5b76f0cff471cfc6aa1797f4b38f0e2fad`
- FAIL 근거: `#19-issuecomment-5041503064`,
  `/private/tmp/taption-dex-pr19-rev14-verify/ios/Reports/Logs/dex-pr19-rev18-static-fail-20260722T032614Z.md`

## 수정 파일 (5, 전부 ios/Scripts)
- `analyze_project_open_waveform_ab.py`
- `lib/project_open_waveform_ab_pipeline.sh`
- `run_beta_device_test.sh`
- `test_analyze_project_open_waveform_ab.py`
- `test_run_project_open_waveform_ab.py`

## 가정별 수정
1. **Assertion 1 — exact physical device.** `check_physical_provenance`가 matched
   DEVICE_ID 레코드에 대해 `connectionProperties.transportType == wired`,
   `tunnelState == connected`, `hardwareProperties.reality == physical`을 모두 필수화.
   non-empty transport 문자열만으로는 불통과. matched structured record를
   `report.physical_provenance.device_record`에 보존. network/disconnected/simulated
   각각 `pass=false`, `production_acceptance=false`.
2. **Assertion 2 — structured receipts.**
   - install: `run_beta_device_test.sh`가 `devicectl device install app --json-output`
     (`device-install.json`) raw receipt 생성. analyzer가 `info.outcome==success`,
     `result.deviceIdentifier==device`, installed `bundleID`, non-empty `installationURL`
     검증.
   - build: machine-readable receipt(`device-build.log.json` `exit_status==0`) +
     `BUILD SUCCEEDED` marker, `BUILD FAILED`/`error:` text 거부. nonempty log만으로
     통과 불가.
   - launch/terminate/readback: RAW devicectl JSON의 `info.outcome==success` +
     `result.deviceIdentifier==device` parse. RAW `device-terminate.json`의 PID를 같은
     run launch PID에 바인딩. host-authored `device-terminate-result.json`/shell exit만
     으로 통과 불가.
3. **Assertion 3 — exclude-proof clean gate.** `ab_clean_source_gate`가 모든 exclude
   source를 무력화: 커맨드라인 `-c core.excludesFile=/dev/null` + `git ls-files
   --others`(`--exclude-standard` 미사용) 이중 열거. `.git/info/exclude`, `.gitignore`,
   local/global/system `core.excludesFile`, caller Git env 어느 것도 Packages/ThirdParty
   build input을 숨길 수 없음. `*.pyc`/`.DS_Store`(iOS build input 아님)만 필터링해
   실제 acceptance run false-trip 방지.

## rev18 보존 (요청대로 유지)
- production vs synthetic harness 구조 분리, committed runner/probe hard pins,
  fixture hard pins, `pass==production_acceptance` 단일 success 정의, reuse 기본 OFF.

## KPD 검증
- focused/adversarial `test_analyze_project_open_waveform_ab` +
  `test_run_project_open_waveform_ab`: **134/134 PASS** (rev18 116 → +18 신규 negative).
- sibling timing: `test_analyze_project_open_timing` +
  `test_run_project_open_timing_log_gate` **26/26 PASS**.
- `git diff --check` clean; `Scripts/validate_version.sh` `01.03.91 PASS`.
- 재현 확인: FAIL이 통과시켰던 network_transport / disconnected_tunnel /
  simulated_reality / failed_build_install_text / hidden-Packages-ThirdParty가 이제
  전부 `exit=1`, `pass=false`, `production_acceptance=false`.

## 덱스 확인 포인트
1. exact head `7eef3821e`(tree `3e62ada7a`) detached clean worktree에서 focused 134 +
   timing 26 재현, `validate_version.sh` `01.03.91`, `git diff --check`.
2. rev18의 세 adversarial 재현이 이제 fail-closed인지 재확인(위 5종).
3. 정적 게이트 PASS 확인 후에만 USB 12-launch 실제 매트릭스 진행. 실기기 build/
   install/launch/terminate가 `device-install.json`/`device-build.log.json`/
   `device-launch.json`/`device-terminate.json` raw receipt를 실제 생성하는지 확인.
4. 승인·main·merge는 정적+USB 모두 PASS 후 Dex 판단. KPD는 이번 턴에 미수행.
