DEX_REVIEW_READY
역할: 서린
범위: Metal default candidate repeated drag proof
읽은 파일: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md), [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
결론: ADOPT (채택 권고)

findings:
- **시뮬레이터 20회 반복 스크럽의 검증 가치 (Proven by Simulator)**:
  1. **누수 및 자원 포화 탐지**: 고빈도로 Metal 드로우 명령과 텍스트 상태 무효화가 일어날 때 힙 메모리(RSS)와 GPU 커맨드 버퍼 누적 현상이 일어나 크래시로 번지는 문제를 효과적으로 감지할 수 있습니다.
  2. **점진적 지연 체크**: 드래그가 반복되면서 버텍스 데이터 재생성 루틴의 프레임 시간이 계단식으로 늘어나거나 UI 갱신 성능이 퇴화(Performance Degradation)되는 양상을 조기에 체크할 수 있습니다.
- **시뮬레이터 반복 테스트의 False-Confidence (거짓 확신) 위험**:
  1. **물리적 터치 신호 노이즈 부재**: 시뮬레이터의 드래그는 수학적으로 완벽하게 분할된 좌표 궤적으로 모사되어, 실제 손가락 및 Apple Pencil의 비선형적인 미세 진동(Micro-jitter)과 초당 120회 이상의 하드웨어 주사율 입력을 모사할 수 없습니다. 이로 인해 입력 스레드 큐 적체로 인한 메인스레드 멈춤(Starvation)을 탐지하지 못하는 False Safety가 큽니다.
  2. **디스플레이 및 GPU Throttling 왜곡**: Mac 호스트의 강력한 연산력을 바탕으로 시뮬레이터 성능 수치가 개선되더라도, 실제 iPad에서는 발열 및 배터리 전력 관리(Dynamic Clocking)로 인해 3~4회 반복 조작 시점부터 심한 스파이크(hitch)가 발생할 수 있습니다.
  3. **인터랙션 피드백 부재**: 사용자가 펜슬로 반복 스크럽 시 힛박스를 이탈하는 물리적 마진 편차나 조작성의 불편함(Tracking Slip) 등 정성적이고 실질적인 인터페이스 감도는 자동화 테스트만으로는 전혀 증명되지 않습니다.

defer:
- **문서 기록 및 대체 불가 규정 제안**:
  1. **20회 반복 시뮬레이터 기록의 독점 방지**: `docs/quality_validation/test_result.md`에 `[Simulator 20-rep Stress: PASS]`가 기록되더라도, 실기기 전환을 위한 default switch gate의 `[Real iPad 120Hz 20-rep Manual Scrub/Drag Proof]`는 결코 자동으로 통과(Bypass)될 수 없음을 문서 규정에 명시합니다.
  2. **실기기 Instruments Memory Trace (Leaks) 필수 명기**: 실기기에서 20회 이상 드래그 스크럽을 수행한 후, Instruments `Allocations`/`Leaks` 상의 MTKView/Metal buffer 누수 여부가 'Zero'임을 실증하는 프로파일 캡처 UUID를 `docs/quality_validation/test_result.md`에 링크하도록 기록 기준을 제정합니다.
  3. **Apple Pencil Continuous Stroke Trace 기재**: 실제 Apple Pencil을 사용하여 타임라인을 고속으로 지그재그 왕복 스크럽 시 레이아웃이나 버텍스 지오메트리 렌더링에 이탈/오차가 없었음을 선언하는 수동 검증 증거(`Pencil Jitter Robustness Verification`)를 필수 기록 라인으로 수립합니다.

덱스 확인 포인트:
- `optimize.md` 내 `Default Switch Gates`의 `broader drag repetition proof` 하위에, 시뮬레이터 20회 스트레스 테스트와 별개로 **실기기 Apple Pencil 및 Instruments Leaks 프로파일 검증 게이트**를 강결합하여 명시하고 있는지 점검해야 합니다.
