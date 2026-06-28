DEX_REVIEW_READY
역할: 유진 (Editor workflow / interaction clarity)
범위: top live queue item (`app-wide NLE architecture migration`)
읽은 파일:
- [docs/nle_engine/NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md)
- [docs/planning_queue/ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/docs/planning_queue/ACTION_ITEMS.md)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [PlaybackRefreshClock.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackRefreshClock.swift)

결론:
01.00.15 버블/에디터 UI/UX 사양(자막 드래그, 스냅선, 키보드 유지)을 100% 보존하면서, 120Hz 플레이헤드 재생 갱신이 전체 SwiftUI 뷰 계층을 무효화(invalidate)시키지 않도록 구조를 격리하는 NLE 아키텍처 전환 분석을 완료했습니다.

findings:
1. **핵심 소유권 파일 (Owner Files)**:
   - **재생 및 클록**: `ContentViewModel+Playback.swift`, `PlaybackRefreshClock.swift` (AVPlayer periodic observer를 소스 영상 FPS로 되돌리고 120Hz 체감 속도는 CADisplayLink로 보완)
   - **좌표 매핑 및 렌더링**: `TimelineViewportState.swift`, `TimelineViewportCanvas.swift`, `SegmentTimelineBlockView.swift` (정적 세그먼트 드로잉 영역과 동적 가이드/플레이헤드 오버레이 레이어 분리)
   - **인터랙션 및 포커스**: `EditorCanvasView+Keyboard.swift`, `SubtitleBoundaryDragging.swift` (드래그 중인 미확정 변위는 프리뷰 트랜잭션으로 처리하고 포커스/키보드는 경계 교차 시 유지)

2. **역행 위험성 (Regression Risks - 인터랙션 및 포커스 관점)**:
   - **키보드 및 포커스 유실 (Keyboard Churn)**: 자막 경계를 가로지르거나 재생 중 활성 자막이 바뀔 때, 기존 SwiftUI 뷰 무효화가 제거되면 포커스 트리거 체인이 끊어져 소프트 키보드가 갑자기 닫히는 현상이 발생할 수 있습니다.
   - **가이드 및 플레이헤드 어긋남 (Jitter/Tearing)**: 전체 뷰 무효화를 제한하게 되면, 정적 세그먼트 배경과 실시간 플레이헤드(및 드래그 중인 빨간 점선 가이드)의 프레임 정보 업데이트가 비동기화되어 화면이 찢어지거나 좌표가 미세하게 떨릴 위험이 있습니다.
   - **세그먼트 히트테스팅 충돌**: 정적/동적 레이어로 분리했을 때 타임라인 줌/aspect 변동 시 터치 좌표 변환 매핑이 불일치하여 자막 스냅이나 diamond handle 조작이 먹통이 될 우려가 있습니다.

3. **검증 계획 (Proof Plan - Non-device & Device)**:
   - **정적 매핑 검증 (Non-device)**: 줌 배율 및 뷰포트 시그니처별 `frame-to-X` 좌표 변환 알고리즘의 O(1) O(N) 비교 유닛 테스트 수행.
   - **키보드 유지 검증 (Non-device)**: 경계 드래그 및 자막 전환 테스트 시 포커스 상태 리셋 방지 유닛 테스트 실행.
   - **실기기 성능 및 Cadence 확인 (Device)**: 실제 iPadOS에서 30fps/60fps 비디오 재생 중 AVPlayer observer의 실제 주기(소스 FPS)와 화면 주사율(120Hz CADisplayLink) 간의 분리 및 p95 CPU 사용율을 추적하는 기기 로그 분석.

defer:
- 실기기 기반 120Hz ProMotion 부드러움 직접 눈으로 관찰 및 GPU 프레임 드랍(Metal 렌더 패킷 시간) 측정은 실기기(iPad) 연결 준비 완료 후 덱스 통합 검증으로 이관합니다.

덱스 확인 포인트:
- 플레이헤드 재생 시간 전송 시 `playTimePublisher`를 활용한 로컬 State 갱신이 SwiftUI 뷰의 다른 종속 상태를 우회하여 렌더링 병목을 완벽히 피하는지, `ContentViewModel` 내부의 `videoState` 퍼블리시 차단 조건 재정립 필요성.
