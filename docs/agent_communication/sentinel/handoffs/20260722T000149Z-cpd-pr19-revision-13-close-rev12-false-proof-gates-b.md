DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T000149Z-cpd
TIMESTAMP=2026-07-22T00:31:17Z
JSON_RESULT=/private/tmp/taption-kpd-waveform-reuse/docs/agent_communication/runtime/cpd/20260722T000149Z-cpd.json

역할: 크피디 구현·최적화 팀원
범위: PR19 revision 13 — close rev12 false-proof gates before USB (exact head `2b471f23f`, tree `6f56c89b2`, merge-base origin/main `4230b0182`, `01.03.91 (423)` unchanged, reuse default OFF, no USB, no main merge, remote head == local HEAD, worktree clean)

읽은 파일: AGENTS.md · docs/agent_communication/README.md · docs/handoff/README.md · docs/handoff/DEX_handoff.md · ios/Reports/Logs/dex-pr19-rev12-static-fail-20260721T235838Z.md · 8개 대상 파일(run_project_open_waveform_ab.sh, analyze_project_open_waveform_ab.py, run_beta_device_test.sh, test_analyze/test_run, BetaDeviceTestRunner+ProjectOpenWaveformAB.swift, +RunStore.swift, BuildInfo.swift) · AppVersion.swift · Info.plist · WaveformAsyncLoader/ContentViewModel+Waveform(터미널 mirror)

결론: rev12 STATIC FAIL 8개 게이트를 전부 **enforcement + adversarial 테스트**로 닫고 새 clean SHA를 push했습니다. 독립 false-pass 재현이 모두 fail-closed이고 remote head가 clean local HEAD와 동일합니다.

findings (게이트별 종결):
1. **독립 provenance** — manifest `expected_commit_sha`는 `git rev-parse HEAD`. 그 exact full HEAD를 빌드타임에 `Info.plist`(`TaptionBuildCommitSHA` ← `$(TAPTION_BUILD_COMMIT_SHA)`)로 주입, 기기는 `BuildInfo.compiledCommitSHA`로 컴파일값 읽음. source `commitSHA` 핀은 acceptance path에서 제거(informational). 부모/stale/미주입 바이너리 → analyzer identity mismatch.
2. **스트리밍 host SHA-256** 1 MiB 청크(`stream_sha256`), whole-read 제거.
3. **파싱 installed-app readback**(`parse_installed_app_readback.py`): bundleIdentifier + 정확히 `01.03.91`/`423` 요구, 파싱값 manifest 영속·analyzer 강제.
4. **stale remote cold namespace 차단**(`probe_remote_cold_namespace.sh`): 각 cold 전 absent 증명 또는 fail-closed(devicectl 삭제 불가 → present=fail).
5. **host terminate acceptance 바인딩**: run_beta exit 8 fail-closed(PID 없음/terminate 실패), `device-terminate-result.json` emit, manifest fold, analyzer가 terminated+정수 PID+ack 요구. 인앱 마커≠host terminate.
6. **fail-closed 터미널 게이트**: status ok/peak>0/loaded/유효 cache_source/유니크 generation/decode-cache 상관. 13-empty·peak0 재현 → FAIL.
7. **실제 12-run topology 강제**: 인덱스 1..12, run1만 실제 build/install, 나머지 11 실제 skip, cold 유니크 namespace, warm 재사용전용, cross-pair 금지(persisted `actual_execution`).
8. **post-commit 증거**(최종 HEAD/tree): focused 66/66 PASS(+18 adversarial), full Scripts discover의 26개 실패는 본 변경 전후 동일(무관 audit/l10n), diff --check clean, validate_version `01.03.91`, Debug arm64-sim 빌드 성공(DEBUG 코드+신규 Info.plist 키 컴파일). PR body/comment rev13 갱신, 핸드오프 패킷+인덱스 커밋.

defer (Dex 몫, USB 필요): 실기기 build(runner가 `TAPTION_BUILD_COMMIT_SHA=$(git rev-parse HEAD)` 주입)+install+파싱 readback+12-launch A/B; 온디바이스 `commit_sha`==manifest HEAD 확인 및 의도적 stale 바이너리/stale-remote 실패 재현. `**/Reports/`는 gitignore라 evidence md·빌드로그는 로컬 artifact(핸드오프에서 경로 참조).

덱스 확인 포인트:
- USB 실행 시 컴파일 provenance 독립성 실증: 부모-SHA로 빌드한 바이너리를 설치하면 analyzer가 identity mismatch로 FAIL 나는지.
- x86_64 sim 링크는 vendored xcframework(dav1d/WebM/WebRTC)가 arm64-only라 실패 → arm64 sim/기기로 검증(내 빌드 증명도 arm64 sim). generic sim 필요 시 별도 슬라이스 이슈.
- 터미널 `cache_source`/`waveform_state` 어휘는 실기기 `WaveformLoadState`(loaded 접두)와 mirror 값 기준 — 실행 로그에서 실제값이 게이트를 통과하는지 최종 확인.
