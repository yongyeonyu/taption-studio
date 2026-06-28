DEX_REVIEW_READY
역할: 서린 (QA / False-Confidence / Fixture Truth)
범위: NLE validation coverage gap
읽은 파일:
- [VALIDATION.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/VALIDATION.md)
- [test_case.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_case.md)
- [NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md)
- [NLE_EXECUTION_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_EXECUTION_PROTOCOL.md)
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)
- [audit_nle_goal_completion.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/audit_nle_goal_completion.py)
- [run_nle_real_device_proof_gate.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_nle_real_device_proof_gate.py)
- [run_nle_goal_protocol_preflight.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_nle_goal_protocol_preflight.sh)

결론:
현재 Taption NLE의 검증 자동화 도구들(Preflight, Real-Device Proof Gate, Goal Completion Auditor)과 실기기 테스트 러너(`BetaDeviceTestRunner`)가 각기 독립적으로 작동하여 전체 검증 매트릭스를 일관되게 묶지 못하는 5대 Validation Coverage Gap을 진단했습니다. 이에 따른 즉시 도입(Adoption) 및 보류/이관(Defer) 항목을 파일과 기능 단위로 정리했습니다.

findings:
### 1. 단일 통합 검증 시나리오 부재 (BetaDeviceTestRunner.swift Gap)
* **현황**: `BetaDeviceTestRunner.swift` 내의 `performBetaDeviceTest`는 `configuration.plan` 분기에 따라 개별 테스트 시나리오(`basicFeatures`, `av1Route`, `av1CancelCleanup` 등)를 독립적으로만 실행합니다. `deviceRegression` 조차도 AV1 변환 경로나 취소 클린업, Whisper STT 검증을 동반하지 않습니다.
* **위험**: 전체 빌드 테스트를 단일 기기 세션에서 완전히 관통하여 검증하는 통합 매트릭스가 없어, 각 기능별 테스트 간 영향도나 상태 오염(Stale state)을 걸러낼 수 없습니다.
* **제안 (Adoption)**: `BetaDeviceTestRunner.swift`에 `.fullValidationMatrix` 플랜을 추가하여 기본 UX -> NLE 재생/써멀 -> Whisper STT -> AV1 트랜스코딩 & 취소 시나리오를 선형으로 순차 실행하고 단일 `beta-device-test.jsonl`에 병합 수집하도록 개선해야 합니다.

### 2. 코드 수정에 따른 Visual Proof 신선도 만료 (Visual ROI Proof Gap)
* **현황**: `audit_nle_goal_completion.py` 실행 시 `real_device_visual_proof`가 `partial` 판정을 받습니다. 이는 비주얼 증거 기준 커밋(`9c2ff7d`) 이후 `BetaDeviceTestRunner.swift`나 `ContentViewModel+AV1Transcoding.swift` 등의 코드가 변경되어, 기존 촬영본이 최신 HEAD 기준의 동작을 증명하지 못하기 때문입니다.
* **위험**: 레이아웃이나 UI가 실기기 상에서 미세하게 틀어졌음에도 이전 스크린샷 증적을 재활용하여 검증을 통과하는 거짓 신뢰(False-Confidence)에 노출됩니다.
* **제안 (Adoption)**: 코덱 라우트 등 에디터 비주얼에 간접 영향을 주는 파일이 수정되면, `run_nle_goal_protocol_preflight.sh` 수준에서 visual-proof 해시 정합성 실패를 강하게 에러로 리턴하고 실기기 ROI 캡처 리프레시를 유도하는 로직을 자동화 빌드 스텝에 반영해야 합니다.

### 3. 고빈도 성능 통계와 개별 테스트 구간의 상관관계 누락 (Log/Tracing Gap)
* **현황**: `latest.jsonl`에 기록되는 120Hz/30fps 렌더링 성능 지표(CPU p95, 프레임 드랍)는 앱 기동 전체 기간의 평균/누적치이므로, 특정 테스트 시나리오(예: 재생 중 틱 렌더링) 도중 발생한 순간적인 히치(Hitch)나 리빌드를 고립 추적하기 어렵습니다.
* **위험**: AV1 변환 실행 중에 발생하는 고온 발열 구간과 일반 자막 편집 중의 CPU p95가 희석되어 버그 검출력이 약화됩니다.
* **제안 (Adoption)**: `BetaDeviceTestRunner.swift`에서 각 서브 테스트 시작/종료 시점마다 `nle_playback_test_start` / `av1_transcode_test_start` 등의 앵커 로그를 `latest.jsonl` 전역 로그에도 발행하고, `analyze_device_timeline_log.py` 파서가 이 앵커 타임스탬프 구간 내의 메트릭만 부분 필터링하여 통계를 낼 수 있도록 결합해야 합니다.

### 4. 라이선스 및 바이너리 검증의 파이프라인 부재 (Software Codec Gate Gap)
* **현황**: `software_codec_release_gate.json` 내부의 `license_notice` 및 `binary_size_review`는 완전히 수동 기록으로만 open/approved 상태가 관리되고 있습니다.
* **위험**: 아카이빙이나 빌드 세팅 수정 시 실수로 VLC 정적 라이브러리가 포함되거나 라이선스 고지 누락 상태로 릴리즈 될 수 있습니다.
* **제안 (Adoption)**: `write_release_binary_size_observations.py` 실행 시 built framework 내의 VLC 라이선스 텍스트 포함 여부와 `.ipa` 바이너리 정적 검사를 자동으로 수행하여 게이트 값을 오토 파일링(Auto-filing)하는 셸 검증 스텝을 배치해야 합니다.

defer:
### Defer / 보류 및 이관 제안
1. **App Store Review Approval Gate의 자동화 (Defer)**:
   - App Store Connect API나 수동 심사 승인은 외부 네트워크 및 사람의 심사 프로세스 영역이므로, 스크립트 기반 검증 파이프라인에서 완전히 자동화하는 것은 불가능합니다.
   - *제안*: 이 게이트는 현상 유지하여 `software_codec_release_gate.json` 내 수동 checklist 필드로 잔류시키고 빌드 자동화에서는 검사만 수행(Read-only)하도록 격리합니다.
2. **OpenCV/Dense Optical-Flow 실기기 실시간 검증 (Defer)**:
   - `optimize.md` 연구 노트에 언급된 Dense optical flow 연산은 iPad 성능에 오버헤드를 유발하여 drag-time 성능을 왜곡할 수 있습니다.
   - *제안*: 실기기 검증 시에는 이 메트릭 수집을 완전히 보류하고, 데스크톱 rehearsal 시나리오나 오프라인 프로파일 스텝으로 분리 이관합니다.

덱스 확인 포인트:
- [audit_nle_goal_completion.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/audit_nle_goal_completion.py#L866)의 `criteria` 판정 시 visual proof 만료로 인한 `gated_visual_status` 전파 방식의 안전성 검토.
- `run_nle_real_device_proof_gate.py`에 `--final-gate` 옵션 주입 시, 릴리즈 심사 통과를 보장할 수 있는 binary size 차이 임계값(Threshold)을 스크립트에 고정 매개변수로 주입할 것인지 여부.
