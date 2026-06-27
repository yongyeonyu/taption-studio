# complete_action_item.md

## 목적
- `ACTION_ITEMS.md`에서 완료된 항목만 분리해 보관하는 참고용 아카이브다.
- 현재 실행 큐는 항상 `ACTION_ITEMS.md`만 본다.
- 이 파일은 최신 릴리즈(v01.00.19) 관련 hotfix 및 6월 하순 이후의 완료 이력만 유지한다.
- 더 오래된 완료 이력은 [complete_action_item_complete.md](complete_action_item_complete.md)로 이관하여 보존한다.

## 이관 메모
- 2026-06-27 기준으로 `01.00.18 (74)` 이전 완료 항목들을 `complete_action_item_complete.md`로 분리 이관했다.

## 2026-06-27

- `bottom STT menu / Whisper action proof`
  - 완료: 하단 오른쪽 메인 메뉴의 `자막` 다음 위치에 STT 메뉴 유지,
    한국어 `자막인식` / 영어 `STT` 표시, 모델 3종 선택, 다운로드
    진행 상태, 다운로드 취소, 삭제, Recognition 시작/중지, 생성 자막
    형광 파랑 스타일 proof를 연결된 iPad에서 검증했다.
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/beta-device-test.jsonl`
  - screenshot:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-test-output/beta-device-test-stt_menu_generated_subtitle_cyan.png`
  - termination:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-terminate-status.txt`

## 2026-06-28

- `v01.00.19 TestFlight release closeout`
  - 완료: 앱 버전을 `01.00.19`, 빌드 번호를 `75`로 올리고
    `docs/release_notes/RELEASE_v01.00.19.md`를 추가했다.
  - 완료: Release archive/export/upload가 성공했고 App Store Connect에서
    `VALID` / `INTERNAL_ONLY`로 확인했다.
  - proof:
    - archive: `ios/Reports/Archives/Taption-01.00.19-75.xcarchive`
    - export: `ios/Reports/TestFlightExport/01.00.19-75/Taption.ipa`
    - upload log: `ios/Reports/Logs/testflight-upload-01.00.19-75.log`
    - delivery UUID: `7919fed2-fa94-433b-8ee8-44d4b6384376`
  - 검증:
    - `cd ios && Scripts/validate_version.sh`
    - `python3 -m unittest discover ios/Scripts -p 'test_*.py'`
    - `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
    - `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
    - `python3 ios/Scripts/audit_software_codec_release_gate.py --repo-root . --require-release-ready`

- `docs action queue consolidation`
  - 완료: `docs/planning_queue/ACTION_ITEMS.md`에서 완료된 NLE/Whisper/STT/AV1
    proof 항목을 제거하고, live queue에는 release blocker, NLE remaining
    guard, subtitle-video audio export, real-device automatic validation proof,
    Recognition release work, post-release roadmap만 남겼다.
  - 완료: NLE/Whisper 설계 문서는 reference로 유지하고, 실행 항목의 source
    of truth는 `docs/planning_queue/ACTION_ITEMS.md`로 고정했다.
  - 완료: `docs/README.md`, `docs/project_reference/PROJECT_STRUCTURE.md`,
    `docs/quality_validation/VALIDATION.md`, `docs/quality_validation/test_case.md`,
    `docs/real_device_testing/README.md`에 실기기 검증 문서 라우팅을 반영했다.
  - 완료: 루트 `implementation_plan.md`, 루트 `ORIGINAL_REQUEST.md`,
    `ios/ORIGINAL_REQUEST.md`를
    `docs/archive_legacy/root_docs_20260628/` 아래로 보존 이동하고,
    active docs/scripts는 `docs/nle_engine/optimize.md`와
    `docs/planning_queue/ACTION_ITEMS.md`를 보도록 보정했다.
  - 검증:
    - `git diff --check`
    - `ios/Scripts/check_agent_harness.sh`
    - `python3 ios/Scripts/test_audit_av1_current_path.py`
    - `python3 ios/Scripts/test_audit_nle_goal_completion.py`

- `Debug/Beta real-device validation harness`
  - 완료: `ios/Scripts/run_real_device_validation.sh`를 추가하고, 기존
    `run_beta_device_test.sh`에 video+same-basename SRT staging을 연결했다.
  - 완료: `real_device_basic_validation` / `real_device_full_validation` 플랜을
    `ios/Taption/test/BetaDeviceTestRunner.swift`에 추가했다.
  - 완료: UI state log, assertion log, visual snapshot copy-back, post-test
    termination flow를 Debug/Beta 경로에 연결했다.
  - 완료: Release generic iOS build가 통과하여 release compile surface를 깨지
    않는 것을 확인했다.
  - 남은 증거: 실제 iPad run은 기기 잠금 때문에 실행되지 못했으며, 잠금 해제
    후 `ACTION_ITEMS.md`의 `real-device automatic validation proof`로 닫는다.

- `NLE / AV1 / software codec proof archive`
  - 완료: C71-C88 계열 NLE runtime, visual ROI, diagnostics final-gate, AV1 route,
    AV1 cancellation cleanup, 90s soak, codec route table, validation matrix,
    binary-size observation, owner decision, and software-codec release gate
    proof를 완료 증거로 보존했다.
  - 대표 proof:
    - `docs/nle_engine/NLE_C71_RUNTIME_HOT_PATH_FINAL_GATE_CHECKPOINT_20260627.md`
    - `docs/nle_engine/NLE_C85_VALIDATION_MATRIX_REAL_DEVICE_PROOF_CHECKPOINT_20260627.md`
    - `docs/nle_engine/NLE_C88_SOFTWARE_CODEC_RELEASE_GATE_APPROVAL_20260627.md`
    - `docs/validation_evidence/nle_validation_matrix_real_device_proof.json`
    - `docs/validation_evidence/software_codec_release_gate.json`

- `Whisper/STT C09 proof archive`
  - 완료: post-v1 correction contract, progressive real-device proof, STT menu
    model management proof, generated subtitle fluorescent-cyan style proof를 완료
    증거로 보존했다.
  - 대표 proof:
    - `docs/speech_stt/WHISPER_C09_POST_V1_CORRECTION_CHECKPOINT_20260627.md`
    - `ios/Reports/WhisperProgressiveProof/20260627T-final-whisper-progressive/whisper-progressive-proof-20260627T-final-whisper-progressive.jsonl`
    - `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/beta-device-test.jsonl`
