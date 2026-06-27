DEX_REVIEW_READY
역할: 한결 (Architecture & State Ownership Auditor)
범위: TimelineMetalSurfaceView P2/P4 next-candidate audit only
읽은 파일:
- `file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift`

결론:
기존 기각(rejected)된 scheduleDraw, static drawable skip, displayScale caching, playhead shader/uniform 후보의 한계와 중복을 피하면서, 안전하게 Metal 타임라인의 CPU 및 메모리 오버헤드를 낮출 수 있는 신규 P2/P4 최적화 후보 2건을 제안합니다.

---

### [신규 P2/P4 후보 1] Static Vertex Append Loop Pointer 최적화 (P4)

#### 1. 대상 Owner 함수
- `TimelineMetalSurfaceView.Coordinator.replaceStaticVertices(for:size:pixelScale:in:)` (lines 585-656)
- `TimelineMetalSurfaceView.Coordinator.appendRectVertices(rect:color:width:height:pixelScale:to:)` (lines 710-730)

#### 2. 제안 배경 및 동작
- 현재 `replaceStaticVertices`에서는 static geometry의 vertex 버퍼를 만들 때 `vertices.removeAll(keepingCapacity: true)`를 수행한 뒤, 자막 segment 및 primitives 수에 따라 루프를 돌며 `vertices.append(TimelineMetalVertex(...))`를 사각형 1개당 6번씩 수행합니다.
- 비록 상단에서 `reserveCapacity`를 해주고 있으나, Swift Array의 `append` 호출은 루프 내부에서 매번 array bounds checking 및 value-type copy 오버헤드를 동반합니다.
- **최적화 방안**: Array의 Pointer를 직접 꺼내거나 (`withUnsafeMutableBufferPointer`), `UnsafeMutablePointer<TimelineMetalVertex>`를 직접 할당하여 C-style raw pointer offset 쓰기(`pointer.pointee = ...`) 방식으로 append 루프의 Swift bounds check 오버헤드를 우회합니다.

#### 3. 기존 기각(Rejected) 후보와의 차이점
- `playhead shader/uniform` 기각은 playhead geometry를 shader uniforms로 처리하기 위한 Uniform binding cost 및 pixel-aligned rendering logic 재구현 복잡성 때문이었습니다.
- 본 제안은 Metal GPU 렌더링 파이프라인이나 Shader를 전혀 건드리지 않고, 오직 CPU side에서 6,000~10,000개의 vertex array를 구성하는 Swift 메모리 쓰기 성능만 raw pointer로 가속하므로 **인터랙션이나 화면 렌더링에 미치는 side-effect/regression 위험이 거의 0에 수렴**합니다.

---

### [신규 P2/P4 후보 2] Viewport-Independent Background Grid Vertex Cache 분리 (P2/P4)

#### 1. 대상 Owner 함수
- `TimelineMetalSurfaceView.Coordinator.updateStaticVertexBufferIfNeeded(for:size:pixelScale:device:)` (lines 310-333)

#### 2. 제안 배경 및 동작
- 현재 타임라인 스크롤(`contentOffsetX` 변경)이 발생할 때마다 `staticGeometrySignature`가 무효화(invalidation)되어 매 프레임 `replaceStaticVertices`가 호출되어 전체 static geometry vertex buffer를 재생성합니다.
- 그러나 `packet.rectPrimitives` 중 상당수(예: 자막 트랙의 뒷배경 grid lines, VAD base floor, 시간 격자선 등)는 contentOffset의 변동과 무관하게 디바이스 가로/세로 bounds 크기에만 종속적인 **Viewport-Independent Decoration** 레이어입니다.
- **최적화 방안**: staticGeometrySignature 비교 대상을 contentOffset 종속 자막 segment 레이어와, Viewport-Independent 격자선 레이어로 이원화합니다. contentOffset 변경 시 격자선 vertex buffer는 재생성을 건너뛰고, draw 틱 인코더(`draw(in:)`)에서 multiple vertex buffers(index 0: segments, index 1: background grid)를 바인딩하여 렌더링하도록 분리합니다.

#### 3. 기존 기각(Rejected) 후보와의 차이점
- `static-only drawable skip` 기각은 presentation 틱에 자막의 위치 변화가 없을 때 draw 틱 자체를 생략(skip)하려다 화면 갱신 유실(stale frame)을 낸 리스크 때문이었습니다.
- 본 제안은 draw 틱 자체는 정상적으로 수행하되, 매 프레임 contentOffset 스크롤 틱에 의해 무효화되는 **Vertex 버퍼 재생성(rebuild) 연산에서 viewport-independent layer를 캐시 분리**하여 CPU 연산량(Memory Copy & allocation churn)을 근본적으로 절약하는 기법입니다.

---

### [필요한 검증 게이트 (Metric Gate)]
- **P4 Bounds Check 우회 게이트**:
  - `TimelineRenderPacketTests`를 포함한 Focused Unit Test 통과.
  - build 70 11-inch/13-inch playback metric에서 CPU p95% `58.7ms` 기준 regressed(악화)되지 않고 `58.0ms` 이하로 유지(혹은 p99 spike 감소)되는지 확인.
- **P2 Cache 분리 게이트**:
  - 타임라인 드래그/스크롤 시 `staticGeometryRebuildCount` 메트릭이 기존 스크롤 프레임당 `+1`씩 증가하던 것에서 `0` 증가(rebuild 생략 증명)로 유지되는지 `AutomationLogger`의 `timeline_metal_frame_trace` 로그 필드 검증.
