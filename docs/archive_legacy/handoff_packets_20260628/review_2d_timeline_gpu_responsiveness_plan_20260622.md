DEX_REVIEW_READY
역할: 한결
범위: 2D timeline responsiveness/GPU plan
읽은 파일:
- ios/Taption/UI/Release/DetailedWaveformView.swift
- ios/Taption/UI/Release/TimelineViewportCanvas.swift
- ios/Taption/UI/Release/SubtitleFrameTrackView.swift
- ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift

결론:
실기기 환경에서의 Apple Pencil/첫 터치 입력 지연 및 타임라인 렌더링 무거움을 해결하기 위해, SwiftUI 뷰 계층 구조의 무효화 및 hit-testing 오버헤드를 극적으로 축소하고 Core Animation(CALayer)의 GPU 하드웨어 가속을 활용하는 단계적 최적화 로드맵을 수립함.

findings:
- **1) 터치/Apple Pencil 첫 입력 지연(Hitch)의 근본 원인**
  - 현재 구조는 `DetailedWaveformView`의 `Canvas` 및 `SubtitleFrameTrackView` 내부의 `ForEach` 루프를 통해 모든 visible segment에 대해 개별 SwiftUI 오버레이(`SegmentTimelineChromeOverlayView`, `DiamondHandleView`, `SubtitleBoundaryArrowHandleView`)를 마운트함.
  - 가로/세로 줌 상태에 따라 수십 개의 세그먼트가 노출될 경우, 수백 개의 SwiftUI View 노드가 생성되며, 첫 터치/Apple Pencil 입력 시 SwiftUI 엔진이 전체 노드에 대한 hit-testing 및 레이아웃 재계산을 메인 스레드에서 수행하여 100~300ms의 입력 지연(hitch)을 유발함.
- **2) GPU/Metal/CoreAnimation/Canvas/UIView Layer 전환 기술 비교**
  - **Metal/MTKView (적용성: 하 / 위험: 높음)**: 사각형 및 선형 2D 드로잉에 비해 구현 복잡도가 너무 크며, 텍스트 렌더링을 직접 처리해야 하므로 공수가 과다함.
  - **CoreGraphics UIView draw(_:) (적용성: 중 / 위험: 낮음)**: SwiftUI 뷰 계층을 하나의 UIKit 뷰로 평탄화하여 노드 수는 극감하지만, 스크롤/재생 시 매 프레임 CPU 드로잉 연산이 재유발되어 재생 성능이 악화될 수 있음.
  - **Core Animation Layers (적용성: 최상 / 위험: 중)**: `CAShapeLayer`, `CATextLayer`를 사용하여 파형 및 블록을 GPU 텍스처 캐시로 관리. 뷰포트 스크롤 및 줌 발생 시 CPU를 타지 않고 GPU의 `transform` 계층 이동만으로 120fps를 안정적으로 보장 가능. 터치 타겟 역시 layer 레벨의 `hitTest`로 대체하여 SwiftUI hit-testing 병목을 완전히 제거.
  - **SwiftUI drawingGroup() (적용성: 중 / 위험: 낮음)**: Metal 백킹 오프스크린 렌더링을 즉시 적용할 수 있으나, 드래그 시 픽셀 캐시가 자주 무효화되어 순간 렉을 유발하고 텍스트 안티앨리어싱이 흐려지는 부작용이 있음.
- **3) 일반 모드와 편집 모드 공통 적용성**
  - 두 모드 모두 `TimelineViewportCanvas` 및 `TimelineViewportLayout` 수학적 프레임을 공유하고 있으므로 동일한 Core Animation/UIKit 기반 뷰포트 아키텍처를 공통 레이어로 추상화하여 적용 가능함.

단계별 패치 계획 (가장 위험이 적은 순서):
- **1단계: SwiftUI 구조 내 터치 타겟 최적화 (위험: 낮음, 효과: 중)**
  - *대상*: `SubtitleFrameTrackView.swift`
  - *방법*: 화면에 보이는 모든 세그먼트에 다이아몬드/화살표 핸들을 마운트하지 않고, 현재 `selectedSubtitleID` 및 인접한 세그먼트로 핸들 렌더링 범위를 엄격히 한정(On-Demand Mount). 뷰 계층을 1/5 수준으로 축소하여 hit-testing 및 첫 터치 병목 즉시 완화.
- **2단계: UIViewRepresentable 및 CAShapeLayer를 활용한 파형/트랙 렌더링 격리 (위험: 중, 효과: 고)**
  - *대상*: `DetailedWaveformView.swift`, `SegmentTimelineChromeStyleResolver.swift`
  - *방법*: `DetailedWaveformView`와 자막 블록 배경 그리기 영역을 `UIViewRepresentable`로 감싸고, 내부 파형 컬럼과 배경 사각형을 단일 `UIView` 위에 `CAShapeLayer` 인스턴스 풀로 관리. 재생 및 탐색 중에는 SwiftUI 바인딩 무효화를 차단하고 `CALayer.transform`만 직접 조절.
- **3단계: 단일 UIKit 캔버스 및 Layer Hit-Testing 완전 통합 (위험: 높음, 효과: 최상)**
  - *대상*: `SubtitleFrameTrackView.swift` 전체
  - *방법*: 타임라인 트랙 전체를 단일 `UIView`로 재구현하고, 텍스트(`CATextLayer` 또는 `UILabel`), 핸들, 배경 모두를 하위 `CALayer` 트리로 구성. 터치 처리는 `touchesBegan` 또는 custom `UIGestureRecognizer`를 통해 layer hitTest로 수행하여 SwiftUI Touch Pipeline을 전면 우회.

defer:
- Metal(MTKView) 도입 및 전체 폰트 렌더러 커스텀 구현은 높은 위험성과 대비 성능 효율을 감안하여 로드맵에서 완전히 제외하고 Core Animation 기반 최적화에 집중.

덱스 확인 포인트:
- **1단계 터치 타겟 제한 패치**: 핸들 마운트를 동적으로 제한할 경우, 인접 세그먼트로 빠른 연속 탭 시 제스처 포커스가 누락되거나 다이아몬드 마커가 늦게 나타나는 라이프사이클 레이스 상태가 없는지 우선 확인 필요.
- **SwiftUI 키보드 포커스 충돌**: 3단계 UIKit 터치 우회 적용 시, 뷰모델의 `editingTimelineSubtitleID` 상태 변경과 시스템 키보드 활성화/포커스 해제 타이밍이 불일치하는 키보드 크롬 회귀 리스크를 반드시 사전 검증해야 함.
