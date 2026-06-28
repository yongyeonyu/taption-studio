DEX_REVIEW_READY
역할: 한결
범위: yellow-circled timeline chrome blur regression; lesson/code search only
읽은 파일:
- [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)
- [TimelineRenderPacket.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderPacket.swift)
- [docs/planning_queue/lesson_n_learned.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/lesson_n_learned.md)

결론:
선택된 세그먼트 테두리, 자막 텍스트 배경, 플레이헤드 라인 및 자막 경계 핸들 영역이 다시 흐릿하게 번져 보이는 현상의 원인은 **(1) MTKView layer.contentsScale 누락으로 인한 Compositor 이중 스케일링**과 **(2) 얇은 선(1.0~2.3pt) 렌더링 시 픽셀 정렬 가이드라인(중심선 정렬 및 두께 고정) 미준수**에 있습니다.

findings:
1. **Compositor 이중 스케일링 (Scale Mismatch)**
   * **원인**: `TimelineMetalSurfaceView.swift` 내의 `MTKView` 생성 및 갱신 시 `autoResizeDrawable = false` 상태에서 `view.drawableSize`만 수동 계산하여 설정하고 있으나, 정작 `view.contentScaleFactor`나 backing layer인 `CAMetalLayer.contentsScale`을 스크린 스케일로 동기화하는 코드가 누락되었습니다.
   * **영향**: 뷰의 contentsScale이 기본값 `1.0`으로 유지되어, Metal이 렌더링한 고해상도(2x/3x) 드로어블 버퍼가 OS compositor 단에서 1x 크기로 강제 축소(downscale)된 뒤 Retina 화면 출력을 위해 다시 2x/3x로 업스케일(upscale)되면서 전체 타임라인 그래픽과 텍스트 영역이 미세하게 뭉개지고 흐려집니다.

2. **선명도 최적화 레슨 불일치 (Thin Line Alignment)**
   * **과거 Lesson**: `docs/planning_queue/lesson_n_learned.md:L17-L19`에 명시된 바와 같이, 얇은 선/스트로크는 두께를 보존한 채 중심을 픽셀 그리드에 맞춰야 하고 넓은 fill 영역만 에지를 맞춰야 합니다.
   * **현재 코드 구현 문제**:
     - `TimelineMetalSurfaceView.swift:L811`의 `pixelAlignedRange`는 선 두께가 `1.51 / scale`을 초과할 경우 `else` 분기로 진입하여 시작 좌표(`lower`)와 끝 좌표(`upper`)를 독립적으로 반올림(`pixelAlignedValue`)합니다.
     - 3x 기기(scale = 3.0)에서 1.0pt 선 두께는 `1.0 > 0.503`이므로 `else` 분기를 타게 되어, 스크롤 좌표에 따라 물리 두께가 2픽셀과 3픽셀 사이를 불규칙하게 진동하며 번지는 현상이 발생합니다.
     - `appendStrokeVertices`에서 세그먼트의 4면 테두리를 각각 개별 CGRect 사각형으로 쪼갠 뒤 `appendRectVertices` -> `pixelAlignedRect`를 연쇄 호출함으로써 스트로크 두께와 중심선 정렬 기준이 깨지게 되었습니다.

저위험 해결 제안 (Low-Risk Fix):
1. **contentsScale 정합성 보강**:
   - `TimelineMetalSurfaceView.swift` 의 `makeUIView` 및 `updateUIView` (또는 `configureDrawableSize` 내부)에서 `view.contentScaleFactor = scale` 또는 `view.layer.contentsScale = scale`을 강제 설정하여 Compositor 레벨의 스위프트 스케일링을 차단합니다.
2. **스트로크 전용 정렬 분기 추가**:
   - `appendStrokeVertices` 및 `playheadLine`과 같이 얇은 선을 그릴 때는 `pixelAlignedRect` 대신 중심 좌표를 반올림한 뒤 물리 픽셀 두께(`round(lineWidth * scale) / scale`)를 좌우/상하로 오프셋하는 얇은 선 전용 픽셀 정렬 헬퍼를 사용하도록 분리합니다.

defer: none

덱스 확인 포인트:
- MTKView가 window에 붙지 않은 상태(`view.window == nil`)에서 `UIScreen.main.scale`로 contentScaleFactor를 안전하게 바인딩할 수 있도록 예외 처리를 유지하는 것이 안전합니다.
