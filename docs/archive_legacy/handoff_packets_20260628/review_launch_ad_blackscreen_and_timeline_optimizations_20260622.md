DEX_REVIEW_READY
역할: 한결
범위: launch interstitial black-screen close failure and next timeline optimization
읽은 파일:
- ios/Taption/ContentView.swift
- ios/Taption/UI/Release/ContentViewModel+Ads.swift
- ios/Taption/Core/Common/Monetization/LiveInterstitialAdCoordinator.swift

결론:
첫 광고 진입 시 검은 화면 로딩 실패 후 X 버튼을 눌러도 앱이 영구 정지(락)되는 원인을 AdMob SDK의 모달 뷰와 SwiftUI의 뷰모델 차단 상태(`isLaunchInterstitialBlocking`) 간의 동기화 결함으로 진단하고 이를 복구하기 위한 안전 패치 대안과 저위험 타임라인 최적화 3안을 수립함.

findings:
- **1) 첫 광고 검은 화면 락(Black-Screen Lock) 원인 후보**
  - **원인 A (AdMob SDK 델리게이트 유실)**: 광고 내부 로딩 실패나 빈 화면 렌더 상태에서 유저가 X를 누를 때, AdMob 내부 상태 꼬임으로 `adDidDismissFullScreenContent` 콜백이 수신되지 않아 `finishCurrentRequest`가 무기한 생략되고 뷰모델의 `isLaunchInterstitialBlocking`이 `true`로 고착됨.
  - **원인 B (타임아웃 시 좀비 뷰 컨트롤러 잔존)**: `LiveInterstitialAdCoordinator`의 24초 타임아웃 기한이 도과하여 `finishCurrentRequest`가 강제 실행되더라도, 화면에 모달로 떠 있는 Google `GADFullScreenAdViewController`가 자동으로 dismiss되지 않고 상위를 덮고 있어 사용자가 앱 내 터치를 할 수 없는 상황 발생.
  - **원인 C (SwiftUI 터치 가로채기)**: `ContentView`의 `launchOverlay` 내 `Color.black` 및 `ProgressView`가 특정 UIWindow 경합 조건에서 AdMob 모달 뷰 컨트롤러보다 위에 얹혀 AdMob 닫기 X 버튼의 실질 터치 이벤트를 블록할 가능성.
- **2) 광고 락 예방 안전 패치 포인트**
  - **포인트 A (타임아웃 시 강제 VC dismiss)**: `LiveInterstitialAdCoordinator.swift`의 `handlePresentationTimeout` 최종 처리 단계에서 `finishCurrentRequest` 호출 전에 `rootViewController.presentedViewController?.dismiss(animated: true)`를 직접 수행하여 렌더러가 멈춘 AdMob 뷰 컨트롤러를 물리적으로 화면에서 제거.
  - **포인트 B (SwiftUI 레벨 강제 탈출 스킵 버튼)**: `ContentView.swift` 내 `launchOverlay` 영역에 광고 로딩 7~10초 초과 시 자동으로 나타나는 "Skip" 또는 "Close" 버튼을 SwiftUI 레이어로 자체 노출하여 뷰모델 상태(`isLaunchInterstitialBlocking = false`)를 강제 복구할 수 있는 비상 탈출구 제공.
- **3) 타임라인 추가 저위험 최적화 3안**
  - **안 1: Waveform Column 계산 결과 메모이징 캐시**: `DetailedWaveformView.swift`에서 줌 비율별로 동일한 visibleRange 범위에 대해 매 프레임 `cache.columns(...)` 연산이 중복 호출되지 않도록 해상도/해시 기반의 waveform 컬럼 캐시 레이어를 임시 구축.
  - **안 2: 스크러빙/드래그 중 자막 텍스트 드로잉 간소화**: `SegmentTimelineBlock.swift` 등에서 재생/드래그 틱 발생 도중에는 개별 자막 블록의 상세 텍스트 및 폰트 크기 레이아웃 계산을 스킵하고 캐싱된 사각형 프레임만 드로잉(Static Frame Render), 제스처가 정지되거나 릴리즈된 시점에 정밀 텍스트 레이아웃을 반영.
  - **안 3: 제스처 상태 임시 동기화(Debounce)**: 핀치 줌 및 드래그 중 매 틱마다 뷰모델에 바인딩된 `@Published` 상태 변수를 동기식으로 전파해 뷰 트리 전체를 무효화하는 대신, 드래그 진행 중에는 SwiftUI의 `@GestureState` 및 로컬 오프셋만으로 렌더하고, 인터랙션이 완료되는 시점에만 뷰모델 상태를 1회 업데이트.

defer:
- 뷰모델과 AdMob 광고 상태 머신의 광범위한 리팩토링 및 델리게이트 재설계는 릴리즈 락 리스크를 감안하여 위 패치 포인트 A, B의 단건 에스케이프 해치 적용 후로 연기.

덱스 확인 포인트:
- **X 버튼 터치 불통 여부**: 실제 블랙스크린 상황 발생 시 Xcode View Hierarchy 디버거로 `GADFullScreenAdViewController` 위에 SwiftUI `launchOverlay` 윈도우가 얹혀 터치(hitTest)를 방해하고 있는지 확인해야 함.
- **강제 Dismiss의 사이드 이펙트**: 타임아웃으로 AdMob 뷰 컨트롤러를 강제 `dismiss`할 때, 백그라운드에서 진행 중이던 다른 dismiss 완료 콜백과의 레이스 컨디션 및 중복 resume 크래시 리스크 사전 검토 필요.
