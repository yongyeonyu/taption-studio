DEX_READY
DEX_REVIEW_READY
역할: 잼민이
범위: playback stutter lightweight patch review
읽은 파일:
- ios/Taption/UI/Release/TimelineViewportCanvas.swift
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
결론: AVPlayer observer 주기(cadence)를 낮추고 centered playback 중 `viewportState` 매 프레임 쓰기를 끊는 패치의 UI/UX 안전성을 입증하고, 재생 정지/제스처 전환 시의 최종 오프셋 커밋 누락에 따른 화면 튕김(Snap-back) 위험 및 대응 owner/tests 목록을 정리함.
findings:
- **1) AVPlayer Observer Cadence 감축의 안전성 및 위험 요소**
  - *안전성*: ProMotion 120Hz 재생 및 스크롤의 부드러움은 `playbackRenderClock` (CADisplayLink 기반 보간 시계)이 독자적으로 선행 예측하여 처리하므로, AVPlayer 관찰 주기를 낮추는 것(예: 1/60s -> 1/10s)은 시각적 부드러움에 해를 끼치지 않고 뷰모델 갱신 과부하를 획기적으로 낮춤.
  - *위험 요소*: 주기가 너무 길어지면 비디오 로딩 버퍼링이나 네트워크 지연으로 AVPlayer가 멈췄을 때 보간 시계를 중단시키는 반응성(Pause detection)이 지연됨. 이로 인해 플레이헤드 혼자 앞으로 수십 프레임 전진했다가 싱크가 튀며 뒤로 텔레포트하는 고무줄 현상(Rubber-banding) 발생 가능.
  - *권장 수치*: observer 주기는 최소 `1/10초`에서 `1/30초` 사이로 설정하여 플레이어 일시중지 감지 마진 확보를 권장.
- **2) ViewportState Per-frame Write 차단의 안전성 및 위험 요소**
  - *안전성*: 재생 중 매 displayLink tick 마다 SwiftUI `@State` 변수를 변경하던 바인딩 쓰기 루프를 완전히 끊고 렌더링 계층의 오프셋(`.transformEffect`)만 갱신하므로, SwiftUI 렌더 무효화 오버헤드를 줄이는 대단히 안전하고 이상적인 최적화임.
  - *위험 요소*: 재생이 중지되거나(`setPlaybackActive(false)`), 사용자가 타임라인을 붙잡아 드래그 스크럽으로 전환할 때, 최종 보간 오프셋이 모델 데이터인 `viewportState.contentOffsetX`에 최종 커밋(Settle)되지 않으면, 손가락을 떼는 순간 타임라인이 재생 시작 전의 옛 오프셋 좌표로 튕겨서 되돌아가는 스냅백(Snap-back) 오류 유발.
  - *해결책*: 재생 정지 트리거 시점 및 제스처 인터럽트 개입 시점에 마지막 보간 오프셋을 모델에 단 1회 동기적으로 저장(Final Commit)하는 가드 필요.
defer:
- CADisplayLink 주사율 자체를 60Hz로 제한하는 강제 프레임 드롭 기법은 이 경량 패치 적용 후의 CPU 분석에 따라 도입 여부 결정.
덱스 확인 포인트:
- **추가 검토 필요 파일 (Owner Files)**:
  - `ios/Taption/UI/Release/TimelineViewportCanvas.swift` (재생 멈춤 시점의 contentOffsetX 커밋 시점 확보)
  - `ios/Taption/Core/Release/Media/TimelinePlaybackController.swift` (AVPlayer observer 생성 주기)
- **테스트 포인트 (Focused Tests)**:
  - `TaptionTests/UX/TimelineViewportStateTests.swift` (재생 정지 후의 최종 오프셋 고정 여부 검증)
  - `TaptionTests/UI/ContentViewModelTests.swift` (재생 상태 토글 시 뷰포트 위상 고정 검증)
