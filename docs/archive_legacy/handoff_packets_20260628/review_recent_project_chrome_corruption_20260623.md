DEX_REVIEW_READY
역할: 유진, 서린
범위: Subtitle boundary arrow/diamond chrome corruption after recent project open & waveform loading zoom regression
읽은 파일: [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift), [TimelineBoundaryHandleLayoutIdentity.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/TimelineBoundaryHandleLayoutIdentity.swift), [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)
결론: ADOPT

findings:
- **원인 1: Waveform 로딩 상태 변화의 Invalidation 누락**:
  - `ContentViewModel`에서 waveform 로딩이 진행/완료(`WaveformLoadState.loaded`)됨에 따라 타임라인의 전체 segment 크기와 프레임 정밀도가 변하지만, `SubtitleFrameTrackView`는 `waveformLoadState`를 직접 관찰(Observe)하지 않습니다.
  - 이로 인해 waveform 로딩 후에도 `TimelineRenderPacket`이 자동으로 갱신되지 않으며, 사용자 줌 액션 등으로 강제 갱신이 일어나기 전까지 찌그러진 geometry 정보가 그대로 유지되는 visual corruption 현상이 유발됩니다.
- **원인 2: Compressed -> Normal 레이아웃 전환 시 캐시 잔존**:
  - 프로젝트 오픈 직후 일시적으로 `visible_segment_count=436`에 해당하는 `isCompressedRestoreLayout` 압축 모드로 그리기 패킷이 빌드되었다가 곧 `visible 5` 상태인 normal layout으로 전환됩니다.
  - 하지만 `TimelineBoundaryHandleLayoutIdentity.key`를 활용한 명시적인 캐시 무효화가 `SubtitleFrameTrackView` 및 `TimelineMetalSurfaceView` 단에서 완전하게 적용되지 않아, compressed 모드의 촘촘하게 깨진 화살표/다이아몬드 버퍼가 무효화되지 않고 double-render되어 화면에 겹쳐서(duplicate stroke) 그려지는 상태로 잔존하게 됩니다.

defer:
- **최소 패치 후보 설계**:
  1. `SubtitleFrameTrackView.swift` 내부에서 `TimelineBoundaryHandleLayoutIdentity.key`를 호출하여 layout key를 계산하고, 이 키를 `TimelineRenderPacket.make` 및 `blockCache` 갱신 플래그에 주입하여 레이아웃 전환 시 캐시가 완전 무효화되도록 보강합니다.
  2. `TimelineMetalSurfaceView.swift` 내의 `StaticGeometrySignature`에 `TimelineBoundaryHandleLayoutIdentity.key`를 추가 멤버 변수로 바인딩하여, waveformLoadState 또는 Compressed 레이아웃 상태 변경 시 Metal static vertex buffer 가 확실히 rebuild 되도록 강제합니다.

덱스 확인 포인트:
- 프로젝트 오픈 직후 waveform 로딩 완료 시점에 `SubtitleFrameTrackView`가 layout 갱신 노티파이를 수신하여 화면을 다시 그리는지 디버그 콘솔 로그로 대조해야 합니다.
