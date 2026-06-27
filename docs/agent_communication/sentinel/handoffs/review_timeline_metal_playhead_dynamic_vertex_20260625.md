DEX_REVIEW_READY
역할: 한결
범위: P2/P4 TimelineMetalSurfaceView playhead dynamic vertex review
읽은 파일: [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift), [TimelineRenderPerformanceTuning.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TimelineRenderPerformanceTuning.swift)

결론:
플레이헤드 좌표를 매 draw마다 CPU에서 버텍스로 재구축하여 GPU 버퍼에 `memcpy`하는 오버헤드를 셰이더 Uniform 변환 방식으로 최적화하려는 안은, CPU 비용 절감에 유리하나 **(1) CPU의 `pixelAlignedRect` 픽셀 정렬 계약을 셰이더 MSL 내에 동등한 수준으로 재구현해야 하는 난이도**, **(2) `usesSwiftUISegmentPlayheadTailOverlay` 정책에 따른 플레이헤드 기하 소유권 가변성**, **(3) 다중 Uniform 바인딩 호출로 인한 Metal API 오버헤드 역전 리스크**를 통제해야 합니다. 성능 개선폭 대비 파이프라인 복잡성 증가 리스크가 크므로 신중한 접근이 필요합니다.

findings:
1. **pixelAlignedRect 계약의 영향**:
   - 현재 플레이헤드는 CPU 단계에서 `pixelAlignedRect(rect, scale: pixelScale)`을 거쳐 물리 픽셀 경계(Retina Grid)에 완벽히 정렬된 정점을 매번 갱신하여 렌더링함으로써, 플레이헤드 이동 중 수평선/도트의 가장자리가 스미어(Blur)되거나 흐려지는 현상을 근본적으로 차단하고 있습니다.
   - 셰이더 Uniform 변환을 쓸 경우, 단순히 `position.x += xOffset` 형태로 수평 평행이동만 가하면 GPU 래스터화 시 서브픽셀 정밀도로 인해 라인이 2px 두께로 뿌옇게 퍼지는 화질 저하가 발생합니다. 따라서 셰이더 MSL 내에서도 `pixelScale` 기반의 픽셀 정렬 반올림 수학식을 동등하게 적용해야만 화질 일관성이 유지됩니다.
2. **usesSwiftUISegmentPlayheadTailOverlay 정책의 가변성**:
   - 현재 이 정책이 `true`이면 Metal은 `playheadTail`(수직선)을 그리지 않고 오직 `playheadHead`(상단 삼각형/다이아몬드 기하)만 그립니다.
   - 플레이헤드 헤드 부분은 수직선처럼 단순 1차원 평행이동 외에 스케일이나 다각형 정점 구조를 셰이더에서 다뤄야 하므로, Uniform 모델링이 다소 복잡해질 수 있습니다.
3. **Pipeline Compatibility (파이프라인 호환성)**:
   - 셰이더에 `[[buffer(1)]]` Uniform 인자를 추가하게 되면 기존의 단순 버텍스 드로우 파이프라인 구조가 다변화됩니다. static geometry 드로우 콜과 playhead dynamic 드로우 콜의 Uniform 바인딩 상태가 나뉘어야 하므로, 오히려 `setVertexBuffer` 바인딩 API 호출 횟수가 늘어나 CPU `memcpy` 비용 절약분보다 Metal Command Encoder 바인딩 비용이 더 커지는 역효과가 발생할 위험이 있습니다.

defer (폐기 조건 - Reject Criteria):
- **성능 역전**: Uniform 버퍼 분리 및 다중 바인딩에 따른 메인 스레드 오버헤드가 기존의 단순 1회 `memcpy` 비용보다 크게 잡힐 경우 (Instruments 프로파일링 기반).
- **픽셀 화질 왜곡**: 플레이헤드 수평 이동 중 라인이 1px~2px 두께로 요동치거나 테두리에 흐림(Blur/Jitter) 현상이 픽셀 레벨 분석에서 발견되는 즉시 본 최적화 계획은 폐기되어야 합니다.

덱스 확인 포인트 (Must-run tests 제안 - 3개):
1. **Playhead Sharpness & Alignment Parity Test**: 줌인/줌아웃 상황에서 플레이헤드 세로선 및 헤드 외곽선이 1px의 흐려짐 없이 렌더링되는지 픽셀 단위 래스터 정렬 검증.
2. **Instruments Metal API Call Profiling**: Uniform 전환 전후의 Instruments Time Profiler 상 `setVertexBuffer` / `drawPrimitives` 호출에 따른 오버헤드 대조 검증.
3. **usesSwiftUISegmentPlayheadTailOverlay Switch Test**: 정책 플래그 토글 시, 플레이헤드 세로선 소유권이 SwiftUI와 Metal 간 충돌 없이 매끄럽게 인수인계되며 중복/누락 렌더링이 발생하지 않는지 검증.
