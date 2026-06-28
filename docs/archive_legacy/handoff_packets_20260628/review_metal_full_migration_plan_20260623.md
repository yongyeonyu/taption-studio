# DEX_REVIEW_READY

역할: 한결 (Architecture/Rollback/State Ownership)
범위: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md) Metal Full Migration Plan (Phase 1~8)
읽은 파일:
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [TimelineRenderPacket.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderPacket.swift)
- [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)
- [SubtitleFrameTrackView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift)
- [TimelineInputRouter.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputRouter.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
`optimize.md`에 정의된 2D Metal Renderer 전환 스펙과 기존 스켈레톤 인프라([TimelineRenderPacket](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderPacket.swift), [TimelineMetalSurfaceView](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift))를 분석한 결과, SwiftUI 뷰 무효화 병목을 차단하고 120Hz ProMotion 렌더러 마이그레이션을 안전하게 종결하기 위한 기술적 타당성은 **매우 확보되어 있습니다.**
단, Metal 셰이더와 UIKit 오버레이의 독립 구동에 따른 레이아웃 비동기화 및 백그라운드 GPU TDR 크래시 위험이 있으므로, 즉각적인 SwiftUI 폴백 복구 게이트를 선제 정의하고 실기기 프로파일링 기반의 4대 합격 기준(Quality Gates) 충족 시에만 default backend 스위칭을 단행해야 합니다.

---

## Findings (분석 결과)

### 1. 3대 아키텍처 위험 요인 (Architecture Risks)

1. **상태 지연 및 레이아웃 지터 (State Latency & Layout Jitter)**
   - SwiftUI 뷰 트리 외곽에서 Metal 뷰와 UIKit Input Overlay가 독자적인 스레딩 루프로 구동되면서, 뷰모델의 자막 모델(`subtitles`) 변화와 Metal이 버퍼로 전달받는 [TimelineRenderPacket](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderPacket.swift) 데이터 간의 1프레임 단위의 일시적 불일치(Staleness) 위험이 있습니다.
   - 줌인/아웃, 스크롤, 디바이스 회전 시 SwiftUI 프레임워크가 뷰포트 크기를 재배치하는 주기와 Metal View가 NDC(정규화 좌표)를 재계산하여 Vertex Buffer를 그리는 주기가 어긋날 때 미세한 화면 지터링(Visual Jitter)이 트리거될 수 있습니다.
2. **앱 백그라운드 전환 시 GPU TDR 크래시 (TDR / Timeout Detection and Recovery)**
   - iOS 환경에서는 앱이 백그라운드로 전이된 상태에서 Metal 커맨드 버퍼(`MTLCommandBuffer`) 제출 및 `draw` 호출이 발생하면 보안 정책에 의해 OS 커널단에서 앱을 즉시 강제 종료(GPU Crash)시킵니다.
   - [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift) 내부의 `Coordinator`가 트리플 링 버퍼링 세마포어(`inflightSemaphore`)를 유지하고 있는 동안, 백그라운드 상태 진입 이벤트가 세마포어 대기 락과 교착 상태(Deadlock)를 유발하거나 렌더 스레드 정지가 누락되어 크래시를 야기할 가능성이 있습니다.
3. **UIKit 터치 가로채기로 인한 SwiftUI 포커스 데드락 (Gesture Interference & Focus Trap)**
   - [TimelineInputOverlayView](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputOverlayView.swift)(투명 UIKit 레이어)가 터치 및 Pencil 이벤트를 독점적으로 가로채면, 자막 텍스트 편집 모드 진입을 위해 `TextView` 내부의 터치 포인트를 직접 찾아가야 하는 SwiftUI의 기본 hit-testing 흐름이 오염됩니다.
   - 키보드가 띄워진 상태에서 첫 번째 터치 응답자(`firstResponder`)의 해제(blur) 및 다른 자막으로의 포커스 전이 시, UIKit Overlay의 `hitTest` 오버라이드가 SwiftUI 내부 상태 머신과 충돌하여 에디터 락이 풀리지 않는 먹통(Focus Trap) 레이스 조건이 존재합니다.

### 2. 롤백 게이트 (Rollback Gates)
마이그레이션 작업 중 기능 고장 또는 크래시 발생 시 즉시 이전의 안전한 레거시 코드로 되돌릴 수 있는 **런타임 복구 경계선**을 보존합니다.

1. **`AISS_TIMELINE_RENDER_BACKEND` 환경변수 & Graceful Degrade 폴백**
   - [TimelineRenderSurfaceView](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineRenderSurfaceView.swift)의 `resolveBackend` 로직을 통해 런타임에 `.swiftui`, `.layer`, `.metal`을 자유롭게 스위칭할 수 있도록 코드를 격리 유지합니다.
   - `MTLDevice` 획득 에러 또는 셰이더 컴파일 실패 감지 시 UI 멈춤 없이 즉각 `.swiftui` 레거시 백엔드로 자동 복구되는 Graceful Degrade 메커니즘을 default로 제공합니다.
2. **`AISS_TIMELINE_UIKIT_INPUT_OVERLAY` 기능 격리**
   - UIKit 오버레이 및 [TimelineInputRouter](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineInputRouter.swift)를 통한 제스처 감지는 기본 production 모드에서 비활성화(기본값 false)하고 진단 모드에서만 사용합니다.
   - 터치 제스처로 인한 UI/UX 교란 감지 시 즉각 환경변수를 제거하여 기존 SwiftUI 제스처 레코더(GestureManager) 경로로 100% 롤백될 수 있도록 설계합니다.
3. **`AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW` 모델-커밋 분리 롤백**
   - 드래그 중 `subtitles`를 변경하지 않는 렌더 전용 프리뷰 동작([ContentViewModelSubtitleDragPreviewTests](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/UX/ContentViewModelSubtitleDragPreviewTests.swift))의 오작동 및 팝업 정합성 문제 발생 시, 모델을 즉각 갱신하던 이전의 동기화 코드로 전환할 수 있는 분기 스위치를 viewModel 내에 유지합니다.

### 3. 기본 백엔드 전환 기준 (Default Switch Criteria)
타임라인의 기본 드로잉 백엔드를 `.swiftui`에서 `.metal`로 최종 전환 및 배포하기 위해 반드시 만족해야 하는 4대 합격 기준입니다.

1. **정량적 성능 지표 (Performance Invariant)**
   - ProMotion 120Hz iPad(실기기) 60초 재생 시 `timeline_playback_render_frame_drop` 에 로깅되는 총 누적 `missed_frames` 수가 SwiftUI 백엔드 대비 **70% 이상 대폭 절감**될 것.
   - steady-state 재생 중 평균 CPU 점유율(`process_cpu_percent`)이 기존 대비 **15% 이상 개선**될 것.
   - 스크러빙/드래그 시의 p95 `frame_drop_ms`가 1프레임 렌더 타임인 **8.33ms (120Hz)** 이내로 유지될 것.
2. **정성적 시각 일치성 (Visual Parity)**
   - SwiftUI 렌더러와 Metal 렌더러로 그린 기하 요소(자막 세그먼트 border 두께, 갭 점선 스타일, 다이아몬드 핸들의 픽셀 좌표, 가이드라인 등)가 1픽셀의 외관 차이도 없이 동일하게 매핑될 것 (Snapshot Test 100% 일치).
3. **동작 정합성 및 터치 반응성 (Interaction Parity)**
   - Apple Pencil 팁의 첫 contact 시 인식 지연(Hitch)이 발생하지 않을 것.
   - 10Hz~120Hz 주사의 스크러빙 중 플레이헤드가 센터에 잠긴 상태(Playhead Center-lock)에서 Waveform과 자막 세그먼트 간의 싱크 어긋남(Drift)이 없을 것.
   - 덮치기(Overwrite) 제스처 수행 시 Proposal 팝업이 터치 해제 프레임에서 즉시 노출될 것.
4. **생명주기 안정성 (Lifecycle Invariant)**
   - 앱이 Background로 진입했다가 Foreground로 복귀하는 과정을 20회 연속 수행해도 GPU 크래시(TDR) 또는 메모리 leak(RSS 상승 추세)이 발생하지 않을 것.

---

## Defer (보류 및 향후 과제)
- **Ruler Label Metal 렌더러 통합**: CPU 오버헤드와 Vertex capacity 관리의 안전성을 위해 V1 릴리즈에서는 자막 텍스트와 자로 잰 레이블(Ruler Labels) 텍스트 렌더링은 SwiftUI Overlay단에 잔존시키고, 이후 V2 로드맵에서 Metal Texture-Atlasing을 통한 GPU 직접 드로잉으로 전환합니다.

---

## 덱스 확인 포인트 (DEX_REVIEW_POINT)
1. **App Lifecycle Observer 연동성 검사**: `TimelineMetalSurfaceView.Coordinator`가 `UIApplication.didEnterBackgroundNotification` 수신 시점에 렌더 파이프라인 정지 플래그(`appActive = false`)를 확실하게 세팅하고, `commandBuffer.commit()` 동작이 완전히 settle된 후에 백그라운드로 넘어가는지 sync synchronization 코드의 안전성을 검토할지 여부.
2. **트리플 버퍼링 동적 Capacity**: 자막 개수 및 primitives의 대용량화에 대비해 vertexBuffer 크기를 `roundedBufferCapacity`로 동적 할당할 때 발생할 수 있는 메모리 fragmentation 위험을 막기 위해, 최댓값 캡(e.g., 65,536 vertices)을 두고 정적으로 버퍼를 바인딩할지 여부 결정.
