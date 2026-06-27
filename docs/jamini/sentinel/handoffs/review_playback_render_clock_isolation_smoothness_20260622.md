DEX_REVIEW_READY
역할: 한결 / 서린
범위: Playback Render Clock Isolation and Smoothness Architecture Implementation
읽은 파일:
- ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift
- ios/Taption/UI/Release/ContentViewModel+Playback.swift
- ios/Taption/UI/Release/TimelineViewportCanvas.swift
- ios/Taption/UI/Release/DetailedWaveformView.swift
- ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift
- ios/Taption/UX/Release/PlaybackRefreshClock.swift
- ios/Taption/UX/Release/SubtitleGlobalCanvasSnapshot.swift
- ios/TaptionTests/UX/PlaybackSubtitleSyncTests.swift
- ios/TaptionTests/UX/SubtitleGlobalCanvasSnapshotTests.swift

결론:
120Hz ProMotion 디바이스에서의 재생 성능 저하와 프레임 드롭 문제를 완화하기 위해, 재생 시 SwiftUI 뷰 트리 전체의 무효화(Invalidation)를 차단하는 '재생 렌더 클록 격리(Playback Render Clock Isolation)' 아키텍처 및 자막 탐색 성능 최적화 패키지를 구현하고 관련 단위 테스트를 성공적으로 통과함.

findings:
- **1) 재생 렌더 클록 격리 (Playback Render Clock Isolation)**
  - *동작*: `@Published interpolatedTime` 업데이트가 전체 타임라인 뷰포트 캔버스를 120Hz 속도로 무효화하여 CPU를 점유하는 문제를 방지하기 위해, display-link 클록의 수신처를 독립된 고성능 모션 레이어로 격리.
  - *튜닝 옵션*: `AISS_PLAYBACK_RENDER_CLOCK_ISOLATION` 환경변수 가드(기본값 true) 및 `AISS_PLAYBACK_RENDER_FPS_CAP` (기본값 60fps) 동적 프레임 레이트 캡 제한 정책을 `TimelineRenderPerformanceTuning`에 신설.
- **2) 재생 자막 동기화 경계 인덱스 (Playback Subtitle Range Index)**
  - *동작*: 재생 중 매 프레임마다 전체 자막 리스트를 선형 탐색(Linear Scan)하여 현재 프레임의 자막을 선택하던 구조를 개선하여, 프레임 경계 검사식 및 캐싱 구조를 가진 `PlaybackSubtitleSync`와 뷰모델 바인딩 구현.
  - *효과*: 탐색 복잡도를 \(O(N)\)에서 거의 \(O(1)\)에 가깝게 대폭 경감하고 무의미한 뷰모델 `@Published` 변경 전파를 제어함.
- **3) 글로벌 캔버스 드래그/스크러빙 피드백 분리**
  - *동작*: 드래그/스크러빙 중에는 화면 프리뷰 위치와 플레이헤드만을 빠르게 이동시키고, 최종 자막 선택 동기화 및 무거운 상태 쓰기는 드래그 완료 시점(`.onEnded`)에 처리하도록 `SubtitleGlobalCanvasSnapshot` 로직 최적화.
  - *효과*: 다수의 자막이 있는 장시간 미디어 탐색 시 드래그 반응 지연(Perceived Latency) 극적으로 감소.

defer:
- Metal/Canvas 및 SIMD 기반의 waveform 완전 벡터 렌더러 전환 작업은 UI/UX 불일치 가능성을 최소화하기 위해 1차 렌더 클록 격리 및 인덱스 패치의 실기기 수치 검증 완료 시점 이후로 연기.

덱스 확인 포인트:
- **재생 중 터치 제스처 연동 검증**: 렌더 레이어 격리로 인해 재생 중 드래그 중단이나 핀치 줌 시 뷰포트 좌표 오프셋 및 제스처 캡처 상태가 흐트러지지 않는지, coordinate space가 일치하는지 실기기에서 추가 확인 필요.
- **VAD 및 자막 탐색 연동**: `PlaybackSubtitleSyncTests`가 단위 테스트상으로는 통과되었으나, 극도로 긴 자막 파일 로드 시의 인덱싱 초기 세팅 레이턴시와 메모리 사용량 증가 추이를 모니터링해야 함.
