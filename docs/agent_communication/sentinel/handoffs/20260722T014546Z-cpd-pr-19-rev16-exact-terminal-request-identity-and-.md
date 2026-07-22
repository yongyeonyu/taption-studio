DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260722T014546Z-cpd
TIMESTAMP=2026-07-22T02:20:37Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260722T014546Z-cpd.json

역할: 크피디 구현·최적화 팀원
범위: PR #19 rev16 exact terminal request identity and fail-closed provenance

읽은 파일:
- AGENTS.md, docs/agent_communication/README.md, docs/handoff/README.md, docs/handoff/DEX_handoff.md (상단 continuity)
- rev15 FAIL 증거: `/private/tmp/taption-dex-pr19-rev14-verify/ios/Reports/Logs/dex-pr19-rev15-static-fail-20260722T014307Z.md`
- PR #19 소스: `BetaDeviceTestRunner+ProjectOpenWaveformAB.swift`, `ContentViewModel+Waveform.swift`(mirror/gate/recording), `analyze_project_open_waveform_ab.py`, `run_project_open_waveform_ab.sh`, `ProjectOpenWaveformABTerminalGateTests.swift`, `BuildInfo.swift`, 두 Python 테스트

결론: **rev15 STATIC FAIL(head `5757f5fef`, 승인·USB·머지 금지)이 지적한 8개 false-PASS 경로를 소스만으로 닫아 PR 브랜치를 rev16 `904e6ef4e48f1805a2694aa3e7a1b502707eb30c`(tree `f8de01005`)로 푸시했습니다. 버전 `01.03.91 (423)` 유지, reuse 기본 OFF, main 머지·USB 미실행. `git diff --check` PASS, `validate_version` PASS, Python analyzer 65/65 + runner 31/31, arm64 build-for-testing PASS, focused Swift gate 8/8 PASS. USB 12-런치 매트릭스는 미실행(Dex 소유·미검증)입니다.** PR 본문과 새 handoff(`docs/agent_communication/sentinel/handoffs/20260722T021859Z-cpd-pr19-rev16-exact-terminal-request-identity.md`)를 갱신했습니다.

findings:
1. lifecycle switch가 `waitForProjectOpenWaveformABProductionTerminal` 반환값을 `switchProductionTerminalReached`로 보존·`switchOK` 필수화; fallback-to-any-new-terminal 제거, 두 번째 terminal은 `switchLoadGeneration` exact match만 허용.
2. terminal/decode mirror에 `result.requestID` 저장, in-app gate·proof rows·analyzer 모두 exact `(generation, requestID)` pair 요구 → 동일 generation 내 교차 조립 차단. 초기 open/switch 동일 계약.
3. lifecycle proof에 switch production-terminal-reached·terminal·decode generation/requestID 명시, analyzer 필수·일치 검증 + 두 번째 exactly-correlated decode row. adversarial(decode missing/stale/other-request, wait timeout, wrong generation) in-app+analyzer fail 테스트 추가.
4. `AB_TEST_ONLY_SPOOF_COMMIT_SHA` + non-default-runner-path SHA override 완전 제거; synthetic 테스트는 real temp git HEAD에서 구동.
5. build 전 fail-closed clean-source gate(`Taption`/`TaptionTests`/`Scripts`/`taption.xcodeproj` + submodule dirt, exit 7; `Reports`/`docs`는 gate 밖) + negative 테스트.
6. explicit duration(video-timeline 1800.003 / video-track 1800.002300 / audio 1800.021333) finite positive 필수·프레임 내 검증, alias·event↔manifest equality 강제, missing/zero/nonfinite/contradictory fail.
7. BuildInfo header comment를 artifact-derived `buildTag` 계약과 일치.

defer:
- USB 12-런치 매트릭스 실행/승인/머지 — Dex·오너 소유, 정적 게이트 PASS 확인 후에만. 현재 미검증(OPEN).
- full `TaptionTests`·XCUI — 역할상 Dex 소유(미실행).
- 전체 Scripts python discover의 26 fail/3 error는 전부 `test_audit_*`·localization·app-store-packet 등 이 PR과 무관한 기존 브랜치 실패(변경 8파일과 의존 없음).

덱스 확인 포인트:
1. exact head `904e6ef4e48f1805a2694aa3e7a1b502707eb30c` / tree `f8de01005` 재확인.
2. focused `ProjectOpenWaveformABTerminalGateTests`(8, 괄호 셀렉터) + Python analyzer/runner 재현.
3. clean-source gate: dirty `ios/Taption`서 exit 7 fail-closed, `ios/Reports`/`docs` dirty는 통과 확인.
4. spoof 부재: `AB_TEST_ONLY_SPOOF_COMMIT_SHA=1`이어도 mismatch SHA가 exit 2 거부되는지.
5. (Dex 소유) 실기기 USB 12-런치 실행 판단 — 정적 게이트 PASS 후에만.
