DEX_REVIEW_READY
역할: 서린
범위: Metal boundary handle 20-repetition simulator proof
읽은 파일: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md), [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
결론: ADOPT (채택 권고)

findings:
- **경계 핸들 20회 반복 시뮬레이터 smoke의 검증 가치 (Proven by Simulator)**:
  1. **자막 Mutation 및 버텍스 리소스 누수 탐지**: 20회 연속으로 자막 경계(`startFrame`/`endFrame`)를 조작해 데이터 모델에 커밋하는 흐름 속에서, `TimelineRenderPacket` 버텍스 버퍼의 힙 메모리 및 GPU 드로우 인스턴스가 누수 없이 즉각 소멸되는지 감지할 수 있습니다.
  2. **키보드 잠금/해제 카운터 정합성 검증**: 빠른 드래그 앤 드롭 반복 시에도 `beginKeyboardNavigationInteraction`과 `endKeyboardNavigationInteraction` 카운트 균형이 유지되어, 키보드가 도중에 풀리거나(focus resign) 반대로 데드락에 빠지는 타이밍 버그를 감지합니다.
- **시뮬레이터 반복 검증의 False-Confidence (거짓 확신) 위험**:
  1. **Apple Pencil 고주파 인터럽트 유실**: 시뮬레이터는 미세 노이즈가 없는 가상의 수학적 직선 오프셋으로만 드래그를 에뮬레이션합니다. 실기기 Apple Pencil 조작 시 유입되는 120Hz 고주파 micro-jitter 입력 신호가 유발하는 힛테스트 연산 병목을 검출하지 못합니다.
  2. **dismantle 타이밍 왜곡**: 호스트 PC의 높은 연산 자원에서는 뷰의 언마운트/재설치(dismantle)가 1ms 내외에 극소 시간으로 끝마쳐져 키보드 락 유실을 우회할 수 있지만, 실기기에서는 1~2프레임 렌더링 렉이 겹쳐 그 지연 시간 내에 키보드가 즉시 내려가는 실제 레이스 컨디션을 잡을 수 없습니다.
  3. **터치 오프셋 및 힛박스 체감 불가**: 다이아몬드나 화살표 핸들 탭 타겟의 협소함으로 인해 발생하는 탭 미스나 조작 이탈(Micro-slip) 등 실제 체감 감도는 수치적 반복 테스트로 증명되지 않습니다.

defer:
- **문서 기록 및 확인 포인트 제안**:
  1. **실기기 게이트 독립 분리 보존**: `docs/quality_validation/test_result.md`에 시뮬레이터 20회 스트레스 결과와 별개로, `[Real iPad Apple Pencil 120Hz 20-rep Boundary Drag Proof]` 항목을 체크되지 않은 수동 게이트 라인으로 엄격히 유지합니다.
  2. **실기기 Leaks 프로파일링 증거 링크 필수**: 실기기에서 20회 연속 경계 변경 드래그를 수행한 직후 Instruments `Leaks` 및 `Allocations` 상의 힙/GPU 자원 누수가 없음을 나타내는 프로파일 UUID를 `docs/quality_validation/test_result.md`에 첨부하도록 의무화합니다.
  3. **Apple Pencil Boundary Micro-Slip Robustness 검증 기재**: Pencil 조작 시 첫 contact 후 드래그 임계치 판정 과정에서 발생하는 오프셋 오차에도 의도한 boundary behavior가 100% 매핑됨을 보증하는 정성적 수동 검증 합격 증명서 기록을 기재합니다.

덱스 확인 포인트:
- `SubtitleFrameTrackView` 재구성 시에도 ZStack 무효화 주기가 꼬이지 않는지, `TimelineInputOverlayUIView`가 cancel/dismantle 시점에 키보드를 보존하는 late-release guard가 실기기 Instruments 상에서 정상 지연 작동하는지 Trace 로그로 대조해야 합니다.
