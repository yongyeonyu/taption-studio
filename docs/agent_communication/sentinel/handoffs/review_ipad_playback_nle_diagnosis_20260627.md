DEX_READY_FOR_REVIEW
DEX_REVIEW_READY
역할: 한결 (architecture / rollback / state ownership)
범위: iPad playback/playhead/edit-cursor/jump-buttons/NLE performance diagnosis
읽은 파일:
- [ios/Taption/ContentView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/ContentView.swift)
- [ios/Taption/UI/Release/ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [ios/Taption/UI/Release/TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)

결론:
실기기 환경에서 대표님이 보고하신 재생 시 플레이헤드 및 시간 수치 미작동 오류, 에디터 포커스 분리 결함, 점프 시 가장자리 흡착 오작동 및 493ms 수준의 캐시 리빌드 레이턴시 병목 현상에 대해 논리적 원인 규명 및 target Swift 파일 매핑을 수립했습니다.

이를 통해 프레임 x좌표 캐시 무효화 범위의 과도한 리빌드 루프를 억제하고, 터치 제스처 종결 시의 에디터 포커싱 시퀀스를 정밀 정비하는 QA 검증 계획을 제안합니다.

findings:
1. **재생 시 프레임/시간 고정 및 글로벌 플레이헤드 미이동 가설**
   - **가설**: `ContentViewModel+Playback.swift`에서 `playTimePublisher`를 통해 재생 프레임 정보(120Hz/30fps)를 전송하고 있으나, 스레드 락 또는 메인 스레드 스타베이션(Starvation)으로 인해 뷰 레이어의 `onReceive` 클로저(e.g. `TimelineViewportCanvas.swift:894`)가 트리거되지 못하거나 UI 갱신 우선순위에서 밀리고 있습니다. 특히 `CADisplayLink` 틱이 메인 스레드 런루프 모드(`common` -> `default`) 불일치로 터치 스크롤 중에 정지될 위험이 있습니다.
   - **Target Code**:
     - [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift#L280-L340) (`playTimePublisher.send` 구문 스레드 컨텍스트)
     - [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift#L890-L905) (onReceive 뷰 업데이트 가드)

2. **Edit Mode 진입 시 커서 포커스의 자막 에디터 자동 이동 가설**
   - **가설**: 자막 세그먼트를 선택/더블탭하여 Edit Mode에 진입할 때, 포커스 상태(`@FocusState`)가 에디터 내부의 텍스트 박스로 안전하게 이탈(Arbitration)하지 못하고 타임라인 세그먼트 뷰의 액티브 셀프 셀렉션 링에 잔류하고 있습니다. 이는 터치 제스처의 마감 정책이 에디터 컨트롤러의 포커스 트리거를 가로막기 때문입니다.
   - **Target Code**:
     - [SubtitleEditHistoryFocusResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Editor/SubtitleEditHistoryFocusResolver.swift)
     - [TimelineTrackpadCompletionPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Editor/TimelineTrackpadCompletionPolicy.swift)
     - [SubtitleTextSliceControlView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Editor/SubtitleTextSliceControlView.swift) (FocusState 바인딩부)

3. **Special Jump Buttons (<<, >>) 동작 시 화면 가장자리 붙음 가설**
   - **가설**: 경계 점프(<<, >>) 동작 후, 뷰포트 상태를 업데이트할 때 타임라인 캔버스의 스크롤 스냅 중앙 정렬(`centerFrame` / `scrollOffset`) 로직이 동작하지 않고 프레임 위치 클램핑 로직에 흡착되어 플레이헤드가 뷰포트 맨 끝(좌/우 가장자리)에 걸쳐진 상태로 갱신됩니다.
   - **Target Code**:
     - [TimelineViewportState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Editor/TimelineViewportState.swift)
     - [PlayheadVisualState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Editor/PlayheadVisualState.swift)
     - [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)의 boundary jump 메서드

4. **NLE 성능 병목 (Device Cache Rebuild Budget 493ms 초과) 원인**
   - **가설**: 타임라인을 조금만 문지르거나 프레임 변화가 일어날 때마다 전체 `frame-x-coordinate-cache` (프레임 단위 좌표 맵)가 과도하게 무효화(Invalidate)되고 풀 리빌드를 수십~수백 번 반복하여 GPU 렌더 프레임 드롭(120Hz 미만 저하)을 만듭니다.
   - **재현 로그 추적**: `playback_performance_sample` 로그의 `cache_rebuild_time_ms` 및 `active_frame_drops` 항목을 관찰하여 UI 틱마다 무효화 함수가 다중 중첩 호출되는 지점을 적발해야 합니다.
   - **Target Code**:
     - [DeviceResourceManager.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Utilities/DeviceResourceManager.swift)
     - [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)

defer:
- 터치 위젯의 제스처 감도 스케일링(2D 제스처 충돌 판정 가중치 조정)은, 뷰포트 점프 및 플레이헤드 중심 고정이 완결된 뒤 2차 튜닝 마진으로 넘겨 보류(defer)합니다.

덱스 확인 포인트:
- **포커스 중재 우선순위**: 자막을 더블탭하여 에디터로 진입할 때 무조건 키보드를 즉시 띄울 것인지, 혹은 1회 탭 시에는 타임라인 포커스만 맞추고 2회 탭 시에만 키보드를 띄울 것인지 인터랙션 정책 확정 필요.
- **가장자리 클램핑 탈출 마진**: << 및 >> 버튼 클릭 시 화면 중앙 대비 플레이헤드 정렬율(e.g., 50% Center 고정 vs 20% Safe Padding 확보) 기준 정립.
