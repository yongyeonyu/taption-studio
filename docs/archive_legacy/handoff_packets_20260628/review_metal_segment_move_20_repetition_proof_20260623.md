DEX_REVIEW_READY
역할: 서린
범위: Metal segment move 20-repetition simulator proof
읽은 파일: [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md), [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md)
결론: ADOPT (채택 권고)

findings:
- **기존 boundary / diamond / global-canvas 반복 proof와의 구분점**:
  1. **자막 위상 변경(Sequence Mutation) 및 가이드 오버레이 갱신**: 세그먼트 이동(Segment Move)은 자막 순서를 바꾸거나(Reorder) Silence segment를 덮어쓰는(Overwrite) 동작을 유발합니다. 이 과정에서 삽입 가이드 뷰(`InsertionCursorView`)가 매 프레임 좌표에 맞춰 신설/파괴되는 레이아웃 인스턴스화 부하가 수반됩니다.
  2. **Undo/Redo 히스토리 스택 축적**: 20회 조작 동안 20번의 Undo 히스토리가 연속적으로 스택에 축적되므로, 이에 따른 메모리 참조 누수(Memory Leak)를 동시 검증하는 자원 고갈(Resource Starvation) 탐지 가치가 큽니다.
  3. **Overwrite 팝업 및 키보드 상태 전이**: 다른 자막에 덮어쓸 때 노출되는 팝업 창과 포커스 resign 조건이 겹쳐, 캔버스 스크럽보다 키보드 유지 정책의 무결성 검증이 훨씬 복잡합니다.
- **너무 강하거나 약한 Assertion의 위험 분석**:
  * **너무 강한 Assertion (Over-assertion)**:
    - 20회 이동 후의 자막 인덱스 위치나 오프셋 픽셀 좌표를 절대적인 고정 상수로 비교하면, 11/13인치 기기 레이아웃 줌 편차나 반올림 계산 오차로 인해 빌드가 깨지는 깨짐(Flaky Test)의 위험이 큽니다.
  * **너무 약한 Assertion (Under-assertion)**:
    - 단순 "크래시 무" 혹은 "드래그 캡처 완료"만 체크하면, 타임라인 데이터 배열에서 순서 변경(model reordering)이 실제 발생하지 않았거나, 드래그 도중 포커스가 소실되어 키보드가 닫히는 UX 훼손(Silent Regression)을 감지할 수 없습니다.
- **시뮬레이터 검증의 False-Confidence (거짓 확신) 및 실기기 대체 불가 기준**:
  - 가상의 균일한 스냅 드래그로는 실기기 Pencil의 120Hz 고주파 micro-jitter 입력 샘플 스타베이션 병목과 macOS 하드웨어 에뮬레이션 왜곡을 잡아낼 수 없습니다. 따라서 `docs/quality_validation/test_result.md`에 `[Simulator Segment Move 20-rep Stress: PASS]`가 있더라도, `[Real iPad Apple Pencil 120Hz 20-rep Segment Reorder/Overlap Proof]` 항목은 수동 독립 게이트로 체크되지 않고 유지되어야 합니다.

defer:
- **Assertion 설계 및 확인 포인트 제안**:
  1. **Model Order and ID Consistency Assert**: 드래그 후 자막의 프레임 좌표 검증 대신, 이동된 자막 ID의 데이터 배열 내 최종 인덱스 전후 순서 정합성(Sequence ID Assertion)을 확인합니다.
  2. **Guide Overlay Rendering State Assert**: 드래그 phase가 `.moved` 상태일 때 `InsertionCursorView`가 화면 상에 안정적으로 마운트되어 레이아웃 좌표가 갱신되고 있는지 캡처 결정을 확인합니다.
  3. **Undo Stack Size Assert**: 20회 이동 완료 후 `ContentViewModel` 내의 Undo History Stack Size가 정확히 20회 증가했는지 확인하여 데이터 무결성을 검증합니다.
  4. **Instruments allocations (Zero Leak) UUID 기재**: 실기기 20회 세그먼트 이동 완료 후 GPU 렌더 메모리 Leaks가 없음을 확인하는 검증 필드를 필수 유지할 것을 제안합니다.

덱스 확인 포인트:
- UIKit 오버레이가 켜진 상태에서 segment move 드래그 개시 시 `allowsBodyDrag` 조건 가드 및 `usesLiveMovePreview` 바인딩이 13인치 레이아웃 줌 수준에 따라 정상 응답하는지 watchdog snapshot으로 대조해야 합니다.
