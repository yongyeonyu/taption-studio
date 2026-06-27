DEX_REVIEW_READY
역할: 한결
범위: TimelineMetalSurfaceView P2 drawable/cadence only
읽은 파일: [TimelineMetalSurfaceView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineMetalSurfaceView.swift)

결론:
동일한 렌더 패킷과 크기 조건 하에서 불필요한 drawable 획득 및 command buffer commit을 차단하기 위해 `FullRenderSignature` 캐싱을 통한 `draw(in:)` 조기 리턴(Early Exit) 구조를 설계했습니다. playhead가 정지해 있거나 scrubbing/move 이벤트가 없는 정적 상태에서 CPU/GPU 오버헤드와 drawable 자원 획득 대기 지연(stutter)을 근본적으로 제거할 수 있습니다.

findings:
1. **현재 구조의 오버헤드**:
   - 현재 `draw(in view: MTKView)`는 view가 draw 요청을 받을 때마다 무조건 진입하여 `view.currentDrawable`과 `view.currentRenderPassDescriptor`를 획득합니다.
   - 렌더 패킷(`TimelineRenderPacket`)의 데이터가 직전 렌더링 프레임과 100% 동일(정적 기하 + playhead 위치 일치)하더라도 비싼 drawable acquisition API 호출과 command buffer commit이 매번 실행됩니다.
2. **Full Render Signature 캐싱 후보**:
   - `StaticGeometrySignature`에 더해 playhead의 viewportX, playhead rect count 및 가시성 정보를 포함하는 `FullRenderSignature: Equatable`을 Coordinator 내부에 정의합니다.
   - `draw(in:)` 함수 도입부에서 이 signature를 생성하여 `lastRenderSignature`와 비교하고, 일치할 경우 drawable을 획득하기 전에 즉시 조기 리턴(log skip "redundant_signature")하는 구조가 적절합니다.
3. **세마포어 가용성**:
   - 조기 리턴은 `inflightSemaphore.wait(timeout: .now())`를 수행하기 전에 완료되므로 세마포어 상태를 교란하거나 데드락을 유발하지 않는 최상단에서 리턴을 수행해야 합니다.

defer (False-Confidence Risk):
1. **System-triggered forced redraw 누락 리스크**:
   - OS나 UIKit/MetalKit 내부에서 layer invalidation 또는 window 재연결 시 강제로 draw를 호출하는 경우가 있습니다. 데이터 시그니처만 믿고 그리기 자체를 skip하면 화면이 깜빡이거나 빈 상태로 유지될 수 있습니다. 이를 방지하기 위해 `forceRedrawNextFrame` 같은 플래그나 view lifecycle(enter foreground, layoutSubviews 등) 직후 1회 렌더 강제 로직이 동반되어야 합니다.
2. **App Lifecycle 복귀 시 Layer 무효화**:
   - 백그라운드에 진입했다 복귀 시 CAMetalLayer의 drawable 상태가 초기화될 수 있어 이때 Signature 일치를 이유로 렌더링을 건너뛰면 검은 화면이 발생할 수 있으므로, lifecycle observer 콜백 시 signature 캐시를 nil로 초기화해야 합니다.

덱스 확인 포인트 (Must-run tests 제안 - 5개 이하):
1. **정적 화면에서의 자원 고정 테스트**: 플레이헤드와 offset이 정지된 상태에서 draw skip count가 증가하고 commit count는 0으로 묶이는지 확인.
2. **뷰 리사이즈 및 기기 회전(Landscape/Portrait) 시 갱신 테스트**: 뷰 크기 변동 시 signature 불일치로 누락 없이 렌더링되는지 확인.
3. **백그라운드 복귀 후 검은 화면 복구 테스트**: background -> foreground 복귀 시 1회 강제 그리기(Force Draw) 동작 확인.
4. **플레이헤드 재생(Cadence) 및 프레임 스킵 없음 확인**: 60Hz/120Hz 재생 중 매 프레임 signature 불일치로 그리기와 commit이 끊김 없이 이루어지는지 검증.
5. **세마포어 누수 방지 테스트**: 대량의 skip 프레임 발생 직후 정상 렌더링 시 데드락이나 semaphore timeout skip(inflight_limit)이 발생하지 않는지 검증.
