DEX_REVIEW_READY
역할: 유진
범위: interaction immediacy audit only; no code edits
읽은 파일:
- ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift
- ios/Taption/UI/Release/TimelineDiamondHandleView.swift
- ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift
- ios/Taption/UI/Release/TimelinePlayheadView.swift
- ios/Taption/UI/Release/TimelineTrackpadView.swift
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
결론: UI/UX 변경을 완벽히 배제하고 Taption 코드 내 제스처 및 렌더링 응답 흐름을 진단하여, 자막 드래그, 스냅, 스크럽, 터치패드 영역에서 사용자가 인지하는 체감 반응 지연(Latency)을 최소화할 수 있는 5가지 성능 최적화 대상을 매핑함.
findings:
- **1) 자막 세그먼트 드래그 및 다이아몬드 위치 트래킹**
  - *Owner File*: `ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift`, `ios/Taption/UI/Release/TimelineDiamondHandleView.swift`
  - *Perceived Effect*: 자막 테두리 드래그 시 핑거 움직임 대비 경계 프레임과 핸들이 지연 없이 실시간으로 손끝에 달라붙어 움직임.
  - *Risk*: 드래그 진행(In-flight Gesture) 동안 세그먼트의 텍스트 레이아웃 연산 및 리드로잉을 억제하므로, 드래그 종료 정착(Settle) 시점에 자막 글자 래핑이 한꺼번에 갱신되어 튕겨 보일 위험이 있음.
  - *Priority*: HIGH

- **2) 자석 스냅 감지 및 햅틱 피드백 반응 시간**
  - *Owner File*: `ios/Taption/UI/Release/SubtitleBoundarySnapFeedback.swift`
  - *Perceived Effect*: 드래그 경계가 다른 자막 경계나 VAD 음성 경계에 자석처럼 스냅(Snap)되어 붙는 순간 손끝 햅틱 진동이 0ms 오차로 정확히 동기화되어 전달됨.
  - *Risk*: 햅틱 생성기(`UINotificationFeedbackGenerator`)의 기상 딜레이를 방지하기 위해 제스처 시작 시점에 미리 `prepare()`를 날려두어야 하며, 과도한 연속 햅틱 발사 시 메인 스레드 랙을 방지하기 위한 Throttling 가드가 필요함.
  - *Priority*: HIGH

- **3) 플레이헤드 핸들 Drag 및 seek 렌더러 응답**
  - *Owner File*: `ios/Taption/UI/Release/TimelinePlayheadView.swift`, `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - *Perceived Effect*: 타임라인 플레이헤드 마커를 직접 문지를 때(Scrubbing), 비디오 화면 텍스처 업데이트 및 시간/프레임 위젯 숫자가 지연 없이 미러링됨.
  - *Risk*: 드래그 진행 중에는 AVPlayer seek의 `tolerance`를 느슨하게 설정(Keyframe Seek)하여 디코드 연산을 생략하고 드래그 정지 종료 시점에만 exact seek를 가하는 비동기 이중 Seek 기법을 활용하므로, 드래그 중간에는 비디오 화면이 미세하게 프레임 단위로 어긋나 보일 위험이 있음.
  - *Priority*: MEDIUM

- **4) 트랙패드 터치 감도 및 제스처 Dead Zone 제거**
  - *Owner File*: `ios/Taption/UI/Release/TimelineTrackpadView.swift`, `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift`
  - *Perceived Effect*: 핑거 터치가 트랙패드 영역에 닿자마자 손끝의 미세 이동 감지 랙(Dead Zone 대기 딜레이) 없이 타임라인이 스크롤되기 시작함.
  - *Risk*: 드래그 인식 트리거 임계값인 `minimumDistance`를 너무 0px 가깝게 줄이면, 제스처 오판정으로 인한 타임라인 미세 떨림 현상이 유발되어 화면 떨림(Jittering)이 보일 위험이 있음.
  - *Priority*: MEDIUM

- **5) 재생 제어(Start/Stop) 입력 전달성**
  - *Owner File*: `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - *Perceived Effect*: 스페이스바 탭이나 캔버스 재생/정지 탭 키 입력 시, 지연(Hitch) 없이 사운드와 화면이 즉각적으로 멈추고 재생됨.
  - *Risk*: AVPlayer 제어 상태 전파 시 과도한 Publisher 발행이나 KVO 오버헤드를 걷어내는 가벼운 바인딩 구조가 요구되며, 오디오 세션 믹싱 옵션 오인 시 타 앱 백그라운드 오디오 차단 발생 가능.
  - *Priority*: LOW
defer:
- 햅틱 및 제스처 트리거용 전용 비동기 스레드 스케줄러 분리 작업은 1차 제스처 성능 튜닝 이후 안정성에 따라 지연 적용.
덱스 확인 포인트:
- **1순위(자막 드래그/다이아몬드 트래킹)** 및 **2순위(햅틱 피드백 즉시화)**는 사용자의 interaction 즉각성에 결정적 요인이므로 최우선 수용할 것을 권장.
- 스냅 햅틱 딜레이 해결을 위해 `GestureRecognizerState.began` 시점에 햅틱 피드백을 사전 활성화(`prepare()`) 처리해두는지 확인.
