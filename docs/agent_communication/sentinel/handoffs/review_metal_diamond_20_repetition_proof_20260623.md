DEX_REVIEW_READY
역할: 서린
범위: Metal diamond/boundary 20-repetition simulator proof
읽은 파일: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md), [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
결론: ADOPT (채택 권고)

findings:
- **기존 boundary_handle (단일 화살표) 반복 proof와의 구분점**:
  1. **이중 경계 동시 Mutation (Double-sided Invalidation)**: 단일 자막 끝점만 조절하는 화살표와 달리, 다이아몬드 드래그(`.pairedBoundary`)는 자막 A의 `endFrame`과 자막 B의 `startFrame`을 동시에 밀고 당깁니다. 이로 인해 2개 자막 영역의 동시 무효화 및 redraw 부하가 가중되어 렌더 패킷 재생성 연산량이 약 2배로 수렴함을 확인해야 합니다.
  2. **물리 임계 범위(Clamping Constraint) 가드**: 조작 반복 중 자막 A의 시작점과 자막 B의 끝점 사이에 끼인 물리적 마진 윈도우 한계가 파괴되어 자막이 겹치거나 소멸하지 않도록 양측 바운더리 클램핑이 정상 작동하는지 입증해야 합니다.
- **너무 강하거나 약한 Assertion의 위험 분석**:
  * **너무 강한 Assertion (Over-assertion)**:
    - 드래그 거리 변위 픽셀량을 소수점 이하까지 하드코딩하여 Assert하면, 시뮬레이터 디스플레이 줌 비율이나 반올림 오차에 의해 로직은 정상이지만 빌드가 깨지는 간헐적 깨짐(Flaky Test)의 위험이 큽니다.
  * **너무 약한 Assertion (Under-assertion)**:
    - 단순히 "드래그 액션 중 크래시 없음" 또는 "UIKit 캡처 결정"만 확인하면, 실제 타겟 모델 데이터(start/end frame)가 단 1프레임도 영속적으로 변경되지 않고 조용히 롤백되거나 무시되는 논리 버그(Silent Failure)를 탐지할 수 없습니다.
    - 다이아몬드 드래그가 도중 화살표 영역으로 잘못 이탈하여 화살표로 제스처가 변환되는 힛테스트 변색 문제를 감지하지 못합니다.
- **시뮬레이터 검증의 False-Confidence (거짓 확신) 및 실기기 대체 불가 기준**:
  - 가상의 균일한 스냅 드래그로는 실기기 Pencil의 120Hz 고주파 micro-jitter 입력 샘플 스타베이션 병목과 macOS 하드웨어 에뮬레이션 왜곡을 잡아낼 수 없습니다. 따라서 `docs/quality_validation/test_result.md`에 `[Simulator Diamond 20-rep Stress: PASS]`가 있더라도, `[Real iPad Apple Pencil 120Hz 20-rep Paired Boundary Drag Proof]` 항목은 수동 독립 게이트로 체크되지 않고 유지되어야 합니다.

defer:
- **Assertion 설계 및 확인 포인트 제안**:
  1. **Delta Mutation Range Assert**: 드래그 완료 후 `abs(A.endFrame - B.startFrame)`의 고정 불변성 검증과 함께, 양측 데이터의 델타 변경량이 임계 범위 내에 들어왔는지(`delta > 10 frames` 등 범위 Assert)로 유연성을 확보합니다.
  2. **Active Drag Phase Assert**: 드래그 진행 중 `target_kind == "boundary_handle"` 상태가 20회 조작 완료 시까지 임시 캔버스나 플레이헤드 터치로 오분류되지 않고 고정 유지(Locked Phase)되었는지 상태값 전환 감시를 Assert에 추가합니다.
  3. **Instruments Allocations (Zero Leak) UUID 기재**: 실기기 20회 다이아몬드 드래그 완료 후 GPU 렌더 메모리 Leaks가 없음을 확인하는 검증 필드를 필수 유지할 것을 제안합니다.

덱스 확인 포인트:
- `TimelineInputRouter`가 `DiamondHandleView` 가 unmount된 상태에서 content-space rect 정보를 `pairedBoundary` 힛테스트 우선순위로 정확히 획득하는지 단위 테스트 검증 상태를 계속 추적해야 합니다.
