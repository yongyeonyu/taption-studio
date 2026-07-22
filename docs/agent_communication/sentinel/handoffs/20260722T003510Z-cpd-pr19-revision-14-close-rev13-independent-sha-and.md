DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T003510Z-cpd
TIMESTAMP=2026-07-22T00:53:43Z
JSON_RESULT=/private/tmp/taption-kpd-waveform-reuse/docs/agent_communication/runtime/cpd/20260722T003510Z-cpd.json

Worktree clean, HEAD == remote (`f5b2d0b42`). All gates closed and verified.

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR19 revision 14 — close rev13 independent-SHA and remote-namespace false PASS

읽은 파일:
- AGENTS.md · docs/agent_communication/README.md · docs/handoff/README.md · docs/handoff/DEX_handoff.md
- ios/Reports/Logs/dex-pr19-rev13-static-fail-20260722T003338Z.md
- 대상 7파일 전부 + validate_reused_beta_device_fixture.py · test_run_beta_device_test_nle_flags.py · AppVersion.swift

결론: rev13 STATIC FAIL 2건을 enforcement + real-schema adversarial 테스트로 닫고 exact rev13 head `2b471f23f`에서 이어 **rev14 `f5b2d0b42`** 를 push했습니다. Dex의 세 재현이 전부 fail-closed로 뒤집혔고, rev13 PASS였던 installed-app parser positive는 비접촉 유지. 제품/Swift 변경 0, `01.03.91 (423)` 유지, reuse default OFF, no USB, no main merge, worktree clean.

findings:
1. **Exact-SHA provenance (Failure 1)** — `run_project_open_waveform_ab.sh`의 `EXPECTED_COMMIT_SHA`를 **무조건 `git rev-parse HEAD`**. `TAPTION_BUILD_COMMIT_SHA`는 HEAD와 정확 일치할 때만 build-injection 값, 불일치 override는 build/install 전 exit 2. spoof seam = 명시적 `AB_TEST_ONLY_SPOOF_COMMIT_SHA=1` opt-in이며 **비-기본(synthetic) 러너 바이너리와 동시일 때만** honored → live gate에서 inert. `run_beta_device_test.sh`도 build 블록에서 동일 HEAD-equality 강제. Dex 재현(HEAD `2b471…`, env `1111…`, opt-in 없음) → **exit 2, manifest/analysis 미생성** 확인.
2. **Remote namespace probe (Failure 2/3)** — `probe_remote_cold_namespace.sh` 재작성: 직접 target listing 성공(files=[] 포함) → PRESENT exit 12; 부재는 known parent(`Library/Caches`) 성공 listing으로만 증명; invalid/locked device·permission/query 실패·malformed JSON·result/files 누락·non-success → exit 13. Dex 두 재현(invalid device rc0-absent, success files=[] rc0-absent) → exit 13 / exit 12.
3. **Parser positive 보존** — `parse_installed_app_readback.py` 무변경.
4. **검증(최종 커밋 후)** — focused 66 + 신규 adversarial 12(runner 4 + real-schema probe 8) = **78/78 PASS**, nle_flags 19/19, `bash -n` 3스크립트 OK, `git diff --check` clean, `validate_version` `01.03.91`, **Debug arm64 iOS-Simulator build EXIT 0**.
5. **worktree 정합** — rev13 wrapper가 남긴 `handoff.md`(수정)+`…-b.md`(untracked)를 rev14 handoff 커밋에 fold → PR source clean. runtime `cpd/*.json`은 `.gitignore` 대상(별도 runtime-only 아티팩트, 미커밋).
6. PR #19 body/comment를 rev14 exact SHA `f5b2d0b42` / tree `07358b9bb` / merge-base `4230b0182` / evidence로 갱신(comment `#issuecomment-5040605584`). approval/merge 없음.

defer (Dex 몫, USB):
- `f5b2d0b42`에서 12-launch A/B: parent/stale-SHA 바이너리 설치 → analyzer identity mismatch FAIL, invalid/locked device probe → exit 13, existing-empty remote namespace → exit 12.
- DEBUG arm64 실기기 빌드: host-only 변경이라 회귀 불가(arm64 sim EXIT 0 증명). x86_64 sim은 vendored xcframework arm64-only로 링크 실패(무관).

덱스 확인 포인트:
1. rev14 clean SHA `f5b2d0b42`에서 focused 66 + adversarial 12 재실행(`python3 -m unittest test_run_project_open_waveform_ab test_analyze_project_open_waveform_ab test_probe_remote_cold_namespace`).
2. USB: 컴파일 provenance 독립성(부모-SHA 바이너리 mismatch), probe invalid/locked → exit 13, existing-empty → exit 12 실증.
3. installed-app parser positive(real iPad 스키마) 회귀 없음 확인.
