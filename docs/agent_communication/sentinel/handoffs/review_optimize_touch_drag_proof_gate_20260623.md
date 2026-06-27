DEX_REVIEW_READY
역할: 서린
범위: optimize.md touch/drag proof gate
읽은 파일: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md), [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
결론: ADOPT (채택 권고)

findings:
- **UITest Smoke가 충분히 증명하는 부분 (Proven by UITest)**:
  1. **이벤트 라우팅 무결성**: UIKit 입력 오버레이(`TimelineInputOverlayView`)가 타임라인 터치를 정상 가로채어 `TimelineInputRouter`를 통해 지정된 크롬 타겟(`boundary_handle`, `playhead`, `global_canvas`)으로 매핑하는 제스처 상태머신의 정확성.
  2. **키보드/포커스 거동 보존**: 터치 개시(`.began`) 시점에 즉시 동기식 `onTouchBegan` 피드백이 전파되어 iOS 시스템 키보드가 불필요하게 해제되는 Churn 현상이 차단되는 타이밍 검증.
  3. **최종 모델 변경 연동**: 드래그 오프셋 적용 및 드롭(`.ended`) 시, 최종적으로 자막의 프레임 경계와 텍스트 데이터 등의 모델 데이터가 갱신(commit)되는 데이터 일관성 검증.
- **실기기 및 Apple Pencil Proof로만 증명 가능한 부분 (Required Real-device Proof)**:
  1. **120Hz ProMotion 주사율 지터**: 시뮬레이터(60Hz 에뮬레이션)가 잡아내지 못하는, 120Hz 실기기 환경 하에서 고주파 입력 좌표가 단시간에 유입될 때 발생하는 Metal 렌더 버퍼 및 메인 스레드 스케줄링 엇박자(hitch) 발생 여부.
  2. **Apple Pencil 미세 지터 및 잡음 필터링**: 손가락 터치 대비 Pencil의 초고해상도 미세 떨림(Micro-jitter) 좌표 다량 유입 시 힛테스트 연산 병목 및 임계치 도달 실패(first-touch mismatch) 리스크 검증.
  3. **초동 터치 레이턴시 (First-contact Immediacy)**: 스크린 접촉 후 16.7ms 이내에 가이드 라인이 지연 없이 즉시 렌더링을 시작하는지 체감 반응성 검증.
  4. **Proximity Margin 감도 검증**: 손가락 지문 면적으로 터치 조작 시 다이아몬드/화살표 핸들 힛박스가 너무 협소해 오작동을 유발하는 휴먼 인터랙션 적합성 여부.
- **False-Confidence (거짓 확신) 위험 분석**:
  - **인위적 드래그 궤적**: UITest의 드래그 API는 물리적 잡음이 없는 수학적 직선 궤적으로 터치를 에뮬레이션하므로, 실제 손가락/펜슬의 비선형적인 미세 진동으로 발생하는 힛테스트 이탈 버그를 탐지하지 못하는 False Safety가 큽니다.
  - **호스트 PC 그래픽 자원 왜곡**: Mac 호스트의 고성능 자원 하에서 프레임 드롭 p95가 `0ms`로 나오더라도, 스로틀링이나 전력 제한이 있는 실제 기기에서는 다를 수 있어 시뮬레이터 수치만으로 성급히 default 스위칭 게이트를 통과시키는 행위는 극히 위험합니다.

defer:
- **optimize.md / docs/quality_validation/test_result.md 기록 기준 제안**:
  1. **UITest vs 실기기 분리 기록**: `docs/quality_validation/test_result.md`에 테스트 결과를 명기할 때 `[Simulator UITest Smoke: PASS]`와 `[Real iPad Touch/Drag/Pencil Proof: PENDING/PASS]` 라인을 엄격히 독립 분리하여 시뮬레이터 결과가 실기기 검증을 묵시적으로 대체하지 못하도록 방지할 것을 권장합니다.
  2. **Pencil 전용 검증 필드 신설**: `optimize.md` 의 `Default Switch Gates` 하위에 `Apple Pencil First-Contact Latency & Scroll/Drag Continuity` 게이트를 추가하고, Pencil 기반 Instruments Trace 수치 및 실기기 screen recording proof(UUID) 링크 기재를 의무화합니다.
  3. **Proximity Jitter Robustness Proof 기재**: UITest 상에서 드래그 타겟 좌표를 의도적으로 ±5px 내외로 왜곡(변조)해 터치 감도의 강건성(Robustness) 합격을 증명하는 항목을 기록 기준에 통합할 것을 제안합니다.

덱스 확인 포인트:
- `docs/quality_validation/test_result.md` 템플릿의 스냅샷 목록에 실기기 Apple Pencil 및 120Hz 메트릭 항목을 수동 게이트로 분리 보존하고 있는지 점검해야 합니다.
