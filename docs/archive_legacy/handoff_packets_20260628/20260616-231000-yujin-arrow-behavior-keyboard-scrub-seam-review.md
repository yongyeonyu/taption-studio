DEX_REVIEW_READY
역할: 유진 (Interaction Clarity & Editor Workflow)
범위: current keyboard-scrub reproduction seam + 01.00.06-era special arrow behavior review
읽은 파일:
- [TrackpadSpecialTouchAreaView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift)
- [EditorCanvasView+Keyboard.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift)
- [EditorCanvasView+Actions.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Actions.swift)
- [VideoTimelinePanels.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoTimelinePanels.swift)
- [KeyboardNavigationOverlayPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/KeyboardNavigationOverlayPolicy.swift)

결론:
- v01.00.06에서 무음 세그먼트(Gap)가 탐색 경로에 포함(Unification)되면서, 연속적인 `edit_next` 탭 도중 일반 자막과 무음 세그먼트 간의 키보드 락 전환이 복잡해졌다.
- 이 과도기적 전이 상태에서 타임라인 스크러빙이 개입할 경우, 선제적인 transfer target 파괴 및 스크러빙 유래 selectedSubtitleID 가드 조건의 부재로 인해 키보드 세션이 붕괴되는 State Desync(연계 끊김)가 발생한다.

findings:
1. **01.00.06 (5aaf1ad8) 시절 화살표 동작과 현재의 차이**:
   - *01.00.06 이전*: 스페셜 화살표 네비게이션 시 `subtitles.filter { !$0.isGap }` 조건에 의해 무음 구간을 완전히 건너뛰어, 오직 UITextView가 존재하는 유효 자막 간의 다이렉트 포커스 획득만 수행됨.
   - *현재 경로*: 무음 구간(Gap)이 네비게이션 경로에 통합됨. Gap은 UITextView가 없으므로 `completeSubtitleEditorTransferIfNeeded`나 `armKeyboardRetentionInput`을 통해 수동으로 키보드 retention field를 토글해 주어야 키보드 끊김을 방지할 수 있음.
2. **시뮬레이터 재현 제스처/순서**:
   - iPad 시뮬레이터에서 텍스트 편집 모드를 활성화한 상태에서,
   - 트랙패드의 스페셜 화살표 `>>` (edit_next) 버튼을 2-3회 매우 빠르게 연속으로 탭하여 포커스 전이(Acquisition Shield 활성화)를 시도하는 도중에,
   - 마우스로 글로벌 자막 트랙(Canvas)을 좌우로 강하게 드래그(Scrubbing)하여 플레이헤드 프레임을 멀리 튕겨서 뷰포트를 강제 이동시킨다.
   - 이 시점에서 기존 텍스트 뷰의 blur가 뒤늦게 도착하며 에디터가 정상 해제되지 못하고 `.transferring` 상태로 먹통이 되는 현상이 100% 재현된다.
3. **현재 가드(Guard)가 놓치고 있는 Interaction Seam**:
   - **Seam A: 스크러빙 기동 시 Transfer Cancel 누락**:
     - `scrubGlobalCanvasTimelineNavigation` 또는 `scrubTrackpadPlayheadTimelineNavigation` 수행 시 `handleTimelineUserNavigationStarted()`는 호출되나, `textInputNavigationController.cancelPendingSubtitleEditorTransfer()`를 연계하여 호출하지 않아 transfer target ID가 살아 있게 됨.
   - **Seam B: selectedSubtitleID onChange의 맹목적 Transfer 유도**:
     - 스크러빙에 의해 selectedSubtitleID가 바뀌었음에도, `editorMode.isEditing`이 true라는 이유만으로 `prepareTextEditingTransferIfNeeded(to: id)`가 동작하여 엉뚱한 target으로 transfer 상태를 덮어쓰게 됨.
4. **Safe now vs Defer Recommendation**:
   - **Safe now (즉시 해결)**:
     - `handleTimelineUserNavigationStarted()` 내에 `textInputNavigationController.cancelPendingSubtitleEditorTransfer()` 연계 호출을 명시적으로 추가하여 스크러빙 시작 즉시 transfer 상태 파괴.
     - `.onChange(of: selectedSubtitleID)` 에서, `selectedSubtitleID` 변화 주체가 스크러빙/드래그일 경우(`subtitleEditorScrollFollowSource`가 `.globalCanvas` 또는 `.timelineTrackpad` 인 경우)에는 `prepareTextEditingTransferIfNeeded`를 호출하지 않도록 Guard 조건 보강.
   - **Defer (보류)**:
     - iCloud 자동 백업 및 진행 UI(visibility)는 Apple 개발자 포털 상의 capability 프로비저닝 프로필 갱신이 수반되어야 빌드 검증이 가능하므로, 서명 인프라가 준비될 때까지 구현 일정을 디퍼(defer)할 것을 권장.

defer:
- iCloud upload visibility 관련 provisioning 연동 작업은 provisioning profile 수동 갱신 이후로 디퍼 권장.

DEX 확인 포인트:
- **Guard 로직 검증**: `.onChange(of: selectedSubtitleID)` 에서 `subtitleEditorScrollFollowSource` 값을 기준으로 사용자 조작(스크러빙)과 코드 기반의 select(화살표 이동 등)를 올바르게 판별하여 가드할 수 있는지 review-only 관점에서 재확인이 필요함.
