DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR19 revision 14 — close rev13 independent-SHA and remote-namespace false PASS (exact rev13 head `2b471f23f`, `01.03.91 (423)` 유지, reuse default OFF, no USB, no main merge)

읽은 파일: AGENTS.md · docs/agent_communication/README.md · docs/handoff/README.md · docs/handoff/DEX_handoff.md · ios/Reports/Logs/dex-pr19-rev13-static-fail-20260722T003338Z.md · 대상 7파일(run_project_open_waveform_ab.sh, run_beta_device_test.sh, probe_remote_cold_namespace.sh, test_run_project_open_waveform_ab.py, analyze_project_open_waveform_ab.py, test_analyze_project_open_waveform_ab.py, parse_installed_app_readback.py) · validate_reused_beta_device_fixture.py · test_run_beta_device_test_nle_flags.py · AppVersion.swift

결론: rev13 STATIC FAIL 2개(caller-spoofable exact-SHA provenance, remote-namespace fail-open + existing-empty=absent)를 **enforcement + real-schema adversarial 테스트**로 닫았습니다. Dex의 세 재현이 전부 fail-closed로 뒤집혔고, rev13이 PASS로 확인한 installed-app parser positive는 비접촉 유지했습니다. 제품/Swift 코드 변경 0 (host harness script/python만). 버전 `01.03.91 (423)` 유지.

findings (게이트별 종결):
1. **독립 provenance (rev13 Failure 1)** — `run_project_open_waveform_ab.sh`의 `EXPECTED_COMMIT_SHA`를 `${TAPTION_BUILD_COMMIT_SHA:-git HEAD}` → **무조건 `git -C ROOT rev-parse HEAD`** 로 변경. `TAPTION_BUILD_COMMIT_SHA`는 git HEAD와 **정확히 일치할 때만** build-injection 값으로 허용하고, 불일치 caller override는 build/install/stage 이전에 exit 2. spoof seam은 명시적 test-only opt-in(`AB_TEST_ONLY_SPOOF_COMMIT_SHA=1`)이며 **live gate에서 불가용** — 비-기본(synthetic) 러너 바이너리와 동시일 때만 honored되므로 실기기 게이트(실제 `run_beta_device_test.sh`)에서는 flag가 inert. `run_beta_device_test.sh`도 동일하게 `BUILD_COMMIT_SHA=git HEAD`, build 블록에서 `TAPTION_BUILD_COMMIT_SHA≠HEAD`면 build 전 exit 2 (defense-in-depth). Dex 재현(HEAD `2b471…`, env `1111…`, opt-in 없음) → **runner_exit 2, manifest/analysis 미생성** 확인.
2. **remote namespace probe (rev13 Failure 2/3)** — `probe_remote_cold_namespace.sh` 재작성: (a) 직접 target listing이 **성공(info.outcome=success + result.files 리스트)** 이면 files=[]여도 PRESENT → exit 12 (Failure 3). (b) target listing 실패는 **부재 증거가 아님**; known parent(`Library/Caches`, 항상 존재) listing이 성공해야만 부재 인정, exact namespace 상대경로가 성공 JSON에 없음을 확인. invalid/disconnected/locked device·permission/query 실패·malformed JSON·result/files 누락·non-success outcome은 전부 exit 13 fail-closed (Failure 2). Dex 재현(invalid device CoreDeviceError 1000 → rc0 absent, success files=[] → rc0 absent) 둘 다 이제 각각 exit 13 / exit 12.
3. **installed-app parser positive 보존** — `parse_installed_app_readback.py` 무변경. rev13이 실기기 스키마로 확인한 `com.taption.app 01.03.88 (420)` present / `99.99.99 (999)` exit 4 동작 유지.
4. **검증(최종 커밋 후)** — focused **66/66 PASS** + 신규 adversarial **12개**(runner 4 + probe 8) = **78/78 PASS**, 인접 `test_run_beta_device_test_nle_flags` 19/19 PASS. `bash -n` 3 스크립트 OK. `git diff --check` clean. `validate_version.sh` `01.03.91`. DEBUG arm64 build은 컴파일 소스 무변경(변경은 전부 host `.sh`/`.py`, Xcode compile-sources 아님)이라 rev13 결과와 동일; 아래 defer에 기록.
5. **worktree 정합(rev13 wrapper 아티팩트)** — rev13 one-shot wrapper가 남긴 `sentinel/handoff.md`(수정)와 `…-b.md`(untracked)를 이번 rev14 handoff 커밋에 함께 fold하여 PR source를 clean으로 반환. runtime-only 아티팩트(`docs/agent_communication/runtime/cpd/20260722T000149Z-cpd.json`)는 `.gitignore` 대상이라 커밋하지 않음(별도 runtime 산출물).

adversarial 재현 (rev14에서 전부 fail-closed):
- `test_dex_reproduction_spoofed_sha_without_opt_in_fails_closed` — fake runner + `TAPTION_BUILD_COMMIT_SHA=1…`, opt-in off → exit 2, no manifest.
- `test_spoof_opt_in_is_inert_on_the_live_gate` — 기본 러너 + opt-in on + 불일치 SHA → exit 2 (opt-in이 live gate에서 불가용임 증명).
- `test_live_runner_rejects_mismatched_commit_sha_in_production` / `test_live_runner_binds_expected_sha_to_git_head`.
- `test_probe_remote_cold_namespace`: invalid-device failed JSON → exit 13, existing-empty target → exit 12, parent query/malformed/non-success → exit 13, target-found-in-parent → exit 12, absent → exit 0.

defer (Dex 몫, USB 필요):
- 실기기 12-launch A/B: runner가 `TAPTION_BUILD_COMMIT_SHA=$(git rev-parse HEAD)` 주입 → build/install/파싱 readback → 온디바이스 `commit_sha==manifest HEAD`, 의도적 parent-SHA 바이너리 mismatch, stale-remote/실기기 probe 부재 증명 재현.
- DEBUG arm64 실빌드: 컴파일 소스 무변경이라 이번 host-only 변경으로 회귀 불가. arm64 sim/device slice 유효(rev13 확인). x86_64 sim은 vendored xcframework arm64-only로 링크 실패(무관 인프라 이슈).
- `**/Reports/`는 gitignore → evidence md/빌드로그는 로컬 artifact.

덱스 확인 포인트:
1. exact rev13 head `2b471f23f`에서 이어진 rev14 clean SHA에서 focused 66 + adversarial 12 재실행(`python3 -m unittest test_run_project_open_waveform_ab test_analyze_project_open_waveform_ab test_probe_remote_cold_namespace`).
2. USB: parent/stale SHA로 빌드한 바이너리 설치 → analyzer identity mismatch FAIL 실증; invalid/locked device로 probe → exit 13; existing-empty remote namespace → exit 12.
3. installed-app parser positive(real iPad 스키마)가 그대로 PASS인지 회귀 확인.
