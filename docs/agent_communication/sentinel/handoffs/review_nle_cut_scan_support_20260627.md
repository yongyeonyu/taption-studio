DEX_REVIEW_READY
역할: 한결 (Architecture / Rollback / State ownership)
범위: NLE cut detected background pre-scan support
읽은 파일:
- [ContentViewModel+MediaOpen.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [SubtitleBoundarySnapping.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift)
- [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)

결론:
Sidecar가 없는 일반 영상(`.mp4` 등)을 가져온 후, 백그라운드 태스크에서 비동기로 프레임을 추출(Low-resolution pre-scan)하여 장면 전환선(`cut_detected`)을 자동 검출하고 이를 타임라인 드래그 스냅 가이드 후보로 등록하는 최적의 아키텍처 Seam과 구현 시의 구체적 리스크 요소를 규명했습니다.
메인 스레드 블로킹을 차단하고, 스크럽/재생 품질(120Hz)을 훼손하지 않기 위해 무거운 분석 연산(optical flow 등)을 지양하며 `AVAssetImageGenerator`와 비동기 태스크 생명주기를 엄격하게 관리하는 Seam 설계가 필요합니다.

findings:
### 1. 아키텍처 Seam (접점 설계)
- **진입점(Entry Point)**: `ContentViewModel+MediaOpen.swift` 내의 `applyVideoMetadata(_:sourceName:)` 함수. 이곳에서 비디오 메타데이터가 파싱된 후 `timelineCutBoundaryCandidates = .empty`로 초기화되던 경로에서 백그라운드 pre-scan을 개시합니다.
- **스캔 태스크 소유 구조(State/Task Ownership)**: `ContentViewModel` 내에 `videoCutPreScanTask: Task<Void, Never>?` 멤버 프로퍼티를 추가해 생명주기를 소유합니다. 새로운 미디어 개시(`loadVideo`, `loadPhotoLibraryVideo`) 시점에 기존 진행 중인 `videoCutPreScanTask?.cancel()`을 보장해야 구 버전 태스크가 계속 리소스를 좀먹는 경쟁 상태를 예방할 수 있습니다.
- **백그라운드 디텍터 모듈**: `BackgroundCutDetector` 클래스/액터(actor)를 신설합니다. `AVAssetImageGenerator`를 활용하여 160~240pt 수준의 저해상도 이미지(frame step: 5~15 frames/sec)를 비동기식으로 획득하고, HSV/Luma 히스토그램 델타 또는 인접 픽셀 차이값(MSE)이 임계값을 초과할 때 장면 전환(Cut)으로 판정합니다.
- **상태 업데이트(Update Seam)**: 검출이 완료되면 `@MainActor`로 복귀하여 `timelineCutBoundaryCandidates = .detected(frames: ..., totalFrames: ...)` 형태로 일괄 업데이트하고 이벤트를 로깅합니다.

### 2. 위험 파일 (Dangerous Files)
- [ContentViewModel+MediaOpen.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift): 다중 미디어 로드 또는 재생 중 스캔 전환 시 경쟁 상태(Race Condition) 발생 가능성이 높습니다.
- [SubtitleBoundarySnapping.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/SubtitleBoundarySnapping.swift) & [SubtitleFrameTrackGestureManager+Drag.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift): 드래그 제스처 세션이 시작되어 스냅 연산 중일 때 백그라운드 스캔이 완료되어 후보군 데이터가 동적으로 변경될 경우, 드래그 위치의 튕김(Snap Jump) 또는 인덱스 불일치 크래시 위험이 있습니다.
  - **방어 설계**: 드래그 세션 시작 시점(`onBeginSubtitleBoundaryDrag` 등)에 `TimelineCutBoundaryCandidateStore`를 스냅샷으로 락(Lock/Freeze)하여 세션 도중 스냅 후보가 변경되지 않도록 분리해야 합니다.

### 3. 최소 테스트/로그 Proof (Verification Gaps)
- **로그 이벤트 검증 규격**: 스캔 개시(`cut_prescan_started`), 스캔 단계별 진행률 및 백그라운드 완료(`cut_prescan_completed`), 미디어 변경에 의한 강제 취소(`cut_prescan_cancelled`) 이벤트를 명확히 로깅하여 검증해야 합니다.
- **유닛 테스트**: `TaptionTests` 내에 `VideoCutDetectorTests`를 신설하여 (1) 극단적인 미디어 크기(1초 미만, 1시간 초과) 경계 케이스, (2) 임의 프레임 스캔 완료 시 `TimelineCutBoundaryCandidateStore.detected` 정렬 및 중복 제거 유효성 검증, (3) 중도 취소 시 Task 소멸 보장 등을 테스트합니다.
- **실기기 성능 검증**: 재생(`isPlaying == true`) 중에는 CPU 가용성 보존을 위해 pre-scan 연산을 일시 정지(Pause/Defer)하고 일시정지 상태에서만 백그라운드로 스케줄링하여 120Hz 화면 Hitch를 막는 dynamic scheduler proof가 필요합니다.

defer:
- `BackgroundCutDetector` 내 이미지 디코딩 부하에 대비한 스레드 스케줄링 격리 수준 튜닝.
- 120Hz 재생 상태와 스캔 루프 간의 CPU/GPU 자원 경합 완화를 위한 dynamic defer scheduler 구현.

덱스 확인 포인트:
- [ContentViewModel+MediaOpen.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift#L234)의 `timelineCutBoundaryCandidates = .empty` 초기화 라인에 pre-scan 태스크 실행 코드를 바인딩해야 하는 점.
- 드래그 중 candidates store가 동적으로 변경되지 않도록 하는 드래그 세션 스냅샷 락(Lock) 메커니즘을 gesture manager 단에 적용해야 하는 점.
