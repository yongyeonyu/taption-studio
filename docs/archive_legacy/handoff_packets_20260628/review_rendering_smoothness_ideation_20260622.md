DEX_REVIEW_READY
역할: 한결
범위: rendering speed and interaction smoothness ideation
읽은 파일:
- ios/Taption/UI/Release/VideoTimelinePanels.swift
- ios/Taption/UI/Release/TimelineViewportCanvas.swift
- ios/Taption/UI/Release/TimelinePlayheadView.swift
- ios/Taption/UI/Release/SegmentTimelineBlockView.swift
- ios/Taption/UI/Release/EditorCanvasView.swift
결론: UI/UX 변경 없이 순수하게 SwiftUI 렌더링 파이프라인과 뷰 업데이트 메커니즘을 수정하여, 화면 전환(Normal/Edit), 재생(Playhead), 드래그 편집 시 120Hz ProMotion 주사율을 안정적으로 확보하고 렌더링 부하를 줄일 수 있는 세 가지 구조적 최적화 방안을 제안함.
findings:
- **1. 재생 시 플레이헤드 및 타임라인 렌더링 부하 (Playback Playhead Redraws)**
  - *현상*: 재생 중 `currentTime` 갱신이 상위 뷰로 전파되면서 타임라인의 자막 블록(`SegmentTimelineBlockView`) 및 파형 뷰가 매 프레임 재평가(Re-evaluation)되어 연산 낭비 초래.
  - *대안*: 플레이헤드(`TimelinePlayheadView`) 렌더링 계층을 로컬 컴포넌트로 완전히 떼어내고, `.offset(x:)` 대신 SwiftUI의 `.transformEffect`나 `.projectionEffect`를 적용하여 Core Animation 단에서 GPU가 레이어 좌표만 이동시키도록 구현. 또한 뷰모델의 잦은 갱신 대신 `TimelineView`를 이용해 화면 주사율에 맞춰 자체 렌더링 스크롤을 보간하는 local binding 구조 도입.
  - *expected gain*: 재생 중 CPU 점유율 약 20~30% 감소 및 ProMotion 120Hz 고정 프레임 확보.
  - *risk*: 스크럽(Scrubbing) 제스처 시점의 프레임 좌표와 실제 데이터 값 간의 미세한 지연(Sync lag)이 발생할 가능성.
  - *validation plan*: 재생 모드에서 `Instruments (SwiftUI View Updates / Animation Hitch)` 툴을 켜고 프레임 드롭(Hitch Time) 및 CPU 사용량 측정.
- **2. 화면 모드 전환 및 레이아웃 재계산 지연 (Mode Transition & Relayout)**
  - *현상*: 일반 모드 <-> 편집 모드 전환이나 가로/세로 회전 시, 뷰 계층 구조가 통째로 갱신되며 리프레시 랙 발생.
  - *대안*: `EditorCanvasView.swift`에서 뷰의 Structural Identity를 유지하도록 SwiftUI `id()` 수식어를 명시적으로 바인딩하고, 화면 전환 애니메이션 진행 중에는 무거운 뷰(파형 패널 `WaveformPanelView` 등)의 렌더링을 가벼운 껍데기(Placeholder) 뷰로 대체했다가 애니메이션 완료 후 비동기로 실제 뷰 마운트 (`Task { @MainActor in }` 또는 `withAnimation` 완료 콜백 활용).
  - *expected gain*: 모드 전환 애니메이션 시의 프레임 레이트 드롭 방지 (Hitch rate 50% 이상 개선).
  - *risk*: 비동기 마운팅 시 애니메이션 종료 직후 미세하게 파형이 팝업되는 시각적 딜레이가 인지될 수 있음.
  - *validation plan*: Xcode Instruments의 `Animation Hitch` 분석을 통해 가로세로 회전 및 모드 전환 시 100ms를 초과하는 메인 스레드 락업 현상 감사.
- **3. 자막 세그먼트 드래그 편집 시 레이아웃 오버헤드 (Subtitle Segment Drag Performance)**
  - *현상*: 트랙패드나 제스처 드래그로 자막 경계를 조정할 때, 세그먼트 뷰(`SegmentTimelineBlockView`)의 크기가 연속적으로 변하여 내부 텍스트 래핑/레이아웃 및 하이라이트 연산이 매 프레임 유발되어 드래그 응답성 저하.
  - *대안*: 드래그가 수행 중인 동안(In-flight Gesture)에는 세그먼트 뷰를 `drawingGroup()`을 통한 rasterized layer로 렌더링하거나, 텍스트 레이아웃 재계산을 유예하고 static placeholder 텍스트만 렌더링. 드래그가 완료(Gesture Settle)되어 최종 범위가 확정되었을 때만 실제 텍스트 래핑을 다시 계산하도록 지연 적용. 또한 화면 밖에 위치한 자막 세그먼트를 렌더링 트리에서 완전히 차단하는 Viewport Culling 로직 강화.
  - *expected gain*: 자막 경계 드래그 및 병합/분할 연산 시 핑거 트래킹 딜레이 현상 해소.
  - *risk*: 드래그 중 자막 크기가 변경될 때 텍스트의 정밀한 정렬이 일시적으로 blur 처리되거나 간소화되어 보일 수 있음.
  - *validation plan*: `TimelineTrackpadView` 제스처 도중 UI 트래킹 FPS가 60/120fps를 유지하는지 simulator/real device의 Core Animation FPS overlay를 통해 눈으로 측정.
defer:
- Metal 커스텀 파형 렌더러 전환 등의 완전한 렌더 파이프라인 개편은 첫 출시 이후로 연기.
덱스 확인 포인트:
- SwiftUI의 `drawingGroup()`을 사용할 때, 텍스트가 담긴 SwiftUI 뷰 계층이 픽셀화되어 뿌옇게 보이는 폰트 렌더링 앨리어싱(Anti-aliasing) 문제가 발생하는지 점검 필요.
- 비동기 마운팅 시 애니메이션 스무스함과 뷰 레이아웃 reflow가 충돌하지 않는지 확인.
