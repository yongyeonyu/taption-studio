DEX_REVIEW_READY
역할: 서린 (QA Specialist - Performance & Benchmark Audit)
범위: iPad XCUITest Touch Benchmark Performance-Only Review

## 1. 개요
본 문서는 `c137` 종합 XCUITest 검증 데이터 및 현재 워크트리의 성능 개선 관련 변경 사항(performance dirty files)을 분석하여, **기능 변경 없이(UI/UX 파괴적 변경 제외)** 반응성, 터치감, 속도 및 시스템 자원(Disk I/O, GPU 부하) 최적화가 가능한 파일 및 라인 단위 후보군을 식별하고 기술합니다.

- **코드 수정 여부**: 코드 수정 없음 (No code edits).

---

## 2. 파일/라인 단위 성능 및 반응성 개선 후보군

### 2.1 AVPlayer Time Observer 튐(Jitter) 억제 필터
- **파일/라인**: `ios/Taption/UI/Release/ContentViewModel+Playback.swift` (L438-L442, L679-L716, L1228)
- **개선 내용**: 
  - 일시정지 상태에서 사용자가 명시적 Seek을 수행한 직후 350ms 동안(`pausedSeekStaleObserverSuppressionWindow = 0.35`) AVPlayer가 비동기적으로 전달하는 낡은(Stale) 시간 관찰자 콜백 데이터를 무시(suppress) 처리.
- **최적화 이유**: 
  - 사용자가 재생 일시정지 상태에서 플레이헤드를 스크러브하거나 특정 프레임으로 seek 시, AVPlayer가 비동기 큐에 남아 있던 예전 타임스탬프를 던져 플레이헤드와 위젯이 순간적으로 이전 위치로 점프(snapped back)하는 시각적 튐과 그에 따른 중복 레이아웃 리빌드 패스가 방지됩니다.
- **UX 영향도**: 기능 변경이나 오동작 없음 (화면 튐이 제거되어 반응 감각이 극대화됨).

### 2.2 트랙패드 드래그 감도 튜닝 및 스케일 댐핑 고정
- **파일/라인**: `ios/Taption/UI/Release/TimelineTrackpadView.swift` (L7, L401-L403)
- **개선 내용**:
  - `globalCanvasPanSensitivity` 감도 계수를 `0.32`로 고정하고, 줌 스케일에 따른 댐핑 연산(`pow(zoomState.scale, 0.75)`)을 동반하여 직접 프레임 위치 전이를 보간.
- **최적화 이유**:
  - 트랙패드 드래그가 기기 화면 상에서 너무 미끄러지듯 날아가(flying playhead) 프레임 유실을 유발하거나, 너무 더디게 반응(sluggish feel)하는 갭 사이의 최적 균형을 유지합니다. 01.00.15 규격을 충족하여 프레임 드랍을 사전에 방지합니다.
- **UX 영향도**: 스크롤 가속도가 최적 범위 내로 고정되어 터치감이 안정화됨.

### 2.3 텍스트 포커스 로그 디스크 플러시(Flush) 스로틀링
- **파일/라인**: `ios/Taption/UI/Release/SubtitleMultilineTextInputView.swift` (L402-L405)
- **개선 내용**:
  - 사용자가 자막 에디터 인라인 편집창에서 타이핑을 진행할 때 발생하는 `input_text_focus` 이벤트를 매 키 입력 단위로 디스크에 강제 쓰기(`flush: true`)하는 대신, UI 테스트 모드(`TAPTION_XCUI_TOUCH_KEYBOARD_PROOF == 1`)가 활성화된 경우에만 동기 플러시를 수행하고 일반 런타임에는 지연 쓰기를 유도.
- **최적화 이유**:
  - 매 키 입력마다 동기적으로 파일 I/O를 유발하는 행위는 물리 iPad의 CPU 쓰레드 점유율을 급상승시키고 타이핑 반응성을 크게 저해합니다. 버퍼링 쓰기를 통해 반응 속도가 극대화됩니다.
- **UX 영향도**: 타이핑 래그가 제거됨.

### 2.4 플레이헤드 시간 표시 위젯 최소 너비 계산 캐싱
- **파일/라인**: `ios/Taption/UI/Release/TimelinePlayheadView.swift` (L165, L362)
- **개선 내용**:
  - 플레이헤드 오버레이 뷰인 `PlayheadUnifiedOverlayView` 배치 시, 시간 위젯의 측정 너비에 디폴트로 최소 너비 규격인 `minimumTimeWidgetWidth` (108pt)를 `fallbackTimeWidgetMeasuredWidth`로 선할당하여 불필요한 dynamic layout measurement 패스를 제거.
- **최적화 이유**:
  - 플레이헤드 재생 시간 텍스트가 바뀔 때마다 SwiftUI가 너비 값을 매번 다시 측정하면서 뷰 계층 전체의 invalidation을 유도하는 리소스를 세이브합니다.
- **UX 영향도**: CPU 오버헤드 감소로 미세 렌더링 지연 제거.

### 2.5 뷰포트 서브픽셀 렌더링 방지 및 픽셀 정렬 고정
- **파일/라인**: `ios/Taption/UX/Release/TimelineViewportState.swift` (L321-L329)
- **개선 내용**:
  - 뷰포트 물리 스케일(Retina 2x 또는 3x)에 기반한 물리 픽셀 그리드 정렬을 보장하는 `pixelAlignedContentOffset(_:displayScale:)` 메서드 연산을 스크러브 도중 항상 거치도록 강제.
- **최적화 이유**:
  - 소수점 단위의 오프셋(`contentOffsetX`)이 렌더링 루프에 넘어가면, Core Animation이 하드웨어 단위로 서브픽셀 보간(interpolation)을 수행하게 되어 GPU 리소스 부하가 늘어나고 텍스트가 미세하게 흐려집니다. 픽셀 정렬을 통해 렌더링 성능과 가독성이 향상됩니다.
- **UX 영향도**: GPU 부하 감소 및 화면 가독성 향상.

### 2.6 트랙패드 드래그 요약 정보 단일 인코딩 로깅
- **파일/라인**: `ios/Taption/UI/Release/TimelineTrackpadTouchSurface.swift` (L142, L176-L179, L218-L235)
- **개선 내용**:
  - 드래그 제스처 시 매 무브 동작마다 로깅을 남기는 대신 터치 시작 시점(`beganUptime`)과 첫 렌더 완료 시점(`firstPreviewMilliseconds`)을 측정해 드래그 제스처가 종료되는 순간 단 하나의 `input_touch_trackpad_drag_summary` 이벤트만 디스크에 기록.
- **최적화 이유**:
  - 무브당 로그 스팸을 차단하여 터치 이벤트 처리 성능을 극대화합니다.
- **UX 영향도**: 로그 기록 부하 차단으로 터치 지연 방지.

---

## 3. 위험한 UI/UX 변경 후보 배제 기준
- **트랙패드 버튼 탭 영역 크기 변경 및 레이아웃 수정**: 터치 오조작율을 줄이기 위해 버튼 크기를 맹목적으로 늘릴 경우 타임라인 오버레이 경계를 넘어서거나 frame containment 어설션을 위반하므로 배제.
- **동적 제스처 우선순위 임의 조정**: 싱글핑거 홀드 딜레이(`singleFingerPlayheadHoldDelay`) 임계치를 100ms 미만으로 지나치게 줄이면, 미세한 터치 조작 시 팬(Pan) 제스처 오진입 빈도가 올라가므로 200ms 기준을 준수.
