DEX_REVIEW_READY
역할: 한결
범위: ACTION_ITEMS.md 최상단 live queue P0 분석 (`release-critical code review / refactor / md sync`)
결론: 최상단 live queue 1개 항목에 대한 소유 파일(Owner files), 회귀 리스크(Regression risk), 검증 계획(Proof plan) 정리 완료.

### findings:

#### 1) Owner files (소유 파일 범위)
* **상태 제어 및 뷰포트**:
  - `Taption/UI/Release/EditorCanvasView.swift` 및 `EditorCanvasView+Keyboard.swift`
  - `Taption/UI/Release/VideoTimelinePanels.swift`
  - `Taption/UI/Release/ContentViewModel.swift`
* **자막 트랙 및 터치 제스처**:
  - `Taption/UI/Release/SubtitleFrameTrackView.swift`
  - `Taption/UI/Release/TimelineDiamondHandleView.swift`
* **아키텍처 및 백엔드 서비스 (Long Files)**:
  - `Taption/Core/Export/AV1HEVCTranscodingService.swift` 및 분리된 트랜스코더 서브파일들 (`AV1ReaderWriterHEVCTranscoder.swift`, `AV1ImageGeneratorHEVCTranscoder.swift` 등)
  - `Taption/Core/Export/LumaProjectExport.swift` 및 `LumaStoreZipWriter.swift`

#### 2) Regression risk (회귀 리스크)
* **Swift 6 Actor Isolation 전환 리스크**: DTO 및 pure policy 값 객체들에 `nonisolated` 지정을 늘리는 과정에서, `ContentViewModel` 내부의 비동기 태스크가 MainActor 격리를 위반하여 런타임 갱신 시 충돌하거나 데드락이 발생할 가능성.
* **비동기 태스크 수명 관리 리스크 (`Task.detached` 제거 부작용)**: `Task.detached`를 제거하고 부모 Task 수명 주기에 바인딩하는 과정에서, 화면 전환(Dismantle) 시 의도치 않은 조기 Cancellation이 트리거되어 waveform 렌더링이 중단되거나 트랜스코딩 파일 저장이 불완전한 상태로 누락될 리스크.
* **AdMob 및 SDK 오버레이 경계**: AdMob SDK 관련 residual warning 해결 중 메인 UI 스레드 블로킹이나 가상 키보드 높이 감지 루틴 오인으로 인한 배너 로드 실패 리스크.

#### 3) Proof plan (검증 계획)
* **정적 점검 (Build Warnings Guard)**:
  - Xcode generic iOS platform build warning 0 달성을 위해 clean build 실행 후 컴파일러 경고 목록 집중 수집.
* **유닛 테스트 회귀 방지**:
  - `KeyboardNavigationOverlayPolicyTests`, `SubtitleTimelineRowsTests`, `AV1HEVCTranscodingServiceTests` 등의 focused unit tests (약 400여 개)를 로컬 시뮬레이터 환경에서 병렬 실행 검증.
* **실기기 Integration Smoke Test**:
  - `Scripts/install_connected_device.sh`를 구동하여 iPad에 배포한 후, 자막 경계 드래그 조절 -> 키보드 명시적 닫기 -> 동영상 재생 토글 흐름이 흔들림 없이 복귀하는지 3회 이상 수동 시나리오 검사.

defer: (none)
덱스 확인 포인트: `release-critical` P0 큐는 1차 clean-up이 마무리된 상태이므로, 다음 릴리즈 체크포인트인 `01.00.12 (47)` 빌드 적용 시 GoogleMobileAds umbrella header warning 외의 residual warnings가 완전히 제거되었는지 확인이 필요합니다.
