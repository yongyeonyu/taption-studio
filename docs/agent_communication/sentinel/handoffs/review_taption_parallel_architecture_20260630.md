DEX_REVIEW_READY
역할: 한결 (Architecture Lead)
범위: Taption STT worker / playback / editor state ownership 분리 구조 및 MainActor 병목 / 리소스 거버너 개선안 검토

## 1. 좁은 작업 범위
- **목표**: Taption의 STT worker, playback, editor state의 소유권 경계를 진단하고, MainActor 병목 제거, actor boundary 개선 및 Resource Governor(리소스 거버너) 도입 방안을 아키텍처적 관점에서 분석합니다.
- **분석 파일**:
  - [WhisperKitRecognitionRuntime.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift)
  - [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
  - [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- **코드 수정 여부**: 코드 수정 없음 (No code edits).

## 2. 읽은 파일
- [WhisperKitRecognitionRuntime.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)

## 3. 결론
- **판단**: **수정채택 (Adopt with modifications)**
- **구조적 병목**: 현재 비디오 재생과 STT 백그라운드 추론이 비동기적으로 동시에 돌아갈 때 하드웨어 리소스(Neural Engine, GPU, Memory Bandwidth) 경합을 제어하는 구조가 없습니다. 또한 추론 스냅샷이 전달될 때마다 무거운 자막 오버랩 비교/정렬 계산이 MainActor인 `ContentViewModel` 위에서 직접 수행되어 UI 렌더링 프레임 저하를 일으킵니다.
- **개선 방향**: 메인 액터의 오버헤드를 줄이기 위한 자막 변환 전용 백그라운드 아웃액터(`SubtitleProcessingWorker` 등)의 도입과, 비디오 재생 시 STT 스레드를 정지하거나 동시 추론 수를 낮추는 리소스 사용 규칙(Resource Governor Policy) 수립이 필요합니다.

## 4. findings

### 4.1 상태 소유권 (State Ownership) 분리 현황
- **`ContentViewModel` (@MainActor)**:
  - 단일 진실 공급원(Single Source of Truth)으로 `@Published` 상태군(자막 배열 `subtitles`, 현재 비디오 프레임 `videoState`)을 독점 소유합니다.
  - UI 렌더링 루프와 1:1 결합되어 있으므로, 이 스레드에서 수행되는 무거운 비즈니스 로직은 화면 버벅임으로 즉시 연결됩니다.
- **`WhisperKitRecognitionRuntime` (Actor)**:
  - CoreML 추론 및 오디오 버퍼 변환 등 순수 입출력 처리를 담당하며 독립 스레드 경계에서 실행됩니다.
  - 그러나 추론 결과를 윈도우 스냅샷(`WhisperRecognitionProgressiveSnapshotPacket`) 단위의 미가공 데이터 스트림 형태로 메인 액터에 전달하여 후처리 부담을 메인 액터에 전가하고 있습니다.

### 4.2 MainActor 병목 요인 분석 및 개선안
- **병목 포인트**: `applyWhisperProgressiveSnapshot` 메서드 실행 시점
  - 메인 스레드 상에서 `packet.snapshot`을 이용해 전체 자막을 `SubtitleSegment` 구조체 리스트로 매번 새로 인스턴스화합니다.
  - 보호 자막 구간(`whisperProgressiveProtectedRanges`)과의 오버랩 비교 루프(`rangesOverlap`) 및 배열 복사, 그리고 전체 자막 리스트를 시간 순서대로 정렬(`sorted { ... }`)하는 CPU 바운드 알고리즘 연산이 메인 액터에서 연이어 실행됩니다.
- **개선안 (Actor Boundary 분리)**:
  - snapshot 패킷을 수신한 시점에 MainActor로 즉시 전환하지 않고, 데이터 가공 및 필터링을 처리하는 별도의 Non-MainActor 가공 단계(예: Swift Actor 또는 nonisolated 백그라운드 Task)를 거칩니다.
  - 백그라운드 영역에서 자막 오버랩 계산과 정렬 작업을 완전히 마쳐 `[SubtitleSegment]` 가공이 완료된 시점에만 MainActor에서 최종 배열 교체(`.subtitles = processedSubtitles`) 작업만 단 1회 실행하여 UI 갱신 성능을 극대화합니다.

### 4.3 Resource Governor (리소스 거버너) 설계 개선안
- **병목 포인트**: 하드웨어 가속 리소스 경합
  - iPad 디바이스의 A시리즈/M시리즈 AP 칩셋은 강력하지만, AVPlayer의 H.264/HEVC 하드웨어 디코딩/렌더링 루프와 CoreML의 Neural Engine(ANE) 병렬 모델 추론 연산이 동시에 100% 가동될 경우 칩셋 대역폭 포화로 프레임 드랍이 발생합니다.
- **개선안 (동적 리소스 통제 체계 도입)**:
  - `ContentViewModel`에서 비디오 플레이백이 시작(`isPlaying == true` 및 사용자 제스처 조작 중)되면 백그라운드 STT Task를 일시 정지(Suspend)하는 메커니즘을 적용합니다.
  - 만약 일시 정지가 불가능하다면, 재생 중일 때는 `WhisperRecognitionPerformanceProfile`을 강제로 `.low` 수준으로 스로틀링(동시 워커 수 `transcriptionWorkerCount = 1`로 강제 다운그레이드)하여 코어 연산 점유율을 양보하도록 리소스 스케줄러를 설계합니다.

### 4.4 SwiftUI 갱신 Coalescing (병합) 버퍼 도입
- **병목 포인트**: UI State 노티피케이션 빈도 초과
  - WhisperKit의 부분 스트리밍 출력 주기가 너무 잦아, 매 프레임/윈도우 도달할 때마다 SwiftUI 바인딩에 즉시 write가 발생하여 UI 리드로우가 과부하 상태에 이릅니다.
- **개선안**:
  - `AsyncThrowingStream` 파이프라인 중간에 200~300ms 윈도우 단위의 스로틀링/coalesce 버퍼 레이어를 추가하여, 짧은 간격으로 도달하는 스트림 이벤트들을 배치화(batching)하여 합친 뒤 메인 뷰에 최종 전달합니다.

## 5. Defer (보류 사항)
- 다중 언어 지원을 위한 언어 자동 탐지 모드(Language Auto Detection) 동작 시 발생하는 추가적인 ANE 로드 최적화 모델 구조는 이번 병렬 아키텍처 개선 논의 범위에서 제외하여 다음 마일스톤으로 이월합니다.

## 6. 덱스 확인 포인트
- `applyWhisperProgressiveSnapshot` 진입부의 배열 조작 부분을 헬퍼 스레드로 위임하기 위해 `SubtitleProcessingWorker` 액터나 전용 nonisolated 유틸리티 메서드를 선언하는 구조적 타당성을 확인하여 주십시오.
- 비디오 플레이어가 `setPlaybackActive` 등을 통해 상태 전환될 때, STT 세션으로 스케줄 상태 노티피케이션을 전파하는 관측 체인(Observer Chain) 설계를 검토해 주십시오.
