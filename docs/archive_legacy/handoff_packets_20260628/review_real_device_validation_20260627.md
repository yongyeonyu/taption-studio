DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: real_device_validation_debug_beta_changes
읽은 파일:
- [docs/real_device_testing/README.md](file:///Users/u_mo_c/Documents/taption/docs/real_device_testing/README.md)
- [ios/Scripts/run_real_device_validation.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_real_device_validation.sh)
- [ios/Scripts/run_beta_device_test.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_beta_device_test.sh)
- [ios/Taption/test/BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)

결론:
실기기 자동검증 인프라(`BetaDeviceTestRunner` 및 자동화 쉘 스크립트)의 최신 변경 내역을 검토하여, (1) 릴리즈 프로덕션 바이너리 내 테스트 코드 유출 위험(Release Boundary), (2) 실제 UI 터치 영역 차단 상태를 감지하지 못하는 API 호출식 의사 성공 위험(Gesture vs Logic Divergence), (3) 낡은 스냅샷 복사 오인으로 인한 검증 누출 위험(Stale Artifact Leak)을 식별하고 방어책을 수립했습니다.

findings:
1. **릴리즈 빌드 경계 유출 리스크 (Release Boundary Guard)**
   - **위험**: `BetaDeviceTestRunner.swift` 는 `#if DEBUG` 블록으로 봉인되어 있고 `run_real_device_validation.sh`도 `Release` 설정을 차단하지만, 만약 내부 배포용 아카이브(AdHoc 등)가 Debug 구성을 상속받아 컴파일되면서 `TAPTION_BETA_DEVICE_TEST=1` 환경변수가 활성화될 경우, 릴리즈 바이너리에 테스트 구동 루프가 유출되어 실사용자 화면이 굳거나 앱이 crash되는 리스크가 있습니다.
   - **대책**: `TaptionApp.swift` 진입점에서 `TAPTION_BETA_DEVICE_TEST` 플래그 활성화 조건에 `#if DEBUG` 및 `AppEnvironment.isInternalBuild == true` 가드까지 다중 연동하여 프로덕션 유출을 차단해야 합니다.

2. **실제 UI 터치 타겟과 API 모델 호출 간의 괴리 (Gesture vs Logic Divergence)**
   - **위험**: 러너가 버튼의 터치 영역 오버플로우나 겹침으로 인한 실제 클릭 불가를 검증하지 못하고, `ContentViewModel` 의 액션 메소드(예: `startWhisperRecognition()`)를 백그라운드 API 레벨에서 강제 기동하는 방식으로 스텝을 통과시킨다면, 화면상으로는 조작이 불가능함에도 테스트는 통과하는 **의사 성공(False-Confidence)**을 만듭니다.
   - **대책**: 모델 로직 기동 테스트와 더불어, 각 스텝 직후 뷰 계층의 `accessibilityIdentifier` 타겟 존재 여부 Assert와 실제 인터랙션 로그(`input.jsonl`)의 터치 이벤트 매핑을 대조해 UI 유효성을 합동 입증해야 합니다.

3. **이전 세션 찌꺼기 스냅샷 파일의 복사 오인 (Stale Artifact Leak)**
   - **위험**: 테스트 진행 중 렌더링에 실패하거나 스냅샷 캡처가 누락되었음에도 불구하고, 디바이스의 Sandbox 디렉토리(`Documents/test/`)에 남아 있던 이전 세션의 스냅샷 파일(`beta-device-test-*.png`)이 청소되지 않은 채 Mac 호스트로 전량 재수집되어 성공 결과물로 둔갑할 위험이 있습니다.
   - **대책**: `run_beta_device_test.sh` 구동 직후 디바이스의 `Documents/test/` 하위 PNG 파일들을 강제 Pruning(선제 소거)하고, 파일명에 고유한 `RUN_ID`를 접두어로 주입하여 타임라인 스냅샷 정합성을 물리 분리해야 합니다.

defer:
- 실기기 테스트 러너 구동 시 기기 화면을 물리적으로 녹화(Video Screen Capture)하여 Mac 호스트로 전송하는 오토 레코딩 피처는, `devicectl` 동영상 캡처 API 안정화 시점까지 보류(defer)합니다.

덱스 확인 포인트:
- **TestFlight 테스팅 가드**: 내부 TestFlight 빌드(`InternalBeta`) 환경에서 실기기 자동 검증이 기동되도록 허용할 것인지, 오직 로컬 USB 유선 디버깅 환경(`LocalDebug` via Xcode)으로만 검증 대상을 한정할 것인지 빌드 채널 정책 조율 필요.
