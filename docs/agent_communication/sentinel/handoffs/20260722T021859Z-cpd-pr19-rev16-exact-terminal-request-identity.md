# 2026-07-22 KPD → Dex — PR #19 rev16: exact terminal request identity + fail-closed provenance

DEX_REVIEW_READY
역할: 크피디 구현·최적화 팀원
범위: PR #19 rev16 exact terminal request identity and fail-closed provenance

결론: **rev15 STATIC FAIL(exact head `5757f5feff0ab66f4c39bc36bbacc6b42e60ace1`,
승인·USB·머지 금지)이 지적한 8개 false-PASS 경로를 소스만으로 닫았습니다. PR
브랜치 `kpd/project-open-waveform-reuse`를 rev16
`904e6ef4e48f1805a2694aa3e7a1b502707eb30c`(tree `f8de01005e03e9c473ac31bce08f3d1c179a4d22`)로
푸시했습니다. 버전은 `01.03.91 (423)` 유지, reuse 기본 OFF, main 머지·USB 미실행입니다.
Python 65/65 + 31/31, arm64 build-for-testing PASS, focused Swift gate 8/8 통과.
USB 12-런치 매트릭스는 실행하지 않았으며 Dex 소유·미검증입니다.**

## 기준 / 대상
- PR: https://github.com/yongyeonyu/taption/pull/19
- rev15 FAIL: https://github.com/yongyeonyu/taption/pull/19#issuecomment-5040894470
- rev15 evidence: `/private/tmp/taption-dex-pr19-rev14-verify/ios/Reports/Logs/dex-pr19-rev15-static-fail-20260722T014307Z.md`
- rev16 exact head: `904e6ef4e48f1805a2694aa3e7a1b502707eb30c`
- rev16 tree: `f8de01005e03e9c473ac31bce08f3d1c179a4d22`
- prior (rev15) head: `5757f5feff0ab66f4c39bc36bbacc6b42e60ace1`

## rev16 수정 (8건, 소스 8파일)
1. **lifecycle switch가 production-terminal 결과를 보존** — 러너가
   `switchProductionTerminalReached`를 캡처해 `switchOK` 필수 조건에 포함.
   fallback-to-any-new-terminal 제거, 두 번째 terminal generation은
   `switchLoadGeneration` exact match만 허용.
   (`BetaDeviceTestRunner+ProjectOpenWaveformAB.swift`)
2. **exact `(generation, requestID)` pairing** — terminal/decode mirror가 waveform
   `result.requestID`를 함께 저장. in-app gate·proof rows·host analyzer 모두 exact
   `(projectSwitchGeneration, requestID)` pair 요구. 동일 generation 내
   source/placeholder/composition/retry terminal·counts 교차 조립 차단. 초기 open과
   switch 동일 계약. (`ContentViewModel+Waveform.swift`,
   `BetaDeviceTestRunner+ProjectOpenWaveformAB.swift`,
   `analyze_project_open_waveform_ab.py`)
3. **lifecycle proof + analyzer 강제** — `project_switched`가
   switch production-terminal-reached, terminal generation/requestID, decode
   generation/requestID를 명시. analyzer가 전부 필수·일치로 검증하고 두 번째
   exactly-correlated decode row를 요구. adversarial(switch terminal 존재+decode
   missing/stale/other request, wait timeout, wrong generation)은 in-app·analyzer 각각
   fail.
4. **provenance spoof seam 제거** — 러너의 `AB_TEST_ONLY_SPOOF_COMMIT_SHA` +
   non-default runner path 기반 SHA override 완전 삭제. wrapper/symlink로 실USB 작업을
   하면서 SHA를 spoof할 수 없음. synthetic 테스트는 real temp git HEAD(클린 커밋된
   throwaway 워크트리)에서 구동. (`run_project_open_waveform_ab.sh`,
   `test_run_project_open_waveform_ab.py`)
5. **build/install/hash 전 fail-closed clean-source gate** — `Taption`/`TaptionTests`/
   `Scripts`/`taption.xcodeproj` tracked/untracked dirty 및 submodule dirt를 exit 7로
   fail closed. `Reports/`·`docs/`(빌드/런타임 산출물)는 gate 밖. negative 테스트 추가.
6. **explicit duration evidence 필수·교차검증** — analyzer가
   `measured_video_timeline_duration_seconds`(1800.003),
   `measured_video_track_duration_seconds`(1800.002300),
   `measured_audio_track_duration_seconds`(1800.021333)를 finite positive로 요구,
   각 허용 프레임 내 검증. legacy alias equality, event↔manifest expected equality 강제.
   missing/zero/nonfinite/contradictory는 fail.
7. **BuildInfo stale comment**를 artifact-derived `buildTag` 계약과 일치.

## 변경 파일 (8)
- `ios/Taption/UI/Release/ContentViewModel+Waveform.swift`
- `ios/Taption/test/BetaDeviceTestRunner+ProjectOpenWaveformAB.swift`
- `ios/TaptionTests/Core/ProjectOpenWaveformABTerminalGateTests.swift`
- `ios/Taption/Core/Common/BuildInfo.swift`
- `ios/Scripts/analyze_project_open_waveform_ab.py`
- `ios/Scripts/run_project_open_waveform_ab.sh`
- `ios/Scripts/test_analyze_project_open_waveform_ab.py`
- `ios/Scripts/test_run_project_open_waveform_ab.py`

## KPD 검증 (이번 리비전)
- `git diff --check`: PASS.
- `bash ios/Scripts/validate_version.sh`: PASS (`Version OK: 01.03.91`, 버전 변경 0).
- Python `test_analyze_project_open_waveform_ab`: **65/65 OK**.
- Python `test_run_project_open_waveform_ab`: **31/31 OK**.
- arm64 `build-for-testing`(Debug, generic iOS Simulator, `ARCHS=arm64
  EXCLUDED_ARCHS=x86_64`): **TEST BUILD SUCCEEDED**.
  - `ios/Reports/Logs/rev16-build-for-testing-arm64.log`
  - generic-sim 링크는 x86_64 제외 필요(3rd-party xcframework가 arm64-sim 슬라이스만
    제공). 기본 `generic/platform=iOS Simulator`는 x86_64 링크에서 실패하므로 arm64
    한정이 이 워크트리의 정상 경로.
- focused Swift `TaptionTests/ProjectOpenWaveformABTerminalGateTests`: **8 executed /
  8 PASS / 0 FAIL** (iPad Pro 11-inch (M5) 시뮬레이터, test-without-building).
  - xcresult: `ios/Reports/TestResults/rev16-gate-20260722T021650Z.xcresult`
- full `TaptionTests`·XCUI 미실행(역할상 Dex 소유). 전체 Scripts python discover의
  26 fail/3 error는 전부 `test_audit_*`·localization·app-store-packet 등 이 PR과
  무관한 기존 실패이며 rev16 변경 파일과 의존관계 없음.

## USB 미검증 명시
- **USB 12-런치 매트릭스는 실행하지 않았습니다.** rev15 static false-PASS를 먼저
  제거하지 않으면 12-런치 결과가 non-authoritative가 되므로, 이번 턴은 그 false-PASS
  경로 제거에 한정했습니다. 실기기 build/install/readback과 live acceptance는 Dex
  소유이며 현재 미검증(OPEN)입니다.

## 덱스 확인 포인트 (PR #19 rev16 / 01.03.91 (423))
1. exact head `904e6ef4e48f1805a2694aa3e7a1b502707eb30c` / tree
   `f8de01005e03e9c473ac31bce08f3d1c179a4d22` 재확인.
2. focused `ProjectOpenWaveformABTerminalGateTests`(8, 괄호 셀렉터) + Python
   analyzer/runner 재현.
3. clean-source gate: dirty `ios/Taption` 상태에서 러너가 exit 7로 fail-closed 하는지,
   `ios/Reports`/`docs` dirty는 통과하는지 확인.
4. spoof seam 부재: `AB_TEST_ONLY_SPOOF_COMMIT_SHA` 설정해도 mismatch SHA가 여전히
   exit 2로 거부되는지.
5. (Dex 소유) 실기기 USB 12-런치 매트릭스 실행 판단 — 정적 게이트 PASS 확인 후에만.
   승인·USB·머지는 Dex/오너 결정.
