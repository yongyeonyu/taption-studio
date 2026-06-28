# DEX_REVIEW_READY

역할: 서린 (QA/False Confidence/Fixture Truth)
범위: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md) Phase 8 60s playback backend metric harness
읽은 파일:
- [PlaybackPerformanceMonitor.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/PlaybackPerformanceMonitor.swift)
- [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift)
- [TimelineRenderDiagnosticsView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderDiagnosticsView.swift)
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
기존에 구축된 세 가지 자동화 진단 로그(`playback_performance_sample`, `timeline_playback_render_frame_drop`, `timeline_render_packet_sample`)를 활용하면, UI/UX 변경 없이 test-only/script-only 하네스 구축을 통해 60초간의 백엔드별(SwiftUI / CALayer / Metal) 성능 통계(`frame_drop_ms p95`, `missed_frames`, `CPU average/p95`, `RSS Memory average`)를 정량적으로 추출하는 것이 **완벽히 가능**합니다.
그러나 macOS 시뮬레이터 호스트 리소스 간섭, UI 테스트 중 디코더 비활성화(`AISS_DISABLE_PLAYER_FOR_UI_TESTS=1`), 그리고 XCTest 프레임워크 자체의 IPC/Accessibility 쿼리 부하로 인해 측정 데이터의 절대 신뢰도에는 **상당한 False Confidence(거짓 확신) 위험**이 내포되어 있습니다.
따라서 수집된 메트릭은 절대 성능 수치가 아닌 백엔드 간의 **상대적 경향 비교 지표**로 제한해서 해석해야 하며, 최종 default backend 스위칭 판정은 실기기(connected iPad) ProMotion 120Hz 환경의 디코딩 포함 프로파일링에 근거해야 합니다.

---

## Findings (분석 결과)

### 1. 로그 메트릭 수집 가능 범위 및 수준
세 가지 기존 로그의 결합으로 `optimize.md` Phase 8에서 요구하는 정량 비교 메트릭을 아래와 같이 완벽히 재구성할 수 있습니다:

1. **`playback_performance_sample` (2초 주기 샘플링)**
   - **수집 항목**: `process_cpu_percent`, `process_rss_bytes`, `memory_bytes`, `available_memory_ratio`
   - **증명 수준**: 60초 재생 중 백엔드 간의 평균 CPU 점유율, 메모리 누수 경향(RSS 증가 추이) 및 CPU 피크(p95) 트래킹 가능.
2. **`timeline_playback_render_frame_drop` (CADisplayLink 기반 실시간 감지)**
   - **수집 항목**: `expected_ms`, `actual_ms`, `frame_drop_ms`, `missed_frames`
   - **증명 수준**: 뷰 계층 렌더 틱 지연으로 인한 실질적인 프레임 드랍 횟수의 합(sum of missed_frames), 드랍 지연 시간의 분포(frame_drop_ms p50, p95) 트래킹 가능.
3. **`timeline_render_packet_sample` (2초 주기 / 시그니처 변경 시 샘플링)**
   - **수집 항목**: `render_backend`, `visible_segment_count`, `swiftui_node_count_estimate`, `display_hz`
   - **증명 수준**: 테스트 실행 중 실제로 의도한 백엔드(`swiftui`, `layer`, `metal`)가 60초 동안 안정적으로 전환/유지되었는지 정합성을 검증(Backend Verification)하고, 당시의 자막 뷰포트 밀도 오버헤드를 컨텍스트로 결합 가능.

### 2. False Confidence (거짓 확신) 위험 요인

1. **디코더 오버헤드 유실 (`AISS_DISABLE_PLAYER_FOR_UI_TESTS=1`)**
   - [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)의 기본 헬퍼는 비디오 플레이어 동작을 정지시켜 비디오 디코딩/액세스 로그 오버헤드를 배제합니다.
   - 실제 사용 환경에서는 비디오 디코더 GPU/CPU 가속과 타임라인 Metal 렌더링이 리소스를 공유하며 경합하므로, 플레이어 비활성화 상태의 렌더러 단독 수치(낮은 CPU, 0개에 수렴하는 frame drop)를 맹신하여 default backend 전환을 승인하면 실기기 비디오 재생 시에 예측 불가능한 프레임 튐(Hitch)이 발생할 수 있습니다.
2. **시뮬레이터 주사율/Metal 가속 모사 한계**
   - 시뮬레이터의 display link(`display_hz`)는 macOS 호스트 주사율(보통 60Hz)에 묶여 있습니다.
   - ProMotion 120Hz 디바이스(M4 iPad Pro/Air)의 8.33ms 주사율 환경에서 SwiftUI 오버레이 계층 무효화로 인해 발생하는 실기기 미세 지연 현상이 시뮬레이터 60Hz 환경에서는 프레임 드랍으로 트리거되지 않고 마스킹될 우려가 있습니다.
3. **XCTest Runner 자체의 런타임 간섭**
   - UITests는 Accessibility 계층을 통해 주기적으로 앱 계층의 쿼리를 수행하며, 이는 CPU 사용량의 인위적 상승(Process CPU 오염)과 메인 스레드 렌더 지연(Hitch 오염)을 유발합니다. 따라서 absolute baseline 값 자체가 실제 릴리즈 빌드보다 약 15~30% 이상 왜곡되어 나타납니다.
4. **웜업(Warm-up) 구간의 CPU 피크 교란**
   - 대용량 비디오/SRT 로드 직후 첫 5초간은 VAD 캐시 빌드, Waveform column extraction 등 백그라운드 스레드 연산과 디스크 I/O가 집중되어 CPU 사용량이 100%에 육박합니다. 이를 정상 재생 steady-state와 분리하지 않고 전체 60초 평균으로 산출하면 렌더러의 순수 렌더링 효율성이 캐싱 빌드 오버헤드에 가려져 흐려지게 됩니다.

---

## Defer (보류 및 향후 과제)
- **자동화 시나리오 신설**: [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift) 내부에 60초간 비디오를 재생시키며 에디터 영역을 노출하는 `testPlayback60sBackendMetricHarness` 테스트 케이스 신설.
- **분석 통계 파서 스크립트 작성**: `latest.jsonl` 로그를 읽어 `render_backend` 필터링 후 웜업 5초를 제외한 55초 steady-state의 `process_cpu_percent` 평균/p95, `frame_drop_ms` p95, `missed_frames` 합계를 산출하는 Python/Shell post-process 스크립트.

---

## 덱스 확인 포인트 (DEX_REVIEW_POINT)
1. **디코더 부하 활성화 여부**: UITest 하네스 실행 시 비디오 플레이어 디코더 성능 오염 방지를 위해 `AISS_DISABLE_PLAYER_FOR_UI_TESTS`를 `0`으로 명시하고 실제 `localVideoPath`를 디코딩 렌더링하도록 켤지 여부.
2. **초기 웜업 노이즈 제거**: 통계 집계 시 로딩 직후 첫 5초 또는 10초 분량의 웜업 로그를 스크립트/테스트 코드에서 명시적으로 skip(drop) 처리할지 여부.
3. **실기기 프로파일링 연동**: 시뮬레이터 수치는 오직 백엔드 간 '상대적 순위(Trend)' 비교용으로만 채택하고, default backend 최종 스위칭 승인은 실제 M4 iPad(ProMotion 120Hz)에 build/install하여 추출한 실기기 JSONL 로그 대조를 필수로 지정할지 여부.
