DEX_REVIEW_READY
역할: 서린
범위: P2/P4 TimelineMetalSurfaceView scheduleDraw 후보
읽은 파일: [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)

결론:
`delay == 0 && Thread.isMainThread`일 때 `DispatchQueue.main.async` 예약 단계를 건너뛰고 동기식 즉시 그리기(`draw()`)를 실행하는 최적화 안은, 프레임 지연을 줄일 수 있으나 **(1) SwiftUI 레이아웃/렌더 파이프라인 도중 재진입(Reentrancy) 유발**, **(2) 드래그/재생 시 드로우 홉(Coalescing) 무력화로 인한 과도한 렌더링 루프**, **(3) 초기 뷰 마운트 시 `currentDrawable` 미준비로 인한 프레임 드롭** 등 심각한 기능적/성능적 회귀(False-Confidence) 위험성을 내포하고 있습니다. 따라서 이 최적화 도입은 극히 위험하며 비동기 런루프 틱 예약을 유지하는 것이 안전합니다.

findings:
1. **SwiftUI Update Reentrancy (재진입성 오류)**:
   - `updateUIView`는 SwiftUI 레이아웃/바디 평가 스텝 중 호출됩니다. 이 컨텍스트에서 동기적으로 `view.draw()`를 직접 쳐서 화면을 그리면, 렌더링 파이프라인 동작 도중 SwiftUI 상태가 예기치 않게 변경되거나 메인 런루프 레이아웃 세션과 렌더러 파이프라인 세션이 꼬여 **"Modifying state during view update, this will cause undefined behavior"** 경고 및 크래시가 유발될 수 있습니다.
2. **Coalescing(합산) 장치 무력화**:
   - 기존의 `DispatchQueue.main.async` 예약 구조는 동일 런루프 틱 내에 들어오는 다수의 `requestDraw` 호출들을 `pendingDrawWorkItem?.cancel()`을 통해 단 1회로 coalescing합니다.
   - 만약 즉시 동기 그리기를 수행하면, 제스처나 바인딩 업데이트 주기 동안 발생하는 미세 수정을 모두 개별 `draw()`로 직렬 실행하여 렌더 패킷 커밋 횟수가 급증하고 메인 스레드 병목을 초래합니다.
3. **MTKView Drawable Readiness (드로어블 할당 타이밍 미준수)**:
   - SwiftUI 뷰 마운트 직후 혹은 레이아웃 프레임 결정 직후에는 아직 `CAMetalLayer` 내부에서 drawable 텍스처 백버퍼가 확보되지 않았을 수 있습니다. 동기식 즉시 그리기 호출 시 `view.currentDrawable`이 `nil`을 반환하여 결국 `missing_drawable` 스킵 처리되고 다시 drawing 예약을 잡아야 하므로 오버헤드만 가중됩니다.

defer:
- **구조적 결론**: 메인 런루프의 다음 틱으로 drawing 예약을 미루는 지연 예약 구조(`main.async`)는 단순히 지연을 발생시키는 것이 아니라, 렌더 홉 합산(Coalescing)과 UIKit/CoreAnimation 레이아웃 동기화를 보장하는 안전장치입니다. 이를 동기식으로 무조건 전환하는 것은 부적절합니다.

덱스 확인 포인트 (Must-run tests 제안 - 4개):
1. **SwiftUI State Reentrancy Detection Test**: 제스처 입력 및 플레이헤드 재생 시작 시 콘솔에 State Update Warning이 발생하는지 탐지.
2. **Coalescing Efficiency QA Gate**: 타임라인 드래그 중 `drawRequestCount` 대비 실제 커밋된 프레임 비율(`commandBufferCommitCount`)이 동기 렌더링 도입 시 비이상적으로 치솟는지 검증.
3. **Null Drawable Skip Recovery Test**: 초기 마운트 시 drawable 획득 실패(`missing_drawable`) 상황에서 동기식 스킵 이후 지연 retry가 유실 없이 작동하는지 체크.
4. **120Hz Frame Dropping & Thread Contention Test**: Instruments의 System Trace를 사용해 제스처 입력 스레드와 Metal 그리기 호출 간의 CPU/GPU 자원 경쟁 및 Frame Hitch 비율 측정 검증.
