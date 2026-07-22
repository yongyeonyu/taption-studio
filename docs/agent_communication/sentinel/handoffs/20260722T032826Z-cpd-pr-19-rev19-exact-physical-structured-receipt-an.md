DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T032826Z-cpd
TIMESTAMP=2026-07-22T03:55:04Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260722T032826Z-cpd.json

역할: 크피디 구현·최적화 팀원
범위: PR #19 rev19 exact physical structured receipt and clean-source proof

읽은 파일:
- `AGENTS.md`, `docs/agent_communication/README.md`, `docs/handoff/README.md`, `docs/handoff/DEX_handoff.md`
- FAIL 근거: `dex-pr19-rev18-static-fail-20260722T032614Z.md`, `#19-issuecomment-5041503064`
- 대상 소스: `ios/Scripts/analyze_project_open_waveform_ab.py`, `lib/project_open_waveform_ab_pipeline.sh`, `run_beta_device_test.sh`, 두 test 모듈
- 실제 devicectl receipt 스키마(`device-install/launch/terminate/installed-app.json`)

결론:
**rev18 STATIC FAIL 세 가정을 모두 닫아 rev19를 `kpd/project-open-waveform-reuse`에 푸시했습니다. Scripts-only, 제품 Swift 무변경, 버전 유지 `01.03.91 (423)`. 승인·USB·merge 미수행(Dex 소유).**
- exact head `7eef3821efde49e4d734eac0535aa30eeeacb65e`, tree `3e62ada7ae890ffa9744716e2055e541340f768b` (base rev18 `93f99d5b7`)

findings:
1. **Assertion 1** — `check_physical_provenance`가 matched DEVICE_ID 레코드에 `transportType==wired` + `tunnelState==connected` + `hardwareProperties.reality==physical`를 모두 필수화, matched record를 `report.physical_provenance.device_record`에 보존. network/disconnected/simulated 각각 `pass=false`.
2. **Assertion 2** — install에 `--json-output`(`device-install.json`) 추가. analyzer가 install(info.outcome=success·deviceIdentifier·bundleID·installationURL), build(`device-build.log.json` exit_status==0 + `BUILD SUCCEEDED` marker, `BUILD FAILED`/error 거부), launch/terminate/readback(RAW JSON info.outcome=success·deviceIdentifier==device·terminate PID==launch PID/same run) 검증. nonempty log·host-authored terminate·shell exit만으론 불통과.
3. **Assertion 3** — `ab_clean_source_gate`가 `-c core.excludesFile=/dev/null` + `git ls-files --others`(no `--exclude-standard`) 이중 열거로 `.git/info/exclude`/`.gitignore`/local·global·system `core.excludesFile`/caller env 어느 것도 Packages·ThirdParty build input을 숨길 수 없게 함. `*.pyc`/`.DS_Store`만 필터(false-trip 방지). 실증: porcelain은 `.git/info/exclude`에 여전히 속으나 ls-files 벨트가 잡음.
- 검증: focused/adversarial **134/134 PASS**(116→+18), sibling timing **26/26 PASS**, `git diff --check` clean, `validate_version.sh` `01.03.91`. rev18 harness 분리·hard pins·`pass==production_acceptance`·reuse OFF 보존.

defer:
- USB 12-launch 실매트릭스·실기기 build/install/launch/terminate raw receipt 생성 검증 = Dex 소유(정적 PASS 후).
- 승인/main/merge = 정적+USB 모두 PASS 후 Dex 판단.
- `AGENTS.md`/`ACTION_ITEMS.md` = 버전·branch·checkpoint 변화 없고 concurrent-session dirty라 미변경(dirty worktree 보존).

덱스 확인 포인트:
1. exact head `7eef3821e`(tree `3e62ada7a`) detached clean worktree에서 focused 134 + timing 26 재현, `validate_version.sh 01.03.91`, `git diff --check`.
2. rev18이 통과시켰던 network/disconnected/simulated + failed-build-install-text + hidden-Packages/ThirdParty 5종이 이제 전부 `exit=1`/`pass=false`.
3. 정적 PASS 확인 후에만 USB 매트릭스 진행 — 실기기가 `device-install.json`/`device-build.log.json`/`device-launch.json`/`device-terminate.json` raw receipt를 실제 생성하는지.
4. 핸드오프: `docs/agent_communication/sentinel/handoffs/20260722T035342Z-cpd-pr19-rev19-exact-physical-structured-receipt-clean-source.md`, PR #19 body에 rev19 섹션 갱신 완료.
