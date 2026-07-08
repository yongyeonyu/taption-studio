DEX_REVIEW_READY
역할: 한결 (Architecture)
범위: large file splitting refactoring plan
읽은 파일:
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift)

결론:
프로젝트 내 2,000줄을 돌파한 7개의 Swift 소스 파일에 대해, 기능(UI/UX/비즈니스 로직) 수정이 전혀 발생하지 않도록 설계를 유지하면서 책임에 따라 소스 코드를 분할하는 리팩토링 계획 및 우선순위 분석을 완료했습니다.

findings:
### 1. 폴더 분류 및 파일 나누기 기준
* **Target Line Limit**: 2,000줄 이상 소스 대상.
* **폴더 매핑 기준**:
  - `Core/Release`: 백엔드 descriptors, transcoders, core business logic.
  - `UI/Release`: 뷰 렌더링, 제스처 바인딩, 컴포지터 스타일.
  - `test / Tests / UITests`: 검증, 모킹, 자동화 UI 테스트 스펙.
* **파일 분리 전략**:
  - 설정/상수 전담 파일 추출 (`*Configuration.swift`, `*Constants.swift`)
  - 메인 클래스 extension으로 기능 도메인 파편화 (`ContentViewModel+FeatureName.swift`)
  - 하위 뷰 및 제스처 헬퍼 분리 (`*Subviews.swift`, `*Gestures.swift`)

### 2. 최장 라인 파일 식별
* **최장 파일**: [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift) (**5,014 lines**)

### 3. 리팩토링 우선순위 큐 (2,000줄 이상 전체 7개 대상)
1. **WhisperRecognitionSkeleton.swift (2,967 lines)**
   - *이유*: STT 코어 API 및 게이트와 모델 Manifest 유효성 검사 등 핵심 비즈니스 로직이 뭉쳐 있어, 병렬 아키텍처 작업 시 복잡도가 가장 높습니다.
   - *분리*: BackendCatalog, AudioPreprocessor, ModelCatalog, PerformanceProfile로 분할.
2. **ContentViewModel+WhisperProgressiveRecognition.swift (2,429 lines)**
   - *이유*: Progressive 자막 업데이트 UI 결합과 다운로드 수명 주기가 얽혀 있어 progressive latency 디버깅의 병목이 됩니다.
   - *분리*: SnapshotHandler, ModelLifecycle, StatusState로 분할.
3. **SubtitleFrameTrackView.swift (2,073 lines)**
   - *이유*: NLE 제스처 스크롤 및 룰러 드로잉 렉 분석 시, 거대한 단일 UI 뷰가 가독성을 방해합니다.
   - *분리*: View+Gestures, View+Subviews로 분할.
4. **SegmentTimelineChromeStyleResolver.swift (2,744 lines)**
   - *이유*: 렌더링 스타일 연산에만 국한되나, 마그네틱 스냅 하이라이트 상태와 겹쳐 크기가 과다합니다.
   - *분리*: Style+Constants, Style+Interactive, Style+Rendering으로 분할.
5. **BetaDeviceTestRunner.swift (5,014 lines)**
   - *이유*: 가장 거대하지만 테스트/자동화 유틸리티 성격이 강해 제품 기능 갱신 영향도가 상대적으로 낮습니다.
   - *분리*: Runner+Config, Runner+Basic, Runner+STT, Runner+AV1, Runner+Logger로 분할.
6. **ContentViewModelTests+Edit.swift (2,812 lines)**
   - *이유*: 유닛 테스트 코드로, 기능 영향도가 낮습니다.
   - *분리*: Tests+UndoRedo, Tests+Merge, Tests+BoundaryDrag로 분할.
7. **TaptionUITests.swift (4,675 lines)**
   - *이유*: UI 자동화 스크립트 모음으로 제품 빌드 성능이나 로직 결합도가 없습니다.
   - *분리*: UITests+Editor, UITests+Edit, UITests+STT, UITests+Monetization으로 분할.

defer: (none)
덱스 확인 포인트:
- 본 리팩토링 계획은 `docs/planning_queue/ACTION_ITEMS.md` 및 `implementation_plan.md`에 등재되었으며, 최종 쪼개기 구현 시 `git diff`를 통해 UI/UX 기능 정책이 100% 무수정 보존되는지 검증할 수 있도록 테스트 러너 단위의 hard assertion을 셋업하는 것을 제안합니다.
- **업데이트 파일**: [refactoring_plan_20260701.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/refactoring_plan_20260701.md) (인덱스 반영 완료)
