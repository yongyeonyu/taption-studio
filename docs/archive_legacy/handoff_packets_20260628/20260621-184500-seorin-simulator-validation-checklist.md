DEX_REVIEW_READY
역할: 서린
범위: simulator validation checklist for current edit-mode patch
읽은 파일:
- ios/TaptionTests/UX/EditorTextInputNavigationControllerTests.swift
결론:
- 사용자의 최상위 요구 동작 5가지(플레이헤드 고정, 키보드 닫기 UI 무결성, 재생 싱크 추적, 정지 프레임 잠금, 모드 격리)를 검증하기 위한 **최소 시뮬레이터 유닛 테스트 매핑**을 도출하고, 단위 테스트의 통과 결과와 실제 환경 간의 괴리로 인해 발생할 수 있는 **거짓 신뢰(False-Confidence) 위험 요소**를 식별함.
findings:
1. **최소 유닛 테스트 매핑 & 검증 방안**:
   - **Boundary Resize vs Playhead**:
     - *Focused Test*: `SubtitleTimelineRowsTests` 내 boundary drag 테스트.
     - *Check*: 드래그 제스처 전후 `videoState.currentFrame`이 동결 상태로 일치하는지 단정 검사.
   - **Keyboard Hide UI Integrity**:
     - *Focused Test*: `EditorTextInputNavigationControllerTests` 의 explicit keyboard hide 및 focus acquisition.
     - *Check*: explicit hide intent 상태에서 focus acquisition shield가 dismiss 동작을 간섭하지 않고 `.normal` 전이를 완료하는지 단정 검사.
   - **Edit-Mode Playback Focus Sync**:
     - *Focused Test*: `ContentViewModelTests` 의 재생 중 자막 selection 갱신 로직.
     - *Check*: currentFrame이 임의의 자막 구간에 도달할 때 `selectedSubtitleID`가 일치하는지 검사.
   - **Playback Pause Current Frame Lock**:
     - *Focused Test*: `PlaybackSeekPolicyTests` 의 togglePlayback.
     - *Check*: 비디오 정지(Pause) 이벤트 수신 시점의 프레임과 최종 currentFrame 오차 범위가 0프레임인지 검증.
   - **Normal/Edit Mode Separation**:
     - *Focused Test*: `TimelineTrackpadGesturePolicyTests` 및 `TimelineViewportStateTests`.
     - *Check*: 동일한 제스처 진입 Seam(`TimelineTrackpadGesturePolicy`)을 거치되, 현재 EditorUIMode에 따른 핀치 줌 스케일 제한 및 제스처 간섭 규칙이 독립적으로 동작하는지 검증.
2. **거짓 신뢰 (False-Confidence) 위험 요소**:
   - *VAD Speech Popups Side-Effect*: 자막 엣지를 drag하여 VAD Speech Region 근처에 도달할 때 트리거되는 auto-magnet snap 및 merge proposal UI로 인해 내부 frame aligner가 플레이헤드를 강제 이동시키는 숨겨진 side effect가 존재할 수 있으며, 단순 drag test만으로는 감지하기 어려움.
   - *iPad Hardware Keyboard / iOS layout Reflow Latency*: 시뮬레이터에서는 키보드가 즉각적으로 숨겨져 reflow가 동기적으로 끝나지만, 실기기(iPad)에서는 하드웨어 키보드가 부착되어 있거나 multi-window split-view 상태일 때 키보드 사라짐 notification 도달 타이밍이 비동기적으로 지연되어 reflow loop가 재발할 리스크가 존재함.
   - *AV1 Software Rendering Queue Latency*: AVPlayer mock을 사용하는 유닛 테스트와 달리, 실제 AV1 비디오는 SwiftVLC 소프트웨어 디코더의 내부 frame buffer latency로 인해 pause 시점에 2~3프레임 더 렌더링되어 플레이헤드가 오른쪽으로 튀는 현상이 실기기에서만 나타날 위험이 큼.
   - *Gap Segment Focus Loops*: 무음 구간(Gap) 선택 시 fake text editor field가 focus를 잡고 release하는 타이밍 레이스는 일반 자막만으로 작성된 fixture 기반 테스트 세트에서 완벽히 커버되지 못할 수 있음.
defer:
- review-only QA 규칙에 따라 테스트 코드 추가 및 실구현 변경은 수행하지 않고 검증 체크리스트 설계 사양만 handoff함.
덱스 확인 포인트:
- gap segment fixture 및 AV1 software 디코딩 딜레이 상황을 mock으로 가상화하여 재현 테스트할 수 있도록 `TaptionTests`에 디코더 레이턴시 시뮬레이션 seam을 확장 가능한지 검토 필요.
