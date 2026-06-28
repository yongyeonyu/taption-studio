DEX_REVIEW_READY
역할: 서린
범위: fullscreen ad duplicate presentation guard
읽은 파일:
- ios/Taption/Core/Common/Monetization/AdMobAdapter.swift
- ios/Taption/Core/Common/Monetization/LiveInterstitialAdCoordinator.swift
- ios/Taption/Core/Common/Monetization/LiveRewardedAdCoordinator.swift
- ios/Taption/UI/Release/ContentViewModel+Ads.swift

결론:
전체 화면 광고(인터스티셜 및 리워드)가 동시에 실행되거나 이중 서브밋으로 화면이 겹쳐 프리징되는 현상을 차단하기 위해, 단일 진입점 가드 역할을 하는 '전역 풀스크린 광고 게이트(Global Fullscreen Ad Gate)' 도입 시 발생 가능한 비동기 레이스 컨디션 및 필수 QA 검증 요소를 도출함.

findings:
- **1) 크로스 코디네이터 이중 진입 레이스 (Cross-Coordinator Race)**
  - *현황*: 현재 `LiveInterstitialAdCoordinator`와 `LiveRewardedAdCoordinator`는 상호 상태를 모르는 완전 격리 구조임.
  - *위험*: 유저가 프로젝트 내보내기(리워드) 버튼을 연속으로 탭하거나, 앱 기동(인터스티셜)과 거의 동시에 자동저장 복구 팝업 ad gate가 발동될 때, 각각의 코디네이터가 동시에 `present(from:)`을 호출하여 모달 뷰 컨트롤러가 중첩되고 앱 전체가 먹통(Lock)이 됨.
- **2) 전역 게이트 도입 시의 주요 레이스 컨디션 분석**
  - **비동기 체크-앤-셋 레이스 (Check-and-Set Re-entrancy)**:
    - `showAd` 요청 두 개가 비동기 `Task`로 거의 동시에 들어올 때, 전역 락 플래그(`isAnyFullScreenAdPresented`)를 조회하고 쓰는 시점에 아토믹(Atomic) 처리가 보장되지 않으면 두 가드 식을 동시에 통과해 버리는 레이스가 발생함.
    - *해결방안*: 락 검사 및 변경은 `@globalActor` 혹은 전역 단일 Actor(예: `AdMobAdServing` 내부 상태)에서 동기식 직렬 실행이 보장되도록 `async/await` 임계 영역으로 구조화해야 함.
  - **AdMob Present 레이턴시 공백 레이스**:
    - `ad.present` 호출 후 AdMob 델리게이트 콜백(`adWillPresent`)이 불려 락이 걸리기까지의 미세한 시간 차(수백 ms) 동안 추가 광고 요청이 들어올 때의 가드 우회 리스크.
    - *해결방안*: `present`를 시도하는 즉시(Immediate) 임시 락 토큰(UUID)을 선점 마킹하여 다른 스레드의 진입을 사전에 블록해야 함.
  - **트랜지션 쿨오프(Cool-off) 유실 레이스**:
    - 이전 광고가 dismiss되는 즉시 락이 풀려 다음 대기 중인 광고가 `present`를 시도하면, 이전 모달이 화면에서 완전히 사라지는 윈도우 애니메이션 도중 중첩 요청되어 UIKit 계층 오류를 유발함.
    - *해결방안*: dismiss 콜백 수신 후 최소 500ms의 트랜지션 쿨오프 여백을 게이트 레벨에서 강제 지연 처리한 뒤에야 전역 락을 해제해야 함.

defer:
- 여러 광고 요청을 대기시켰다가 순차적으로 보여주는 광고 큐(Queue) 엔진 구축은 설계 복잡성이 크므로, 1차적으로는 이중 요청 시 두 번째 광고를 즉시 실패/스킵 처리하는 단순 차단 게이트를 우선 적용하고 복잡한 큐잉은 보류(defer).

덱스 확인 포인트:
- **필수 단위/통합 테스트 설계**:
  - `testConcurrentShowAdRequestsBlocksSecondPresenter`: 인터스티셜과 리워드 광고가 동시에 호출될 때 첫 광고만 진행되고 두 번째 요청은 즉시 `.failed(stale)`를 반환해 안전 폴백이 보장되는지 검증.
  - `testAdDismissalEnforcesCoolOffDelayBeforeNextPresent`: 광고가 닫힌 후 500ms 쿨오프 완료 전에 들어오는 추가 `showAd` 요청이 억제되는지 시간차 검증.
  - `testAdTimeoutClearsGlobalGateToken`: 타임아웃 발생 시 전역 락 플래그가 클리어되어 이후 정상적인 앱 내보내기/저장 기능 진입이 방해받지 않는지 격리 검증.
