DEX_REVIEW_READY
역할: 서린, 한결
범위: Timeline playback metric UI test timeout failure due to lastSummary=nil under optimized MetalDefaultCandidate environment configuration
읽은 파일: [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift), [TimelineViewportCanvas.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineViewportCanvas.swift), [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift), [TimelineRenderPerformanceTuning.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift)
결론: ADOPT

findings:
- **성능 튜닝 환경 변수 주입으로 인한 진단 비활성화**:
  - `testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate`는 환경 변수로 `"AISS_TIMELINE_DIAGNOSTICS_LOGGING": "0"` 및 `"AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS": "0"`을 주입하여 최적화된 성능 모드에서 동작을 테스트합니다.
  - 이로 인해 `TimelineRenderPerformanceTuning.usesTimelineRenderDiagnosticsLogging`가 `false`가 되어 `SubtitleFrameTrackView`가 `usesUIKitTimelineInputOverlay = false`로 판정합니다.
  - 결과적으로 `TimelineInputOverlayView` 및 `TimelineRenderDiagnosticsView`가 SwiftUI 뷰 계층에 마운트(렌더링)되지 않습니다.
- **CADisplayLink 프레임 드랍 진단 로깅 차단**:
  - `TimelineViewportCanvas`에 전달되는 `emitsPlaybackHitchDiagnostics` 플래그도 `false`가 되며, 이에 따라 디스플레이 링크 렌더링 루프의 `recordDisplayLinkHitchIfNeeded` 메서드에서 `timeline_playback_render_frame_drop` 로그 생성이 원천 차단됩니다.
- **테스트 하니스 수집기(Playback Metric Collector)와의 논리적 충돌**:
  - `TaptionUITests.swift` 내의 `waitForTimelinePlaybackMetricSummary` 및 `currentTimelinePlaybackMetricSummary`는 60초 재생 성능을 측정하기 위해 `playback_performance_sample` 등의 로그 데이터를 `latest.jsonl`로부터 필수적으로 스냅샷 수집 및 파싱합니다.
  - 하지만 로깅이 비활성화된 최적화 성능 모드 빌드(Metal Default Candidate)에서는 해당 로그 데이터가 전혀 파일에 기록되지 않아, collector가 최종적으로 `lastSummary=nil`을 반환하고 결국 테스트 타임아웃 실패가 발생하게 됩니다.
  - 즉, 실제 재생 기능 실패가 아니라, **성능 튜닝으로 로깅이 완전히 오프(off)된 환경 빌드와 해당 진단 로그에만 전적으로 의존해 동작하는 테스트 검증 하니스 간의 아키텍처적 불일치(Logical Collision)**입니다.

defer:
- **최소 패치 후보 설계**:
  1. **테스트 환경 예외 허용**: 튜닝 테스트 환경에서도 성능 메트릭 수집을 가능하게 하려면, 진단 오버레이가 비활성화되어 있더라도 테스트 하니스가 동작하는 UI 테스트 모드(`ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil`)에서는 성능/프레임 드랍 관찰 로그(`playback_performance_sample`)를 백그라운드에서 최소한으로 남기도록 우회 통로를 구성합니다.
  2. **테스트 하니스 검증 완화**: `MetalDefaultCandidate` 전용 메트릭 테스트의 경우, 일반적인 진단 로그 파싱 외에 별도의 경량 성능 모니터링 모드로 전환하거나, 혹은 해당 튜닝 테스트 케이스에서 메트릭 로그 획득 실패 시 crash/timeout 대신 warning을 남기도록 유연하게 완화하는 방안을 고려합니다.

덱스 확인 포인트:
- `testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate` 실행 시 `latest.jsonl` 파일 내에 `playback_performance_sample` 로그가 정상 수집되어 테스트가 타임아웃 없이 정상 완료(Pass)되는지 확인해야 합니다.
