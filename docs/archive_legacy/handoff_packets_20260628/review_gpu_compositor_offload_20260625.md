DEX_REVIEW_READY
역할: 한결
범위: GPU compositor offload patch review
읽은 파일:
- [LightweightVideoPlayerView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/LightweightVideoPlayerView.swift)
- [SegmentTimelineChromeStyleResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift)
- [SegmentTimelineBlockView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView.swift)

결론:
1. `updateUIView`에서의 코덱 등록 제거는 **Adopt (채택 권장)**.
2. `AVPlayerLayer` compositor 플래그 고정(pinning)은 **Hold (유지 필수)**.
3. `SubtitleSegmentTrackCanvasLayer`에서 `Canvas(rendersAsynchronously: true)` 전환은 **Hold (보류 권장)**.

findings:
1. **Removing Codec Registration from updateUIView**:
   - `VideoPlaybackCodecRegistration.registerSupplementalDecodersForPlayback()`은 글로벌 디코더 등록 로직으로 1회 실행이면 충분합니다.
   - SwiftUI 뷰 리프레시마다 호출되는 `updateUIView` 내 등록 호출은 메인 스레드에 무의미한 부하를 주므로 제거해도 무방합니다. (단, `makeUIView`나 앱 최초 진입부에서의 1회 보장을 전제로 채택 가능)
2. **Pinning AVPlayerLayer Compositor Flags**:
   - `drawsAsynchronously = true` 및 `needsDisplayOnBoundsChange = false` 플래그는 비디오 재생 중 레이아웃 경계 변경 시 강제 렌더 틱 및 메인 스레드 동기화 대기를 방지하는 최적화 고정 장치입니다.
   - 이를 임의 변경하거나 해제하면 ProMotion 기기에서 기기 회전(Aspect aspect 변경) 시 화면 찢어짐이나 스터터(Frame drop)가 즉시 재현되어 재생 반응성을 깨뜨립니다.
3. **Canvas(rendersAsynchronously: true) switching**:
   - SwiftUI `Canvas`의 비동기 렌더링(`rendersAsynchronously: true`)은 드로잉 오프스크린 버퍼 준비를 백그라운드로 넘겨 메인 스레드 부담을 덜어줍니다.
   - 그러나 이 방식은 빠른 스크롤/드래그 동작 중에 SwiftUI 레이아웃 프레임과 캔버스 버퍼 공급 간 불일치를 유발하여, 자막 테두리가 일시적으로 번지거나 흐려지는 **01.00.15 blur-free chrome 정밀도 계약을 저해할 리스크**가 있습니다.
   - 또한, 픽셀 얼라인먼트 렌더러가 미세하게 어긋나면서 가이드선 튐 혹은 텍스트가 번지는 시각적 결함으로 이어질 수 있습니다.

defer:
- `Canvas(rendersAsynchronously: true)` 전환은 120Hz ProMotion 기기 실기기 환경에서 스크롤 시 흐림/잔상 현상이 발생하는지 픽셀 단위 렌더 검증이 완료될 때까지 **보류(Defer)**할 것을 권장합니다.

덱스 확인 포인트:
1. `LightweightVideoPlayerView`의 `makeUIView`에서 디코더 등록이 누락되지 않음을 보장하는 코드 라인 확인.
2. `SubtitleSegmentTrackCanvasLayer` 비동기 그리기 시 테두리 번짐(Blur)에 대한 실기기 iPad 슬라이딩 드래그 시각 정합성 확보 여부.
