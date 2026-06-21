DEX_REVIEW_READY
역할: 한결
범위: playhead center-lock restoration + VAD visible progress plan
읽은 파일:
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [EditorCanvasView+Widgets.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+Widgets.swift)
- [EditorCanvasView+LandscapeEditingFrames.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView+LandscapeEditingFrames.swift)
- [AudioSpeechRegionExtractor.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AudioSpeechRegionExtractor.swift)
- [ContentViewModel+Waveform.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Waveform.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
결론: 일반 재생 플레이헤드 center-lock 이 해제된 문제는 뷰포트 레이아웃 파라미터 `followsPlaybackCentered` 계산식이 잘못 제한되었기 때문입니다. VAD progress가 매끄럽게 표시되지 않는 원인은 동기식 VAD 디코딩이 메인 스레드를 블로킹하여 UI 런루프 갱신이 누락되었기 때문이며, 백그라운드 스레드 오프로드 및 합성 보간 필터링(Synthetic Interpolation) 설계를 제안합니다.

findings:
### 1) Center-Lock 원칙 복구 변경 설계
- **원인 분석**:
  - `EditorCanvasView+Widgets.swift` (lines 248, 476) 및 `EditorCanvasView+LandscapeEditingFrames.swift` (line 179) 에서 `followsPlaybackCentered` 계산식을 아래와 같이 설정하고 있습니다.
    ```swift
    followsPlaybackCentered: isPlaying && (
        editingTimelineSubtitleID != nil
        || textInputNavigationController.shouldRouteSpecialNavigationToTextEditing
    )
    ```
  - 이로 인해 일반 모드(`!isEditing`) 재생 시에는 center-lock 이 강제로 `false`가 되어 플레이헤드가 화면 중심에 고정되지 않는 현상이 발생합니다.
- **수정 계획**:
  - 모드에 관계없이 재생 중(`isPlaying`)일 때는 항상 플레이헤드가 가운데 고정되는 것이 제품 표준 원칙이므로, 위 계산식을 모두 단순하게 `followsPlaybackCentered: isPlaying` 으로 복원 및 원복합니다.

### 2) VAD Progress가 0에서 100까지 안 보이는 원인 후보
- **메인 스레드 독점 (Main Thread Starvation)**:
  - `AudioSpeechRegionExtractor.readSpeechRanges`의 CPU 디코딩 루프가 메인 스레드에서 직접 동기적으로 수행되면, 백그라운드 Task나 NotificationCenter를 통해 progress 알림을 쏘아도 메인 스레드가 UI 드로잉 런루프를 실행할 기회를 얻지 못합니다. 이 때문에 화면이 프리징되어 있다가 완료 시점에 한꺼번에 0에서 100으로 튀게 됩니다.

### 3) 실제 및 Synthetic Progress 조합으로 점진적 상승을 만드는 계획
- **백그라운드 디코딩 스레드 오프로드**:
  - `AudioSpeechRegionExtractor.load` 내의 무거운 `readSpeechRanges` 연산을 `DispatchQueue.global(qos: .userInitiated)` 백그라운드 스레드로 확실하게 이전하여 메인 스레드의 UI 드로잉 반응성을 보장합니다.
- **합성 보간 필터 (Synthetic Progress Interpolation)**:
  - 디코딩 속도가 빠르거나 불규칙할 때 프로그레스 바가 끊기며 튀는 것을 방지하기 위해, 실제 progress 정보와 일정한 프레임 레이트(예: 0.1초당 1~2% 상승)로 천천히 증가하는 synthetic progress를 보간 필터(`displayProgress += (targetProgress - displayProgress) * 0.15`)로 결합합니다.
  - 실제 디코딩이 끝나기 전까지는 프로그레스 노출 한계값을 최대 95% 또는 99%로 제한(clamping)해 두고, 비동기 연산 완료 시점에만 100%로 채워 최종적으로 로딩을 완수하는 형태의 UI 트랜지션을 구현합니다.

### 4) Focused Tests 목록
- `TimelineViewportLayoutTests` (followsPlaybackCentered 에 따른 뷰포트 오프셋 계산 테스트)
- `WaveformSpeechRegionAsyncLoaderTests` (로더 라이프사이클 및 progress 알림 수신 상태 검증)

defer: (none)
덱스 확인 포인트:
- `EditorCanvasView+Widgets.swift` 에 흩어져 있는 `followsPlaybackCentered` 계산식을 `isPlaying` 하나로만 묶어도 다른 타임라인 및 에디터 캔버스 뷰들과의 정렬에 사이드 이펙트가 없는지 덱스 렌더링 계층에서 체크해야 합니다.
