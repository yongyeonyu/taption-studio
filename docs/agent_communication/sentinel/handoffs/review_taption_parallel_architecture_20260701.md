DEX_REVIEW_READY
역할: 한결 (Systems Architect - NLE/STT parallel architecture)
범위: NLE/STT parallel architecture

읽은 파일:
- ios/Taption/UI/Release/ContentViewModel.swift
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
- ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift
- ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift
- ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift
- ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift
- ios/Taption/UX/Release/SubtitleTimelineRows.swift
- ios/Taption/UX/Release/VideoPlaybackUXController.swift
- ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift
- ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift
- ios/Taption/Core/Common/Diagnostics/PlaybackResourceSampler.swift

결론:
현재 Taption의 병렬 처리 구조는 STT 진척 업데이트, 재생 헤드(playhead) 시간 추적, 에디터 타임라인 상태 갱신이 모두 `@MainActor` 스레드에 강하게 결합(monolithic view model)되어 있습니다. 이로 인해 백그라운드 STT 패킷이 전달되는 순간과 AVPlayer 재생 주기 타이밍이 겹칠 때 메인 스레드 상에서 대규모의 타임라인 캐시 재계산 및 뷰 다시 그리기 작업이 집중되어 프레임 드랍(hitch)과 UI 반응 지연을 유발합니다.
STT 동작을 별도의 백그라운드 컨트롤러로 격리하고, 무거운 타임라인 편집 및 캐시 컴파일 연산을 백그라운드 저장소 액터(`SubtitleRepositoryActor`)로 이전하며, 재생 성능(프레임 드랍 및 CPU 부하)에 따라 STT 백그라운드 스레드 개수와 발행 주기를 실시간으로 조율하는 '동적 리소스 가버너(Resource Governor)'를 구축함으로써 억제 및 분리를 달성할 수 있습니다.

findings:
1. **메인 액터 독점 및 결합 병목 (Monolithic @MainActor State)**:
   - `ContentViewModel`은 에디터의 모든 UI 상태와 동영상 재생 상태, 자막 세그먼트 데이터 구조(`subtitles: [SubtitleSegment]`)를 직접 소유하고 관리합니다.
   - 백그라운드 Whisper STT가 `AsyncThrowingStream`을 통해 가작성(draft) 결과를 보낼 때 메인 액터에서 `applyWhisperProgressiveSnapshot` 루프가 실행됩니다. 이 함수 내부에서 보호된 영역(protected segments)과 신규 생성된 자막 영역을 매번 다시 병합하고, 정렬(`sorted`) 및 인덱스 재계산(`SubtitleTimelineRows.renumber`)하는 O(N log N) 무거운 컬렉션 연산이 매 청크 단위로 메인 스레드에서 직접 일어납니다. 자막 개수가 많은 장시간 미디어일수록 이 병목이 가중됩니다.

2. **재생-STT 동시 수행 시 캐시 무효화 및 재빌드 충돌**:
   - 비디오 재생 중에는 periodic player tick (`onTimeUpdate`)에 의해 메인 스레드에서 `syncPlaybackState(currentTime:)`가 정밀하게 구동됩니다.
   - 이때 백그라운드 STT 결과가 들어오면 `subtitles`가 업데이트되어 타임라인 캐시가 즉시 만료(`timelineCache = nil`)됩니다. 다음 재생 틱에서 렌더링에 필요한 `displayedSubtitles`나 프레임 정보를 조회하려고 `timelineDerivedState()`를 호출하는 순간, 메인 액터는 양자화 중첩 보정(`correctingQuantizationOverlaps`), 빈 구간 묵음 자막 생성(`SubtitleTimelineRows.rows`), 프레임 검색 인덱스 트리 구축(`FrameClockSegmentIndex`) 등의 대형 연산을 **동기식**으로 처리해야 하므로 재생 프레임 드랍(Hitch)이 집중 발생합니다.
   - 재생 시간 콜백(`onTimeUpdate`) 내부에서 `Task { @MainActor in ... }`를 호출하여 상태를 동기화하고 있습니다. 메인 스레드 콜백에서 불필요하게 비동기 태스크를 생성/호출함으로써 스케줄러 오버헤드와 큐 대기 지연(jitter)이 생겨 playhead의 렌더링 정밀도가 저하됩니다.

3. **액터 경계(Actor Boundary)와 데이터 흐름**:
   - `WhisperKit` 핵심 로직은 `WhisperKitRecognitionRuntime` 액터에서 안전하게 고립 실행되지만, 뼈대 데이터(progressive snapshot packet)가 메인 스레드로 올라온 직후의 가작성 병합 연산은 여전히 `@MainActor` 소관입니다.
   - 메인 액터가 백그라운드 자막 데이터를 가공하기보다, 백그라운드 액터(또는 전용 Worker)에서 병합·정렬·VAD 예외 맵핑까지 마친 정제된 자막 목록(`[SubtitleSegment]` 및 가작성/플레이스홀더 ID 셋)을 준비하여 메인 스레드에는 완성된 스냅샷만 단순 할당(O(1))하도록 데이터 경계를 조정해야 합니다.

4. **정적 리소스 정책의 한계**:
   - 현재 `DeviceResourceManager`와 `WhisperRecognitionPerformanceProfile`은 기기 스펙(High, Medium, Low) 및 메모리 기준에 맞추어 `transcriptionWorkerCount`와 발행 지연 주기를 최초 1회 정적으로 결정합니다.
   - 재생 상황과의 피드백 루프가 부재하여, 활성 재생 중 기기가 뜨거워지거나(`thermalState` serious/critical) CPU 사용량이 급증하여 재생 성능 프레임(droppedVideoFrames)이 누락되는 시점에도 STT 연산은 동일한 병렬 작업 개수(concurrency)로 강행되어 오버헤드를 높입니다.

개선안 (Proposed Parallel Architecture):
1. **3계층 구조 분리 (Three-Tier Separation)**:
   - **STT Worker (`STTWorkerActor`)**: 백그라운드 액터에서 Whisper 실행, 음원 추출, 가작성 윈도우 스케줄링, 보호 영역 마스킹을 전담합니다.
   - **에디터 저장소 (`SubtitleRepositoryActor`)**: `subtitles` 마스터 데이터를 전담 소유하는 백그라운드 액터입니다. 자막 추가, 삭제, 드래그 범위 수정, 빈 구간 채우기, 캐시 인덱스 컴파일 등의 복잡한 계산을 비동기 백그라운드에서 연산하고 최종 불변 결과물(`TimelineCache` 스냅샷)만 발행합니다.
   - **재생 및 UI 조율기 (`ContentViewModel` / `PlaybackCoordinator`)**: 저장소 액터로부터 정기적으로 완성된 `TimelineCache` 스냅샷을 공급받아 보관하며, 재생 틱 발생 시 타임라인 연산을 전면 배제하고 O(1) 인덱스 조회만 수행합니다.

2. **메인 액터 병목 최적화**:
   - **Task 생성 오버헤드 제거**: `VideoPlaybackUXController` 재생 시간 콜백을 메인 큐에서 동기 방식으로 직접 수신하거나, `@MainActor` 클로저 전달을 통해 비동기 Task 스케줄링 홉을 제거하여 playhead 지터를 최소화합니다.
   - **병합 연산의 백그라운드 이관**: 메인 스레드에 도착한 STT 스트림을 처리하기 전, 병합 및 정렬 처리를 분리된 Task나 STT Worker에서 마무리하도록 구조화하여 메인 액터의 점유율을 줄입니다.

3. **동적 리소스 가버너 (Dynamic Concurrency Governor)**:
   - 시스템 써멀 알림(`ProcessInfo.thermalStateDidChangeNotification`)과 `PlaybackPerformanceMonitor`의 실기기 CPU/메모리 부하 및 프레임 유실률을 실시간 수집하는 Governor 클래스를 추가합니다.
   - **동적 백프레셔(Back-pressure)**: 재생이 진행 중(`isPlaying == true`)이거나 하이줌 렌더링 부담이 높은 구간에서 성능 저하가 감지되면, STT Worker의 동시성 개수(`transcriptionWorkerCount`)를 즉시 최소화(예: 1개로 제한 또는 일시 정지)하고 메인 스레드 갱신 주기(`stagePublishMinimumInterval`)를 늘려 프레임 드랍을 원천 방지합니다. 재생이 멈추거나 시스템 리소스가 회복되면 다시 STT 연산을 원래 Concurrency로 가속합니다.

defer:
- Apple SpeechAnalyzer 네이티브 API 적용 마이크로 스파이크 검토 결과(현재 Native API 검토는 유지하되 실제 패키지 통합은 다음 로드맵으로 연기).
- 별도의 파일 로깅 커스텀 메트릭 로거 개발.
- 써드파티 Whisper 모델 하드코딩 변경.

덱스 확인 포인트:
- `SubtitleRepositoryActor` 도입 시 SwiftUI 뷰 바인딩 및 이전 Undo/Redo 기록 구조(`SubtitleEditHistory`)와의 스레드 경계 격리 정밀성 검증 필요.
- 비동기 전송을 위해 전달되는 `TimelineCache` 및 내부의 `FrameClockSegmentIndex`, `PlaybackBoundarySnapshot` 등이 완벽하게 `Sendable` 준수 규격을 맞추는지 정적 분석 확인 필요.
- 재생 시간 콜백(`onTimeUpdate`)에서 비동기 `Task { @MainActor }` 제거 시, 렌더링 루프 스레드 안전성 보장을 위해 UI 업데이트 진입 경로가 완전히 메인 스레드 상에 위치하는지 검증 필요.
