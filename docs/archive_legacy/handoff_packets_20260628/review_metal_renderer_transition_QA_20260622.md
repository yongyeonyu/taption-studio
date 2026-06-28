DEX_REVIEW_READY
역할: 서린
범위: Metal renderer transition implementation review
읽은 파일:
- (새로 구축되는 Metal 뼈대 레이어 설계 검토)

결론:
2D Metal Renderer로의 1차 전환(Skeleton/Feature Flag/Render Packet) 시, SwiftUI 대비 극도로 엄격한 메모리 정렬 및 GPU 라이프사이클 관리 실패로 인한 런타임 크래시 및 터치 좌표 불일치 오염(False-Confidence)을 미연에 방지하기 위한 핵심 검증 체크리스트 및 필수 테스트 설계를 제안함.

findings:
- **1) 런타임/하드웨어 Feature Flag 격리 결함 (False-Confidence 1순위)**
  - *위험*: Feature Flag(`usesMetalTimelineRenderer`)가 비활성화된 상태에서도 앱 기동 시 `MTLCreateSystemDefaultDevice()`나 Shader 라이브러리 로드가 강제되어 구형 기기(구형 iPad/시뮬레이터)에서 즉각 크래시를 유발할 우려가 있음.
  - *대응책*: Metal 하드웨어 자원(MTLDevice, CommandQueue) 및 PipelineState는 지연 평가(lazy initialization)하고, 기기 미지원 혹은 초기화 실패 시 즉시 기존 SwiftUI Canvas 렌더러로 자동 폴백(Fallback)하는 가드를 뼈대에 삽입해야 함.
- **2) CPU-GPU 메모리 데이터 정렬(Alignment) 및 락 유발**
  - *위험*: Swift 구조체 데이터를 Metal 셰이더로 넘길 때, 메모리 패딩(SIMD align/stride) 불일치로 데이터가 오염되거나 렌더 프레임마다 버퍼를 새로 생성하여 가비지 컬렉터(GC) 렉과 메모리 파편화를 유발함.
  - *대응책*: 링 버퍼(Ring Buffer) 또는 더블/트리플 버퍼링 패킷 구조를 사전에 정의하여 GPU가 이전 프레임을 그리는 동안 CPU가 다음 렌더 패킷을 병렬로 쓸 수 있게 세마포어(DispatchSemaphore) 동기화를 필수 적용해야 함.
- **3) 제스처 입력 라우팅 및 가로/세로 오프셋 드리프트**
  - *위험*: Metal 좌표계(NDC: -1 ~ 1)와 SwiftUI 제스처 포인트 간의 매핑 연산이 줌/스크롤 상태 변화 시 1프레임 미세하게 지연되거나 반올림 오차로 드리프트가 발생하여 터치 타겟(Arrow, Diamond) 탭 실패를 유발할 수 있음.
  - *대응책*: 투명한 제스처 수신 영역을 Metal 뷰 위에 1:1로 덮고, 스크롤/줌 매트릭스 계산을 CPU 쪽 InputRouter 단위 테스트에서 프레임 정확도로 사전 매핑 검증해야 함.
- **4) 백그라운드 진입 시 GPU 커맨드 서브밋 크래시**
  - *위험*: ScenePhase 또는 UIKit의 `willResignActiveNotification` 수신 시 `MTKView`가 백그라운드 격리 전 드로잉 커맨드를 제출하면 `GPUMemoryResourceException` 강제 크래시 발생 가능.
  - *대응책*: 백그라운드 전환 즉시 렌더링 루프를 중단(`isPaused = true`)하고 드로잉 커맨드 제출을 완전히 잠그는 라이프사이클 가드 설계가 스켈레톤 레벨에 포함되어야 함.

defer:
- Metal 셰이더 내 텍스트 다이내믹 렌더링(CATextLayer 외에 직접 SDF 등을 굽는 고난도 드로잉)은 안전을 위해 2단계 타임라인 안정성 입증 시점까지 구현을 완전히 보류(defer)하고, 1단계에서는 기존 텍스트 레이아웃 오버레이 방식을 차용할 것을 권장.

덱스 확인 포인트:
- **Metal 스켈레톤 필수 테스트**:
  - `testMetalInitializationGracefullyFallsBackToCanvasOnUnsupportedDevices`: MTLDevice 생성 실패 모의 객체 주입 시 Canvas 렌더러 복구 여부 검증.
  - `testInputRouterCoordinateTranslationParity`: 스크롤 오프셋 X와 줌 비율 S가 가변적인 상황에서 `NDC` 변환 점과 SwiftUI 좌표 점의 양방향 일치성 검증.
  - `testRenderPacketAllocationReusesConstantBuffers`: 지속적 프레임 드로우 중 Heap 메모리 할당 횟수가 0인지 프로파일러 계측 검증.
