DEX_REVIEW_READY
역할: 서린 (QA Skepticism / Provenance & Privacy Guard)
범위: Taption Whisper Recognition implementation plan
읽은 파일:
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [AppleSpeechAutoCaptionPlan.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/AppleSpeechAutoCaptionPlan.swift)
- [AppleSpeechAutoCaptionPlanTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/Speech/AppleSpeechAutoCaptionPlanTests.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [development_plan.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/development_plan.md)

결론:
Whisper / Speech Recognition 자동 자막 생성 설계 상의 프라이버시(Privacy) 누수 및 기기 성능별 거짓 확신(False-Confidence) 위험 요소들을 감사했습니다. SFSpeechRecognizer가 로컬 모델 미지원 Locale 환경에서 쥐도 새도 모르게 Apple 서버 통신으로 우회되는 위험을 차단하고, 온디바이스 다운로드 모델의 라이프사이클을 안전하게 격리/관리하기 위해 개선되어야 할 검증 게이트를 식별했습니다.

findings:
1. **프라이버시 누수 및 거짓 확신 위험 (False-Confidence Risks)**:
   - SFSpeechRecognizer의 `requiresOnDeviceRecognition` 프로퍼티를 명시적으로 `true`로 설정 및 강제하지 않을 경우, 특정 언어/환경에서 조용히 Apple 서버를 이용한 네트워크 음성 인식을 시도하여 사용자 오디오 유출을 유발합니다.
   - 로컬 Whisper/SpeechAnalyzer 애셋 설치 (`requiresAssetInstallation == true`) 시 다운로드 도중의 네트워크 불안정, 유저 중단(cancellation), 디바이스 디스크 용량 부족에 따른 partial-download 상태를 감지하고 복구/검증(checksum)하는 가드가 현재 기획 및 구조상 비어 있습니다.

2. **단위/통합 테스트 누락 (Missing Tests)**:
   - `AppleSpeechAutoCaptionPlanner` 테스트는 capability 스냅샷의 단순 반환값만 검증할 뿐, 실제 애셋 설치 여부(`requiresAssetInstallation`)가 비동기적으로 진행 중이거나 실패했을 때 legacy 온디바이스 backend(`sfSpeechRecognizerOnDevice`)로 유연하게 폴백(fallback)되는 비동기 폴백 라이프사이클 테스트가 누락되어 있습니다.
   - 유저의 네트워크 인식 동의(`userAllowsNetworkRecognition`) 상태 변경이 발생했을 때, 즉시 실시간 세션이 취소되고 안전한 상태로 회수(tearDown)되는 분기 테스트가 필요합니다.

3. **App Store / Privacy / Device-proof Gaps**:
   - **개인정보 보호 정책 및 Info.plist**: 서버 백엔드 폴백을 선택할 경우 App Store 가이드라인 및 Info.plist의 `NSSpeechRecognitionUsageDescription` 외에 별도의 외부 서버 데이터 전송 안내에 대한 스펙이 미비합니다.
   - **기기 리소스 제한 프로파일**: 구형 Apple 실리콘 또는 A14 이하 디바이스에서 무거운 온디바이스 모델 구동 시 Jetsam(메모리 부족 강제종료) 및 CPU 과열이 발생할 수 있습니다. `DeviceResourceManager` 연계 하에 하드웨어 등급(M1/M2/M4 vs 구형 iOS 기기)에 따른 모델 다운로드 용량 제한 및 진입 차단 정책이 구체화되어야 합니다.

defer:
- Apple의 iOS 26 대비 신규 API인 `SpeechTranscriber` / `DictationTranscriber` 바인딩 정의는 프레임워크 타겟 지원 범위(iOS 18+)에 따라 실제 런타임 탑재 시점까지 컴파일 조건부 매핑(`@available(iOS 26.0, *)`)으로 우회해 두고 있으므로, 현재 시점의 컴파일 방해 요소는 없습니다.

덱스 확인 포인트:
- `SFSpeechRecognitionRequest` 생성 시 `requiresOnDeviceRecognition = true` 가 확실하게 보장되는지 API 가드 레벨 검사.
- `AppleSpeechAutoCaptionPlannerTests`에 비동기 다운로드 실패 시 `sfSpeechRecognizerOnDevice` 폴백 통합 시나리오 테스트 케이스 작성 유도.
