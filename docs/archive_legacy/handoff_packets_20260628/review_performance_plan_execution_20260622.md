DEX_REVIEW_READY
역할: 잼민이
범위: performance plan execution review
읽은 파일:
- implementation_plan.md
- ios/Taption/UI/Release/TimelineViewportCanvas.swift
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
- ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift
- ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift
결론: UI/UX 변경을 절대 차단하는 조건 하에 `implementation_plan.md` 내 4개 핵심 성능 아키텍처(Lazy Sampler, Invalidation Isolation, Drag/Commit Split, Sync/Waveform Cache)의 현재 코드 기반 충돌 위험(Conflict Risks)과 검증용 집중 테스트 목록(Focused Tests)을 종합 도출함.
findings:
- **1) P0. Lazy Resource Sampler**
  - *충돌 위험 (Conflict Risk)*:
    - 재생 Uptime 체크 주기가 맞물려 백그라운드 비활성화 전환(`prepareForBackgroundEnergySaving`) 시점에 락업이 걸려 in-flight 샘플러 클로저 접근성 오류나 옵셔널 언래핑 예외 크래시 가능성.
    - 진단 이벤트(`playback_performance_sample`) 로깅 주기(2초)가 햅틱 피드백 등 메인 스레드 락업 지점과 겹칠 경우 미세 타이밍에 의한 성능 스냅샷 누락 위험.
  - *집중 테스트 목록 (Focused Tests)*:
    - `TaptionTests/Core/PlaybackResourceSamplerTests.swift` (스레드 계측 단위 동작 확인)
    - `TaptionTests/UI/ContentViewModelTests.swift` (재생 라이프사이클 및 성능 기록 검증)

- **2) P0. Render Invalidation Isolation**
  - *충돌 위험 (Conflict Risk)*:
    - `@StateObject`를 관찰하지 않게 격리된 `TimelineViewportCanvas` 구조와 Core Animation 레이어로 오프셋 변환을 우회하는 격리 뷰 간의 **레이아웃 좌표계 불일치(Coordinate Drift)** 위험.
    - 사용자가 재생 도중 타임라인 제스처(`TimelineViewportGestureModifier`)를 통해 스크롤/줌을 제어할 때, 터치 좌표와 모델 좌표가 비동기 위상 지연으로 엇갈려 화면이 튕기는 현상(Jerk) 발생 가능성.
  - *집중 테스트 목록 (Focused Tests)*:
    - `TaptionTests/UX/TimelineViewportStateTests.swift` (뷰포트 오프셋 추적 정밀도)
    - `TaptionTests/UX/TimelineTrackpadGesturePolicyTests.swift` (제스처 해석 정합성)
    - `TaptionTests/UX/SubtitleTimelineNavigationFocusTests.swift` (재생헤드 추종 정합성)

- **3) P0. Drag Preview / Model Commit Split (드래그 중 모델 커밋 분리)**
  - *충돌 위험 (Conflict Risk)*:
    - 드래그 제스처 진행 중에 뷰모델의 실제 자막 데이터(`subtitles`) 배열을 직접 뮤테이션하지 않고 임시 드래그 상태만 그리다가 드래그 종료 시에 커밋하므로, 드래그 중간에 회전(가로/세로) 또는 키보드 팝업 시 임시 좌표 유실로 모델이 꼬이거나 원치 않는 상태로 락백되는 현상 발생 가능.
    - 자막 스냅 가이드라인(`SubtitleBoundarySnapping.swift`)의 Magnet 경계 탐색 연산이 실제 데이터가 아닌 임시 드래그 프레임 오프셋을 조준하면서, 햅틱이 미세하게 밀려서 발사되거나 씹히는 충돌 우려.
  - *집중 테스트 목록 (Focused Tests)*:
    - `TaptionTests/UX/SubtitleFrameTrackGestureManagerTests.swift` (드래그 프리뷰/커밋 분리 검증)
    - `TaptionTests/UX/TimelineTrackpadCompletionPolicyTests.swift` (드래그 종료 보간 정합성)
    - `TaptionTests/UX/SubtitleTimelineRowsTests.swift` (자막 행 계산 정합성)

- **4) P1. Sync Index / Waveform Cache**
  - *충돌 위험 (Conflict Risk)*:
    - VAD 음성 하이라이트 범위 데이터(`AudioSpeechRegionExtractionResult`)를 `.aissproj` 저장 스키마 내에 이식할 때, 프로젝트명 변경이나 미디어 경로 이동(Photos `ph://` 및 로컬 sandbox 경로)으로 인해 파일 해시 캐시 키(`cacheKey`)와 JSON 내 VAD 범위가 불일치하여 매번 재로딩/재추출에 빠지는 충돌 우려.
    - 데스크탑 AI Subtitle Studio Python 파서가 예상치 못한 JSON custom key를 로드할 때 스키마 유효성 검사에서 크래시를 뿜는 하위 호환성(Compatibility) 위험.
  - *집중 테스트 목록 (Focused Tests)*:
    - `TaptionTests/Core/WaveformSpeechRegionAsyncLoaderTests.swift` (VAD 로딩/캐시 동작)
    - `TaptionTests/Core/PairedFileResolverTests.swift` (프로젝트/미디어 경로 매핑 및 복원)
    - `TaptionTests/UI/ContentViewModelTests+Import.swift` (프로젝트 임포트/엑스포트 검증)
defer:
- 120Hz 렌더 무효화 격리 도입을 위한 SwiftUI 하위 뷰 분리 설계 시, 제스처 타겟 좌표 동기화 오차 보정 메커니즘을 1단계 패치 완료 전까지 최종 보류함.
덱스 확인 포인트:
- **1순위 focused tests** 실행 결과 로그가 `ios/Reports/Logs/` 아래에 성공 증적으로 생성되는지 check_agent_harness 빌드 시점에 확인하고, dirty worktree가 빌드 도중 초기화되지 않도록 각별히 유의할 것.
