DEX_REVIEW_READY
역할: 한결 (Architecture / rollback / state ownership)
범위: top live queue item (`app-wide NLE architecture migration`)
읽은 파일:
- [docs/nle_engine/NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md)
- [docs/planning_queue/ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/docs/planning_queue/ACTION_ITEMS.md)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [PlaybackRefreshClock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackRefreshClock.swift)

결론:
`v01.00.15` UI/UX 사양을 골든 계약(baseline)으로 유지하면서, 고빈도 시간 갱신 루프를 단일 스트림으로 격리하고 상태 소유권 충돌(State Ownership Contention)을 방지하기 위한 NLE 아키텍처 아웃라인 분석을 완료했습니다.

findings:
1. **핵심 소유권 파일 (Owner Files)**:
   - **재생 및 클록**: `ContentViewModel+Playback.swift`, `PlaybackRefreshClock.swift` (AVPlayer periodic observer를 소스 영상 FPS로 되돌리고 120Hz 체감 속도는 CADisplayLink로 보완)
   - **좌표 매핑 및 렌더링**: `TimelineViewportState.swift`, `TimelineViewportCanvas.swift`, `SegmentTimelineBlockView.swift` (정적 세그먼트 드로잉 영역과 동적 가이드/플레이헤드 오버레이 레이어 분리)
   - **인터랙션 및 포커스**: `EditorCanvasView+Keyboard.swift`, `SubtitleBoundaryDragging.swift` (드래그 중인 미확정 변위는 프리뷰 트랜잭션으로 처리하고 포커스/키보드는 경계 교차 시 유지)

2. **역행 위험성 (Regression Risks - 아키텍처 및 소유권 관점)**:
   - **재생 시간 갱신과 터치 조작의 소유권 충돌**: 재생 중 사용자가 드래그(Scrubbing)나 자막 경계 조정(Boundary Drag)을 시도할 때, 실시간 재생 시간 업데이트(`playTimePublisher`)와 제스처 입력값 간의 소유권 경계가 모호하면 뷰포트 좌표가 튀거나 꼬리 흔들림(jitter)이 발생합니다. (터치 조작 즉시 재생 갱신을 뮤트하고 터치 소유권을 강제 획득하도록 중재 필요)
   - **인터랙션 프리뷰와 도문(Document) 커밋의 분리 실패**: 자막 경계 조정 중 실시간으로 디스크 저장, Undo 기록, autosave가 발생하면 대기 시간(latency)이 늘어나 프레임 드랍이 발생합니다. (터치 진행 중에는 Preview Transaction만 갱신하고, 터치 릴리즈 시점에만 semantic commit을 하도록 격리해야 함)
   - **롤백 지점 오염**: 여러 컴포넌트의 상태 전파 방식을 한 번에 수정하다가 컴파일 실패나 뷰포트 드라이브 실패 발생 시, 이전 정상 상태(`v01.00.15`)로의 부분 롤백이 어려워집니다. (각 owner seam 단위로 체크포인트 커밋을 엄격하게 분리해야 함)

3. **검증 계획 (Proof Plan - Non-device & Device)**:
   - **상태 전파 격리 검증 (Non-device)**: steady-state 재생 중 `ContentViewModel.videoState` 퍼블리시 횟수가 0으로 차단되고 `playTimePublisher`를 통한 local 렌더링만 도달하는지 단언(assert)하는 테스트 코드 작성.
   - **트랜잭션 커밋 무결성 검증 (Non-device)**: 드래그 중인 상태와 릴리즈되어 최종 확정(commit)된 상태의 변경 이력(undo/redo stack) 분리 여부 검증 테스트.
   - **실기기 성능 및 Cadence 확인 (Device)**: 실제 iPadOS에서 30fps/60fps 비디오 재생 중 AVPlayer observer의 실제 주기(소스 FPS)와 화면 주사율(120Hz CADisplayLink) 간의 분리 및 p95 CPU 사용율을 추적하는 기기 로그 분석.

defer:
- 실기기 기반 120Hz ProMotion 부드러움 직접 눈으로 관찰 및 GPU 프레임 드랍(Metal 렌더 패킷 시간) 측정은 실기기(iPad) 연결 준비 완료 후 덱스 통합 검증으로 이관합니다.

덱스 확인 포인트:
1. `ContentViewModel.swift` 내부에서 `videoState` 퍼블리시 차단 가드가 켜져 있는 동안, 다른 UI 컴포넌트가 최신 상태 정보에 접근하지 못해 발생할 수 있는 동기화 누락 문제.
2. 터치 제스처 종료 시 도문(Document)을 커밋하는 동작이 메인 스레드 블로킹 없이 백그라운드로 안전하게 스케줄링되는지 여부.
