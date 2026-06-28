DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: STT menu/model action wiring changed files
읽은 파일:
- [ios/Taption/ContentView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/ContentView.swift)
- [ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift)

결론:
`ContentView` 와 `ContentViewModel+WhisperProgressiveRecognition` 의 STT 모델 상태 기계 및 액션 바인딩(wiring)을 검토한 결과, **다운로드 취소 시의 디스크 임시파일 누수 리스크**와 **하단 메뉴 전환 시의 STT 태스크 고아 현상(Orphaned Task)**이 식별되었습니다. 이를 극복하기 위한 QA 체크리스트와 채택/보류(Adopt/Hold) 조율안을 수립했습니다.

findings:
1. **누락된 예외 액션 (Missing Actions / Disk Leak)**
   - **다운로드 취소 잔재**: `cancelWhisperRecognitionModelDownload`가 트리거될 때 `task.cancel()`로 스레드 중단은 처리되지만, 로컬 샌드박스 다운로드 경로(`tmp/` 또는 모델 캐시 디렉토리)에 쓰이다 만 불완전 임시 파일(`.part` 등)을 소거하는 물리 청소 로직이 결여되어 있습니다.
   - **재생성 오염**: 오염된 임시 파일이 디스크에 방치될 경우, 유저가 다시 다운로드를 시도할 때 Checksum Validation 에러가 발생하여 다운로드 불가 상태에 빠지는 무한 루프 위험이 있습니다.

2. **UI 일관성 결함 (UI Consistency / Task Lifecycle Lock)**
   - **오아 태스크 (Orphaned Task)**: STT 인식 동작(`recognizing`)이 수행 중인 상황에서 유저가 하단 바의 다른 탭 메뉴(예: 'Style', 'Settings')를 클릭하여 이탈할 경우, 현재 활성화된 STT 비동기 태스크가 강제로 정지(`stopWhisperRecognition`)되는지 혹은 백그라운드 유지되는지에 대한 생명주기 고정 가드가 없습니다.
   - **상태 오인**: 탭 전환 후 다시 STT 메뉴로 돌아왔을 때, UI 바인딩 지연으로 인해 스피너는 멈췄으나 백그라운드 스레드에서는 인식 엔진이 계속 CPU를 소모하며 중복 가동되는 레이스 컨디션 우려가 있습니다.

3. **테스트 격차 (Test Gaps)**
   - `ContentViewModelTests.swift` 내에 ASR 라이프사이클(다운로드 -> 취소 -> 디스크 정합성 -> 인식 중단)을 커버하는 Mock/Integration 테스트가 전무합니다. 실제 다운로드와 디스크 정리의 Cascading 삭제 동작이 XCTest 단에서 통과하는지 강제 검증되어야 합니다.

adopt_hold_suggestions:
- **Adopt (즉시 채택)**:
  - 다운로드 취소(`cancelWhisper...`) 시 모델 스토어 디렉토리 내의 불완전 임시 파일을 물리 삭제(`FileManager.default.removeItem`)하는 방어 루틴 삽입.
  - STT 인식 중에 타임라인 조작이나 에디터 종료 시 `stopWhisperRecognition()`이 동기화 호출되도록 `ContentViewModel.deinit` 및 이탈 경로에 강제 가드 보강.
- **Hold (보류)**:
  - 모델 다운로드 도중 앱이 백그라운드로 전환되었을 때 Background Session을 통해 다운로드를 계속 이어가는 백그라운드 태스크 연동은 복잡도가 높으므로 post-v1으로 보류합니다.

덱스 확인 포인트:
- **인식 중 탭 이동 차단**: STT 진행 중(Progress 1% ~ 99%)일 때는 하단 탭 바 터치 및 에디터 화면 편집 인터랙션을 완전 차단(Modal Disable Screen)할 것인지, 혹은 백그라운드 동작을 허용할 것인지의 UX 정책 결정 필요.
