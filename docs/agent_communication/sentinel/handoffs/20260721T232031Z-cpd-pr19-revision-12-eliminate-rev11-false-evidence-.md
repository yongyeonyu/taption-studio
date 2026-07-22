DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260721T232031Z-cpd
TIMESTAMP=2026-07-21T23:59:16Z
JSON_RESULT=/private/tmp/taption-kpd-waveform-reuse/docs/agent_communication/runtime/cpd/20260721T232031Z-cpd.json

Everything is synced, clean, and the exact adversarial probes Dex demonstrated now fail-closed.

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR19 revision 12: eliminate rev11 false evidence before USB

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md
- ios/Reports/Logs/dex-pr19-rev11-static-fail-20260721T231350Z.md (authoritative)
- ios/Scripts/{run_project_open_waveform_ab.sh, analyze_project_open_waveform_ab.py, run_beta_device_test.sh, test_run_project_open_waveform_ab.py, test_analyze_project_open_waveform_ab.py}
- ios/Taption/test/{BetaDeviceTestRunner+ProjectOpenWaveformAB.swift, BetaDeviceTestSupport.swift, BetaDeviceTestRunner.swift, BetaDeviceTestRunner+RunStore.swift, BetaDeviceTestRunStore.swift}
- ios/Taption/UI/Release/ContentViewModel+Waveform.swift; ios/Taption/Core/Common/{BuildInfo.swift, AppVersion.swift}

결론: Dex rev11 STATIC FAIL 6 블로커를 실제 강제로 전부 닫았습니다. **HEAD `ce930a4295aae82c73d05eaf24490200ed2ac96b` (rev12 소스 `e0330e347` + BuildInfo-pin follow-up), tree `06ec962b`, origin 동일, 버전 01.03.91 (423) 유지, reuse 기본 OFF, USB 미실행, main 미머지, worktree clean.** PR #19 body 갱신 완료.

findings (Dex #1–#6 매핑):
1. **Identity 미포워드(#1)** — `run_beta_device_test.sh`가 lifecycle + 유니크 호스트 run id/index/group/namespace를 device ENV_JSON으로 포워드; in-app 플랜이 원격디렉터리(cold/warm 공유) 대신 이 유니크 id를 run_id로 사용; 단일 install 뒤 `devicectl info apps` readback 저장·게이트.
2. **Launch status 미게이트(#2)** — manifest가 run별 `launch_exit_status`+expected identity+readback provenance를 담고 analyzer가 nonzero/missing FAIL; RUN_STAMP 유니크 기본 + 기존 OUTPUT_DIR refuse로 stale 위장 차단; all-12-exit-9 재현 → negative test FAIL.
3. **완료행 status/hash 미검사(#3/#4)** — analyzer가 완료 정확히1·ok·failure_count 0·no failed-row 강제, in-app identity SHA/commit/version/build/run_id를 canonical·manifest에 바인딩; WRONG-DEVICE-MEDIA + status=failed 프로브 FAIL; 해피 hash x/y → canonical-bound.
4. **정합(#4)** — cold/warm cache-identity 짝 동일·present, manifest flag↔raw/source/effective, started==completed, terminal 상관.
5. **marker-only + synthesized terminal(#5)** — `NLEWaveformTerminalMirror`로 실 프로덕션 터미널을 load-generation별 캡처·방출(synthesized 폐기), lifecycle이 실제 postcondition(close→clip0/player해제, switch→await·distinct 2번째 generation·visible, exit→player해제) 증명, heartbeat stall+RSS를 open/load **동안** 동시 샘플링(p50/p95/max), analyzer가 status+postcondition 강제; A/B 수용(ON cold 개선·warm/UI/RSS 무회귀) 명시 게이트.
6. **post-commit exact-SHA(#6)** — 커밋 먼저 → BuildInfo.commitSHA를 rev12 head로 핀 → exact-head build-for-testing(iPad Pro 11" M5, exit 0)·focused Python 48/48·validate_version PASS·diff clean 재실행·manifest 기록(`ios/Reports/Logs/dex-pr19-rev12-postcommit-exact-sha-manifest.md`).

검증(USB 없음): build-for-testing exit 0 · Python 48/48 focused(analyzer 32·runner 16) + 66/66 인접 무회귀 · validate_version 01.03.91 · diff --check clean · worktree clean · swiftc -parse 2파일 0 errors.

defer:
- USB 12런 30m/1000 OFF/ON cold/warm A/B 구동 + `analyze_project_open_waveform_ab.py`는 Dex의 물리 실행 소유(harness/플랜/분석기/테스트 전부 이번에 구현, Dex 선행 harness 작업 없음).
- exact-SHA USB 증거 전 production reuse 기본값(OFF) 승격 금지.

덱스 확인 포인트:
1. `DEVICE_ID=<id> CANONICAL_MEDIA_PATH=<canonical.mp4> CANONICAL_SUBTITLE_PATH=<canonical.srt> bash ios/Scripts/run_project_open_waveform_ab.sh` → 12런치·1빌드·install readback present·analysis.json `pass:true`·`ab_acceptance.cold_improved:true`.
2. `run_beta_device_test.sh`의 새 install readback(exit 7)이 다른 plan의 install/launch를 회귀시키지 않는지(정상 install이면 통과) 실기기에서 확인.
3. device 로그에 `nle_waveform_decode_counts` 실경계 + `ui_heartbeat_stall_summary`(phase during_load) + `waveform_loaded`(load_generation) 상관이 나오고, ON warm에서 composition_decode_completed=0·reuse_outcome=reused, 스테일/틀린 앱은 commit_sha mismatch로 FAIL하는지 확인.
