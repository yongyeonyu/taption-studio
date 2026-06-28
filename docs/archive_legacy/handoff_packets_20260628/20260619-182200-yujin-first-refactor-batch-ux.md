DEX_REVIEW_READY
역할: 유진
범위: first executable refactor batch UX risk only
읽은 파일:
- implementation_plan.md
- ios/Taption/UX/Common/EditorUIMode.swift
- ios/Taption/UI/Release/EditorCanvasView+Mode.swift
- ios/Taption/UI/Release/TrackpadSpecialTouchAreaView.swift
- ios/Taption/UI/Release/VideoPlayerPanelView.swift
- ios/Taption/UI/Release/EditorCanvasView+LandscapeEditingFrames.swift
- docs/agent_communication/sentinel/handoffs/20260619-181037-hangyeol-editor-refactor-review.md
- docs/agent_communication/sentinel/handoffs/20260619-181230-seorin-editor-refactor-qe-review.md
- docs/agent_communication/sentinel/handoffs/20260619-182000-hangyeol-first-refactor-batch.md

결론:
첫 refactor batch가 user-facing editor trust를 깨지 않으려면 다음 기준을 엄격히 적용해야 합니다.
1. [Resize Handle] 비디오 플레이어의 이중 핸들(충돌 발생)은 첫 배치에서 반드시 해결(포함)하여 단일 Owner(`EditorCanvasView`) 및 단일 상태로 단일화해야 합니다.
2. [Keyboard Dismiss Policy] `EditorUIMode`에서 Heuristic 로직을 걷어내고 `EditorCanvasView+Mode`로 이관(포함)하여, 키보드 소멸 시점의 비동기 포커스 소실 레이스 컨디션에 따른 화면 찌그러짐(stuck) 문제를 즉시 방제해야 합니다.
3. [Special Button DragGesture] 터치 가로채기(Touch Stealing) 및 접근성(Accessibility) 훼손 리스크가 큰 `DragGesture(minimumDistance: 0)` 버튼 구현은 첫 배치에서 반드시 제외(보류)하고 standard SwiftUI Button 및 UIKit overlay 보존 방식으로 우회해야 합니다.
4. [Timeline Hit-Test] ZStack 오버레이 계층 분리로 인한 타임라인 스크러빙/자막 드래그 먹통(occlusion)을 방지하도록 `allowsHitTesting(false)` 등 터치 패스스루 속성 정의를 첫 배치에 포함(유지)해야 합니다.

findings:
### 1) resize handle owner 단일화 (UX 신뢰 및 조작 완결성)
- **현상**: `VideoPlayerPanelView`의 오버레이 핸들과 `EditorCanvasView+LandscapeEditingFrames`의 코너 핸들이 동일 좌하단 지점에 겹쳐 렌더링되며 조작 시 한쪽은 반응하지 않는 먹통(Inert) 상태 발생.
- **UX 위험**: 조작 불능 상태의 핸들이 화면에 잔존하여 사용자 신뢰 붕괴.
- **First Batch 포함**: `VideoPlayerPanelView` 내의 L자 핸들 렌더링 블록을 삭제하고, `EditorCanvasView` 단의 단일 핸들이 `activeLandscapeEditingVideoStartX` 상태를 제어하도록 단일화하는 조치를 반드시 첫 배치에 포함.
- **First Batch 제외**: 두 핸들을 남겨둔 채 다음 배치로 미루는 행위 금지.

### 2) keyboard-dismiss policy 위치 이동 (에디터 레이아웃 억류 stuck 방지)
- **현상**: `shouldUseLandscapeNormalAfterKeyboardDismissal`이 Pure Presentation Enum인 `EditorUIMode`에 정의되어 있음.
- **UX 위험**: UIKit의 포커스 resign 비동기 통보와 키보드 숨김(`keyboardWillHide`) 이벤트의 순서 차이로 인해, 키보드가 닫혔으나 에디터 레이아웃은 여전히 편집 모드에 갇혀 화면이 깨진(stuck) 상태에 진입할 위험이 큼.
- **First Batch 포함**: Enum 내부의 policy 메서드를 `EditorCanvasView+Mode` 또는 `KeyboardNavigationOverlayPolicy`로 이관하고, 키보드 해제 직후 포커스 상태를 실시간 확인하도록 구현을 첫 배치에 묶음.
- **First Batch 제외**: 뷰 모델 계층에 키보드 dismiss 복구 로직을 잔존시키는 방식 제외.

### 3) special button DragGesture 보류 (터치 간섭 및 접근성 확보)
- **현상**: `SpecialTouchAreaKeyboardPreservingButton`에서 키보드 유지를 위해 standard SwiftUI Button 대신 `DragGesture(minimumDistance: 0)`을 직접 걸어 탭을 가로채고 있음.
- **UX 위험**: (1) 타임라인 스크러빙 또는 스크롤 뷰 스와이프 시 터치 가로채기(Touch Stealing) 유발, (2) SwiftUI Accessibility API가 standard Button으로 인식하지 못해 VoiceOver 접근성 무력화, (3) 프레스 피드백(Highlight) 결여.
- **First Batch 포함**: standard SwiftUI Button(또는 UIKit 기반 focus-preserving button) 사용 유지.
- **First Batch 제외**: `DragGesture(minimumDistance: 0)`을 통한 저수준 터치 억류 구현을 첫 배치에서 전면 배제 및 보류(Defer).

### 4) timeline hit-test 유지 (스크러빙/드래그 활성 유지)
- **현상**: 터치패드, special navigation button, timeline canvas, zoom toolbar 등이 복잡한 ZStack 오버레이 레이어로 배치되어 레이아웃이 겹침.
- **UX 위험**: 투명한 여백이나 오버레이 컨테이너가 터치를 흡수하여, 하단 타임라인의 자막 선택, 드래그 snap, 혹은 무음 segment 스와이프 등의 UX 기능이 오동작하거나 먹통(Blocked)이 됨.
- **First Batch 포함**: 각 ZStack 오버레이의 컨테이너 경계에 `allowsHitTesting(false)`를 명시하고 터치 영역을 좁게 제어하여 타임라인 패스스루(hit-test)를 유지하는 처리를 첫 배치에 함께 포함.
- **First Batch 제외**: 정밀한 hit-test 검증이 수반되지 않는 오버레이 레이아웃 대규모 재조정 제외.

defer:
- `TrackpadSpecialTouchAreaView` 내의 `DragGesture(minimumDistance: 0)` 제스처 가로채기 방식 리팩토링
- portrait 및 phone fallback 레이아웃의 프레임 시스템 통합
- 대규모 `ContentViewModel` 및 global playback controller의 재설계

덱스 확인 포인트:
1. `VideoPlayerPanelView`의 중복 핸들 제거 시 `activeEditorLayoutPreference` 대신 `activeLandscapeEditingVideoStartX`로 싱글 소스 상태 정합성이 통일되는가.
2. hardware keyboard 도킹 시(`keyboardHeight <= 80` 이하)의 fallback 상황에서 keyboard dismiss heuristic이 layout 붕괴를 예방할 수 있도록 `EditorCanvasView+Mode`에서 분기 처리를 제대로 포획하는가.
3. special 버튼 터치 시 focus 및 text-selection이 유지되면서도 타임라인 드래그 터치가 간섭받지 않는지, 실기기(iPad) 터치 반경(Touch Radius) 관점의 스모크 테스트 통과 여부 확인.
