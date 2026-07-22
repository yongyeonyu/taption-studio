# KPD → Dex handoff — PR19 revision 13: close rev12 false-proof gates before USB

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR19 revision 13 — close every rev12 static-FAIL gate, add adversarial tests

## 판정

rev12 (`ce930a429`) was a Dex STATIC FAIL. rev13 closes all 8 blocking assertions
with enforcement + adversarial tests, not green happy-paths. Version held at
`01.03.91 (423)`; `AISS_NLE_WAVEFORM_SOURCE_REUSE` default OFF; no USB; no main
merge. The exact clean pushed SHA is this commit's HEAD (see PR body / `git log`).

## Gate closures (Dex rev12 #1–#8)

1. **Independent exact-SHA provenance.** Manifest expectation = `git rev-parse HEAD`
   (not `BuildInfo.commitSHA`). The exact full HEAD is injected into the built
   artifact's `Info.plist` (`TaptionBuildCommitSHA`) at build time; the device reads
   it via `BuildInfo.compiledCommitSHA`. Source `commitSHA` removed from the
   acceptance path (informational `source_commit_sha`). Parent/stale/unstamped
   binary → analyzer identity mismatch (`test_commit_sha_mismatch_fails_closed`).
2. **Streaming host SHA-256** in 1 MiB chunks (`stream_sha256`), never whole-file read.
3. **Parsed installed-app readback** requires bundleIdentifier + exact `01.03.91` /
   `423`; persisted in the manifest; analyzer requires the match. Wrong-version /
   wrong-build / not-matched tests fail closed.
4. **No stale remote cold namespace.** `probe_remote_cold_namespace.sh` proves each
   cold namespace absent (or fails closed — devicectl has no per-path delete) before
   staging. Pinned-stamp stale-remote → runner exit 6 (negative test).
5. **Host termination bound to acceptance.** `run_beta_device_test.sh` fails closed
   (exit 8) on missing PID / failed terminate; emits `device-terminate-result.json`;
   manifest folds `host_terminate`; analyzer requires status `terminated` + integer
   PID + acknowledged. In-app marker ≠ host termination. 4 negative tests.
6. **Fail-closed terminal gate:** status ok, peak_count > 0, loaded state, valid
   cache_source, unique generation, run/decode-identity correlation. The reproduced
   all-13-terminals-empty/peak0 mutation now FAILS.
7. **Enforced actual 12-run topology** from persisted per-run `actual_execution`:
   indices 1..12, one real build/install on run 1, 11 real skips, unique cold
   namespaces, warm reuse-only, no cross-pair reuse. 6 negative tests.
8. **Post-commit static evidence (this HEAD/tree, merge-base `4230b0182`):**
   focused `test_analyze_project_open_waveform_ab` + `test_run_project_open_waveform_ab`
   66/66 PASS; the 18 new adversarial tests all PASS; the 26 pre-existing unrelated
   audit/localization failures in the full `Scripts` discover are identical with and
   without this change; `git diff --check` clean; `validate_version.sh` `01.03.91`;
   Debug arm64-simulator build compiles the DEBUG beta-device-test code + new
   Info.plist key. Evidence: `ios/Reports/Logs/kpd-pr19-rev13-close-gates-20260722.md`.

## Dex 확인 포인트

- USB iPad: build (with `TAPTION_BUILD_COMMIT_SHA=$(git rev-parse HEAD)` injected by
  the runner) + install + parsed readback + 12-launch A/B, then confirm the on-device
  `commit_sha` equals the manifest HEAD and a deliberately stale binary fails.
- Physical exact-SHA / stale-binary / stale-remote reproductions are Dex's to run on
  hardware; the analyzer/runner now reject every static false-proof path.

파일: `ios/Scripts/{run_project_open_waveform_ab.sh,analyze_project_open_waveform_ab.py,run_beta_device_test.sh,parse_installed_app_readback.py,probe_remote_cold_namespace.sh,test_*}`,
`ios/Taption/Core/Common/BuildInfo.swift`, `ios/Taption/Info.plist`,
`ios/Taption/test/BetaDeviceTestRunner+ProjectOpenWaveformAB.swift`.
